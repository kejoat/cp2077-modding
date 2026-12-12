// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// The reward table (record IDs, trigger facts, owning lifepath) and the pure
// decision logic. tests/rewards_ref.py mirrors every function here one to one;
// change both together. Record IDs and fact names are checked against the 2.51
// game data (see DESIGN.md, section 1 and "Implementation notes").

module LifepathRewards

enum LPRReward {
  TunedArch = 0,
  Galena = 1,
  Jacket = 2,
  Outfits = 3,
  Stickers = 4,
  Apparition = 5,
}

enum LPRStep {
  Wait = 0,
  Grant = 1,
}

enum LPRArchAction {
  AlreadyOwned = 0,
  CheckFailed = 1,
  SetFact = 2,
  EnableTuned = 3,
  ReplaceNormal = 4,
}

// ---- marker values (mod-owned facts lpr_*, saved with the game) ----

// Not seen yet.
public func LPRMarkerNone() -> Int32 {
  return 0;
}

// The trigger fired while the mod was active; the grant is still to be done.
public func LPRMarkerDue() -> Int32 {
  return 1;
}

// Handed out by this mod.
public func LPRMarkerGranted() -> Int32 {
  return 2;
}

// Decided without a grant: already owned, or the Tech check failed.
public func LPRMarkerDeclined() -> Int32 {
  return 3;
}

// ---- table ----

public func LPRAllRewards() -> array<LPRReward> {
  return [LPRReward.TunedArch, LPRReward.Galena, LPRReward.Jacket, LPRReward.Outfits, LPRReward.Stickers,
    LPRReward.Apparition];
}

// The lifepath that gets the reward in vanilla; it is never granted to that
// lifepath. Invalid = every lifepath gets it (each has its own outfit; the
// stickers are unlocked for all, which also fixes the missing Street Kid one).
public func LPROwner(r: LPRReward) -> gamedataLifePath {
  switch r {
    case LPRReward.TunedArch:
      return gamedataLifePath.Nomad;
    case LPRReward.Galena:
      return gamedataLifePath.Nomad;
    case LPRReward.Jacket:
      return gamedataLifePath.StreetKid;
    case LPRReward.Apparition:
      return gamedataLifePath.Corporate;
    default:
      return gamedataLifePath.Invalid;
  }
}

// Facts that mark the reward's moment; any of them > 0 means it has passed.
public func LPRTriggerFacts(r: LPRReward) -> array<CName> {
  switch r {
    case LPRReward.TunedArch:
      // The Pickup (q003): set at Jackie's bike for every lifepath, right
      // before the Nomad-only "Tailpipe" choice and its Tech check.
      return [n"q003_jackie_met_motorcycle"];
    case LPRReward.Galena:
      // Ghost Town (q103) finished.
      return [n"q103_done"];
    case LPRReward.Jacket:
      // Heroes (sq018) finished; the Street Kid job mq017 is armed then.
      return [n"sq018_done"];
    case LPRReward.Outfits:
      // First visit to V's room after the prologue (q001): stash opened, or
      // the mandatory sleep.
      return [n"q001_checked_stash", n"q001_01_go_to_sleep_done"];
    case LPRReward.Stickers:
      // End of the lifepath prologue; vanilla grants the stickers here.
      return [n"q000_done"];
    case LPRReward.Apparition:
      // The Corpo side job mq041 is armed after q110.
      return [n"q110_done"];
    default:
      return [];
  }
}

public func LPRMarkerFact(r: LPRReward) -> CName {
  switch r {
    case LPRReward.TunedArch:
      return n"lpr_tuned_arch";
    case LPRReward.Galena:
      return n"lpr_galena";
    case LPRReward.Jacket:
      return n"lpr_semurai_jacket";
    case LPRReward.Outfits:
      return n"lpr_outfits";
    case LPRReward.Stickers:
      return n"lpr_stickers";
    case LPRReward.Apparition:
      return n"lpr_apparition";
    default:
      return n"";
  }
}

public func LPRRewardLabel(r: LPRReward) -> String {
  switch r {
    case LPRReward.TunedArch:
      return "tuned_arch";
    case LPRReward.Galena:
      return "galena";
    case LPRReward.Jacket:
      return "semurai_jacket";
    case LPRReward.Outfits:
      return "outfits";
    case LPRReward.Stickers:
      return "stickers";
    case LPRReward.Apparition:
      return "apparition";
    default:
      return "unknown";
  }
}

// Outfit pieces of one lifepath: the second copy vanilla puts into V's room
// stash, plus the starting variant worn from character creation.
public func LPROutfitOf(lp: gamedataLifePath) -> array<TweakDBID> {
  switch lp {
    case gamedataLifePath.Corporate:
      return [t"Items.Q000_Corpo_FormalJacket2", t"Items.Q000_Corpo_FormalJacket", t"Items.Q000_Corpo_FormalPants",
        t"Items.Q000_Corpo_FormalShoes"];
    case gamedataLifePath.Nomad:
      return [t"Items.Q000_Nomad_noPatch_Vest", t"Items.Q000_Nomad_Vest", t"Items.Q000_Nomad_TShirt",
        t"Items.Q000_Nomad_Pants", t"Items.Q000_Nomad_Boots"];
    case gamedataLifePath.StreetKid:
      return [t"Items.Q000_StreetKid_TShirt", t"Items.Q000_StreetKid_Pants", t"Items.Q000_StreetKid_Shoes"];
    default:
      return [];
  }
}

// The outfits of the two other lifepaths.
public func LPROutfitItemsFor(lp: gamedataLifePath) -> array<TweakDBID> {
  let result: array<TweakDBID>;
  if Equals(lp, gamedataLifePath.Invalid) || Equals(lp, gamedataLifePath.Count) {
    return result;
  }
  let paths: array<gamedataLifePath> = [gamedataLifePath.Corporate, gamedataLifePath.Nomad,
    gamedataLifePath.StreetKid];
  for p in paths {
    if NotEquals(p, lp) {
      let items: array<TweakDBID> = LPROutfitOf(p);
      for id in items {
        ArrayPush(result, id);
      }
    }
  }
  return result;
}

public func LPRStickerIds() -> array<TweakDBID> {
  // PhotoModeRewards.sticker_lifepath_corpo / _nomad / _streetkid
  return [t"PhotoModeStickers.txt_034", t"PhotoModeStickers.txt_033", t"PhotoModeStickers.txt_032"];
}

// Vehicles by record name: VehicleSystem.EnablePlayerVehicle takes a string,
// and TDBID.ToStringDEBUG is not reliable in release builds.
public func LPRTunedArchName() -> String {
  return "Vehicle.v_sportbike2_arch_jackie_tuned_player";
}

public func LPRNormalArchName() -> String {
  return "Vehicle.v_sportbike2_arch_jackie_player";
}

public func LPRGalenaName() -> String {
  return "Vehicle.v_standard2_thorton_galena_bobas_player";
}

public func LPRTunedArchId() -> TweakDBID {
  return t"Vehicle.v_sportbike2_arch_jackie_tuned_player";
}

public func LPRNormalArchId() -> TweakDBID {
  return t"Vehicle.v_sportbike2_arch_jackie_player";
}

public func LPRGalenaId() -> TweakDBID {
  return t"Vehicle.v_standard2_thorton_galena_bobas_player";
}

public func LPRJacketId() -> TweakDBID {
  return t"Items.MQ017_Samerai_Jacket";
}

public func LPRApparitionId() -> TweakDBID {
  return t"Items.Preset_Kenshin_Frank";
}

// ---- pure decisions ----

// Applies to this V at all (reward switched on, not V's own lifepath)?
public func LPRApplies(master: Bool, toggle: Bool, lifepath: gamedataLifePath, owner: gamedataLifePath) -> Bool {
  if !master || !toggle {
    return false;
  }
  if Equals(lifepath, gamedataLifePath.Invalid) || Equals(lifepath, gamedataLifePath.Count) {
    return false;
  }
  return NotEquals(owner, lifepath);
}

// A trigger fact fired while the game runs: mark the reward as due?
public func LPRShouldMarkDue(applies: Bool, value: Int32, marker: Int32) -> Bool {
  return applies && value > 0 && marker == LPRMarkerNone();
}

// What to do with one reward now (on load or after a trigger).
public func LPRDecide(applies: Bool, triggerPassed: Bool, marker: Int32, catchUp: Bool) -> LPRStep {
  if !applies {
    return LPRStep.Wait;
  }
  if marker >= LPRMarkerGranted() {
    return LPRStep.Wait;
  }
  if marker == LPRMarkerDue() {
    return LPRStep.Grant;
  }
  if !triggerPassed {
    return LPRStep.Wait;
  }
  return catchUp ? LPRStep.Grant : LPRStep.Wait;
}

// Jackie's Tuned ARCH. heroesDone: sq018_done > 0 (vanilla will not hand out a
// bike any more). The normal ARCH being owned also means Heroes delivered it.
public func LPRArchDecide(tunedOwned: Bool, normalOwned: Bool, heroesDone: Bool, checkPassed: Bool) -> LPRArchAction {
  if tunedOwned {
    return LPRArchAction.AlreadyOwned;
  }
  if !checkPassed {
    return LPRArchAction.CheckFailed;
  }
  if normalOwned {
    return LPRArchAction.ReplaceNormal;
  }
  if heroesDone {
    return LPRArchAction.EnableTuned;
  }
  return LPRArchAction.SetFact;
}

// The vanilla blue check: PlayerBuilds.Techie >= MEDIUM for the q003 content.
public func LPRCheckPasses(playerValue: Int32, checkValue: Int32) -> Bool {
  return playerValue >= checkValue;
}

// Marker after a grant attempt that gave `given` of `wanted` things.
public func LPRMarkerAfter(given: Int32, wanted: Int32) -> Int32 {
  if wanted > 0 && given == 0 {
    return LPRMarkerDeclined();
  }
  return LPRMarkerGranted();
}
