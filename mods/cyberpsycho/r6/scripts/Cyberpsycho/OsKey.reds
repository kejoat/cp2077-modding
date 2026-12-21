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
// v0.2.4 (owner): the own keys are unassigned by default (Mod Settings key
// fields default to none; a stored Num 3 / Num 4 is cleared once per save,
// CPMigrateKeys). A removed ability's HUD cell shows only while its own key
// is set (CPLogic.AbilityCellShown), with that key as the cell's key label;
// without a key it stays hidden. Overclock and Berserk are no longer
// quickslot items. Order on the HUD: Sandevistan (E), then the shown
// Overclock and Berserk cells (QuickslotHud.SetSandeFirst).
//
// v0.2.7 (issue #38, owner: both cells still showed E): the own key went to
// the cell's first input display, the gamepad hold indicator, which is
// hidden on keyboard and mouse; the visible label is the display of the
// widget "E" (CPOsKey.KeyboardKeyDisplay). Back on the ability key (option
// off), the label is bound to the game's action IconicCyberware again. An
// own key that the game's default bindings also use (T phone, Z pocket
// radio, ...) gets a warning in the log (CPOsKey.KeyClash).
//
// v0.2.8 (issue #38, owner: still E under both cells with 0.2.7): the "E"
// display is bound to the game's action IconicCyberware in the file
// (inputActionName). An inkInputDisplayController bound to an action shows
// that action's key and ignores SetInputKey: the mod's own key icons work
// with SetInputKey only because their display (buttonhints.inkwidget,
// ButtonHintListItem) has no action. Now the display is bound to the own
// Input Loader action instead (CyberpsychoOverclock / CyberpsychoBerserk),
// the same way the game binds every HUD key label: the game itself then
// draws the key that action is bound to (the Mod Settings key, through the
// mapping's overridableUI), in the game's style, and keeps it after its own
// HUD updates and input-device switches.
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
    let controlling: Bool = CPQuickslots.IsControllingDevice(player);
    let berserk: ItemID = ItemID.None();
    if !s.osKeyRemoveBerserk && !controlling {
      berserk = CPAbilities.FindEquipped(player, gamedataEquipmentArea.SystemReplacementCW, n"Berserk");
    }
    let sande: ItemID = controlling ? ItemID.None() : CPAbilities.FindEquipped(player, gamedataEquipmentArea.SystemReplacementCW, n"Sandevistan");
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

  // v0.2.4: the first inkInputDisplayController below a vanilla HUD cell (the
  // key under its frame, dpad_hint.inkwidget inputDisplayController);
  // depth-limited.
  public static func FindKeyDisplay(w: wref<inkWidget>, depth: Int32) -> wref<inkInputDisplayController> {
    if !IsDefined(w) || depth > 5 {
      return null;
    }
    let ctrl: wref<inkInputDisplayController> = w.GetController() as inkInputDisplayController;
    if IsDefined(ctrl) {
      return ctrl;
    }
    let box: wref<inkCompoundWidget> = w as inkCompoundWidget;
    if !IsDefined(box) {
      return null;
    }
    let i: Int32 = 0;
    while i < box.GetNumChildren() {
      let found: wref<inkInputDisplayController> = CPOsKey.FindKeyDisplay(box.GetWidgetByIndex(i), depth + 1);
      if IsDefined(found) {
        return found;
      }
      i += 1;
    }
    return null;
  }

  // v0.2.7 (issue #38): the key label the player sees on keyboard and mouse.
  // The vanilla cyberware cell (dpad_hint.inkwidget, library item cyberware)
  // has four inkInputDisplayControllers under buttonHints: LbRbHoldIndicators
  // (two, action IconicCyberware) and LbRb (LB + RB) for the gamepad, and the
  // widget "E" (action IconicCyberware) for keyboard and mouse. Two
  // inkInputActionValidityControllers on buttonHints show one group or the
  // other (action LeftShoulder valid or not). 0.2.4 to 0.2.6 set the own key
  // on the first display found (FindKeyDisplay), the hidden gamepad hold
  // indicator, so "E" stayed. Now the display of the widget named "E";
  // without it (other layout) the first one as before.
  public static func KeyboardKeyDisplay(root: wref<inkWidget>) -> wref<inkInputDisplayController> {
    let named: wref<inkWidget> = CPOsKey.FindNamed(root, n"E", 0);
    if IsDefined(named) {
      let ctrl: wref<inkInputDisplayController> = named.GetController() as inkInputDisplayController;
      if IsDefined(ctrl) {
        return ctrl;
      }
    }
    return CPOsKey.FindKeyDisplay(root, 0);
  }

  public static func FindNamed(w: wref<inkWidget>, name: CName, depth: Int32) -> wref<inkWidget> {
    if !IsDefined(w) || depth > 6 {
      return null;
    }
    if Equals(w.GetName(), name) {
      return w;
    }
    let box: wref<inkCompoundWidget> = w as inkCompoundWidget;
    if !IsDefined(box) {
      return null;
    }
    let i: Int32 = 0;
    while i < box.GetNumChildren() {
      let found: wref<inkWidget> = CPOsKey.FindNamed(box.GetWidgetByIndex(i), name, depth + 1);
      if IsDefined(found) {
        return found;
      }
      i += 1;
    }
    return null;
  }

  // v0.2.7 (issue #38): an own key that the game's default bindings also
  // use (CPLogic.GameKeyUse) gets a log line; "" when none.
  public static func KeyClash(label: String, key: EInputKey) -> String {
    if !CPLogic.KeyAssigned(key) {
      return "";
    }
    let name: String = EnumValueToString("EInputKey", Cast<Int64>(EnumInt(key)));
    let use: String = CPLogic.GameKeyUse(name);
    if StrLen(use) == 0 {
      return "";
    }
    return "ability key: WARNING: the own " + label + " key " + CPLogic.KeyLabel(name)
      + " is also a default key of the game (" + use + "); a press does both unless the game's binding was changed";
  }

  // State of the ability-key options and own keys (System.RefreshAbilityCells
  // refreshes the vanilla cells when it changes).
  public static func CellState(s: ref<CPSettings>) -> Int32 {
    return (s.osKeyRemoveOverclock ? 1 : 0) + (s.osKeyRemoveBerserk ? 2 : 0)
      + (CPLogic.KeyAssigned(s.cyberpsychoOverclockKey) ? 4 : 0)
      + (CPLogic.KeyAssigned(s.cyberpsychoBerserkKey) ? 8 : 0)
      + 16 * EnumInt(s.cyberpsychoOverclockKey) + 4096 * EnumInt(s.cyberpsychoBerserkKey);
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
// The vanilla cell of a removed ability: every place that shows it again
// (item change, perk change, vehicle state) is followed by this check.
// v0.2.4: hidden only while the ability has no own key; with one, the
// cell's key label shows that key.
// v0.2.7 (issue #38): whether this cell's keyboard label shows an own key
// (so it goes back to the ability key when the option is turned off).
@addField(ChargedHotkeyItemCyberwareController)
private let cyberpsychoOwnKeyShown: Bool;

// v0.2.8: the key the label was last bound for (a changed key rebinds it).
@addField(ChargedHotkeyItemCyberwareController)
private let cyberpsychoOwnKeyCode: EInputKey;

@addMethod(ChargedHotkeyItemCyberwareController)
private func CyberpsychoHideRemoved() {
  let s: ref<CPSettings> = CPGetSettings(this.GetPlayerControlledObject().GetGame());
  let kind: CName = this.GetItemType(this.m_currentItem.ID, n"None");
  let removed: Bool = false;
  let key: EInputKey = EInputKey.IK_None;
  let action: CName = n"None";
  if CPOsKey.Filtering(s) && s.osKeyRemoveOverclock && Equals(kind, this.c_cyberdeckKey) {
    removed = true;
    key = s.cyberpsychoOverclockKey;
    action = CPOsKey.OverclockAction();
  }
  if CPOsKey.Filtering(s) && s.osKeyRemoveBerserk && Equals(kind, this.c_berserkKey) {
    removed = true;
    key = s.cyberpsychoBerserkKey;
    action = CPOsKey.BerserkAction();
  }
  if !removed {
    if this.cyberpsychoOwnKeyShown {
      // Back on the ability key: the label follows the game's action again.
      let back: wref<inkInputDisplayController> = CPOsKey.KeyboardKeyDisplay(this.GetRootWidget());
      if IsDefined(back) {
        back.SetInputAction(n"IconicCyberware");
      }
      this.cyberpsychoOwnKeyShown = false;
    }
    return;
  }
  if !CPLogic.AbilityCellShown(removed, CPLogic.KeyAssigned(key)) {
    this.GetRootWidget().SetVisible(false);
    return;
  }
  // v0.2.7 (issue #38): the keyboard label ("E" widget), not the hidden
  // gamepad hold indicator. v0.2.8: bound to the own action (header), so the
  // game draws the own key itself. Bound again after every vanilla update
  // of the cell (the wraps below call this after the game's own code); a
  // changed key is unbound first, so the display looks the binding up anew.
  let display: wref<inkInputDisplayController> = CPOsKey.KeyboardKeyDisplay(this.GetRootWidget());
  if IsDefined(display) {
    if CPLogic.OwnKeyRebind(this.cyberpsychoOwnKeyShown, EnumInt(this.cyberpsychoOwnKeyCode), EnumInt(key)) {
      display.SetInputAction(n"None");
    }
    display.SetInputAction(action);
    this.cyberpsychoOwnKeyShown = true;
    this.cyberpsychoOwnKeyCode = key;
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
