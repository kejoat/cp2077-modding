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

// ---------------------------------------------------------------- v0.2.1: crosshair during Berserk
// Owner report (in game): with "Allow ranged weapons" V keeps the gun, but the
// crosshair is gone during Berserk. How vanilla (2.51 scripts) hides it:
// nothing in the crosshair controllers (gameuiCrosshairContainerController,
// gameuiCrosshairBaseGameController and its subclasses) checks Berserk. The
// only UI hook of the Berserk status effects is their gameplay tag "Berserk"
// (status_effect\berserk.tweak, breserk_advanced.tweak): PlayerPuppet's
// status-effect callbacks set UIGameData.BerserkActive and push
// UIGameContext.Berserk on apply (pop on removal). The HUD layer shows or
// hides its entries per game context (native HUD data, not in the scripts),
// so the crosshair goes with the Berserk context [inferred; unverified in
// game]. BerserkActive is read only by the quickslot HUD (healing and
// grenade cells hide; untouched here).
//
// Reversible filter, from the tick (0.25 s): while the option is on, Berserk
// runs (tag "Berserk") and a ranged weapon is in the hands, the Berserk
// context is popped (UISystem.PopGameContext); with a melee weapon or fists
// again, the option off or another melee-only effect, it is pushed back.
// When Berserk ends while it is popped, vanilla's own pop is skipped (the
// wrap below only reads the flag) and the flag is cleared on the next tick.
// Everything else of Berserk stays. Threads: the tick runs on the game
// thread; the wrap only reads.
//
// v0.2.3 (owner report: Berserk with the option on hides much more than the
// crosshair, e.g. the loot markers). Checked in the HUD layer data
// (base\gameplay\gui\prototype_hud.inkhud, gameContextVisibility of its 72
// entries, 2.51): the Berserk context shows only player_health_bar,
// dpad_hint, minimap, interactions_root and fps_counter; every other entry
// is hidden while it is on the stack, among them crosshair, ammo_counter,
// hit marker, damage_digits, damage_indicator, mappins (world markers incl.
// loot), quest_list, gps, stealth_indicator, scanner, quickhacks, wanted_bar,
// boss_healthbar, items_notification_queue, onscreen message. No entry is
// shown only in the Berserk context. So the context is now lifted for the
// whole Berserk while ranged weapons are allowed (CPLogic.BerserkHudWanted),
// not only while a gun is in the hands: the full HUD stays, nothing of
// Berserk's own HUD is lost. Berserk's visual effect is a status-effect VFX
// (perk_edgerunner, the screen-effect setting), not this context, so it is
// unchanged. The quickslot HUD still hides healing and grenade cells
// (UIGameData.BerserkActive; both stay blocked by Berserk's tags).
public abstract class CPBerserkHud {
  public static func RangedInHands(player: ref<PlayerPuppet>) -> Bool {
    let weapon: ref<WeaponObject> = GameObject.GetActiveWeapon(player);
    return IsDefined(weapon) && WeaponObject.IsRanged(weapon.GetItemID());
  }

  public static func Tick(player: ref<PlayerPuppet>, sys: ref<CyberpsychoSystem>) {
    if !IsDefined(player) || !IsDefined(sys) {
      return;
    }
    let active: Bool = StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"Berserk");
    let popped: Bool = sys.BerserkContextPopped();
    if !active && !popped {
      return;
    }
    let want: Bool = CPLogic.BerserkHudWanted(active, active && CPBerserkRanged.Allowed(player));
    let ui: ref<UISystem> = GameInstance.GetUISystem(player.GetGame());
    switch CPLogic.BerserkHudAction(active, want, popped) {
      case 1:
        // Pop first: the wrap below skips Berserk pops while the flag is set.
        ui.PopGameContext(UIGameContext.Berserk);
        sys.SetBerserkContextPopped(true);
        CPTrace(player.GetGame(), "berserk HUD: ranged weapons allowed, Berserk HUD context lifted (full HUD: crosshair, ammo, markers, quest list)"
          + (CPBerserkHud.RangedInHands(player) ? ", ranged weapon in hands" : ""));
        break;
      case 2:
        sys.SetBerserkContextPopped(false);
        ui.PushGameContext(UIGameContext.Berserk);
        CPTrace(player.GetGame(), "berserk HUD: ranged weapons no longer allowed (option off or another melee-only effect), Berserk HUD context back");
        break;
      case 3:
        sys.SetBerserkContextPopped(false);
        CPTrace(player.GetGame(), "berserk HUD: Berserk ended, its context was already lifted");
        break;
      default:
        break;
    }
  }
}

// Berserk ended while its context is lifted by the mod: vanilla's pop is
// skipped (the context is not on the stack). Read-only.
@wrapMethod(UISystem)
public final func PopGameContext(context: UIGameContext, opt invalidate: Bool) {
  if Equals(context, UIGameContext.Berserk) {
    let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(this.GetGameInstance());
    if IsDefined(sys) && sys.BerserkContextPopped() {
      return;
    }
  }
  wrappedMethod(context, invalidate);
}
