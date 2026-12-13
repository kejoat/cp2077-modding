# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Python reference of the pure logic in r6/scripts/CPDiag/Logic.reds."""

from __future__ import annotations

AXIS_DEADZONE = 0.1
MAX_LINES_PER_SECOND = 40
RING_CAPACITY = 256
MARK_COOLDOWN = 1.0
POLL_INTERVAL = 0.25
METER_POLLS = 4

NONE, START, STOP, REVERSE = 0, 1, 2, 3


def axis_event(prev: float, value: float, deadzone: float = AXIS_DEADZONE) -> int:
    was_on = abs(prev) > deadzone
    is_on = abs(value) > deadzone
    if not was_on and is_on:
        return START
    if was_on and not is_on:
        return STOP
    if was_on and is_on and (prev > 0.0) != (value > 0.0):
        return REVERSE
    return NONE


def stamina_band(percent: float) -> int:
    if percent <= 0.0:
        return 0
    if percent < 10.0:
        return 1
    if percent < 100.0:
        return 2
    return 3


def dilation_changed(prev: float, value: float) -> bool:
    return abs(prev - value) > 0.01


class Rate:
    """CPDiagRate: a fixed one-second window."""

    def __init__(self) -> None:
        self.reset()

    def reset(self) -> None:
        self.window_start = -1000.0
        self.count = 0
        self.suppressed = 0

    def roll(self, now: float) -> int:
        if now - self.window_start >= 1.0 or now < self.window_start:
            dropped = self.suppressed
            self.window_start = now
            self.count = 0
            self.suppressed = 0
            return dropped
        return 0

    def allow(self, max_lines: int) -> bool:
        if self.count < max_lines:
            self.count += 1
            return True
        self.suppressed += 1
        return False


class Ring:
    """CPDiagRing: fixed-size ring of (time, text)."""

    def __init__(self, capacity: int) -> None:
        self.capacity = max(capacity, 1)
        self.times = [0.0] * self.capacity
        self.texts = [""] * self.capacity
        self.next = 0
        self.count = 0

    def clear(self) -> None:
        self.next = 0
        self.count = 0

    def push(self, time: float, text: str) -> None:
        self.times[self.next] = time
        self.texts[self.next] = text
        self.next = (self.next + 1) % self.capacity
        if self.count < self.capacity:
            self.count += 1

    def since(self, start_time: float) -> list[tuple[float, str]]:
        start = (self.next - self.count + self.capacity) % self.capacity
        out = []
        for i in range(self.count):
            k = (start + i) % self.capacity
            if self.times[k] >= start_time:
                out.append((self.times[k], self.texts[k]))
        return out


def meter_line_due(polls: int, scanning: bool) -> bool:
    """Frame meter (0.1.2): a perf line every METER_POLLS polls, and a last partial one when the scanner went off."""
    return polls >= METER_POLLS or (not scanning and polls > 0)


def per_second(count: int, seconds: float) -> float:
    return count / seconds if seconds > 0.0 else 0.0
