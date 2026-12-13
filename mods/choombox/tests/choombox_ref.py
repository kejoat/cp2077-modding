# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Reference implementation of the pure logic of Choombox.

Mirrors, function by function (snake_case here):
  - r6/scripts/Choombox/Selector.reds  (CBXSelector)
  - r6/scripts/Choombox/Codec.reds     (CBXCodec, CBXPlaylist)
  - r6/scripts/Choombox/Segments.reds  (CBXSegments.Classify, CBXSegmentLogic)
  - r6/scripts/Choombox/RadioControl.reds (CBXRadioLogic)
redscript uses 32-bit floats; the tests avoid values where that matters.
"""

from __future__ import annotations

import math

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

def _idiv(a: int, b: int) -> int:
    """redscript Int32 division truncates toward zero."""
    q = abs(a) // abs(b)
    return q if (a >= 0) == (b >= 0) else -q


def side_bar(w: float, h: float) -> float:
    if w <= 0.0 or h <= 0.0:
        return 0.0
    w169 = h * 16.0 / 9.0
    return 0.0 if w <= w169 + 1.0 else (w - w169) * 0.5


def use_shifted(raw_x: float, shifted_x: float, width: float, shift: float) -> bool:
    if shift <= 0.0:
        return False
    raw_on = 0.0 <= raw_x <= width
    shifted_on = 0.0 <= shifted_x <= width
    return not (raw_on and not shifted_on)


def drag_offset(local_x: float, width: float, fraction: float, knob: float) -> float:
    if 0.0 <= local_x <= width:
        return 0.0
    centre = min(max(fraction, 0.0), 1.0) * (width - knob) + knob * 0.5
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


# ------------------------------------------------------------- store (0.3.2)


def segments_to_save(stored: list[bool], wanted: list[bool]) -> list[int]:
    """Indices (news, ads, DJ talk) whose Mod Settings value must be rewritten
    (CBXStoreLogic.BoolDiffers per value: compare before write)."""
    return [i for i, (a, b) in enumerate(zip(stored, wanted)) if a != b]


# -------------------------------------------------- between songs (0.3.4)
# Mirrors CBXSegmentLogic in Segments.reds.

GAP_SECONDS = 2.0
JINGLE_MAX_SECONDS = 20.0
JINGLE_CONFIRM_SECONDS = 2.5
JINGLE_TIMEOUT_SECONDS = 25.0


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


def status_line(counts: list[int], last: list[float], requested: int, now: float) -> str:
    if len(counts) < 4 or len(last) < 4:
        return ""
    extra = f", {requested} on NEXT" if requested > 0 else ""
    line = ("This session:  " + part("Jingles", counts[2], last[2], now, extra) + "  |  "
            + part("News", counts[1], last[1], now, "") + "  |  " + part("DJ talk", counts[3], last[3], now, ""))
    if counts[0] > 0:
        line += "  |  " + part("Other", counts[0], last[0], now, "")
    return line


# ------------------------------------- keep segments when skipping (0.3.5)
# Mirrors CBXCadence in Segments.reds.

ACTION_SONG, ACTION_JINGLE, ACTION_END_SONG, ACTION_JINGLE_THEN_ANNOUNCEMENT = 0, 1, 2, 3
RETRY_SECONDS = 180.0
END_CONFIRM_SECONDS = 5.0
END_LEAD_MS = 1500
ANNOUNCEMENT_TIMEOUT_SECONDS = 180.0


def announcement_interval(speaker: int) -> float:
    """Real-time pause of the host's loop in radio_content.questphase (2.51)."""
    if speaker in (0, 1):
        return 720.0
    if speaker == 4:
        return 600.0
    return 0.0


def announcement_enabled(speaker: int, news_on: bool, dj_on: bool) -> bool:
    if speaker == 0:
        return news_on
    if speaker in (1, 4):
        return dj_on
    return False


def announcement_due(speaker: int, news_on: bool, dj_on: bool, since_heard: float, since_try: float) -> bool:
    interval = announcement_interval(speaker)
    if interval <= 0.0 or not announcement_enabled(speaker, news_on, dj_on):
        return False
    return since_heard >= interval and since_try >= RETRY_SECONDS


def jitter(r: float) -> int:
    return pick_index(3, r) - 1


def jingle_target(every: int, jit: int) -> int:
    return max(every + jit, 1)


def songs_left(songs: int, target: int) -> int:
    return max(target - songs, 0)


def next_action(keep_on: bool, song_playing: bool, ads_on: bool, blip_count: int, songs: int, target: int,
                ann_due: bool, can_end_song: bool) -> int:
    if not keep_on or not song_playing:
        return ACTION_SONG
    jingles = ads_on and blip_count > 0
    if ann_due:
        if can_end_song:
            return ACTION_END_SONG
        if jingles:
            return ACTION_JINGLE_THEN_ANNOUNCEMENT
    if jingles and songs >= target:
        return ACTION_JINGLE
    return ACTION_SONG


def cadence_status(keep_on: bool, jingles: bool, left: int, ann_due: bool, speaker: int) -> str:
    if not keep_on:
        return ""
    if ann_due:
        return "News due" if speaker == 0 else "DJ talk due"
    if not jingles:
        return ""
    if left <= 0:
        return "Jingle on the next skip"
    return f"Next jingle in ~{left} " + ("song" if left == 1 else "songs")


class CadenceSim:
    """The director's per-station bookkeeping (CBXSystem: CountSong, SegmentHeard,
    StartSegment), for simulations. A jingle the director requests restarts the
    count; natural songs and skips add one."""

    def __init__(self, every: int, blips: int, ads_on: bool = True, rng=None):
        self.every = every
        self.blips = blips
        self.ads_on = ads_on
        self.rng = rng
        self.songs = 1  # the song playing now
        self.jit = jitter(rng.random()) if rng else 0

    def segment_heard(self) -> None:
        self.songs = 0
        self.jit = jitter(self.rng.random()) if self.rng else 0

    def next(self, ann_due: bool = False, can_end_song: bool = False) -> int:
        target = jingle_target(self.every, self.jit)
        action = next_action(True, True, self.ads_on, self.blips, self.songs, target, ann_due, can_end_song)
        if action in (ACTION_JINGLE, ACTION_JINGLE_THEN_ANNOUNCEMENT):
            self.segment_heard()
        self.songs += 1  # the next song (after the segment, or the skip's own song)
        return action
