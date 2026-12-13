// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// v0.2.2: switching between several melee arms (issue #17, owner report:
// with two or more arm slots and e.g. Gorilla Arms + Mantis Blades there was
// no way to switch; the arm key 4 always drew the Gorilla Arms).
//
// How the game picks the arm (2.51):
// - Key 4 = input action WeaponSlot4 -> upper-body state machine
//   (ProcessWeaponSlotInput, only in states where weapon switching is
//   allowed) -> EquipmentSystemWeaponManipulationRequest RequestWeaponSlot4
//   -> EquipmentSystemPlayerData.GetWeaponSlotItem(WeaponSlot.MeleeSlot):
//   wanted = GetMeleewareOrFistsItemID() = GetActiveMeleeWare() (the FIRST
//   ArmsCW slot whose item has category Weapon) or the fists; if wanted is
//   already in the right hand (AttachmentSlots.WeaponRight) the key holsters.
// - Mantis Blades, Gorilla Arms and Monowire are category Weapon (tags
//   MeleeWeapon + Meleeware); the Projectile Launcher is category Cyberware
//   (tag ProjectileLauncher) and is driven from the grenade key (RB hotkey,
//   GetActiveCyberware). So a launcher never counts here.
// - Cyberware-EX 1.7.2 lets ArmsCW have up to 4 slots but does not change the
//   pick: GetActiveMeleeWare stays vanilla (its radial wheel replacement uses
//   it), and its UpdateArmSlot replacement takes the first non-launcher arm
//   for the holstered-arm look. Launcher + melee arm work side by side
//   because the launcher lives on RB and its UpdateQuickWheel wrap keeps it
//   there.
// - Drawing an item: the weapon wheel queues DrawItemRequest {itemID} ->
//   DrawItem -> for ArmsCW: activeIndex, SetSlotActiveItem(Right) (if
//   CheckWeaponAgainstGameplayRestrictions), SetLastUsedItem (persistent
//   lastUsedMelee for MeleeWeapon items) and RequestSlotActiveWeapon -> the
//   state machine's own equip.
//
// What the mod does (nothing is stored by the mod; off = vanilla):
// 1. GetActiveMeleeWare returns the arm drawn last (vanilla's own persistent
//    lastUsedMelee, written by the game on every draw) when it is still an
//    equipped melee arm, else the vanilla first one. So key 4, Berserk's
//    melee draw, the weapon wheel and scrolling use the last arm.
// 2. GetWeaponSlotItem(MeleeSlot), "Cycle arms with the arm key": while a
//    melee arm is in the right hand and 2+ are equipped, it returns the next
//    usable arm instead of holstering. The request is the vanilla key-4
//    request, so the state machine's own gating and queueing apply.
// 3. Own key "Next arm" (Input Loader action CyberpsychoNextArm, Mod Settings
//    keybind, default Num 5): queues the same DrawItemRequest the weapon
//    wheel sends, when the state machine is idle enough (no attack, reload,
//    switch, gadget, healing, launcher, takedown); otherwise it waits up to
//    2 s, then gives up.
//
// Threads: the two equipment-data hooks may run wherever the equipment system
// runs; they only read and change their return value. A key-4 switch posts a
// new Handoff callback (next frame) for the name message. The own key runs in
// the input listener (game thread); its pending draw is kept in CPArmState and
// retried from the tick.

module Cyberpsycho

public abstract class CPArms {
  public static func NextArmAction() -> CName {
    return n"CyberpsychoNextArm";
  }

  public static func PendingTimeout() -> Float {
    return 2.0;
  }

  // Same test as vanilla GetActiveMeleeWare: an arm item of category Weapon.
  public static func IsMeleeArmItem(item: ItemID) -> Bool {
    if !ItemID.IsValid(item) {
      return false;
    }
    let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(item));
    if !IsDefined(rec) || !IsDefined(rec.ItemCategory()) {
      return false;
    }
    return Equals(rec.ItemCategory().Type(), gamedataItemCategory.Weapon);
  }

  // Melee arms in the ArmsCW slots, in slot order.
  public static func MeleeArms(data: ref<EquipmentSystemPlayerData>, out arms: array<ItemID>) {
    ArrayClear(arms);
    if !IsDefined(data) {
      return;
    }
    let n: Int32 = data.GetNumberOfSlots(gamedataEquipmentArea.ArmsCW, true);
    let i: Int32 = 0;
    while i < n {
      let item: ItemID = data.GetItemInEquipSlot(gamedataEquipmentArea.ArmsCW, i);
      if CPArms.IsMeleeArmItem(item) && !ArrayContains(arms, item) {
        ArrayPush(arms, item);
      }
      i += 1;
    }
  }

  public static func IndexOf(arms: array<ItemID>, item: ItemID) -> Int32 {
    if !ItemID.IsValid(item) {
      return -1;
    }
    let i: Int32 = 0;
    while i < ArraySize(arms) {
      if arms[i] == item {
        return i;
      }
      i += 1;
    }
    return -1;
  }

  public static func ItemInRightHand(owner: ref<GameObject>) -> ItemID {
    if !IsDefined(owner) {
      return ItemID.None();
    }
    let obj: ref<ItemObject> = GameInstance.GetTransactionSystem(owner.GetGame()).GetItemInSlot(owner, t"AttachmentSlots.WeaponRight");
    if !IsDefined(obj) {
      return ItemID.None();
    }
    return obj.GetItemID();
  }

  public static func Settings(owner: ref<GameObject>) -> ref<CPSettings> {
    if !IsDefined(owner) || !owner.IsPlayer() {
      return null;
    }
    let s: ref<CPSettings> = CPGetSettings(owner.GetGame());
    if !IsDefined(s) || !s.armSwitching {
      return null;
    }
    return s;
  }

  // Read-only (GetActiveMeleeWare hook).
  public static func Enabled(owner: ref<GameObject>) -> Bool {
    return IsDefined(CPArms.Settings(owner));
  }

  // Vanilla ignores a weapon key while the left hand uses a healing item or
  // a gadget (GetItemIDfromEquipmentManipulationAction).
  public static func LeftHandBusy(data: ref<EquipmentSystemPlayerData>) -> Bool {
    let left: ItemID = data.GetSlotActiveItem(EquipmentManipulationRequestSlot.Left);
    if !ItemID.IsValid(left) {
      return false;
    }
    let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(left));
    return IsDefined(rec as ConsumableItem_Record) || IsDefined(rec as Gadget_Record);
  }

  // First usable arm from start on, never the one at skip.
  public static func NextUsable(data: ref<EquipmentSystemPlayerData>, arms: array<ItemID>, start: Int32, skip: Int32) -> ItemID {
    let count: Int32 = ArraySize(arms);
    let k: Int32 = 0;
    while k < count {
      let i: Int32 = CPLogic.ArmCandidate(count, start, k);
      if i >= 0 && i != skip && data.CheckWeaponAgainstGameplayRestrictions(arms[i], true) {
        return arms[i];
      }
      k += 1;
    }
    return ItemID.None();
  }

  // Read-only (GetWeaponSlotItem hook): the arm key's next arm, or None for
  // the vanilla behaviour.
  public static func CycleTarget(data: ref<EquipmentSystemPlayerData>) -> ItemID {
    if !IsDefined(data) {
      return ItemID.None();
    }
    let owner: ref<GameObject> = data.GetOwner();
    let s: ref<CPSettings> = CPArms.Settings(owner);
    if !IsDefined(s) || !s.armCycleOnKey || CPArms.LeftHandBusy(data) {
      return ItemID.None();
    }
    let arms: array<ItemID>;
    CPArms.MeleeArms(data, arms);
    let count: Int32 = ArraySize(arms);
    let inHand: Int32 = CPArms.IndexOf(arms, CPArms.ItemInRightHand(owner));
    if !CPLogic.ArmCycleApplies(count, inHand) {
      return ItemID.None();
    }
    return CPArms.NextUsable(data, arms, CPLogic.ArmCandidate(count, inHand, 1), inHand);
  }

  // Hook side: the name message is shown next frame (Handoff).
  public static func PostSwitched(owner: ref<GameObject>, item: ItemID) {
    if !IsDefined(owner) {
      return;
    }
    CPHandArm(owner.GetGame(), owner, item);
  }

  public static func ArmName(item: ItemID) -> String {
    let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(item));
    if !IsDefined(rec) {
      return "";
    }
    return GetLocalizedTextByKey(rec.DisplayName());
  }

  public static func Announce(player: ref<PlayerPuppet>, s: ref<CPSettings>, item: ItemID) {
    if !IsDefined(s) || !s.armShowName {
      return;
    }
    let name: String = CPArms.ArmName(item);
    if StrLen(name) > 0 {
      CPToastPlain(player.GetGame(), name, 1.5);
    }
  }

  // The weapon wheel's own refusals (RadialWheelController.DrawItem).
  public static func Refused(player: ref<PlayerPuppet>, item: ItemID) -> Bool {
    if StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"NoCombat")
      || StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"FirearmsNoSwitch")
      || StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"ShootingRangeCompetition")
      || StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"Fists")
      || StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"FirearmsNoUnequipNoSwitch") {
      return true;
    }
    if StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"NoArmsCW") {
      let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(item));
      return !IsDefined(rec) || !IsDefined(rec.ItemType()) || NotEquals(rec.ItemType().Type(), gamedataItemType.Cyb_StrongArms);
    }
    return false;
  }

  // 0 now, 1 wait (busy), 2 not here (vehicle, scene, swimming, carrying).
  public static func SwitchState(player: ref<PlayerPuppet>) -> Int32 {
    let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    if !IsDefined(psm) {
      return 2;
    }
    let d: ref<PlayerStateMachineDef> = GetAllBlackboardDefs().PlayerStateMachine;
    return CPLogic.ArmSwitchState(psm.GetInt(d.UpperBody), psm.GetInt(d.MeleeWeapon), psm.GetInt(d.HighLevel),
      psm.GetBool(d.MountedToVehicle), psm.GetInt(d.CombatGadget), psm.GetInt(d.Consumable),
      psm.GetInt(d.LeftHandCyberware), psm.GetInt(d.Takedown), psm.GetBool(d.Carrying));
  }

  // The weapon wheel's draw request (RadialWheelController.DrawItem).
  public static func Draw(player: ref<PlayerPuppet>, item: ItemID) -> Bool {
    let eqs: ref<EquipmentSystem> = GameInstance.GetScriptableSystemsContainer(player.GetGame()).Get(n"EquipmentSystem") as EquipmentSystem;
    if !IsDefined(eqs) {
      return false;
    }
    let draw: ref<DrawItemRequest> = new DrawItemRequest();
    draw.owner = player;
    draw.itemID = item;
    eqs.QueueRequest(draw);
    return true;
  }
}

// Own-key state (input listener + tick, game thread). Not saved.
public class CPArmState {
  private let m_pending: ItemID;
  private let m_pendingAt: Float;

  public func HasPending() -> Bool {
    return ItemID.IsValid(this.m_pending);
  }

  // Next-arm key press.
  public func OnNextArmKey(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float) {
    if !IsDefined(s) || !s.armSwitching {
      return;
    }
    let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
    if !IsDefined(data) {
      return;
    }
    let arms: array<ItemID>;
    CPArms.MeleeArms(data, arms);
    let count: Int32 = ArraySize(arms);
    let inHand: Int32 = CPArms.IndexOf(arms, CPArms.ItemInRightHand(player));
    let selected: Int32 = CPArms.IndexOf(arms, data.GetActiveMeleeWare());
    let start: Int32 = CPLogic.ArmKeyStart(count, inHand, selected);
    if start < 0 {
      CPDebug(s, "next arm key: " + IntToString(count) + " melee arm(s), nothing to switch to");
      if s.armShowName {
        CPToastPlain(player.GetGame(), count == 0 ? "No melee arm installed" : "No other melee arm installed", 1.5);
      }
      CPAbilities.PlayFailSound(player);
      return;
    }
    let target: ItemID = CPArms.NextUsable(data, arms, start, inHand);
    if !ItemID.IsValid(target) || CPArms.Refused(player, target) {
      CPDebug(s, "next arm key: no usable arm now (restriction)");
      CPAbilities.PlayFailSound(player);
      return;
    }
    this.m_pending = target;
    this.m_pendingAt = now;
    this.TryDraw(player, s, now);
  }

  // Tick: retry a waiting draw.
  public func Tick(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float, inMenu: Bool) {
    if !this.HasPending() || inMenu {
      return;
    }
    this.TryDraw(player, s, now);
  }

  private func TryDraw(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float) {
    let item: ItemID = this.m_pending;
    if !IsDefined(s) || !s.armSwitching || !IsDefined(player) {
      this.m_pending = ItemID.None();
      return;
    }
    let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
    if !IsDefined(data) || !data.IsEquipped(item, gamedataEquipmentArea.ArmsCW) || CPArms.ItemInRightHand(player) == item {
      this.m_pending = ItemID.None();
      return;
    }
    let state: Int32 = CPArms.SwitchState(player);
    if state == 0 {
      this.m_pending = ItemID.None();
      if CPArms.Draw(player, item) {
        CPDebug(s, "next arm key: drawing " + CPArms.ArmName(item));
        CPArms.Announce(player, s, item);
      }
      return;
    }
    if state == 2 || CPLogic.ArmPendingExpired(now, this.m_pendingAt, CPArms.PendingTimeout()) {
      this.m_pending = ItemID.None();
      CPDebug(s, "next arm key: not possible now (state " + IntToString(state) + ")");
      CPAbilities.PlayFailSound(player);
    }
  }

  // Handoff callback (next frame after a key-4 switch).
  public func OnSwitched(player: ref<PlayerPuppet>, s: ref<CPSettings>, item: ItemID) {
    if !IsDefined(s) || !s.armSwitching {
      return;
    }
    CPDebug(s, "arm key: next arm " + CPArms.ArmName(item));
    CPArms.Announce(player, s, item);
  }
}

// ------------------------------------------------------------ hooks
// 1. The remembered arm (read-only).
@wrapMethod(EquipmentSystemPlayerData)
public const final func GetActiveMeleeWare() -> ItemID {
  let first: ItemID = wrappedMethod();
  if !ItemID.IsValid(first) {
    return first;
  }
  let last: ItemID = this.m_lastUsedStruct.lastUsedMelee;
  if !ItemID.IsValid(last) || last == first {
    return first;
  }
  if CPArms.IsMeleeArmItem(last) && this.IsEquipped(last, gamedataEquipmentArea.ArmsCW) {
    let owner: wref<ScriptedPuppet> = this.m_owner;
    if CPArms.Enabled(owner) {
      return last;
    }
  }
  return first;
}

// 2. Key 4 while an arm is drawn: the next arm instead of holstering
// (read-only; the message is handed to the next frame).
@wrapMethod(EquipmentSystemPlayerData)
public final func GetWeaponSlotItem(weaponSlot: WeaponSlot, out unequip: Bool) -> ItemID {
  if Equals(weaponSlot, WeaponSlot.MeleeSlot) {
    let next: ItemID = CPArms.CycleTarget(this);
    if ItemID.IsValid(next) {
      unequip = false;
      CPArms.PostSwitched(this.m_owner, next);
      return next;
    }
  }
  return wrappedMethod(weaponSlot, unequip);
}

// ------------------------------------------------------------ own key
public class CPArmKeyListener {
  public let player: wref<PlayerPuppet>;

  protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
    if !ListenerAction.IsButtonJustPressed(action) || !Equals(ListenerAction.GetName(action), CPArms.NextArmAction()) {
      return false;
    }
    let player: ref<PlayerPuppet> = this.player;
    if !IsDefined(player) {
      return false;
    }
    let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(player.GetGame());
    if !IsDefined(sys) || sys.InMenu() {
      return false;
    }
    sys.GetArms().OnNextArmKey(player, sys.GetSettings(), sys.Now());
    return false;
  }
}
