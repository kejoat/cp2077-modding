// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Global part (lives for the whole game run): settings, the remembered sort
// and filters per list (global, decision 5), the attached toolbars, and the
// input guard state (DESIGN.md §3.3). Codeware ScriptableService.

module SortSearchFilter

// Remembered state as one short string: "b=104.2048;vs=112.0".
// key = pane, then the SSF sort id (0 = vanilla sort) and the facet mask.
public abstract class SSFMemory {
  public static func Encode(sorts: array<Int32>, masks: array<Int32>) -> String {
    let out: String = "";
    let i: Int32 = 0;
    while i < SSFPanes.Count() {
      let sort: Int32 = i < ArraySize(sorts) ? sorts[i] : 0;
      let mask: Int32 = i < ArraySize(masks) ? masks[i] : 0;
      if sort != 0 || mask != 0 {
        if StrLen(out) > 0 {
          out += ";";
        }
        out += SSFPanes.Key(IntEnum<SSFPaneId>(i)) + "=" + IntToString(sort) + "." + IntToString(mask);
      }
      i += 1;
    }
    return out;
  }

  public static func Decode(s: String, out sorts: array<Int32>, out masks: array<Int32>) {
    ArrayClear(sorts);
    ArrayClear(masks);
    let i: Int32 = 0;
    while i < SSFPanes.Count() {
      ArrayPush(sorts, 0);
      ArrayPush(masks, 0);
      i += 1;
    }
    let entries: array<String> = StrSplit(s, ";");
    for entry in entries {
      let kv: array<String> = StrSplit(entry, "=");
      if ArraySize(kv) == 2 {
        let pane: Int32 = SSFPanes.FromKey(kv[0]);
        let values: array<String> = StrSplit(kv[1], ".");
        if pane >= 0 && ArraySize(values) == 2 {
          let sort: Int32 = StringToInt(values[0]);
          let mask: Int32 = StringToInt(values[1]);
          if SSFSortIds.IsSsf(sort) {
            sorts[pane] = sort;
          }
          if mask > 0 {
            masks[pane] = mask & SSFFacet.AllMask();
          }
        }
      }
    }
  }
}

public class SSFService extends ScriptableService {
  private let m_settings: ref<SSFSettings>;
  private let m_note: ref<SSFConflictNote>;
  private let m_sorts: array<Int32>;
  private let m_masks: array<Int32>;
  private let m_memoryDirty: Bool;
  private let m_loggedStepAside: Bool;
  private let m_toolbars: array<ref<SSFToolbar>>;
  private let m_typing: wref<SSFToolbar>;
  private let m_flyout: wref<SSFToolbar>;
  private let m_target: wref<SSFToolbar>;
  private let m_ctrlDown: Bool;

  public static func Get() -> ref<SSFService> {
    return GameInstance.GetScriptableServiceContainer().GetService(n"SortSearchFilter.SSFService") as SSFService;
  }

  private cb func OnLoad() {
    // Nothing to log here: settings (and so the debug switch) are not ready yet.
  }

  private cb func OnUninitialize() {
    if IsDefined(this.m_settings) {
      this.m_settings.Release();
    }
    if IsDefined(this.m_note) {
      SSFUnregisterSettings(this.m_note);
    }
  }

  // Created on first use: Mod Settings is ready by then.
  public func GetSettings() -> ref<SSFSettings> {
    if !IsDefined(this.m_settings) {
      this.m_settings = SSFSettings.Create();
      if SSFCleanInventoryDetected() {
        this.m_note = new SSFConflictNote();
        SSFRegisterSettings(this.m_note);
      }
      SSFDebug("loaded v0.1.1, settings ready: enabled " + BoolToString(this.m_settings.enabled)
        + (SSFCleanInventoryDetected() ? ", Clean Inventory detected" : ""));
    }
    return this.m_settings;
  }

  public func IsDebug() -> Bool {
    return IsDefined(this.m_settings) && this.m_settings.debugLog;
  }

  public func IsViewActive(kind: SSFViewKind) -> Bool {
    let s: ref<SSFSettings> = this.GetSettings();
    if !s.enabled || !s.ViewEnabled(kind) {
      return false;
    }
    if SSFConflictAffects(kind) && Equals(s.conflictMode, SSFConflictMode.StepAside) {
      if !this.m_loggedStepAside {
        SSFLog("Clean Inventory detected: SSF steps aside in the backpack, vendor and stash screens");
        this.m_loggedStepAside = true;
      }
      return false;
    }
    return true;
  }

  // ------------------------------------------------------------ memory

  // Re-read unless SSF has unsaved changes, so clearing the field in Mod
  // Settings takes effect on the next menu.
  private func LoadMemory() {
    if !this.m_memoryDirty {
      SSFMemory.Decode(this.GetSettings().remembered, this.m_sorts, this.m_masks);
    }
  }

  public func RememberedSort(pane: SSFPaneId) -> Int32 {
    this.LoadMemory();
    return this.m_sorts[EnumInt(pane)];
  }

  public func RememberedMask(pane: SSFPaneId) -> Int32 {
    this.LoadMemory();
    return this.m_masks[EnumInt(pane)];
  }

  public func RememberSort(pane: SSFPaneId, id: Int32) {
    this.LoadMemory();
    let value: Int32 = SSFSortIds.IsSsf(id) ? id : 0;
    if this.m_sorts[EnumInt(pane)] != value {
      this.m_sorts[EnumInt(pane)] = value;
      this.m_memoryDirty = true;
    }
  }

  public func RememberMask(pane: SSFPaneId, mask: Int32) {
    this.LoadMemory();
    if this.m_masks[EnumInt(pane)] != mask {
      this.m_masks[EnumInt(pane)] = mask;
      this.m_memoryDirty = true;
    }
  }

  // Called when a menu closes: one Mod Settings write per menu at most.
  public func PersistMemory() {
    if !this.m_memoryDirty {
      return;
    }
    this.m_memoryDirty = false;
    let value: String = SSFMemory.Encode(this.m_sorts, this.m_masks);
    this.GetSettings().remembered = value;
    let stored: Bool = SSFStoreRemembered(value);
    SSFDebug("remembered '" + value + "'" + (stored ? "" : " (session only, Mod Settings not found)"));
  }

  // ------------------------------------------------------------ toolbars

  public func Register(t: ref<SSFToolbar>) {
    if !ArrayContains(this.m_toolbars, t) {
      ArrayPush(this.m_toolbars, t);
    }
  }

  public func Unregister(t: ref<SSFToolbar>) {
    ArrayRemove(this.m_toolbars, t);
    if this.m_typing == t {
      this.m_typing = null;
    }
    if this.m_flyout == t {
      this.m_flyout = null;
    }
    if this.m_target == t {
      this.m_target = null;
    }
  }

  // Detaches every toolbar of a closing menu (and any whose menu is gone).
  // removeWidgets: also take them out of the menu (when a menu rebuilds its
  // lists while open); not needed when the menu closes.
  public func DetachOwner(owner: wref<inkGameController>, removeWidgets: Bool) {
    let keep: array<ref<SSFToolbar>>;
    let drop: array<ref<SSFToolbar>>;
    for t in this.m_toolbars {
      let o: wref<inkGameController> = t.GetOwner();
      if !IsDefined(o) || o == owner {
        ArrayPush(drop, t);
      } else {
        ArrayPush(keep, t);
      }
    }
    for d in drop {
      d.Detach(removeWidgets);
      this.Unregister(d);
    }
    this.m_toolbars = keep;
    this.m_ctrlDown = false;
    this.PersistMemory();
  }

  public func SetTyping(t: ref<SSFToolbar>, on: Bool) {
    if on {
      this.m_typing = t;
      this.m_target = t;
    } else {
      if this.m_typing == t {
        this.m_typing = null;
      }
    }
  }

  public func SetFlyout(t: ref<SSFToolbar>, on: Bool) {
    if on {
      this.m_flyout = t;
      this.m_target = t;
    } else {
      if this.m_flyout == t {
        this.m_flyout = null;
      }
    }
  }

  public func SetTarget(t: ref<SSFToolbar>) {
    this.m_target = t;
  }

  // The toolbar that Ctrl+F and the pad's filter key act on: the last one
  // used in this menu, else the preferred pane (stock / stored / backpack).
  public func GetTarget(owner: wref<inkGameController>) -> wref<SSFToolbar> {
    if IsDefined(this.m_target) && this.m_target.GetOwner() == owner {
      return this.m_target;
    }
    let first: wref<SSFToolbar>;
    for t in this.m_toolbars {
      if t.GetOwner() == owner {
        if t.IsPreferred() {
          return t;
        }
        if !IsDefined(first) {
          first = t;
        }
      }
    }
    return first;
  }

  public func SetCtrl(down: Bool) {
    this.m_ctrlDown = down;
  }

  public func IsCtrlDown() -> Bool {
    return this.m_ctrlDown;
  }

  // ------------------------------------------------------------ guard

  public func IsTyping() -> Bool {
    return IsDefined(this.m_typing) && this.m_typing.IsTyping();
  }

  // Typing, a filter flyout open, or an Esc being handled.
  public func IsCapturing() -> Bool {
    for t in this.m_toolbars {
      if t.IsCapturing() {
        return true;
      }
    }
    return false;
  }

  private func CapturingToolbar() -> ref<SSFToolbar> {
    for t in this.m_toolbars {
      if t.IsCapturing() {
        return t;
      }
    }
    return null;
  }

  // For global pointer handlers (menu back, tab switch, comparison toggle).
  // A mouse click passes (and ends typing when it lands outside the box);
  // "back" (Esc, right mouse, pad B) is turned into SSF's own Esc.
  public func SwallowPointer(evt: ref<inkPointerEvent>, where: String, isRelease: Bool) -> Bool {
    let t: ref<SSFToolbar> = this.CapturingToolbar();
    if !IsDefined(t) {
      return false;
    }
    if IsDefined(evt) && (evt.IsAction(n"click") || evt.IsAction(n"mouse_left")) {
      t.OnOutsideClick();
      return false;
    }
    // Esc acts on release only: a long press must not end typing before the
    // release reaches the menu's own back handler.
    if isRelease && IsDefined(evt) && evt.IsAction(n"back") {
      t.RequestEscape();
    }
    SSFDebug("blocked input in " + where);
    return true;
  }

  // For item actions (drop X, disassemble Z, favourite V, unequip R, use F,
  // ...): only a mouse click passes.
  public func SwallowItemAction(action: ref<inkActionName>, where: String) -> Bool {
    let t: ref<SSFToolbar> = this.CapturingToolbar();
    if !IsDefined(t) {
      return false;
    }
    if IsDefined(action) && action.IsAction(n"click") {
      t.OnOutsideClick();
      return false;
    }
    SSFDebug("blocked item action in " + where);
    return true;
  }

  // For hub hotkeys (map, journal, inventory, perks, crafting, close).
  public func SwallowHotkey(where: String) -> Bool {
    if this.IsCapturing() {
      SSFDebug("blocked hotkey " + where);
      return true;
    }
    return false;
  }
}

// Short forms for the hook files.
public func SSFGuardPointer(evt: ref<inkPointerEvent>, where: String) -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  return IsDefined(svc) && svc.SwallowPointer(evt, where, true);
}

public func SSFGuardPress(evt: ref<inkPointerEvent>, where: String) -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  return IsDefined(svc) && svc.SwallowPointer(evt, where, false);
}

public func SSFGuardItem(action: ref<inkActionName>, where: String) -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  return IsDefined(svc) && svc.SwallowItemAction(action, where);
}

public func SSFGuardHotkey(where: String) -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  return IsDefined(svc) && svc.SwallowHotkey(where);
}
