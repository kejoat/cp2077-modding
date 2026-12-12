// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Manual Focus (decision 5): with Focus auto-start off, a hotkey starts Focus
// while aiming. The key is an Input Loader action (r6/input/netwatch-bypass.xml,
// context Aiming) rebound through Mod Settings (NWBSettings.nwbFocusKey).
// Starting it repeats what AimingStateEvents.OnEnter does in 2.51 when the
// stamina check passes; ending it is left to vanilla (the aim exit removes the
// status effect and the slow motion).

module NetwatchBypass

public class NWBFocusListener {
  public let player: wref<PlayerPuppet>;

  protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
    if ListenerAction.IsAction(action, n"NWBFocusManual") && ListenerAction.IsButtonJustPressed(action) {
      NWBTryManualFocus(this.player);
    }
    return false;
  }
}

public func NWBTryManualFocus(player: ref<PlayerPuppet>) {
  if !IsDefined(player) {
    return;
  }
  let game: GameInstance = player.GetGame();
  let s: ref<NWBSettings> = NWBGetSettings(game);
  if !IsDefined(s) || !Equals(s.perkFocusAuto, NWBPerkOption.Fix) {
    return;
  }
  let pds: ref<PlayerDevelopmentSystem> = PlayerDevelopmentSystem.GetInstance(player);
  if !IsDefined(pds) || pds.IsNewPerkBought(player, gamedataNewPerkType.Cool_Left_Milestone_2) != 2 {
    NWBDebug(s, "Focus hotkey: Focus perk level 2 not bought");
    return;
  }
  if StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"FocusedCoolPerkSE") {
    return;
  }
  let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
  if !IsDefined(psm) || psm.GetInt(GetAllBlackboardDefs().PlayerStateMachine.UpperBody) != EnumInt(gamePSMUpperBodyStates.Aim) {
    return;
  }
  // The vanilla threshold (the live flat is raised to switch auto-start off).
  let stamina: Float = GameInstance
    .GetStatPoolsSystem(game)
    .GetStatPoolValue(Cast<StatsObjectID>(player.GetEntityID()), gamedataStatPoolType.Stamina);
  if stamina <= 90.0 {
    NWBDebug(s, "Focus hotkey: stamina too low");
    return;
  }
  let weapon: ref<WeaponObject> = GameObject.GetActiveWeapon(player);
  if !IsDefined(weapon) {
    return;
  }
  let weaponType: gamedataItemType = RPGManager.GetItemRecord(weapon.GetItemID()).ItemType().Type();
  if !Equals(weaponType, gamedataItemType.Wea_Handgun) && !Equals(weaponType, gamedataItemType.Wea_Revolver)
    && !Equals(weaponType, gamedataItemType.Wea_SniperRifle) && !Equals(weaponType, gamedataItemType.Wea_PrecisionRifle) {
    return;
  }

  StatusEffectHelper.ApplyStatusEffect(player, t"BaseStatusEffect.FocusedCoolPerkSE");
  let focusEventUI: ref<FocusPerkTriggerd> = new FocusPerkTriggerd();
  focusEventUI.isActive = true;
  player.QueueEvent(focusEventUI);
  if psm.GetInt(GetAllBlackboardDefs().PlayerStateMachine.Combat) != 3 {
    GameObjectEffectHelper.StopEffectEvent(player, n"stealth_mode");
    GameObjectEffectHelper.StartEffectEvent(player, n"cool_perk_focused_state_fullscreen", false, null, true);
  }
  GameObject.PlaySoundEvent(player, n"time_dilation_focused_enter");
  if pds.IsNewPerkBought(player, gamedataNewPerkType.Cool_Inbetween_Left_2) == 1 {
    let strength: Float = TweakDBInterface.GetFloat(t"NewPerks.Cool_Inbetween_Left_2.timeDilationStrength", 0.15);
    GameInstance
      .GetTimeSystem(game)
      .SetTimeDilation(n"focusedStatePerkDilation", 1.0 - strength, 12.0, n"MeleeHitEaseIn", n"MeleeHitEaseOut");
  }
  NWBDebug(s, "Focus started by hotkey");
}
