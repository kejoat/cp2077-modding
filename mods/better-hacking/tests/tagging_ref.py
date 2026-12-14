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


def evict_count_full(tagged, budget, wanted, evictable, safe_mode, replace_oldest):
    """BHEvictCountFull: removes tags to make room only with "Replace oldest auto-tags" on, never in safe mode."""
    if safe_mode or not replace_oldest:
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


def flush(tagged_total, budget, records, ping, optics, now, safe_mode=False, replace_oldest=True):
    """The budget part of TagSystem.Flush (candidates already accepted).

    In the game (TagSystem.Decide) the evictions and new tags become queued
    requests that the pump applies a few per frame; the decision is the same.
    """
    res = FlushResult()
    ping = sort_candidates(ping)
    optics = sort_candidates(optics)
    ev = [] if (safe_mode or not replace_oldest) else evictable_records(records, now)
    evict = evict_count_full(tagged_total, budget, len(ping), len(ev), safe_mode, replace_oldest)
    res.evicted = [r.id for r in ev[:evict]]
    n = tag_count(tagged_total, budget, len(ping), evict)
    res.tagged = [c.id for c in ping[:n]]
    tagged_total = tagged_total - evict + n
    m = tag_count(tagged_total, budget, len(optics), 0)
    res.tagged += [c.id for c in optics[:m]]
    return res


# ---- frame budget (0.2.1): TagSystem's pump, dedupe and request queue ----


def chunk(remaining, per_frame):
    """BHChunk: items one frame takes; at least 1 while something is left."""
    if remaining <= 0:
        return 0
    return min(remaining, max(per_frame, 1))


def is_recent(age, window):
    """BHIsRecent: a negative age (clock restarted) never matches."""
    return 0.0 <= age < window


# Pump scheduling (0.3.5, issue #52; Handoff.reds)
PUMP_DELAY = 0.01
PUMP_STALE_AFTER = 1.0


def pump_due(pending, asked_at, now):
    """BHPumpDue: schedule a pump step when none is pending, or when the pending one was asked for at least
    PUMP_STALE_AFTER engine seconds ago (it was lost), or the clock went back."""
    if not pending:
        return True
    return now < asked_at or now - asked_at >= PUMP_STALE_AFTER


def clamp_budget(budget):
    """BHClampBudget: the slider range 4..32."""
    return max(4, min(32, budget))


def effective_budget(slider, from_pool, pool_cap):
    """BHEffectiveBudget: the pool size with the native atlas fix (if chosen), else the slider."""
    if from_pool and pool_cap > 0:
        return clamp_budget(pool_cap)
    return clamp_budget(slider)


# TagSystem constants
DEDUPE_WINDOW = 2.0
MAX_RECENT = 64
MAX_INTAKE = 48
INTAKE_PER_FRAME = 8
MAX_QUEUE = 24
ACCEPT_PER_FRAME = 6
MAX_OPS = 64
OPS_PER_FRAME = 2
MAX_RECORDS = 48
MAX_PUMP_FRAMES = 600


@dataclass
class Recent:
    """TagSystem.IsRecent / Remember: (kind, id, time), oldest dropped past MAX_RECENT."""

    entries: list = field(default_factory=list)

    def is_recent(self, kind, eid, now):
        return any(k == kind and i == eid and is_recent(now - t, DEDUPE_WINDOW) for k, i, t in self.entries)

    def remember(self, kind, eid, now):
        if len(self.entries) >= MAX_RECENT:
            self.entries.pop(0)
        self.entries.append((kind, eid, now))


@dataclass
class Op:
    id: int
    untag: bool
    record: bool = True


@dataclass
class Frame:
    """What one pump frame did (the game calls the frame budget limits)."""

    phase: str
    items: int = 0
    tags: int = 0
    untags: int = 0


class Pump:
    """Model of TagSystem's pump with a fake world.

    The world: `tagged` = set of tagged ids (the TaggedObjectsList), `alive` = ids that exist and are
    attached; every alive id is a valid, enemy-type candidate inside the window. Only the scheduling
    and budget logic is modelled; the per-object checks are TagSystem's.
    """

    def __init__(self, budget=16, replace_oldest=False, safe_mode=False):
        self.budget = clamp_budget(budget)
        self.replace_oldest = replace_oldest
        self.safe_mode = safe_mode
        self.recent = Recent()
        self.intake = []
        self.queue = []
        self.acc = []
        self.ops = []
        self.records = {}  # id -> time
        self.tagged = set()
        self.alive = set()
        self.accepting = False
        self.decide_pending = False
        self.switch_wait = False
        self.flush_due = None  # frame at which the flush timer fires
        self.frames = []
        self.frame_no = 0
        self.deduped = 0
        self.dropped = 0
        self.budget_stops = 0

    # hooks
    def offer(self, kind, eid, now):
        if not kind_allowed(kind, self.safe_mode):
            return
        if self.recent.is_recent(kind, eid, now):
            self.deduped += 1
            return
        if len(self.intake) >= MAX_INTAKE:
            self.dropped += 1
            return
        self.recent.remember(kind, eid, now)
        self.intake.append((kind, eid))

    def enqueue(self, eid):
        if eid in self.queue:
            return
        if len(self.queue) >= MAX_QUEUE:
            self.dropped += 1
            return
        self.queue.append(eid)
        if self.flush_due is None and not self.accepting:
            self.flush_due = self.frame_no + 15  # 0.25 s at 60 fps

    def push_op(self, eid, untag, record=True):
        self.ops = [o for o in self.ops if o.id != eid]
        if len(self.ops) >= MAX_OPS:
            self.dropped += 1
            return
        self.ops.append(Op(eid, untag, record))

    def has_work(self):
        return bool(self.intake) or (self.accepting and bool(self.queue)) or self.decide_pending or bool(self.ops)

    # one frame (DelaySystem next-frame callback)
    def step(self, now):
        self.frame_no += 1
        if self.flush_due is not None and self.frame_no >= self.flush_due:
            self.flush_due = None
            if self.queue:
                self.accepting = True
        if not self.has_work():
            # Pump idle; in the game the flush timer (DelayCallback) restarts it.
            return self.flush_due is not None
        f = Frame("idle")
        if self.intake:
            f.phase = "intake"
            for _ in range(chunk(len(self.intake), INTAKE_PER_FRAME)):
                kind, eid = self.intake.pop(0)
                f.items += 1
                if eid in self.alive and kind != K_DOWN:
                    self.enqueue(eid)
                elif kind == K_DOWN:
                    self.push_op(eid, True, False)
                    self.records.pop(eid, None)
        elif self.accepting:
            f.phase = "accept"
            for _ in range(chunk(len(self.queue), ACCEPT_PER_FRAME)):
                eid = self.queue.pop(0)
                f.items += 1
                if eid in self.alive:
                    if eid in self.tagged:
                        if eid in self.records:
                            self.records[eid] = now
                    else:
                        self.acc.append(eid)
            if not self.queue:
                self.accepting = False
                self.decide_pending = True
        elif self.decide_pending:
            f.phase = "decide"
            self.decide(now)
        elif self.ops:
            f.phase = "ops"
            self.ops_chunk(f, now)
        self.frames.append(f)
        return self.has_work() or self.flush_due is not None

    def decide(self, now):
        self.decide_pending = False
        ping, self.acc = self.acc, []
        if not ping:
            return
        tagged = len(self.tagged) + sum(1 for o in self.ops if not o.untag)
        ev = []
        if not self.safe_mode and self.replace_oldest:
            ev = sorted((r for r in self.records.items() if r[1] < now), key=lambda r: r[1])
        evict = evict_count_full(tagged, self.budget, len(ping), len(ev), self.safe_mode, self.replace_oldest)
        for eid, _ in ev[:evict]:
            self.push_op(eid, True, False)
            self.records.pop(eid, None)
        n = tag_count(tagged, self.budget, len(ping), evict)
        for eid in ping[:n]:
            self.push_op(eid, False, True)

    def ops_chunk(self, f, now):
        if self.switch_wait:
            self.switch_wait = False
            f.phase = "wait"
            return
        untag = self.ops[0].untag
        tagged = len(self.tagged)
        full = False
        done = 0
        while done < OPS_PER_FRAME and not full and self.ops and self.ops[0].untag == untag:
            op = self.ops[0]
            if untag:
                self.ops.pop(0)
                if op.id in self.alive and op.id in self.tagged:
                    self.tagged.discard(op.id)
                    f.untags += 1
            else:
                if tagged >= self.budget:
                    full = True
                else:
                    self.ops.pop(0)
                    if op.id in self.alive and op.id not in self.tagged:
                        self.tagged.add(op.id)
                        tagged += 1
                        f.tags += 1
                        if op.record and (op.id in self.records or len(self.records) < MAX_RECORDS):
                            self.records[op.id] = now
            done += 1
        if full:
            before = len(self.ops)
            self.ops = [o for o in self.ops if o.untag]
            self.budget_stops += before - len(self.ops)
        if untag and self.ops and not self.ops[0].untag:
            self.switch_wait = True

    def run(self, now, max_frames=MAX_PUMP_FRAMES):
        """Runs frames until idle; returns the number of frames (fails past max_frames)."""
        n = 0
        while self.step(now):
            n += 1
            if n > max_frames:
                raise AssertionError("pump did not finish")
        return n
