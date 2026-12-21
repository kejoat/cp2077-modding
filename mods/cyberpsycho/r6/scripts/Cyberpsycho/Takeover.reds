// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// v0.3.1 (issue #100): during a cyberpsychosis episode the chrome takes over
// aim and trigger. Research and decisions: DESIGN.md "Aim takeover"; the
// short version (2.51 scripts, compile-checked, not seen in game):
//
// - Firing: the player's weapon state machine asks
//   WeaponTransition.IsSemiAutoAction / IsFullAutoAction whether the trigger
//   is pulled (RangedAttack input). Vanilla itself returns true there without
//   input during Valentino's Frenzy (the game's own auto-fire). The hooks
//   below answer from the takeover instead of the input while it runs, so
//   the game's own shoot states fire: recoil, sound, ammo, stimuli, heat.
//   v0.3.2 (owner test of 0.3.1: V fired only on a held trigger or, rarely,
//   with the crosshair on a target): SemiAutoDecisions / FullAutoDecisions
//   evaluate their EnterCondition only while it is enabled, and they enable
//   it only on fire input (RefreshEnterCondition: m_inputValue > 0 or a
//   Valentino's Frenzy shoot state) or on the PSM blackboard bool
//   QuestForceShoot (the quests' forced shooting). The takeover now sets
//   QuestForceShoot, keeps the condition enabled (RefreshEnterCondition
//   wrap) and answers EnterCondition itself; FullAutoDecisions.ToReady stays
//   false while it fires, so a burst is one continuous full-auto run. It
//   fires in bursts whether or not anything is under the crosshair: short
//   random bursts (1-2 s, semi-auto half as long) with 2-3 s pauses, one in
//   five pauses 4-6 s (owner design, v0.3.2).
// - Rounds (v0.3.3, owner): a round is 1 to N bursts (setting "bursts per
//   round"); then V gets control back for 4-8 s, then the next round at
//   random nearby people, until the episode ends.
// - Smooth turns (v0.3.3, owner: switching looked like an aimbot): a new
//   focus is reached over 0.4-0.8 s with an eased overshoot
//   (CPLogic.TakeoverEase); a focus holds 1.2-2.4 s, empty space 1.5-3 s.
// - Free ammo (v0.3.2, setting, default off since v0.3.3): the reserve of each ammo type the takeover
//   used is noted when its gun is first in hand and topped up to that count
//   when the takeover ends (not on load or session end: the loaded save has
//   its own ammo). Magazines still empty and reload as usual.
//   Reloading is the game's own too: an empty magazine goes to NoAmmo, which
//   reloads after 0.3 s without input (NoAmmoDecisions.ToReload).
// - The lowered weapon in public areas: PublicSafeDecisions is told to raise
//   it (ToPublicSafeToReady) and not to lower it (EnterCondition).
// - Aim: TargetingSystem.LookAt with an AimRequest at a world position, the
//   call vanilla uses to turn the player's camera (ForcePlayerLookat_Kurt,
//   quickhack target change). Re-sent every 0.1 s (v0.3.2) with the chest
//   plus a sway offset (three sines, CPLogic.TakeoverSway). It does not end
//   on mouse input, so the player's look input is pulled back at once.
// - Hip fire (v0.3.2: no forced ADS, owner). The weapon keys and wheel are
//   blocked by the game's FirearmsNoSwitch tag, applied only once the chosen
//   gun is in hand (the tag also forces firearms).
// - Spray (v0.3.2): the look-at sweeps between up to three nearby targets
//   and random directions (new focus every 0.5-1.4 s) with a strong sway.
// - Melee: MeleeTransition.WantsToLightAttack / WantsToStrongAttack read the
//   attack input; the hooks answer with short "swing" pulses while the
//   target is within reach. V is not moved; the game's melee lunge closes
//   short gaps.
// - Targets: TargetingSystem.GetTargetParts with the game's TSF_NPC filter
//   (Complete set within the range, plus the Visible set), active NPCs only,
//   no companions, no friendly NPCs, no children; hostiles and police first.
//
// Threads: the state machine hooks may run on worker threads. They only read
// this object's plain Bool fields (through the system) and return a value.
// Everything else runs from the takeover's own DelaySystem callback (game
// thread, generation-guarded, only while a takeover runs) and from the
// psychosis tick (start, stop).

module Cyberpsycho

public class CPTakeoverTick extends DelayCallback {
  public let owner: wref<CPTakeover>;
  public let generation: Int32;

  public func Call() {
    if IsDefined(this.owner) {
      this.owner.OnFastTick(this.generation);
    }
  }
}

public class CPTakeover {
  public let owner: wref<CPPsychosis>;
  private let m_player: wref<PlayerPuppet>;
  // Read by the state machine hooks: plain values only.
  private let m_controls: Bool;
  private let m_fire: Bool;
  private let m_swing: Bool;
  private let m_melee: Bool;
  // v0.3.6 (#107): the gun in hand has the Charge trigger mode (Tech): the
  // takeover holds the trigger for 0.4-1.2 s (m_fire) and releases it.
  private let m_chargeGun: Bool;
  // Everything below: fast tick and start/stop only.
  private let m_generation: Int32;
  private let m_item: ItemID;
  private let m_tried: array<ItemID>;
  private let m_target: wref<GameObject>;
  private let m_nextSearch: Float;
  private let m_startedAt: Float;
  private let m_lastTick: Float;
  private let m_lastDrawAt: Float;
  private let m_drawTries: Int32;
  private let m_magsDone: Int32;
  // v0.3.3: rounds. m_active: the takeover runs for this episode (rounds and
  // rests); m_controls: a round is on (the hooks answer).
  private let m_active: Bool;
  private let m_resting: Bool;
  private let m_restUntil: Float;
  private let m_round: Int32;
  private let m_roundBursts: Int32;
  private let m_burstsDone: Int32;
  // v0.3.3: eased turn from the previous view to the new focus.
  private let m_fromPoint: Vector4;
  private let m_moveStart: Float;
  private let m_moveSeconds: Float;
  private let m_lastAmmo: Int32;
  private let m_shots: Int32;
  private let m_magShots: Int32;
  private let m_stall: Float;
  private let m_pauseUntil: Float;
  private let m_burstUntil: Float;
  private let m_nextSwing: Float;
  private let m_swingOff: Float;
  private let m_swings: Int32;
  private let m_meleeUntil: Float;
  private let m_phaseYaw: Float;
  private let m_phasePitch: Float;
  private let m_gunFx: Bool;
  private let m_looking: Bool;
  // v0.3.2: spray focus (a target or a random point) and look-at pacing.
  private let m_focusUntil: Float;
  private let m_focusTarget: wref<GameObject>;
  private let m_focusPoint: Vector4;
  private let m_focusRandom: Bool;
  private let m_lookAt: Float;
  private let m_aimLogAt: Float;
  private let m_forceShoot: Bool;
  // v0.3.2: free ammo, reserve per ammo type at first use.
  private let m_freeAmmo: Bool;
  private let m_ammoTypes: array<ItemID>;
  private let m_ammoCounts: array<Int32>;

  public static func GunEffect() -> TweakDBID {
    return t"Cyberpsycho.PsychosisTakeover";
  }

  public static func TickSeconds() -> Float {
    return 0.05;
  }

  // ------------------------------------------------------------ read-only access for the hooks
  // The player's takeover, or null (not the player, no system).
  public static func Of(obj: ref<GameObject>) -> ref<CPTakeover> {
    if !IsDefined(obj) || !obj.IsPlayer() {
      return null;
    }
    let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(obj.GetGame());
    if !IsDefined(sys) {
      return null;
    }
    let p: ref<CPPsychosis> = sys.GetPsychosis();
    return IsDefined(p) ? p.GetTakeover() : null;
  }

  public func Controls() -> Bool {
    return this.m_controls;
  }

  public func Fires() -> Bool {
    return this.m_fire;
  }

  // A charge gun is driven: the hooks of the charge states answer from it
  // (held = Fires(), released = not Fires()).
  public func ChargeControls() -> Bool {
    return this.m_controls && !this.m_melee && this.m_chargeGun;
  }

  public func Swings() -> Bool {
    return this.m_swing;
  }

  public func IsMelee() -> Bool {
    return this.m_melee;
  }

  // A gun takeover runs (read-only, for the shoot-state hooks).
  public func GunControls() -> Bool {
    return this.m_controls && !this.m_melee;
  }

  // ------------------------------------------------------------ start and stop
  // Episode start (psychosis tick).
  public func Start(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float) {
    if this.m_active {
      this.Stop(player, "restarted", true);
    }
    if !IsDefined(player) || !IsDefined(s) || !s.psychosisTakeover {
      return;
    }
    if VehicleComponent.IsMountedToVehicle(player.GetGame(), player) || CPQuickslots.IsControllingDevice(player) {
      this.Note("takeover skipped (V is in a vehicle or controlling a device)");
      return;
    }
    this.m_player = player;
    this.m_generation += 1;
    ArrayClear(this.m_tried);
    this.m_startedAt = now;
    this.m_lastTick = now;
    this.m_magsDone = 0;
    this.m_round = 0;
    this.m_resting = false;
    this.m_shots = 0;
    this.m_magShots = 0;
    this.m_swings = 0;
    this.m_target = null;
    this.m_nextSearch = 0.0;
    this.m_pauseUntil = 0.0;
    this.m_burstUntil = 0.0;
    this.m_nextSwing = now + 0.5;
    this.m_focusUntil = 0.0;
    this.m_focusTarget = null;
    this.m_focusRandom = false;
    this.m_lookAt = 0.0;
    this.m_aimLogAt = 0.0;
    this.m_freeAmmo = s.psychosisTakeoverFreeAmmo;
    ArrayClear(this.m_ammoTypes);
    ArrayClear(this.m_ammoCounts);
    this.m_phaseYaw = RandRangeF(0.0, 6.28);
    this.m_phasePitch = RandRangeF(0.0, 6.28);
    this.m_fire = false;
    this.m_swing = false;
    this.m_active = true;
    this.Note("takeover start (rounds of up to " + IntToString(Min(Max(s.psychosisTakeoverBursts, 1), 5))
      + " bursts until the episode ends)");
    this.StartRound(player, s, now);
    this.Schedule(player);
  }

  // v0.3.3: a firing round: the chrome takes over again.
  private func StartRound(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float) {
    this.m_round += 1;
    this.m_resting = false;
    this.m_roundBursts = CPLogic.TakeoverRoundBursts(s.psychosisTakeoverBursts, RandF());
    this.m_burstsDone = 0;
    this.m_pauseUntil = 0.0;
    this.m_burstUntil = 0.0;
    this.m_focusUntil = 0.0;
    this.m_focusTarget = null;
    this.m_focusRandom = false;
    this.m_nextSwing = now + 0.5;
    this.m_controls = true;
    GameInstance.GetTargetingSystem(player.GetGame()).BreakAimSnap(player);
    this.ChooseWeapon(player, now, "round " + IntToString(this.m_round) + " (" + IntToString(this.m_roundBursts)
      + (this.m_roundBursts == 1 ? " burst)" : " bursts)"));
  }

  // v0.3.3: after a round V gets control back for 4-8 s.
  private func Rest(player: ref<PlayerPuppet>, now: Float) {
    let rest: Float = CPLogic.TakeoverRestSeconds(RandF());
    this.m_controls = false;
    this.m_fire = false;
    this.m_chargeGun = false;
    this.m_swing = false;
    this.m_resting = true;
    this.m_restUntil = now + rest;
    this.m_focusTarget = null;
    this.RemoveEffects(player);
    this.StopLook(player);
    this.SetForceShoot(player, false);
    this.Note("takeover round " + IntToString(this.m_round) + " over (" + IntToString(this.m_shots) + " shots, "
      + IntToString(this.m_swings) + " swings so far); control back for " + FloatToStringPrec(rest, 1) + " s");
  }

  // Episode end, death, scene, load, session end, settings off, done.
  // restoreAmmo: false on load and session end (the save has its own ammo).
  public func Stop(player: ref<PlayerPuppet>, why: String, restoreAmmo: Bool) {
    let was: Bool = this.m_active;
    this.m_active = false;
    this.m_resting = false;
    this.m_controls = false;
    this.m_fire = false;
    this.m_swing = false;
    this.m_generation += 1;
    this.m_target = null;
    this.m_focusTarget = null;
    if IsDefined(player) {
      this.RemoveEffects(player);
      this.StopLook(player);
      this.SetForceShoot(player, false);
    }
    this.m_gunFx = false;
    this.RestoreAmmo(player, restoreAmmo);
    if was {
      this.Note("takeover stop (" + why + "): " + IntToString(this.m_round) + " rounds, " + IntToString(this.m_shots)
        + " shots, " + IntToString(this.m_magsDone) + " magazines emptied, " + IntToString(this.m_swings)
        + " melee swings, " + FloatToStringPrec(this.m_lastTick - this.m_startedAt, 1) + " s");
    }
  }

  private func Schedule(player: ref<PlayerPuppet>) {
    let cb: ref<CPTakeoverTick> = new CPTakeoverTick();
    cb.owner = this;
    cb.generation = this.m_generation;
    GameInstance.GetDelaySystem(player.GetGame()).DelayCallback(cb, CPTakeover.TickSeconds(), false);
  }

  private func Note(text: String) {
    let p: ref<CPPsychosis> = this.owner;
    if IsDefined(p) {
      p.Note(text);
    } else {
      CPLog("psychosis: " + text);
    }
  }

  // ------------------------------------------------------------ weapon choice
  // The best gun in the three weapon slots (CPLogic.TakeoverRank), skipping
  // those already tried; None if there is none.
  public static func BestGun(player: ref<PlayerPuppet>, tried: array<ItemID>) -> ItemID {
    let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
    let best: ItemID = ItemID.None();
    if !IsDefined(data) {
      return best;
    }
    let bestRank: Int32 = 100;
    let n: Int32 = data.GetNumberOfSlots(gamedataEquipmentArea.Weapon, false);
    let i: Int32 = 0;
    while i < n {
      let item: ItemID = data.GetItemInEquipSlot(gamedataEquipmentArea.Weapon, i);
      if ItemID.IsValid(item) && !ArrayContains(tried, item) && WeaponObject.IsRanged(item) {
        let rank: Int32 = CPLogic.TakeoverRank(RPGManager.GetItemType(item));
        if rank >= 0 && CPTakeover.IsChargeOnly(item) {
          rank = 4;
        }
        if rank >= 0 && rank < bestRank {
          bestRank = rank;
          best = item;
        }
      }
      i += 1;
    }
    return best;
  }

  // A gun whose primary trigger mode is Charge only fires on a held trigger
  // (input); it comes last.
  public static func IsChargeOnly(item: ItemID) -> Bool {
    let rec: ref<WeaponItem_Record> = TweakDBInterface.GetWeaponItemRecord(ItemID.GetTDBID(item));
    if !IsDefined(rec) || !IsDefined(rec.PrimaryTriggerMode()) {
      return false;
    }
    return Equals(rec.PrimaryTriggerMode().Type(), gamedataTriggerMode.Charge);
  }

  // A melee weapon from the weapon slots, else a melee arm; None: the game's
  // own melee pick (last used melee weapon or fists).
  public static func MeleeItem(player: ref<PlayerPuppet>) -> ItemID {
    let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
    if !IsDefined(data) {
      return ItemID.None();
    }
    let n: Int32 = data.GetNumberOfSlots(gamedataEquipmentArea.Weapon, false);
    let i: Int32 = 0;
    while i < n {
      let item: ItemID = data.GetItemInEquipSlot(gamedataEquipmentArea.Weapon, i);
      if ItemID.IsValid(item) && WeaponObject.IsMelee(item) {
        return item;
      }
      i += 1;
    }
    let arms: array<ItemID>;
    CPArms.MeleeArms(data, arms);
    if ArraySize(arms) > 0 {
      return arms[0];
    }
    return ItemID.None();
  }

  public static func ItemText(item: ItemID) -> String {
    return ItemID.IsValid(item) ? TDBID.ToStringDEBUG(ItemID.GetTDBID(item)) : "none";
  }

  private func ChooseWeapon(player: ref<PlayerPuppet>, now: Float, why: String) {
    this.m_drawTries = 0;
    this.m_lastDrawAt = -10.0;
    this.m_lastAmmo = -1;
    this.m_stall = 0.0;
    this.m_fire = false;
    this.m_swing = false;
    this.RemoveEffects(player);
    this.SetForceShoot(player, false);
    let gun: ItemID = CPTakeover.BestGun(player, this.m_tried);
    if ItemID.IsValid(gun) {
      this.m_item = gun;
      this.m_melee = false;
      this.Note("takeover " + why + ": gun " + CPTakeover.ItemText(gun));
      return;
    }
    this.m_melee = true;
    this.m_item = CPTakeover.MeleeItem(player);
    let seconds: Float = CPLogic.TakeoverMeleeRoundSeconds(RandF());
    this.m_meleeUntil = now + seconds;
    this.Note("takeover " + why + ": melee with " + (ItemID.IsValid(this.m_item) ? CPTakeover.ItemText(this.m_item)
      : "the game's melee pick (last melee weapon or fists)") + " for " + FloatToStringPrec(seconds, 0) + " s");
  }

  // ------------------------------------------------------------ fast tick
  public func OnFastTick(generation: Int32) {
    if generation != this.m_generation || !this.m_active {
      return;
    }
    let player: ref<PlayerPuppet> = this.m_player;
    let sys: ref<CyberpsychoSystem> = IsDefined(player) ? CyberpsychoSystem.Get(player.GetGame()) : null;
    let s: ref<CPSettings> = IsDefined(sys) ? sys.GetSettings() : null;
    if !IsDefined(player) || !IsDefined(sys) || !IsDefined(s) {
      this.m_active = false;
      this.m_controls = false;
      this.m_fire = false;
      this.m_swing = false;
      return;
    }
    let now: Float = sys.Now();
    this.m_lastTick = now;
    if !s.psychosisEnabled || !s.psychosisTakeover {
      this.Stop(player, "turned off in the settings", true);
      return;
    }
    if player.IsDead() || !player.IsAttached() {
      this.Stop(player, "V died", true);
      return;
    }
    if now - this.m_startedAt >= CPLogic.TakeoverMaxSeconds() {
      this.Stop(player, "time limit", true);
      return;
    }
    if sys.InMenu() || VehicleComponent.IsMountedToVehicle(player.GetGame(), player)
      || CPQuickslots.IsControllingDevice(player) || !CPPsychosis.SceneFree(player) {
      // Paused: nothing pulled, the camera free; the psychosis tick ends
      // the episode for a scene.
      this.m_fire = false;
      this.m_swing = false;
      this.StopLook(player);
      this.SetForceShoot(player, false);
      this.Schedule(player);
      return;
    }
    if this.m_resting {
      if now >= this.m_restUntil {
        this.StartRound(player, s, now);
      }
      this.Schedule(player);
      return;
    }
    if this.m_melee {
      this.TickMelee(player, s, now);
    } else {
      this.TickGun(player, s, now);
    }
    if this.m_active {
      this.Schedule(player);
    }
  }

  private func TickGun(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float) {
    let weapon: ref<WeaponObject> = GameObject.GetActiveWeapon(player);
    let inHand: Bool = IsDefined(weapon) && weapon.GetItemID() == this.m_item;
    if !inHand {
      this.m_fire = false;
      this.m_chargeGun = false;
      this.RemoveEffects(player);
      this.SetForceShoot(player, false);
      if now - this.m_lastDrawAt >= 1.5 {
        if this.m_drawTries >= 4 {
          ArrayPush(this.m_tried, this.m_item);
          this.ChooseWeapon(player, now, "switch (the gun could not be drawn)");
          return;
        }
        this.m_drawTries += 1;
        this.m_lastDrawAt = now;
        CPArms.Draw(player, this.m_item);
      }
      return;
    }
    this.ApplyGunEffects(player);
    this.SetForceShoot(player, true);
    this.m_chargeGun = CPTakeover.IsChargeMode(weapon);
    this.RememberAmmo(player, weapon);
    let ammo: Int32 = Cast<Int32>(WeaponObject.GetMagazineAmmoCount(weapon));
    if this.m_lastAmmo >= 0 && ammo < this.m_lastAmmo {
      this.m_shots += this.m_lastAmmo - ammo;
      this.m_magShots += this.m_lastAmmo - ammo;
      this.m_stall = 0.0;
      CPDebug(s, "psychosis: takeover shot x" + IntToString(this.m_lastAmmo - ammo) + " (total "
        + IntToString(this.m_shots) + ", " + IntToString(ammo) + " left in the magazine)");
    }
    if ammo == 0 && this.m_lastAmmo > 0 {
      this.m_magsDone += 1;
      this.Note("takeover: magazine " + IntToString(this.m_magsDone) + " empty (" + IntToString(this.m_magShots)
        + " shots), the game reloads");
      this.m_magShots = 0;
    }
    this.m_lastAmmo = ammo;
    if ammo == 0 && !WeaponObject.HasAvailableAmmoInInventory(weapon) {
      ArrayPush(this.m_tried, this.m_item);
      this.ChooseWeapon(player, now, "switch (out of ammo)");
      return;
    }
    // v0.3.2: spray. Fire in bursts whatever is under the crosshair; the
    // view sweeps between nearby people and random directions.
    if now >= this.m_focusUntil {
      this.PickFocus(player, s, now);
    }
    let point: Vector4;
    if this.FocusPoint(point) {
      this.Aim(player, this.Eased(point, now), now, s.psychosisTakeoverSway, false);
    }
    // v0.3.3: the round ends with its last burst.
    if this.m_burstsDone >= this.m_roundBursts && now >= this.m_burstUntil {
      this.Rest(player, now);
      return;
    }
    if now >= this.m_pauseUntil && this.m_burstsDone < this.m_roundBursts {
      this.m_burstsDone += 1;
      let semi: Bool = CPTakeover.IsSemiAuto(weapon);
      let burst: Float = this.m_chargeGun ? CPLogic.TakeoverChargeSeconds(RandF()) : CPLogic.TakeoverBurstSeconds(RandF(), semi);
      let pause: Float = CPLogic.TakeoverPauseSeconds(RandF(), RandF());
      this.m_burstUntil = now + burst;
      this.m_pauseUntil = this.m_burstUntil + pause;
      CPDebug(s, "psychosis: takeover burst " + IntToString(this.m_burstsDone) + "/" + IntToString(this.m_roundBursts)
        + ": " + FloatToStringPrec(burst, 1) + " s" + (this.m_chargeGun ? " (charge, then release)" : (semi ? " (semi-auto)" : ""))
        + ", then pause " + FloatToStringPrec(pause, 1) + " s");
      if this.m_chargeGun {
        this.KickCharge(weapon);
      }
    }
    let wasFiring: Bool = this.m_fire;
    this.m_fire = now < this.m_burstUntil && ammo > 0;
    if this.m_chargeGun && (wasFiring && !this.m_fire || !wasFiring && this.m_fire) {
      CPDebug(s, this.m_fire ? "psychosis: takeover charge start" : "psychosis: takeover charge release");
    }
    // A gun that does not shoot although the trigger is held (charge mode,
    // a blocked state) is given up after 6 s of trying.
    if this.m_fire {
      this.m_stall += CPTakeover.TickSeconds();
      if this.m_stall >= 6.0 {
        ArrayPush(this.m_tried, this.m_item);
        this.ChooseWeapon(player, now, "switch (the gun does not fire)");
      }
    }
  }

  private func TickMelee(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float) {
    if now >= this.m_meleeUntil {
      this.Rest(player, now);
      return;
    }
    let weapon: ref<WeaponObject> = GameObject.GetActiveWeapon(player);
    let inHand: Bool = IsDefined(weapon) && WeaponObject.IsMelee(weapon.GetItemID())
      && (!ItemID.IsValid(this.m_item) || weapon.GetItemID() == this.m_item);
    if !inHand {
      this.m_swing = false;
      if now - this.m_lastDrawAt >= 1.5 {
        if this.m_drawTries >= 4 && ItemID.IsValid(this.m_item) {
          this.m_item = ItemID.None();
          this.m_drawTries = 0;
        }
        this.m_drawTries += 1;
        this.m_lastDrawAt = now;
        if ItemID.IsValid(this.m_item) {
          CPArms.Draw(player, this.m_item);
        } else {
          PlayerGameplayRestrictions.RequestMeleeWeapon(player);
        }
      }
      return;
    }
    this.UpdateTarget(player, now, true);
    let target: ref<GameObject> = this.m_target;
    if this.m_swing && now >= this.m_swingOff {
      this.m_swing = false;
    }
    if !IsDefined(target) {
      this.m_swing = false;
      this.StopLook(player);
      return;
    }
    let chest: Vector4 = target.GetWorldPosition();
    chest.Z += 1.2;
    let aimed: Bool = this.Aim(player, chest, now, s.psychosisTakeoverSway / 3, true);
    let p: Vector4 = player.GetWorldPosition();
    let q: Vector4 = target.GetWorldPosition();
    let dist: Float = Vector4.Distance(p, q);
    if !this.m_swing && aimed && dist <= CPLogic.TakeoverMeleeReach() && now >= this.m_nextSwing {
      this.m_swing = true;
      this.m_swingOff = now + 0.12;
      this.m_nextSwing = now + CPLogic.TakeoverSwingGap(RandF());
      this.m_swings += 1;
    }
  }

  // ------------------------------------------------------------ targets
  private func UpdateTarget(player: ref<PlayerPuppet>, now: Float, melee: Bool) {
    let range: Float = CPLogic.TakeoverRange(melee);
    let cur: ref<GameObject> = this.m_target;
    let curOk: Bool = IsDefined(cur) && CPTakeover.Valid(player, cur)
      && Vector4.Distance(player.GetWorldPosition(), cur.GetWorldPosition()) <= range;
    if curOk && now < this.m_nextSearch {
      return;
    }
    this.m_nextSearch = now + 1.0;
    let best: ref<GameObject> = CPTakeover.FindTarget(player, range, curOk ? cur : null);
    if IsDefined(best) && best != cur {
      let s: ref<CPSettings> = CPGetSettings(player.GetGame());
      CPDebug(s, "psychosis: takeover target " + CPTakeover.TargetText(player, best));
    }
    this.m_target = best;
  }

  // Active NPCs only; no companions, friendly NPCs or children.
  public static func Valid(player: ref<PlayerPuppet>, obj: ref<GameObject>) -> Bool {
    let puppet: ref<ScriptedPuppet> = obj as ScriptedPuppet;
    if !IsDefined(puppet) || obj.IsPlayer() || !ScriptedPuppet.IsActive(obj) {
      return false;
    }
    if puppet.IsPlayerCompanion() || puppet.IsCharacterChildren() {
      return false;
    }
    return NotEquals(GameObject.GetAttitudeTowards(obj, player), EAIAttitude.AIA_Friendly);
  }

  public static func Preferred(player: ref<PlayerPuppet>, obj: ref<GameObject>) -> Bool {
    if ScriptedPuppet.IsCharacterPolice(obj) {
      return true;
    }
    return Equals(GameObject.GetAttitudeTowards(obj, player), EAIAttitude.AIA_Hostile);
  }

  public static func FindTarget(player: ref<PlayerPuppet>, range: Float, current: ref<GameObject>) -> ref<GameObject> {
    let list: array<ref<GameObject>>;
    CPTakeover.Rank(player, range, current, list);
    return ArraySize(list) > 0 ? list[0] : null;
  }

  // Up to three best targets, best first (CPLogic.TakeoverTargetScore).
  public static func Rank(player: ref<PlayerPuppet>, range: Float, current: ref<GameObject>, out list: array<ref<GameObject>>) {
    ArrayClear(list);
    let scores: array<Float>;
    let ts: ref<TargetingSystem> = GameInstance.GetTargetingSystem(player.GetGame());
    let query: TargetSearchQuery;
    query.testedSet = TargetingSet.Visible;
    query.searchFilter = TSF_NPC();
    query.maxDistance = range;
    query.filterObjectByDistance = true;
    query.includeSecondaryTargets = false;
    query.ignoreInstigator = true;
    let visibleParts: array<TS_TargetPartInfo>;
    ts.GetTargetParts(player, query, visibleParts);
    let visible: array<EntityID>;
    for part in visibleParts {
      let comp: wref<TargetingComponent> = TS_TargetPartInfo.GetComponent(part);
      if IsDefined(comp) {
        let ent: ref<Entity> = comp.GetEntity();
        if IsDefined(ent) {
          ArrayPush(visible, ent.GetEntityID());
        }
      }
    }
    query.testedSet = TargetingSet.Complete;
    let parts: array<TS_TargetPartInfo>;
    ts.GetTargetParts(player, query, parts);
    let seen: array<EntityID>;
    let here: Vector4 = player.GetWorldPosition();
    for part in parts {
      let comp: wref<TargetingComponent> = TS_TargetPartInfo.GetComponent(part);
      let obj: ref<GameObject> = null;
      if IsDefined(comp) {
        obj = comp.GetEntity() as GameObject;
      }
      if IsDefined(obj) && !ArrayContains(seen, obj.GetEntityID()) {
        ArrayPush(seen, obj.GetEntityID());
        if CPTakeover.Valid(player, obj) {
          let dist: Float = Vector4.Distance(here, obj.GetWorldPosition());
          if dist <= range {
            let score: Float = CPLogic.TakeoverTargetScore(CPTakeover.Preferred(player, obj),
              ArrayContains(visible, obj.GetEntityID()), dist, obj == current);
            let at: Int32 = 0;
            while at < ArraySize(scores) && scores[at] <= score {
              at += 1;
            }
            if at < 3 {
              ArrayInsert(scores, at, score);
              ArrayInsert(list, at, obj);
              if ArraySize(list) > 3 {
                ArrayResize(scores, 3);
                ArrayResize(list, 3);
              }
            }
          }
        }
      }
    }
  }

  // v0.3.2: the next spray focus: one of the three best targets (65 %) or a
  // random direction around V's view (yaw +-70, pitch -8 to +12 degrees).
  private func PickFocus(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float) {
    // v0.3.3: the turn starts where the view points now.
    let here: Transform;
    if GameInstance.GetCameraSystem(player.GetGame()).GetActiveCameraWorldTransform(here) {
      this.m_fromPoint = Transform.GetPosition(here) + Transform.GetForward(here) * 15.0;
      this.m_moveStart = now;
      this.m_moveSeconds = CPLogic.TakeoverTurnSeconds(RandF());
    } else {
      this.m_moveSeconds = 0.0;
    }
    this.m_focusUntil = now + CPLogic.TakeoverFocusSeconds(RandF(), false);
    let list: array<ref<GameObject>>;
    CPTakeover.Rank(player, CPLogic.TakeoverRange(false), null, list);
    let n: Int32 = ArraySize(list);
    if n > 0 && RandF() < CPLogic.TakeoverTargetShare() {
      let pick: ref<GameObject> = list[Min(Cast<Int32>(RandF() * Cast<Float>(n)), n - 1)];
      if pick != this.m_focusTarget {
        CPDebug(s, "psychosis: takeover sprays at " + CPTakeover.TargetText(player, pick));
      }
      this.m_focusTarget = pick;
      this.m_focusRandom = false;
      return;
    }
    let cam: Transform;
    if !GameInstance.GetCameraSystem(player.GetGame()).GetActiveCameraWorldTransform(cam) {
      this.m_focusTarget = null;
      this.m_focusRandom = false;
      return;
    }
    let pos: Vector4 = Transform.GetPosition(cam);
    let fwd: Vector4 = Transform.GetForward(cam);
    let yaw: Float = Deg2Rad(RandRangeF(-70.0, 70.0));
    let dir: Vector4;
    dir.X = fwd.X * CosF(yaw) - fwd.Y * SinF(yaw);
    dir.Y = fwd.X * SinF(yaw) + fwd.Y * CosF(yaw);
    let flat: Float = SqrtF(dir.X * dir.X + dir.Y * dir.Y);
    dir.Z = flat * SinF(Deg2Rad(RandRangeF(-8.0, 12.0)));
    this.m_focusPoint = pos + Vector4.Normalize(dir) * 15.0;
    this.m_focusTarget = null;
    this.m_focusRandom = true;
    // Lingering on empty space a little longer.
    this.m_focusUntil = now + CPLogic.TakeoverFocusSeconds(RandF(), true);
  }

  // v0.3.3: on the way from the previous view to `point` (eased, with a
  // small overshoot), then `point` itself.
  private func Eased(point: Vector4, now: Float) -> Vector4 {
    if this.m_moveSeconds <= 0.0 {
      return point;
    }
    let u: Float = (now - this.m_moveStart) / this.m_moveSeconds;
    if u >= 1.0 {
      return point;
    }
    let e: Float = CPLogic.TakeoverEase(u);
    return this.m_fromPoint + (point - this.m_fromPoint) * e;
  }

  private func FocusPoint(out point: Vector4) -> Bool {
    let target: ref<GameObject> = this.m_focusTarget;
    if IsDefined(target) {
      if !ScriptedPuppet.IsActive(target) {
        this.m_focusUntil = 0.0;
        this.m_focusTarget = null;
        return false;
      }
      point = target.GetWorldPosition();
      point.Z += 1.35;
      return true;
    }
    if this.m_focusRandom {
      point = this.m_focusPoint;
      return true;
    }
    return false;
  }

  public static func TargetText(player: ref<PlayerPuppet>, obj: ref<GameObject>) -> String {
    let kind: String = "other";
    if ScriptedPuppet.IsCharacterPolice(obj) {
      kind = "police";
    } else {
      if Equals(GameObject.GetAttitudeTowards(obj, player), EAIAttitude.AIA_Hostile) {
        kind = "hostile";
      } else {
        let puppet: ref<ScriptedPuppet> = obj as ScriptedPuppet;
        if IsDefined(puppet) && (puppet.IsCharacterCivilian() || puppet.IsCrowd()) {
          kind = "civilian";
        }
      }
    }
    let p: Vector4 = player.GetWorldPosition();
    let q: Vector4 = obj.GetWorldPosition();
    let who: ref<ScriptedPuppet> = obj as ScriptedPuppet;
    let record: String = IsDefined(who) ? TDBID.ToStringDEBUG(who.GetRecordID()) : "?";
    return kind + " " + record + " at " + FloatToStringPrec(Vector4.Distance(p, q), 1) + " m";
  }

  // ------------------------------------------------------------ aim
  // Turns the camera toward `point` plus the sway; true when the camera
  // already points close enough (melee swings). v0.3.2: a look-at request
  // every 0.1 s with the melee finisher's settings (maxDuration set), and
  // once a second a debug line with the camera's angle off the point.
  private func Aim(player: ref<PlayerPuppet>, point: Vector4, now: Float, strength: Int32, melee: Bool) -> Bool {
    let game: GameInstance = player.GetGame();
    let cam: Transform;
    if !GameInstance.GetCameraSystem(game).GetActiveCameraWorldTransform(cam) {
      return false;
    }
    let camPos: Vector4 = Transform.GetPosition(cam);
    let camFwd: Vector4 = Transform.GetForward(cam);
    let toTarget: Vector4 = point - camPos;
    toTarget.W = 0.0;
    let dist: Float = Vector4.Length(toTarget);
    if dist < 0.3 {
      return true;
    }
    let dir: Vector4 = Vector4.Normalize(toTarget);
    let cosA: Float = Vector4.Dot(Vector4.Normalize(camFwd), dir);
    let angle: Float = AcosF(MinF(MaxF(cosA, -1.0), 1.0)) * 57.29578;
    if now >= this.m_lookAt {
      this.m_lookAt = now + CPLogic.TakeoverLookSeconds();
      let up: Vector4;
      up.Z = 1.0;
      let right: Vector4 = Vector4.Normalize(Vector4.Cross(dir, up));
      let upward: Vector4 = Vector4.Cross(right, dir);
      let t: Float = now - this.m_startedAt;
      let yaw: Float = CPLogic.TakeoverSway(t, this.m_phaseYaw, strength);
      let pitch: Float = 0.7 * CPLogic.TakeoverSway(t * 1.1, this.m_phasePitch, strength);
      let k: Float = dist * 0.0174533;
      let req: AimRequest;
      req.lookAtTarget = point + right * (yaw * k) + upward * (pitch * k);
      req.duration = 0.2;
      req.maxDuration = 0.4;
      req.adjustPitch = true;
      req.adjustYaw = true;
      req.easeIn = false;
      req.easeOut = false;
      req.precision = 0.01;
      req.checkRange = false;
      req.endOnCameraInputApplied = false;
      req.endOnTargetReached = false;
      req.endOnTimeExceeded = true;
      req.endOnAimingStopped = false;
      req.processAsInput = true;
      GameInstance.GetTargetingSystem(game).LookAt(player, req);
      this.m_looking = true;
    }
    if now >= this.m_aimLogAt {
      this.m_aimLogAt = now + 1.0;
      CPDebug(CPGetSettings(game), "psychosis: takeover view " + FloatToStringPrec(angle, 1) + " deg off the "
        + (melee ? "victim" : (this.m_focusRandom ? "random point" : "target")));
    }
    return angle <= CPLogic.TakeoverAimTolerance(strength);
  }

  // v0.3.2: the PSM blackboard bool the quests use to force shooting; its
  // change enables the SemiAuto / FullAuto enter conditions
  // (OnQuestForcedShoot). Written only when the takeover's wish changes.
  private func SetForceShoot(player: ref<PlayerPuppet>, on: Bool) {
    if Equals(this.m_forceShoot, on) || !IsDefined(player) {
      return;
    }
    let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    if !IsDefined(psm) {
      return;
    }
    let id: BlackboardID_Bool = GetAllBlackboardDefs().PlayerStateMachine.QuestForceShoot;
    if on && psm.GetBool(id) {
      psm.SetBool(id, false);
    }
    psm.SetBool(id, on);
    this.m_forceShoot = on;
  }

  private func StopLook(player: ref<PlayerPuppet>) {
    if this.m_looking {
      this.m_looking = false;
      GameInstance.GetTargetingSystem(player.GetGame()).BreakLookAt(player);
    }
  }

  // ------------------------------------------------------------ free ammo (v0.3.2)
  // Not full auto: semi-auto, burst or charge (shorter bursts: a few shots).
  public static func IsSemiAuto(weapon: ref<WeaponObject>) -> Bool {
    let mode: ref<TriggerMode_Record> = IsDefined(weapon) ? weapon.GetCurrentTriggerMode() : null;
    return IsDefined(mode) && NotEquals(mode.Type(), gamedataTriggerMode.FullAuto);
  }

  // v0.3.6: the Charge trigger mode (Tech weapons) of the weapon in hand.
  public static func IsChargeMode(weapon: ref<WeaponObject>) -> Bool {
    let mode: ref<TriggerMode_Record> = IsDefined(weapon) ? weapon.GetCurrentTriggerMode() : null;
    return IsDefined(mode) && Equals(mode.Type(), gamedataTriggerMode.Charge);
  }

  // The charge state's enter condition is only evaluated while enabled, and
  // vanilla enables it on the fire input (OnAction) or on a trigger-mode
  // change (ChargeDecisions.OnTriggerModeChanged -> UpdateOnEnterConditionEnabled,
  // wrapped below). Publish the current mode again (forced) to run that.
  private func KickCharge(weapon: ref<WeaponObject>) {
    let bb: ref<IBlackboard> = weapon.GetSharedData();
    if IsDefined(bb) {
      bb.SetVariant(GetAllBlackboardDefs().Weapon.TriggerMode, ToVariant(weapon.GetCurrentTriggerMode()), true);
    }
  }

  // The reserve of this gun's ammo type, noted the first time it is in hand
  // (vanilla counts the inventory quantity of WeaponObject.GetAmmoType).
  private func RememberAmmo(player: ref<PlayerPuppet>, weapon: ref<WeaponObject>) {
    if !this.m_freeAmmo {
      return;
    }
    let ammo: ItemID = WeaponObject.GetAmmoType(weapon);
    if !ItemID.IsValid(ammo) || ArrayContains(this.m_ammoTypes, ammo) {
      return;
    }
    ArrayPush(this.m_ammoTypes, ammo);
    ArrayPush(this.m_ammoCounts, GameInstance.GetTransactionSystem(player.GetGame()).GetItemQuantity(player, ammo));
  }

  // Tops each noted ammo type up to its count at first use (never takes
  // any away: ammo picked up meanwhile stays).
  private func RestoreAmmo(player: ref<PlayerPuppet>, restore: Bool) {
    let n: Int32 = ArraySize(this.m_ammoTypes);
    if restore && IsDefined(player) && n > 0 {
      let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(player.GetGame());
      let i: Int32 = 0;
      while i < n {
        let ammo: ItemID = this.m_ammoTypes[i];
        let missing: Int32 = CPLogic.TakeoverAmmoRefill(this.m_ammoCounts[i], ts.GetItemQuantity(player, ammo));
        if missing > 0 {
          ts.GiveItem(player, ammo, missing);
        }
        this.Note("takeover free ammo: " + IntToString(missing) + " rounds of " + CPTakeover.ItemText(ammo) + " restored");
        i += 1;
      }
    }
    ArrayClear(this.m_ammoTypes);
    ArrayClear(this.m_ammoCounts);
  }

  // ------------------------------------------------------------ effects
  private func ApplyGunEffects(player: ref<PlayerPuppet>) {
    if !this.m_gunFx {
      this.m_gunFx = true;
      StatusEffectHelper.ApplyStatusEffect(player, CPTakeover.GunEffect());
    }
  }

  // Also on load and session end: the effects are not saved, but a running
  // session may still carry them.
  public func RemoveEffects(player: ref<PlayerPuppet>) {
    if !IsDefined(player) {
      return;
    }
    if this.m_gunFx || StatusEffectSystem.ObjectHasStatusEffect(player, CPTakeover.GunEffect()) {
      StatusEffectHelper.RemoveStatusEffect(player, CPTakeover.GunEffect());
    }
    this.m_gunFx = false;
  }
}

// ---------------------------------------------------------------- state machine hooks
// Read-only: they answer from the takeover's flags while it controls V and
// call vanilla otherwise. Possibly on worker threads.

// Semi-auto and burst: the trigger as the takeover pulls it (player input
// ignored); ShouldShoot keeps vanilla's own shoot-state gate.
@wrapMethod(WeaponTransition)
protected final const func IsSemiAutoAction(weaponObject: ref<WeaponObject>, const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let t: ref<CPTakeover> = CPTakeover.Of(scriptInterface.executionOwner);
  if IsDefined(t) && t.Controls() {
    return t.Fires() && this.ShouldShoot(scriptInterface);
  }
  return wrappedMethod(weaponObject, stateContext, scriptInterface);
}

@wrapMethod(WeaponTransition)
protected final const func IsFullAutoAction(weaponObject: ref<WeaponObject>, const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let t: ref<CPTakeover> = CPTakeover.Of(scriptInterface.executionOwner);
  if IsDefined(t) && t.Controls() {
    return t.Fires() && this.ShouldShoot(scriptInterface);
  }
  return wrappedMethod(weaponObject, stateContext, scriptInterface);
}

// The lowered weapon in public areas comes up while the takeover has a gun
// and is not lowered meanwhile.
@wrapMethod(PublicSafeDecisions)
protected final const func ToPublicSafeToReady(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let t: ref<CPTakeover> = CPTakeover.Of(scriptInterface.executionOwner);
  if IsDefined(t) && t.Controls() && !t.IsMelee() {
    return true;
  }
  return wrappedMethod(stateContext, scriptInterface);
}

@wrapMethod(PublicSafeDecisions)
protected final const func EnterCondition(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let t: ref<CPTakeover> = CPTakeover.Of(scriptInterface.executionOwner);
  if IsDefined(t) && t.Controls() && !t.IsMelee() {
    return false;
  }
  return wrappedMethod(stateContext, scriptInterface);
}

// Melee: light attacks as the takeover swings, no strong attacks, the
// player's attack input ignored.
@wrapMethod(MeleeTransition)
public final static func WantsToLightAttack(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let t: ref<CPTakeover> = CPTakeover.Of(scriptInterface.executionOwner);
  if IsDefined(t) && t.Controls() {
    return t.Swings();
  }
  return wrappedMethod(stateContext, scriptInterface);
}

@wrapMethod(MeleeTransition)
public final static func WantsToStrongAttack(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let t: ref<CPTakeover> = CPTakeover.Of(scriptInterface.executionOwner);
  if IsDefined(t) && t.Controls() {
    return false;
  }
  return wrappedMethod(stateContext, scriptInterface);
}

// v0.3.2: the shoot states' own entry. Their enter condition is evaluated
// only while enabled, and vanilla enables it only on fire input or the
// quests' QuestForceShoot; while a gun takeover runs it stays enabled and
// the takeover's trigger decides (no input needed, no target needed).
@wrapMethod(SemiAutoDecisions)
protected final const func EnterCondition(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let t: ref<CPTakeover> = CPTakeover.Of(scriptInterface.executionOwner);
  if IsDefined(t) && t.GunControls() {
    let weapon: ref<WeaponObject> = this.GetWeaponObject(scriptInterface);
    return t.Fires() && this.ShouldShoot(scriptInterface)
      && this.CanPerformNextSemiAutoShot(weapon, stateContext, scriptInterface);
  }
  return wrappedMethod(stateContext, scriptInterface);
}

@wrapMethod(FullAutoDecisions)
protected final const func EnterCondition(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let t: ref<CPTakeover> = CPTakeover.Of(scriptInterface.executionOwner);
  if IsDefined(t) && t.GunControls() {
    let weapon: ref<WeaponObject> = this.GetWeaponObject(scriptInterface);
    return t.Fires() && this.ShouldShoot(scriptInterface)
      && this.CanPerformNextFullAutoShot(weapon, stateContext, scriptInterface);
  }
  return wrappedMethod(stateContext, scriptInterface);
}

// Full auto keeps running while the takeover holds the trigger (vanilla
// leaves to Ready after each shot without input).
@wrapMethod(FullAutoDecisions)
protected final const func ToReady(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let t: ref<CPTakeover> = CPTakeover.Of(scriptInterface.executionOwner);
  if IsDefined(t) && t.GunControls() && t.Fires() && this.ShouldShoot(scriptInterface) {
    return false;
  }
  return wrappedMethod(stateContext, scriptInterface);
}

// Input and shoot-state changes re-evaluate the enabling; the takeover keeps
// it on (the transition's own flag, set the way vanilla sets it).
@wrapMethod(SemiAutoDecisions)
private final func RefreshEnterCondition() -> Void {
  wrappedMethod();
  let t: ref<CPTakeover> = CPTakeover.Of(GetPlayer(GetGameInstance()));
  if IsDefined(t) && t.GunControls() {
    this.EnableOnEnterCondition(true);
  }
}

@wrapMethod(FullAutoDecisions)
private final func RefreshEnterCondition() -> Void {
  wrappedMethod();
  let t: ref<CPTakeover> = CPTakeover.Of(GetPlayer(GetGameInstance()));
  if IsDefined(t) && t.GunControls() {
    this.EnableOnEnterCondition(true);
  }
}

// ---------------------------------------------------------------- charge weapons (v0.3.6, #107)
// Tech weapons use the Charge trigger mode: ChargeDecisions enters on the
// fire input (its own listener), the charge states leave to Shoot when the
// input (GetActionValue("RangedAttack")) is 0 again. The takeover has no
// input, so it answers for them: held = Fires(), released = not Fires().
// Vanilla's checks stay (ShouldShoot, magazine, charge pool).

@wrapMethod(ChargeDecisions)
protected final func UpdateOnEnterConditionEnabled() -> Void {
  wrappedMethod();
  let t: ref<CPTakeover> = CPTakeover.Of(GetPlayer(GetGameInstance()));
  if IsDefined(t) && t.ChargeControls() && this.m_triggerModeCorrect {
    this.EnableOnEnterCondition(true);
  }
}

@wrapMethod(ChargeDecisions)
protected final const func EnterCondition(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let t: ref<CPTakeover> = CPTakeover.Of(scriptInterface.executionOwner);
  if IsDefined(t) && t.ChargeControls() {
    let weapon: ref<WeaponObject> = this.GetWeaponObject(scriptInterface);
    return t.Fires() && this.ShouldShoot(scriptInterface) && !weapon.IsMagazineEmpty()
      && scriptInterface.GetStatPoolsSystem().GetStatPoolValue(Cast<StatsObjectID>(weapon.GetEntityID()), gamedataStatPoolType.WeaponCharge)
        <= this.GetWeaponChargeMinValue(scriptInterface);
  }
  if !this.m_inputPressed {
    // The takeover enabled the check; vanilla enables it only on input.
    this.EnableOnEnterCondition(false);
    return false;
  }
  return wrappedMethod(stateContext, scriptInterface);
}

@wrapMethod(ChargeDecisions)
protected final const func ToShoot(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let t: ref<CPTakeover> = CPTakeover.Of(scriptInterface.executionOwner);
  if IsDefined(t) && t.ChargeControls() {
    let weapon: ref<WeaponObject> = this.GetWeaponObject(scriptInterface);
    let statsSystem: ref<StatsSystem> = GameInstance.GetStatsSystem(scriptInterface.GetGame());
    let ready: Float = statsSystem.GetStatValue(Cast<StatsObjectID>(weapon.GetEntityID()), gamedataStatType.ChargeReadyPercentage);
    let whenReady: Bool = statsSystem.GetStatValue(Cast<StatsObjectID>(weapon.GetEntityID()), gamedataStatType.ChargeShouldFireWhenReady) > 0.0;
    return whenReady && WeaponObject.GetWeaponChargeNormalized(weapon) >= ready || this.ShouldShoot(scriptInterface) && !t.Fires();
  }
  return wrappedMethod(stateContext, scriptInterface);
}

@wrapMethod(ChargeDecisions)
protected final const func ToChargeReady(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let t: ref<CPTakeover> = CPTakeover.Of(scriptInterface.executionOwner);
  if IsDefined(t) && t.ChargeControls() {
    let weapon: ref<WeaponObject> = this.GetWeaponObject(scriptInterface);
    let statsSystem: ref<StatsSystem> = GameInstance.GetStatsSystem(scriptInterface.GetGame());
    let ready: Float = statsSystem.GetStatValue(Cast<StatsObjectID>(weapon.GetEntityID()), gamedataStatType.ChargeReadyPercentage);
    let whenReady: Bool = statsSystem.GetStatValue(Cast<StatsObjectID>(weapon.GetEntityID()), gamedataStatType.ChargeShouldFireWhenReady) > 0.0;
    return !whenReady && WeaponObject.GetWeaponChargeNormalized(weapon) >= ready && this.ShouldShoot(scriptInterface) && t.Fires();
  }
  return wrappedMethod(stateContext, scriptInterface);
}

@wrapMethod(ChargeReadyDecisions)
protected final const func ToShoot(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let t: ref<CPTakeover> = CPTakeover.Of(scriptInterface.executionOwner);
  if IsDefined(t) && t.ChargeControls() {
    if StatusEffectSystem.ObjectHasStatusEffectWithTag(scriptInterface.executionOwner, n"PerfectChargeIndication") {
      return false;
    }
    return this.ShouldShoot(scriptInterface) && !t.Fires();
  }
  return wrappedMethod(stateContext, scriptInterface);
}

@wrapMethod(ChargeMaxDecisions)
protected final const func ToShoot(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let t: ref<CPTakeover> = CPTakeover.Of(scriptInterface.executionOwner);
  if IsDefined(t) && t.ChargeControls() {
    if !this.ShouldShoot(scriptInterface) {
      return false;
    }
    let weapon: ref<WeaponObject> = this.GetWeaponObject(scriptInterface);
    let maxTime: Float = GameInstance.GetStatsSystem(scriptInterface.GetGame()).GetStatValue(Cast<StatsObjectID>(weapon.GetEntityID()), gamedataStatType.ChargeMaxTimeInChargedState);
    return this.GetInStateTime() >= maxTime || !t.Fires();
  }
  return wrappedMethod(stateContext, scriptInterface);
}

@wrapMethod(DischargeDecisions)
protected final const func EnterCondition(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let t: ref<CPTakeover> = CPTakeover.Of(scriptInterface.executionOwner);
  if IsDefined(t) && t.ChargeControls() {
    let weapon: ref<WeaponObject> = this.GetWeaponObject(scriptInterface);
    let charge: Float = scriptInterface.GetStatPoolsSystem().GetStatPoolValue(Cast<StatsObjectID>(weapon.GetEntityID()), gamedataStatPoolType.WeaponCharge);
    let ready: Float = GameInstance.GetStatsSystem(scriptInterface.GetGame()).GetStatValue(Cast<StatsObjectID>(weapon.GetEntityID()), gamedataStatType.ChargeReadyPercentage);
    return charge < ready && (!this.ShouldShoot(scriptInterface) || !t.Fires());
  }
  return wrappedMethod(stateContext, scriptInterface);
}
