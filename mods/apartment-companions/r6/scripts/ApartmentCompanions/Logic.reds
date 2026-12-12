// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Pure logic: no game state, no side effects. Every function here is mirrored
// by tests/apco_ref.py (snake_case names) and covered by tests/test_apco.py.
// Times are whole game minutes.

module ApartmentCompanions

// Where the player stands on the way to a hatched iguana.
enum ApcoIguanaStage {
  Off = 0,
  NoEggYet = 1,
  EggMissed = 2,
  EggWaitPlayingForTime = 3,
  EggReady = 4,
  Incubating = 5,
  Hatched = 6,
}

enum ApcoCatStage {
  Off = 0,
  Adopted = 1,
  BeforePlayingForTime = 2,
  Ready = 3,
}

public abstract class ApcoLogic {
  // The vanilla quest delay (mws_wat_02): the mod can only shorten it.
  public static func MaxDays() -> Int32 {
    return 90;
  }

  public static func MinutesPerDay() -> Int32 {
    return 1440;
  }

  // "Instant" still waits a few game minutes, so the vanilla placement scene
  // can finish before the hatch fact is set.
  public static func InstantDelayMinutes() -> Int32 {
    return 5;
  }

  public static func ClampDays(days: Int32) -> Int32 {
    return Clamp(days, 0, ApcoLogic.MaxDays());
  }

  public static func DurationMinutes(days: Int32) -> Int32 {
    let d: Int32 = ApcoLogic.ClampDays(days);
    if d == 0 {
      return ApcoLogic.InstantDelayMinutes();
    }
    return d * ApcoLogic.MinutesPerDay();
  }

  // The start fact stores minute + 1, so 0 keeps meaning "not tracked".
  public static func EncodeStart(nowMinutes: Int32) -> Int32 {
    return Max(nowMinutes, 0) + 1;
  }

  // -1 when the start is not tracked yet.
  public static func ElapsedMinutes(startFact: Int32, nowMinutes: Int32) -> Int32 {
    if startFact <= 0 {
      return -1;
    }
    return Max(nowMinutes - (startFact - 1), 0);
  }

  public static func RemainingMinutes(elapsed: Int32, duration: Int32) -> Int32 {
    if elapsed < 0 {
      return duration;
    }
    return Max(duration - elapsed, 0);
  }

  public static func ShouldHatch(
    enabled: Bool,
    placed: Bool,
    hatched: Bool,
    startFact: Int32,
    nowMinutes: Int32,
    days: Int32,
    hatchNow: Bool
  ) -> Bool {
    if !enabled || !placed || hatched {
      return false;
    }
    if hatchNow {
      return true;
    }
    let elapsed: Int32 = ApcoLogic.ElapsedMinutes(startFact, nowMinutes);
    if elapsed < 0 {
      return false;
    }
    return elapsed >= ApcoLogic.DurationMinutes(days);
  }

  public static func IguanaStage(
    enabled: Bool,
    placed: Bool,
    hatched: Bool,
    heistDone: Bool,
    playingForTimeDone: Bool,
    hasEgg: Bool
  ) -> ApcoIguanaStage {
    if !enabled {
      return ApcoIguanaStage.Off;
    }
    if hatched {
      return ApcoIguanaStage.Hatched;
    }
    if placed {
      return ApcoIguanaStage.Incubating;
    }
    if hasEgg {
      if playingForTimeDone {
        return ApcoIguanaStage.EggReady;
      }
      return ApcoIguanaStage.EggWaitPlayingForTime;
    }
    if heistDone {
      return ApcoIguanaStage.EggMissed;
    }
    return ApcoIguanaStage.NoEggYet;
  }

  // The Heist hint applies while the job runs and the egg is still in the penthouse.
  public static func HeistHintApplies(
    enabled: Bool,
    heistActive: Bool,
    hasEgg: Bool,
    placed: Bool,
    hatched: Bool
  ) -> Bool {
    return enabled && heistActive && !hasEgg && !placed && !hatched;
  }

  public static func ShouldRestoreEgg(restoreEnabled: Bool, alreadyRestored: Bool, stage: ApcoIguanaStage) -> Bool {
    return restoreEnabled && !alreadyRestored && Equals(stage, ApcoIguanaStage.EggMissed);
  }

  public static func CatStage(enabled: Bool, adopted: Bool, playingForTimeDone: Bool) -> ApcoCatStage {
    if !enabled {
      return ApcoCatStage.Off;
    }
    if adopted {
      return ApcoCatStage.Adopted;
    }
    if playingForTimeDone {
      return ApcoCatStage.Ready;
    }
    return ApcoCatStage.BeforePlayingForTime;
  }

  // "12 d 5 h", "3 h 20 min", "45 min". Whole units, rounded down.
  public static func FormatDuration(minutes: Int32) -> String {
    let m: Int32 = Max(minutes, 0);
    let perDay: Int32 = ApcoLogic.MinutesPerDay();
    if m >= perDay {
      let days: Int32 = m / perDay;
      let hours: Int32 = (m % perDay) / 60;
      if hours > 0 {
        return IntToString(days) + " d " + IntToString(hours) + " h";
      }
      return IntToString(days) + " d";
    }
    if m >= 60 {
      let h: Int32 = m / 60;
      let rest: Int32 = m % 60;
      if rest > 0 {
        return IntToString(h) + " h " + IntToString(rest) + " min";
      }
      return IntToString(h) + " h";
    }
    return IntToString(m) + " min";
  }

  // ---------------------------------------------------------------- petting

  // Slider maximum of the petting cooldown (in-game minutes).
  public static func PetCooldownMax() -> Int32 {
    return 120;
  }

  // In-game minutes until Nibbles can be petted again; 0 = now. lastPet < 0
  // means "not petted this session". A clock that went backwards (another
  // save loaded) never blocks.
  public static func PetCooldownLeft(lastPet: Int32, nowMinutes: Int32, cooldown: Int32) -> Int32 {
    if lastPet < 0 {
      return 0;
    }
    let elapsed: Int32 = nowMinutes - lastPet;
    if elapsed < 0 {
      return 0;
    }
    return Max(Clamp(cooldown, 0, ApcoLogic.PetCooldownMax()) - elapsed, 0);
  }

  // Cosine of the 2D angle between V's forward vector (fx, fy) and the
  // direction to the cat (dx, dy). Standing on top of the cat counts as facing it.
  public static func FacingCos(fx: Float, fy: Float, dx: Float, dy: Float) -> Float {
    let dl: Float = SqrtF(dx * dx + dy * dy);
    if dl < 0.05 {
      return 1.0;
    }
    let fl: Float = SqrtF(fx * fx + fy * fy);
    if fl < 0.0001 {
      return -1.0;
    }
    return (fx * dx + fy * dy) / (fl * dl);
  }

  // The "Pet" prompt with hysteresis: it appears within 2 m (2D) while V
  // faces the cat (about 40 degrees) and stays up to 2.6 m / about 53 degrees.
  // Never across more than 1.5 m of height (another floor, the cat on a shelf).
  public static func PetPromptNext(wasShown: Bool, distance: Float, heightDiff: Float, facingCos: Float) -> Bool {
    if AbsF(heightDiff) > 1.5 {
      return false;
    }
    if wasShown {
      return distance <= 2.6 && facingCos >= 0.6;
    }
    return distance <= 2.0 && facingCos >= 0.75;
  }

  // The fast prompt check (5 times per second) only runs this close to the cat.
  public static func PetLoopRange() -> Float {
    return 8.0;
  }

  // Visit detection with hysteresis: enter inside `enter`, leave beyond `leave`.
  public static func NextInside(wasInside: Bool, distance: Float, heightDiff: Float, enter: Float, leave: Float, maxHeight: Float) -> Bool {
    let h: Float = AbsF(heightDiff);
    if wasInside {
      return distance <= leave && h <= maxHeight + 1.5;
    }
    return distance <= enter && h <= maxHeight;
  }
}
