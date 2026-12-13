// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Pure logic of the input trace, mirrored by tests/cpdiag_ref.py: axis
// coalescing, stamina thresholds, the write rate limit and the ring buffer
// for marks. No game calls here.

module CPDiag

public abstract class CPDiagLogic {
  // Axis values below this count as released (keyboard axes are exactly 0
  // or +-1, sticks drift a little).
  public static func AxisDeadzone() -> Float {
    return 0.1;
  }

  // Coalesced axis event for a change from prev to value:
  // 0 = nothing to log, 1 = start, 2 = stop, 3 = reversed (sign flip while
  // held). Every other change of a held axis is dropped.
  public static func AxisEvent(prev: Float, value: Float, deadzone: Float) -> Int32 {
    let wasOn: Bool = AbsF(prev) > deadzone;
    let isOn: Bool = AbsF(value) > deadzone;
    if !wasOn && isOn {
      return 1;
    }
    if wasOn && !isOn {
      return 2;
    }
    if wasOn && isOn && NotEquals(prev > 0.0, value > 0.0) {
      return 3;
    }
    return 0;
  }

  public static func AxisEventName(event: Int32) -> String {
    switch event {
      case 1:
        return "start";
      case 2:
        return "stop";
      case 3:
        return "reverse";
      default:
        return "";
    }
  }

  // Stamina band for a pool value in percent: 0 = empty (<= 0), 1 = below
  // 10 %, 2 = below 100 %, 3 = full. A band change is logged, so the log
  // shows every crossing of 0 %, 10 % and 100 % and nothing in between.
  public static func StaminaBand(percent: Float) -> Int32 {
    if percent <= 0.0 {
      return 0;
    }
    if percent < 10.0 {
      return 1;
    }
    if percent < 100.0 {
      return 2;
    }
    return 3;
  }

  // At most this many trace lines per second go to the file; the rest is
  // counted and reported as one line (the ring buffer still keeps them).
  public static func MaxLinesPerSecond() -> Int32 {
    return 40;
  }

  // Ring buffer size (events kept for marks).
  public static func RingCapacity() -> Int32 {
    return 256;
  }

  // Seconds between two marks (a held key or key repeat writes one mark).
  public static func MarkCooldown() -> Float {
    return 1.0;
  }

  // Interval of the time-dilation check (seconds, real time).
  public static func PollInterval() -> Float {
    return 0.25;
  }

  // Time dilation is logged when it changes by more than this.
  public static func DilationChanged(prev: Float, value: Float) -> Bool {
    return AbsF(prev - value) > 0.01;
  }

  // Known time dilation reasons (2.51 scripts plus our mods), checked by name
  // in the poll (0.1.2). Bit i of the mask = reason i is active.
  public static func DilationReasons() -> array<CName> {
    return [
      n"focusMode", n"quickHackScreen", n"sandevistan", n"kereznikov", n"focusedStatePerkDilation", n"timeDilation",
      n"photomode", n"ChoomboxMenu"
    ];
  }

  public static func ReasonMask(ts: ref<TimeSystem>) -> Int32 {
    let mask: Int32 = 0;
    if !IsDefined(ts) {
      return mask;
    }
    let names: array<CName> = CPDiagLogic.DilationReasons();
    let bit: Int32 = 1;
    let i: Int32 = 0;
    while i < ArraySize(names) {
      if ts.IsTimeDilationActive(names[i]) {
        mask = mask | bit;
      }
      bit = bit * 2;
      i += 1;
    }
    return mask;
  }

  public static func ReasonText(mask: Int32) -> String {
    let names: array<CName> = CPDiagLogic.DilationReasons();
    let out: String = "";
    let bit: Int32 = 1;
    let i: Int32 = 0;
    while i < ArraySize(names) {
      if (mask & bit) != 0 {
        out += (StrLen(out) > 0 ? ", " : "") + NameToString(names[i]);
      }
      bit = bit * 2;
      i += 1;
    }
    return "[" + out + "]";
  }

  // Frame meter: a line after every MeterPolls() polls (1 s real time), and
  // the last (partial) one when the scanner went off.
  public static func MeterPolls() -> Int32 {
    return 4;
  }

  public static func MeterLineDue(polls: Int32, scanning: Bool) -> Bool {
    return polls >= CPDiagLogic.MeterPolls() || (!scanning && polls > 0);
  }

  public static func PerSecond(count: Int32, seconds: Float) -> Float {
    return seconds > 0.0 ? Cast<Float>(count) / seconds : 0.0;
  }
}

// Write rate limit: a fixed one-second window.
public class CPDiagRate {
  private let m_windowStart: Float;
  private let m_count: Int32;
  private let m_suppressed: Int32;

  public func Reset() {
    this.m_windowStart = -1000.0;
    this.m_count = 0;
    this.m_suppressed = 0;
  }

  // Returns the number of lines suppressed in the window that just ended
  // (> 0 only once, when a new window starts), or 0.
  public func Roll(now: Float) -> Int32 {
    if now - this.m_windowStart >= 1.0 || now < this.m_windowStart {
      let dropped: Int32 = this.m_suppressed;
      this.m_windowStart = now;
      this.m_count = 0;
      this.m_suppressed = 0;
      return dropped;
    }
    return 0;
  }

  // Call Roll first. Whether one more line may be written in this window.
  public func Allow(max: Int32) -> Bool {
    if this.m_count < max {
      this.m_count += 1;
      return true;
    }
    this.m_suppressed += 1;
    return false;
  }
}

// Fixed-size ring of (engine time, text). Push overwrites the oldest entry.
public class CPDiagRing {
  private let m_times: array<Float>;
  private let m_texts: array<String>;
  private let m_capacity: Int32;
  private let m_next: Int32;
  private let m_count: Int32;

  public static func Create(capacity: Int32) -> ref<CPDiagRing> {
    let r: ref<CPDiagRing> = new CPDiagRing();
    r.m_capacity = Max(capacity, 1);
    ArrayResize(r.m_times, r.m_capacity);
    ArrayResize(r.m_texts, r.m_capacity);
    r.m_next = 0;
    r.m_count = 0;
    return r;
  }

  public func Clear() {
    this.m_next = 0;
    this.m_count = 0;
  }

  public func Count() -> Int32 {
    return this.m_count;
  }

  public func Push(time: Float, text: String) {
    this.m_times[this.m_next] = time;
    this.m_texts[this.m_next] = text;
    this.m_next = (this.m_next + 1) % this.m_capacity;
    if this.m_count < this.m_capacity {
      this.m_count += 1;
    }
  }

  // Entries with time >= from, oldest first, as "[t=...] text". At most
  // capacity entries, so the loop is bounded.
  public func Since(from: Float) -> array<String> {
    let out: array<String>;
    let start: Int32 = (this.m_next - this.m_count + this.m_capacity) % this.m_capacity;
    let i: Int32 = 0;
    while i < this.m_count {
      let k: Int32 = (start + i) % this.m_capacity;
      if this.m_times[k] >= from {
        ArrayPush(out, "[t=" + FloatToStringPrec(this.m_times[k], 3) + "] " + this.m_texts[k]);
      }
      i += 1;
    }
    return out;
  }
}
