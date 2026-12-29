# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Reference model of SSF's pure logic, mirrored 1:1 from the redscript sources:
  - r6/scripts/SSF/Types.reds   (SSFFacet, SSFQualityMap)
  - r6/scripts/SSF/Query.reds   (SSFQuery.Tokenize / MatchText, SSFSortIds, SSFCompare)
  - r6/scripts/SSF/Row.reds     (SSFRow.QualityKey / ValuePerWeight)
  - r6/scripts/SSF/Service.reds (SSFMemory)
  - r6/scripts/SSF/Toolbar.reds (search debounce, Esc, search box width)
  - r6/scripts/SSF/Types.reds   (SSFPanes, SSFDropdownMath, SSFNested, SSFCountText; 0.2.0)
  - r6/scripts/SSF/Layout.reds  (sort list placement, SSFPlaceUnder; 0.2.0)
  - r6/scripts/SSF/Journal.reds (nested list search: hook + level collection; 0.2.0)
  - r6/scripts/SSF/Types.reds   (cyberware facets, SSFFacetLayout; 0.3.0)
  - r6/scripts/SSF/Query.reds   (capacity sort key, cyberware sort list and labels; 0.3.0)
  - r6/scripts/SSF/Types.reds   (item chooser, wardrobe, messages panes; messages facets; 0.4.0)
  - r6/scripts/SSF/Query.reds   (time sort key, wardrobe mapping, messages sort list and labels; 0.4.0)
  - r6/scripts/SSF/Messages.reds (messages row bits; 0.4.0)
  - r6/scripts/SSF/Types.reds   (SSFRowMath: the toolbar row on top of a list; 0.4.1)
  - r6/scripts/SSF/Types.reds   (SSFFocusWindow: the focus key window; 0.4.6)
  - r6/scripts/SSF/SellStack.reds (SSFSellWindow: Shift+F sells the whole stack; 0.4.21)
  - r6/scripts/SSF/Crafting.reds (SSFCraftResetIsStale: vanilla's panel reset after a craft; 0.4.7)
Strings are compared as UTF-8 bytes (the game's StrCmp / StrContains work on bytes).
"""

from __future__ import annotations

from dataclasses import dataclass

# ---------------------------------------------------------------- facets

FACET_LABELS = [
    "Power", "Tech", "Smart", "Blade", "Blunt", "Clothing", "Cyberware", "Mods", "Consumables", "Quickhacks",
    "Other", "Common", "Uncommon", "Rare", "Epic", "Legendary", "+ / ++ only", "Equipped", "Quest", "Favourite",
    "Sellable", "Iconic", "New", "Affordable",
    # 0.3.0, cyberware chooser
    "Upgradable", "Can equip", "Owned", "For sale", "Affordable",
]
FACET_COUNT = 29


def bit(index: int) -> int:
    """SSFFacet.Bit: 0 outside 0..30."""
    if index < 0 or index > 30:
        return 0
    return 1 << index


TYPE_MASK = sum(bit(i) for i in range(0, 11))
QUALITY_MASK = sum(bit(i) for i in range(11, 16))
PLUS_MASK = bit(16)
STATE_MASK = sum(bit(i) for i in range(17, 25))  # 24 = Upgradable (0.3.0)
EQUIP_MASK = bit(25)                              # Can equip: a group of its own
SOURCE_MASK = bit(26) | bit(27)                   # Owned, For sale
AFFORD_MASK = bit(28)                             # the chooser's Affordable
VOLATILE_MASK = bit(17) | bit(19) | bit(22) | bit(23)  # equipped, favourite, new, affordable
ALL_MASK = bit(FACET_COUNT) - 1
GROUPS = [TYPE_MASK, QUALITY_MASK, PLUS_MASK, STATE_MASK, EQUIP_MASK, SOURCE_MASK, AFFORD_MASK]


def column(index: int) -> int:
    if index <= 10:
        return 0
    if index <= 16:
        return 1
    return 2


def facet_layout(pane: str, vendor: bool) -> list[tuple[int, int]]:
    """SSFFacetLayout.Entries: (facet index, column) in panel order."""
    if pane == "cyberware":
        out = [(i, 0) for i in range(11, 17)]
        out += [(21, 1), (24, 1)]
        if vendor:
            out.append((22, 1))
        out.append((25, 2))
        if vendor:
            out += [(28, 2), (26, 2), (27, 2)]
        return out
    if pane == "messages":
        return [(25, 0), (18, 0)]  # Unread (a group of its own), Quest
    return [(i, column(i)) for i in range(24)
            if (i != 23 or pane == "vendor_stock") and (i != 17 or pane != "item_chooser")]


def facet_label(pane: str, index: int) -> str:
    """SSFFacetLayout.Label: the messages reuse two bits under their own names."""
    if pane == "messages" and index in (25, 18):
        return "Unread" if index == 25 else "Quest"
    return FACET_LABELS[index]


def facet_headers(pane: str) -> list[str]:
    if pane == "messages":
        return ["MESSAGES", "", ""]
    if pane == "cyberware":
        return ["QUALITY", "STATE", "AVAILABILITY"]
    return ["TYPE", "QUALITY", "STATE"]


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
            # 0.4.6 (issue #41): "-50%" is a signed number, not an exclusion
            if nxt not in (b" ", b"\t") and nxt not in b"0123456789.":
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
KEY_COUNT = 11
STAT, QUALITY, VALUE, VPW, WEIGHT, NAME, TYPE, NEWEST, LEVEL, CAPACITY, TIME = range(11)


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


# The cyberware chooser's own list (0 = the game's order).
CYBERWARE_ORDERED = [
    0, make(NAME, False), make(NAME, True), make(QUALITY, True), make(QUALITY, False), make(CAPACITY, False),
    make(CAPACITY, True), make(STAT, True), make(STAT, False), make(VALUE, True), make(VALUE, False),
]

ENGLISH = ["DPS / Armor", "Quality", "Value", "Value / weight", "Weight", "Name", "Type", "Newest",
           "Required level", "Capacity cost", "Last message"]


def cyberware_label(sort_id: int, compact: bool) -> str:
    if not is_ssf(sort_id):
        return "Default order"
    key = key_of(sort_id)
    label = {STAT: "Armor", VALUE: "Price", CAPACITY: "Capacity"}.get(key, ENGLISH[key])
    desc = is_desc(sort_id)
    if key == NAME:
        return label + (" (Z-A)" if desc else " (A-Z)")
    if compact:
        return label + (" (high)" if desc else " (low)")
    return label + (" (highest first)" if desc else " (lowest first)")


def from_wardrobe(mode: int) -> int:
    """SSFSortIds.FromWardrobe: the wardrobe's vanilla list (vanilla ignores the mode there)."""
    if mode == 1:
        return make(NEWEST, True)
    return from_vanilla(mode)


# The messages' own list (0 = the game's order: quest, unread, newest).
MESSAGES_ORDERED = [0, make(TIME, True), make(TIME, False), make(NAME, False), make(NAME, True)]


def messages_label(sort_id: int, compact: bool) -> str:
    if not is_ssf(sort_id):
        return "Default order"
    desc = is_desc(sort_id)
    if key_of(sort_id) == TIME:
        if compact:
            return "Newest" if desc else "Oldest"
        return "Newest first" if desc else "Oldest first"
    if key_of(sort_id) == NAME:
        return "Contact (Z-A)" if desc else "Contact (A-Z)"
    return ENGLISH[key_of(sort_id)]


def pane_ordered(pane: str) -> list[int]:
    return MESSAGES_ORDERED if pane == "messages" else CYBERWARE_ORDERED


def pane_label(pane: str, sort_id: int, compact: bool) -> str:
    return messages_label(sort_id, compact) if pane == "messages" else cyberware_label(sort_id, compact)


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
    capacity: float = 0.0
    time: float = 0.0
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
    if key == CAPACITY:
        return _cmp(a.capacity, b.capacity)
    if key == TIME:
        return _cmp(a.time, b.time)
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

# Remembered-state key per pane slot (SSFPaneId order); None = no memory.
PANE_KEYS = ["b", "vp", "vs", "sp", "ss", None, None, None, None, None, "cw", "ic", None, "ms"]
SLOTS = 14


def encode_memory(sorts: list[int], masks: list[int]) -> str:
    parts = []
    for i, k in enumerate(PANE_KEYS):
        if k is None:
            continue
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
    sorts = [0] * SLOTS
    masks = [0] * SLOTS
    for entry in s.split(";"):
        kv = entry.split("=")
        if len(kv) != 2:
            continue
        pane = PANE_KEYS.index(kv[0]) if kv[0] and kv[0] in PANE_KEYS else -1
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


# ---------------------------------------------------------------- panes and views (0.2.0)

# SSFPaneId order; the first MEMORY_PANES have a remembered sort and filters.
PANES = ["backpack", "vendor_player", "vendor_stock", "stash_player", "stash_storage",
         "crafting", "upgrading", "quests", "codex", "shards", "cyberware",
         "item_chooser", "wardrobe", "messages"]
MEMORY_PANES = 5  # the item lists (SSFPanes.Count); the cyberware chooser has memory too
# SSFViewKind order and the view of each pane (SSFPanes.Kind)
VIEWS = ["Backpack", "Vendor", "Stash", "Crafting", "Quests", "Codex", "Shards", "Cyberware", "ItemChooser",
         "Wardrobe", "Messages"]  # 11 Vehicles (0.4.3) was removed in 0.4.6 (issue #24)
PANE_VIEW = ["Backpack", "Vendor", "Vendor", "Stash", "Stash", "Crafting", "Crafting", "Quests", "Codex", "Shards",
             "Cyberware", "ItemChooser", "Wardrobe", "Messages"]
OWN_SORT_PANES = ("cyberware", "messages")


def has_memory(pane: int) -> bool:
    return 0 <= pane < MEMORY_PANES or PANES[pane] in ("cyberware", "item_chooser", "messages")


def is_nested(pane: int) -> bool:
    return PANES[pane] in ("codex", "shards")


# ---------------------------------------------------------------- sort list placement

SCREEN_H = 2160.0
BOTTOM_RESERVE = 120.0
ROW_H = 64.0


def list_height(rows: int) -> float:
    return max(rows, 0) * ROW_H + 10.0


def opens_below(button_y: float, button_h: float, list_h: float) -> bool:
    if button_y + button_h + list_h <= SCREEN_H - BOTTOM_RESERVE:
        return True
    return button_y - list_h < 0.0


def list_top(button_y: float, button_h: float, list_h: float) -> float:
    if opens_below(button_y, button_h, list_h):
        return button_y + button_h
    return button_y - list_h


def scale(arranged: float, local: float) -> float:
    if arranged <= 0.0 or local <= 0.0:
        return 0.0
    return arranged / local


def offset(chain: list[tuple[float, float]], arranged_w: float, local_w: float):
    """SSFLayout.Offset: chain = GetChildPosition of each step up to the ancestor (arranged units).
    Returns (x, y) in layout units, or None when the scale is unknown (not laid out)."""
    s = scale(arranged_w, local_w)
    if s <= 0.0:
        return None
    return (sum(p[0] for p in chain) / s, sum(p[1] for p in chain) / s)


def place_under(pos: tuple[float, float], abs_y: float | None, button_h: float, rows: int,
                inset: tuple[float, float]) -> tuple[float, float]:
    """DropdownListController.SSFPlaceUnder: translation of the list root (its anchor and margin are
    reset to the host's top left). pos = button in the host's space, abs_y = button in the menu's
    space (None if unknown), inset = margin of the list inside its root (left, top)."""
    lh = list_height(rows)
    top = pos[1] + button_h
    if abs_y is not None:
        top = pos[1] + (list_top(abs_y, button_h, lh) - abs_y)
    return (pos[0] - inset[0], top - inset[1])


# ---------------------------------------------------------------- toolbar width

GAP = 24.0
FILTER_W = 260.0
COUNT_RESERVE = 180.0
MIN_BOX_W = 220.0


# 0.4.35 (#189): expand / collapse all buttons
GROUP_BUTTON = 80.0
GROUP_PAIR_GAP = 8.0
GROUP_PAIR_W = 2 * GROUP_BUTTON + GROUP_PAIR_GAP


def box_width(max_w: float, wanted: float, sort_w: float | None, show_filters: bool, show_groups: bool = False) -> float:
    """SSFToolbar.FitWidth (max_w <= 0: no limit)."""
    if max_w <= 0.0:
        return wanted
    others = COUNT_RESERVE + GAP
    if sort_w is not None:
        others += sort_w + GAP
    if show_filters:
        others += FILTER_W + GAP
    if show_groups:
        others += GROUP_PAIR_W + GAP
    return min(wanted, max(MIN_BOX_W, max_w - others))


# ---------------------------------------------------------------- toolbar row on top of a list (0.4.1)

ROW_HEIGHT = 80.0
MIN_LIST_H = 100.0


def row_shift(above: float, below: float) -> float:
    """SSFRowMath.Shift: how far a toolbar row inserted above a list moves the list down."""
    return ROW_HEIGHT + max(above, 0.0) + max(below, 0.0)


def shrink_by(shift: float, free_below: float) -> float:
    """SSFRowMath.ShrinkBy: how much shorter the list gets so that its bottom edge stays."""
    return max(shift - max(free_below, 0.0), 0.0)


def shrunk(height: float, by: float) -> float:
    """SSFRowMath.Shrunk."""
    if by <= 0.0:
        return height
    return max(height - by, MIN_LIST_H)


def row_top_in_gap(gap: float, spacing: float) -> float:
    """SSFRowMath.RowTopInGap: the filter row's new top margin (-1 = no room)."""
    top = gap - ROW_HEIGHT - spacing
    if top < spacing:
        return -1.0
    return top


@dataclass
class Box:
    """A child of an ink vertical panel: name, own top margin, height, bottom margin."""
    name: str
    top: float
    height: float
    bottom: float = 0.0


def vstack(children: list[Box], child_top: float = 0.0) -> dict[str, tuple[float, float]]:
    """Layout of an ink vertical panel (child margin top added to each child's own top margin):
    name -> (top edge, bottom edge)."""
    y = 0.0
    out = {}
    for c in children:
        y += child_top + c.top
        out[c.name] = (y, y + c.height)
        y += c.height + c.bottom
    return out


# 2.51 layouts (crafting_main, fullscreen_vendor, quest_log, codex_shards, phone_quest_submenu_sms)
CRAFT_CHILD_TOP = 20.0
CRAFT_LIST_H = 1400.0
CRAFT_LIST_BOTTOM = 75.0
CRAFT_LIST_W = 1350.0
CRAFT_FILTER_H = 80.0 + 10.0  # filter toggles (140 x 80) + filtersRoot's child margin bottom
CRAFT_FILTER_CELL = 140.0 + 10.0  # toggle width + the group's child margin right
VENDOR_ROW_GAP = 117.0
VENDOR_SPACING = 16.0
QUEST_TOP = 20.0
SHARDS_GAP = 30.0
MESSAGES_GAP = 10.0
WARDROBE_GAP = 10.0


# ---------------------------------------------------------------- nested lists

MAX_NESTED = 20000


def nested_visible(is_header: bool, level_matched: bool, category_pass: bool, text_match: bool) -> bool:
    if not category_pass:
        return False
    if is_header:
        return level_matched
    return text_match


@dataclass
class NestedItem:
    level: int
    is_header: bool
    title: str = ""
    category: int = 0


def collect_levels(items: list[NestedItem], q: Query, category_ok) -> tuple[set[int], int, int]:
    """SSFCollectLevels: levels with a matching entry, matched and total entry counts."""
    levels: set[int] = set()
    matched = total = 0
    for it in items[:MAX_NESTED]:
        if it.is_header or not category_ok(it):
            continue
        total += 1
        if q.match_text(lower(it.title)):
            matched += 1
            levels.add(it.level)
    return levels, matched, total


def nested_filter(items: list[NestedItem], q: Query, category_ok, expanded: set[int],
                  default_collapsed: bool = True) -> list[NestedItem]:
    """Visible items: vanilla (VirtualNestedListDataView.FilterItem) without a search, SSF's rule
    with one."""
    if not q.has_search():
        return [it for it in items
                if (it.is_header or ((it.level in expanded) == default_collapsed)) and category_ok(it)]
    levels, _, _ = collect_levels(items, q, category_ok)
    out = []
    for it in items:
        text = (not it.is_header) and q.match_text(lower(it.title))
        if nested_visible(it.is_header, it.level in levels, category_ok(it), text):
            out.append(it)
    return out


def shown_groups(items: list[NestedItem], category_ok) -> list[int]:
    """SSFShownGroups: the levels of the headers that pass the category filter."""
    out: list[int] = []
    for it in items[:MAX_NESTED]:
        if it.is_header and category_ok(it) and it.level not in out:
            out.append(it.level)
    return out


def with_groups(levels: list[int], groups: list[int], contained: bool) -> list[int]:
    """SSFNested.WithGroups."""
    out = list(levels)
    for g in groups:
        if (g in out) != contained:
            if contained:
                out.append(g)
            else:
                out.remove(g)
    return out


def set_all_groups(items: list[NestedItem], q: Query, category_ok, levels: list[int], expand: bool,
                   default_collapsed: bool = True) -> list[int]:
    """SSFPane.SetAllGroups: refused while a search runs."""
    if q.has_search():
        return levels
    return with_groups(levels, shown_groups(items, category_ok), expand == default_collapsed)


def count_text(shown: int, total: int, nested: bool, searching: bool) -> str:
    if nested and not searching:
        return ""
    return f"{shown} / {total}"


# ---------------------------------------------------------------- cyberware chooser (0.3.0)

OWN_SORT_W = 380.0
CYBERWARE_MAX_W = 1120.0


def cyberware_bits(t: int, plus: int, iconic: bool, is_new: bool, higher_tier: bool, can_equip: bool,
                   for_sale: bool, enough_money: bool, buyback: bool) -> int:
    """SSFCyberwareRows.Build: the cached facet bits of a chooser entry."""
    bits = tier_bit(t)
    if plus > 0:
        bits |= bit(16)
    if iconic:
        bits |= bit(21)
    if is_new:
        bits |= bit(22)
    if higher_tier:
        bits |= bit(24)
    if can_equip:
        bits |= bit(25)
    if for_sale:
        bits |= bit(27)
        if enough_money or buyback:
            bits |= bit(28)
    else:
        bits |= bit(26) | bit(28)  # owned items count as affordable
    return bits


# ---------------------------------------------------------------- 0.4.0: item chooser, wardrobe, messages

CHOOSER_MAX_W = 1346.0
WARDROBE_MAX_W = 1374.0
MESSAGES_MAX_W = 1320.0
VANILLA_SORT_W = 432.0


def message_bits(unread: bool, quest: bool) -> int:
    """SSFMessageRows.Build: Unread = bit 25, Quest = bit 18."""
    bits = 0
    if unread:
        bits |= bit(25)
    if quest:
        bits |= bit(18)
    return bits


# ---------------------------------------------------------------- focus key window (0.4.6, issue #42)

FOCUS_TICK = 0.06
FOCUS_AFTER_RELEASE = 2
FOCUS_MAX_TICKS = 34
FOCUS_HARD_TICKS = 84  # 0.4.8: no release seen and the box not focused


def focus_window_done(released: bool, after_release: int, ticks: int, focused: bool = True) -> bool:
    """SSFFocusWindow.Done (0.4.8: the 2 s cap only while the box has the focus)."""
    if released and after_release >= FOCUS_AFTER_RELEASE:
        return True
    return ticks >= FOCUS_HARD_TICKS or (focused and ticks >= FOCUS_MAX_TICKS)


def ctrl_next(current: bool, is_ctrl_key: bool, pressed: bool, released: bool, flag: bool) -> bool:
    """SSFCtrlTrack.Next (0.4.8): only a release of the Ctrl key clears the state."""
    if is_ctrl_key:
        if pressed:
            return True
        if released:
            return False
        return current
    return current or flag


def focus_armed(needs_ctrl: bool, ctrl_down: bool) -> bool:
    """SSFFocusWindow.Armed."""
    return (not needs_ctrl) or ctrl_down


SELL_GRACE = 0.4


def sell_armed(needs_shift: bool, shift_down: bool) -> bool:
    """SSFSellWindow.Armed."""
    return (not needs_shift) or shift_down


def sell_active(armed: bool, down: bool, released_at: float, now: float) -> bool:
    """SSFSellWindow.Active."""
    if not armed:
        return False
    if down:
        return True
    return released_at > 0.0 and now >= released_at and now - released_at <= SELL_GRACE


def sell_quantity(stack: int) -> int:
    """SSFSellWindow.Quantity."""
    return max(stack, 1)


class FocusWindow:
    """Model of SSFToolbar.Focus / OnFocusCheck / OnFocusKeyReleased (the focus key window)."""

    def __init__(self) -> None:
        self.pending = False
        self.released = False
        self.after_release = 0
        self.ticks = 0
        self.focused = False
        self.requests = 0

    def press(self) -> None:
        if self.pending:
            return
        self.pending = True
        self.released = False
        self.after_release = 0
        self.ticks = 0
        self.request()

    def request(self) -> None:
        self.requests += 1
        self.focused = True

    def release(self) -> None:
        if self.pending:
            self.released = True

    def tick(self) -> None:
        if not self.pending:
            return
        self.ticks += 1
        if self.released:
            self.after_release += 1
        focused = self.focused
        if not focused:
            self.request()
        if focus_window_done(self.released, self.after_release, self.ticks, focused):
            self.pending = False


# ---------------------------------------------------------------- type order (0.4.8, issue #64)

TYPE_SIBLING = {48: 18, 63: 18, 42: 2, 45: 2, 49: 2, 55: 2, 56: 2, 74: 2, 14: 5}


def type_order(vanilla_order: int, item_type: int) -> int:
    """SSFTypeOrder.Of."""
    if vanilla_order <= 0:
        return 0
    order = vanilla_order
    if (order % 10000) // 100 == 0:
        order += TYPE_SIBLING.get(item_type, 0) * 100
    return order * 128 + max(0, min(item_type, 127))


def type_cmp(a_order: int, a_type: int, b_order: int, b_type: int) -> int:
    """SSFTypeOrder.Cmp (0.4.9): crafting / upgrade lists; 0 = vanilla's next keys decide."""
    a = type_order(a_order, a_type)
    b = type_order(b_order, b_type)
    if a <= 0 or b <= 0 or a == b:
        return 0
    return -1 if a < b else 1


def craft_type_less(a, b, vanilla_less) -> bool:
    """The CraftingDataView.SortItem wrap in Type mode: SSF's type blocks first, then vanilla."""
    c = type_cmp(a["order"], a["type"], b["order"], b["type"])
    if c != 0:
        return c < 0
    return vanilla_less(a, b)


# ---------------------------------------------------------------- focus key latch (0.4.9, issue #42)

FOCUS_LATCH_SECONDS = 0.5


def focus_latch_active(is_set: bool, set_at: float, now: float) -> bool:
    """SSFFocusLatch.Active."""
    return is_set and now >= set_at and now - set_at <= FOCUS_LATCH_SECONDS


FOCUS_TRACE_SECONDS = 1.5


def focus_latch_passes(is_mouse_left: bool) -> bool:
    """SSFFocusLatch.Passes (0.4.10): only mouse_left passes the set latch; F is bound to "click" too."""
    return is_mouse_left


def focus_trace_recent(is_set: bool, set_at: float, now: float) -> bool:
    """SSFFocusLatch.Recent (0.4.10): the after-the-key trace window."""
    return is_set and now >= set_at and now - set_at <= FOCUS_TRACE_SECONDS


class GuardModel:
    """Model of SSFService's focus key guard for one key stroke in a menu (needs Ctrl, Ctrl held).

    Events go through the guard hooks (item tile press / release, backpack release) and the
    global post callbacks; the tile queues an item event with the event's primary action,
    handled after the dispatch (SwallowItemAction). version 0.48 = the 0.4.8 guard, 0.49 = latch;
    latch_click = 0.4.10 (the latch blocks "click" too, only "mouse_left" passes). Item events with
    "click" reach the backpack's equip path (EquipItem: the UI flash of issue #42)."""

    def __init__(self, version: float, latch_click: bool = False) -> None:
        self.version = version
        self.latch_click = latch_click
        self.latch_at = None
        self.window = False
        self.open_posted = False
        self.queued: list[str] = []
        self.used: list[str] = []
        self.now = 0.0

    def latched(self) -> bool:
        return self.version >= 0.49 and self.latch_at is not None and focus_latch_active(True, self.latch_at, self.now)

    def note(self) -> None:
        if self.version >= 0.49:
            self.latch_at = self.now
            if not self.window:
                self.open_posted = True

    def hook(self, actions: set[str]) -> bool:
        """SwallowFocusKey (0.4.9) / the 0.4.8 focus key check. True = blocked."""
        if "SSFFocusSearch" in actions:
            self.note()
            return True
        if self.latched():
            if self.latch_click:
                if not focus_latch_passes("mouse_left" in actions):
                    return True
            elif "click" not in actions:
                return True
        return self.window

    def tile_release(self, actions: set[str], primary: str) -> None:
        if not self.hook(actions):
            self.queued.append(primary)

    def global_press(self, actions: set[str]) -> None:
        if "SSFFocusSearch" in actions:
            self.window = True
            self.note()

    def global_release(self, actions: set[str]) -> None:
        if "SSFFocusSearch" in actions and not self.window:
            self.note()

    def end_frame(self) -> None:
        """Queued item events are handled, then the deferred window open runs."""
        for action in self.queued:
            focus_key = action == "SSFFocusSearch"
            latch_blocks = self.latched() and (self.latch_click or action != "click")
            if focus_key or latch_blocks or self.window:
                continue
            self.used.append(action)
        self.queued.clear()
        if self.open_posted:
            self.open_posted = False
            self.window = True
        self.now += 1.0 / 60.0


# ---------------------------------------------------------------- search box offsets (0.4.8, issue #62)

def text_offsets_broken(offsets: list[float]) -> bool:
    """SSFTextOffsets.Broken: each character's right edge must grow."""
    prev = 0.0
    for o in offsets[:4096]:
        if o <= prev:
            return True
        prev = o
    return False


class CodewareBox:
    """Model of Codeware 1.22.0 TextInput + TextFlow + TextMeasurer for typed characters (char mode)."""

    def __init__(self, width_of) -> None:
        self.width_of = width_of
        self.text = ""
        self.offsets = [0.0]          # m_charOffsets, index 0 = 0
        self.caret = 0
        self.cache: dict[str, float] = {}
        self.measuring = None         # (char, position) while the async measure runs
        self.repaired_text = None

    def set_char_width(self, position: int, width: float) -> None:
        if self.offsets[position] < 0.0 and width > 0.0:
            self.offsets[position] = self.offsets[position - 1] + width
            for p in range(position + 1, len(self.text) + 1):
                if self.offsets[p] > 0.0:
                    self.offsets[p] += width

    def queue_measure(self, chars: list[tuple[str, int]]) -> None:
        if self.measuring is not None:
            return                    # dropped: the bug
        for i, (ch, pos) in enumerate(chars):
            if ch in self.cache:
                self.set_char_width(pos, self.cache[ch])
                continue
            self.measuring = (ch, pos, chars[i + 1:])
            return

    def type(self, ch: str) -> None:
        self.text = self.text[:self.caret] + ch + self.text[self.caret:]
        self.offsets.insert(self.caret + 1, -1.0)
        self.caret += 1
        self.queue_measure([(ch, self.caret)])

    def tick(self) -> None:
        if self.measuring is None:
            return
        ch, pos, rest = self.measuring
        w = self.width_of(ch)
        self.cache[ch] = w
        self.set_char_width(pos, w)
        self.measuring = None
        self.queue_measure(rest)

    def busy(self) -> bool:
        return self.measuring is not None

    def repair(self) -> bool:
        """SSFSearchInput.SSFRepairOffsets."""
        if not self.text or not text_offsets_broken(self.offsets[1:len(self.text) + 1]) or self.text == self.repaired_text:
            return False
        self.repaired_text = self.text
        self.offsets = [0.0] + [-1.0] * len(self.text)
        self.queue_measure([(c, i + 1) for i, c in enumerate(self.text)])
        return True

    def caret_offset(self) -> float:
        return self.offsets[self.caret] if 0 < self.caret <= len(self.text) else 0.0


# ---------------------------------------------------------------- measurer watchdog (0.4.9, issue #62)

MEASURE_STUCK_TICKS = 20


def measure_stuck(busy_ticks: int) -> bool:
    """SSFMeasureGuard.Stuck."""
    return busy_ticks >= MEASURE_STUCK_TICKS


def first_unknown(offsets: list[float]) -> int:
    """SSFMeasureGuard.FirstUnknown: 1-based position of the first unknown right edge, or 0."""
    for i, o in enumerate(offsets[:4096]):
        if o < 0.0:
            return i + 1
    return 0


def measure_estimate(font_size: int) -> float:
    """SSFMeasureGuard.Estimate."""
    return max(font_size, 10) * 0.25


class MeasuredBox:
    """Codeware 1.22.0 TextInput + TextMeasurer with the measurer's real busy rules, plus SSF's repair
    and (watchdog=True) the 0.4.9 watchdog. A character of width 0 never finishes its measure.

    Codeware: IsMeasuring() = busy and target position < target length; while it is true, typing,
    Backspace, Delete, the arrows, Home and End do nothing; Ctrl+A / X / V still act. MeasureChar
    (typing) has target position == target length, so it never counts as measuring."""

    FONT = 38

    def __init__(self, width_of, watchdog: bool) -> None:
        self.width_of = width_of
        self.watchdog = watchdog
        self.text = ""
        self.offsets = [0.0]
        self.caret = 0
        self.cache: dict[str, float] = {}
        self.target = None            # (text, position, length, single char) while the shadow is busy
        self.check = False
        self.repaired = None
        self.busy_ticks = 0
        self.busy_at = -1
        self.recoveries = 0

    # -- Codeware TextFlow / TextMeasurer
    def set_char_width(self, position: int, width: float) -> None:
        if position >= len(self.offsets):
            return                    # past the end: the script error of a stale measure
        if self.offsets[position] < 0.0 and width > 0.0:
            self.offsets[position] = self.offsets[position - 1] + width
            for p in range(position + 1, len(self.text) + 1):
                if self.offsets[p] > 0.0:
                    self.offsets[p] += width

    @staticmethod
    def char_of(target) -> str:
        text, pos, _, single = target
        return text if single else text[pos - 1]

    def run_cache(self) -> None:
        """MeasureWithCache: cached characters are measured at once."""
        while self.target is not None:
            text, pos, length, single = self.target
            ch = self.char_of(self.target)
            if ch not in self.cache:
                return
            self.set_char_width(pos, self.cache[ch])
            if pos >= length:
                self.target = None
            else:
                self.target = (text, pos + 1, length, single)

    def queue(self, text: str, position: int, length: int, single: bool = False) -> None:
        if self.target is not None:
            return                    # busy: the request is dropped
        self.target = (text, position, length, single)
        self.run_cache()

    def is_measuring(self) -> bool:
        return self.target is not None and self.target[1] < self.target[2]

    def measure_tick(self) -> None:
        if self.target is None:
            return
        text, pos, length, single = self.target
        ch = self.char_of(self.target)
        w = self.width_of(ch)
        if w < 0.01:
            return                    # waits for a width that never comes
        self.cache[ch] = w
        self.set_char_width(pos, w)
        self.target = None if pos >= length else (text, pos + 1, length, single)
        self.run_cache()

    # -- keys
    def type(self, ch: str) -> bool:
        self.check = True
        if self.is_measuring():
            return False
        self.text = self.text[:self.caret] + ch + self.text[self.caret:]
        self.offsets.insert(self.caret + 1, -1.0)
        self.caret += 1
        self.queue(ch, self.caret, self.caret, single=True)
        return True

    def left(self) -> bool:
        self.check = True
        if self.is_measuring() or self.caret == 0:
            return False
        self.caret -= 1
        return True

    def home(self) -> bool:
        self.check = True
        if self.is_measuring() or self.caret == 0:
            return False
        self.caret = 0
        return True

    def backspace(self) -> bool:
        self.check = True
        if self.is_measuring() or self.caret == 0:
            return False
        self.caret -= 1
        self.text = self.text[:self.caret] + self.text[self.caret + 1:]
        del self.offsets[self.caret + 1]
        return True

    def cut_all(self, ssf_waits: bool) -> bool:
        """Ctrl+A, Ctrl+X (Codeware does not wait for the measurer; SSF 0.4.9 does)."""
        self.check = True
        if ssf_waits and self.is_measuring():
            return False
        self.text, self.offsets, self.caret = "", [0.0], 0
        return True

    # -- SSF
    def repair(self) -> bool:
        """SSFRepairOffsets: TextFlow.SetText (all unknown), then MeasureAllChars."""
        if not self.text or not text_offsets_broken(self.offsets[1:len(self.text) + 1]) or self.text == self.repaired:
            return False
        self.repaired = self.text
        self.offsets = [0.0] + [-1.0] * len(self.text)
        self.queue(self.text, 1, len(self.text))
        return True

    def recover(self) -> None:
        """SSFRecoverMeasurer: a new measurer, an estimate for the first unknown, the rest measured."""
        self.recoveries += 1
        self.target = None
        self.cache = {}
        n = len(self.text)
        k = first_unknown(self.offsets[1:n + 1])
        if k > 0:
            self.set_char_width(k, measure_estimate(self.FONT))
            if k < n:
                self.queue(self.text, k + 1, n)

    def hold_tick(self) -> None:
        """SSFSearchInput.OnHoldTick, then the measurer's own tick."""
        if self.target is not None:
            if self.target[1] != self.busy_at:   # progress: a new position
                self.busy_at = self.target[1]
                self.busy_ticks = 0
            self.busy_ticks += 1
            if self.watchdog and measure_stuck(self.busy_ticks):
                self.busy_ticks = 0
                self.recover()
        else:
            self.busy_ticks = 0
            if self.check:
                self.check = False
                self.repair()
        self.measure_tick()

    def caret_offset(self) -> float:
        return self.offsets[self.caret] if 0 < self.caret <= len(self.text) else 0.0


# ---------------------------------------------------------------- search box room (0.4.6, issue #46)

def text_room(max_length: int, length: int, selected: int) -> int:
    """SSFTextRoom.Room: the selection is replaced, so it counts as free."""
    return max(0, max_length - (length - max(0, min(selected, length))))


class TextBox:
    """Model of SSFSearchInput.ProcessInputEvent on top of Codeware's TextInput (characters and paste)."""

    def __init__(self, max_length: int) -> None:
        self.max = max_length
        self.text = ""
        self.caret = 0
        self.sel: tuple[int, int] | None = None

    def select_all(self) -> None:
        self.sel = (0, len(self.text))
        self.caret = 0

    def _delete_selection(self) -> None:
        a, b = self.sel
        self.text = self.text[:a] + self.text[b:]
        self.caret = a
        self.sel = None

    def type(self, ch: str, fixed: bool = True) -> None:
        if fixed and len(self.text) == self.max and self.sel and self.sel[0] != self.sel[1]:
            self._delete_selection()
        if len(self.text) == self.max:  # Codeware: IsFull -> nothing
            return
        if self.sel and self.sel[0] != self.sel[1]:
            self._delete_selection()
        self.text = self.text[:self.caret] + ch + self.text[self.caret:]
        self.caret += 1
        self.sel = None

    def paste(self, clip: str, fixed: bool = True) -> None:
        selected = (self.sel[1] - self.sel[0]) if self.sel else 0
        room = text_room(self.max, len(self.text), selected)
        if fixed and len(clip) > room and room > 0:
            clip = clip[:room]
        if self.sel and self.sel[0] != self.sel[1]:
            self._delete_selection()
        if len(self.text) + len(clip) > self.max:  # Codeware: InsertTextAt refuses
            return
        self.text = self.text[:self.caret] + clip + self.text[self.caret:]
        self.caret += len(clip)


# ---------------------------------------------------------------- journal overlay fit (0.4.6, issue #43)

def tab_gap(measured: float) -> float:
    """SSFToolbar.TabGap."""
    return measured if 0.0 <= measured <= 100.0 else 24.0


def overlay_fit_width(toolbar_right: float, tabs_right: float, gap: float, fallback: float) -> float:
    """SSFToolbar.OverlayFitWidth."""
    room = toolbar_right - tabs_right - tab_gap(gap)
    if tabs_right <= 0.0 or toolbar_right <= tabs_right or room < 300.0 or room > 1600.0:
        return fallback
    return room


def overlay_shift(button_width: float, tab_gap_: float) -> float:
    """SSFToolbar.OverlayShift (0.4.8, issue #43): gap after the [D] hint about one type button wide."""
    if button_width < 40.0 or button_width > 600.0:
        return 150.0
    return min(400.0, max(0.0, button_width - tab_gap_))


def overlay_box_height(button_height: float) -> float:
    """SSFToolbar.OverlayBoxHeight."""
    return button_height if 40.0 <= button_height <= 120.0 else 80.0


def overlay_dy(current: float, button_top: float, box_top: float) -> float:
    """SSFToolbar.OverlayDy."""
    d = button_top - box_top
    if abs(d) < 1.0 or abs(current + d) > 100.0:
        return current
    return current + d


def overlay_margin_at(row_height: float, right: float, h: float, dy: float) -> tuple[float, float, float, float]:
    """SSFToolbar.OverlayMarginAt: (left, top, right, bottom)."""
    return (0.0, -(row_height + h) * 0.5 + dy, right, (row_height - h) * 0.5 - dy)


# ---------------------------------------------------------------- Find-EX: only the search steps aside (0.4.33, issue #186)

CLEAN_VIEWS = ("Backpack", "Vendor", "Stash", "ItemChooser")
FINDEX_VIEWS = ("Crafting", "Quests", "Codex", "Shards")


def conflict_of(view: str, clean: bool, findex: bool) -> int:
    """SSFConflictOf: 1 = Clean Inventory, 2 = Find-EX, 0 = none."""
    if view in CLEAN_VIEWS:
        return 1 if clean else 0
    return 2 if view in FINDEX_VIEWS and findex else 0


def keeps_without_search(conflict: int, view: str) -> bool:
    """SSFKeepsWithoutSearch."""
    return conflict == 2 and view == "Crafting"


def view_active(view: str, clean: bool, findex: bool, step_aside: bool) -> bool:
    """SSFService.IsViewActive with the mod and the screen switched on."""
    conflict = conflict_of(view, clean, findex)
    return keeps_without_search(conflict, view) if conflict and step_aside else True


def keeps_search(conflict: int, upgrade_tab: bool) -> bool:
    """SSFKeepsSearch."""
    return conflict == 0 or (conflict == 2 and upgrade_tab)


def search_allowed(view: str, clean: bool, findex: bool, step_aside: bool, switch: bool = True,
                   upgrade_tab: bool = False) -> bool:
    """SSFService.SearchAllowed."""
    return switch and (keeps_search(conflict_of(view, clean, findex), upgrade_tab) or not step_aside)


# ---------------------------------------------------------------- toolbar offset X / Y (0.4.31, issue #183)

Margin = tuple[float, float, float, float]   # (left, top, right, bottom)


def offset_margin(base: Margin, x: float, y: float) -> Margin:
    """SSFToolbar.OffsetMargin: a panel child moved without taking more or less room."""
    left, top, right, bottom = base
    return (left + x, top + y, right - x, bottom - y)


def offset_canvas_margin(base: Margin, x: float, y: float, right_anchored: bool) -> Margin:
    """SSFToolbar.OffsetCanvasMargin: a canvas child, moved on the sides its anchor is placed by."""
    left, top, right, bottom = base
    if right_anchored:
        return (left, top + y, right - x, bottom)
    return (left + x, top + y, right, bottom)


# ---------------------------------------------------------------- tooltip meta text (0.4.6, issues #41 / #45)

def no_trail_zeros(s: str) -> str:
    """The game's NoTrailZeros (assumed: drop trailing zeros after the point, then the point)."""
    if "." in s:
        s = s.rstrip("0").rstrip(".")
    return s


def prec(v: float, decimals: int) -> str:
    """FloatToStringPrec."""
    return f"{v:.{max(decimals, 0)}f}"


def tip_number(v: float) -> str:
    """SSFTipFormat.Number."""
    if v != v:
        return "0"
    return no_trail_zeros(prec(v, 2))


def tip_kind(key: str) -> str:
    return key.split("_", 1)[0] if "_" in key else ""


def tip_index(key: str) -> int:
    if "_" not in key:
        return -1
    try:
        return int(key.split("_", 1)[1])
    except ValueError:
        return -1


def tip_param(inner: str, floats=(), ints=(), names=(), stats=(), stat_names=()) -> str:
    """SSFTooltipText.Param (names already localized here)."""
    key = inner.split(",", 1)[0] if "," in inner else inner
    kind, index = tip_kind(key), tip_index(key)
    if index < 0:
        return ""
    if kind == "float":
        return tip_number(floats[index]) if index < len(floats) else ""
    if kind == "int":
        return str(ints[index]) if index < len(ints) else ""
    if kind == "name":
        return names[index] if index < len(names) else ""
    if kind == "stat":
        if index < len(stats):
            return tip_number(stats[index])
        if len(stats) == 0 and index < len(stat_names):
            return stat_names[index]
    return ""


def tip_format(template: str, max_placeholders: int = 16, **values) -> str:
    """SSFTooltipText.Format."""
    if "{" not in template:
        return template
    out, rest, guard = "", template, 0
    while guard < max_placeholders:
        guard += 1
        if "{" not in rest:
            break
        before, after = rest.split("{", 1)
        out += before
        if "}" not in after:
            out += "{"
            rest = after
            break
        inner, rest = after.split("}", 1)
        out += tip_param(inner, **values)
    return out + rest


def is_empty_stat(value: float, round_value: bool) -> bool:
    if round_value:
        return round(abs(value)) <= 0
    return abs(value) <= 0.001


def stat_value(value: float, by100: bool, flip_negative: bool, round_value: bool, plus: bool, percent: bool,
               decimals: int, is_damage: bool) -> str:
    """SSFTipFormat.StatValue (ItemTooltipStatController.SetData)."""
    current = value * 100.0 if by100 else value
    if flip_negative:
        current = abs(current)
    shown = abs(current) if plus else current
    text = ""
    if abs(current) >= 0.001:
        text = str(round(shown)) if round_value else no_trail_zeros(prec(shown, decimals))
    if is_damage:
        text = prec(current * 0.9, 0) + "-" + prec(current * 1.1, 0)
    out = ("-" if current < 0.0 else "+") if plus else ""
    out += text
    if percent:
        out += "%"
    return out


# ---------------------------------------------------------------- crafting panel reset (0.4.7, issue #47)

def craft_reset_is_stale(previews: int, previews_at_craft: int) -> bool:
    """SSFCraftResetIsStale: vanilla's DelayedReset (armed in CraftItem) is dropped once a recipe preview was
    opened after the craft."""
    return previews != previews_at_craft


# ---------------------------------------------------------------- food and alcohol buttons (issues #71, #176)

CONSUMABLES = 3
ALL_ITEMS = 14
BUYBACK = 13
PILL, FOOD, ALCOHOL = 0, 1, 2
ROW_VALUES = {PILL: CONSUMABLES, FOOD: 50, ALCOHOL: 51}
MAX_PER_LINE = 9


def part_of(food: bool, alcohol: bool, split_food: bool, split_alcohol: bool) -> int:
    """SSFFoodSplit.PartOf."""
    if alcohol and split_alcohol:
        return ALCOHOL
    return FOOD if food and split_food else PILL


def part_keeps(split: bool, filter_: int, active: int, part: int) -> int:
    """SSFFoodSplit.Keeps: 1 keep, 0 drop, -1 the game's verdict stands."""
    if not split or filter_ != CONSUMABLES:
        return -1
    return 1 if active == part else 0


def part_bit(part: int) -> int:
    """SSFFoodSplit.Bit."""
    return {ALCOHOL: 4, FOOD: 2}.get(part, 1)


def part_first(parts: int) -> int:
    """SSFFoodSplit.First: the part of the button the game itself makes."""
    if parts == 0 or parts & 1:
        return PILL
    return FOOD if parts & 2 else ALCOHOL


def part_resolve(wanted: int, parts: int) -> int:
    """SSFFoodSplit.Resolve: the picked part, or the next one when its last item is gone."""
    if parts == 0 or parts & part_bit(wanted):
        return wanted
    if wanted == ALCOHOL and parts & 2:
        return FOOD
    return part_first(parts)


def part_insert_index(previous_index: int, count: int) -> int:
    """SSFFoodSplit.InsertIndex."""
    if previous_index < 0 or previous_index + 1 >= count:
        return -1
    return previous_index + 1


def row_part(value: int) -> int:
    """SSFFoodSplit.RowPart: -1 = another filter."""
    return {51: ALCOHOL, 50: FOOD, CONSUMABLES: PILL}.get(value, -1)


def row_lines(count: int, per_line: int) -> int:
    """SSFFoodSplit.Lines."""
    return (count + per_line - 1) // per_line if per_line > 0 else 0


def row_per_line(vanilla: int, before: int, count: int, free: bool) -> int:
    """SSFFoodSplit.PerLine."""
    if not free or vanilla <= 0 or count <= before:
        return vanilla
    lines = max(1, row_lines(before, vanilla))
    n = vanilla
    while n < MAX_PER_LINE and row_lines(count, n) > lines:
        n += 1
    return n


def split_consumables(filters: list, parts: int) -> list:
    """ItemCategoryFliterManager.SSFSplitConsumables."""
    if CONSUMABLES not in filters or parts == 0:
        return list(filters)
    at = filters.index(CONSUMABLES)
    values = [ROW_VALUES[p] for p in (PILL, FOOD, ALCOHOL) if parts & part_bit(p)]
    return filters[:at] + values + filters[at + 1:]


def resolve_row(last: int, parts: int, bought: int = 0) -> int:
    """FullscreenVendorGameController.SSFResolveRow."""
    part = row_part(last)
    if part < 0 or parts == 0:
        return last
    if part == PILL and bought > 0:
        part = bought
    return ROW_VALUES[part_resolve(part, parts)]


def part_extra(parts: int) -> int:
    """SSFFoodSplit.Extra: the buttons SSF adds to the game's consumables button."""
    return max(sum(1 for p in (PILL, FOOD, ALCOHOL) if parts & part_bit(p)) - 1, 0)


class ConsumableRows:
    """A data view with SSF's pane: the game's filter value, the pane's part and the shown rows.

    items: (name, category, food, alcohol[, buyback])."""

    def __init__(self, items, split_food=True, split_alcohol=True):
        self.items = list(items)
        self.split_food, self.split_alcohol = split_food, split_alcohol
        self.split = split_food or split_alcohol
        self.filter = ALL_ITEMS
        self.part = PILL
        self.shown = []
        self.run_filter()

    @staticmethod
    def buyback(item) -> bool:
        return len(item) > 4 and item[4]

    def part_of(self, item) -> int:
        return part_of(item[2], item[3], self.split_food, self.split_alcohol)

    def game_keeps(self, item) -> bool:
        if self.buyback(item):
            return self.filter == BUYBACK
        return self.filter in (ALL_ITEMS, item[1])

    def run_filter(self):
        self.shown = [i[0] for i in self.items if self.game_keeps(i)
                      and part_keeps(self.split, self.filter, self.part, self.part_of(i)) != 0]

    def parts(self) -> int:
        """SSFPane.PresentParts."""
        mask = 0
        for i in self.items:
            if i[1] == CONSUMABLES and not self.buyback(i):
                mask |= part_bit(self.part_of(i))
        return mask

    def set_filter_type(self, value: int):
        """The game's SetFilterType: filters only when the value changes."""
        if self.filter != value:
            self.filter = value
            self.run_filter()


class BackpackPartModel(ConsumableRows):
    """The backpack: the buttons as (game value, part) in order, the saved filter, the wanted part.

    The game refilters only when its filter value changes; SSF asks the toolbar to refilter otherwise."""

    def __init__(self, items, split_food=True, split_alcohol=True):
        super().__init__(items, split_food, split_alcohol)
        self.wanted = PILL
        self.saved = ALL_ITEMS
        self.refilter_requested = False
        self.populate()

    def populate(self):
        """PopulateInventory: the source is reset (filter pass), then the buttons spawn."""
        self.run_filter()
        self.buttons = []
        self.active = None
        for cat in sorted({i[1] for i in self.items}) + [ALL_ITEMS]:
            if cat != CONSUMABLES or not self.split:
                self.buttons.append((cat, PILL))
                if cat == self.saved:
                    self.active = (cat, PILL)
                    self.set_filter_type(cat)
            else:
                parts = self.parts()
                part = part_resolve(self.wanted, parts)
                refilter = part != self.part
                self.part = part
                self.buttons += [(cat, p) for p in (PILL, FOOD, ALCOHOL) if parts & part_bit(p)]
                if cat == self.saved:
                    self.active = (cat, part)
                    self.set_filter_type(cat)
                self.refilter_requested = self.refilter_requested or refilter

    def click(self, value: int, part: int = PILL, fixed: bool = True):
        same = self.filter == value
        changed = False
        if self.split and value == CONSUMABLES:
            changed = self.part != part
            self.part = self.wanted = part
        self.saved, self.active = value, (value, part)
        self.set_filter_type(value)
        if same and changed and fixed:
            self.refilter_requested = True

    def timer(self):
        if self.refilter_requested:
            self.refilter_requested = False
            self.run_filter()


class TradeRowModel(ConsumableRows):
    """One pane of the vendor or stash screen: the filter manager's list and the remembered last filter."""

    def __init__(self, items, split_food=True, split_alcohol=True, all_first=False):
        super().__init__(items, split_food, split_alcohol)
        self.all_first = all_first
        self.last = ALL_ITEMS
        self.populate()

    def set_filter_type(self, value: int):
        """BackpackDataView.SetFilterType with SSF's wrap."""
        part = row_part(value) if self.split else -1
        if part < 0:
            super().set_filter_type(value)
            return
        refilter = part != self.part and self.filter == CONSUMABLES
        self.part = part
        super().set_filter_type(CONSUMABLES)
        if refilter:
            self.run_filter()

    def populate(self, bought: int = 0):
        self.run_filter()                               # source.Reset
        cats = sorted({i[1] for i in self.items if not self.buyback(i)})
        if any(self.buyback(i) for i in self.items):
            cats.append(BUYBACK)
        self.values = [ALL_ITEMS] + cats if self.all_first else cats + [ALL_ITEMS]
        if self.split:
            parts = self.parts()
            self.values = split_consumables(self.values, parts)
            self.last = resolve_row(self.last, parts, bought)
        if self.last not in self.values:
            self.last = self.values[0]
        self.set_filter_type(self.last)

    def click(self, value: int):
        self.last = self.values[self.values.index(value)]   # the group's index, looked up in the manager
        self.set_filter_type(self.last)


# ---------------------------------------------------------------- 0.4.11: weapon slot chooser (issue #72)

# gamedataWeaponEvolution (2.51): Blade 0, Blunt 1, None 2, Power 3, Smart 4, Tech 5, Throwable 6, Count 7, Invalid 8
EVO_BLADE, EVO_BLUNT, EVO_NONE, EVO_POWER, EVO_SMART, EVO_TECH, EVO_THROWABLE, EVO_COUNT, EVO_INVALID = range(9)

# SSFWeaponTypes.Keys: Power, Tech, Smart, Blade, Throwable, Blunt (key = evolution + 1; 0.4.13: Blade, Blunt)
WEAPON_TYPE_KEYS = [EVO_POWER + 1, EVO_TECH + 1, EVO_SMART + 1, EVO_BLADE + 1, EVO_THROWABLE + 1, EVO_BLUNT + 1]
WEAPON_TYPE_PARTS = {EVO_POWER + 1: "ico_power", EVO_TECH + 1: "ico_tech-1", EVO_SMART + 1: "ico_smart",
                     EVO_THROWABLE + 1: "ico_throwables", EVO_BLADE + 1: "ico_blades", EVO_BLUNT + 1: "ico_blunt"}
WEAPON_TYPE_LABELS = {EVO_POWER + 1: "Gameplay-RPG-Gameplay-PowerWeaponName",
                      EVO_TECH + 1: "Gameplay-RPG-Gameplay-TechWeaponName",
                      EVO_SMART + 1: "Gameplay-RPG-Gameplay-SmartWeaponName",
                      EVO_THROWABLE + 1: "Gameplay-RPG-Gameplay-ThrowableWeaponName",
                      EVO_BLADE + 1: "Gameplay-RPG-Gameplay-BladeWeaponName",
                      EVO_BLUNT + 1: "Gameplay-RPG-Gameplay-BluntWeaponName"}
WEAPON_TYPE_ATLAS = "base\\gameplay\\gui\\common\\icons\\atlas_common.inkatlas"


def weapon_type_key(evolution: int) -> int:
    """SSFWeaponTypes.Key."""
    if evolution < 0 or evolution > 6 or evolution == EVO_NONE:
        return 0
    return evolution + 1


# SSFWeaponTypes.BladeItem / BluntItem (gamedataItemType names, 0.4.13)
BLADE_ITEM_TYPES = {"Wea_Knife", "Wea_Katana", "Wea_Machete", "Wea_LongBlade", "Wea_ShortBlade", "Wea_Sword", "Wea_Axe"}
BLUNT_ITEM_TYPES = {"Wea_Hammer", "Wea_OneHandedClub", "Wea_TwoHandedClub"}


def weapon_type_keys_of(evolution: int, item_type: str = "") -> list:
    """SSFWeaponTypes.KeysOf (0.4.13): the evolution's key plus Blade / Blunt by item type."""
    keys = []
    own = weapon_type_key(evolution)
    if own > 0:
        keys.append(own)
    if item_type in BLADE_ITEM_TYPES and own != EVO_BLADE + 1:
        keys.append(EVO_BLADE + 1)
    if item_type in BLUNT_ITEM_TYPES and own != EVO_BLUNT + 1:
        keys.append(EVO_BLUNT + 1)
    return keys


def weapon_type_keeps(picked: int, row_keys) -> bool:
    """SSFWeaponTypes.Keeps (0.4.13: a row has a list of keys)."""
    return picked <= 0 or picked in row_keys


def weapon_type_applies(picked: int, category_is_all: bool) -> bool:
    """SSFWeaponTypes.Applies (0.4.12): the type filters only while its tab is the selected one."""
    return picked > 0 and category_is_all


# SSFWeaponTypes.IconScale (0.4.12): the 78 px hexagons down to about the game's 60 px glyphs
WEAPON_TYPE_ICON_SCALE = 0.72

# ItemFilterCategory (2.51)
CAT_RANGED, CAT_MELEE, CAT_CLOTHES, CAT_CONSUMABLES, CAT_GRENADES, CAT_MODS, CAT_ATTACHMENTS = range(7)
CAT_ALL, CAT_INVALID = 14, -1


def weapon_tab_rank(category: int, key: int) -> int:
    """SSFWeaponTypes.TabRank: Ranged > Power > Tech > Smart > Melee > Blade > Throwable > Blunt > others."""
    ranks = {EVO_POWER + 1: 1, EVO_TECH + 1: 2, EVO_SMART + 1: 3, EVO_BLADE + 1: 5, EVO_THROWABLE + 1: 6,
             EVO_BLUNT + 1: 7}
    if key in ranks:
        return ranks[key]
    if key > 0:
        return 8
    if category == CAT_RANGED:
        return 0
    if category == CAT_MELEE:
        return 4
    return 8


def weapon_tab_order(ranks: list) -> list:
    """SSFWeaponTypes.TabOrder: stable insertion sort, indices into ranks (at most 64)."""
    order = []
    for i in range(min(len(ranks), 64)):
        at = len(order)
        while at > 0 and ranks[order[at - 1]] > ranks[i]:
            at -= 1
        order.insert(at, i)
    return order


def reorder_children(children: list, order: list) -> list:
    """SSFOrderTabs: ReorderChild(children[order[pos]], pos) for pos = 0, 1, ... on a live list."""
    live = list(children)
    wanted = [children[i] for i in order]
    for pos, w in enumerate(wanted):
        live.remove(w)
        live.insert(pos, w)
    return live


def weapon_type_shown(key: int, present: bool, picked: int) -> bool:
    """SSFWeaponTypes.Shown."""
    return present or (key > 0 and key == picked)


def weapon_type_nav_index(current: int, count: int, next_: bool) -> int:
    """SSFWeaponTypes.NavIndex."""
    if count <= 0:
        return 0
    if current < 0 or current >= count:
        return 0 if next_ else count - 1
    if next_:
        return current + 1 if current < count - 1 else 0
    return current - 1 if current > 0 else count - 1


CHOOSER_GAP = 15.0
CHOOSER_VANILLA_GAP = 90.0
CHOOSER_ROW_HEIGHT = 80.0


def chooser_lift(gap: float = CHOOSER_GAP) -> float:
    """SSFChooserGaps.Lift."""
    return max(0.0, 2.0 * gap + CHOOSER_ROW_HEIGHT - CHOOSER_VANILLA_GAP)


class ChooserColumnModel:
    """The chooser's vertical panel: filter row (top margin), SSF's row, the item grid (top margin).

    Returns the top of each part (layout units, the column's top = 0)."""

    def __init__(self, filter_row_height: float, row_top: float = 0.0):
        self.filter_row_height = filter_row_height
        self.row_top = row_top

    def vanilla(self) -> dict:
        grid = self.row_top + self.filter_row_height + CHOOSER_VANILLA_GAP
        return {"filters": self.row_top, "grid": grid}

    def with_toolbar(self, gap: float = CHOOSER_GAP) -> dict:
        filters = self.row_top - chooser_lift(gap)
        toolbar = filters + self.filter_row_height + gap
        grid = toolbar + CHOOSER_ROW_HEIGHT + gap
        return {"filters": filters, "toolbar": toolbar, "grid": grid}


class ChooserTypeModel:
    """The weapon slot chooser as one row of tabs (0.4.12): the game's category (None = All), SSF's picked type,
    the selected tab and the shown rows.

    items: (name, category, evolution[, item type]); category 'ranged' / 'melee' / 'mod'."""

    def __init__(self, items):
        self.items = items
        self.category = None
        self.picked = 0

    def buttons(self) -> list:
        present = {k for it in self.items if it[1] != "mod" for k in weapon_type_keys_of(it[2], *it[3:])}
        return [k for k in WEAPON_TYPE_KEYS if weapon_type_shown(k, k in present, self.picked)]

    def click(self, key: int):
        """SSFSelectWeaponType: a type tab; the game's category becomes All."""
        self.picked = key
        self.category = None

    def click_game(self, category: str):
        """The game's tab (SetActiveFilterController): its category; SSF's type stays in the pane but no longer
        applies, and the next refresh drops it."""
        self.category = category

    def refresh(self):
        """UpdateAvailableItems: a type left over from a game tab is dropped; SSF's selected tab stays."""
        if self.picked > 0 and self.category is not None:
            self.picked = 0

    def selected(self):
        if weapon_type_applies(self.picked, self.category is None):
            return ("type", self.picked)
        return ("game", self.category)

    def shown(self) -> list:
        out = []
        applies = weapon_type_applies(self.picked, self.category is None)
        for name, cat, evo, *rest in self.items:
            if self.category is not None and cat != self.category:
                continue
            row_keys = weapon_type_keys_of(evo, *rest) if cat != "mod" else []
            if applies and not weapon_type_keeps(self.picked, row_keys):
                continue
            out.append(name)
        return out


# ---------------------------------------------------------------- 0.4.11: Database filter tooltips (issue #73)

CODEX_TIP_LABELS = {1: "LocKey#20218", 2: "LocKey#20667", 3: "Locations", 4: "LocKey#53713"}


def codex_tip_label(category: int) -> str:
    """SSFCodexTips.Label: CodexCategoryType Database 1, Characters 2, Locations 3, Tutorials 4."""
    return CODEX_TIP_LABELS.get(category, "")


# 0.4.14: 2 units (owner's in-game comparison with the backpack's tab tooltip; 0.4.12: 0)
# 0.4.16: 1 unit (pixel comparison: 0 overlapped the button's frame line by 1 px, 2 left a 1 px seam)
# 0.4.18: 0, the game's attachment (the owner's pixel-grid zoom still showed a 1 px seam at 1)
CODEX_TIP_GAP = 0.0
# 0.4.18: filter1_fg (atlas_shapes_sync, 4K) steps its top edge down 5 px after the notch; the right section
# starts there, and the tooltip spans from it to the button's bottom
CODEX_TIP_STEP_DOWN = 5.0
CODEX_TIP_LINE = 54.0

# the library item of the game's filter-tab tooltips (backpack / item chooser manager index 0, 2.51)
CODEX_TIP_ITEM = "descriptionTooltipV3"


def codex_tip_place(button_pos, root_pos, inverse_scale: float, button_width: float):
    """SSFCodexTips.Place (0.4.12): global (screen pixel) positions -> the root's layout units."""
    inv = inverse_scale if inverse_scale > 0.0 else 1.0
    return ((button_pos[0] - root_pos[0]) * inv + button_width + CODEX_TIP_GAP,
            (button_pos[1] - root_pos[1]) * inv + CODEX_TIP_STEP_DOWN)


def codex_tip_height(row_height: float) -> float:
    """SSFCodexTips.TipHeight: right section top (button top + step) to the button's bottom."""
    return row_height - CODEX_TIP_STEP_DOWN


def codex_row_height(row_desired: float, button_height: float) -> float:
    """SSFCodexTips.RowHeight."""
    h = max(row_desired, button_height)
    return h if 40.0 <= h <= 160.0 else button_height


def codex_pad_margin(target: float, line: float) -> float:
    """SSFCodexTips.PadMargin: the vertical panel's top / bottom margin for a box `target` tall."""
    l = line if 30.0 <= line <= 60.0 else CODEX_TIP_LINE
    return (target - l) / 2.0 - 10.0


def codex_box_height(pad: float, line: float) -> float:
    """descriptionTooltipV3 box height: panel margins + label top margin 10 + line + child margin 10."""
    return pad + 10.0 + line + 10.0 + pad


# ---------------------------------------------------------------- 0.4.14: Database filter button look (issue #73)

# 0.4.17: the backpack's FilterButton.* values (backpack_style.inkstyle, 2.51) painted per state on the codex
# button, which keeps its own codex_style (0.4.14-0.4.16 swapped in backpack_style, whose values the codex menu
# does not load itself). state -> part -> (MainColors path, opacity)
CODEX_LOOK_PAINT = {
    "Default": {"background": ("MainColors.Fullscreen_PrimaryBackgroundDarkest", 0.61),
                "interaction": ("MainColors.Red", 0.0), "frame": ("MainColors.Red", 0.07074),
                "icon": ("MainColors.Red", 1.0)},
    "Hover": {"background": ("MainColors.Fullscreen_PrimaryBackgroundDarkest", 0.61),
              "interaction": ("MainColors.Red", 0.0063), "frame": ("MainColors.Red", 1.0),
              "icon": ("MainColors.Red", 1.0)},
    "Active": {"background": ("MainColors.Blue", 0.03), "interaction": ("MainColors.Red", 0.0002),
               "frame": ("MainColors.Blue", 1.0), "icon": ("MainColors.Blue", 1.0)},
}

# backpack_style.inkstyle FilterButton.* as extracted (state overrides on top of Default)
BACKPACK_FILTER_STYLE = {
    "Default": {"backgroundColor": "MainColors.Fullscreen_PrimaryBackgroundDarkest", "backgroundOpacity": 0.61,
                "interactionBackgroundColor": "MainColors.Red", "interactionBackgroundOpacity": 0.0,
                "frameColor": "MainColors.Red", "frameOpacity": 0.07074, "iconColor": "MainColors.Red"},
    "Hover": {"interactionBackgroundOpacity": 0.0063, "frameOpacity": 1.0},
    "Active": {"interactionBackgroundOpacity": 0.0002, "frameOpacity": 1.0, "backgroundOpacity": 0.03,
               "frameColor": "MainColors.Blue", "iconColor": "MainColors.Blue", "backgroundColor": "MainColors.Blue"},
}


def backpack_filter_value(state: str, prop: str):
    return BACKPACK_FILTER_STYLE[state].get(prop, BACKPACK_FILTER_STYLE["Default"][prop])


def codex_look_state(hovered: bool, toggled: bool) -> str:
    """SSFCodexLook.State: the backpack's rule (BackpackFilterButtonController), selected wins over hover."""
    if toggled:
        return "Active"
    return "Hover" if hovered else "Default"


def codex_vanilla_state(hovered: bool, toggled: bool) -> str:
    """CodexFilterButtonController.UpdateState (2.51): hover wins over selected."""
    if hovered:
        return "Hover"
    return "Active" if toggled else "Default"


# ---------------------------------------------------------------- 0.4.15: backpack toolbar gaps (#77)
ICON_GAP = 8.0
ICON_BUTTON_W = 140.0


def icon_gap_of(pitch: float) -> float:
    """SSFToolbar.IconGapOf."""
    g = pitch - ICON_BUTTON_W
    return g if 0.0 <= g <= 40.0 else ICON_GAP


# ---------------------------------------------------------------- 0.4.32: backpack toolbar without room (#183)
# backpack.inkwidget (4K layout units): the header canvas is 2720 wide at every resolution; in the category row the
# button grid has the size rule Stretch, the toolbar a fixed size.
BACKPACK_ROW_W = 2720.0
BACKPACK_ROW_LEFT = 889.2857
FILTER_W = 260.0
BACKPACK_SORT_W = 432.0


def row_room(row_width: float, buttons: int, pitch: float) -> float:
    """SSFToolbar.RowRoom."""
    return row_width - max(buttons, 0) * pitch


def row_needs(box: bool, sort_width: float, filters: bool, gap: float) -> float:
    """SSFToolbar.RowNeeds."""
    w = COUNT_RESERVE
    if box:
        w += MIN_BOX_W + gap
    if sort_width > 0.0:
        w += sort_width + gap
    if filters:
        w += FILTER_W + gap
    return w


def own_row_top(list_found: bool) -> float:
    """SSFToolbar.OwnRowTop."""
    return 14.0 if list_found else 4.0


OWN_ROW_PUSH = 20.0


def own_row_push_for(current: float, gap: float) -> float:
    """SSFToolbar.OwnRowPushFor."""
    if gap >= 8.0 or gap < -200.0:
        return current
    return min(200.0, current + 12.0 - gap)


def row_overlaps(distance: float) -> bool:
    """SSFToolbar.Overlaps: distance = the last game button's left edge to the toolbar's left edge."""
    return distance < ICON_BUTTON_W - 1.0


class BackpackRow:
    """The category row as the game lays it out (a fixed child after a Stretch child ends at the row's right end, its
    left margin only takes room from the Stretch child) and SSFToolbar.FitButtons on top of it."""

    def __init__(self, box: bool = True, filters: bool = True, wanted: float = 450.0, gap: float = ICON_GAP):
        self.box, self.filters, self.wanted, self.gap = box, filters, wanted, gap
        self.own_row, self.capturing, self.fitted, self.width = False, False, 0, wanted

    def toolbar_width(self) -> float:
        w = BACKPACK_SORT_W + self.gap + COUNT_RESERVE
        w += self.width + self.gap if self.box else 0.0
        return w + (FILTER_W + self.gap if self.filters else 0.0)

    def fit_width(self, room: float) -> None:
        """SSFToolbar.FitWidth."""
        others = COUNT_RESERVE + self.gap + BACKPACK_SORT_W + self.gap + (FILTER_W + self.gap if self.filters else 0.0)
        self.width = min(self.wanted, max(MIN_BOX_W, room - others))

    def fit_buttons(self, count: int) -> None:
        if count <= 0:
            return
        if self.own_row:
            self.fitted = count
            return
        room = row_room(BACKPACK_ROW_W, count, ICON_BUTTON_W + self.gap)
        if room < row_needs(self.box, BACKPACK_SORT_W, self.filters, self.gap):
            if self.capturing:
                return
            self.own_row = True
            room = BACKPACK_ROW_W
        self.fitted = count
        self.fit_width(room)

    def left(self) -> float:
        """The toolbar's left edge on the screen (4K layout units)."""
        if self.own_row:
            return BACKPACK_ROW_LEFT
        return BACKPACK_ROW_LEFT + BACKPACK_ROW_W - self.toolbar_width()

    def distance(self, count: int) -> float:
        """What RefitEdge measures while the toolbar is in the row."""
        return self.left() - (BACKPACK_ROW_LEFT + (count - 1) * (ICON_BUTTON_W + self.gap))


# ---------------------------------------------------------------- 0.4.16: Database tooltip in the game's own style (#73)

# gameuiTooltipsManager.GetShowingAnimation (2.51): (duration, start delay, start, end transparency)
CODEX_TIP_SHOW_ANIM = (0.10, 0.12, 0.0, 1.0)

# Pixels measured on the owner's screenshots (21:9, UI scale 1), with the button as the scale reference:
# backpack "Ranged Weapons" (game) and Database "Locations" (SSF 0.4.14, same library item, no scale).
CODEX_TIP_PIXELS = {
    "game": {"button_w": 141, "box_h": 94, "cap_h": 28.5, "x_height": 22, "connector_w": 28},
    "ssf_0_4_14": {"button_w": 149, "box_h": 93, "cap_h": 29.5, "x_height": 22, "connector_w": 30},
}


def same_size(a: dict, b: dict, tolerance_px: float = 2.0) -> bool:
    """The tooltip parts are equal within a few pixels (anti-aliasing, crop edges)."""
    return all(abs(a[k] - b[k]) <= tolerance_px for k in ("box_h", "cap_h", "x_height", "connector_w"))


# ---------------------------------------------------------------- 0.4.25: search box / Filters button per screen (#108)

# Panes whose toolbar is the search box and the count only (SSFPanes.SearchOnly).
SEARCH_ONLY_PANES = ("quests", "codex", "shards")
# Panes with SSF's Filters panel (SSFPane.HasFilters): the item lists, cyberware, item chooser, messages.
FILTER_PANES = ("backpack", "vendor_player", "vendor_stock", "stash_player", "stash_storage", "cyberware",
                "item_chooser", "messages")
# Screens (SSFViewKind) with a "Filters button" switch; every screen has a "Search box" switch.
FILTER_VIEWS = ("Backpack", "Vendor", "Stash", "Cyberware", "ItemChooser", "Messages")


def toolbar_fields(pane: int, search_on: bool, filters_on: bool, groups_on: bool = False) -> list[str]:
    """SSFToolbar's fields left to right (OnCreate, then AdoptSort for the game's sort button); [] = no toolbar
    (Attach refuses: HasFields is false)."""
    name = PANES[pane]
    show_filters = filters_on and name in FILTER_PANES
    has_sort = name not in SEARCH_ONLY_PANES  # own sort (cyberware, messages) or the game's, moved in
    if not (search_on or show_filters or has_sort):
        return []
    fields = ["search"] if search_on else []
    if has_sort:
        fields.append("sort")
    if show_filters:
        fields.append("filters")
    if groups_on and search_on and name in ("codex", "shards"):
        fields.append("groups")
    fields.append("count")
    return fields


def field_margins(fields: list[str], gap: float) -> list[float]:
    """SSFToolbar.SpaceFields: the gap goes before every field but the first (the search box never has one)."""
    return [0.0 if i == 0 else gap for i in range(len(fields))]


def pane_query(search_on: bool, filters_on: bool, typed: str, remembered: int, remember_filters: bool) -> tuple[str, int]:
    """What the pane's query holds: SetSearch and SetFacets take nothing for a switched-off element, and the
    remembered mask is restored only with the Filters button on (it stays stored for later)."""
    text = typed if search_on else ""
    facets = remembered if (remember_filters and filters_on) else 0
    return text, facets


def remembered_after(filters_on: bool, stored: int, new_mask: int) -> int:
    """SSFPane.SetFacets: a switched-off Filters button never overwrites the stored mask."""
    clean = (new_mask & ALL_MASK) if filters_on else 0
    current = stored if filters_on else 0
    return clean if clean != current else stored


# ---------------------------------------------------------------- 0.4.36: journal with the accordion list (#191)

ACC_LEFT, ACC_TOP, ACC_WIDTH, ACC_HEIGHT = 1194.0, 195.0, 656.0, 72.0
ACC_IDLE_POLLS, ACC_HELD_POLLS = 2, 20


def accordion_term(q: Query) -> str:
    """SSFAccordion.Term: the included words with one space between them."""
    return " ".join(q.includes or [])


def accordion_sent(texts: list[str]) -> list[str]:
    """SSFPane.SetSearch / SendToAccordion: the calls of the other mod's search for texts applied in turn."""
    q, term, sent = Query(), "", []
    for text in texts:
        if q.set_text(text) and accordion_term(q) != term:
            term = accordion_term(q)
            sent.append(term)
    return sent


def accordion_blocks_click(mouse: bool, in_use: bool, focus_key: bool) -> bool:
    """SSFAccordion.BlocksClick: a click's release that is dropped before the widgets."""
    return not mouse and (in_use or focus_key)


def accordion_mouse_stroke(pressed: bool, up_at: float, now: float) -> bool:
    """SSFAccordion.MouseStroke"""
    return pressed and (up_at < 0.0 or now - up_at <= 0.1)


class AccordionKeys:
    """SSFToolbar with the accordion list: its key handlers' pause and the clicks that reach its rows."""

    def __init__(self):
        self.typing = self.paused = self.enter = self.window = self.stroke = False
        self.idle = 0
        self.registered = 1     # how often the other mod's handler is registered
        self.row_clicks = 0
        self.now, self.up_at = 100.0, -1.0

    def in_use(self):
        return self.paused or self.typing or self.window

    def ctrl_f(self):
        self.window, self.stroke = True, False
        self.focus()

    def focus(self):
        self.typing, self.idle, self.enter = True, 0, False
        if not self.paused:
            self.paused = True
            self.registered -= 1

    def leave(self):
        self.typing = self.window = False

    def press_enter(self):
        self.enter, self.stroke = self.paused, False
        self.leave()

    def mouse_press(self):
        self.stroke, self.up_at = True, -1.0

    def mouse_left_release(self):
        self.up_at = self.now

    def click_release(self, mouse_left: bool = False, focus_key: bool = False):
        mouse = mouse_left or accordion_mouse_stroke(self.stroke, self.up_at, self.now)
        self.stroke = False
        if accordion_blocks_click(mouse, self.in_use(), focus_key):
            self.window = self.enter = False
        else:
            self.row_clicks += 1

    def resume(self):
        if self.paused:
            self.paused = self.enter = False
            self.registered += 1

    def timer(self):
        """OnListKeysTimer, KeysDelay after the box was left or Enter's release."""
        if not self.enter and not (self.typing or self.window):
            self.resume()

    def poll(self):
        if not self.paused:
            return
        if self.typing or self.window:
            self.idle = 0
            return
        self.idle += 1
        if self.idle >= (ACC_HELD_POLLS if self.enter else ACC_IDLE_POLLS):
            self.resume()
