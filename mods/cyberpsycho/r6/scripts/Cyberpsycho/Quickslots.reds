// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Feature 6, v0.1.7: own quickslots (decision 6; Custom Quickslots was not
// consulted, see DESIGN.md). Up to eight slots, each with its own key (Input
// Loader actions CyberpsychoSlot1..8, rebound through the Mod Settings key
// fields cyberpsychoSlot<n>Key) and its own cell in a HUD row
// (QuickslotHud.reds). What a slot holds is chosen in the inventory and saved
// per save in quest facts. v0.2.0 (issue #26): the slots are extra cells of
// the inventory's Quick Access panel, filled through the game's item chooser
// (InventoryQuickAccess.reds); the 0.1.7 "point and press the key" way
// (QuickslotMenu.reds) is an option, off by default.
//
// Slot kinds and how a key press uses them:
// - healing item (MaxDoc, Bounce Back, Blood Pump): CPHealing.UseItem;
//   v0.2.0: MaxDoc and Bounce Back through the game's container path (the
//   healing hotkey keeps its item, only its heal values are lent), Blood Pump
//   still borrows the healing hotkey for the use (documented exception);
// - grenade: tap = throw it. The game's gadget request (RequestGadget) equips
//   the item in the grenade hotkey (GetActiveGadget), so the grenade is put
//   there; with the throw button not held, the grenade state machine goes
//   straight to its quick throw. The previous grenade-key item goes back when
//   the throw is over (documented exception). Hold = next owned grenade type
//   into this slot (the old grenade cycling);
// - food, drinks, boosters: the backpack's own consume/drink/eat action,
//   nothing borrowed;
// - Sandevistan, Berserk, cyberdeck (Overclock): CPAbilities, nothing borrowed;
// - Projectile Launcher: no script path fires it, so the key puts it on the
//   grenade key (and back to the previous item on the next press).
//
// v0.2.4 (owner test of 0.2.3, issue #26):
// - at most six slots (keys 5 6 7 8 9 0);
// - Sandevistan, Berserk and cyberdeck (Overclock) are no longer slot items
//   (they have the ability key and the own Overclock / Berserk keys); a slot
//   that still holds one from an older version is emptied on load;
// - Optical Camo (integumentary, the game's gadget-key cyberware) is a slot
//   item: the key uses it with the item's own action (ItemActionsHelper
//   .UseItem, the call the ability key makes for Sandevistan and Berserk);
// - Projectile Launcher: the key fires it at once. The equipment system's
//   own left-hand cyberware request (RequestLeftHandCyberware) draws the
//   installed launcher (GetActiveCyberware finds it in the arm slots, the
//   grenade key is not touched); with the gadget button not held, the
//   left-hand cyberware state machine takes its quick action (the launcher
//   record has the tag QuickAction), i.e. one shot [inferred from the 2.51
//   scripts, not seen in game]. The grenade key keeps its item.
//
// v0.2.6 (issue #29): the Optical Camo key toggles. The camo is the status
// effect its action applies (UseOpticalCamo<quality> -> BaseStatusEffect
// .OpticalCamoPlayerBuff<quality>, tags Cloak, CamoActiveOnPlayer,
// ActiveCamo; the stat OpticalCamoIsActive comes from it). While an effect
// with CamoActiveOnPlayer is on, PlayerPuppet lets the charge pool
// OpticalCamoCharges decay and stops its regeneration; when the effect goes
// (time up or removed) it turns regeneration back on and decay off. The game
// itself never ends the item's camo early (its gadget key only plays the
// "empty" sound while the pool is not full), but it removes camo effects the
// same way elsewhere (StatusEffectHelper.RemoveStatusEffect, e.g. the Cool
// perk camo). So a second press removes the item's camo effect: the camo
// ends with its own end sound and look, and the charge refills from what is
// left, exactly as after a normal end. The Cool perks' camo effects
// (OpticalCamoSlideCoolPerk, OpticalCamoGrapple) are left alone. A press
// within half a second of the start is ignored (CPLogic.CamoKeyAction).
//
// v0.2.7 (issue #36): option "Optical Camo like Sandevistan" (default off).
// The camo's charge model is the Sandevistan's already: the pool
// OpticalCamoCharges has max = recharge duration x camo duration points,
// drains at recharge-duration points per second while the camo runs (empty
// after the camo's duration) and refills at duration points per second while
// it is off (full after the recharge time); only the item's action insists on
// a full pool (prereq OpticalCamoCharges >= 100 %). The vanilla Sandevistans
// without a cooldown (UseSandevistan: pool > 0) work the same way. With the
// option, the key ends a running camo (no lockout, the charge refills from
// where it is), starts it with a full pool through the item's action and with
// a partial pool by applying the action's camo status effect directly (the
// pool then drains from where it is), and refuses while locked. The tick ends
// a running camo when the pool is empty and locks the key until the pool is
// full again (the only "red" state, CPLogic.CamoLocked / CamoDrainEnd). The
// balance knobs stay the game's: drain = the camo's duration, refill = its
// recharge time. The game's own gadget key still needs a full pool.
//
// The listener and the menu hooks run on the game thread (input dispatch,
// ink controllers); the tick runs from the DelaySystem. No worker-thread hook
// is involved.

module Cyberpsycho

enum CPQsKind {
  None = 0,
  Heal = 1,
  Grenade = 2,
  Consumable = 3,
  Sandevistan = 4,
  Berserk = 5,
  Overclock = 6,
  Launcher = 7,
  // v0.2.4: active cyberware used with its own action (Optical Camo).
  // Sandevistan (4), Berserk (5) and Overclock (6) are retired: KindOf never
  // returns them any more.
  Ability = 8,
}

public class CPQuickslotListener {
  public let player: wref<PlayerPuppet>;
  // Engine time of each slot's accepted gameplay press (0 = none).
  private let m_pressedAt: array<Float>;
  // v0.1.9: engine time of the last event of these keys seen while a menu was
  // open (the menu assigns with the same keys).
  private let m_menuAt: Float;
  private let m_menuSeen: Bool;

  public static func GuardSeconds() -> Float {
    return 0.5;
  }

  protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
    let index: Int32 = CPQuickslots.IndexOfAction(ListenerAction.GetName(action));
    if index < 0 {
      return false;
    }
    let player: ref<PlayerPuppet> = this.player;
    if !IsDefined(player) {
      return false;
    }
    let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(player.GetGame());
    if !IsDefined(sys) {
      return false;
    }
    let s: ref<CPSettings> = sys.GetSettings();
    if !s.quickslotsEnabled || index >= s.SlotCount() {
      return false;
    }
    while ArraySize(this.m_pressedAt) <= index {
      ArrayPush(this.m_pressedAt, 0.0);
    }
    // v0.1.9: the menu's use of these keys (assigning) never reaches the
    // world: events while a menu is open only mark the time and drop any
    // pending press; a press shortly after a menu input is ignored, and a
    // release counts only for a press accepted in gameplay.
    let real: Float = EngineTime.ToFloat(GameInstance.GetEngineTime(player.GetGame()));
    let inMenu: Bool = sys.InMenu();
    let controlling: Bool = CPQuickslots.IsControllingDevice(player);
    let menuAt: Float = this.m_menuSeen ? this.m_menuAt : -1.0;
    menuAt = MaxF(menuAt, sys.MenuKeyAt());
    if inMenu || controlling {
      if inMenu {
        this.m_menuAt = real;
        this.m_menuSeen = true;
      }
      let i: Int32 = 0;
      while i < ArraySize(this.m_pressedAt) {
        this.m_pressedAt[i] = 0.0;
        i += 1;
      }
      return false;
    }
    let pressed: Bool = ListenerAction.IsButtonJustPressed(action);
    let released: Bool = ListenerAction.IsButtonJustReleased(action);
    if pressed {
      if !CPLogic.QsPressAllowed(inMenu, real, menuAt, CPQuickslotListener.GuardSeconds()) {
        this.m_pressedAt[index] = 0.0;
        CPDebug(s, "quickslot " + IntToString(index + 1) + ": press right after a menu ignored");
        return false;
      }
      this.m_pressedAt[index] = real;
    }
    let state: ref<CPQuickslotState> = sys.GetQuickslots();
    let now: Float = sys.Now();
    if Equals(state.KindAt(index), CPQsKind.Grenade) {
      // Tap = throw, hold = next grenade type: decided on release.
      if released {
        let pressedAt: Float = this.m_pressedAt[index];
        this.m_pressedAt[index] = 0.0;
        if CPLogic.QsReleaseAllowed(inMenu, pressedAt) {
          if CPLogic.IsHold(pressedAt, real, 0.4) {
            state.CycleGrenade(player, s, index);
          } else {
            state.Use(player, sys, index, now);
          }
        }
      }
      return false;
    }
    if pressed {
      state.Use(player, sys, index, now);
    }
    if released {
      this.m_pressedAt[index] = 0.0;
    }
    return false;
  }
}

public abstract class CPQuickslots {
  // v0.3.1 (issue #102): V stands still on foot, outside combat (player
  // state machine blackboard). Without the blackboard: not still.
  public static func PlayerStill(player: ref<PlayerPuppet>) -> Bool {
    if !IsDefined(player) {
      return false;
    }
    let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    if !IsDefined(psm) {
      return false;
    }
    let d: ref<PlayerStateMachineDef> = GetAllBlackboardDefs().PlayerStateMachine;
    return CPLogic.WriteAllowed(psm.GetInt(d.Locomotion), psm.GetBool(d.IsMovingHorizontally),
      psm.GetBool(d.MountedToVehicle), player.IsInCombat());
  }

  public static func MaxSlots() -> Int32 {
    return CPLogic.MaxQuickslots();
  }

  public static func ActionName(index: Int32) -> CName {
    switch index {
      case 0: return n"CyberpsychoSlot1";
      case 1: return n"CyberpsychoSlot2";
      case 2: return n"CyberpsychoSlot3";
      case 3: return n"CyberpsychoSlot4";
      case 4: return n"CyberpsychoSlot5";
      case 5: return n"CyberpsychoSlot6";
      default: return n"None";
    }
  }

  public static func IndexOfAction(name: CName) -> Int32 {
    let i: Int32 = 0;
    while i < CPQuickslots.MaxSlots() {
      if Equals(CPQuickslots.ActionName(i), name) {
        return i;
      }
      i += 1;
    }
    return -1;
  }

  // Menus: the global input callbacks get ink pointer events.
  public static func IndexOfPointerEvent(evt: ref<inkPointerEvent>) -> Int32 {
    if !IsDefined(evt) {
      return -1;
    }
    let i: Int32 = 0;
    while i < CPQuickslots.MaxSlots() {
      if evt.IsAction(CPQuickslots.ActionName(i)) {
        return i;
      }
      i += 1;
    }
    return -1;
  }

  public static func RegisterActions(player: ref<PlayerPuppet>, listener: ref<CPQuickslotListener>) {
    let i: Int32 = 0;
    while i < CPQuickslots.MaxSlots() {
      player.RegisterInputListener(listener, CPQuickslots.ActionName(i));
      i += 1;
    }
  }

  public static func UnregisterActions(player: ref<PlayerPuppet>, listener: ref<CPQuickslotListener>) {
    let i: Int32 = 0;
    while i < CPQuickslots.MaxSlots() {
      player.UnregisterInputListener(listener, CPQuickslots.ActionName(i));
      i += 1;
    }
  }

  public static func FactA(index: Int32) -> CName {
    return StringToName("cyberpsycho_qs" + IntToString(index + 1) + "_a");
  }

  public static func FactB(index: Int32) -> CName {
    return StringToName("cyberpsycho_qs" + IntToString(index + 1) + "_b");
  }

  // v0.2.4: set once the key migration ran in this save.
  public static func KeysFact() -> CName {
    return n"cyberpsycho_keys_v024";
  }

  public static func KeyLabel(s: ref<CPSettings>, index: Int32) -> String {
    let key: EInputKey = s.SlotKey(index);
    return CPLogic.KeyLabel(EnumValueToString("EInputKey", Cast<Int64>(EnumInt(key))));
  }

  public static func Message(player: ref<PlayerPuppet>, s: ref<CPSettings>, msg: String) {
    if s.quickslotMessages {
      CPToast(player.GetGame(), msg);
    }
  }

  public static func ItemName(record: TweakDBID) -> String {
    let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(record);
    if !IsDefined(rec) {
      return TDBID.ToStringDEBUG(record);
    }
    return GetLocalizedTextByKey(rec.DisplayName());
  }

  public static func Pack(record: TweakDBID) -> Int64 {
    return Cast<Int64>(TDBID.ToNumber(record));
  }

  // What a slot may hold, from the item itself (rules: CPLogic.QsKindFor).
  public static func KindOf(item: ItemID) -> CPQsKind {
    if !ItemID.IsValid(item) {
      return CPQsKind.None;
    }
    let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(item));
    if !IsDefined(rec) || !IsDefined(rec.ItemType()) {
      return CPQsKind.None;
    }
    let typeCode: Int32 = 0;
    switch rec.ItemType().Type() {
      case gamedataItemType.Con_Inhaler:
      case gamedataItemType.Con_Injector:
      case gamedataItemType.Cyb_HealingAbility:
        typeCode = 1;
        break;
      case gamedataItemType.Gad_Grenade:
        typeCode = 2;
        break;
      case gamedataItemType.Cyb_Launcher:
        typeCode = 3;
        break;
      case gamedataItemType.Con_Edible:
      case gamedataItemType.Con_LongLasting:
        typeCode = IsDefined(CPQuickslots.ConsumeAction(item)) ? 4 : 0;
        break;
      case gamedataItemType.Cyb_Ability:
        typeCode = 5;
        break;
      default:
        break;
    }
    let area: gamedataEquipmentArea = EquipmentSystem.GetEquipAreaType(item);
    let areaCode: Int32 = 0;
    if Equals(area, gamedataEquipmentArea.SystemReplacementCW) {
      areaCode = 1;
    } else {
      if Equals(area, gamedataEquipmentArea.EyesCW) {
        areaCode = 2;
      }
    }
    return IntEnum<CPQsKind>(CPLogic.QsKindFor(typeCode, areaCode));
  }

  // v0.2.4: OS cyberware a slot could hold before (Sandevistan, Berserk,
  // cyberdeck): such a slot is emptied on load.
  public static func IsRetired(item: ItemID) -> Bool {
    if !ItemID.IsValid(item) || NotEquals(EquipmentSystem.GetEquipAreaType(item), gamedataEquipmentArea.SystemReplacementCW) {
      return false;
    }
    let record: TweakDBID = ItemID.GetTDBID(item);
    let cwType: CName = TweakDBInterface.GetCName(record + t".cyberwareType", n"None");
    let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(record);
    return Equals(cwType, n"Sandevistan") || Equals(cwType, n"Berserk") || Equals(cwType, n"Cyberdeck")
      || IsDefined(rec) && rec.TagsContains(n"Cyberdeck");
  }

  // The backpack's own use actions (food: Eat, drinks: Drink, alcohol and
  // boosters: Consume).
  public static func ConsumeAction(item: ItemID) -> wref<ObjectAction_Record> {
    let action: wref<ObjectAction_Record> = ItemActionsHelper.GetConsumeAction(item);
    if !IsDefined(action) {
      action = ItemActionsHelper.GetDrinkAction(item);
    }
    if !IsDefined(action) {
      action = ItemActionsHelper.GetEatAction(item);
    }
    return action;
  }

  // v0.3.12 (issue #173): true while V controls a camera, turret or other
  // device (TakeOverControlSystem) or a vehicle from a distance.
  public static func IsControllingDevice(player: ref<PlayerPuppet>) -> Bool {
    if !IsDefined(player) {
      return false;
    }
    let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    if !IsDefined(psm) {
      return false;
    }
    let bb: ref<PlayerStateMachineDef> = GetAllBlackboardDefs().PlayerStateMachine;
    return CPLogic.IsControllingDevice(psm.GetBool(bb.IsControllingDevice),
      EntityID.IsDefined(psm.GetEntityID(bb.EntityIDVehicleRemoteControlled)), false);
  }

  // Alive, V, not controlling a device, not in a scene or dialogue choice.
  public static func CanUseItemNow(player: ref<PlayerPuppet>) -> Bool {
    if !IsDefined(player) || player.IsDead() || player.IsReplacer() || CPQuickslots.IsControllingDevice(player) {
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

  // The checks the player state machine makes before its gadget request
  // (UpperBodyTransition, 2.51), as far as they can be read from outside.
  public static func CanThrowNow(player: ref<PlayerPuppet>) -> Bool {
    if !CPQuickslots.CanUseItemNow(player) {
      return false;
    }
    let game: GameInstance = player.GetGame();
    if VehicleComponent.IsMountedToVehicle(game, player) || PlayerGameplayRestrictions.IsHotkeyRestricted(game, EHotkey.RB) {
      return false;
    }
    if StatusEffectSystem.ObjectHasStatusEffectOfType(player, gamedataStatusEffectType.Stunned) {
      return false;
    }
    let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    if IsDefined(psm) {
      let bb: ref<PlayerStateMachineDef> = GetAllBlackboardDefs().PlayerStateMachine;
      if psm.GetInt(bb.CombatGadget) != 0 || psm.GetInt(bb.Consumable) != 0 || psm.GetInt(bb.LeftHandCyberware) != 0 {
        return false;
      }
      if psm.GetInt(bb.Vision) == 1 || psm.GetBool(bb.Carrying) || psm.GetInt(bb.BodyCarrying) != 0 {
        return false;
      }
      if psm.GetInt(bb.Zones) == EnumInt(gamePSMZones.Safe) {
        return false;
      }
    }
    let interactions: ref<IBlackboard> = GameInstance.GetBlackboardSystem(game).Get(GetAllBlackboardDefs().UIInteractions);
    if IsDefined(interactions) {
      let hubs: DialogChoiceHubs = FromVariant<DialogChoiceHubs>(interactions.GetVariant(GetAllBlackboardDefs().UIInteractions.DialogChoiceHubs));
      if ArraySize(hubs.choiceHubs) > 0 {
        return false;
      }
    }
    return true;
  }

  public static func GadgetState(player: ref<PlayerPuppet>) -> Int32 {
    let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    if !IsDefined(psm) {
      return 0;
    }
    return psm.GetInt(GetAllBlackboardDefs().PlayerStateMachine.CombatGadget);
  }

  // Owned grenade types, one entry per record, sorted by record name so the
  // order is stable.
  public static func OwnedGrenades(player: ref<PlayerPuppet>) -> array<ItemID> {
    let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(player.GetGame());
    let items: array<wref<gameItemData>>;
    ts.GetItemList(player, items);
    let result: array<ItemID>;
    let names: array<String>;
    for itemData in items {
      if IsDefined(itemData) && Equals(itemData.GetItemType(), gamedataItemType.Gad_Grenade) && itemData.GetQuantity() > 0 {
        let name: String = TDBID.ToStringDEBUG(ItemID.GetTDBID(itemData.GetID()));
        if !ArrayContains(names, name) {
          let pos: Int32 = 0;
          while pos < ArraySize(names) && StrCmp(names[pos], name) < 0 {
            pos += 1;
          }
          ArrayInsert(names, pos, name);
          ArrayInsert(result, pos, itemData.GetID());
        }
      }
    }
    return result;
  }

  public static func PoolPoints(player: ref<PlayerPuppet>, pool: gamedataStatPoolType) -> Float {
    return GameInstance
      .GetStatPoolsSystem(player.GetGame())
      .GetStatPoolValue(Cast<StatsObjectID>(player.GetEntityID()), pool, false);
  }

  public static func PoolMax(player: ref<PlayerPuppet>, pool: gamedataStatPoolType) -> Float {
    return GameInstance
      .GetStatPoolsSystem(player.GetGame())
      .GetStatPoolMaxPointValue(Cast<StatsObjectID>(player.GetEntityID()), pool);
  }

  public static func PoolPercent(player: ref<PlayerPuppet>, pool: gamedataStatPoolType) -> Float {
    return GameInstance
      .GetStatPoolsSystem(player.GetGame())
      .GetStatPoolValue(Cast<StatsObjectID>(player.GetEntityID()), pool, true);
  }

  // v0.2.6 (issue #29): the running camo of the Optical Camo item: applied
  // effects with the tag CamoActiveOnPlayer, without the Cool perks' camo
  // (OpticalCamoSlideCoolPerk, OpticalCamoGrapple). Read only.
  public static func CamoEffects(player: ref<PlayerPuppet>) -> array<TweakDBID> {
    let out: array<TweakDBID>;
    let effects: array<ref<StatusEffect>>;
    GameInstance.GetStatusEffectSystem(player.GetGame()).GetAppliedEffects(player.GetEntityID(), effects);
    let i: Int32 = 0;
    while i < ArraySize(effects) {
      let effect: ref<StatusEffect> = effects[i];
      if IsDefined(effect) {
        let rec: ref<StatusEffect_Record> = effect.GetRecord();
        if IsDefined(rec) {
          let tags: array<CName> = rec.GameplayTags();
          if ArrayContains(tags, n"CamoActiveOnPlayer") && !ArrayContains(tags, n"OpticalCamoSlideCoolPerk")
            && !ArrayContains(tags, n"OpticalCamoGrapple") {
            ArrayPush(out, rec.GetID());
          }
        }
      }
      i += 1;
    }
    return out;
  }

  // Ends that camo the way the game removes status effects; PlayerPuppet's
  // OnStatusEffectRemoved then turns the charge's regeneration back on.
  public static func EndCamo(player: ref<PlayerPuppet>, effects: array<TweakDBID>) {
    let ses: ref<StatusEffectSystem> = GameInstance.GetStatusEffectSystem(player.GetGame());
    let i: Int32 = 0;
    while i < ArraySize(effects) {
      ses.RemoveStatusEffect(player.GetEntityID(), effects[i]);
      i += 1;
    }
  }

  // v0.2.7 (issue #36): starts the item's camo without its action (whose
  // prereq is a full pool): the status effects with CamoActiveOnPlayer that
  // the item's own actions apply at their start (UseOpticalCamo<quality> ->
  // OpticalCamoPlayerBuff<quality>). PlayerPuppet then switches the pool to
  // decay, as for a normal start. From the input listener only.
  public static func StartCamoEffect(player: ref<PlayerPuppet>, item: ItemID) -> Bool {
    let applied: Bool = false;
    let actions: array<wref<ObjectAction_Record>> = ItemActionsHelper.GetItemCustonActions(item);
    let i: Int32 = 0;
    while i < ArraySize(actions) {
      let action: wref<ObjectAction_Record> = actions[i];
      if IsDefined(action) {
        let effects: array<wref<ObjectActionEffect_Record>>;
        action.StartEffects(effects);
        let j: Int32 = 0;
        while j < ArraySize(effects) {
          let effect: wref<ObjectActionEffect_Record> = effects[j];
          let se: wref<StatusEffect_Record>;
          if IsDefined(effect) {
            se = effect.StatusEffect();
          }
          if IsDefined(se) {
            let tags: array<CName> = se.GameplayTags();
            if ArrayContains(tags, n"CamoActiveOnPlayer") && StatusEffectHelper.ApplyStatusEffect(player, se.GetID()) {
              applied = true;
            }
          }
          j += 1;
        }
      }
      i += 1;
    }
    return applied;
  }

  public static func IsSandevistanActive(player: ref<PlayerPuppet>) -> Bool {
    return StatusEffectSystem.ObjectHasStatusEffect(player, t"BaseStatusEffect.SandevistanPlayerBuff")
      || StatusEffectSystem.ObjectHasStatusEffect(player, t"BaseStatusEffect.CooldownedSandevistanPlayerBuff")
      || StatusEffectSystem.ObjectHasStatusEffect(player, t"BaseStatusEffect.NoSandevistanGlitch")
      || StatusEffectSystem.ObjectHasStatusEffect(player, t"BaseStatusEffect.NoCooldownedSandevistanGlitch");
  }
}

// What one HUD cell shows (filled by CPQuickslotState.View, drawn by the HUD).
public class CPQsView {
  public let shown: Bool;
  public let assigned: Bool;
  public let record: TweakDBID;
  // v0.2.0: the owned item the cell shows (None: not owned / not installed).
  public let item: ItemID;
  public let count: Int32;
  public let showCount: Bool;
  public let fraction: Float;
  // v0.2.7 (issue #35): opacity of the charge bar (vanilla 0.2 healing, 0.12 others).
  public let barOpacity: Float;
  public let state: Int32;
  public let key: String;
  public let keyCode: EInputKey;
  // v0.2.4: UIIcon record of the empty-cell icon (setting).
  public let emptyIcon: CName;
}

// Per-session state of the slots: the assignment (mirrors the save's quest
// facts), the item each slot resolved to, the borrowed grenade key.
public class CPQuickslotState {
  private let m_a: array<Int32>;
  private let m_b: array<Int32>;
  private let m_item: array<ItemID>;
  private let m_record: array<TweakDBID>;
  private let m_kind: array<Int32>;
  private let m_loaded: Bool;
  private let m_resolveAt: Float;
  // Grenade key (RB) lent to a grenade slot.
  private let m_rbPending: Bool;
  private let m_rbRestore: ItemID;
  private let m_rbUsed: ItemID;
  private let m_rbAt: Float;
  private let m_rbSawThrow: Bool;
  // v0.2.4: key migration done for this save (CPMigrateKeys).
  private let m_keysChecked: Bool;
  // Mod Settings rows (written from the tick only).
  private let m_statusDirty: Bool;
  private let m_resetClear: Bool;
  private let m_lastStatus: String;
  private let m_hud: wref<CPQuickslotHud>;
  // v0.2.0: last Quick Access log line key (logged once per distinct result).
  private let m_qaLogKey: String;
  // v0.2.6: when a slot key last started Optical Camo (CamoKeyAction).
  private let m_camoStarted: Bool;
  private let m_camoAt: Float;
  // v0.2.7 (issue #36): Sandevistan mode: the charge ran out, locked until
  // full (CPLogic.CamoLocked; kept for the session only).
  private let m_camoLocked: Bool;
  // v0.2.7: what the last key press did, for the debug line of Use.
  private let m_useNote: String;

  private func Ensure() {
    while ArraySize(this.m_a) < CPQuickslots.MaxSlots() {
      ArrayPush(this.m_a, 0);
      ArrayPush(this.m_b, 0);
      ArrayPush(this.m_item, ItemID.None());
      ArrayPush(this.m_record, TDBID.None());
      ArrayPush(this.m_kind, 0);
    }
  }

  public func KindAt(index: Int32) -> CPQsKind {
    this.Ensure();
    if index < 0 || index >= ArraySize(this.m_kind) {
      return CPQsKind.None;
    }
    return IntEnum<CPQsKind>(this.m_kind[index]);
  }

  public func IsAssigned(index: Int32) -> Bool {
    this.Ensure();
    return index >= 0 && index < ArraySize(this.m_b) && this.m_b[index] != 0;
  }

  public func TakeQaLog(key: String) -> Bool {
    if Equals(key, this.m_qaLogKey) {
      return false;
    }
    this.m_qaLogKey = key;
    return true;
  }

  public func SetHud(hud: ref<CPQuickslotHud>) {
    this.m_hud = hud;
  }

  public func GetHud() -> ref<CPQuickslotHud> {
    return this.m_hud;
  }

  // ------------------------------------------------------------ load / save
  public func Load(player: ref<PlayerPuppet>, s: ref<CPSettings>) {
    this.Ensure();
    let qs: ref<QuestsSystem> = GameInstance.GetQuestsSystem(player.GetGame());
    let i: Int32 = 0;
    while i < CPQuickslots.MaxSlots() {
      this.m_a[i] = qs.GetFact(CPQuickslots.FactA(i));
      this.m_b[i] = qs.GetFact(CPQuickslots.FactB(i));
      this.m_item[i] = ItemID.None();
      this.m_record[i] = TDBID.None();
      this.m_kind[i] = 0;
      i += 1;
    }
    this.m_loaded = true;
    this.m_rbPending = false;
    this.m_keysChecked = false;
    this.m_camoStarted = false;
    this.m_camoLocked = false;
    this.Resolve(player);
    this.m_statusDirty = true;
    CPDebug(s, "quickslots: loaded " + this.AssignedText(s));
  }

  private func WriteFacts(player: ref<PlayerPuppet>, index: Int32) {
    let qs: ref<QuestsSystem> = GameInstance.GetQuestsSystem(player.GetGame());
    qs.SetFact(CPQuickslots.FactA(index), this.m_a[index]);
    qs.SetFact(CPQuickslots.FactB(index), this.m_b[index]);
  }

  // Finds the owned item for every assigned slot (one pass over the
  // inventory). A slot whose item is gone keeps its record for the icon.
  public func Resolve(player: ref<PlayerPuppet>) {
    this.Ensure();
    let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(player.GetGame());
    let items: array<wref<gameItemData>>;
    ts.GetItemList(player, items);
    let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
    let found: array<Bool>;
    let retired: array<Bool>;
    let i: Int32 = 0;
    while i < CPQuickslots.MaxSlots() {
      ArrayPush(found, false);
      ArrayPush(retired, false);
      i += 1;
    }
    for itemData in items {
      if IsDefined(itemData) && itemData.GetQuantity() > 0 {
        let id: ItemID = itemData.GetID();
        if CPQuickslots.IsRetired(id) {
          let rv: Int64 = CPQuickslots.Pack(ItemID.GetTDBID(id));
          let ra: Int32 = CPLogic.IdFactA(rv);
          let rb: Int32 = CPLogic.IdFactB(rv);
          let r: Int32 = 0;
          while r < CPQuickslots.MaxSlots() {
            if this.m_b[r] != 0 && this.m_a[r] == ra && this.m_b[r] == rb {
              retired[r] = true;
            }
            r += 1;
          }
        }
        let kind: CPQsKind = CPQuickslots.KindOf(id);
        if NotEquals(kind, CPQsKind.None) {
          let v: Int64 = CPQuickslots.Pack(ItemID.GetTDBID(id));
          let a: Int32 = CPLogic.IdFactA(v);
          let b: Int32 = CPLogic.IdFactB(v);
          let k: Int32 = 0;
          while k < CPQuickslots.MaxSlots() {
            if this.m_b[k] != 0 && this.m_a[k] == a && this.m_b[k] == b {
              // Cyberware: prefer the installed one.
              let better: Bool = !found[k] || IsDefined(data) && data.IsEquipped(id) && !data.IsEquipped(this.m_item[k]);
              if better {
                found[k] = true;
                this.m_item[k] = id;
                this.m_record[k] = ItemID.GetTDBID(id);
                this.m_kind[k] = EnumInt(kind);
              }
            }
            k += 1;
          }
        }
      }
    }
    i = 0;
    while i < CPQuickslots.MaxSlots() {
      if retired[i] && !found[i] {
        // v0.2.4: Sandevistan, Berserk or cyberdeck from an older version.
        this.ClearSlot(player, i);
        CPLog("quickslots: slot " + IntToString(i + 1) + " held OS cyberware (no longer a quickslot item since 0.2.4) and was emptied");
      }
      if this.m_b[i] == 0 {
        this.m_item[i] = ItemID.None();
        this.m_record[i] = TDBID.None();
        this.m_kind[i] = 0;
      } else {
        if !found[i] {
          this.m_item[i] = ItemID.None();
        }
      }
      i += 1;
    }
  }

  // ------------------------------------------------------------ assignment (menus)
  // The item a Quick Access cell shows (v0.2.0): the slot's owned item, else
  // none (the cell then looks empty). Read only.
  public func CellItem(index: Int32) -> ItemID {
    if !this.m_loaded || index < 0 || index >= ArraySize(this.m_item) || index >= ArraySize(this.m_b) {
      return ItemID.None();
    }
    if this.m_b[index] == 0 {
      return ItemID.None();
    }
    return this.m_item[index];
  }

  // Picked in the Quick Access chooser (toggle false: picking never empties
  // the slot) or key pressed in the backpack / Cyberware screen with an item
  // under the cursor (toggle true: the same item again empties the slot).
  // Returns the text for the button hint ("" = not assignable).
  public func Assign(player: ref<PlayerPuppet>, s: ref<CPSettings>, index: Int32, item: ItemID, toggle: Bool) -> String {
    this.Ensure();
    if !this.m_loaded || index < 0 || index >= s.SlotCount() {
      return "";
    }
    let kind: CPQsKind = CPQuickslots.KindOf(item);
    let label: String = "Quickslot " + IntToString(index + 1);
    if Equals(kind, CPQsKind.None) {
      return label + ": this item cannot go into a quickslot";
    }
    let v: Int64 = CPQuickslots.Pack(ItemID.GetTDBID(item));
    let a: Int32 = CPLogic.IdFactA(v);
    let b: Int32 = CPLogic.IdFactB(v);
    if toggle && CPLogic.AssignAction(this.m_a[index], this.m_b[index], a, b) == 1 {
      this.ClearSlot(player, index);
      CPDebug(s, "quickslots: slot " + IntToString(index + 1) + " cleared");
      return label + ": empty";
    }
    let other: Int32 = CPLogic.OtherSlotWith(this.m_a, this.m_b, a, b, index);
    if other >= 0 {
      this.ClearSlot(player, other);
    }
    this.SetSlot(player, index, item, kind, a, b);
    let name: String = CPQuickslots.ItemName(ItemID.GetTDBID(item));
    CPDebug(s, "quickslots: slot " + IntToString(index + 1) + " = " + TDBID.ToStringDEBUG(ItemID.GetTDBID(item))
      + (other >= 0 ? " (moved from slot " + IntToString(other + 1) + ")" : ""));
    return label + ": " + name;
  }

  private func SetSlot(player: ref<PlayerPuppet>, index: Int32, item: ItemID, kind: CPQsKind, a: Int32, b: Int32) {
    this.m_a[index] = a;
    this.m_b[index] = b;
    this.m_item[index] = item;
    this.m_record[index] = ItemID.GetTDBID(item);
    this.m_kind[index] = EnumInt(kind);
    this.WriteFacts(player, index);
    this.m_statusDirty = true;
  }

  public func ClearSlot(player: ref<PlayerPuppet>, index: Int32) {
    this.Ensure();
    if index < 0 || index >= CPQuickslots.MaxSlots() {
      return;
    }
    this.m_a[index] = 0;
    this.m_b[index] = 0;
    this.m_item[index] = ItemID.None();
    this.m_record[index] = TDBID.None();
    this.m_kind[index] = 0;
    this.WriteFacts(player, index);
    this.m_statusDirty = true;
  }

  // Settings applied (load or a change of ours). "Clear a slot" acts only on
  // a real change; on load a value left over is just reset.
  public func OnSettingsChanged(player: ref<PlayerPuppet>, s: ref<CPSettings>, fromLoad: Bool) {
    this.Ensure();
    let clearValue: Int32 = EnumInt(s.quickslotClear);
    if clearValue != 0 {
      if !fromLoad && this.m_loaded {
        let i: Int32 = 0;
        while i < CPQuickslots.MaxSlots() {
          if CPLogic.ClearsSlot(clearValue, i) && this.IsAssigned(i) {
            this.ClearSlot(player, i);
          }
          i += 1;
        }
        CPDebug(s, "quickslots: cleared by setting (" + IntToString(clearValue) + ")");
      }
      this.m_resetClear = true;
    }
    this.m_statusDirty = true;
    let hud: ref<CPQuickslotHud> = this.m_hud;
    if IsDefined(hud) {
      hud.ApplyLayout(s);
    }
  }

  // ------------------------------------------------------------ use (keys)
  public func Use(player: ref<PlayerPuppet>, sys: ref<CyberpsychoSystem>, index: Int32, now: Float) {
    if CPQuickslots.IsControllingDevice(player) {
      return;
    }
    let s: ref<CPSettings> = sys.GetSettings();
    if !this.IsAssigned(index) {
      CPQuickslots.Message(player, s, "Quickslot " + IntToString(index + 1) + " is empty: click its cell in the inventory's Quick Access panel");
      return;
    }
    if !ItemID.IsValid(this.m_item[index]) {
      this.Resolve(player);
    }
    let item: ItemID = this.m_item[index];
    let kind: CPQsKind = this.KindAt(index);
    if Equals(kind, CPQsKind.None) || !TDBID.IsValid(this.m_record[index]) {
      // Assigned in this save, but the item was not found in this session.
      CPQuickslots.Message(player, s, "Quickslot " + IntToString(index + 1) + ": item not in the inventory");
      CPAbilities.PlayFailSound(player);
      return;
    }
    let ok: Bool = false;
    this.m_useNote = "";
    switch kind {
      case CPQsKind.Heal:
        ok = sys.GetHealing().UseItem(player, s, CPHeal.KindOfItem(ItemID.FromTDBID(this.m_record[index])), item, now);
        break;
      case CPQsKind.Grenade:
        ok = this.ThrowGrenade(player, s, index, now);
        break;
      case CPQsKind.Consumable:
        ok = this.Consume(player, sys, s, index, now);
        break;
      case CPQsKind.Ability:
        ok = this.UseAbility(player, s, index, now);
        break;
      case CPQsKind.Launcher:
        ok = this.FireLauncher(player, s);
        break;
      default:
        break;
    }
    if !ok {
      CPAbilities.PlayFailSound(player);
    }
    // v0.2.7 (issue #36 log note): one summary line per press; for Optical
    // Camo it says what the press did (an ending press never also starts).
    CPDebug(s, "quickslot " + IntToString(index + 1) + ": " + ToString(kind) + this.m_useNote
      + (ok ? "" : " (not possible now)"));
    this.RefreshHud(player, sys);
  }

  private func Consume(player: ref<PlayerPuppet>, sys: ref<CyberpsychoSystem>, s: ref<CPSettings>, index: Int32, now: Float) -> Bool {
    let item: ItemID = this.m_item[index];
    let game: GameInstance = player.GetGame();
    if !ItemID.IsValid(item) || GameInstance.GetTransactionSystem(game).GetItemQuantity(player, item) <= 0 {
      CPQuickslots.Message(player, s, "no " + CPQuickslots.ItemName(this.m_record[index]) + " left");
      return false;
    }
    if !CPQuickslots.CanUseItemNow(player) {
      return false;
    }
    // v0.2.8 (issue #59): Black Lace with the MaxDoc's hand animation when
    // the option is on and the game would allow a healing use now.
    if CPBlackLace.IsBlackLace(item) && sys.GetHealing().UseBlackLaceAnimated(player, s, item, now) {
      this.m_useNote = " (Black Lace, inhaler animation)";
      return true;
    }
    let action: wref<ObjectAction_Record> = CPQuickslots.ConsumeAction(item);
    if !IsDefined(action) {
      return false;
    }
    return ItemActionsHelper.ProcessItemAction(game, player, RPGManager.GetItemData(game, player, item), action.GetID(), true);
  }

  private func ThrowGrenade(player: ref<PlayerPuppet>, s: ref<CPSettings>, index: Int32, now: Float) -> Bool {
    let item: ItemID = this.m_item[index];
    let game: GameInstance = player.GetGame();
    if !ItemID.IsValid(item) || GameInstance.GetTransactionSystem(game).GetItemQuantity(player, item) <= 0 {
      CPQuickslots.Message(player, s, "no " + CPQuickslots.ItemName(this.m_record[index]));
      return false;
    }
    if !CPQuickslots.CanThrowNow(player) {
      return false;
    }
    let rec: ref<Grenade_Record> = TweakDBInterface.GetGrenadeRecord(ItemID.GetTDBID(item));
    if IsDefined(rec) && player.GetGrenadeCharges(rec) <= 0 {
      CPQuickslots.Message(player, s, CPQuickslots.ItemName(ItemID.GetTDBID(item)) + " recharging");
      return false;
    }
    let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
    if !IsDefined(data) {
      return false;
    }
    let previous: ItemID = data.GetItemIDFromHotkey(EHotkey.RB);
    if previous != item {
      if !this.m_rbPending {
        this.m_rbRestore = previous;
      }
      data.AssignItemToHotkey(item, EHotkey.RB);
    }
    this.m_rbUsed = item;
    this.m_rbPending = ItemID.IsValid(this.m_rbRestore) && this.m_rbRestore != item;
    this.m_rbAt = now;
    this.m_rbSawThrow = false;
    let dpad: ref<DPADActionPerformed> = new DPADActionPerformed();
    dpad.action = EHotkey.RB;
    dpad.successful = true;
    GameInstance.GetUISystem(game).QueueEvent(dpad);
    let request: ref<EquipmentSystemWeaponManipulationRequest> = new EquipmentSystemWeaponManipulationRequest();
    request.owner = player;
    request.requestType = EquipmentManipulationAction.RequestGadget;
    EquipmentSystem.GetInstance(player).QueueRequest(request);
    return true;
  }

  // Hold on a grenade slot: the next owned grenade type goes into this slot.
  public func CycleGrenade(player: ref<PlayerPuppet>, s: ref<CPSettings>, index: Int32) {
    if CPQuickslots.IsControllingDevice(player) {
      return;
    }
    let grenades: array<ItemID> = CPQuickslots.OwnedGrenades(player);
    let count: Int32 = ArraySize(grenades);
    if count == 0 {
      CPQuickslots.Message(player, s, "no grenades");
      CPAbilities.PlayFailSound(player);
      return;
    }
    let current: Int32 = -1;
    let i: Int32 = 0;
    while i < count {
      if ItemID.GetTDBID(grenades[i]) == this.m_record[index] {
        current = i;
      }
      i += 1;
    }
    let item: ItemID = grenades[CPLogic.CycleIndex(count, current, true)];
    let v: Int64 = CPQuickslots.Pack(ItemID.GetTDBID(item));
    let a: Int32 = CPLogic.IdFactA(v);
    let b: Int32 = CPLogic.IdFactB(v);
    let other: Int32 = CPLogic.OtherSlotWith(this.m_a, this.m_b, a, b, index);
    if other >= 0 && count > 1 {
      // That type is in another slot already: take the one after it.
      item = grenades[CPLogic.CycleIndex(count, CPLogic.CycleIndex(count, current, true), true)];
      v = CPQuickslots.Pack(ItemID.GetTDBID(item));
      a = CPLogic.IdFactA(v);
      b = CPLogic.IdFactB(v);
      other = CPLogic.OtherSlotWith(this.m_a, this.m_b, a, b, index);
    }
    if other >= 0 {
      this.ClearSlot(player, other);
    }
    this.SetSlot(player, index, item, CPQsKind.Grenade, a, b);
    CPQuickslots.Message(player, s, "Quickslot " + IntToString(index + 1) + ": " + CPQuickslots.ItemName(ItemID.GetTDBID(item)));
  }

  // v0.2.4: fire the installed Projectile Launcher at once (see the header).
  // Same checks as a grenade throw (left hand free, no scene, gadget key not
  // restricted) plus a charge; the grenade key is not touched.
  private func FireLauncher(player: ref<PlayerPuppet>, s: ref<CPSettings>) -> Bool {
    let launcher: ItemID = CPAbilities.FindEquipped(player, gamedataEquipmentArea.ArmsCW, n"ProjectileLauncher");
    if !ItemID.IsValid(launcher) {
      CPQuickslots.Message(player, s, "no Projectile Launcher installed");
      return false;
    }
    if player.GetProjectileLauncherCharges() <= 0 {
      CPQuickslots.Message(player, s, "Projectile Launcher recharging");
      return false;
    }
    if !CPQuickslots.CanThrowNow(player) {
      return false;
    }
    let request: ref<EquipmentSystemWeaponManipulationRequest> = new EquipmentSystemWeaponManipulationRequest();
    request.owner = player;
    request.requestType = EquipmentManipulationAction.RequestLeftHandCyberware;
    EquipmentSystem.GetInstance(player).QueueRequest(request);
    return true;
  }

  // v0.2.4: Optical Camo (active cyberware) with the item's own action.
  // v0.2.6 (issue #29): pressed again while its camo runs, it ends the camo.
  private func UseAbility(player: ref<PlayerPuppet>, s: ref<CPSettings>, index: Int32, now: Float) -> Bool {
    let item: ItemID = this.m_item[index];
    let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
    if !ItemID.IsValid(item) || !IsDefined(data) || !data.IsEquipped(item) {
      CPQuickslots.Message(player, s, CPQuickslots.ItemName(this.m_record[index]) + " is not installed");
      return false;
    }
    if !CPQuickslots.CanUseItemNow(player) {
      return false;
    }
    let camo: Bool = Equals(TweakDBInterface.GetCName(this.m_record[index] + t".cyberwareType", n"None"), n"OpticalCamo");
    // v0.2.7 (issue #36): 3 = start with the charge left (Sandevistan mode).
    let partial: Bool = false;
    if camo {
      let running: array<TweakDBID> = CPQuickslots.CamoEffects(player);
      let since: Float = this.m_camoStarted ? now - this.m_camoAt : -1.0;
      let percent: Float = CPQuickslots.PoolPercent(player, gamedataStatPoolType.OpticalCamoCharges);
      let action: Int32 = CPLogic.CamoKeyAction(ArraySize(running) > 0, since);
      if s.quickslotCamoLikeSandevistan {
        action = CPLogic.CamoSandeAction(ArraySize(running) > 0, since, percent, this.m_camoLocked);
      }
      switch action {
        case 1:
          // Ends only: no activation follows in this press.
          CPQuickslots.EndCamo(player, running);
          this.m_camoStarted = false;
          this.m_useNote = " (Optical Camo ended early, " + IntToString(ArraySize(running)) + " effect(s) removed, charge "
            + FloatToStringPrec(percent, 0) + " %, nothing started)";
          return true;
        case 2:
          this.m_useNote = " (pressed again right after the start: ignored)";
          return true;
        case 3:
          partial = true;
          break;
        case 4:
          this.m_useNote = this.m_camoLocked ? " (Optical Camo ran empty: locked until fully recharged)" : " (no charge left)";
          CPQuickslots.Message(player, s, CPQuickslots.ItemName(this.m_record[index]) + " recharging");
          return false;
        default:
          break;
      }
    }
    if !CPQuickslots.CanUseItemNow(player) {
      return false;
    }
    let ok: Bool = false;
    if !partial {
      ok = ItemActionsHelper.UseItem(player, item);
    }
    if camo && s.quickslotCamoLikeSandevistan && !ok {
      // The action needs a full pool: with charge left, the action's own
      // camo effect is applied directly (also when the pool was just short
      // of full).
      ok = CPQuickslots.StartCamoEffect(player, item);
      this.m_useNote = ok ? " (Optical Camo started with the charge left)" : " (Optical Camo effect not found)";
    } else {
      if camo && ok {
        this.m_useNote = " (Optical Camo started)";
      }
    }
    if ok && camo {
      this.m_camoStarted = true;
      this.m_camoAt = now;
    }
    return ok;
  }

  // v0.2.7 (issue #36): Sandevistan mode, from the tick: the lock follows
  // the pool (set when it runs empty, cleared when it is full); a camo still
  // running on an empty pool is ended (then locked, the only red state).
  private func TickCamo(player: ref<PlayerPuppet>, s: ref<CPSettings>) {
    if !s.quickslotCamoLikeSandevistan {
      this.m_camoLocked = false;
      return;
    }
    let percent: Float = CPQuickslots.PoolPercent(player, gamedataStatPoolType.OpticalCamoCharges);
    let was: Bool = this.m_camoLocked;
    if CPQuickslots.PoolMax(player, gamedataStatPoolType.OpticalCamoCharges) <= 0.0 {
      // No Optical Camo installed: nothing to lock.
      this.m_camoLocked = false;
      return;
    }
    let running: array<TweakDBID> = CPQuickslots.CamoEffects(player);
    if CPLogic.CamoDrainEnd(true, ArraySize(running) > 0, percent) {
      CPQuickslots.EndCamo(player, running);
      this.m_camoStarted = false;
      CPDebug(s, "quickslots: Optical Camo charge empty: camo ended (" + IntToString(ArraySize(running)) + " effect(s))");
    }
    this.m_camoLocked = CPLogic.CamoLocked(was, percent);
    if NotEquals(was, this.m_camoLocked) {
      CPDebug(s, this.m_camoLocked ? "quickslots: Optical Camo empty: locked until fully recharged"
        : "quickslots: Optical Camo fully recharged: unlocked");
    }
  }

  // ------------------------------------------------------------ tick
  public func Tick(player: ref<PlayerPuppet>, sys: ref<CyberpsychoSystem>, now: Float, inMenu: Bool) {
    if !this.m_loaded {
      return;
    }
    let s: ref<CPSettings> = sys.GetSettings();
    if this.m_rbPending {
      let gadget: Int32 = CPQuickslots.GadgetState(player);
      if gadget != 0 {
        this.m_rbSawThrow = true;
      }
      if CPLogic.RestoreDue(this.m_rbSawThrow, gadget, now, this.m_rbAt, 6.0) {
        this.RestoreGrenadeKey(player, s);
      }
    }
    if now >= this.m_resolveAt {
      this.m_resolveAt = now + 2.0;
      if this.NeedsResolve(player) {
        this.Resolve(player);
      }
    }
    this.TickCamo(player, s);
    this.RefreshHud(player, sys);
    // v0.3.1 (issue #102): both write Mod Settings (AcceptChanges), which
    // re-runs the game's key-binding pass and can cut a sprint; only while V
    // stands still. The 0.25 s tick retries.
    if !inMenu && CPQuickslots.PlayerStill(player) {
      this.MigrateKeys(player);
      this.FlushRows(s);
    }
  }

  // v0.2.4: once per save (quest fact), out of menus: stored old default keys
  // to the new defaults (CPMigrateKeys, CPLogic.MigratedKey). The fact is set
  // only when Mod Settings took the check (not busy), so the check is never
  // repeated in that save and a key the owner sets later is never touched.
  private func MigrateKeys(player: ref<PlayerPuppet>) {
    if this.m_keysChecked {
      return;
    }
    let qs: ref<QuestsSystem> = GameInstance.GetQuestsSystem(player.GetGame());
    if qs.GetFact(CPQuickslots.KeysFact()) >= 1 {
      this.m_keysChecked = true;
      return;
    }
    let moved: Int32 = CPMigrateKeys();
    if moved < 0 {
      return;
    }
    this.m_keysChecked = true;
    qs.SetFact(CPQuickslots.KeysFact(), 1);
    if moved > 0 {
      CPLog("settings: " + IntToString(moved) + " key(s) moved from the old defaults to the 0.2.4 defaults");
    }
  }

  private func RestoreGrenadeKey(player: ref<PlayerPuppet>, s: ref<CPSettings>) {
    this.m_rbPending = false;
    let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
    if !IsDefined(data) || data.GetItemIDFromHotkey(EHotkey.RB) != this.m_rbUsed {
      return;
    }
    let item: ItemID = this.m_rbRestore;
    let stillThere: Bool = Equals(RPGManager.GetItemType(item), gamedataItemType.Cyb_Launcher)
      ? data.IsEquipped(item)
      : GameInstance.GetTransactionSystem(player.GetGame()).GetItemQuantity(player, item) > 0;
    if ItemID.IsValid(item) && stillThere {
      data.AssignItemToHotkey(item, EHotkey.RB);
      CPDebug(s, "quickslot: grenade key restored");
    }
  }

  // An assigned slot without an owned item, or whose item ran out.
  private func NeedsResolve(player: ref<PlayerPuppet>) -> Bool {
    let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(player.GetGame());
    let i: Int32 = 0;
    while i < CPQuickslots.MaxSlots() {
      if this.m_b[i] != 0 && (!ItemID.IsValid(this.m_item[i]) || ts.GetItemQuantity(player, this.m_item[i]) <= 0) {
        return true;
      }
      i += 1;
    }
    return false;
  }

  // ------------------------------------------------------------ HUD
  public func RefreshHud(player: ref<PlayerPuppet>, sys: ref<CyberpsychoSystem>) {
    let hud: ref<CPQuickslotHud> = this.m_hud;
    if !IsDefined(hud) || !this.m_loaded {
      return;
    }
    let s: ref<CPSettings> = sys.GetSettings();
    let count: Int32 = s.SlotCount();
    let anyFilled: Bool = false;
    let i: Int32 = 0;
    while i < count {
      if this.IsAssigned(i) {
        anyFilled = true;
      }
      i += 1;
    }
    let controlling: Bool = CPQuickslots.IsControllingDevice(player) || hud.HostRemoteControlling();
    hud.SetRowVisible(CPLogic.RowShown(s.quickslotsEnabled, anyFilled, s.quickslotHideEmpty, player.IsReplacer(), controlling));
    i = 0;
    while i < CPQuickslots.MaxSlots() {
      hud.SetSlot(i, this.View(player, sys, i));
      i += 1;
    }
  }

  public func View(player: ref<PlayerPuppet>, sys: ref<CyberpsychoSystem>, index: Int32) -> ref<CPQsView> {
    let s: ref<CPSettings> = sys.GetSettings();
    let v: ref<CPQsView> = new CPQsView();
    v.assigned = this.IsAssigned(index);
    v.shown = CPLogic.SlotShown(index, s.SlotCount(), v.assigned, s.quickslotHideEmpty);
    v.key = CPQuickslots.KeyLabel(s, index);
    v.keyCode = s.SlotKey(index);
    v.emptyIcon = StringToName(CPLogic.EmptyIconRecord(EnumInt(s.quickslotEmptySlotIcon)));
    v.fraction = 1.0;
    v.barOpacity = CPLogic.ChargeBarOpacity(Equals(this.KindAt(index), CPQsKind.Heal));
    if !v.assigned || !v.shown {
      v.state = 0;
      return v;
    }
    v.record = this.m_record[index];
    if !TDBID.IsValid(v.record) {
      // Assigned, but the item was never found in this session (used up):
      // v0.2.6 (issue #30) the empty look.
      v.state = CPLogic.SlotState(true, false, false, false, false);
      return v;
    }
    let item: ItemID = this.m_item[index];
    let game: GameInstance = player.GetGame();
    let qty: Int32 = ItemID.IsValid(item) ? GameInstance.GetTransactionSystem(game).GetItemQuantity(player, item) : 0;
    let owned: Bool = qty > 0;
    let ready: Bool = false;
    let canAct: Bool = CPAbilities.CanAct(player);
    let active: Bool = false;
    switch this.KindAt(index) {
      case CPQsKind.Heal:
        let kind: Int32 = CPHeal.KindOfItem(ItemID.FromTDBID(v.record));
        let healItem: ItemID = CPHeal.OwnedOrBest(player, kind, item);
        owned = ItemID.IsValid(healItem);
        if owned {
          v.item = healItem;
        }
        if s.IsPerItemCharges() {
          let charges: Float = sys.GetHealing().GetCharges(kind);
          v.count = FloorF(charges + 0.001);
          v.fraction = charges >= s.HealMaxCharges(kind) - 0.001 ? 1.0 : charges - Cast<Float>(v.count);
        } else {
          let cost: Float = Cast<Float>(player.GetHealingItemUseCost());
          let points: Float = CPQuickslots.PoolPoints(player, gamedataStatPoolType.HealingItemsCharges);
          v.count = CPLogic.ChargeCount(points, cost);
          v.fraction = CPLogic.ChargeFraction(points, cost, CPQuickslots.PoolMax(player, gamedataStatPoolType.HealingItemsCharges));
        }
        v.showCount = true;
        ready = v.count >= 1;
        canAct = CPHealing.CanUseHealingNow(player);
        break;
      case CPQsKind.Grenade:
        let rec: ref<Grenade_Record> = TweakDBInterface.GetGrenadeRecord(v.record);
        v.count = IsDefined(rec) ? player.GetGrenadeCharges(rec) : qty;
        let gCost: Float = Cast<Float>(player.GetGrenadeThrowCost());
        v.fraction = CPLogic.ChargeFraction(CPQuickslots.PoolPoints(player, gamedataStatPoolType.GrenadesCharges), gCost,
          CPQuickslots.PoolMax(player, gamedataStatPoolType.GrenadesCharges));
        v.showCount = true;
        ready = v.count >= 1;
        canAct = CPQuickslots.CanThrowNow(player);
        break;
      case CPQsKind.Consumable:
        v.count = qty;
        v.showCount = true;
        ready = qty > 0;
        canAct = CPQuickslots.CanUseItemNow(player);
        break;
      case CPQsKind.Ability:
        owned = ItemID.IsValid(item) && EquipmentSystem.GetData(player).IsEquipped(item);
        ready = v.fraction >= 0.999;
        if Equals(TweakDBInterface.GetCName(v.record + t".cyberwareType", n"None"), n"OpticalCamo") {
          let camoPercent: Float = CPQuickslots.PoolPercent(player, gamedataStatPoolType.OpticalCamoCharges);
          v.fraction = ClampF(camoPercent / 100.0, 0.0, 1.0);
          active = GameInstance.GetStatsSystem(game).GetStatBoolValue(Cast<StatsObjectID>(player.GetEntityID()),
            gamedataStatType.OpticalCamoIsActive);
          // v0.2.7 (issue #36): in Sandevistan mode the cell is ready while
          // charge is left and red only after running empty (until full).
          ready = CPLogic.CamoReady(s.quickslotCamoLikeSandevistan, camoPercent, this.m_camoLocked);
        }
        ready = ready || active;
        break;
      case CPQsKind.Launcher:
        let launcher: ItemID = CPAbilities.FindEquipped(player, gamedataEquipmentArea.ArmsCW, n"ProjectileLauncher");
        owned = ItemID.IsValid(launcher);
        v.count = player.GetProjectileLauncherCharges();
        v.showCount = true;
        let lCost: Float = Cast<Float>(player.GetProjectileLauncherShootCost());
        v.fraction = CPLogic.ChargeFraction(CPQuickslots.PoolPoints(player, gamedataStatPoolType.ProjectileLauncherCharges), lCost,
          CPQuickslots.PoolMax(player, gamedataStatPoolType.ProjectileLauncherCharges));
        ready = v.count >= 1;
        canAct = CPQuickslots.CanThrowNow(player);
        let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
        active = owned && IsDefined(psm) && psm.GetInt(GetAllBlackboardDefs().PlayerStateMachine.LeftHandCyberware) != 0;
        break;
      default:
        break;
    }
    if !owned {
      // v0.2.6 (issue #30): used up (the last one eaten, thrown, injected) or
      // not installed: the cell looks empty at once (no picture, no count, no
      // red frame); the slot stays assigned and fills again with the item.
      v.showCount = false;
      v.count = 0;
      v.fraction = 1.0;
      v.item = ItemID.None();
    } else {
      if !ItemID.IsValid(v.item) {
        v.item = item;
      }
    }
    v.state = CPLogic.SlotState(true, owned, ready, canAct, active);
    return v;
  }

  // ------------------------------------------------------------ Mod Settings rows
  public func AssignedText(s: ref<CPSettings>) -> String {
    let text: String = "";
    let i: Int32 = 0;
    while i < s.SlotCount() {
      if i > 0 {
        text += "; ";
      }
      text += IntToString(i + 1) + " [" + CPQuickslots.KeyLabel(s, i) + "] ";
      if !this.IsAssigned(i) {
        text += "empty";
      } else {
        if TDBID.IsValid(this.m_record[i]) {
          text += CPQuickslots.ItemName(this.m_record[i]);
        } else {
          text += "(item not in the inventory)";
        }
      }
      i += 1;
    }
    return text;
  }

  // From the tick, outside menus: rewrites the "Assigned" row when its text
  // changed and returns "Clear a slot" to No after a clear.
  private func FlushRows(s: ref<CPSettings>) {
    let text: String = this.AssignedText(s);
    if !this.m_statusDirty && !this.m_resetClear && Equals(text, this.m_lastStatus) {
      return;
    }
    if !this.m_resetClear && Equals(text, this.m_lastStatus) && Equals(text, s.quickslotStatus) {
      this.m_statusDirty = false;
      return;
    }
    if CPWriteQuickslotRows(text, this.m_resetClear) {
      this.m_lastStatus = text;
      this.m_statusDirty = false;
      this.m_resetClear = false;
    }
  }
}
