# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Reference model of the pure decision logic in r6/scripts/BetterHacking.

Each function mirrors a redscript function of the same name (Types.reds,
TagSystem.reds) one to one, so the logic can be tested without the game.
"""

from __future__ import annotations

from dataclasses import dataclass, field

# BHType
OTHER, CIVILIAN, ENEMY, NETRUNNER, CAMERA, TURRET, ACCESS_POINT, DEVICE = range(8)
# BHGroup
G_NONE, G_ENEMIES, G_NETRUNNERS, G_CAMERAS, G_TURRETS, G_DEVICES = range(6)


def classify_facts(is_puppet, is_civilian, is_netrunner, is_device, is_turret, is_camera, is_access_point):
    """BHClassifyFacts: turrets are checked before cameras (a turret is a SensorDevice too)."""
    if is_puppet:
        if is_civilian:
            return CIVILIAN
        if is_netrunner:
            return NETRUNNER
        return ENEMY
    if is_device:
        if is_turret:
            return TURRET
        if is_camera:
            return CAMERA
        if is_access_point:
            return ACCESS_POINT
        return DEVICE
    return OTHER


def group_of(t):
    """BHGroupOf: access points and other devices share the "devices" group."""
    return {
        ENEMY: G_ENEMIES,
        NETRUNNER: G_NETRUNNERS,
        CAMERA: G_CAMERAS,
        TURRET: G_TURRETS,
        ACCESS_POINT: G_DEVICES,
        DEVICE: G_DEVICES,
    }.get(t, G_NONE)


def group_bit(g):
    """BHGroupBit."""
    return {G_ENEMIES: 1, G_NETRUNNERS: 2, G_CAMERAS: 4, G_TURRETS: 8, G_DEVICES: 16}.get(g, 0)


def mask_has(mask, g):
    """BHMaskHas."""
    bit = group_bit(g)
    return bit != 0 and (mask & bit) != 0


def type_priority(t):
    """BHTypePriority: lower is tagged first."""
    return {NETRUNNER: 0, ENEMY: 1, TURRET: 2, CAMERA: 3, ACCESS_POINT: 4, DEVICE: 5}.get(t, 9)


def stage1(t1):
    """BHStage1: clamp to 0.5..5 s."""
    if t1 < 0.5:
        return 0.5
    if t1 > 5.0:
        return 5.0
    return t1


def stage2(t1, t2):
    """BHStage2: at most 5 s, always above stage 1 (else stage 1 + 0.5 s)."""
    s1 = stage1(t1)
    s2 = t2
    if s2 > 5.0:
        s2 = 5.0
    if s2 <= s1:
        s2 = s1 + 0.5
    return s2


def hold_stage(held, t1, t2):
    """BHHoldStage: 0 none (short press), 1 same type, 2 everything."""
    if held >= stage2(t1, t2):
        return 2
    if held >= stage1(t1):
        return 1
    return 0


def evict_count(tagged, budget, wanted, evictable):
    """BHEvictCount: never evicts unless that makes room for at least one new tag."""
    if wanted <= 0:
        return 0
    need = wanted + tagged - budget
    if need <= 0:
        return 0
    if tagged - evictable >= budget:
        return 0
    return min(need, evictable)


def evict_count_mode(tagged, budget, wanted, evictable, safe_mode):
    """BHEvictCountMode: safe mode never removes a tag to make room."""
    if safe_mode:
        return 0
    return evict_count(tagged, budget, wanted, evictable)


# BHIntakeKind
K_NPC_PING, K_PING_MARK, K_DEVICE_PING, K_NETWORK_DEVICE, K_OPTICS, K_DOWN = range(6)


def kind_allowed(kind, safe_mode):
    """BHKindAllowed: safe mode keeps only NPC Pings and the death/defeat cleanup."""
    if not safe_mode:
        return True
    return kind in (K_NPC_PING, K_PING_MARK, K_DOWN)


def pick_ping_target(primary_ok, alt_ok):
    """BHPickPingTarget: 1 the action's own device, 2 the receiving device, 0 none."""
    if primary_ok:
        return 1
    if alt_ok:
        return 2
    return 0


# BHSweepDecision results
SWEEP_KEEP, SWEEP_FORGET, SWEEP_UNTAG = 0, 1, 2


def sweep_decision(found, tagged, expired, out_of_range, safe_mode):
    """BHSweepDecision: detached or untagged objects are only forgotten; safe mode never untags."""
    if not found or not tagged:
        return SWEEP_FORGET
    if expired or out_of_range:
        return SWEEP_FORGET if safe_mode else SWEEP_UNTAG
    return SWEEP_KEEP


def tag_count(tagged, budget, wanted, evicted):
    """BHTagCount."""
    room = max(budget - (tagged - evicted), 0)
    return min(wanted, room)


def is_expired(age_seconds, lifetime_minutes):
    """BHIsExpired: lifetime 0 = never."""
    if lifetime_minutes <= 0.0:
        return False
    return age_seconds >= lifetime_minutes * 60.0


def is_out_of_range(distance, max_distance):
    """BHIsOutOfRange: beyond twice the auto-tag distance (0 = off)."""
    if max_distance <= 0.0:
        return False
    return distance > 2.0 * max_distance


# ---- model of TagSystem's window and flush ----

PING_WINDOW = 3.0


@dataclass
class Window:
    """TagSystem.OnPingSource: m_windowEnd, m_sourceMask, m_windowByDevice."""

    end: float = -1.0
    mask: int = 0
    by_device: bool = False

    def on_source(self, t, by_device, now):
        """Returns True if the object became a source, False if it is only a candidate."""
        if now > self.end:
            self.mask = 0
            self.by_device = by_device
        elif not by_device and self.by_device:
            return False  # a squad ping forwarded by a device ping
        self.mask |= group_bit(group_of(t))
        self.end = now + PING_WINDOW
        return True

    def is_open(self, now):
        return now <= self.end


@dataclass
class Candidate:
    id: int
    type: int
    distance: float
    optics: bool = False


@dataclass
class Record:
    id: int
    time: float


@dataclass
class FlushResult:
    evicted: list = field(default_factory=list)
    tagged: list = field(default_factory=list)


def sort_candidates(cands):
    """BHSortCandidates: stable insertion sort by type priority, then distance."""
    out = list(cands)
    for i in range(1, len(out)):
        cur = out[i]
        j = i - 1
        while j >= 0 and (
            type_priority(out[j].type) > type_priority(cur.type)
            if type_priority(out[j].type) != type_priority(cur.type)
            else out[j].distance > cur.distance
        ):
            out[j + 1] = out[j]
            j -= 1
        out[j + 1] = cur
    return out


def evictable_records(records, now):
    """TagSystem.EvictableRecords: older than this flush, oldest first (stable)."""
    out = [r for r in records if r.time < now]
    out.sort(key=lambda r: r.time)
    return out


def flush(tagged_total, budget, records, ping, optics, now, safe_mode=False):
    """The budget part of TagSystem.Flush (candidates already accepted).

    In the game the evictions are untagged in the flush and the new tags are
    requested one frame later; the decision is the same.
    """
    res = FlushResult()
    ping = sort_candidates(ping)
    optics = sort_candidates(optics)
    ev = [] if safe_mode else evictable_records(records, now)
    evict = evict_count_mode(tagged_total, budget, len(ping), len(ev), safe_mode)
    res.evicted = [r.id for r in ev[:evict]]
    n = tag_count(tagged_total, budget, len(ping), evict)
    res.tagged = [c.id for c in ping[:n]]
    tagged_total = tagged_total - evict + n
    m = tag_count(tagged_total, budget, len(optics), 0)
    res.tagged += [c.id for c in optics[:m]]
    return res
