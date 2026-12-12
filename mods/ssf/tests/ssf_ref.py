# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Reference model of SSF's pure logic, mirrored 1:1 from the redscript sources:
  - r6/scripts/SSF/Types.reds   (SSFFacet, SSFQualityMap)
  - r6/scripts/SSF/Query.reds   (SSFQuery.Tokenize / MatchText, SSFSortIds, SSFCompare)
  - r6/scripts/SSF/Row.reds     (SSFRow.QualityKey / ValuePerWeight)
  - r6/scripts/SSF/Service.reds (SSFMemory)
  - r6/scripts/SSF/Toolbar.reds (search debounce, Esc)
Strings are compared as UTF-8 bytes (the game's StrCmp / StrContains work on bytes).
"""

from __future__ import annotations

from dataclasses import dataclass

# ---------------------------------------------------------------- facets

FACET_LABELS = [
    "Power", "Tech", "Smart", "Blade", "Blunt", "Clothing", "Cyberware", "Mods", "Consumables", "Quickhacks",
    "Other", "Common", "Uncommon", "Rare", "Epic", "Legendary", "+ / ++ only", "Equipped", "Quest", "Favourite",
    "Sellable", "Iconic", "New", "Affordable",
]
FACET_COUNT = 24


def bit(index: int) -> int:
    """SSFFacet.Bit: 0 outside 0..30."""
    if index < 0 or index > 30:
        return 0
    return 1 << index


TYPE_MASK = sum(bit(i) for i in range(0, 11))
QUALITY_MASK = sum(bit(i) for i in range(11, 16))
PLUS_MASK = bit(16)
STATE_MASK = sum(bit(i) for i in range(17, 24))
VOLATILE_MASK = bit(17) | bit(19) | bit(22) | bit(23)  # equipped, favourite, new, affordable
ALL_MASK = bit(24) - 1
GROUPS = [TYPE_MASK, QUALITY_MASK, PLUS_MASK, STATE_MASK]


def column(index: int) -> int:
    if index <= 10:
        return 0
    if index <= 16:
        return 1
    return 2


def group_pass(active: int, bits: int, group: int) -> bool:
    wanted = active & group
    if wanted == 0:
        return True
    return (bits & wanted) != 0


def facet_pass(active: int, bits: int) -> bool:
    if active == 0:
        return True
    return all(group_pass(active, bits, g) for g in GROUPS)


def count_bits(mask: int) -> int:
    return sum(1 for i in range(FACET_COUNT) if mask & bit(i))


# gamedataQuality -> tier (0 common .. 4 legendary) and plus level
QUALITY_TIER = {
    "Common": 0, "CommonPlus": 0, "Uncommon": 1, "UncommonPlus": 1, "Rare": 2, "RarePlus": 2,
    "Epic": 3, "EpicPlus": 3, "Legendary": 4, "LegendaryPlus": 4, "LegendaryPlusPlus": 4, "Iconic": 4,
}
QUALITY_PLUS = {"CommonPlus": 1, "UncommonPlus": 1, "RarePlus": 1, "EpicPlus": 1, "LegendaryPlus": 1,
                "LegendaryPlusPlus": 2}


def tier(q: str) -> int:
    return QUALITY_TIER.get(q, 0)


def plus_level(q: str) -> int:
    return QUALITY_PLUS.get(q, 0)


def tier_bit(t: int) -> int:
    return bit(11 + max(0, min(t, 4)))


def quality_key(t: int, plus: int) -> int:
    return t * 10 + plus


def value_per_weight(value: float, weight: float) -> float:
    if weight > 0.001:
        return value / weight
    return value * 1000.0


# ---------------------------------------------------------------- search

def lower(s: str) -> str:
    """Stand-in for Codeware's UTF8StrLower."""
    return s.lower()


TOKENIZE_STATS = {"max_outer_passes_over_n": 0.0}
MAX_TEXT = 128


def tokenize(s: str) -> tuple[list[str], list[str]]:
    """Byte-wise like SSFQuery.Tokenize; separators are ASCII so UTF-8 survives.
    The outer loop carries the same hard bound as the script (steps <= n)."""
    b = s.encode("utf-8")
    n = len(b)
    inc: list[bytes] = []
    exc: list[bytes] = []
    i = 0
    steps = 0
    while i < n and steps <= n:
        steps += 1
        if n:
            TOKENIZE_STATS["max_outer_passes_over_n"] = max(TOKENIZE_STATS["max_outer_passes_over_n"], steps / n)
        c = b[i:i + 1]
        if c in (b" ", b"\t"):
            i += 1
            continue
        negate = False
        if c == b"-" and i + 1 < n:
            nxt = b[i + 1:i + 2]
            if nxt not in (b" ", b"\t"):
                negate = True
                i += 1
                c = nxt
        if c == b'"':
            i += 1
            start = i
            while i < n and b[i:i + 1] != b'"':
                i += 1
            token = b[start:i]
            i += 1
        else:
            start = i
            while i < n and b[i:i + 1] not in (b" ", b"\t"):
                i += 1
            token = b[start:i]
        if len(token) > 0 and not (token == b"-" and not negate):
            (exc if negate else inc).append(token)
    return [t.decode("utf-8") for t in inc], [t.decode("utf-8") for t in exc]


@dataclass
class Query:
    text: str = ""
    includes: list[str] | None = None
    excludes: list[str] | None = None
    facets: int = 0
    sort_id: int = 0

    def set_text(self, raw: str) -> bool:
        lowered = lower(raw)
        if len(lowered.encode("utf-8")) > MAX_TEXT:
            lowered = lowered.encode("utf-8")[:MAX_TEXT].decode("utf-8", errors="ignore")
        if lowered == self.text:
            return False
        self.text = lowered
        self.includes, self.excludes = tokenize(lowered)
        return True

    def has_search(self) -> bool:
        return len(self.includes or []) + len(self.excludes or []) > 0

    def is_filtering(self) -> bool:
        return self.has_search() or self.facets != 0

    def match_text(self, haystack: str) -> bool:
        h = haystack.encode("utf-8")
        if any(t.encode("utf-8") not in h for t in (self.includes or [])):
            return False
        if any(x.encode("utf-8") in h for x in (self.excludes or [])):
            return False
        return True


# ---------------------------------------------------------------- sort ids

BASE = 100
KEY_COUNT = 9
STAT, QUALITY, VALUE, VPW, WEIGHT, NAME, TYPE, NEWEST, LEVEL = range(9)


def make(key: int, desc: bool) -> int:
    return BASE + key * 2 + (1 if desc else 0)


def is_ssf(sort_id: int) -> bool:
    return BASE <= sort_id < BASE + KEY_COUNT * 2


def key_of(sort_id: int) -> int:
    return (sort_id - BASE) // 2


def is_desc(sort_id: int) -> bool:
    return (sort_id - BASE) % 2 == 1


def is_replaced_vanilla(mode: int) -> bool:
    return 2 <= mode <= 12


VANILLA_TO_SSF = {
    2: make(NAME, False), 3: make(NAME, True), 4: make(QUALITY, True), 5: make(QUALITY, False),
    6: make(WEIGHT, False), 7: make(WEIGHT, True), 8: make(VALUE, False), 9: make(VALUE, True),
    10: make(TYPE, False), 11: make(STAT, False), 12: make(STAT, True),
}


def from_vanilla(mode: int) -> int:
    return VANILLA_TO_SSF.get(mode, 0)


ORDERED = [
    make(NAME, False), make(NAME, True), make(STAT, True), make(STAT, False), make(QUALITY, True),
    make(QUALITY, False), make(VALUE, True), make(VALUE, False), make(VPW, True), make(VPW, False),
    make(WEIGHT, True), make(WEIGHT, False), make(TYPE, False), make(TYPE, True), make(NEWEST, True),
    make(NEWEST, False), make(LEVEL, True), make(LEVEL, False),
]


def arrow_down(sort_id: int) -> bool:
    if key_of(sort_id) in (NAME, TYPE):
        return not is_desc(sort_id)
    return is_desc(sort_id)


def extend(base_ids: list[int], keep_vanilla: bool) -> list[int]:
    """SSFSortMenu.Extend on identifiers (-1 = an entry that is not a sort mode)."""
    out = [i for i in base_ids if not (is_ssf(i) or (not keep_vanilla and is_replaced_vanilla(i)))]
    return out + ORDERED


# ---------------------------------------------------------------- comparator

@dataclass
class Row:
    name: str = ""
    quality: int = 0
    value: float = 0.0
    weight: float = 0.0
    vpw: float = 0.0
    stat: float = 0.0
    type_order: int = 0
    is_new: bool = False
    level: int = 0
    uid: int = 0


def _cmp(a, b) -> int:
    return (a > b) - (a < b)


def cmp_s(a: str, b: str) -> int:
    return _cmp(a.encode("utf-8"), b.encode("utf-8"))


def primary(a: Row, b: Row, key: int) -> int:
    if key == STAT:
        return _cmp(a.stat, b.stat)
    if key == QUALITY:
        return _cmp(a.quality, b.quality)
    if key == VALUE:
        return _cmp(a.value, b.value)
    if key == VPW:
        return _cmp(a.vpw, b.vpw)
    if key == WEIGHT:
        return _cmp(a.weight, b.weight)
    if key == NAME:
        return cmp_s(a.name, b.name)
    if key == TYPE:
        return _cmp(a.type_order, b.type_order)
    if key == NEWEST:
        return _cmp(int(a.is_new), int(b.is_new))
    if key == LEVEL:
        return _cmp(a.level, b.level)
    return 0


def less(a: Row, b: Row, key: int, desc: bool) -> bool:
    c = primary(a, b, key)
    if desc:
        c = -c
    if c != 0:
        return c < 0
    c = cmp_s(a.name, b.name)
    if c != 0:
        return c < 0
    c = _cmp(b.quality, a.quality)
    if c != 0:
        return c < 0
    return a.uid < b.uid


# ---------------------------------------------------------------- memory

PANE_KEYS = ["b", "vp", "vs", "sp", "ss"]


def encode_memory(sorts: list[int], masks: list[int]) -> str:
    parts = []
    for i, k in enumerate(PANE_KEYS):
        sort = sorts[i] if i < len(sorts) else 0
        mask = masks[i] if i < len(masks) else 0
        if sort != 0 or mask != 0:
            parts.append(f"{k}={sort}.{mask}")
    return ";".join(parts)


def _to_int(s: str) -> int:
    """StringToInt: digits with an optional sign, else 0 [approximation]."""
    try:
        return int(s)
    except ValueError:
        return 0


def decode_memory(s: str) -> tuple[list[int], list[int]]:
    sorts = [0] * len(PANE_KEYS)
    masks = [0] * len(PANE_KEYS)
    for entry in s.split(";"):
        kv = entry.split("=")
        if len(kv) != 2:
            continue
        pane = PANE_KEYS.index(kv[0]) if kv[0] in PANE_KEYS else -1
        values = kv[1].split(".")
        if pane >= 0 and len(values) == 2:
            sort = _to_int(values[0])
            mask = _to_int(values[1])
            if is_ssf(sort):
                sorts[pane] = sort
            if mask > 0:
                masks[pane] = mask & ALL_MASK
    return sorts, masks


# ---------------------------------------------------------------- debounce

def debounce(events: list[tuple[float, str, str]], delay_ms: int) -> list[tuple[float, str]]:
    """Model of SSFToolbar's search timer.

    events: (time in s, kind, text) with kind "key" (the box text changed to text) or "esc"
    (Esc released while typing; handled 0.1 s later: clears the box, applies "" at once and cancels a
    pending search). Returns the (time, text) pairs at which the list is filtered. Like the game, a
    filter is only applied when the text differs from the last applied one (SSFQuery.SetText).
    """
    applied: list[tuple[float, str]] = []
    last = ""
    pending: tuple[float, str] | None = None
    esc_at: float | None = None

    def apply(t: float, text: str) -> None:
        nonlocal last
        if lower(text) != last:
            last = lower(text)
            applied.append((round(t, 6), text))

    def flush(until: float) -> None:
        nonlocal pending, esc_at
        while True:
            nxt = None
            if pending is not None and pending[0] <= until:
                nxt = ("search", pending[0])
            if esc_at is not None and esc_at <= until and (nxt is None or esc_at < nxt[1]):
                nxt = ("esc", esc_at)
            if nxt is None:
                return
            if nxt[0] == "search":
                apply(pending[0], pending[1])
                pending = None
            else:
                t = esc_at
                esc_at = None
                pending = None
                apply(t, "")

    for t, kind, text in sorted(events, key=lambda e: e[0]):
        flush(t)
        if kind == "key":
            if delay_ms <= 0:
                pending = None
                apply(t, text)
            else:
                pending = (t + delay_ms / 1000.0, text)
        elif kind == "esc":
            if esc_at is None:
                esc_at = t + 0.1
    flush(float("inf"))
    return applied
