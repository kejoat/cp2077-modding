// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Feature 6: own quickslots (decision 6; Custom Quickslots was not used).
// Input Loader actions CyberpsychoQS1..8 (r6/input/cyberpsycho.xml, context
// Combat, which every on-foot context includes) are rebound through the Mod
// Settings key fields cyberpsychoQS<n>Key (overridableUI). What a slot does
// is its CPSlotContent:
// - healing item: CPHealing.UseKind (hotkey + the vanilla consumable request);
// - grenades: next owned grenade type into the grenade hotkey (RB) on a tap,
//   previous on a hold; throwing stays on the vanilla key;
// - Sandevistan / Berserk / Overclock: CPAbilities;
// - Projectile Launcher: puts the equipped launcher into the grenade hotkey.

module Cyberpsycho

public class CPQuickslotListener {
  public let player: wref<PlayerPuppet>;
  private let m_pressedAt: array<Float>;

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
    if !s.quickslotsEnabled {
      return false;
    }
    while ArraySize(this.m_pressedAt) <= index {
      ArrayPush(this.m_pressedAt, -1.0);
    }
    let content: CPSlotContent = s.SlotContent(index);
    let now: Float = sys.Now();
    if Equals(content, CPSlotContent.Grenades) {
      // Tap = next, hold = previous: decided on release.
      if ListenerAction.IsButtonJustPressed(action) {
        this.m_pressedAt[index] = now;
      } else {
        if ListenerAction.IsButtonJustReleased(action) && this.m_pressedAt[index] >= 0.0 {
          let forward: Bool = !CPLogic.IsHold(this.m_pressedAt[index], now, 0.4);
          this.m_pressedAt[index] = -1.0;
          CPQuickslots.CycleGrenade(player, s, forward);
        }
      }
      return false;
    }
    if ListenerAction.IsButtonJustPressed(action) {
      CPQuickslots.Use(player, sys, content, now);
    }
    return false;
  }
}

public abstract class CPQuickslots {
  public static func SlotCount() -> Int32 {
    return 8;
  }

  public static func ActionName(index: Int32) -> CName {
    switch index {
      case 0: return n"CyberpsychoQS1";
      case 1: return n"CyberpsychoQS2";
      case 2: return n"CyberpsychoQS3";
      case 3: return n"CyberpsychoQS4";
      case 4: return n"CyberpsychoQS5";
      case 5: return n"CyberpsychoQS6";
      case 6: return n"CyberpsychoQS7";
      case 7: return n"CyberpsychoQS8";
      default: return n"None";
    }
  }

  public static func IndexOfAction(name: CName) -> Int32 {
    let i: Int32 = 0;
    while i < CPQuickslots.SlotCount() {
      if Equals(CPQuickslots.ActionName(i), name) {
        return i;
      }
      i += 1;
    }
    return -1;
  }

  public static func RegisterActions(player: ref<PlayerPuppet>, listener: ref<CPQuickslotListener>) {
    let i: Int32 = 0;
    while i < CPQuickslots.SlotCount() {
      player.RegisterInputListener(listener, CPQuickslots.ActionName(i));
      i += 1;
    }
  }

  public static func UnregisterActions(player: ref<PlayerPuppet>, listener: ref<CPQuickslotListener>) {
    let i: Int32 = 0;
    while i < CPQuickslots.SlotCount() {
      player.UnregisterInputListener(listener, CPQuickslots.ActionName(i));
      i += 1;
    }
  }

  public static func Message(player: ref<PlayerPuppet>, s: ref<CPSettings>, msg: String) {
    if s.quickslotMessages {
      CPToast(player.GetGame(), msg);
    }
  }

  public static func Use(player: ref<PlayerPuppet>, sys: ref<CyberpsychoSystem>, content: CPSlotContent, now: Float) {
    let s: ref<CPSettings> = sys.GetSettings();
    let ok: Bool = true;
    switch content {
      case CPSlotContent.MaxDoc:
        sys.GetHealing().UseKind(player, s, 0, now);
        break;
      case CPSlotContent.BounceBack:
        sys.GetHealing().UseKind(player, s, 1, now);
        break;
      case CPSlotContent.BloodPump:
        sys.GetHealing().UseKind(player, s, 2, now);
        break;
      case CPSlotContent.Sandevistan:
        ok = CPAbilities.CanAct(player) && CPAbilities.ActivateSandevistan(player);
        break;
      case CPSlotContent.Berserk:
        ok = CPAbilities.CanAct(player) && CPAbilities.ActivateBerserk(player);
        if ok {
          sys.GetAuto().OnBerserkStarted(now);
        }
        break;
      case CPSlotContent.Overclock:
        ok = CPAbilities.CanAct(player) && CPAbilities.ToggleOverclock(player);
        break;
      case CPSlotContent.Launcher:
        ok = CPQuickslots.SelectLauncher(player, s);
        break;
      default:
        break;
    }
    if !ok {
      CPAbilities.PlayFailSound(player);
    }
    CPDebug(s, "quickslot: " + ToString(content) + (ok ? "" : " (not possible now)"));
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
          // insertion sort by name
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

  public static func CycleGrenade(player: ref<PlayerPuppet>, s: ref<CPSettings>, forward: Bool) {
    if !CPAbilities.CanAct(player) {
      return;
    }
    let grenades: array<ItemID> = CPQuickslots.OwnedGrenades(player);
    let count: Int32 = ArraySize(grenades);
    if count == 0 {
      CPQuickslots.Message(player, s, "no grenades");
      CPAbilities.PlayFailSound(player);
      return;
    }
    let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
    let current: ItemID = data.GetItemIDFromHotkey(EHotkey.RB);
    let currentIndex: Int32 = -1;
    let i: Int32 = 0;
    while i < count {
      if ItemID.GetTDBID(grenades[i]) == ItemID.GetTDBID(current) {
        currentIndex = i;
      }
      i += 1;
    }
    let next: Int32 = CPLogic.CycleIndex(count, currentIndex, forward);
    let item: ItemID = grenades[next];
    if item != current {
      data.AssignItemToHotkey(item, EHotkey.RB);
    }
    CPQuickslots.Message(player, s, GetLocalizedTextByKey(RPGManager.GetItemRecord(item).DisplayName())
      + " (" + IntToString(next + 1) + "/" + IntToString(count) + ")");
  }

  public static func SelectLauncher(player: ref<PlayerPuppet>, s: ref<CPSettings>) -> Bool {
    let launcher: ItemID = CPAbilities.FindEquipped(player, gamedataEquipmentArea.ArmsCW, n"ProjectileLauncher");
    if !ItemID.IsValid(launcher) {
      CPQuickslots.Message(player, s, "no Projectile Launcher installed");
      return false;
    }
    let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
    if data.GetItemIDFromHotkey(EHotkey.RB) != launcher {
      data.AssignItemToHotkey(launcher, EHotkey.RB);
    }
    CPQuickslots.Message(player, s, "Projectile Launcher on the grenade key");
    return true;
  }
}
