# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Reference implementation of the pure logic of Choombox.

Mirrors, function by function (snake_case here):
  - r6/scripts/Choombox/Selector.reds  (CBXSelector)
  - r6/scripts/Choombox/Codec.reds     (CBXCodec, CBXPlaylist)
  - r6/scripts/Choombox/Segments.reds  (CBXSegments.Classify)
  - r6/scripts/Choombox/RadioControl.reds (CBXRadioLogic)
redscript uses 32-bit floats; the tests avoid values where that matters.
"""

from __future__ import annotations

from dataclasses import dataclass, field

# --------------------------------------------------------------------- Selector

STATE_ON, STATE_VIP, STATE_OFF = 0, 1, 2


def state_weight(state: int, vip_mult: int) -> int:
    if state == STATE_OFF:
        return 0
    if state == STATE_VIP:
        return min(max(vip_mult, 2), 10)
    return 1


def total(weights: list[int]) -> int:
    return sum(w for w in weights if w > 0)


def count_positive(weights: list[int]) -> int:
    return sum(1 for w in weights if w > 0)


def effective_window(window: int, candidates: int) -> int:
    return max(0, min(window, candidates - 1))


def station_weights(states: list[int], usable: list[bool], vip_mult: int) -> list[int]:
    weights = [state_weight(s, vip_mult) if u else 0 for s, u in zip(states, usable)]
    if total(weights) == 0:
        weights = [1 if u else 0 for u in usable]
    return weights


def cross_weights(states, usable, station_of, station_wts, vip_mult) -> list[int]:
    out = []
    for s, u, st in zip(states, usable, station_of):
        sw = max(station_wts[st], 0) if 0 <= st < len(station_wts) else 0
        out.append(sw * state_weight(s, vip_mult) if u else 0)
    return out


def exclude_recent(ids: list[int], weights: list[int], recent: list[int], window: int) -> list[int]:
    k = effective_window(window, count_positive(weights))
    result = list(weights)
    if k <= 0:
        return result
    start = max(0, len(recent) - k)
    for j in range(start, len(recent)):
        for i, tid in enumerate(ids):
            if tid == recent[j]:
                result[i] = 0
    if total(result) <= 0:
        return list(weights)
    return result


def pick(weights: list[int], r: float) -> int:
    t = total(weights)
    if t <= 0:
        return -1
    target = int(r * t)
    target = min(max(target, 0), t - 1)
    acc = 0
    for i, w in enumerate(weights):
        if w > 0:
            acc += w
            if target < acc:
                return i
    return -1


def vip_replace_chance(vip: int, normal: int, mult: int) -> float:
    if vip <= 0 or normal <= 0:
        return 0.0
    v, n, m = float(vip), float(normal), float(min(max(mult, 2), 10))
    target = v * m / (v * m + n)
    p = (target - v / (v + n)) * (v + n) / n
    return min(max(p, 0.0), 1.0)


# --------------------------------------------------------------------- Codec

DEFAULT_STATION_WEIGHT = 5


def clamp_weight(w: int) -> int:
    return min(max(w, 0), 10)


def cycle_state(state: int, delta: int) -> int:
    """Menu cycle button: On > VIP > Off > On (delta < 0 goes backwards)."""
    if state < 0 or state > 2:
        state = 0
    return (state + (2 if delta < 0 else 1)) % 3


def is_digits(s: str) -> bool:
    return len(s) > 0 and all(c in "0123456789" for c in s)


@dataclass
class Playlist:
    track_keys: list[str] = field(default_factory=list)
    track_states: list[int] = field(default_factory=list)
    station_keys: list[int] = field(default_factory=list)
    station_weights: list[int] = field(default_factory=list)
    unknown: list[str] = field(default_factory=list)

    def get_track_state(self, key: str) -> int:
        if key in self.track_keys:
            return self.track_states[self.track_keys.index(key)]
        return 0

    def set_track_state(self, key: str, state: int) -> None:
        if key in self.track_keys:
            i = self.track_keys.index(key)
            if state == 0:
                del self.track_keys[i]
                del self.track_states[i]
            else:
                self.track_states[i] = state
            return
        if state != 0:
            self.track_keys.append(key)
            self.track_states.append(state)

    def get_station_weight(self, enum_index: int) -> int:
        if enum_index in self.station_keys:
            return self.station_weights[self.station_keys.index(enum_index)]
        return DEFAULT_STATION_WEIGHT

    def set_station_weight(self, enum_index: int, weight: int) -> None:
        w = clamp_weight(weight)
        if enum_index in self.station_keys:
            i = self.station_keys.index(enum_index)
            if w == DEFAULT_STATION_WEIGHT:
                del self.station_keys[i]
                del self.station_weights[i]
            else:
                self.station_weights[i] = w
            return
        if w != DEFAULT_STATION_WEIGHT:
            self.station_keys.append(enum_index)
            self.station_weights.append(w)


def state_flag(state: int) -> str:
    return {1: "v", 2: "o"}.get(state, "")


def _decode_entry(p: Playlist, e: str) -> None:
    n = len(e)
    if n == 0:
        return
    if e.startswith("s") and "=" in e:
        left = e.split("=", 1)[0][1:]
        right = e.split("=", 1)[1]
        if is_digits(left) and is_digits(right) and len(right) <= 2 and len(left) <= 4:
            key = int(left)
            if p.get_station_weight(key) == DEFAULT_STATION_WEIGHT:
                p.set_station_weight(key, int(right))
            return
    if n >= 2:
        flag, key = e[-1], e[:-1]
        if is_digits(key) and flag in ("v", "o"):
            if p.get_track_state(key) == 0:
                p.set_track_state(key, 1 if flag == "v" else 2)
            return
    if e not in p.unknown:
        p.unknown.append(e)


def decode(fields: list[str]) -> Playlist:
    p = Playlist()
    for f in fields:
        # StrSplit without includeEmpty drops empty parts.
        for e in f.split(","):
            _decode_entry(p, e)
    return p


def entries(p: Playlist) -> list[str]:
    out = [k + state_flag(s) for k, s in zip(p.track_keys, p.track_states)]
    out += [f"s{k}={w}" for k, w in zip(p.station_keys, p.station_weights)]
    out += list(p.unknown)
    return out


def encode(p: Playlist, max_len: int, count: int) -> tuple[list[str], int]:
    fields = [""] * count
    dropped = 0
    f = 0
    for e in entries(p):
        if len(e) > max_len:
            dropped += 1
            continue
        placed = False
        while not placed and f < count:
            cur = fields[f]
            nxt = e if len(cur) == 0 else cur + "," + e
            if len(nxt) <= max_len:
                fields[f] = nxt
                placed = True
            else:
                f += 1
        if not placed:
            dropped += 1
    return fields, dropped


# --------------------------------------------------------------------- Segments

KIND_OTHER, KIND_NEWS, KIND_ADS, KIND_DJ = 0, 1, 2, 3


def classify(scene_path: str, scene_input: str, speaker: int) -> int:
    """speaker = audioRadioSpeakerType: 0 Stanley, 1 MaximumMike,
    2 PoliceDispatch, 3 Kurtz, 4 Ash, 5 None."""
    p = scene_path.lower()
    s = scene_input.lower()
    if "\\quest\\" in p or "/quest/" in p or s.startswith("start"):
        return KIND_OTHER
    if ("advert" in p or "advert" in s or "commercial" in p or "commercial" in s
            or "\\ads\\" in p or s.startswith("ad_") or "_ad_" in s):
        return KIND_ADS
    if speaker in (1, 3, 4):
        return KIND_DJ
    if speaker == 0:
        if s.startswith("in_fluff"):
            return KIND_DJ
        return KIND_NEWS
    return KIND_OTHER


# ----------------------------------------------------------------- RadioControl

VOLUME_CELLS = 20


def _idiv(a: int, b: int) -> int:
    """redscript Int32 division truncates toward zero."""
    q = abs(a) // abs(b)
    return q if (a >= 0) == (b >= 0) else -q


def volume_for_cell(cell: int, cells: int, min_value: int, max_value: int) -> int:
    if cells <= 0 or max_value <= min_value:
        return min_value
    c = min(max(cell, 0), cells - 1)
    return min_value + _idiv((c + 1) * (max_value - min_value), cells)


def volume_for_drag(local_x: float, pitch: float, cells: int, min_value: int, max_value: int) -> int:
    if cells <= 0 or max_value <= min_value or pitch <= 0.0 or local_x < 0.0:
        return min_value
    cell = int(local_x / pitch)  # Cast<Int32> truncates; local_x >= 0 here
    return volume_for_cell(min(cell, cells - 1), cells, min_value, max_value)


def lit_cells(value: int, cells: int, min_value: int, max_value: int) -> int:
    if cells <= 0 or max_value <= min_value:
        return 0
    v = min(max(value, min_value), max_value)
    return _idiv((v - min_value) * cells, max_value - min_value)


def step_volume(value: int, delta: int, step: int, min_value: int, max_value: int) -> int:
    s = max(step, 1)
    v = value + delta * s
    v = min_value + _idiv(v - min_value, s) * s
    return min(max(v, min_value), max_value)


def resume_station(remembered: int, receiver: int, station_count: int) -> int:
    if 0 <= remembered < station_count:
        return remembered
    if 0 <= receiver < station_count:
        return receiver
    return -1


def intercept_radio_hold(radio_slot: bool, vehicle_slot: bool, enabled: bool, replace: bool,
                         radio_enabled: bool, popup_shown: bool, can_show_popup: bool) -> bool:
    if not radio_slot or not enabled or not replace or popup_shown or not can_show_popup:
        return False
    if vehicle_slot and not radio_enabled:
        return False
    return True
