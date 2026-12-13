// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// v0.1.9: Overclock and Berserk off the vanilla ability key (owner request).
// With Cyberware-EX several OS abilities share the ability key (E): its
// PlayerPuppet.ActivateIconicCyberware replacement uses Berserk while
// blocking, else Sandevistan, Overclock alone or on hold (its
// ExecuteCWMask replacement); the HUD shows one cell per ability
// (ChargedHotkeyItemCyberwareController, cells named Cyberdeck /
// Sandevistan / Berserk). Cyberware-EX 1.7.2 does this always; its
// CombinedAbilityMode flag (forwarded unchanged by
// CyberwareEx.Customization.reds) is read nowhere.
//
// Options "Remove Overclock / Berserk from the ability key" (off = vanilla):
// when one is on, the key press is handled here instead of by the wrapped
// method, with the same rules minus the removed ability, and the removed
// ability's HUD cell is hidden. Turning both off hands everything back to
// the wrapped method. The abilities stay usable through
// the quickslots and two own keys (Input Loader actions CyberpsychoOverclock
// and CyberpsychoBerserk, default Num 3 / Num 4).
//
// Threads: PlayerPuppet.OnAction (input) and the HUD controllers run on the
// game thread; nothing here writes settings.

module Cyberpsycho

public abstract class CPOsKey {
  public static func Filtering(s: ref<CPSettings>) -> Bool {
    return IsDefined(s) && (s.osKeyRemoveOverclock || s.osKeyRemoveBerserk);
  }

  public static func IsBlocking(state: gamePSMMeleeWeapon) -> Bool {
    return Equals(state, gamePSMMeleeWeapon.Block) || Equals(state, gamePSMMeleeWeapon.BlockAttack)
      || Equals(state, gamePSMMeleeWeapon.Deflect) || Equals(state, gamePSMMeleeWeapon.DeflectAttack);
  }

  // The ability key without the removed abilities. Same choice as
  // Cyberware-EX: one ability = that one; Berserk while blocking (or without
  // Sandevistan); Sandevistan otherwise; Overclock only when it is the only
  // one, or in focus mode (as vanilla).
  public static func Activate(player: ref<PlayerPuppet>, s: ref<CPSettings>) {
    let game: GameInstance = player.GetGame();
    let stats: ref<StatsSystem> = GameInstance.GetStatsSystem(game);
    let id: StatsObjectID = Cast<StatsObjectID>(player.GetEntityID());
    let berserk: ItemID = ItemID.None();
    if !s.osKeyRemoveBerserk {
      berserk = CPAbilities.FindEquipped(player, gamedataEquipmentArea.SystemReplacementCW, n"Berserk");
    }
    let sande: ItemID = CPAbilities.FindEquipped(player, gamedataEquipmentArea.SystemReplacementCW, n"Sandevistan");
    let hasBerserk: Bool = ItemID.IsValid(berserk);
    let hasSande: Bool = ItemID.IsValid(sande);
    let hasOverclock: Bool = !s.osKeyRemoveOverclock && stats.GetStatValue(id, gamedataStatType.HasCyberdeck) > 0.0
      && stats.GetStatBoolValue(id, gamedataStatType.CanUseOverclock);
    let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    if !IsDefined(psm) {
      return;
    }
    if psm.GetInt(GetAllBlackboardDefs().PlayerStateMachine.Vision) == 1 {
      if hasOverclock {
        QuickHackableHelper.TryToCycleOverclockedState(player);
      }
      return;
    }
    let count: Int32 = (hasBerserk ? 1 : 0) + (hasSande ? 1 : 0) + (hasOverclock ? 1 : 0);
    if count == 0 {
      CPTrace(game, "ability key: nothing left on it (Overclock " + (s.osKeyRemoveOverclock ? "removed" : "kept") + ", Berserk "
        + (s.osKeyRemoveBerserk ? "removed" : "kept") + ")");
      return;
    }
    let blocking: Bool = CPOsKey.IsBlocking(IntEnum<gamePSMMeleeWeapon>(psm.GetInt(GetAllBlackboardDefs().PlayerStateMachine.MeleeWeapon)));
    let inVehicle: Bool = psm.GetBool(GetAllBlackboardDefs().PlayerStateMachine.MountedToVehicle);
    let attempted: Bool = false;
    let activated: Bool = false;
    if hasOverclock && count == 1 {
      attempted = true;
      activated = QuickHackableHelper.TryToCycleOverclockedState(player);
    }
    if hasBerserk && (count == 1 || blocking || !hasSande) {
      if stats.GetStatBoolValue(id, gamedataStatType.HasBerserk) && !inVehicle {
        attempted = true;
        if ItemActionsHelper.UseItem(player, berserk) {
          activated = true;
        }
      }
    }
    if hasSande && (count == 1 || !blocking || !hasBerserk) {
      if stats.GetStatBoolValue(id, gamedataStatType.HasSandevistan) && TimeDilationHelper.CanUseTimeDilation(player) {
        attempted = true;
        if ItemActionsHelper.UseItem(player, sande) {
          activated = true;
        }
      }
    }
    if !attempted {
      return;
    }
    if activated {
      player.IconicCyberwareActivated();
    } else {
      CPAbilities.PlayFailSound(player);
    }
    let dpad: ref<DPADActionPerformed> = new DPADActionPerformed();
    dpad.action = EHotkey.LBRB;
    dpad.state = EUIActionState.COMPLETED;
    dpad.successful = activated;
    GameInstance.GetUISystem(game).QueueEvent(dpad);
  }

  // Holding the key: Cyberware-EX starts Overclock there; without it only the
  // faceplate in a vehicle remains (vanilla's use of the hold).
  public static func Hold(player: ref<PlayerPuppet>) {
    let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    if !IsDefined(psm) || !psm.GetBool(GetAllBlackboardDefs().PlayerStateMachine.MountedToVehicle) {
      return;
    }
    let mask: ItemID = player.GetCWMaskID();
    if !ItemID.IsValid(mask) {
      return;
    }
    let dpad: ref<DPADActionPerformed> = new DPADActionPerformed();
    dpad.action = EHotkey.RB;
    dpad.state = EUIActionState.COMPLETED;
    dpad.successful = true;
    GameInstance.GetUISystem(player.GetGame()).QueueEvent(dpad);
    ItemActionsHelper.UseItem(player, mask);
  }

  // Own keys for the two abilities.
  public static func OverclockAction() -> CName {
    return n"CyberpsychoOverclock";
  }

  public static func BerserkAction() -> CName {
    return n"CyberpsychoBerserk";
  }
}

@wrapMethod(PlayerPuppet)
private final func ActivateIconicCyberware() {
  let s: ref<CPSettings> = CPGetSettings(this.GetGame());
  if !CPOsKey.Filtering(s) {
    wrappedMethod();
    return;
  }
  CPOsKey.Activate(this, s);
}

@wrapMethod(PlayerPuppet)
private final func ExecuteCWMask() {
  let s: ref<CPSettings> = CPGetSettings(this.GetGame());
  if !IsDefined(s) || !s.osKeyRemoveOverclock {
    wrappedMethod();
    return;
  }
  CPOsKey.Hold(this);
}

// ------------------------------------------------------------ own keys
public class CPAbilityKeyListener {
  public let player: wref<PlayerPuppet>;

  protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
    if !ListenerAction.IsButtonJustPressed(action) {
      return false;
    }
    let name: CName = ListenerAction.GetName(action);
    let overclock: Bool = Equals(name, CPOsKey.OverclockAction());
    let berserk: Bool = Equals(name, CPOsKey.BerserkAction());
    let player: ref<PlayerPuppet> = this.player;
    if !(overclock || berserk) || !IsDefined(player) {
      return false;
    }
    let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(player.GetGame());
    if !IsDefined(sys) {
      return false;
    }
    let ok: Bool = false;
    if CPAbilities.CanAct(player) {
      if overclock {
        ok = CPAbilities.ToggleOverclock(player);
      } else {
        ok = CPAbilities.ActivateBerserk(player);
        if ok {
          sys.GetAuto().OnBerserkStarted(sys.Now());
        }
      }
    }
    CPDebug(sys.GetSettings(), "own key " + NameToString(name) + (ok ? ": used" : ": not possible now"));
    if !ok {
      CPAbilities.PlayFailSound(player);
    }
    return false;
  }
}

// ------------------------------------------------------------ HUD cells
// The vanilla cell of a removed ability stays hidden: every place that
// shows it again (item change, perk change, vehicle state) is followed by
// this check.
@addMethod(ChargedHotkeyItemCyberwareController)
private func CyberpsychoHideRemoved() {
  let s: ref<CPSettings> = CPGetSettings(this.GetPlayerControlledObject().GetGame());
  if !CPOsKey.Filtering(s) {
    return;
  }
  let kind: CName = this.GetItemType(this.m_currentItem.ID, n"None");
  if (s.osKeyRemoveOverclock && Equals(kind, this.c_cyberdeckKey)) || (s.osKeyRemoveBerserk && Equals(kind, this.c_berserkKey)) {
    this.GetRootWidget().SetVisible(false);
  }
}

@wrapMethod(ChargedHotkeyItemCyberwareController)
protected func UpdateCurrentItem() {
  wrappedMethod();
  this.CyberpsychoHideRemoved();
}

@wrapMethod(ChargedHotkeyItemCyberwareController)
private final func ReevaluateCyberdeckPerkVisibility() {
  wrappedMethod();
  this.CyberpsychoHideRemoved();
}

@wrapMethod(ChargedHotkeyItemCyberwareController)
protected cb func OnPlayerVehicleStateChanged(newStateValue: Int32) -> Bool {
  let result: Bool = wrappedMethod(newStateValue);
  this.CyberpsychoHideRemoved();
  return result;
}
