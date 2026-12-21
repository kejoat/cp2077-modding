// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// OS abilities (Sandevistan, Berserk, Overclock) for the quickslot keys and
// the automatic triggers. With Cyberware-EX several OS items can be installed
// at once; these helpers find the item by its cyberwareType in any OS slot
// and use the same calls as vanilla PlayerPuppet.ActivateIconicCyberware
// (2.51): ItemActionsHelper.UseItem for Berserk and Sandevistan,
// QuickHackableHelper.TryToCycleOverclockedState for Overclock.

module Cyberpsycho

public abstract class CPAbilities {
  // The first equipped item with the given cyberwareType in an area.
  public static func FindEquipped(player: ref<PlayerPuppet>, area: gamedataEquipmentArea, cyberwareType: CName) -> ItemID {
    let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
    if !IsDefined(data) {
      return ItemID.None();
    }
    // Orphan slots (left by a removed slot mod) are skipped: their items are
    // not active, using them would fail.
    let count: Int32 = CPSlots.UsableCount(data, area);
    let i: Int32 = 0;
    while i < count {
      let item: ItemID = data.GetItemInEquipSlot(area, i);
      if ItemID.IsValid(item)
        && Equals(TweakDBInterface.GetCName(ItemID.GetTDBID(item) + t".cyberwareType", n"None"), cyberwareType) {
        return item;
      }
      i += 1;
    }
    return ItemID.None();
  }

  public static func HealthPercent(player: ref<PlayerPuppet>) -> Float {
    return GameInstance
      .GetStatPoolsSystem(player.GetGame())
      .GetStatPoolValue(Cast<StatsObjectID>(player.GetEntityID()), gamedataStatPoolType.Health, true);
  }

  public static func RamPercent(player: ref<PlayerPuppet>) -> Float {
    return GameInstance
      .GetStatPoolsSystem(player.GetGame())
      .GetStatPoolValue(Cast<StatsObjectID>(player.GetEntityID()), gamedataStatPoolType.Memory, true);
  }

  public static func IsBerserkActive(player: ref<PlayerPuppet>) -> Bool {
    return StatusEffectSystem.ObjectHasStatusEffect(player, t"BaseStatusEffect.BerserkPlayerBuff")
      || StatusEffectSystem.ObjectHasStatusEffect(player, t"BaseStatusEffect.AdvancedBerserkPlayerBuff");
  }

  public static func IsBerserkCharged(player: ref<PlayerPuppet>) -> Bool {
    return GameInstance
      .GetStatPoolsSystem(player.GetGame())
      .HasStatPoolValueReachedMax(Cast<StatsObjectID>(player.GetEntityID()), gamedataStatPoolType.BerserkCharge);
  }

  public static func IsOverclockReady(player: ref<PlayerPuppet>) -> Bool {
    return QuickHackableHelper.CanActivateOverclockedState(player)
      && GameInstance
        .GetStatPoolsSystem(player.GetGame())
        .HasStatPoolValueReachedMax(Cast<StatsObjectID>(player.GetEntityID()), gamedataStatPoolType.CyberdeckOverclock);
  }

  // Common guards for anything this mod triggers on its own or by key: alive,
  // on foot, not in a scene, not Johnny, no hotkey restriction from quests.
  public static func CanAct(player: ref<PlayerPuppet>) -> Bool {
    if !IsDefined(player) || player.IsDead() || player.IsReplacer() {
      return false;
    }
    let game: GameInstance = player.GetGame();
    if VehicleComponent.IsMountedToVehicle(game, player) {
      return false;
    }
    let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    if IsDefined(psm) {
      let tier: Int32 = psm.GetInt(GetAllBlackboardDefs().PlayerStateMachine.HighLevel);
      if tier >= 3 && tier <= 5 {
        return false;
      }
    }
    return !PlayerGameplayRestrictions.IsHotkeyRestricted(game, EHotkey.LBRB);
  }

  public static func ActivateBerserk(player: ref<PlayerPuppet>) -> Bool {
    if CPQuickslots.IsControllingDevice(player) {
      return false;
    }
    let item: ItemID = CPAbilities.FindEquipped(player, gamedataEquipmentArea.SystemReplacementCW, n"Berserk");
    if !ItemID.IsValid(item) || CPAbilities.IsBerserkActive(player) || !CPAbilities.IsBerserkCharged(player) {
      return false;
    }
    let activated: Bool = ItemActionsHelper.UseItem(player, item);
    if activated {
      player.IconicCyberwareActivated();
    }
    return activated;
  }

  public static func ActivateSandevistan(player: ref<PlayerPuppet>) -> Bool {
    if CPQuickslots.IsControllingDevice(player) {
      return false;
    }
    let item: ItemID = CPAbilities.FindEquipped(player, gamedataEquipmentArea.SystemReplacementCW, n"Sandevistan");
    if !ItemID.IsValid(item) || !TimeDilationHelper.CanUseTimeDilation(player) {
      return false;
    }
    return ItemActionsHelper.UseItem(player, item);
  }

  // Starts Overclock only when it is off and ready (the vanilla call toggles).
  public static func StartOverclock(player: ref<PlayerPuppet>) -> Bool {
    if QuickHackableHelper.IsOverclockedStateActive(player) || !CPAbilities.IsOverclockReady(player) {
      return false;
    }
    CPTrace(player.GetGame(), "Overclock start: TryToCycleOverclockedState, player " + EntityID.ToDebugString(player.GetEntityID()));
    let activated: Bool = QuickHackableHelper.TryToCycleOverclockedState(player);
    if activated {
      player.IconicCyberwareActivated();
    }
    return activated;
  }

  public static func StopOverclock(player: ref<PlayerPuppet>) -> Bool {
    if !QuickHackableHelper.IsOverclockedStateActive(player) {
      return false;
    }
    CPTrace(player.GetGame(), "Overclock stop: TryToCycleOverclockedState, player " + EntityID.ToDebugString(player.GetEntityID()));
    QuickHackableHelper.TryToCycleOverclockedState(player);
    return true;
  }

  // Quickslot key: the same toggle as the vanilla OS key in focus mode.
  public static func ToggleOverclock(player: ref<PlayerPuppet>) -> Bool {
    if QuickHackableHelper.IsOverclockedStateActive(player) {
      return CPAbilities.StopOverclock(player);
    }
    return CPAbilities.StartOverclock(player);
  }

  public static func PlayFailSound(player: ref<PlayerPuppet>) {
    let audioEvent: ref<SoundPlayEvent> = new SoundPlayEvent();
    audioEvent.soundName = n"ui_grenade_empty";
    player.QueueEvent(audioEvent);
  }
}
