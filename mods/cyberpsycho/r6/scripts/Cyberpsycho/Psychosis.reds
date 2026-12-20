// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// v0.3.0 (issue #99): cyberpsychosis. Research, numbers and decisions are in
// DESIGN.md "Cyberpsychosis"; the short version:
//
// - Over-capacity: one non-saved HumanityAvailable modifier lifts the
//   allowance from the Edgerunner perk's 50 (stat Tech_Master_Perk_3_Humanity,
//   read live; 0 without the perk) to free pool (perk only) + maximum overload
//   (a share of the capacity, also without the perk;
//   CPLogic.PsychoTargetAllowance). Equipping, the ripperdoc bar's overcharge
//   part, the perk's health cost and Fury follow the game's own helper stats.
// - Risk (owner calibration on #99): a hazard rate in play time. The expected
//   minutes between episodes fall log-linearly with the risky points in
//   percent of the capacity (5 % -> 180 min, 25 % -> 5 min by default,
//   CPLogic.PsychoIntervalMinutes); Black Lace raises, the immunosuppressant
//   lowers the rate. The hazard collects every tick while an episode could
//   start and is spent at once at the next roll: at a stress moment (combat
//   starts, damage, health below 35 %, a kill) or, without one, at the
//   2-minute check. So episodes land mostly at stress moments while the
//   expected interval holds. Nothing collects during Fury (tag InFury), an
//   episode, the cooldown, in vehicles, scenes or menus.
// - Episode: warning (glitch effect, message, weapon drawn), then the status
//   effect Cyberpsycho.PsychosisEpisode (red Berserk look perk_edgerunner,
//   healing items / grenades / gadgets / vehicles locked; type Misc, so the
//   Berserk screen-effect setting does not touch it), NCPD one star,
//   civilians flee (Terror stimulus), the weapon drawn again when the hands
//   are empty; then blackout (fade, time passes, out of combat only) and the
//   aftermath debuff; then the cooldown.
// - v0.3.1 (issue #100): during the episode the chrome takes over aim and
//   trigger (Takeover.reds) and V screams every few seconds (ono_v_* sound
//   events on the player, which play in V's own voice). Takeover and scream
//   lines go to the log and, through RollCount/LastRoll, to the diagnostics
//   mod's roll log.
//
// Threads: everything here runs from the system's tick (DelaySystem
// callback, game thread), the kill hand-over callback and the diagnostics
// key (input listener). The kill hook only posts a hand-over (Handoff.reds).

module Cyberpsycho

enum CPPsychoPhase {
  Idle = 0,
  Warning = 1,
  Episode = 2,
  Blackout = 3,
}

public class CPPsychosis {
  private let m_phase: Int32;
  private let m_phaseAt: Float;
  private let m_cooldownUntil: Float;
  private let m_lastRoll: Float;
  private let m_rolls: Int32;
  private let m_lastRollText: String;
  private let m_status: String;
  private let m_wasInCombat: Bool;
  private let m_lastHealth: Float;
  private let m_lowLatched: Bool;
  private let m_killPending: Bool;
  private let m_mod: ref<gameStatModifierData>;
  private let m_modValue: Float;
  private let m_lastAllowance: Float;
  private let m_lastPanic: Float;
  private let m_lastDraw: Float;
  private let m_timeSkipped: Bool;
  private let m_godMode: Bool;
  private let m_debuffUntil: Float;
  private let m_graceShown: Bool;
  private let m_manual: Bool;
  // Hazard collected since the last roll (expected episodes).
  private let m_hazard: Float;
  private let m_lastCollect: Float;
  // v0.3.1 (issue #100): the aim takeover, screams, and the lines waiting
  // for the diagnostics roll log.
  private let m_takeover: ref<CPTakeover>;
  private let m_screamAt: Float;
  private let m_screamLast: Int32;
  private let m_screamName: CName;
  // v0.3.4: the long scream (start + repeats): name, repeats done.
  private let m_bigName: CName;
  private let m_bigDone: Int32;
  private let m_notes: array<String>;
  private let m_noteCount: Int32;

  // ------------------------------------------------------------ records and names
  public static func EpisodeEffect() -> TweakDBID {
    return t"Cyberpsycho.PsychosisEpisode";
  }

  public static func AftermathEffect() -> TweakDBID {
    return t"Cyberpsycho.PsychosisAftermath";
  }

  public static func ImmunoEffect() -> TweakDBID {
    return t"Cyberpsycho.Immunosuppressed";
  }

  public static func EpisodeTag() -> CName {
    return n"CyberpsychoEpisode";
  }

  public static func WarningFx() -> CName {
    return n"hacking_glitch_low";
  }

  public static func GodModeReason() -> CName {
    return n"CyberpsychoBlackout";
  }

  // V's onomatopoeia events (eventsmetadata.json, tags "v" + "Ono"; the game
  // switches them to V's voice with ono_v_gender_switch_*). v0.3.3 (owner:
  // much too quiet, the start scream (ono_v_death_long in 0.3.2) not heard,
  // although the log shows it was sent; death events are likely tied to the
  // death state): no death events. Every scream is layered for loudness:
  // the event twice (on V's entity and through the audio system), plus for
  // screams and shouts one of V's own voice-over barks on the dialogue bus
  // (PlayVoiceOver contexts the player state machine uses: onPlayerHit =
  // pain cry, meleeAttack = attack shout). The start adds a second scream
  // and the cyberpsychosis quickhack's sound (an effect, not a voice).
  // v0.3.4 (#104, owner picked from exported candidates): the start scream
  // and its repeats are one long scream per voice. Female V: the long
  // death scream of V's voice event (the game picks V's female recording
  // through the VO_player_gender switch); male V: the quest scream event
  // sq023_sc_10_scream_long (an NPC-bank event in sfx_container, the same
  // bank as every ono_v_* event). Each event picks one of several
  // recordings at random, the owner's pick is one of them. The start used
  // to add a panic scream and a pain cry on top: dropped, they would mask
  // the long scream.
  public static func BigScream(female: Bool) -> CName {
    return female ? n"ono_v_death_long" : n"sq023_sc_10_scream_long";
  }

  // The body gender the game resolves for V ("Male" / "Female"). Assumed to
  // match V's voice (the voice switch itself is not readable from script).
  public static func IsFemale(player: ref<PlayerPuppet>) -> Bool {
    return Equals(player.GetResolvedGenderName(), n"Female");
  }

  public static func StartSting() -> CName {
    return n"quickhack_cyberpsychosis";
  }

  public static func Screams() -> array<CName> {
    let list: array<CName> = [n"ono_v_fear_panic_scream", n"ono_v_attack_long", n"ono_v_pain_long",
      n"ono_v_knock_down", n"ono_v_effort_long", n"ono_v_laughs_hard"];
    return list;
  }

  // The voice-over bark layered on a scream: pain cry, attack shout or none
  // (laughs).
  public static func ScreamBark(name: CName) -> CName {
    if Equals(name, n"ono_v_fear_panic_scream") || Equals(name, n"ono_v_pain_long") || Equals(name, n"ono_v_knock_down") {
      return n"onPlayerHit";
    }
    if Equals(name, n"ono_v_attack_long") || Equals(name, n"ono_v_effort_long") {
      return n"meleeAttack";
    }
    return n"None";
  }

  // ------------------------------------------------------------ state for other code (#100, diagnostics)
  public func Phase() -> Int32 {
    return this.m_phase;
  }

  public func IsEpisodeActive() -> Bool {
    return this.m_phase == EnumInt(CPPsychoPhase.Episode);
  }

  // Rolls plus takeover and scream lines: changes whenever the diagnostics
  // roll log has something new.
  public func RollCount() -> Int32 {
    return this.m_rolls + this.m_noteCount;
  }

  // The lines since the last call (oldest first, one per line), else the
  // last roll. Called by the diagnostics poll (game thread).
  public func LastRoll() -> String {
    let n: Int32 = ArraySize(this.m_notes);
    if n == 0 {
      return this.m_lastRollText;
    }
    let out: String = "";
    let i: Int32 = 0;
    while i < n {
      out += (i > 0 ? "\ncyberpsychosis " : "") + this.m_notes[i];
      i += 1;
    }
    ArrayClear(this.m_notes);
    return out;
  }

  public func GetTakeover() -> ref<CPTakeover> {
    return this.m_takeover;
  }

  // Session start (system attach): the takeover object lives as long as the
  // system, so the state machine hooks never see it replaced.
  public func Init() {
    if !IsDefined(this.m_takeover) {
      this.m_takeover = new CPTakeover();
      this.m_takeover.owner = this;
    }
  }

  // A takeover or scream line: the mod's log plus the diagnostics roll log.
  public func Note(text: String) {
    CPLog("psychosis: " + text);
    this.PushNote(text, true);
  }

  private func NoteDebug(s: ref<CPSettings>, text: String) {
    CPDebug(s, "psychosis: " + text);
    this.PushNote(text, true);
  }

  // At most 12 lines wait (the diagnostics mod may not be installed).
  private func PushNote(text: String, count: Bool) {
    ArrayPush(this.m_notes, text);
    if ArraySize(this.m_notes) > 12 {
      ArrayErase(this.m_notes, 0);
    }
    if count {
      this.m_noteCount += 1;
    }
  }

  public func Status() -> String {
    return this.m_status;
  }

  // ------------------------------------------------------------ life cycle
  // Player ready (load, new game): a fresh state; leftovers of the last
  // session's effects are removed (they are not saved anyway).
  public func Reset(player: ref<PlayerPuppet>) {
    this.Cleanup(player);
    this.m_phase = 0;
    this.m_phaseAt = 0.0;
    this.m_cooldownUntil = 0.0;
    this.m_lastRoll = -1000000.0;
    this.m_hazard = 0.0;
    this.m_lastCollect = -1.0;
    this.m_wasInCombat = false;
    this.m_lastHealth = -1.0;
    this.m_lowLatched = false;
    this.m_killPending = false;
    this.m_lastAllowance = -1000000.0;
    this.m_graceShown = false;
    this.m_manual = false;
    // A modifier of the old puppet is gone with it.
    this.m_mod = null;
    this.m_modValue = 0.0;
  }

  public func Shutdown(player: ref<PlayerPuppet>) {
    this.Cleanup(player);
    this.RemoveModifier(player);
    this.m_phase = 0;
  }

  private func Cleanup(player: ref<PlayerPuppet>) {
    if IsDefined(this.m_takeover) {
      this.m_takeover.Stop(player, "load or session end", false);
      this.m_takeover.RemoveEffects(player);
    }
    if !IsDefined(player) {
      return;
    }
    this.StopScream(player);
    if StatusEffectSystem.ObjectHasStatusEffect(player, CPPsychosis.EpisodeEffect()) {
      StatusEffectHelper.RemoveStatusEffect(player, CPPsychosis.EpisodeEffect());
    }
    if StatusEffectSystem.ObjectHasStatusEffect(player, CPPsychosis.AftermathEffect()) {
      StatusEffectHelper.RemoveStatusEffect(player, CPPsychosis.AftermathEffect());
    }
    if this.m_phase == EnumInt(CPPsychoPhase.Warning) {
      GameObjectEffectHelper.BreakEffectLoopEvent(player, CPPsychosis.WarningFx());
    }
    if this.m_phase == EnumInt(CPPsychoPhase.Blackout) {
      GameObjectEffectHelper.StopEffectEvent(player, n"eyes_closing");
    }
    if this.m_godMode {
      GameInstance.GetGodModeSystem(player.GetGame()).RemoveGodMode(player.GetEntityID(), gameGodModeType.Invulnerable,
        CPPsychosis.GodModeReason());
      this.m_godMode = false;
    }
    this.m_debuffUntil = 0.0;
  }

  // ------------------------------------------------------------ allowance
  // From the load path, a settings change and the tick (once a second).
  public func ApplyAllowance(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float) {
    if !IsDefined(player) || !IsDefined(s) {
      return;
    }
    this.m_lastAllowance = now;
    let stats: ref<StatsSystem> = GameInstance.GetStatsSystem(player.GetGame());
    let id: StatsObjectID = Cast<StatsObjectID>(player.GetEntityID());
    let capacity: Float = stats.GetStatValue(id, gamedataStatType.Humanity);
    let over: Float = stats.GetStatValue(id, gamedataStatType.HumanityAllocated) - capacity;
    let perk: Float = stats.GetStatValue(id, gamedataStatType.Tech_Master_Perk_3_Humanity);
    let hasPerk: Bool = perk > 0.0;
    let target: Float = CPLogic.PsychoTargetAllowance(hasPerk, s.psychosisPool, s.psychosisMaxOverload, capacity);
    let value: Float = CPLogic.PsychoModifier(s.psychosisEnabled, target, perk, over);
    if AbsF(value - this.m_modValue) >= 0.5 || (value > 0.0 && !IsDefined(this.m_mod)) {
      this.RemoveModifier(player);
      if value > 0.0 {
        this.m_mod = RPGManager.CreateStatModifier(gamedataStatType.HumanityAvailable, gameStatModifierType.Additive, value);
        stats.AddModifier(id, this.m_mod);
        this.m_modValue = value;
      }
      CPDebug(s, "psychosis: over-capacity allowance " + FloatToString(perk + value) + " (perk " + FloatToString(perk)
        + " + mod " + FloatToString(value) + "), installed over capacity " + FloatToString(over));
    }
    if !s.psychosisEnabled && value > 0.0 && !this.m_graceShown {
      this.m_graceShown = true;
      CPLog("psychosis: feature off, but " + FloatToString(over) + " points are installed over capacity; the allowance "
        + "stays at what they need until cyberware is removed");
      CPToast(player.GetGame(), "Cyberpsychosis is off, but you are over the vanilla cyberware limit. Remove cyberware to get back within it.");
    }
    if value <= 0.0 {
      this.m_graceShown = false;
    }
  }

  // v0.3.10 (#157): what the mod adds to the game's own allowance right now.
  public func GetModifier() -> Float {
    return this.m_modValue;
  }

  private func RemoveModifier(player: ref<PlayerPuppet>) {
    if IsDefined(player) && IsDefined(this.m_mod) {
      GameInstance.GetStatsSystem(player.GetGame()).RemoveModifier(Cast<StatsObjectID>(player.GetEntityID()), this.m_mod);
    }
    this.m_mod = null;
    this.m_modValue = 0.0;
  }

  // ------------------------------------------------------------ risk
  // Episode hazard per second of play right now; with `withStatus` also the
  // status line (overload, expected interval) for the log and diagnostics.
  public func HazardNow(player: ref<PlayerPuppet>, s: ref<CPSettings>, withStatus: Bool) -> Float {
    let stats: ref<StatsSystem> = GameInstance.GetStatsSystem(player.GetGame());
    let id: StatsObjectID = Cast<StatsObjectID>(player.GetEntityID());
    let capacity: Float = stats.GetStatValue(id, gamedataStatType.Humanity);
    let over: Float = stats.GetStatValue(id, gamedataStatType.HumanityAllocated) - capacity;
    let hasPerk: Bool = stats.GetStatValue(id, gamedataStatType.Tech_Master_Perk_3_Humanity) > 0.0;
    let free: Float = CPLogic.PsychoFreePool(hasPerk, s.psychosisPool);
    let risky: Float = CPLogic.PsychoRiskyPoints(over, free);
    let pct: Float = CPLogic.PsychoOverPercent(risky, capacity);
    let blackLace: Bool = StatusEffectSystem.ObjectHasStatusEffect(player, t"BaseStatusEffect.BlackLaceV0")
      || StatusEffectSystem.ObjectHasStatusEffect(player, t"BaseStatusEffect.BlackLaceV1");
    let immuno: Bool = StatusEffectSystem.ObjectHasStatusEffect(player, CPPsychosis.ImmunoEffect());
    let minutes: Float = CPLogic.PsychoIntervalMinutes(pct, s.psychosisIntervalLow, s.psychosisIntervalHigh);
    let hazard: Float = CPLogic.PsychoHazardPerSecond(minutes, blackLace, s.psychosisBlackLace, immuno,
      s.psychosisImmunoReduction);
    if !withStatus {
      return hazard;
    }
    let effective: String = hazard > 0.0 ? FloatToStringPrec(1.0 / hazard / 60.0, 1) + " min" : "never";
    this.m_status = "capacity " + FloatToStringPrec(capacity, 0) + ", over " + FloatToStringPrec(over, 0) + " (free "
      + FloatToStringPrec(free, 0) + (hasPerk ? ", Edgerunner" : ", no Edgerunner") + "), risky "
      + FloatToStringPrec(risky, 0) + " = " + FloatToStringPrec(pct, 1) + " %" + (blackLace ? ", Black Lace" : "")
      + (immuno ? ", immunosuppressed" : "") + ", expected interval " + effective;
    return hazard;
  }

  public static func InFury(player: ref<PlayerPuppet>) -> Bool {
    return StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"InFury");
  }

  // A kill or takedown by V (hand-over callback).
  public func OnKill() {
    this.m_killPending = true;
  }

  // ------------------------------------------------------------ tick
  public func Tick(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float, inMenu: Bool) {
    if !IsDefined(player) || !IsDefined(s) {
      return;
    }
    if now - this.m_lastAllowance >= 1.0 {
      this.ApplyAllowance(player, s, now);
    }
    if this.m_debuffUntil > 0.0 && now >= this.m_debuffUntil {
      this.m_debuffUntil = 0.0;
      StatusEffectHelper.RemoveStatusEffect(player, CPPsychosis.AftermathEffect());
    }
    if this.m_phase != 0 {
      this.TickEpisode(player, s, now);
      this.m_killPending = false;
      return;
    }
    // Stress moments (read every tick so a fall or a combat start is not
    // missed while rolls wait for the interval).
    let inCombat: Bool = player.IsInCombat();
    let health: Float = CPAbilities.HealthPercent(player);
    let reason: String = "";
    if inCombat && !this.m_wasInCombat {
      reason = "combat started";
    }
    if CPLogic.PsychoDamageTaken(this.m_lastHealth, health) && StrLen(reason) == 0 {
      reason = "damage taken";
    }
    if health < CPLogic.PsychoLowHealth() && !this.m_lowLatched {
      this.m_lowLatched = true;
      reason = "low health";
    }
    if health >= CPLogic.PsychoLowHealth() + 5.0 {
      this.m_lowLatched = false;
    }
    if this.m_killPending && StrLen(reason) == 0 {
      reason = "kill";
    }
    this.m_killPending = false;
    this.m_wasInCombat = inCombat;
    this.m_lastHealth = health;
    // Collect the hazard of the time since the last tick while an episode
    // could start; nothing collects otherwise (cooldown, Fury, vehicle,
    // scene, menu, feature off).
    let collects: Bool = CPLogic.PsychoCollects(s.psychosisEnabled, this.m_phase, now, this.m_cooldownUntil,
      CPPsychosis.InFury(player), CPAbilities.CanAct(player) && !inMenu);
    let dt: Float = this.m_lastCollect >= 0.0 ? MinF(MaxF(now - this.m_lastCollect, 0.0), 1.0) : 0.0;
    this.m_lastCollect = now;
    if !collects {
      if !s.psychosisEnabled {
        this.m_hazard = 0.0;
      }
      return;
    }
    let rate: Float = this.HazardNow(player, s, false);
    this.m_hazard += rate * dt;
    let stress: Bool = StrLen(reason) > 0;
    if !CPLogic.PsychoRollDue(stress, now, this.m_lastRoll) {
      return;
    }
    if !stress {
      reason = "periodic check";
    }
    this.HazardNow(player, s, true);
    let spent: Float = CPLogic.PsychoSpend(this.m_hazard);
    this.m_hazard -= spent;
    this.m_lastRoll = now;
    let chance: Float = CPLogic.PsychoRollChance(spent);
    if chance <= 0.0 {
      return;
    }
    this.m_rolls += 1;
    let roll: Float = RandRangeF(0.0, 100.0);
    let hit: Bool = CPLogic.PsychoRollHits(chance, roll);
    this.m_lastRollText = "roll " + IntToString(this.m_rolls) + " (" + reason + "): " + this.m_status + ", chance "
      + FloatToStringPrec(chance, 2) + " %, rolled " + FloatToStringPrec(roll, 2) + (hit ? " -> EPISODE" : " -> no episode");
    CPDebug(s, "psychosis: " + this.m_lastRollText);
    this.PushNote(this.m_lastRollText, false);
    if hit {
      this.StartWarning(player, s, now, false);
    }
  }

  // ------------------------------------------------------------ test trigger (diagnostics key)
  public func DebugTrigger(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float) -> String {
    if !IsDefined(player) || !IsDefined(s) {
      return "no player";
    }
    if !s.psychosisEnabled {
      return "Cyberpsychosis is off in Cyberpsycho's settings";
    }
    if this.m_phase != 0 {
      return "an episode is already running (phase " + IntToString(this.m_phase) + ")";
    }
    if !CPAbilities.CanAct(player) {
      return "not possible now (vehicle, scene, Johnny or a quest restriction)";
    }
    if CPPsychosis.InFury(player) {
      return "not during Fury";
    }
    this.HazardNow(player, s, true);
    this.StartWarning(player, s, now, true);
    return "episode started by the test key (" + this.m_status + ")";
  }

  // ------------------------------------------------------------ phases
  private func StartWarning(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float, manual: Bool) {
    this.m_manual = manual;
    this.m_phase = EnumInt(CPPsychoPhase.Warning);
    this.m_phaseAt = now;
    CPLog("psychosis: warning signs" + (manual ? " (test key)" : "") + ", episode in " + IntToString(s.psychosisWarning) + " s");
    if s.psychosisWarning > 0 {
      GameObjectEffectHelper.StartEffectEvent(player, CPPsychosis.WarningFx());
      CPToastPlain(player.GetGame(), "Your chrome is whispering...", 3.0);
    }
    this.DrawWeapon(player, now);
  }

  private func StartEpisode(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float) {
    GameObjectEffectHelper.BreakEffectLoopEvent(player, CPPsychosis.WarningFx());
    this.m_phase = EnumInt(CPPsychoPhase.Episode);
    this.m_phaseAt = now;
    StatusEffectHelper.ApplyStatusEffect(player, CPPsychosis.EpisodeEffect());
    let heat: String = "off";
    if s.psychosisHeat {
      heat = CPPsychosis.GiveHeat(player);
    }
    if s.psychosisPanic {
      CPPsychosis.Panic(player);
      this.m_lastPanic = now;
    }
    this.DrawWeapon(player, now);
    CPToastPlain(player.GetGame(), "CYBERPSYCHOSIS", 3.0);
    CPLog("psychosis: episode started for " + IntToString(s.psychosisDuration) + " s; NCPD star: " + heat);
    this.m_screamLast = -1;
    if s.psychosisScreams {
      this.m_bigDone = 0;
      this.BigScream(player, s, now, "start");
      GameObject.PlaySoundEvent(player, CPPsychosis.StartSting());
    }
    if IsDefined(this.m_takeover) {
      this.m_takeover.Start(player, s, now);
    }
  }

  private func TickEpisode(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float) {
    let elapsed: Float = now - this.m_phaseAt;
    let broken: Bool = player.IsDead() || !CPPsychosis.SceneFree(player);
    switch this.m_phase {
      case 1:
        if broken {
          this.Finish(player, s, now, "warning cancelled (death or scene)");
          return;
        }
        if CPLogic.PsychoNextPhase(this.m_phase, elapsed, s.psychosisWarning, s.psychosisDuration) == 2 {
          this.StartEpisode(player, s, now);
        }
        return;
      case 2:
        if broken {
          StatusEffectHelper.RemoveStatusEffect(player, CPPsychosis.EpisodeEffect());
          this.StopEpisodeExtras(player, player.IsDead() ? "V died" : "a scene started");
          this.Finish(player, s, now, "episode ended early (death or scene)");
          return;
        }
        if s.psychosisScreams {
          let due: Float = CPLogic.PsychoBigScreamAt(s.psychosisDuration, this.m_bigDone + 1);
          if due > 0.0 && elapsed >= due {
            this.m_bigDone += 1;
            this.BigScream(player, s, now, "repeat " + IntToString(this.m_bigDone));
          }
        }
        if s.psychosisScreams && now >= this.m_screamAt {
          let list: array<CName> = CPPsychosis.Screams();
          this.m_screamLast = CPLogic.PsychoScreamPick(this.m_screamLast, RandF(), ArraySize(list));
          if this.m_screamLast >= 0 {
            this.Scream(player, s, list[this.m_screamLast], now);
          }
        }
        if s.psychosisPanic && now - this.m_lastPanic >= 5.0 {
          CPPsychosis.Panic(player);
          this.m_lastPanic = now;
        }
        // While the takeover controls V it draws its own weapon.
        let takeover: Bool = IsDefined(this.m_takeover) && this.m_takeover.Controls();
        if !takeover && now - this.m_lastDraw >= 3.0 && !IsDefined(GameObject.GetActiveWeapon(player))
            && !VehicleComponent.IsMountedToVehicle(player.GetGame(), player) {
          this.DrawWeapon(player, now);
        }
        if CPLogic.PsychoNextPhase(this.m_phase, elapsed, s.psychosisWarning, s.psychosisDuration) == 3 {
          this.EndEpisode(player, s, now);
        }
        return;
      case 3:
        if elapsed >= CPLogic.PsychoSkipAt() && !this.m_timeSkipped {
          this.m_timeSkipped = true;
          CPPsychosis.SkipTime(player, s.psychosisBlackoutMinutes);
        }
        if CPLogic.PsychoNextPhase(this.m_phase, elapsed, s.psychosisWarning, s.psychosisDuration) == 0 {
          GameObjectEffectHelper.StopEffectEvent(player, n"eyes_closing");
          GameObjectEffectHelper.StartEffectEvent(player, n"eyes_opening");
          this.Finish(player, s, now, "blackout over, " + IntToString(s.psychosisBlackoutMinutes) + " minutes passed");
        }
        return;
      default:
        this.m_phase = 0;
        return;
    }
  }

  private func EndEpisode(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float) {
    StatusEffectHelper.RemoveStatusEffect(player, CPPsychosis.EpisodeEffect());
    this.StopEpisodeExtras(player, "episode over");
    if s.psychosisBlackout && !player.IsInCombat() && CPPsychosis.SceneFree(player) {
      this.m_phase = EnumInt(CPPsychoPhase.Blackout);
      this.m_phaseAt = now;
      this.m_timeSkipped = false;
      GameObjectEffectHelper.StartEffectEvent(player, n"eyes_closing");
      this.m_godMode = GameInstance.GetGodModeSystem(player.GetGame()).AddGodMode(player.GetEntityID(),
        gameGodModeType.Invulnerable, CPPsychosis.GodModeReason());
      CPLog("psychosis: episode over, blackout");
      return;
    }
    this.Finish(player, s, now, s.psychosisBlackout ? "episode over, no blackout (still in combat)" : "episode over");
  }

  // Back to idle: god mode off, aftermath debuff, cooldown.
  private func Finish(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float, why: String) {
    if this.m_phase == EnumInt(CPPsychoPhase.Warning) {
      GameObjectEffectHelper.BreakEffectLoopEvent(player, CPPsychosis.WarningFx());
    }
    if this.m_godMode {
      GameInstance.GetGodModeSystem(player.GetGame()).RemoveGodMode(player.GetEntityID(), gameGodModeType.Invulnerable,
        CPPsychosis.GodModeReason());
      this.m_godMode = false;
    }
    this.m_phase = 0;
    this.m_phaseAt = now;
    this.m_cooldownUntil = now + Cast<Float>(Max(s.psychosisCooldown, 1)) * 60.0;
    if s.psychosisDebuff > 0 && !player.IsDead() {
      StatusEffectHelper.ApplyStatusEffect(player, CPPsychosis.AftermathEffect());
      this.m_debuffUntil = now + Cast<Float>(s.psychosisDebuff);
    }
    CPLog("psychosis: " + why + "; next episode possible in " + IntToString(s.psychosisCooldown) + " min");
  }

  // ------------------------------------------------------------ takeover and screams (v0.3.1)
  private func StopEpisodeExtras(player: ref<PlayerPuppet>, why: String) {
    if IsDefined(this.m_takeover) {
      this.m_takeover.Stop(player, why, true);
    }
    this.StopScream(player);
  }

  // Plays one of V's onomatopoeia events on V and schedules the next.
  private func Scream(player: ref<PlayerPuppet>, s: ref<CPSettings>, name: CName, now: Float) {
    this.m_screamName = name;
    let gap: Float = CPLogic.PsychoScreamGap(RandF());
    this.m_screamAt = now + gap;
    this.Layer(player, name);
    let bark: CName = CPPsychosis.ScreamBark(name);
    if IsNameValid(bark) {
      GameObject.PlayVoiceOver(player, bark, n"Scripts:CyberpsychoScream");
    }
    this.NoteDebug(s, "scream " + NameToString(name) + " x2" + (IsNameValid(bark) ? " + voice-over " + NameToString(bark) : "")
      + ", next in " + FloatToStringPrec(gap, 1) + " s");
  }

  // The long scream of V's voice, three instances at once through three
  // paths (the event on V's entity, the audio system on V's entity, and on
  // the emitter "Head"; about +3 to +5 dB over one, the owner wanted about
  // +20 % over the 0.3.3 level). No volume control exists that touches only
  // this sound: the audio parameters VO_Volume / SFX_Volume / Main_Volume are
  // the player's global sliders. The log line names the paths.
  private func BigScream(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float, why: String) {
    let female: Bool = CPPsychosis.IsFemale(player);
    let name: CName = CPPsychosis.BigScream(female);
    this.m_bigName = name;
    GameObject.PlaySoundEvent(player, name);
    let audio: ref<AudioSystem> = GameInstance.GetAudioSystem(player.GetGame());
    audio.Play(name, player.GetEntityID());
    audio.PlayOnEmitter(name, player.GetEntityID(), n"Head");
    // The ordinary screams wait until the long one is over.
    if this.m_screamAt < now + 4.5 {
      this.m_screamAt = now + 4.5;
    }
    this.NoteDebug(s, "long scream (" + why + ") " + NameToString(name) + ", " + (female ? "female" : "male")
      + " V, paths: PlaySoundEvent + AudioSystem.Play + PlayOnEmitter(Head)");
  }

  // Two instances of one event: on V's entity and through the audio system.
  private func Layer(player: ref<PlayerPuppet>, name: CName) {
    GameObject.PlaySoundEvent(player, name);
    GameInstance.GetAudioSystem(player.GetGame()).Play(name, player.GetEntityID());
  }

  private func StopScream(player: ref<PlayerPuppet>) {
    if IsNameValid(this.m_screamName) && IsDefined(player) {
      GameObject.StopSoundEvent(player, this.m_screamName);
      GameInstance.GetAudioSystem(player.GetGame()).Stop(this.m_screamName, player.GetEntityID());
    }
    this.m_screamName = n"None";
    if IsNameValid(this.m_bigName) && IsDefined(player) {
      GameObject.StopSoundEvent(player, this.m_bigName);
      let audio: ref<AudioSystem> = GameInstance.GetAudioSystem(player.GetGame());
      audio.Stop(this.m_bigName, player.GetEntityID());
      audio.Stop(this.m_bigName, player.GetEntityID(), n"Head");
    }
    this.m_bigName = n"None";
  }

  // ------------------------------------------------------------ consequences
  private func DrawWeapon(player: ref<PlayerPuppet>, now: Float) {
    this.m_lastDraw = now;
    if VehicleComponent.IsMountedToVehicle(player.GetGame(), player) || IsDefined(GameObject.GetActiveWeapon(player)) {
      return;
    }
    PlayerGameplayRestrictions.RequestLastUsedWeapon(player);
  }

  // One NCPD star through the prevention system's own star change (the
  // request its console instruction uses), only where the police can react
  // and while there are no stars. Returns what happened, for the log.
  public static func GiveHeat(player: ref<PlayerPuppet>) -> String {
    let ps: ref<PreventionSystem> = player.GetPreventionSystem();
    if !IsDefined(ps) {
      return "no prevention system";
    }
    if !PreventionSystem.CanPreventionReact(player.GetGame()) {
      return "police cannot react here";
    }
    if ps.IsChasingPlayer() {
      return "already wanted";
    }
    let req: ref<PreventionConsoleInstructionRequest> = new PreventionConsoleInstructionRequest();
    req.instruction = EPreventionSystemInstruction.Active;
    req.heatStage = EPreventionHeatStage.Heat_1;
    ps.QueueRequest(req);
    return "requested";
  }

  // Civilians nearby panic: the Terror stimulus the MaxTac arrival uses.
  public static func Panic(player: ref<PlayerPuppet>) {
    StimBroadcasterComponent.BroadcastStim(player, gamedataStimType.Terror, 30.0);
  }

  // Game time passes like in the wait menu (hours past 23 roll over), but
  // without FastForwardPlayerState, which would end every timed effect.
  public static func SkipTime(player: ref<PlayerPuppet>, minutes: Int32) {
    if minutes <= 0 {
      return;
    }
    let ts: ref<TimeSystem> = GameInstance.GetTimeSystem(player.GetGame());
    let t: GameTime = ts.GetGameTime();
    let total: Int32 = CPLogic.PsychoSkipSeconds(GameTime.Hours(t), GameTime.Minutes(t), GameTime.Seconds(t), minutes);
    ts.SetGameTimeByHMS(total / 3600, (total % 3600) / 60, total % 60, n"cyberpsycho_blackout");
  }

  // Not in a scene (high-level tier 3 to 5) and not Johnny.
  public static func SceneFree(player: ref<PlayerPuppet>) -> Bool {
    if player.IsReplacer() {
      return false;
    }
    let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    if IsDefined(psm) {
      let tier: Int32 = psm.GetInt(GetAllBlackboardDefs().PlayerStateMachine.HighLevel);
      if tier >= 3 && tier <= 5 {
        return false;
      }
    }
    return true;
  }
}

// ---------------------------------------------------------------- read-only API for other code
// #100 (aim takeover) and the diagnostics mod's test key use these.
public abstract class CPPsychosisApi {
  public static func Get(game: GameInstance) -> ref<CPPsychosis> {
    let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(game);
    return IsDefined(sys) ? sys.GetPsychosis() : null;
  }

  public static func IsEpisodeActive(game: GameInstance) -> Bool {
    let p: ref<CPPsychosis> = CPPsychosisApi.Get(game);
    return IsDefined(p) && p.IsEpisodeActive();
  }

  // 0 idle, 1 warning, 2 episode, 3 blackout.
  public static func Phase(game: GameInstance) -> Int32 {
    let p: ref<CPPsychosis> = CPPsychosisApi.Get(game);
    return IsDefined(p) ? p.Phase() : 0;
  }

  public static func RollCount(game: GameInstance) -> Int32 {
    let p: ref<CPPsychosis> = CPPsychosisApi.Get(game);
    return IsDefined(p) ? p.RollCount() : 0;
  }

  public static func LastRoll(game: GameInstance) -> String {
    let p: ref<CPPsychosis> = CPPsychosisApi.Get(game);
    return IsDefined(p) ? p.LastRoll() : "";
  }

  // The current overload and chance (computed now).
  public static func Status(game: GameInstance) -> String {
    let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(game);
    if !IsDefined(sys) || !IsDefined(sys.GetPlayer()) || !IsDefined(sys.GetSettings()) {
      return "no player";
    }
    sys.GetPsychosis().HazardNow(sys.GetPlayer(), sys.GetSettings(), true);
    return sys.GetPsychosis().Status();
  }

  // Starts an episode at once (warning first), if the feature is on and V can
  // act. Returns what happened.
  public static func DebugTrigger(game: GameInstance) -> String {
    let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(game);
    if !IsDefined(sys) {
      return "Cyberpsycho not running";
    }
    return sys.GetPsychosis().DebugTrigger(sys.GetPlayer(), sys.GetSettings(), sys.Now());
  }
}

// A kill or takedown by V: the killer gets KillRewardEvent. Entity events
// may run on worker threads, so only a hand-over is posted (Handoff.reds).
@wrapMethod(ScriptedPuppet)
protected cb func OnKillRewardEvent(evt: ref<KillRewardEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  if this.IsPlayer() && IsDefined(evt) && IsDefined(evt.victim) {
    CPPost(CPHandoff(this.GetGame(), CPHandOp.Kill, this.GetEntityID()));
  }
  return result;
}
