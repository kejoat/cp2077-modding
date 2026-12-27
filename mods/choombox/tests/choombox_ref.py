# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Reference implementation of the pure logic of Choombox.

Mirrors, function by function (snake_case here):
  - r6/scripts/Choombox/Selector.reds  (CBXSelector)
  - r6/scripts/Choombox/Codec.reds     (CBXCodec, CBXPlaylist)
  - r6/scripts/Choombox/Segments.reds  (CBXSegments.Classify, CBXSegmentLogic)
  - r6/scripts/Choombox/RadioControl.reds (CBXRadioLogic, CBXGesture)
  - r6/scripts/Choombox/Bridge.reds    (CBXExtLogic)
  - r6/scripts/Choombox/Menu.reds      (CBXMenuLogic, 0.3.19)
  - r6/scripts/Choombox/Order.reds     (CBXOrderLogic, 0.3.27; CBXCatalog.MovesFor)
redscript uses 32-bit floats; the tests avoid values where that matters.
"""

from __future__ import annotations

import math
import re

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
    # 0.3.18 (issue #110): RadioExt station weights by key ("r<key>=<w>").
    ext_keys: list[str] = field(default_factory=list)
    ext_weights: list[int] = field(default_factory=list)
    # 0.3.27 (issue #127): song order moves ("m<key>@<anchor>").
    move_keys: list[str] = field(default_factory=list)
    move_anchors: list[str] = field(default_factory=list)
    unknown: list[str] = field(default_factory=list)

    def set_station_moves(self, station_keys: list[str], keys: list[str], anchors: list[str]) -> None:
        for i in range(len(self.move_keys) - 1, -1, -1):
            if self.move_keys[i] in station_keys:
                del self.move_keys[i]
                del self.move_anchors[i]
        for k, a in zip(keys, anchors):
            self.move_keys.append(k)
            self.move_anchors.append(a)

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

    def get_ext_weight(self, key: str) -> int:
        if key in self.ext_keys:
            return self.ext_weights[self.ext_keys.index(key)]
        return DEFAULT_STATION_WEIGHT

    def set_ext_weight(self, key: str, weight: int) -> None:
        w = clamp_weight(weight)
        if key in self.ext_keys:
            i = self.ext_keys.index(key)
            if w == DEFAULT_STATION_WEIGHT:
                del self.ext_keys[i]
                del self.ext_weights[i]
            else:
                self.ext_weights[i] = w
            return
        if w != DEFAULT_STATION_WEIGHT:
            self.ext_keys.append(key)
            self.ext_weights.append(w)


MOVE_ENTRY_MAX = 200  # 0.3.27: CBXCodec.MoveEntryMax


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
    if e.startswith("r") and "=" in e:
        left = e.split("=", 1)[0][1:]
        right = e.split("=", 1)[1]
        if is_digits(left) and is_digits(right) and len(right) <= 2 and len(left) <= 20:
            if p.get_ext_weight(left) == DEFAULT_STATION_WEIGHT:
                p.set_ext_weight(left, int(right))
            return
    if e.startswith("m") and "@" in e:
        # m<k1>[.<k2>...]@<anchor>: k1 after anchor, k2 after k1, ...
        keys = [k for k in e.split("@", 1)[0][1:].split(".") if k != ""]  # StrSplit drops empty parts
        anchor = e.split("@", 1)[1]
        valid = len(keys) > 0 and len(anchor) <= 20 and (anchor == "" or is_digits(anchor))
        if valid and all(is_digits(k) and len(k) <= 20 for k in keys):
            for key in keys:
                if key not in p.move_keys:
                    p.move_keys.append(key)
                    p.move_anchors.append(anchor)
                anchor = key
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
    out += [f"r{k}={w}" for k, w in zip(p.ext_keys, p.ext_weights)]
    i = 0
    while i < len(p.move_keys):
        e = "m" + p.move_keys[i]
        j = i + 1
        while (j < len(p.move_keys) and p.move_anchors[j] == p.move_keys[j - 1]
               and len(e) + len(p.move_keys[j]) + len(p.move_anchors[i]) + 2 <= MOVE_ENTRY_MAX):
            e = e + "." + p.move_keys[j]
            j += 1
        out.append(e + "@" + p.move_anchors[i])
        i = j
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
    # 0.3.7: Kurtz talks on a station the player's radio cannot tune.
    if speaker == 3:
        return KIND_OTHER
    if ("advert" in p or "advert" in s or "commercial" in p or "commercial" in s
            or "\\ads\\" in p or s.startswith("ad_") or "_ad_" in s):
        return KIND_ADS
    if speaker in (1, 4):
        return KIND_DJ
    if speaker == 0:
        if s.startswith("in_fluff"):
            return KIND_DJ
        return KIND_NEWS
    return KIND_OTHER


# ----------------------------------------------------------------- RadioControl

def _idiv(a: int, b: int) -> int:
    """redscript Int32 division truncates toward zero."""
    q = abs(a) // abs(b)
    return q if (a >= 0) == (b >= 0) else -q


def pick_local(mapped: float, offset: float, size: float) -> float:
    """0.3.22 (#121): GlobalToLocal answers in the parent's space; take the widget's offset off."""
    in_parent = mapped - offset
    if 0.0 <= in_parent <= size:
        return in_parent
    if 0.0 <= mapped <= size:
        return mapped
    return in_parent


def drag_offset(local_x: float, width: float, fraction: float, knob: float) -> float:
    """0.3.20 (#118): a press on the knob keeps it in place (offset to its centre)."""
    left = min(max(fraction, 0.0), 1.0) * max(width - knob, 0.0)
    centre = left + knob * 0.5
    on_knob = left <= local_x <= left + knob
    if not on_knob and 0.0 <= local_x <= width:
        return 0.0
    return local_x - centre


def bar_fraction(local_x: float, width: float) -> float:
    if width <= 0.0 or local_x <= 0.0:
        return 0.0
    if local_x >= width:
        return 1.0
    return local_x / width


def volume_for_fraction(fraction: float, step: int, min_value: int, max_value: int) -> int:
    if max_value <= min_value:
        return min_value
    s = max(step, 1)
    f = min(max(fraction, 0.0), 1.0)
    steps = math.floor(f * (max_value - min_value) / s + 0.5)  # RoundF, argument >= 0
    return min(max(min_value + steps * s, min_value), max_value)


def value_fraction(value: int, min_value: int, max_value: int) -> float:
    if max_value <= min_value:
        return 0.0
    v = min(max(value, min_value), max_value)
    return (v - min_value) / (max_value - min_value)


def seek_target(fraction: float, duration_ms: int) -> int:
    if duration_ms <= 0:
        return 0
    f = min(max(fraction, 0.0), 1.0)
    ms = int(f * duration_ms)  # Cast<Int32> truncates; f * duration >= 0
    return max(min(ms, duration_ms - 1000), 0)


def seek_to_next(target_ms: int, duration_ms: int) -> bool:
    return duration_ms > 0 and duration_ms - target_ms <= 3000


def seek_sound_over(now: float, sound_end: float) -> bool:
    return now >= sound_end - 0.25


# 0.3.32 (issue #151): CBXRadioLogic.LiveCatchUpDue / LiveTickDelay / SoundEnd.
LIVE_DEBT_MIN = 1.0
LIVE_LEAD = 0.25


def live_catch_up_due(now: float, sound_end: float, debt: float) -> bool:
    return sound_end > 0.0 and debt >= LIVE_DEBT_MIN and now >= sound_end - LIVE_LEAD


def live_tick_delay(delay: float, now: float, sound_end: float, debt: float) -> float:
    if sound_end <= 0.0 or debt < LIVE_DEBT_MIN:
        return delay
    wait = sound_end - LIVE_LEAD - now
    return max(wait, 0.05) if wait < delay else delay


def sound_end(now: float, length_ms: int, position_ms: int) -> float:
    if length_ms <= 0 or position_ms < 0 or position_ms >= length_ms:
        return -1.0
    return now + (length_ms - position_ms) / 1000.0


def track_fraction(position_ms: int, duration_ms: int) -> float:
    if position_ms <= 0 or duration_ms <= 0:
        return 0.0
    if position_ms >= duration_ms:
        return 1.0
    return position_ms / duration_ms


def format_time(ms: int) -> str:
    if ms < 0:
        return "--:--"
    total = ms // 1000
    minutes, seconds = total // 60, total % 60
    return f"{minutes}:{seconds:02d}"


def bar_time(ms: int) -> str:
    return format_time(ms) if ms > 0 else "0:00"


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


CANCEL_REQUEST = "cancel"  # 0.3.26 (issue #124): CBXExtLogic.CancelRequest


def lua_take(pending, req, now):
    # 0.3.26: the Lua side's handling of one polled request text -> new pending.
    if req == CANCEL_REQUEST:
        return None
    m = re.match(r"^(-?\d+)\|([^\n]*)$", req or "")
    return {"dial": int(m.group(1)), "path": m.group(2), "at": now} if m else pending


def next_outcome(pick: int, current: int) -> str:
    # 0.3.25 (issue #123): CBXRadioLogic.NextOutcome
    if pick < 0:
        return "nothing"
    return "restart" if pick == current else "skip"


def needs_cross_draw(resume: int, weight: int) -> bool:
    # 0.3.23 (issue #122): CBXRadioLogic.NeedsCrossDraw
    return resume < 0 or weight <= 0


# 0.3.17 (issue #109): stations of other mods (RadioExt numbers its stations
# from the game's station count up). CBXRadioLogic.IsGameStation / VehicleSource /
# PocketSource.
SOURCE_NONE, SOURCE_GAME, SOURCE_OTHER = 0, 1, 2


def is_game_station(index: int, count: int) -> bool:
    return 0 <= index < count


def vehicle_source(receiver_active: bool, radio_state: bool, current_index: int, count: int) -> int:
    if current_index >= count and (receiver_active or radio_state):
        return SOURCE_OTHER
    if receiver_active:
        return SOURCE_GAME
    return SOURCE_NONE


def pocket_source(active: bool, station: int, count: int) -> int:
    if not active or station < 0:
        return SOURCE_NONE
    if station >= count:
        return SOURCE_OTHER
    return SOURCE_GAME


HOLD_VANILLA, HOLD_SWALLOW, HOLD_OPEN = 0, 1, 2


def radio_hold_action(enabled: bool, gestures: bool, replace: bool, vehicle_slot: bool, radio_enabled: bool,
                      popup_shown: bool, can_show_popup: bool) -> int:
    """CBXRadioLogic.RadioHoldAction (0.3.6): what the game's own hold event does."""
    if not enabled or (vehicle_slot and not radio_enabled):
        return HOLD_VANILLA
    if gestures:
        return HOLD_SWALLOW
    if replace and not popup_shown and can_show_popup:
        return HOLD_OPEN
    return HOLD_VANILLA


# ------------------------------------------------- radio key gestures (0.3.6)
# Mirrors CBXGesture in RadioControl.reds.

G_NONE, G_TAP, G_DOUBLE, G_HOLD = 0, 1, 2, 3
DEDUPE_SECONDS = 0.05
GAME_HOLD_SECONDS = 0.25


def clamp_window(seconds: float) -> float:
    return min(max(seconds, 0.1), 1.0)


def clamp_hold(seconds: float) -> float:
    return min(max(seconds, 0.2), 3.0)


class Gesture:
    """Phases: 0 idle, 1 pressed, 2 released once (tap pending), 3 press used up."""

    def __init__(self) -> None:
        self.phase = 0
        self.press_time = 0.0
        self.release_time = 0.0
        self.last_press = 0.0
        self.seen = False

    def update(self, t: float, window: float, hold: float) -> int:
        if self.phase == 1 and t - self.press_time >= hold:
            self.phase = 3
            return G_HOLD
        if self.phase == 2 and t - self.release_time > window:
            self.phase = 0
            return G_TAP
        return G_NONE

    def press(self, t: float, window: float) -> int:
        if self.seen and t - self.last_press < DEDUPE_SECONDS and t >= self.last_press:
            return G_NONE
        self.seen = True
        self.last_press = t
        if self.phase == 2 and t - self.release_time <= window:
            self.phase = 3
            return G_DOUBLE
        self.phase = 1
        self.press_time = t
        return G_NONE

    def game_hold(self, t: float) -> int:
        """0.3.8: the game's own hold (after 0.3 s) is the hold; its release is false."""
        if self.phase == 1:
            self.phase = 3
            return G_HOLD
        if self.phase == 2 and self.release_time - self.press_time >= GAME_HOLD_SECONDS:
            self.phase = 0
            return G_HOLD
        return G_NONE

    def release(self, t: float) -> int:
        if self.phase == 1:
            self.phase = 2
            self.release_time = t
        elif self.phase == 3:
            self.phase = 0
        return G_NONE

    def deadline(self, window: float, hold: float) -> float:
        if self.phase == 1:
            return self.press_time + hold
        if self.phase == 2:
            return self.release_time + window
        return -1.0


# 0.3.9 (issue #65): what a gesture does. tap_toggles = not "Swap tap and double tap" (0.3.10).
DO_NOTHING, DO_NEXT, DO_TOGGLE, DO_MENU = 0, 1, 2, 3


def radio_action(gesture: int, tap_toggles: bool, radio_on: bool) -> int:
    if gesture == G_HOLD:
        return DO_MENU
    if gesture == G_TAP:
        nxt = not tap_toggles
    elif gesture == G_DOUBLE:
        nxt = tap_toggles
    else:
        return DO_NOTHING
    return DO_NEXT if nxt and radio_on else DO_TOGGLE


def run_gestures(events: list[tuple[float, bool]], window: float = 0.3, hold: float = 0.5,
                 until: float | None = None) -> list[tuple[float, int]]:
    """Drives a Gesture like CBXSystem: Update before every event, the timer at
    Deadline(). events = (time, pressed), pressed True / False or "hold" (the
    game's own hold, 0.3.8). Returns (time, action) for every action."""
    g = Gesture()
    out: list[tuple[float, int]] = []

    def timers(upto: float) -> None:
        while True:
            d = g.deadline(window, hold)
            if d < 0 or d + 0.01 > upto:
                return
            a = g.update(d + 0.01, window, hold)
            if a:
                out.append((round(d + 0.01, 3), a))

    for t, pressed in events:
        timers(t)
        a = g.update(t, window, hold)
        if a:
            out.append((t, a))
        if pressed == "hold":
            a = g.game_hold(t)
        else:
            a = g.press(t, window) if pressed else g.release(t)
        if a:
            out.append((t, a))
    timers(until if until is not None else (events[-1][0] + 10.0 if events else 0.0))
    return out


# ------------------------------------------------------------- store (0.3.2)


def segments_to_save(stored: list[bool], wanted: list[bool]) -> list[int]:
    """Indices (news, ads, DJ talk) whose Mod Settings value must be rewritten
    (CBXStoreLogic.BoolDiffers per value: compare before write)."""
    return [i for i, (a, b) in enumerate(zip(stored, wanted)) if a != b]


# -------------------------------------------------- between songs (0.3.4)
# Mirrors CBXSegmentLogic in Segments.reds.

GAP_SECONDS = 2.0
JINGLE_MAX_SECONDS = 20.0


def speaker_kind(speaker: int) -> int:
    if speaker in (1, 3, 4):
        return KIND_DJ
    if speaker == 0:
        return KIND_NEWS
    return KIND_OTHER


def classify_phase(secs: float, blip_seen: bool, plugin_watches: bool, has_blips: bool, speaker: int) -> int:
    """Kind to count for a finished non-song phase, -1 = nothing."""
    if secs < GAP_SECONDS:
        return -1
    if blip_seen:
        return speaker_kind(speaker) if secs >= JINGLE_MAX_SECONDS + 10.0 else -1
    if has_blips and not plugin_watches and secs < JINGLE_MAX_SECONDS:
        return KIND_ADS
    return speaker_kind(speaker)


def pick_index(count: int, r: float) -> int:
    if count <= 0:
        return -1
    return min(max(math.floor(r * count), 0), count - 1)


def blip_continues(same_name: bool, since_start: float, length_ms: int) -> bool:
    """0.3.9 (issue #50): the same jingle live again within its length is one jingle."""
    return same_name and since_start >= 0.0 and since_start < max(length_ms, 0) / 1000.0 + 0.5


def kind_name(kind: int) -> str:
    return {KIND_NEWS: "news", KIND_ADS: "jingle", KIND_DJ: "DJ talk"}.get(kind, "other")


def ago_text(secs: float) -> str:
    s = max(math.floor(secs), 0)
    if s < 60:
        return "just now"
    minutes = s // 60
    if minutes < 60:
        return f"{minutes} min ago"
    return f"{minutes // 60} h {minutes % 60} min ago"


def part(name: str, count: int, last: float, now: float, extra: str) -> str:
    if count <= 0:
        return f"{name} 0"
    return f"{name} {count} ({ago_text(now - last)}{extra})"


def status_line(counts: list[int], last: list[float], now: float) -> str:
    if len(counts) < 4 or len(last) < 4:
        return ""
    line = ("This session:  " + part("Jingles", counts[2], last[2], now, "") + "  |  "
            + part("News", counts[1], last[1], now, "") + "  |  " + part("DJ talk", counts[3], last[3], now, ""))
    if counts[0] > 0:
        line += "  |  " + part("Other", counts[0], last[0], now, "")
    return line


# 0.3.10 (issue #56): station jingles as tracks (Jingles.reds, Segments.reds).
def jingle_target(every: int, r: float) -> int:
    """Songs until the next jingle: N - 1, N or N + 1 (at least 1); 0 = never."""
    if every <= 0:
        return 0
    jitter = min(max(int(r * 3.0), 0), 2) - 1
    return max(every + jitter, 1)


def jingle_due(songs: int, target: int) -> bool:
    return target > 0 and songs >= target


def jingle_weights(ids: list[int], off: list[bool], last: int) -> list[int]:
    """CBXJingleLogic.Weights: 1 each, 0 for OFF (0.3.29: only passed while jingles are listed), the last
    one 0 while another drawable jingle exists (0.3.28, issue #128)."""
    is_off = [i < len(off) and off[i] for i in range(len(ids))]
    others = sum(1 for k, i in enumerate(ids) if i != last and not is_off[k])
    out = [0 if is_off[k] else 1 for k in range(len(ids))]
    if others > 0:
        out = [0 if ids[k] == last else w for k, w in enumerate(out)]
    return out


def jingle_title(event_name: str) -> str:
    marker = "_blips_"
    at = event_name.find(marker)
    if at < 0:
        return "Jingle"
    return "Jingle " + event_name[at + len(marker):].replace("_", " ")


def track_list_appendix(blips: list[str], songs: list[str], appended: int, jingles: bool) -> tuple[list[str], int]:
    """What follows a station's songs in the game's list, and the new high-water mark of appended slots.

    The game's shuffle bag holds indices into the list, so it never gets shorter again in a session: without
    jingles, the slots appended earlier hold copies of the station's songs."""
    extra: list[str] = []
    if jingles:
        extra = list(blips)
        appended = max(appended, len(extra))
    i = len(extra)
    while i < appended and songs:
        extra.append(songs[i % len(songs)])
        i += 1
    return extra, appended


def track_list_write(songs: list[str], blips: list[str], off: list[str], appended: int, touched: bool,
                     jingles: bool, hide: bool, locked: bool) -> tuple[list[str] | None, int, bool]:
    """0.3.35 (issue #185): what ApplyTrackLists writes to one station: (list or None = not written, appended, touched).

    `jingles` / `hide` are the settings; `locked` = RadioXL is installed (CBXTrackListsLocked), which turns both off."""
    jingles = jingles and not locked
    hide = hide and not locked and bool(off)
    kept = [t for t in songs if t not in off] if hide else list(songs)
    if not kept:
        kept = list(songs)
    extra, appended = track_list_appendix(blips, songs, appended, jingles)
    touched = touched or len(kept) < len(songs) or bool(extra)
    return (kept + extra if touched else None), appended, touched


# 0.3.13 (issue #70): news and DJ talk on NEXT (Talk.reds, CBXTalkLogic).
# Station states as the native plugin reports them (CPRadioStations.State): -1 unknown, 0 song, 1 announcement
# playing, 2 song change, 3 / 4 announcement starting, 5 the station's own jingle between songs.
ACT_SKIP = 0
ACT_RELEASE = 1


def talk_on_air(state: int) -> bool:
    return state in (1, 3, 4)


def request_lost(state: int) -> bool:
    """The station refuses a song request during an announcement and drops it after its own jingle."""
    return talk_on_air(state) or state == 5


def talk_audible(speaker: int, news_on: bool, dj_talk_on: bool) -> bool:
    """A block queued on a station with this host would be heard (Stanley: news or chatter; Mike, Ash: talk)."""
    if speaker in (1, 4):
        return dj_talk_on
    if speaker == 0:
        return news_on and dj_talk_on
    return False


def talk_next_action(enabled: bool, state: int, queued: bool) -> int:
    return ACT_RELEASE if enabled and queued and state == 0 else ACT_SKIP


def talk_status_part(state: int, queued: bool, audible: bool, enabled: bool) -> str:
    if not audible:
        return ""
    if talk_on_air(state):
        return "On air: news or DJ talk"
    if queued and state == 0:
        return "News or DJ talk due: NEXT plays it" if enabled else "News or DJ talk due after this song"
    return ""


def talk_status_line(part_text: str, base: str) -> str:
    if not part_text:
        return base
    if not base:
        return part_text
    return part_text + "  |  " + base


def cut_song_back(cut: int, natural: int, secs_since: float) -> bool:
    return cut >= 0 and natural == cut and 0.0 <= secs_since < 600.0


# 0.3.34 (issue #181): blocks that wait: the debug log's events and the on-screen message.
EV_NONE, EV_QUEUED, EV_RELEASED, EV_PLAYS, EV_GONE, EV_UNSEEN = range(6)


def talk_look(state: int, queued: bool) -> int:
    if state < 0:
        return -1
    return (1 if queued else 0) + (2 if talk_on_air(state) else 0)


def look_waits(look: int) -> bool:
    return look in (1, 3)


def look_on_air(look: int) -> bool:
    return look >= 2


def talk_event(before: int, after: int, released: bool) -> int:
    if after < 0:
        return EV_NONE
    waited, waits, on_air = look_waits(before), look_waits(after), look_on_air(after)
    if released and not waits and (waited or on_air):
        return EV_RELEASED
    if waits and not waited:
        return EV_QUEUED
    if waited and not waits:
        return EV_PLAYS if on_air and not look_on_air(before) else EV_GONE
    if before >= 0 and on_air and not look_on_air(before):
        return EV_UNSEEN
    return EV_NONE


def talk_message_due(enabled: bool, audible: bool, told: bool, state: int, queued: bool, quiet_secs: float,
                     held: bool) -> bool:
    return enabled and audible and not told and queued and state == 0 and quiet_secs >= 3.0 and not held


def talk_message(station: str, next_plays: bool) -> str:
    return station + "  -  news or DJ talk " + ("waiting, NEXT plays it" if next_plays else "plays after this song")


# ------------------------------------------- RadioExt bridge (0.3.18, issue #110)
# Mirrors CBXExtLogic in Bridge.reds.

EXT_API = 3  # 0.3.19: position reports and seek requests; 3 since 0.3.32: LuaVolume (issue #150)
EXT_ALIVE_SECONDS = 3.0
EXT_BASE = 1_000_000
PLAN_KEEP, PLAN_DRAW, PLAN_VIP, PLAN_CROSS = 0, 1, 2, 3
PLAN_ORDER = 4  # 0.3.27 (issue #127)
MODE_VANILLA, MODE_STATION, MODE_CROSS, MODE_ORDER = 0, 1, 2, 3


def ext_alive(last_ping: float, now: float, enabled: bool, api: int) -> bool:
    return enabled and api == EXT_API and last_ping > 0.0 and now >= last_ping and now - last_ping < EXT_ALIVE_SECONDS


def ext_id(index: int) -> int:
    return EXT_BASE + index


def is_ext(i: int) -> bool:
    return i >= EXT_BASE


def ext_index(i: int) -> int:
    return i - EXT_BASE


def plan_action(mode: int, candidate_state: int) -> int:
    """What the plan for RadioExt's next song does (candidate_state -1 = none or unknown)."""
    if mode == MODE_STATION:
        return PLAN_DRAW
    if mode == MODE_CROSS:
        return PLAN_CROSS
    if mode == MODE_ORDER:
        return PLAN_ORDER
    if candidate_state == 1:
        return PLAN_KEEP
    if candidate_state == 0:
        return PLAN_VIP
    return PLAN_DRAW


def encode_request(dial: int, path: str) -> str:
    return f"{dial}|{path}"


def volume_step(last, now, heard: bool):
    """0.3.32 (issue #150): the CET bridge's volumeStep in init.lua. Returns (apply, value to remember).

    RadioExt reads the game's radio volume only at a song start (and from the game's own radio popup, which
    Choombox replaces), so the bridge re-applies a changed value to the song that plays. Nothing heard = forget;
    the first value seen is only remembered; a different one is applied."""
    if not heard:
        return False, None
    if now is None:
        return False, last
    if last is None:
        return False, now
    return last != now, now


def ext_title(path: str) -> str:
    name = path
    while "\\" in name:
        name = name.split("\\", 1)[1]
    if "." in name:
        dot = name.rfind(".")
        if dot > 0:
            name = name[:dot]
    return name


# ------------------------------------------- RadioExt seek (0.3.19, issue #112)
# Mirrors CBXExtLogic in Bridge.reds and the request split in the Lua bridge.

EXT_SEEK_HOLD = 4.0


def ext_seek_seconds(target_ms: int) -> int:
    return max(target_ms, 0) // 1000


def encode_seek(dial: int, path: str, seconds: int) -> str:
    return f"{encode_request(dial, path)}|{max(seconds, 0)}"


def ext_length_ms(seconds: float) -> int:
    return int(seconds * 1000.0) if seconds > 0.0 else -1


def seek_settled(reported_sec: int, target_sec: int) -> bool:
    return reported_sec >= target_sec and reported_sec - target_sec <= 2


def ext_shown_ms(reported_sec: int, target_sec: int, target_age: float) -> int:
    if target_sec >= 0 and 0.0 <= target_age < EXT_SEEK_HOLD:
        return target_sec * 1000
    return reported_sec * 1000 if reported_sec >= 0 else -1


def split_request(req: str):
    """What the Lua side makes of a request: (dial, path, seek seconds or None)."""
    m = re.match(r"^(-?\d+)\|(.*)$", req, re.S)
    if not m:
        return None
    rest = m.group(2)
    s = re.match(r"^(.*)\|(\d+)$", rest, re.S)
    return int(m.group(1)), (s.group(1) if s else rest), (int(s.group(2)) if s else None)


def lua_seek_tick(target_sec: int, length_sec: float) -> int:
    """The tick the Lua side sets: within the song, at least 1 s before its end."""
    return max(0, min(target_sec, math.floor(length_sec) - 1))


# ------------------------------------------- menu layout (0.3.19, issues #111, #113, #115)
# Mirrors CBXMenuLogic in Menu.reds.

SUMMARY_X, SUMMARY_W, SUMMARY_WIDE_W = 718.0, 354.0, 510.0
STATION_EQ_X, LEVEL_X, LEVEL_W, TUNE_X = 680.0, 1092.0, 136.0, 1236.0
BARS, BAR_W, BAR_PITCH = 10, 7.0, 11.0


def counts(on: int, vip: int, off: int) -> str:
    return f"{on} ON  /  {vip} VIP  /  {off} OFF"


BARS_LEFT = 12.0


def bars_right() -> float:
    return BARS_LEFT + BAR_PITCH * (BARS - 1) + BAR_W


def zone_left(weight: int) -> float:
    """0.3.21 (#119): press zones of the weight box, one per weight."""
    if weight <= 0:
        return 0.0
    gap = BAR_PITCH - BAR_W
    return BARS_LEFT + BAR_PITCH * (min(weight, BARS) - 1) - gap * 0.5


def zone_right(weight: int) -> float:
    return LEVEL_W if weight >= BARS else zone_left(weight + 1)


def zone_centre(weight: int) -> float:
    return (zone_left(weight) + zone_right(weight)) * 0.5


def drag_weight(start_weight: int, dx: float) -> int:
    return weight_at(zone_centre(start_weight) + dx)


def release_is_click(press_slot: int, press_action: int, slot: int, action: int, dragging: bool) -> bool:
    """0.3.22 (#120): a release clicks only the control it was pressed on, never while a drag runs."""
    return not dragging and press_action >= 0 and press_action == action and press_slot == slot


# 0.3.22 (#114): drawn arrow outline, pointing right in a 28 x 28 box.
ARROW_SIZE, ARROW_STROKE, ARROW_BASE_X, ARROW_TIP_X, ARROW_TOP = 28.0, 2.0, 3.0, 25.0, 2.0
ARROW_SIDE_LENGTH, ARROW_SIDE_ANGLE = 25.06, 28.61


def zone_action(weight: int) -> int:
    return 100 + weight


def zone_weight(action: int) -> int:
    return action - 100 if 100 <= action <= 100 + BARS else -1


def weight_at(x: float) -> int:
    gap = BAR_PITCH - BAR_W
    rel = x - BARS_LEFT + gap * 0.5
    if rel < 0.0:
        return 0
    return min(math.floor(rel / BAR_PITCH) + 1, BARS)


# 0.3.20 (issue #117): Left / Right go to the control under the mouse.
KEY_VOLUME, KEY_ROW, KEY_MODE, KEY_NONE = 0, 1, 2, 3


def key_target(hover_slot: int, hover_action: int) -> int:
    if hover_slot >= 0:
        return KEY_ROW
    if hover_action in (20, 27):
        return KEY_MODE
    if hover_action < 0 or hover_action in (24, 25, 50):
        return KEY_VOLUME
    return KEY_NONE


def key_direction(up: bool, down: bool, left: bool, right: bool) -> int:
    if up:
        return 0
    if down:
        return 1
    if left:
        return 2
    if right:
        return 3
    return -1


# The input actions one key raises in the popup context (r6/config
# inputUserMappings.xml + inputContexts.xml, 2.51).
KEY_ACTIONS = {
    "IK_Left": ["left_button", "popup_navigate_left", "radio_volume_down"],
    "IK_Right": ["right_button", "popup_navigate_right", "radio_volume_up"],
    "IK_Up": ["up_button", "popup_navigate_up"],
    "IK_Down": ["down_button", "popup_navigate_down"],
    "IK_Pad_DigitLeft": ["left_button", "popup_navigate_left", "radio_volume_down"],
}


def steps_for_key(key: str) -> list[int]:
    """Directions the menu acts on for one key press (one per raised action event)."""
    out = []
    for action in KEY_ACTIONS[key]:
        d = key_direction(action == "up_button", action == "down_button", action == "left_button",
                          action == "right_button")
        if d >= 0:
            out.append(d)
    return out


def bar_height(i: int, min_h: float, max_h: float) -> float:
    if BARS <= 1:
        return max_h
    return min_h + (max_h - min_h) * min(max(i, 0), BARS - 1) / (BARS - 1)


def bar_tone(i: int) -> float:
    return 0.0 if BARS <= 1 else min(max(i, 0), BARS - 1) / (BARS - 1)


GREEN = (0.1137, 0.9294, 0.5137)
YELLOW = (1.1192, 0.8441, 0.2565)
RED = (1.1761, 0.3809, 0.3476)


def mix(a, b, t):
    u = min(max(t, 0.0), 1.0)
    return tuple(x + (y - x) * u for x, y in zip(a, b))


def bar_color(i: int):
    t = bar_tone(i)
    return mix(GREEN, YELLOW, t * 2.0) if t <= 0.5 else mix(YELLOW, RED, (t - 0.5) * 2.0)


def knob_x(fraction: float, width: float, knob: float) -> float:
    return min(max(fraction, 0.0), 1.0) * max(width - knob, 0.0)


def right_line_start(kx: float, knob: float) -> float:
    return kx + knob


def right_line_length(width: float, kx: float, knob: float) -> float:
    return max(width - kx - knob, 0.0)


# Conservative glyph advances of the game's font (Rajdhani Medium) in em, for
# the layout budget only: wider than the real font, so a pass here is safe.
_EM = {"digit": 0.55, "upper": 0.62, "space": 0.30, "slash": 0.40, "other": 0.62}


def text_width_estimate(text: str, size: float) -> float:
    w = 0.0
    for ch in text:
        if ch.isdigit():
            w += _EM["digit"]
        elif ch.isupper():
            w += _EM["upper"]
        elif ch == " ":
            w += _EM["space"]
        elif ch == "/":
            w += _EM["slash"]
        else:
            w += _EM["other"]
    return w * size


# --------------------------------------------------------------------- Song order (0.3.27, issue #127)
# CBXOrderLogic (Order.reds) and CBXCatalog.MovesFor (Catalog.reds).


def order_moves(order: list[int]) -> list[int]:
    """Indices into `order` (positions in the default order) of the songs stored as moves:
    all but one longest increasing run (ties: the run ending last)."""
    n = len(order)
    run_len = [1] * n
    prev = [-1] * n
    best = -1
    for i in range(n):
        for j in range(i):
            if order[j] < order[i] and run_len[j] + 1 > run_len[i]:
                run_len[i] = run_len[j] + 1
                prev[i] = j
        if best < 0 or run_len[i] >= run_len[best]:
            best = i
    kept = [False] * n
    k = best
    while k >= 0:
        kept[k] = True
        k = prev[k]
    return [i for i in range(n) if not kept[i]]


def order_apply(defaults: list[str], keys: list[str], anchors: list[str]) -> list[int]:
    """Current order (positions into `defaults`) from the stored moves."""
    n = len(defaults)
    moved = [False] * n
    move_pos: list[int] = []
    move_anchor: list[str] = []
    for k, a in zip(keys, anchors):
        p = defaults.index(k) if k in defaults else -1
        if p >= 0 and not moved[p]:
            moved[p] = True
            move_pos.append(p)
            move_anchor.append(a)
    order = [i for i in range(n) if not moved[i]]
    for p, a in zip(move_pos, move_anchor):
        if a == "":
            order.insert(0, p)
            continue
        at = next((j for j, q in enumerate(order) if defaults[q] == a), -1)
        if at < 0:
            order.append(p)
        else:
            order.insert(at + 1, p)
    return order


def moves_for(default_keys: list[str], current_keys: list[str]) -> tuple[list[str], list[str]]:
    used = [False] * len(default_keys)
    positions = []
    for c in current_keys:
        found = -1
        for i, d in enumerate(default_keys):
            if not used[i] and d == c:
                found = i
                break
        if found >= 0:
            used[found] = True
        positions.append(found)
    keys, anchors = [], []
    for k in order_moves(positions):
        keys.append(current_keys[k])
        anchors.append(current_keys[k - 1] if k > 0 else "")
    return keys, anchors


def order_next(playable: list[bool], current: int) -> int:
    n = len(playable)
    if current < 0 or current >= n:
        return next((i for i in range(n) if playable[i]), -1)
    for step in range(1, n):
        p = (current + step) % n
        if playable[p]:
            return p
    return current if playable[current] else -1


def drop_index(frm: int, over: int, after: bool) -> int:
    p = over + (1 if after else 0)
    if p > frm:
        p -= 1
    return p


def drop_after(y_in_row: float, row_height: float) -> bool:
    return y_in_row >= row_height * 0.5


def slot_at(y: float, row_height: float) -> int:
    return math.floor(y / row_height)


def scroll_direction(y: float, row_height: float, visible_rows: int) -> int:
    if y < row_height * 0.5:
        return -1
    if y > row_height * (visible_rows - 0.5):
        return 1
    return 0


def move_listed(full: list[int], listed: list[bool], frm: int, to: int) -> list[int]:
    """0.3.29 (issue #129): CBXOrderLogic.MoveListed: a move among the shown items applied to the full order."""
    shown = [x for i, x in enumerate(full) if i < len(listed) and listed[i]]
    n = len(shown)
    if frm < 0 or frm >= n or to < 0 or to >= n or frm == to:
        return list(full)
    new_shown = move_item(shown, frm, to)
    item = shown[frm]
    out = list(full)
    out.remove(item)
    if to + 1 < n:
        out.insert(out.index(new_shown[to + 1]), item)
    else:
        out.insert(out.index(new_shown[to - 1]) + 1, item)
    return out


def move_item(items: list[int], frm: int, to: int) -> list[int]:
    out = list(items)
    n = len(out)
    if frm < 0 or frm >= n or to < 0 or to >= n or frm == to:
        return out
    item = out.pop(frm)
    out.insert(to, item)
    return out


def view_index(pos: int, frm: int, to: int) -> int:
    """0.3.31 (issue #131): CBXOrderLogic.ViewIndex, the entry shown at `pos` while `frm` is dragged to `to`."""
    if to < 0 or frm == to:
        return pos
    if pos == to:
        return frm
    if frm < to and frm <= pos < to:
        return pos + 1
    if frm > to and to < pos <= frm:
        return pos - 1
    return pos


def target_entry(y: float, row_height: float, visible_rows: int, offset: int, first: int, last: int) -> int:
    slot = slot_at(y, row_height)
    if slot < 0 or slot >= visible_rows:
        return -1
    pos = offset + slot
    if first < 0 or pos < first or pos > last:
        return -1
    return pos


def ghost_top(y: float, grab_in_row: float, row_height: float, visible_rows: int) -> float:
    return min(max(y - grab_in_row, -row_height * 0.5), row_height * (visible_rows - 0.5))


# ---------------------------------------------------------------- live radio (0.3.33, issue #156): CBXLiveLogic
LIVE_MAX_REDRAWS = 3
LAND_SECONDS = 2.0
SETTLE_SECONDS = 1.0


def live_hops(live: bool, mode: int) -> bool:
    return live and mode == 2


def live_station_weights(weights: list[int], playable: list[bool], avoid: list[bool], current: int) -> list[int]:
    return [max(w, 0) if i != current and playable[i] and not avoid[i] else 0 for i, w in enumerate(weights)]


def live_may_redraw(tried: int) -> bool:
    return tried <= LIVE_MAX_REDRAWS


def live_known_off(off: bool, seen_for: float, length_ms: int) -> bool:
    return off and length_ms > 0 and seen_for * 1000.0 < length_ms


def live_just_started(position_ms: int) -> bool:
    return 0 <= position_ms < 3000


def live_landing_ms(length_ms: int, r: float) -> int:
    if length_ms < 45000:
        return 0
    ms = int(min(max(r, 0.0), 1.0) * (length_ms - 30000))
    return 0 if ms < 5000 else ms


def live_position(now: float, sound_end_at: float, length_ms: int) -> int:
    if sound_end_at <= 0.0 or length_ms <= 0 or (now - sound_end_at) * 1000.0 >= length_ms:
        return -1
    return max(length_ms - int((sound_end_at - now) * 1000.0), 0)


def live_over(live_ms: int, length_ms: int) -> bool:
    return live_ms >= 0 and length_ms - live_ms <= 3000


def live_behind(position_ms: int, live_ms: int, tolerance_ms: int) -> bool:
    return position_ms >= 0 and live_ms - position_ms > tolerance_ms


def live_clock_lags(position_ms: int, clock_ms: int) -> bool:
    return position_ms >= 0 and clock_ms >= 0 and position_ms - clock_ms > 1500


def live_keeps_ext_pick(candidate_state: int) -> bool:
    return candidate_state in (0, 1)
