// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Global part (lives for the whole game run): settings, the remembered sort
// and filters per list (global, decision 5), the attached toolbars, and the
// input guard state (DESIGN.md §3.3). Codeware ScriptableService.

module SortSearchFilter

// Remembered state as one short string: "b=104.2048;vs=112.0;cw=118.0".
// key = pane, then the SSF sort id (0 = vanilla sort) and the facet mask.
// The arrays have one slot per pane id; only panes with memory are written.
public abstract class SSFMemory {
  public static func Encode(sorts: array<Int32>, masks: array<Int32>) -> String {
    let out: String = "";
    let i: Int32 = 0;
    while i < SSFPanes.Slots() {
      let sort: Int32 = i < ArraySize(sorts) ? sorts[i] : 0;
      let mask: Int32 = i < ArraySize(masks) ? masks[i] : 0;
      if SSFPanes.HasMemory(IntEnum<SSFPaneId>(i)) && (sort != 0 || mask != 0) {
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
    while i < SSFPanes.Slots() {
      ArrayPush(sorts, 0);
      ArrayPush(masks, 0);
      i += 1;
    }
    // The settings field holds at most 200 characters; anything longer was
    // not written by SSF.
    if StrLen(s) > 400 {
      return;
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

// Safe start (issue #20): SSF does nothing in the main menu, the character
// creation or a loading screen. Every adapter asks this before it attaches.
public abstract class SSFSafeStart {
  // A running game session with a local player.
  public static func InGame() -> Bool {
    let game: GameInstance = GetGameInstance();
    if !GameInstance.IsValid(game) {
      return false;
    }
    let players: ref<PlayerSystem> = GameInstance.GetPlayerSystem(game);
    if !IsDefined(players) {
      return false;
    }
    return IsDefined(players.GetLocalPlayerMainGameObject());
  }

  // 0.4.23 (issue #102): a Mod Settings write (AcceptChanges) re-runs the
  // game's key-binding pass, which can cut V's sprint. Writes wait until V
  // stands still on foot, outside combat: locomotion state Default (0), not
  // moving horizontally, not in a vehicle.
  public static func WriteAllowed(locomotion: Int32, movingHorizontally: Bool, mounted: Bool, inCombat: Bool) -> Bool {
    return locomotion == 0 && !movingHorizontally && !mounted && !inCombat;
  }

  // V's current state, from the player state machine blackboard. No player
  // or blackboard: not still (the caller tries again).
  public static func PlayerStill() -> Bool {
    let game: GameInstance = GetGameInstance();
    if !GameInstance.IsValid(game) {
      return false;
    }
    let players: ref<PlayerSystem> = GameInstance.GetPlayerSystem(game);
    if !IsDefined(players) {
      return false;
    }
    let player: ref<PlayerPuppet> = players.GetLocalPlayerMainGameObject() as PlayerPuppet;
    if !IsDefined(player) {
      return false;
    }
    let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    if !IsDefined(psm) {
      return false;
    }
    let d: ref<PlayerStateMachineDef> = GetAllBlackboardDefs().PlayerStateMachine;
    return SSFSafeStart.WriteAllowed(psm.GetInt(d.Locomotion), psm.GetBool(d.IsMovingHorizontally),
      psm.GetBool(d.MountedToVehicle), player.IsInCombat());
  }
}

// Writes the remembered state outside of every menu callback (deferred from
// the menu's OnUninitialize, see SSFService.RequestPersist). Fires once.
public class SSFPersistCallback extends DelayCallback {
  public func Call() {
    let svc: ref<SSFService> = SSFService.Get();
    if IsDefined(svc) {
      svc.PersistFromDelay();
    }
  }
}

// Opens the focus key window right after a guard hook saw the focus key
// (0.4.9, issue #42): the hooks only read and set SSF's own guard state; the
// focus request and the window's timer start here. Fires once per request.
public class SSFFocusOpenCallback extends DelayCallback {
  public func Call() {
    let svc: ref<SSFService> = SSFService.Get();
    if IsDefined(svc) {
      svc.OpenFocusFromDelay();
    }
  }
}

// Engine seconds (they run on in menus), or -1 without a game.
public func SSFNow() -> Float {
  let game: GameInstance = GetGameInstance();
  if !GameInstance.IsValid(game) {
    return -1.0;
  }
  return EngineTime.ToFloat(GameInstance.GetEngineTime(game));
}

// A short name of the item or key action for the debug trace (0.4.9).
public func SSFActionLabel(action: ref<inkActionName>) -> String {
  if !IsDefined(action) {
    return "none";
  }
  let names: array<CName> = [n"click", n"use_item", n"equip_item", n"drop_item", n"disassemble_item", n"favourite_item",
    n"preview_item", n"unequip_item", n"select", n"SSFFocusSearch"];
  for name in names {
    if action.IsAction(name) {
      return NameToString(name);
    }
  }
  return "other";
}

public class SSFService extends ScriptableService {
  private let m_settings: ref<SSFSettings>;
  private let m_defaults: ref<SSFSettings>;
  private let m_note: ref<SSFConflictNote>;
  private let m_findExNote: ref<SSFFindExNote>;
  private let m_sorts: array<Int32>;
  // Tooltip meta text per item (SSFTooltipText, 0.4.6): cleared when a menu
  // closes. Stat properties and stat maps per stat / item type: TweakDB
  // data, kept for the game run.
  private let m_tips: ref<inkHashMap>;
  private let m_tipCount: Int32;
  private let m_statProps: ref<inkHashMap>;
  private let m_statMaps: ref<inkHashMap>;
  private let m_masks: array<Int32>;
  private let m_memoryDirty: Bool;
  private let m_persistPending: Bool;
  private let m_persisting: Bool;
  // 0.4.23 (issue #102): retries of the deferred write while V moves.
  private let m_persistRetries: Int32;
  private let m_loggedStepAside: Bool;
  private let m_loggedFindEx: Bool;
  private let m_armed: Bool;
  private let m_inSetup: Bool;
  private let m_inGuard: Bool;
  // Debug log of blocked inputs (0.4.5): a hold or key repeat raised one event
  // per frame (225 lines in one second in the owner's log); repeats of the same
  // place are counted and written as one line when the place changes or every
  // 100 repeats.
  private let m_blockedWhere: String;
  private let m_blockedRepeats: Int32;
  private let m_toolbars: array<ref<SSFToolbar>>;
  private let m_typing: wref<SSFToolbar>;
  private let m_flyout: wref<SSFToolbar>;
  private let m_target: wref<SSFToolbar>;
  private let m_ctrlDown: Bool;
  // focus key trace (0.4.8, issue #42)
  private let m_traceLine: String;
  private let m_traceRepeats: Int32;
  private let m_rawSeen: Bool;
  // focus key latch and the deferred window open (0.4.9, issue #42)
  private let m_latchSet: Bool;
  private let m_latchAt: Float;
  private let m_openPosted: Bool;
  private let m_openReleased: Bool;
  private let m_openWhere: String;
  // item types already noted by SSFRowBuilder.NoteTypeOrder (0.4.8, issue #64)
  private let m_typeNotes: array<Int32>;

  // backpack food and alcohol buttons (0.4.10, issue #71; 0.4.30, issue #176):
  // the part picked last (SSFFoodSplit; this game run only, the game's own
  // saved filter stays Consumables)
  private let m_partWanted: Int32;

  public static func Version() -> String = "0.4.36";

  public func PartWanted() -> Int32 {
    return this.m_partWanted;
  }

  public func SetPartWanted(part: Int32) {
    this.m_partWanted = part;
  }

  public static func Get() -> ref<SSFService> {
    return GameInstance.GetScriptableServiceContainer().GetService(n"SortSearchFilter.SSFService") as SSFService;
  }

  private cb func OnLoad() {
    // Nothing here on purpose (safe start): no settings, no listener, no
    // timer until a supported screen opens in a running game.
  }

  private cb func OnUninitialize() {
    if IsDefined(this.m_settings) {
      this.m_settings.Release();
    }
    if IsDefined(this.m_note) {
      SSFUnregisterSettings(this.m_note);
    }
    if IsDefined(this.m_findExNote) {
      SSFUnregisterSettings(this.m_findExNote);
    }
  }

  // ------------------------------------------------------------ safe start

  // An adapter calls this when a supported screen opens. False outside a
  // running game: SSF then leaves the screen vanilla.
  public func Arm() -> Bool {
    if !SSFSafeStart.InGame() {
      return false;
    }
    if !this.m_armed {
      this.m_armed = true;
      SSFDebug("armed: a supported screen opened in game");
    }
    return true;
  }

  public func IsArmed() -> Bool {
    return this.m_armed;
  }

  // Re-entrancy guard for the adapters' SetupDropdown wraps.
  public func BeginSetup() -> Bool {
    if this.m_inSetup {
      return false;
    }
    this.m_inSetup = true;
    return true;
  }

  public func EndSetup() {
    this.m_inSetup = false;
  }

  // Created on first use in a running game, when Mod Settings is long ready.
  // Before that (main menu, loading) the defaults are returned and nothing is
  // registered with Mod Settings.
  public func GetSettings() -> ref<SSFSettings> {
    if !IsDefined(this.m_settings) {
      if !SSFSafeStart.InGame() {
        return this.Defaults();
      }
      this.m_settings = SSFSettings.Create();
      if SSFCleanInventoryDetected() {
        this.m_note = new SSFConflictNote();
        SSFRegisterSettings(this.m_note);
      }
      if SSFFindExDetected() {
        this.m_findExNote = new SSFFindExNote();
        SSFRegisterSettings(this.m_findExNote);
      }
      SSFDebug("loaded v" + SSFService.Version() + ", settings ready: enabled " + BoolToString(this.m_settings.enabled)
        + (SSFCleanInventoryDetected() ? ", Clean Inventory detected" : "")
        + (SSFFindExDetected() ? ", Find-EX detected" : "")
        + (SSFAccordionDetected() ? ", Better Journal - Accordion List detected" : ""));
    }
    return this.m_settings;
  }

  // The settings if they exist, else the defaults; never registers anything.
  public func PeekSettings() -> ref<SSFSettings> {
    if IsDefined(this.m_settings) {
      return this.m_settings;
    }
    return this.Defaults();
  }

  private func Defaults() -> ref<SSFSettings> {
    if !IsDefined(this.m_defaults) {
      this.m_defaults = new SSFSettings();
    }
    return this.m_defaults;
  }

  public func IsDebug() -> Bool {
    return IsDefined(this.m_settings) && this.m_settings.debugLog;
  }

  public func IsViewActive(kind: SSFViewKind) -> Bool {
    if !this.Arm() {
      return false;
    }
    let s: ref<SSFSettings> = this.GetSettings();
    if !s.enabled || !s.ViewEnabled(kind) {
      return false;
    }
    let conflict: Int32 = SSFConflictOf(kind);
    if conflict != 0 && Equals(s.conflictMode, SSFConflictMode.StepAside) {
      if conflict == 1 && !this.m_loggedStepAside {
        SSFLog("Clean Inventory detected: SSF steps aside in the backpack, vendor, stash and item chooser screens");
        this.m_loggedStepAside = true;
      }
      if conflict == 2 && !this.m_loggedFindEx {
        SSFLog("Find-EX detected: SSF leaves out its search box in the crafting tab (not in the upgrade tab) and steps aside in the journal, the database and shards");
        this.m_loggedFindEx = true;
      }
      return SSFKeepsWithoutSearch(conflict, kind);
    }
    return true;
  }

  // The list gets SSF's search box: its screen's switch is on, and no other
  // mod's search is there that SSF steps aside for (0.4.33, issue #186; by
  // list since 0.4.34, the two crafting tabs differ). Without the box SSF
  // never filters by text and the focus key stays the game's (issue #108).
  public func SearchAllowed(id: SSFPaneId) -> Bool {
    let kind: SSFViewKind = SSFPanes.Kind(id);
    let s: ref<SSFSettings> = this.GetSettings();
    return s.SearchOn(kind)
      && (SSFKeepsSearch(SSFConflictOf(kind), id) || NotEquals(s.conflictMode, SSFConflictMode.StepAside));
  }

  // ------------------------------------------------------------ memory

  // Re-read unless SSF has unsaved changes, so clearing the field in Mod
  // Settings takes effect on the next menu.
  private func LoadMemory() {
    if !this.m_memoryDirty {
      SSFMemory.Decode(this.GetSettings().remembered, this.m_sorts, this.m_masks);
    }
  }

  // Only the item lists and the cyberware chooser have a remembered sort and
  // filters (SSFPanes.HasMemory); the text lists (crafting, journal, ...)
  // never reach the arrays.
  public func RememberedSort(pane: SSFPaneId) -> Int32 {
    if !SSFPanes.HasMemory(pane) {
      return 0;
    }
    this.LoadMemory();
    return this.m_sorts[EnumInt(pane)];
  }

  public func RememberedMask(pane: SSFPaneId) -> Int32 {
    if !SSFPanes.HasMemory(pane) {
      return 0;
    }
    this.LoadMemory();
    return this.m_masks[EnumInt(pane)];
  }

  public func RememberSort(pane: SSFPaneId, id: Int32) {
    if !SSFPanes.HasMemory(pane) {
      return;
    }
    this.LoadMemory();
    let value: Int32 = SSFSortIds.IsSsf(id) ? id : 0;
    if this.m_sorts[EnumInt(pane)] != value {
      this.m_sorts[EnumInt(pane)] = value;
      this.m_memoryDirty = true;
    }
  }

  public func RememberMask(pane: SSFPaneId, mask: Int32) {
    if !SSFPanes.HasMemory(pane) {
      return;
    }
    this.LoadMemory();
    if this.m_masks[EnumInt(pane)] != mask {
      this.m_masks[EnumInt(pane)] = mask;
      this.m_memoryDirty = true;
    }
  }

  // Called when a menu closes. The Mod Settings write (AcceptChanges rewrites
  // user.ini, re-runs the game's key binding pass and calls every mod's
  // OnModSettingsChange synchronously) never runs inside a menu callback: it
  // is deferred by 0.5 s (one shot, never re-scheduled from itself). If the
  // delay system is missing, the state stays in memory until the next close.
  private func RequestPersist() {
    if !this.m_memoryDirty || this.m_persistPending || this.m_persisting {
      return;
    }
    let game: GameInstance = GetGameInstance();
    if !GameInstance.IsValid(game) {
      return;
    }
    let delays: ref<DelaySystem> = GameInstance.GetDelaySystem(game);
    if !IsDefined(delays) {
      return;
    }
    this.m_persistPending = true;
    delays.DelayCallback(new SSFPersistCallback(), SSFService.PersistDelay(), false);
  }

  public static func PersistDelay() -> Float = 0.5;

  // 0.4.23 (issue #102): while V moves, the write is retried every
  // PersistDelay, at most PersistRetries times (10 s); after that the state
  // stays in memory until the next menu closes.
  public static func PersistRetries() -> Int32 = 20;

  public func PersistFromDelay() {
    this.m_persistPending = false;
    // A supported menu is open again: it requests a new write when it closes.
    if ArraySize(this.m_toolbars) > 0 {
      this.m_persistRetries = 0;
      return;
    }
    if !SSFSafeStart.PlayerStill() {
      if this.m_persistRetries < SSFService.PersistRetries() {
        this.m_persistRetries += 1;
        this.RequestPersist();
      } else {
        this.m_persistRetries = 0;
        SSFDebug("remembered state not written (V kept moving); kept until the next menu closes");
      }
      return;
    }
    this.m_persistRetries = 0;
    this.PersistMemory();
  }

  // At most one Mod Settings write per menu, never nested, and only if the
  // text really changed (compare before write in SSFStoreRemembered).
  private func PersistMemory() {
    if !this.m_memoryDirty || this.m_persisting {
      return;
    }
    this.m_persisting = true;
    this.m_memoryDirty = false;
    let value: String = SSFMemory.Encode(this.m_sorts, this.m_masks);
    this.GetSettings().remembered = value;
    let stored: Bool = SSFStoreRemembered(value);
    this.m_persisting = false;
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
    this.m_rawSeen = false;
    // Only a closing menu saves (a rebuild while open does not).
    if !removeWidgets {
      this.RequestPersist();
      this.ClearTips();
    }
  }

  // ------------------------------------------------------------ tooltip text cache

  // At most this many items are kept; then the cache starts over.
  public static func MaxTips() -> Int32 = 8192;

  public func GetTip(key: Uint64) -> ref<SSFTipEntry> {
    if !IsDefined(this.m_tips) {
      return null;
    }
    return this.m_tips.Get(key) as SSFTipEntry;
  }

  public func PutTip(key: Uint64, entry: ref<SSFTipEntry>) {
    if !IsDefined(this.m_tips) || this.m_tipCount >= SSFService.MaxTips() {
      this.m_tips = new inkHashMap();
      this.m_tipCount = 0;
    }
    if this.m_tips.KeyExist(key) {
      this.m_tips.Set(key, entry);
    } else {
      this.m_tips.Insert(key, entry);
      this.m_tipCount += 1;
    }
  }

  public func ClearTips() {
    this.m_tips = null;
    this.m_tipCount = 0;
  }

  public func GetStatProperties(statType: gamedataStatType) -> ref<UIItemStatProperties> {
    if !IsDefined(this.m_statProps) {
      this.m_statProps = new inkHashMap();
    }
    let key: Uint64 = Cast<Uint64>(EnumInt(statType));
    let props: ref<UIItemStatProperties> = this.m_statProps.Get(key) as UIItemStatProperties;
    if !IsDefined(props) {
      props = UIInventoryItemsManager.GetUIStatProperties(statType);
      this.m_statProps.Insert(key, props);
    }
    return props;
  }

  public func GetStatsMap(itemType: gamedataItemType) -> wref<UIStatsMap_Record> {
    if !IsDefined(this.m_statMaps) {
      this.m_statMaps = new inkHashMap();
    }
    let key: Uint64 = Cast<Uint64>(EnumInt(itemType));
    let map: wref<UIStatsMap_Record> = this.m_statMaps.Get(key) as UIStatsMap_Record;
    if !IsDefined(map) {
      map = UIInventoryItemsManager.GetUIStatsMap(itemType);
      if IsDefined(map) {
        this.m_statMaps.Insert(key, map);
      }
    }
    return map;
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
  // used in this menu, else the preferred pane (stock / stored / backpack /
  // crafting tab). Hidden toolbars (the other crafting tab) are skipped.
  public func GetTarget(owner: wref<inkGameController>) -> wref<SSFToolbar> {
    if IsDefined(this.m_target) && this.m_target.GetOwner() == owner && this.m_target.IsShown() {
      return this.m_target;
    }
    let first: wref<SSFToolbar>;
    for t in this.m_toolbars {
      if t.GetOwner() == owner && t.IsShown() {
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

  // 0.4.8 (issue #42): one Ctrl state fed by several sources (SSFCtrlTrack):
  // only a release of the Ctrl key clears it.
  public func TrackCtrl(isCtrlKey: Bool, pressed: Bool, released: Bool, flag: Bool, source: String) {
    let next: Bool = SSFCtrlTrack.Next(this.m_ctrlDown, isCtrlKey, pressed, released, flag);
    if NotEquals(next, this.m_ctrlDown) {
      this.m_ctrlDown = next;
      SSFDebug("ctrl " + (next ? "down" : "up") + " (" + source + ")");
    }
  }

  public func IsCtrlDown() -> Bool {
    return this.m_ctrlDown;
  }

  // The focus key counts (Ctrl held, or the key alone when Ctrl is not
  // needed). eventCtrl: the modifier flag of the key event itself
  // (inkInputEvent.IsControlDown, 0.4.8), checked on top of the tracked state.
  public func FocusArmed(eventCtrl: Bool) -> Bool {
    return SSFFocusWindow.Armed(this.GetSettings().focusNeedsCtrl, eventCtrl || this.m_ctrlDown);
  }

  // 0.4.6 (issue #42): a key event of the focus key while it counts. Such
  // events never reach a vanilla handler, whatever the focus or the hovered
  // widget.
  public func IsFocusKey(evt: ref<inkPointerEvent>) -> Bool {
    return IsDefined(evt) && evt.IsAction(n"SSFFocusSearch") && this.FocusArmed(evt.IsControlDown());
  }

  // 0.4.25 (issue #108): a shown toolbar with a search box. Without one (the
  // box is switched off on this screen) the focus key is the game's key again:
  // no latch, no window, nothing blocked. Called only for focus key events.
  public func HasSearchBox() -> Bool {
    for t in this.m_toolbars {
      if t.HasSearch() && t.IsShown() {
        return true;
      }
    }
    return false;
  }

  // Debug trace of the focus key (0.4.8, issue #42): one line per event
  // (source, Ctrl flags, decision); key repeats of the same line are counted.
  public func TraceFocusKey(line: String) {
    if !this.IsDebug() {
      return;
    }
    if Equals(line, this.m_traceLine) && this.m_traceRepeats < 100 {
      this.m_traceRepeats += 1;
      return;
    }
    if this.m_traceRepeats > 0 {
      SSFLog("focus key: last line " + IntToString(this.m_traceRepeats) + " more times");
    }
    this.m_traceRepeats = 0;
    this.m_traceLine = line;
    SSFLog("focus key: " + line);
  }

  // 0.4.9 (issue #42): a path saw the focus key while it counts. Sets the
  // latch (SSFFocusLatch) and, when no box is typing or in its focus window,
  // asks for the window shortly after (SSFFocusOpenCallback; one request at
  // a time). Only SSF's own guard state is written here: safe from hooks.
  public func NoteFocusKey(where: String, isRelease: Bool) {
    let now: Float = SSFNow();
    let first: Bool = !SSFFocusLatch.Active(this.m_latchSet, this.m_latchAt, now);
    this.m_latchSet = true;
    this.m_latchAt = now;
    if first {
      SSFDebug("focus key: latch set by " + where + (isRelease ? " (release)" : " (press)"));
    }
    if this.IsCapturing() {
      // a window is open or the box has the focus: the window sees the release
      if isRelease {
        for t in this.m_toolbars {
          t.OnFocusKeyReleaseSeen();
        }
      }
      return;
    }
    if this.m_openPosted {
      this.m_openReleased = this.m_openReleased || isRelease;
      return;
    }
    let game: GameInstance = GetGameInstance();
    if !GameInstance.IsValid(game) {
      return;
    }
    let delays: ref<DelaySystem> = GameInstance.GetDelaySystem(game);
    if !IsDefined(delays) {
      return;
    }
    this.m_openPosted = true;
    this.m_openReleased = isRelease;
    this.m_openWhere = where;
    delays.DelayCallback(new SSFFocusOpenCallback(), SSFService.FocusOpenDelay(), false);
  }

  // A few frames: the item events the key queued are handled first.
  public static func FocusOpenDelay() -> Float = 0.05;

  public func FocusLatched() -> Bool {
    return SSFFocusLatch.Active(this.m_latchSet, this.m_latchAt, SSFNow());
  }

  // From SSFFocusOpenCallback (never posts a new callback).
  public func OpenFocusFromDelay() {
    this.m_openPosted = false;
    let t: wref<SSFToolbar> = this.AnyTarget();
    if !IsDefined(t) {
      SSFDebug("focus key: no toolbar to focus (seen in " + this.m_openWhere + ")");
      return;
    }
    t.FocusFromKey(this.m_openWhere, this.m_openReleased);
  }

  // The toolbar the focus key acts on when the caller has no menu owner: the
  // last one used, else a preferred shown one, else the first shown one.
  private func AnyTarget() -> wref<SSFToolbar> {
    if IsDefined(this.m_target) && this.m_target.IsShown() {
      return this.m_target;
    }
    let first: wref<SSFToolbar>;
    for t in this.m_toolbars {
      if t.IsShown() {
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

  // True the first time an item type is noted (bounded: 128 types).
  public func FirstTypeNote(itemType: Int32) -> Bool {
    if ArrayContains(this.m_typeNotes, itemType) || ArraySize(this.m_typeNotes) >= 128 {
      return false;
    }
    ArrayPush(this.m_typeNotes, itemType);
    return true;
  }

  // The first raw key event (Codeware Input/Key) of a menu: logged once, so
  // the debug log shows whether raw key events reach menus at all.
  public func NoteRawKey(key: Int32, act: EInputAction) {
    if this.m_rawSeen {
      return;
    }
    this.m_rawSeen = true;
    SSFDebug("raw key events arrive in this menu (first: key " + IntToString(key) + ", action " + IntToString(EnumInt(act)) + ")");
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
  // Fast path for every guard hook: nothing attached (main menu, gameplay,
  // other menus) or a guard already running further up the stack (focus
  // changes can raise pointer events of their own) means "let vanilla run".
  private func GuardIdle() -> Bool {
    return this.m_inGuard || ArraySize(this.m_toolbars) == 0;
  }

  private func DebugBlocked(where: String) {
    if Equals(where, this.m_blockedWhere) && this.m_blockedRepeats < 100 {
      this.m_blockedRepeats += 1;
      return;
    }
    if this.m_blockedRepeats > 0 {
      SSFDebug("blocked input in " + this.m_blockedWhere + ": " + IntToString(this.m_blockedRepeats) + " more");
    }
    this.m_blockedRepeats = 0;
    if !Equals(where, this.m_blockedWhere) {
      this.m_blockedWhere = where;
      SSFDebug("blocked input in " + where);
    }
  }

  // isRelease: Esc acts here (menu release callbacks); keyRelease: the event
  // is a key release (0.4.9: item tiles queue their click event on the release).
  public func SwallowPointer(evt: ref<inkPointerEvent>, where: String, isRelease: Bool, keyRelease: Bool) -> Bool {
    if this.GuardIdle() {
      return false;
    }
    if this.SwallowFocusKey(evt, where, keyRelease) {
      return true;
    }
    let focusKey: Bool = IsDefined(evt) && evt.IsAction(n"SSFFocusSearch");
    let t: ref<SSFToolbar> = this.CapturingToolbar();
    if focusKey {
      this.TraceFocusKey("hook " + where + ", ctrl event " + BoolToString(evt.IsControlDown()) + " / held "
        + BoolToString(this.m_ctrlDown) + (IsDefined(t) ? ": blocked (capturing)" : ": passed (not armed)"));
    }
    if !IsDefined(t) {
      return false;
    }
    this.m_inGuard = true;
    let swallow: Bool = true;
    if IsDefined(evt) && (evt.IsAction(n"click") || evt.IsAction(n"mouse_left")) {
      t.OnOutsideClick();
      swallow = false;
    } else {
      // Esc acts on release only: a long press must not end typing before
      // the release reaches the menu's own back handler.
      if isRelease && IsDefined(evt) && evt.IsAction(n"back") {
        t.RequestEscape();
      }
      this.DebugBlocked(where);
    }
    this.m_inGuard = false;
    return swallow;
  }

  // 0.4.9 (issue #42): the focus key part of every pointer guard. The focus
  // key while it counts: latch, window request, blocked. Any other key (not a
  // mouse click) while the latch is set: blocked, so an event that carries
  // only another action of the same key does not reach vanilla either.
  // keyRelease: the event is the key's release (for the window's timing).
  public func SwallowFocusKey(evt: ref<inkPointerEvent>, where: String, keyRelease: Bool) -> Bool {
    if !IsDefined(evt) {
      return false;
    }
    if evt.IsAction(n"SSFFocusSearch") && this.FocusArmed(evt.IsControlDown()) && this.HasSearchBox() {
      this.TraceFocusKey("hook " + where + (keyRelease ? " release" : " press") + ", ctrl event "
        + BoolToString(evt.IsControlDown()) + " / held " + BoolToString(this.m_ctrlDown) + ": blocked");
      this.NoteFocusKey("hook " + where, keyRelease);
      return true;
    }
    // 0.4.10: the click action too (F is bound to it); only mouse_left passes
    if this.FocusLatched() && !SSFFocusLatch.Passes(evt.IsAction(n"mouse_left")) {
      if evt.IsAction(n"click") {
        this.TraceFocusKey("hook " + where + ", click (F or mouse): blocked (latch)");
      } else {
        this.TraceFocusKey("hook " + where + ", other action (" + SSFActionLabel(evt.GetActionName()) + "): blocked (latch)");
      }
      return true;
    }
    return false;
  }

  // 0.4.10 (issue #42): debug trace of the vanilla item handlers shortly after
  // the focus key (SSFFocusLatch.Recent), so a remaining UI flash names the
  // handler that caused it. Only logs.
  public func TraceAfterFocusKey(line: String) {
    if !this.IsDebug() || !SSFFocusLatch.Recent(this.m_latchSet, this.m_latchAt, SSFNow()) {
      return;
    }
    this.TraceFocusKey("after the key: " + line);
  }

  public func GuardFocusKeyOnly(evt: ref<inkPointerEvent>, where: String, keyRelease: Bool) -> Bool {
    if this.GuardIdle() {
      return false;
    }
    return this.SwallowFocusKey(evt, where, keyRelease);
  }

  // For item actions (drop X, disassemble Z, favourite V, unequip R, use F,
  // ...): only a mouse click passes.
  public func SwallowItemAction(action: ref<inkActionName>, where: String) -> Bool {
    if this.GuardIdle() {
      return false;
    }
    // 0.4.6 (issue #42): the focus key (Ctrl+F) never reaches an item, even
    // outside the focus key window
    let focusKey: Bool = IsDefined(action) && action.IsAction(n"SSFFocusSearch");
    if focusKey && this.FocusArmed(false) && this.HasSearchBox() {
      this.TraceFocusKey("item event " + where + ", held " + BoolToString(this.m_ctrlDown) + ": blocked");
      this.NoteFocusKey("item event " + where, false);
      return true;
    }
    // 0.4.9 (issue #42): the item event a focus key event queued under
    // another action of the same key (F = use_item); 0.4.10: click too (F is
    // bound to it, and the backpack equips on click), so every item event
    if this.FocusLatched() {
      this.TraceFocusKey("item event " + where + " (" + SSFActionLabel(action) + "): blocked (latch)");
      return true;
    }
    let t: ref<SSFToolbar> = this.CapturingToolbar();
    if focusKey {
      this.TraceFocusKey("item event " + where + ", held " + BoolToString(this.m_ctrlDown)
        + (IsDefined(t) ? ": blocked (capturing)" : ": passed (not armed)"));
    } else {
      if this.m_ctrlDown && !IsDefined(t) {
        // explains a remaining failure: an item action (0.4.10: or a click)
        // with Ctrl held
        this.TraceFocusKey("item event " + where + " (" + SSFActionLabel(action) + "), ctrl held: passed");
      }
    }
    if !IsDefined(t) {
      return false;
    }
    this.m_inGuard = true;
    let swallow: Bool = true;
    if IsDefined(action) && action.IsAction(n"click") {
      t.OnOutsideClick();
      swallow = false;
    } else {
      SSFDebug("blocked item action in " + where);
    }
    this.m_inGuard = false;
    return swallow;
  }

  // For events that carry no key or button (a reply chosen in the messages,
  // unequip requests of the item chooser's slots): while SSF captures input
  // they are dropped, and typing ends (as a click outside the box would).
  public func SwallowActivation(where: String) -> Bool {
    if this.GuardIdle() {
      return false;
    }
    let t: ref<SSFToolbar> = this.CapturingToolbar();
    if !IsDefined(t) {
      return false;
    }
    this.m_inGuard = true;
    t.OnOutsideClick();
    SSFDebug("blocked " + where);
    this.m_inGuard = false;
    return true;
  }

  // For hub hotkeys (map, journal, inventory, perks, crafting, close).
  public func SwallowHotkey(where: String) -> Bool {
    if this.GuardIdle() {
      return false;
    }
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
  return IsDefined(svc) && svc.SwallowPointer(evt, where, true, true);
}

public func SSFGuardPress(evt: ref<inkPointerEvent>, where: String) -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  return IsDefined(svc) && svc.SwallowPointer(evt, where, false, false);
}

// A release callback where Esc is not handled (item tiles, 0.4.9).
public func SSFGuardTileRelease(evt: ref<inkPointerEvent>, where: String) -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  return IsDefined(svc) && svc.SwallowPointer(evt, where, false, true);
}

// Only the focus key and the latch (0.4.9): the item tiles' press and hold,
// which SSF does not guard otherwise.
public func SSFGuardFocusKey(evt: ref<inkPointerEvent>, where: String, keyRelease: Bool) -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  return IsDefined(svc) && svc.GuardFocusKeyOnly(evt, where, keyRelease);
}

public func SSFGuardItem(action: ref<inkActionName>, where: String) -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  return IsDefined(svc) && svc.SwallowItemAction(action, where);
}

public func SSFGuardActivate(where: String) -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  return IsDefined(svc) && svc.SwallowActivation(where);
}

public func SSFGuardHotkey(where: String) -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  return IsDefined(svc) && svc.SwallowHotkey(where);
}
