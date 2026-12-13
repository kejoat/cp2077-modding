// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// v0.1.7: "Berserk: allow ranged weapons" (owner request, default off).
//
// How vanilla (2.51) makes Berserk melee-only: the Berserk cyberware's action
// (CyberwareAction.UseAdvancedBerserk) applies a status effect derived from
// BaseStatusEffect.AdvancedBerserk (status_effect\breserk_advanced.tweak),
// whose gameplayTags are "Berserk", "GameplayRestriction", "Melee",
// "NoInhalerOrInjector", "NoGrenadeOrGadget", "VehicleNoInteraction", ...
// Nothing Berserk-specific does the weapon work; the generic "Melee"
// restriction tag does, wherever a script asks
// StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"Melee"):
// - PlayerGameplayRestrictions.OnGameplayRestrictionAdded (when the effect is
//   applied) calls RequestMeleeWeapon: the instant swap to the last melee
//   weapon (or fists);
// - EquipmentSystemPlayerData.CheckWeaponAgainstGameplayRestrictions refuses
//   every item tagged RangedWeapon (number keys, scroll, weapon wheel, draw);
// - QuickSlotsManager.ChooseWeaponsWheel offers the melee-only wheel;
// - the upper-body state machine (AimingStateEvents, EmptyHandsEvents,
//   ForceSafeEvents) draws a melee weapon from empty hands, and the left-hand
//   cyberware state (Projectile Launcher) is blocked.
// The tag check is native and cannot be wrapped, so with the option on the
// three script gates above let ranged weapons through while the only status
// effects carrying "Melee" are Berserk ones. The tag itself, the Berserk
// stats, the healing and grenade blocks and everything else stay. The
// state-machine parts stay vanilla (from empty hands Berserk still draws a
// melee weapon; the launcher stays blocked). No TweakDB edit, so turning the
// option off is immediate and leaves nothing behind.
//
// Threads: RequestMeleeWeapon runs from the player's status-effect event (a
// worker thread may run it), the other two from equipment requests and the
// wheel. All three only read (settings, status effects into a local array)
// and change only their own return value.

module Cyberpsycho

public abstract class CPBerserkRanged {
  // True while the option is on and every status effect on the player that
  // carries the "Melee" restriction is a Berserk.
  public static func Allowed(owner: ref<GameObject>) -> Bool {
    if !IsDefined(owner) || !owner.IsPlayer() {
      return false;
    }
    let s: ref<CPSettings> = CPGetSettings(owner.GetGame());
    if !IsDefined(s) || !s.berserkAllowRanged {
      return false;
    }
    let effects: array<ref<StatusEffect>>;
    GameInstance.GetStatusEffectSystem(owner.GetGame()).GetAppliedEffectsWithTag(owner.GetEntityID(), n"Melee", effects);
    let berserk: Int32 = 0;
    for e in effects {
      if IsDefined(e) && IsDefined(e.GetRecord()) && IsDefined(e.GetRecord().StatusEffectType())
        && Equals(e.GetRecord().StatusEffectType().Type(), gamedataStatusEffectType.Berserk) {
        berserk += 1;
      }
    }
    return CPLogic.BerserkRangedAllowed(true, ArraySize(effects), berserk);
  }
}

// The instant swap to melee when Berserk starts.
@wrapMethod(PlayerGameplayRestrictions)
public final static func RequestMeleeWeapon(player: wref<PlayerPuppet>, opt animType: gameEquipAnimationType) {
  if CPBerserkRanged.Allowed(player) {
    return;
  }
  wrappedMethod(player, animType);
}

// Equipping or drawing a ranged weapon during Berserk.
@wrapMethod(EquipmentSystemPlayerData)
public final func CheckWeaponAgainstGameplayRestrictions(weaponItem: ItemID, opt suppressDriverWarnings: Bool, opt isLeftWeapon: Bool) -> Bool {
  let ok: Bool = wrappedMethod(weaponItem, suppressDriverWarnings, isLeftWeapon);
  if ok {
    return true;
  }
  let owner: ref<GameObject> = this.m_owner;
  if !CPBerserkRanged.Allowed(owner) {
    return false;
  }
  let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(weaponItem));
  if !IsDefined(rec) {
    return false;
  }
  let oneHandedBlock: Bool = StatusEffectSystem.ObjectHasStatusEffectWithTag(owner, n"OneHandedFirearms")
    && (isLeftWeapon || !rec.TagsContains(n"OneHandedRangedWeapon"));
  return CPLogic.BerserkRangedWeaponOk(false, true, rec.TagsContains(n"RangedWeapon"),
    StatusEffectSystem.ObjectHasStatusEffectWithTag(owner, n"NoWeapons"),
    StatusEffectSystem.ObjectHasStatusEffectWithTag(owner, n"Fists"), oneHandedBlock);
}

// The weapon wheel offers every weapon instead of the melee-only wheel.
@wrapMethod(QuickSlotsManager)
public const final func ChooseWeaponsWheel(out weaponsWheel: array<QuickSlotCommand>) {
  let player: ref<GameObject> = this.m_Player;
  if !this.IsSelectingCombatItemPrevented() && CPBerserkRanged.Allowed(player)
    && !StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"Fists") {
    this.GetRegularWeaponsWheel(weaponsWheel);
    return;
  }
  wrappedMethod(weaponsWheel);
}
