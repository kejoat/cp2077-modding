// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Adapter: the vehicle call list (DESIGN.md §1 #12, 0.4.3, issue #24). The
// popup that lists V's vehicles (hold the call-vehicle key) is
// VehiclesManagerPopupGameController, a BaseModalListPopupGameController in
// the notifications layer: no mouse cursor, no focusable widget, and its keys
// arrive as player input actions (RegisterInputListener + OnAction):
// popup_moveUp (Q, W, Up, wheel), popup_moveDown (E, S, Down, wheel),
// proceed (F, Enter: call the vehicle), cancel (C, Esc, right mouse),
// OpenPauseMenu (Esc), secondaryAction (R: favourite). Typing straight into
// the list would therefore move, call, close and favourite; a menu-style
// search box cannot get the focus there either.
//
// Input model (decided 0.4.3):
// - A search key (default Insert; Mod Settings keybind, Input Loader action
//   SSFVehicleSearch appended to UINotifications, the context the popup's own
//   actions come from) starts typing. The key is also read from Codeware's raw
//   key event, so it works without Input Loader.
// - While typing, every popup action is swallowed in the popup's OnAction
//   (consumed, release suppressed), and the characters come from Codeware's raw
//   "Input/Key" event (key codes, not the OS layout: letters, digits, space,
//   minus). Up / Down move in the list, Tab / Shift+Tab change the sort,
//   Left / Right the vehicle type, Backspace / Delete edit, Enter ends typing
//   and keeps the search, Esc clears it and ends typing.
// - Typing ends only after the Enter / Esc key was released (plus one timer
//   tick), so its release cannot call a vehicle or close the popup.
// The list itself: SSF swaps the popup's VehiclesManagerDataView for its own
// subclass (same source) before vanilla fills it; FilterItem / SortItem are
// leaf code (issue #20). Default sort = vanilla's (favourites, then name).

module SortSearchFilter

// ---------------------------------------------------------------- pure logic
// Mirrored 1:1 in tests/ssf_ref.py.

public class SSFVehicleRow {
  // lower-cased display name and manufacturer ("quadra")
  public let name: String;
  public let maker: String;
  // name + "\n" + manufacturer: what the search matches
  public let search: String;
  public let isBike: Bool;
  // mounted weapons (the list's "weaponized" icon)
  public let isArmed: Bool;
  public let uid: Uint64;
}

// Sort modes (Mod Settings enum SSFVehicleSortMode): 0 = the game's order
// (forced favourite, favourites, name), 1 name A-Z, 2 name Z-A,
// 3 manufacturer, 4 type (cars, armed, bikes). Ties: name, then the record.
public abstract class SSFVehicleSort {
  public static func Count() -> Int32 = 5;

  public static func Clamp(mode: Int32) -> Int32 {
    if mode < 0 || mode >= SSFVehicleSort.Count() {
      return 0;
    }
    return mode;
  }

  public static func Next(mode: Int32, back: Bool) -> Int32 {
    let m: Int32 = SSFVehicleSort.Clamp(mode);
    if back {
      return (m + SSFVehicleSort.Count() - 1) % SSFVehicleSort.Count();
    }
    return (m + 1) % SSFVehicleSort.Count();
  }

  public static func Label(mode: Int32) -> String {
    if mode == 1 {
      return "Name A-Z";
    }
    if mode == 2 {
      return "Name Z-A";
    }
    if mode == 3 {
      return "Manufacturer";
    }
    if mode == 4 {
      return "Type";
    }
    return "Default order";
  }

  public static func TypeOrder(isBike: Bool, isArmed: Bool) -> Int32 {
    if isBike {
      return 2;
    }
    if isArmed {
      return 1;
    }
    return 0;
  }

  public static func Compare(a: ref<SSFVehicleRow>, b: ref<SSFVehicleRow>, mode: Int32) -> Int32 {
    let c: Int32 = 0;
    if mode == 2 {
      c = SSFCompare.CmpS(b.name, a.name);
    } else {
      if mode == 3 {
        c = SSFCompare.CmpS(a.maker, b.maker);
      } else {
        if mode == 4 {
          c = SSFCompare.CmpI(SSFVehicleSort.TypeOrder(a.isBike, a.isArmed), SSFVehicleSort.TypeOrder(b.isBike, b.isArmed));
          if c == 0 {
            c = SSFCompare.CmpS(a.maker, b.maker);
          }
        }
      }
    }
    if c != 0 {
      return c;
    }
    c = SSFCompare.CmpS(a.name, b.name);
    if c != 0 {
      return c;
    }
    if a.uid < b.uid {
      return -1;
    }
    if b.uid < a.uid {
      return 1;
    }
    return 0;
  }

  public static func Less(a: ref<SSFVehicleRow>, b: ref<SSFVehicleRow>, mode: Int32) -> Bool {
    return SSFVehicleSort.Compare(a, b, mode) < 0;
  }
}

// Type filter: 0 all, 1 cars (everything that is not a bike), 2 bikes,
// 3 armed (mounted weapons).
public abstract class SSFVehicleType {
  public static func Count() -> Int32 = 4;

  public static func Next(filter: Int32, back: Bool) -> Int32 {
    let f: Int32 = filter;
    if f < 0 || f >= SSFVehicleType.Count() {
      f = 0;
    }
    if back {
      return (f + SSFVehicleType.Count() - 1) % SSFVehicleType.Count();
    }
    return (f + 1) % SSFVehicleType.Count();
  }

  public static func Pass(filter: Int32, isBike: Bool, isArmed: Bool) -> Bool {
    if filter == 1 {
      return !isBike;
    }
    if filter == 2 {
      return isBike;
    }
    if filter == 3 {
      return isArmed;
    }
    return true;
  }

  public static func Label(filter: Int32) -> String {
    if filter == 1 {
      return "Cars";
    }
    if filter == 2 {
      return "Bikes";
    }
    if filter == 3 {
      return "Armed";
    }
    return "All types";
  }
}

// Raw key codes (EInputKey = Windows virtual-key codes) to search text.
public abstract class SSFVehicleKeys {
  public static func MaxText() -> Int32 = 40;

  public static func Backspace() -> Int32 = 8;
  public static func Tab() -> Int32 = 9;
  public static func Enter() -> Int32 = 13;
  public static func Escape() -> Int32 = 27;
  public static func Left() -> Int32 = 37;
  public static func Up() -> Int32 = 38;
  public static func Right() -> Int32 = 39;
  public static func Down() -> Int32 = 40;
  public static func Delete() -> Int32 = 46;

  // A-Z (65-90) as lower case, 0-9 (48-57), numpad 0-9 (96-105), space (32),
  // minus (189) and numpad minus (109); everything else types nothing.
  public static func Char(key: Int32) -> String {
    if key >= 65 && key <= 90 {
      return StrMid("abcdefghijklmnopqrstuvwxyz", key - 65, 1);
    }
    if key >= 48 && key <= 57 {
      return IntToString(key - 48);
    }
    if key >= 96 && key <= 105 {
      return IntToString(key - 96);
    }
    if key == 32 {
      return " ";
    }
    if key == 189 || key == 109 {
      return "-";
    }
    return "";
  }

  // Backspace removes the last character (the text is ASCII), Delete clears.
  public static func Edit(text: String, key: Int32) -> String {
    if key == SSFVehicleKeys.Backspace() {
      let n: Int32 = StrLen(text);
      if n > 0 {
        return StrLeft(text, n - 1);
      }
      return text;
    }
    if key == SSFVehicleKeys.Delete() {
      return "";
    }
    let c: String = SSFVehicleKeys.Char(key);
    if StrLen(c) == 0 || StrLen(text) >= SSFVehicleKeys.MaxText() {
      return text;
    }
    return text + c;
  }

  // "IK_F2" -> "F2", "IK_NumPad1" -> "NUM1"
  public static func Label(enumName: String) -> String {
    let s: String = enumName;
    if StrBeginsWith(s, "IK_") {
      s = StrMid(s, 3);
    }
    if StrBeginsWith(s, "NumPad") {
      s = "Num" + StrMid(s, 6);
    }
    if StrLen(s) == 0 {
      return "?";
    }
    return StrUpper(s);
  }
}

// The status line above the list.
public abstract class SSFVehicleText {
  public static func Line(typing: Bool, text: String, sort: Int32, filter: Int32, shown: Int32, total: Int32, key: String) -> String {
    let s: String;
    if typing {
      s = "Search: " + text + "_";
    } else {
      if StrLen(text) > 0 {
        s = "[" + key + "] Search: " + text;
      } else {
        s = "[" + key + "] Search";
      }
    }
    if typing || sort != 0 {
      s += "  |  " + SSFVehicleSort.Label(sort);
      if typing {
        s += " [Tab]";
      }
    }
    if typing || filter != 0 {
      s += "  |  " + SSFVehicleType.Label(filter);
      if typing {
        s += " [Left/Right]";
      }
    }
    if typing || StrLen(text) > 0 || filter != 0 {
      s += "  |  " + IntToString(shown) + " / " + IntToString(total);
    }
    return s;
  }
}

// ---------------------------------------------------------------- query and rows

public class SSFVehicleQuery {
  public let query: ref<SSFQuery>;
  public let sortMode: Int32;
  public let typeFilter: Int32;
  private let m_inHook: Bool;

  public static func Create(sortMode: Int32) -> ref<SSFVehicleQuery> {
    let q: ref<SSFVehicleQuery> = new SSFVehicleQuery();
    q.query = new SSFQuery();
    q.sortMode = SSFVehicleSort.Clamp(sortMode);
    return q;
  }

  public func IsFiltering() -> Bool {
    return this.query.HasSearch() || this.typeFilter != 0;
  }

  public func IsSorting() -> Bool {
    return this.sortMode != 0;
  }

  public func Accept(row: ref<SSFVehicleRow>) -> Bool {
    return SSFVehicleType.Pass(this.typeFilter, row.isBike, row.isArmed) && this.query.MatchText(row.search);
  }

  public func EnterHook() -> Bool {
    if this.m_inHook {
      return false;
    }
    this.m_inHook = true;
    return true;
  }

  public func LeaveHook() {
    this.m_inHook = false;
  }

  public func IsBusy() -> Bool {
    return this.m_inHook;
  }
}

@addField(VehicleListItemData)
public let ssf_vrow: ref<SSFVehicleRow>;

// Row cache, built once per list entry (vanilla builds new entries on every
// open and after a favourite toggle). Only reads records.
public abstract class SSFVehicleRows {
  public static func Get(d: ref<VehicleListItemData>) -> ref<SSFVehicleRow> {
    if !IsDefined(d) {
      return null;
    }
    if !IsDefined(d.ssf_vrow) {
      d.ssf_vrow = SSFVehicleRows.Build(d);
    }
    return d.ssf_vrow;
  }

  public static func Build(d: ref<VehicleListItemData>) -> ref<SSFVehicleRow> {
    let row: ref<SSFVehicleRow> = new SSFVehicleRow();
    row.name = UTF8StrLower(GetLocalizedTextByKey(d.m_displayName));
    let record: ref<Vehicle_Record> = TweakDBInterface.GetVehicleRecord(d.m_data.recordID);
    if IsDefined(record) {
      let maker: wref<VehicleManufacturer_Record> = record.Manufacturer();
      if IsDefined(maker) {
        row.maker = UTF8StrLower(maker.EnumName());
      }
      row.isArmed = SSFVehicleRows.IsArmed(record);
    }
    row.isBike = Equals(d.m_data.vehicleType, gamedataVehicleType.Bike);
    row.search = row.name + "\n" + row.maker;
    row.uid = TDBID.ToNumber(d.m_data.recordID);
    return row;
  }

  // Same test as the list item's "weaponized" icon.
  public static func IsArmed(record: ref<Vehicle_Record>) -> Bool {
    let data: ref<VehicleDataPackage_Record> = record.VehDataPackageHandle();
    if !IsDefined(data) {
      return false;
    }
    let combat: wref<DriverCombatType_Record> = data.DriverCombat();
    if !IsDefined(combat) {
      return false;
    }
    return Equals(combat.Type(), gamedataDriverCombatType.MountedWeapons);
  }
}

// Leaf code (issue #20 rules): both overrides only read the row cache.
public class SSFVehicleDataView extends VehiclesManagerDataView {
  public let ssf_query: ref<SSFVehicleQuery>;

  public func FilterItem(data: ref<IScriptable>) -> Bool {
    let pass: Bool = super.FilterItem(data);
    let q: ref<SSFVehicleQuery> = this.ssf_query;
    if !IsDefined(q) || !pass || !q.IsFiltering() || !q.EnterHook() {
      return pass;
    }
    let row: ref<SSFVehicleRow> = SSFVehicleRows.Get(data as VehicleListItemData);
    let result: Bool = !IsDefined(row) || q.Accept(row);
    q.LeaveHook();
    return result;
  }

  public func SortItem(left: ref<IScriptable>, right: ref<IScriptable>) -> Bool {
    let q: ref<SSFVehicleQuery> = this.ssf_query;
    if IsDefined(q) && q.IsSorting() && q.EnterHook() {
      let a: ref<SSFVehicleRow> = SSFVehicleRows.Get(left as VehicleListItemData);
      let b: ref<SSFVehicleRow> = SSFVehicleRows.Get(right as VehicleListItemData);
      let ok: Bool = IsDefined(a) && IsDefined(b);
      let less: Bool = ok && SSFVehicleSort.Less(a, b, q.sortMode);
      q.LeaveHook();
      if ok {
        return less;
      }
    }
    return super.SortItem(left, right);
  }
}

// ---------------------------------------------------------------- search mode

// One per open popup (field ssf_vsearch). Lives on the UI thread: the popup's
// OnAction (input dispatch), Codeware's Input/Key event (input dispatch) and
// an ink animation timer. Never writes Mod Settings.
public class SSFVehicleSearch {
  private let m_popup: wref<VehiclesManagerPopupGameController>;
  private let m_view: wref<SSFVehicleDataView>;
  private let m_source: wref<ScriptableDataSource>;
  private let m_query: ref<SSFVehicleQuery>;
  private let m_line: wref<inkText>;
  private let m_timer: wref<inkRectangle>;
  private let m_endProxy: ref<inkAnimProxy>;
  private let m_text: String;
  // 0 idle, 1 typing, 2 ending (typing is over, but the Enter / Esc key that
  // ended it may still be down: popup actions are still swallowed)
  private let m_state: Int32;
  private let m_endKey: Int32;
  private let m_endReleased: Bool;
  private let m_endGrace: Bool;
  private let m_endTicks: Int32;
  private let m_searchKey: Int32;
  private let m_keyLabel: String;
  private let m_attached: Bool;
  private let m_keyHook: Bool;
  private let m_applying: Bool;
  private let m_rememberSort: Bool;

  // Ending: one tick after the key's release, at most EndMaxTicks ticks.
  public static func EndTick() -> Float = 0.1;
  public static func EndMaxTicks() -> Int32 = 20;
  // Placement in the popup's containerRoot (1640 x 840): between the top bar
  // (y 32-109) and the list (top 165), right-aligned with the list.
  public static func LineTop() -> Float = 112.0;
  public static func LineRight() -> Float = 10.0;
  public static func FontSize() -> Int32 = 34;

  public static func Create(popup: ref<VehiclesManagerPopupGameController>, view: ref<SSFVehicleDataView>,
    source: ref<ScriptableDataSource>, s: ref<SSFSettings>) -> ref<SSFVehicleSearch> {
    let search: ref<SSFVehicleSearch> = new SSFVehicleSearch();
    search.m_popup = popup;
    search.m_view = view;
    search.m_source = source;
    search.m_query = view.ssf_query;
    search.m_searchKey = EnumInt(s.ssfVehicleSearchKey);
    search.m_keyLabel = SSFVehicleKeys.Label(EnumValueToString("EInputKey", Cast<Int64>(EnumInt(s.ssfVehicleSearchKey))));
    search.m_rememberSort = s.rememberSort;
    return search;
  }

  public func IsTyping() -> Bool {
    return this.m_state == 1;
  }

  public func IsCapturing() -> Bool {
    return this.m_state != 0;
  }

  public func IsEmpty() -> Bool {
    return IsDefined(this.m_view) && this.m_view.Size() == 0u;
  }

  // After vanilla's OnPlayerAttach: the status line, the timer widget and the
  // raw key event. Without a parent the search still works (no line).
  public func Attach(parent: wref<inkCompoundWidget>) {
    if this.m_attached {
      return;
    }
    if IsDefined(parent) {
      let p: ref<inkCompoundWidget> = parent;
      let line: ref<inkText> = SSFInk.Text(p, "", SSFVehicleSearch.FontSize(), n"MainColors.Blue");
      line.SetName(n"ssf_vehicle_search");
      line.SetAnchor(inkEAnchor.TopRight);
      line.SetAnchorPoint(Vector2(1.0, 0.0));
      line.SetHAlign(inkEHorizontalAlign.Right);
      line.SetMargin(inkMargin(0.0, SSFVehicleSearch.LineTop(), SSFVehicleSearch.LineRight(), 0.0));
      this.m_line = line;
      let timer: ref<inkRectangle> = new inkRectangle();
      timer.SetName(n"ssf_vehicle_timer");
      timer.SetSize(Vector2(0.0, 0.0));
      timer.SetOpacity(0.0);
      timer.SetInteractive(false);
      timer.Reparent(p, -1);
      this.m_timer = timer;
    }
    let cs: ref<CallbackSystem> = GameInstance.GetCallbackSystem();
    if IsDefined(cs) {
      cs.RegisterCallback(n"Input/Key", this, n"OnKeyInput");
      this.m_keyHook = true;
    }
    this.m_attached = true;
    this.UpdateLine();
    SSFDebug("vehicles: attached, search key " + this.m_keyLabel + ", sort " + SSFVehicleSort.Label(this.m_query.sortMode)
      + (IsDefined(parent) ? "" : ", no status line (layout not recognised)"));
  }

  // From the popup's CleanVirtualList (its OnUninitialize).
  public func Detach() {
    if !this.m_attached {
      return;
    }
    this.m_attached = false;
    this.m_state = 0;
    this.StopTimer();
    if this.m_keyHook {
      let cs: ref<CallbackSystem> = GameInstance.GetCallbackSystem();
      if IsDefined(cs) {
        cs.UnregisterCallback(n"Input/Key", this, n"OnKeyInput");
      }
      this.m_keyHook = false;
    }
    SSFDebug("vehicles: detached");
  }

  // ------------------------------------------------------------ input

  // The popup's OnAction (first statement of the wrap). True = swallowed.
  public func OnPopupAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
    if !this.m_attached {
      return false;
    }
    let name: CName = ListenerAction.GetName(action);
    let type: gameinputActionType = ListenerAction.GetType(action);
    if Equals(name, n"SSFVehicleSearch") {
      if this.m_state == 0 && Equals(type, gameinputActionType.BUTTON_PRESSED) {
        this.Open();
      }
      ListenerActionConsumer.Consume(consumer);
      return true;
    }
    if this.m_state != 0 {
      if Equals(type, gameinputActionType.BUTTON_PRESSED) {
        ListenerActionConsumer.DontSendReleaseEvent(consumer);
      }
      ListenerActionConsumer.Consume(consumer);
      return true;
    }
    // Nothing listed (the search or the type matched nothing): the selection
    // the list still reports is a hidden vehicle; do not call or favourite it.
    if this.IsEmpty() && (Equals(name, n"proceed") || Equals(name, n"touch_popup") || Equals(name, n"secondaryAction")) {
      ListenerActionConsumer.Consume(consumer);
      return true;
    }
    return false;
  }

  // Codeware raw key event (every key, whatever the input context).
  protected cb func OnKeyInput(evt: ref<KeyInputEvent>) -> Bool {
    if !this.m_attached || !IsDefined(evt) {
      return false;
    }
    let key: Int32 = EnumInt(evt.GetKey());
    let act: EInputAction = evt.GetAction();
    if this.m_state == 0 {
      if Equals(act, EInputAction.IACT_Press) && key == this.m_searchKey {
        this.Open();
      }
      return false;
    }
    if this.m_state == 2 {
      if Equals(act, EInputAction.IACT_Release) && key == this.m_endKey {
        this.m_endReleased = true;
      }
      return false;
    }
    if !Equals(act, EInputAction.IACT_Press) {
      return false;
    }
    if key == SSFVehicleKeys.Enter() {
      this.BeginEnd(key, false);
      return false;
    }
    if key == SSFVehicleKeys.Escape() {
      this.BeginEnd(key, true);
      return false;
    }
    if key == SSFVehicleKeys.Up() || key == SSFVehicleKeys.Down() {
      if IsDefined(this.m_popup) {
        this.m_popup.SSFNavigate(key == SSFVehicleKeys.Down());
      }
      return false;
    }
    if key == SSFVehicleKeys.Tab() {
      this.SetSort(SSFVehicleSort.Next(this.m_query.sortMode, evt.IsShiftDown()));
      return false;
    }
    if key == SSFVehicleKeys.Left() || key == SSFVehicleKeys.Right() {
      this.SetType(SSFVehicleType.Next(this.m_query.typeFilter, key == SSFVehicleKeys.Left()));
      return false;
    }
    let next: String = SSFVehicleKeys.Edit(this.m_text, key);
    if NotEquals(next, this.m_text) {
      this.m_text = next;
      this.ApplyText();
    }
    return false;
  }

  private func Open() {
    this.m_state = 1;
    this.m_endKey = 0;
    this.StopTimer();
    this.UpdateLine();
    SSFDebug("vehicles: typing");
  }

  // Enter keeps the search, Esc clears it. Popup actions stay swallowed until
  // the key is up again.
  private func BeginEnd(key: Int32, clear: Bool) {
    this.m_state = 2;
    this.m_endKey = key;
    this.m_endReleased = false;
    this.m_endGrace = false;
    this.m_endTicks = 0;
    if clear && StrLen(this.m_text) > 0 {
      this.m_text = "";
      this.ApplyText();
    }
    this.UpdateLine();
    this.StartTimer(this.m_timer, SSFVehicleSearch.EndTick(), n"OnEndTick");
  }

  protected cb func OnEndTick(proxy: ref<inkAnimProxy>) -> Bool {
    this.m_endProxy = null;
    if !this.m_attached || this.m_state != 2 {
      return true;
    }
    this.m_endTicks += 1;
    if this.m_endReleased {
      if this.m_endGrace {
        this.Finish();
        return true;
      }
      this.m_endGrace = true;
    }
    if this.m_endTicks >= SSFVehicleSearch.EndMaxTicks() {
      this.Finish();
      return true;
    }
    this.StartTimer(this.m_timer, SSFVehicleSearch.EndTick(), n"OnEndTick");
    return true;
  }

  private func Finish() {
    this.m_state = 0;
    this.UpdateLine();
    SSFDebug("vehicles: typing ended, search '" + this.m_text + "'");
  }

  // ------------------------------------------------------------ list

  private func ApplyText() {
    if this.m_query.query.SetText(this.m_text) {
      this.ApplyFilter();
    }
  }

  private func SetType(filter: Int32) {
    if filter != this.m_query.typeFilter {
      this.m_query.typeFilter = filter;
      this.ApplyFilter();
    }
  }

  private func SetSort(mode: Int32) {
    if mode == this.m_query.sortMode {
      return;
    }
    this.m_query.sortMode = mode;
    let svc: ref<SSFService> = SSFService.Get();
    if IsDefined(svc) && this.m_rememberSort {
      svc.RememberVehicleSort(mode);
    }
    let view: ref<SSFVehicleDataView> = this.m_view;
    if !IsDefined(view) || this.m_applying || this.m_query.IsBusy() {
      return;
    }
    this.m_applying = true;
    if !view.IsSortingEnabled() {
      view.EnableSorting();
    }
    view.Sort();
    this.m_applying = false;
    this.AfterChange();
  }

  private func ApplyFilter() {
    let view: ref<SSFVehicleDataView> = this.m_view;
    if !IsDefined(view) || this.m_applying || this.m_query.IsBusy() {
      return;
    }
    this.m_applying = true;
    view.Filter();
    this.m_applying = false;
    this.AfterChange();
  }

  private func AfterChange() {
    if IsDefined(this.m_popup) {
      this.m_popup.SSFSelectFirst();
    }
    this.UpdateLine();
  }

  private func UpdateLine() {
    let line: ref<inkText> = this.m_line;
    if !IsDefined(line) {
      return;
    }
    let shown: Int32 = 0;
    let total: Int32 = 0;
    if IsDefined(this.m_view) {
      shown = Cast<Int32>(this.m_view.Size());
    }
    if IsDefined(this.m_source) {
      total = Cast<Int32>(this.m_source.GetArraySize());
    }
    line.SetText(SSFVehicleText.Line(this.IsTyping(), this.m_text, this.m_query.sortMode, this.m_query.typeFilter, shown, total,
      this.m_keyLabel));
    line.SetOpacity(this.IsTyping() ? 1.0 : 0.75);
  }

  // ------------------------------------------------------------ timer

  private func StartTimer(target: wref<inkRectangle>, duration: Float, callback: CName) {
    this.StopTimer();
    if !IsDefined(target) {
      // no timer widget: end at once (the release may then reach the popup)
      this.Finish();
      return;
    }
    let anim: ref<inkAnimTransparency> = new inkAnimTransparency();
    anim.SetStartTransparency(0.0);
    anim.SetEndTransparency(0.0);
    anim.SetDuration(MaxF(duration, 0.05));
    let def: ref<inkAnimDef> = new inkAnimDef();
    def.AddInterpolator(anim);
    let proxy: ref<inkAnimProxy> = target.PlayAnimation(def);
    if IsDefined(proxy) {
      proxy.RegisterToCallback(inkanimEventType.OnFinish, this, callback);
    }
    this.m_endProxy = proxy;
  }

  private func StopTimer() {
    if IsDefined(this.m_endProxy) {
      this.m_endProxy.UnregisterFromCallback(inkanimEventType.OnFinish, this, n"OnEndTick");
      this.m_endProxy.Stop();
      this.m_endProxy = null;
    }
  }
}

// ---------------------------------------------------------------- popup hooks

@addField(VehiclesManagerPopupGameController)
public let ssf_vsearch: ref<SSFVehicleSearch>;

// Runs inside the popup's OnInitialize, before vanilla fills the list
// (SetupData in OnPlayerAttach), so the first sort already uses SSF's mode and
// vanilla's SelectActiveVehicle finds the active vehicle at its sorted index.
// Safe start: IsViewActive arms SSF only in a running game.
@wrapMethod(VehiclesManagerPopupGameController)
protected func SetupVirtualList() {
  wrappedMethod();
  let svc: ref<SSFService> = SSFService.Get();
  if IsDefined(svc) && svc.IsViewActive(SSFViewKind.Vehicles) && svc.BeginSetup() {
    let view: ref<SSFVehicleDataView> = this.SSFSwapVehicleView(svc.VehicleSort());
    if IsDefined(view) {
      this.ssf_vsearch = SSFVehicleSearch.Create(this, view, this.m_dataSource, svc.GetSettings());
    }
    svc.EndSetup();
  }
}

@addMethod(VehiclesManagerPopupGameController)
private final func SSFSwapVehicleView(sortMode: Int32) -> ref<SSFVehicleDataView> {
  let current: ref<SSFVehicleDataView> = this.m_dataView as SSFVehicleDataView;
  if IsDefined(current) {
    return current;
  }
  let old: ref<VehiclesManagerDataView> = this.m_dataView;
  if !IsDefined(old) || !IsDefined(this.m_dataSource) || !IsDefined(this.m_listController) {
    return null;
  }
  let view: ref<SSFVehicleDataView> = new SSFVehicleDataView();
  view.ssf_query = SSFVehicleQuery.Create(sortMode);
  view.SetSource(this.m_dataSource);
  if old.IsSortingEnabled() {
    view.EnableSorting();
  } else {
    view.DisableSorting();
  }
  this.m_listController.SetSource(view);
  old.SetSource(null);
  this.m_dataView = view;
  return view;
}

// After vanilla (data filled, listeners registered): our action and the line.
@wrapMethod(VehiclesManagerPopupGameController)
protected cb func OnPlayerAttach(player: ref<GameObject>) -> Bool {
  let result: Bool = wrappedMethod(player);
  let search: ref<SSFVehicleSearch> = this.ssf_vsearch;
  if IsDefined(search) && IsDefined(player) {
    player.RegisterInputListener(this, n"SSFVehicleSearch");
    search.Attach(this.SSFLineParent());
  }
  return result;
}

@addMethod(VehiclesManagerPopupGameController)
private final func SSFLineParent() -> wref<inkCompoundWidget> {
  if IsDefined(this.m_listController) {
    let found: wref<inkCompoundWidget> = SSFLayout.FindAncestor(this.m_listController.GetRootWidget(), n"containerRoot", 12);
    if IsDefined(found) {
      return found;
    }
  }
  return null;
}

// Vanilla's OnUninitialize calls CleanVirtualList; detach first.
@wrapMethod(VehiclesManagerPopupGameController)
protected func CleanVirtualList() {
  let search: ref<SSFVehicleSearch> = this.ssf_vsearch;
  if IsDefined(search) {
    search.Detach();
    this.ssf_vsearch = null;
  }
  wrappedMethod();
}

// While typing every popup action is swallowed (move, call, close,
// favourite, pause); with an empty list, calling and favouriting are.
@wrapMethod(VehiclesManagerPopupGameController)
protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
  let search: ref<SSFVehicleSearch> = this.ssf_vsearch;
  if IsDefined(search) && search.OnPopupAction(action, consumer) {
    return true;
  }
  return wrappedMethod(action, consumer);
}

// Vanilla reads the selected entry without a null check.
@wrapMethod(VehiclesManagerPopupGameController)
protected func Select(previous: ref<inkVirtualCompoundItemController>, next: ref<inkVirtualCompoundItemController>) {
  if IsDefined(this.ssf_vsearch) {
    let item: ref<VehiclesManagerListItemController> = next as VehiclesManagerListItemController;
    if !IsDefined(item) || !IsDefined(item.GetVehicleData()) {
      return;
    }
  }
  wrappedMethod(previous, next);
}

@addMethod(VehiclesManagerPopupGameController)
public final func SSFSelectFirst() {
  if IsDefined(this.m_listController) && IsDefined(this.m_dataView) && this.m_dataView.Size() > 0u {
    this.m_listController.SelectItem(0u);
    this.m_listController.ScrollToIndex(0u);
  }
}

@addMethod(VehiclesManagerPopupGameController)
public final func SSFNavigate(down: Bool) {
  if IsDefined(this.m_listController) && IsDefined(this.m_dataView) && this.m_dataView.Size() > 0u {
    if down {
      this.m_listController.Navigate(inkDiscreteNavigationDirection.Down);
    } else {
      this.m_listController.Navigate(inkDiscreteNavigationDirection.Up);
    }
  }
}
