// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Feature 8: automatic Berserk and Overclock (decision 4). Every trigger is a
// toggle with hysteresis (CPLogic.EvaluateTrigger): it fires once, then waits
// for its re-arm condition or the end of combat. Overclock never starts on its
// own during Berserk and has one shared anti-spam interval. Sandevistan is
// never triggered automatically.

module Cyberpsycho

public class CPAuto {
  private let m_berserk: ref<CPTrigger>;
  private let m_ramLow: ref<CPTrigger>;
  private let m_crowd: ref<CPTrigger>;
  private let m_lastOverclock: Float;
  private let m_lastCancel: Float;

  public func Init() {
    if !IsDefined(this.m_berserk) {
      this.m_berserk = new CPTrigger();
      this.m_ramLow = new CPTrigger();
      this.m_crowd = new CPTrigger();
      this.m_lastOverclock = -1000000.0;
      this.m_lastCancel = -1000000.0;
    }
  }

  // Manual use also disarms (one activation per arming).
  public func OnBerserkStarted(now: Float) {
    this.Init();
    this.m_berserk.armed = false;
    this.m_berserk.fired = true;
    this.m_berserk.lastFire = now;
  }

  public func Tick(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float) {
    this.Init();
    if !CPAbilities.CanAct(player) {
      return;
    }
    let inCombat: Bool = player.IsInCombat();
    let health: Float = CPAbilities.HealthPercent(player);
    let berserkActive: Bool = CPAbilities.IsBerserkActive(player);

    // Berserk at low health.
    if s.autoBerserk {
      if berserkActive {
        this.m_berserk.armed = false;
      } else {
        let fire: Bool = CPLogic.EvaluateTrigger(
          this.m_berserk,
          inCombat && CPLogic.BerserkCondition(health, s.berserkHealthBelow),
          !inCombat || CPLogic.BerserkRearm(health, s.berserkHealthBelow, s.berserkRearmAbove),
          now,
          s.berserkMinInterval
        );
        if fire {
          let ok: Bool = CPAbilities.ActivateBerserk(player);
          CPDebug(s, "auto: Berserk at " + FloatToString(health) + " % health" + (ok ? "" : " (not ready)"));
          if ok {
            berserkActive = true;
          }
        }
      }
    }

    // Overclock auto-cancel (also for a manual Overclock).
    let overclockActive: Bool = QuickHackableHelper.IsOverclockedStateActive(player);
    if s.overclockAutoCancel && overclockActive && CPLogic.CancelCondition(health, s.overclockCancelBelowHealth)
      && CPLogic.IntervalPassed(this.m_lastCancel, now, 1.0) {
      this.m_lastCancel = now;
      CPAbilities.StopOverclock(player);
      overclockActive = false;
      CPDebug(s, "auto: Overclock cancelled at " + FloatToString(health) + " % health");
    }

    // Overclock RAM triggers (combat only).
    if !s.overclockOnRamLow && !s.overclockOnCrowd {
      return;
    }
    let ram: Float = CPAbilities.RamPercent(player);
    let rearmRamLow: Bool = !inCombat || CPLogic.RamRearm(ram, s.overclockRamBelow, s.overclockRearmRamAbove);
    let rearmCrowd: Bool = !inCombat || CPLogic.RamRearm(ram, s.overclockCrowdRamBelow, s.overclockRearmRamAbove);
    let blocked: Bool = !inCombat || berserkActive || overclockActive || !CPAbilities.IsOverclockReady(player)
      || !CPLogic.IntervalPassed(this.m_lastOverclock, now, s.overclockMinInterval);
    let fireRam: Bool = false;
    let fireCrowd: Bool = false;
    if s.overclockOnRamLow {
      fireRam = CPLogic.EvaluateTrigger(
        this.m_ramLow,
        !blocked && CPLogic.RamLowCondition(ram, health, s.overclockRamBelow, s.overclockMinHealth),
        rearmRamLow,
        now,
        s.overclockMinInterval
      );
    }
    if s.overclockOnCrowd && !fireRam {
      let enemies: Int32 = CPAuto.CombatantCount(player);
      fireCrowd = CPLogic.EvaluateTrigger(
        this.m_crowd,
        !blocked && CPLogic.CrowdCondition(ram, health, enemies, s.overclockCrowdRamBelow, s.overclockMinHealth, s.overclockCrowdEnemies),
        rearmCrowd,
        now,
        s.overclockMinInterval
      );
    }
    if fireRam || fireCrowd {
      let started: Bool = CPAbilities.StartOverclock(player);
      if started {
        this.m_lastOverclock = now;
      }
      CPDebug(s, "auto: Overclock (" + (fireRam ? "low RAM" : "crowd") + ") at " + FloatToString(ram) + " % RAM"
        + (started ? "" : " (not ready)"));
    }
  }

  // A quickhack upload was refused for lack of RAM.
  public func OnHackDenied(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float) {
    this.Init();
    CPDebug(s, "OnHackDenied: quickhack refused for lack of RAM");
    if !s.overclockOnDeniedHack || !CPAbilities.CanAct(player) || CPAbilities.IsBerserkActive(player) {
      return;
    }
    if !CPLogic.IntervalPassed(this.m_lastOverclock, now, s.overclockMinInterval) {
      return;
    }
    if CPAbilities.StartOverclock(player) {
      this.m_lastOverclock = now;
      CPDebug(s, "auto: Overclock after a quickhack failed for lack of RAM");
    }
  }

  // Enemies in combat with the player (the HUD's stealth indicator count).
  public static func CombatantCount(player: ref<PlayerPuppet>) -> Int32 {
    let bb: ref<IBlackboard> = GameInstance.GetBlackboardSystem(player.GetGame()).Get(GetAllBlackboardDefs().UI_Stealth);
    if !IsDefined(bb) {
      return 0;
    }
    return Cast<Int32>(bb.GetUint(GetAllBlackboardDefs().UI_Stealth.numberOfCombatants));
  }
}

// Quickhack wheel: an upload that fails because the hack is locked for lack
// of RAM (EActionInactivityReson.OutOfMemory).
@wrapMethod(QuickhacksListGameController)
private final func ApplyQuickHack(shouldUseUI: Bool) -> Bool {
  // Logged before the vanilla upload runs, so a crash inside it leaves this
  // line as the last one: the hack, its target's class and entity id.
  let hacker: ref<GameObject> = this.GetPlayerControlledObject();
  if IsDefined(hacker) && IsDefined(this.m_selectedData) {
    let targetEntity: ref<Entity> = GameInstance.FindEntityByID(hacker.GetGame(), this.m_selectedData.m_actionOwner);
    CPTrace(hacker.GetGame(), "ApplyQuickHack: \"" + this.m_selectedData.m_title + "\" on "
      + (IsDefined(targetEntity) ? NameToString(targetEntity.GetClassName()) : "<unresolved>")
      + " " + EntityID.ToDebugString(this.m_selectedData.m_actionOwner)
      + (this.m_selectedData.m_isLocked ? " (locked)" : ""));
  }
  let result: Bool = wrappedMethod(shouldUseUI);
  if !result && IsDefined(this.m_selectedData) && this.m_selectedData.m_isLocked
    && Equals(this.m_selectedData.m_actionState, EActionInactivityReson.OutOfMemory) {
    let player: ref<PlayerPuppet> = this.GetPlayerControlledObject() as PlayerPuppet;
    if IsDefined(player) {
      let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(player.GetGame());
      if IsDefined(sys) {
        sys.GetAuto().OnHackDenied(player, sys.GetSettings(), sys.Now());
      }
    }
  }
  return result;
}
