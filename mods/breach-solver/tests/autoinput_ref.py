# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Reference of the auto-solve sequencer in r6/scripts/BreachSolver/AutoInput.reds.

The pure functions mirror their redscript namesakes line by line
(BSAutoGuard, BSAutoConfirm, BSAutoNextCell, BSAutoDelaySeconds,
BSAutoPickSound, BSAutoLastHold, BSAutoIsLastPick). ``AutoSolver``
mirrors the redscript class's state machine (phases, one pick in flight,
timers, stop rules) against a fake session, so the abort logic can be tested
offline. Keep both in sync with the .reds file.
"""

from __future__ import annotations

# BSAutoStop codes
NONE = 0
DISABLED = 1
MODE_OFF = 2
NOT_IN_PROGRESS = 3
CONTROLLER_GONE = 4
WHITELIST = 5
NEW_BOARD = 6
NO_ROUTE = 7
OFF_ROUTE = 8
MISMATCH = 9
NO_CONFIRM = 10
REFUSED = 11
UNAVAILABLE = 12
PLAYER_PICK = 13

IN_PROGRESS = 1
SUCCEEDED = 2
FAILED = 3


def guard(enabled, auto_mode, ctrl_alive, whitelist, game_state, serial_start, serial_now):
    if not ctrl_alive:
        return CONTROLLER_GONE
    if not enabled:
        return DISABLED
    if not auto_mode:
        return MODE_OFF
    if whitelist:
        return WHITELIST
    if serial_now != serial_start:
        return NEW_BOARD
    if game_state != IN_PROGRESS:
        return NOT_IN_PROGRESS
    return NONE


def confirm(in_flight, expected, got):
    if not in_flight:
        return PLAYER_PICK
    if got != expected:
        return MISMATCH
    return NONE


def next_cell(route, picks):
    k = len(picks)
    if k > len(route):
        return -1
    for i in range(k):
        if route[i] != picks[i]:
            return -1
    if k == len(route):
        return -2
    return route[k]


def delay_seconds(step_delay_ms):
    ms = max(20, min(2000, step_delay_ms))
    return ms / 1000.0


# BSPickSound
DING, CLICK, SOUND_OFF = 0, 1, 2


def pick_sound(sound):
    """BSAutoPickSound: event name per "Pick sound", None = silent (n"None")."""
    if sound == CLICK:
        return "ui_hacking_press"
    if sound == SOUND_OFF:
        return None
    return "ui_menu_map_pin_created"


DEFAULT_STEP_DELAY_MS = 150  # AutoSettings.stepDelayMs (0..1000)
PICK_PULSE_SECONDS = 0.45  # BSAutoPickPulseSeconds


def last_hold(step_delay_ms, effects, sound):
    """BSAutoLastHold: how long the last pick's cue plays before the pick goes out (issue #28)."""
    if not effects and not sound:
        return 0.0
    return max(delay_seconds(step_delay_ms), PICK_PULSE_SECONDS)


def is_last_pick(picks_made, route_length):
    return picks_made + 1 == route_length


# ---- state machine (AutoSolver) ----

IDLE, ARMED, RUNNING, DONE, STOPPED = 0, 1, 2, 3, 4
TIMER_NONE, TIMER_DELAY, TIMER_CONFIRM = 0, 1, 2


class FakeSession:
    """What AutoSolver reads from Session; the test drives it."""

    def __init__(self, n, route):
        self.n = n
        self.route = list(route)
        self.picks = []
        self.plan_ready = True
        self.plan_found = True
        self.state = IN_PROGRESS
        self.serial = 1
        self.alive = True
        self.whitelist = False
        self.logic = True
        self.note = ""
        self.auto = None

    def on_pick(self, cell):
        """Session.OnPick: record the pick, then forward it."""
        self.picks.append(cell)
        self.auto.on_pick(cell)


class FakeNative:
    """The plugin: status, and what SelectCell does with a pick."""

    def __init__(self, session, status=0, mode="sync"):
        self.session = session
        self.status = status
        self.mode = mode  # sync: confirms inside the call; async: later; silent: never; refuse: returns False
        self.calls = []
        self.pending = []

    def select(self, row, col):
        self.calls.append((row, col))
        cell = row * self.session.n + col
        if self.mode == "refuse":
            return False
        if self.mode == "sync":
            self.session.on_pick(cell)
        elif self.mode == "async":
            self.pending.append(cell)
        return True

    def deliver(self):
        cells, self.pending = self.pending, []
        for c in cells:
            self.session.on_pick(c)


class AutoSolver:
    def __init__(self, session, native, enabled=True, auto_mode=True, on_open=False,
                 step_delay_ms=DEFAULT_STEP_DELAY_MS, effects=True, sound=DING):
        self.s = session
        self.native = native
        session.auto = self
        self.enabled = enabled
        self.auto_mode = auto_mode
        self.on_open = on_open
        self.step_delay_ms = step_delay_ms
        self.phase = IDLE
        self.in_flight = False
        self.expected = -1
        self.pick_id = 0
        self.sent = 0
        self.serial_start = 0
        self.blocked = False
        self.timer = TIMER_NONE
        self.timer_pick = 0
        self.timer_seconds = 0.0
        self.stops = []  # stop codes logged while active
        self.effects = effects
        self.cues = []  # effects played: ("pick", cell), ("finish", cells)
        self.sound = sound
        self.sounds = []  # sound events played, one per confirmed pick
        self.pre_cued = False  # the last pick's cue played, its pick held back (issue #28)
        self.pre_cued_cell = 0
        self.cue_log = []  # (cell, picks sent before the cue): shows whether a cue came before its pick

    def is_active(self):
        return self.phase in (ARMED, RUNNING)

    def on_hotkey(self):
        if not self.auto_mode:
            return
        self.arm()

    def on_capture(self, serial):
        if self.is_active():
            self.stop(NEW_BOARD)
        self.blocked = False
        self.phase = IDLE
        self.pre_cued = False
        self.serial_start = serial
        if self.auto_mode and self.on_open:
            self.arm()

    def arm(self):
        if self.phase == RUNNING:
            return
        if self.blocked:
            return
        if self.native.status != 0:
            self.stop(UNAVAILABLE)
            return
        self.phase = ARMED
        self.try_start()

    def try_start(self):
        if self.phase != ARMED:
            return
        s = self.s
        if not s.plan_ready or s.state != IN_PROGRESS:
            return
        if not s.plan_found:
            self.stop(NO_ROUTE)
            return
        self.phase = RUNNING
        self.serial_start = s.serial
        self.sent = 0
        self.pre_cued = False
        self.start_timer(TIMER_DELAY, delay_seconds(0))  # 0.2.8: no lock-on pulse, no start pause

    def step(self):
        if self.phase != RUNNING or self.in_flight:
            return
        s = self.s
        alive = s.alive
        whitelist = alive and s.whitelist
        state = s.state if alive else 0
        serial = s.serial if alive else self.serial_start
        code = guard(self.enabled, self.auto_mode, alive, whitelist, state, self.serial_start, serial)
        if code:
            self.stop(code)
            return
        nxt = next_cell(s.route, s.picks)
        if nxt == -2:
            self.finish()
            return
        if nxt < 0:
            self.stop(OFF_ROUTE)
            return
        if not s.logic:
            self.stop(CONTROLLER_GONE)
            return
        if is_last_pick(len(s.picks), len(s.route)) and not (self.pre_cued and self.pre_cued_cell == nxt):
            hold = last_hold(self.step_delay_ms, self.effects, pick_sound(self.sound) is not None)
            if hold > 0.0:
                self.pre_cued = True
                self.pre_cued_cell = nxt
                self.pick_cue(nxt)
                self.start_timer(TIMER_DELAY, hold)
                return
        row, col = divmod(nxt, s.n)
        self.pick_id += 1
        self.in_flight = True
        self.expected = nxt
        self.sent += 1
        pid = self.pick_id
        ok = self.native.select(row, col) if self.native.status == 0 else False
        if self.pick_id != pid or not self.in_flight:
            return
        if not ok:
            self.blocked = True
            self.stop(REFUSED)
            return
        self.timer_pick = pid
        self.start_timer(TIMER_CONFIRM, 1.0)

    def on_pick(self, cell):
        if self.phase != RUNNING:
            return
        code = confirm(self.in_flight, self.expected, cell)
        if code:
            self.stop(code)
            return
        self.in_flight = False
        if self.pre_cued and self.pre_cued_cell == cell:
            self.pre_cued = False  # its cue played before the pick
        else:
            self.pick_cue(cell)
        if next_cell(self.s.route, self.s.picks) == -2:
            self.finish()
            return
        self.start_timer(TIMER_DELAY, delay_seconds(self.step_delay_ms))

    def pick_cue(self, cell):
        """PickCue: the pulse (with effects) and the pick sound."""
        self.cue_log.append((cell, len(self.native.calls)))
        if self.effects:
            self.cues.append(("pick", cell))
        ev = pick_sound(self.sound)
        if ev is not None:
            self.sounds.append(ev)

    def on_state(self, value):
        self.s.state = value
        if self.phase == ARMED:
            self.try_start()
            return
        if self.phase != RUNNING:
            return
        if value == SUCCEEDED:
            self.finish()
        elif value != IN_PROGRESS:
            self.stop(NOT_IN_PROGRESS)

    def finish(self):
        was_running = self.phase == RUNNING
        self.stop_timer()
        self.in_flight = False
        self.phase = DONE
        if was_running and self.effects:
            self.cues.append(("finish", list(self.s.picks)))

    def stop(self, code):
        if code in (NO_CONFIRM, REFUSED):
            self.blocked = True
        was_active = self.is_active() or code == UNAVAILABLE
        self.stop_timer()
        self.in_flight = False
        self.phase = STOPPED
        if was_active:
            self.stops.append(code)
            self.s.note = "auto-solve stopped"

    def start_timer(self, kind, seconds):
        self.stop_timer()
        self.timer = kind
        self.timer_seconds = seconds

    def stop_timer(self):
        self.timer = TIMER_NONE

    def fire_timer(self):
        """The ink animation finished (UI time passed)."""
        kind, self.timer = self.timer, TIMER_NONE
        if kind == TIMER_DELAY:
            self.step()
        elif kind == TIMER_CONFIRM and self.phase == RUNNING and self.in_flight and self.timer_pick == self.pick_id:
            self.stop(NO_CONFIRM)

    def run(self, max_timers=100):
        """Fire timers until none is pending."""
        for _ in range(max_timers):
            if self.timer == TIMER_NONE:
                return
            self.fire_timer()
