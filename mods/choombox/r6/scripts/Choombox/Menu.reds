// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// The Choombox menu (DESIGN.md §5, decision 4): a native-looking Codeware
// InGamePopup, medium size and centred. The game pauses while it is open
// (time dilation 0, as vanilla tutorial popups do); the radio keeps playing
// [unverified]. Content:
//   - now playing, mode switch, skip, scroll buttons
//   - one row per dial station (click = expand/collapse its tracks, - / + =
//     station weight 0..10 for cross-station shuffle, TUNE = switch to it)
//   - track rows (click the title = play now, ON | VIP | OFF = track state)
// Mouse, mouse wheel, keyboard and gamepad: up/down select a row, left/right
// change the state or weight, confirm = expand or play, back = close.
// The list is drawn into a fixed set of rows (a window over all entries), so
// no virtual list or scroll area is needed.

module Choombox

import Codeware.UI.*

// One clickable box (canvas + background + centred text) or a plain label.
public class CBXButton extends IScriptable {
  public let menu: wref<CBXMenu>;
  public let slot: Int32;
  public let action: Int32;
  public let root: wref<inkCanvas>;
  public let bg: wref<inkRectangle>;
  public let label: wref<inkText>;
  public let hovered: Bool;
  public let baseColor: HDRColor;
  public let baseOpacity: Float;

  public func SetLook(color: HDRColor, opacity: Float) {
    this.baseColor = color;
    this.baseOpacity = opacity;
    this.Update();
  }

  public func Update() {
    if IsDefined(this.bg) {
      this.bg.SetTintColor(this.baseColor);
      this.bg.SetOpacity(this.hovered ? MinF(this.baseOpacity + 0.3, 1.0) : this.baseOpacity);
    }
  }

  protected cb func OnRelease(evt: ref<inkPointerEvent>) -> Bool {
    if evt.IsAction(n"click") && IsDefined(this.menu) {
      this.menu.OnButton(this.slot, this.action);
      evt.Handle();
    }
    return false;
  }

  protected cb func OnHoverOver(evt: ref<inkPointerEvent>) -> Bool {
    this.hovered = true;
    this.Update();
    if IsDefined(this.menu) && this.slot >= 0 {
      this.menu.OnRowHover(this.slot);
    }
    return false;
  }

  protected cb func OnHoverOut(evt: ref<inkPointerEvent>) -> Bool {
    this.hovered = false;
    this.Update();
    return false;
  }
}

public class CBXMenuRow extends IScriptable {
  public let root: wref<inkCanvas>;
  public let bg: wref<inkRectangle>;
  public let title: ref<CBXButton>;
  public let summary: wref<inkText>;
  public let minus: ref<CBXButton>;
  public let weight: wref<inkText>;
  public let plus: ref<CBXButton>;
  public let tune: ref<CBXButton>;
  public let on: ref<CBXButton>;
  public let vip: ref<CBXButton>;
  public let off: ref<CBXButton>;
}

public class CBXMenu extends InGamePopup {
  private let m_system: wref<CBXSystem>;
  private let m_service: wref<CBXService>;
  private let m_body: wref<inkCanvas>;
  private let m_nowPlaying: wref<inkText>;
  private let m_mode: ref<CBXButton>;
  private let m_skip: ref<CBXButton>;
  private let m_up: ref<CBXButton>;
  private let m_down: ref<CBXButton>;
  private let m_position: wref<inkText>;
  private let m_rows: array<ref<CBXMenuRow>>;
  // Flat list: kind 0 = station (ref = station index), 1 = track (track index).
  private let m_kind: array<Int32>;
  private let m_ref: array<Int32>;
  private let m_expanded: array<Bool>;
  private let m_offset: Int32;
  private let m_cursor: Int32;
  private let m_closedNotified: Bool;
  // Engine time of the last mouse click on a button: a confirm action right
  // after it is the same click and is ignored.
  private let m_lastClick: Float;

  public static func Create(system: ref<CBXSystem>) -> ref<CBXMenu> {
    let menu: ref<CBXMenu> = new CBXMenu();
    menu.m_system = system;
    menu.m_service = system.Service();
    return menu;
  }

  public static func VisibleRows() -> Int32 {
    return 15;
  }

  public static func RowHeight() -> Float {
    return 62.0;
  }

  public static func Width() -> Float {
    return 1700.0;
  }

  public static func Height() -> Float {
    return 1460.0;
  }

  public func UseCursor() -> Bool {
    return true;
  }

  // ------------------------------------------------------------ layout

  protected func CreateContainer() {
    let container: ref<inkCanvas> = new inkCanvas();
    container.SetName(n"container");
    container.SetAnchor(inkEAnchor.Centered);
    container.SetAnchorPoint(Vector2(0.5, 0.5));
    container.SetSize(Vector2(CBXMenu.Width(), CBXMenu.Height()));
    container.Reparent(this.GetRootCompoundWidget());
    this.m_container = container;
    this.SetContainerWidget(container);
  }

  protected cb func OnCreate() {
    super.OnCreate();
    let header: ref<InGamePopupHeader> = InGamePopupHeader.Create();
    header.SetTitle("CHOOMBOX");
    header.SetFluffRight("RADIO");
    header.Reparent(this);
    let footer: ref<InGamePopupFooter> = InGamePopupFooter.Create();
    footer.Reparent(this);

    let panel: ref<inkRectangle> = new inkRectangle();
    panel.SetName(n"panel");
    panel.SetAnchor(inkEAnchor.Fill);
    panel.SetMargin(inkMargin(76.0, 135.0, 76.0, 118.0));
    panel.SetTintColor(ThemeColors.BlackPearl());
    panel.SetOpacity(0.92);
    panel.Reparent(this.m_container);

    let body: ref<inkCanvas> = new inkCanvas();
    body.SetName(n"body");
    body.SetAnchor(inkEAnchor.Fill);
    body.SetMargin(inkMargin(96.0, 150.0, 96.0, 130.0));
    body.Reparent(this.m_container);
    this.m_body = body;

    let now: ref<inkText> = this.MakeText(body, "", 40, 0.0, 0.0, ThemeColors.ElectricBlue());
    this.m_nowPlaying = now;
    this.m_mode = this.MakeButton(body, -1, 20, "", 0.0, 64.0, 520.0, 56.0);
    this.m_skip = this.MakeButton(body, -1, 21, "NEXT TRACK", 540.0, 64.0, 260.0, 56.0);
    this.m_up = this.MakeButton(body, -1, 22, "UP", 820.0, 64.0, 130.0, 56.0);
    this.m_down = this.MakeButton(body, -1, 23, "DOWN", 960.0, 64.0, 130.0, 56.0);
    this.m_position = this.MakeText(body, "", 30, 1110.0, 74.0, ThemeColors.ElectricBlue());

    let i: Int32 = 0;
    while i < CBXMenu.VisibleRows() {
      ArrayPush(this.m_rows, this.MakeRow(body, i, 140.0 + Cast<Float>(i) * CBXMenu.RowHeight()));
      i += 1;
    }
    this.InitEntries();
  }

  private func MakeText(parent: ref<inkCompoundWidget>, text: String, size: Int32, x: Float, y: Float, color: HDRColor) -> ref<inkText> {
    let t: ref<inkText> = new inkText();
    t.SetFontFamily("base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily");
    t.SetFontStyle(n"Medium");
    t.SetFontSize(size);
    t.SetTintColor(color);
    t.SetAnchor(inkEAnchor.TopLeft);
    t.SetMargin(inkMargin(x, y, 0.0, 0.0));
    t.SetFitToContent(true);
    t.SetText(text);
    t.Reparent(parent);
    return t;
  }

  private func MakeButton(parent: ref<inkCompoundWidget>, slot: Int32, action: Int32, text: String, x: Float, y: Float, w: Float, h: Float) -> ref<CBXButton> {
    let b: ref<CBXButton> = new CBXButton();
    b.menu = this;
    b.slot = slot;
    b.action = action;
    let root: ref<inkCanvas> = new inkCanvas();
    root.SetAnchor(inkEAnchor.TopLeft);
    root.SetMargin(inkMargin(x, y, 0.0, 0.0));
    root.SetSize(Vector2(w, h));
    root.SetInteractive(true);
    root.Reparent(parent);
    let bg: ref<inkRectangle> = new inkRectangle();
    bg.SetAnchor(inkEAnchor.Fill);
    bg.Reparent(root);
    let label: ref<inkText> = new inkText();
    label.SetFontFamily("base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily");
    label.SetFontStyle(n"Medium");
    label.SetFontSize(34);
    label.SetTintColor(ThemeColors.PureWhite());
    label.SetAnchor(inkEAnchor.Centered);
    label.SetAnchorPoint(Vector2(0.5, 0.5));
    label.SetFitToContent(true);
    label.SetText(text);
    label.Reparent(root);
    b.root = root;
    b.bg = bg;
    b.label = label;
    b.SetLook(ThemeColors.RedOxide(), 0.6);
    root.RegisterToCallback(n"OnRelease", b, n"OnRelease");
    root.RegisterToCallback(n"OnHoverOver", b, n"OnHoverOver");
    root.RegisterToCallback(n"OnHoverOut", b, n"OnHoverOut");
    return b;
  }

  private func MakeRow(parent: ref<inkCompoundWidget>, slot: Int32, y: Float) -> ref<CBXMenuRow> {
    let row: ref<CBXMenuRow> = new CBXMenuRow();
    let root: ref<inkCanvas> = new inkCanvas();
    root.SetAnchor(inkEAnchor.TopFillHorizontaly);
    root.SetMargin(inkMargin(0.0, y, 0.0, 0.0));
    root.SetSize(Vector2(CBXMenu.Width() - 192.0, CBXMenu.RowHeight() - 6.0));
    root.Reparent(parent);
    let bg: ref<inkRectangle> = new inkRectangle();
    bg.SetAnchor(inkEAnchor.Fill);
    bg.SetTintColor(ThemeColors.RedOxide());
    bg.SetOpacity(0.0);
    bg.Reparent(root);
    row.root = root;
    row.bg = bg;
    // Title: a wide transparent button.
    row.title = this.MakeButton(root, slot, 1, "", 0.0, 0.0, 820.0, 56.0);
    row.title.label.SetAnchor(inkEAnchor.CenterLeft);
    row.title.label.SetAnchorPoint(Vector2(0.0, 0.5));
    row.title.label.SetMargin(inkMargin(16.0, 0.0, 0.0, 0.0));
    row.title.label.SetFontSize(36);
    row.title.SetLook(ThemeColors.RedOxide(), 0.0);
    row.summary = this.MakeText(root, "", 28, 840.0, 12.0, ThemeColors.ElectricBlue());
    row.minus = this.MakeButton(root, slot, 2, "-", 1080.0, 0.0, 56.0, 56.0);
    row.weight = this.MakeText(root, "", 34, 1150.0, 8.0, ThemeColors.Dandelion());
    row.plus = this.MakeButton(root, slot, 3, "+", 1200.0, 0.0, 56.0, 56.0);
    row.tune = this.MakeButton(root, slot, 4, "TUNE", 1280.0, 0.0, 220.0, 56.0);
    row.on = this.MakeButton(root, slot, 10, "ON", 1080.0, 0.0, 130.0, 56.0);
    row.vip = this.MakeButton(root, slot, 11, "VIP", 1225.0, 0.0, 130.0, 56.0);
    row.off = this.MakeButton(root, slot, 12, "OFF", 1370.0, 0.0, 130.0, 56.0);
    return row;
  }

  // ------------------------------------------------------------ lifecycle

  protected cb func OnAttach() {
    super.OnAttach();
    this.RegisterToGlobalInputCallback(n"OnPostOnRelative", this, n"OnRelativeInput");
    if IsDefined(this.m_system) {
      this.m_system.OnMenuShown();
    }
    this.Refresh();
  }

  protected cb func OnDetach() {
    this.UnregisterFromGlobalInputCallback(n"OnPostOnRelative", this, n"OnRelativeInput");
    super.OnDetach();
    this.NotifyClosed();
  }

  protected cb func OnUninitialize() {
    super.OnUninitialize();
    this.NotifyClosed();
  }

  private func NotifyClosed() {
    if !this.m_closedNotified {
      this.m_closedNotified = true;
      if IsDefined(this.m_system) {
        this.m_system.OnMenuClosed();
      }
    }
  }

  // Pause instead of the slow motion InGamePopup uses (decision 4).
  protected func SetTimeDilation() {
    GameInstance.GetTimeSystem(this.GetGame()).SetTimeDilation(n"ChoomboxMenu", 0.0);
  }

  protected func ResetTimeDilation() {
    GameInstance.GetTimeSystem(this.GetGame()).UnsetTimeDilation(n"ChoomboxMenu");
  }

  // ------------------------------------------------------------ entries

  private func Catalog() -> ref<CBXCatalog> {
    return this.m_service.GetCatalog();
  }

  private func InitEntries() {
    if !IsDefined(this.m_service) {
      return;
    }
    let catalog: ref<CBXCatalog> = this.Catalog();
    ArrayClear(this.m_expanded);
    let n: Int32 = ArraySize(catalog.stations);
    while ArraySize(this.m_expanded) < n {
      ArrayPush(this.m_expanded, false);
    }
    // Open the station that is playing and put the cursor on it.
    let state: ref<CBXReceiverState> = this.m_system.CurrentState();
    let current: ref<CBXStation> = state.IsOn() ? catalog.GetStationByEnum(state.stationEnum) : null;
    if IsDefined(current) {
      this.m_expanded[current.index] = true;
    }
    this.RebuildEntries();
    if IsDefined(current) {
      let i: Int32 = 0;
      while i < ArraySize(this.m_kind) {
        if this.m_kind[i] == 0 && this.m_ref[i] == current.index {
          this.m_cursor = i;
          this.m_offset = i;
        }
        i += 1;
      }
    }
    this.ClampOffset();
  }

  private func RebuildEntries() {
    ArrayClear(this.m_kind);
    ArrayClear(this.m_ref);
    let catalog: ref<CBXCatalog> = this.Catalog();
    for st in catalog.stations {
      ArrayPush(this.m_kind, 0);
      ArrayPush(this.m_ref, st.index);
      if this.m_expanded[st.index] {
        for idx in st.tracks {
          ArrayPush(this.m_kind, 1);
          ArrayPush(this.m_ref, idx);
        }
      }
    }
    this.m_cursor = Min(Max(this.m_cursor, 0), ArraySize(this.m_kind) - 1);
  }

  private func ClampOffset() {
    let maxOffset: Int32 = Max(0, ArraySize(this.m_kind) - CBXMenu.VisibleRows());
    this.m_offset = Min(Max(this.m_offset, 0), maxOffset);
  }

  private func EnsureCursorVisible() {
    if this.m_cursor < this.m_offset {
      this.m_offset = this.m_cursor;
    } else if this.m_cursor >= this.m_offset + CBXMenu.VisibleRows() {
      this.m_offset = this.m_cursor - CBXMenu.VisibleRows() + 1;
    }
    this.ClampOffset();
  }

  // ------------------------------------------------------------ drawing

  public func Refresh() {
    if !IsDefined(this.m_body) || !IsDefined(this.m_service) {
      return;
    }
    this.RefreshNowPlaying();
    let s: ref<CBXSettings> = this.m_service.GetSettings();
    this.m_mode.label.SetText("MODE: " + CBXMenu.ModeLabel(s.mode));
    let total: Int32 = ArraySize(this.m_kind);
    let last: Int32 = Min(this.m_offset + CBXMenu.VisibleRows(), total);
    this.m_position.SetText(IntToString(this.m_offset + 1) + "-" + IntToString(last) + " / " + IntToString(total));
    let i: Int32 = 0;
    while i < ArraySize(this.m_rows) {
      this.DrawRow(this.m_rows[i], this.m_offset + i);
      i += 1;
    }
  }

  public func RefreshNowPlaying() {
    if !IsDefined(this.m_nowPlaying) || !IsDefined(this.m_system) {
      return;
    }
    let state: ref<CBXReceiverState> = this.m_system.CurrentState();
    if !state.IsOn() {
      this.m_nowPlaying.SetText("RADIO OFF  -  pick a station with TUNE or click a track");
      return;
    }
    let catalog: ref<CBXCatalog> = this.Catalog();
    let st: ref<CBXStation> = catalog.GetStationByEnum(state.stationEnum);
    let t: ref<CBXTrack> = catalog.FindTrack(state.trackName, this.m_service.GetSettings());
    let stationName: String = IsDefined(st) ? st.displayName : NameToString(state.audioName);
    let receiver: String = Equals(state.kind, CBXReceiverKind.Vehicle) ? "CAR" : "RADIOPORT";
    this.m_nowPlaying.SetText(receiver + "  |  " + stationName + "  |  " + (IsDefined(t) ? t.title : "(between songs)"));
  }

  public static func ModeLabel(mode: CBXMode) -> String {
    switch mode {
      case CBXMode.StationShuffle:
        return "STATION SHUFFLE";
      case CBXMode.CrossStation:
        return "CROSS-STATION SHUFFLE";
      default:
        return "VANILLA";
    }
  }

  private func DrawRow(row: ref<CBXMenuRow>, entry: Int32) {
    if entry < 0 || entry >= ArraySize(this.m_kind) {
      row.root.SetVisible(false);
      return;
    }
    row.root.SetVisible(true);
    row.bg.SetOpacity(entry == this.m_cursor ? 0.45 : 0.0);
    let catalog: ref<CBXCatalog> = this.Catalog();
    let state: ref<CBXReceiverState> = this.m_system.CurrentState();
    let isStation: Bool = this.m_kind[entry] == 0;
    row.summary.SetVisible(isStation);
    row.minus.root.SetVisible(isStation);
    row.weight.SetVisible(isStation);
    row.plus.root.SetVisible(isStation);
    row.tune.root.SetVisible(isStation);
    row.on.root.SetVisible(!isStation);
    row.vip.root.SetVisible(!isStation);
    row.off.root.SetVisible(!isStation);
    if isStation {
      let st: ref<CBXStation> = catalog.stations[this.m_ref[entry]];
      let playing: Bool = state.IsOn() && state.stationEnum == st.enumIndex;
      row.title.label.SetText((this.m_expanded[st.index] ? "v  " : ">  ") + StrUpper(st.displayName) + (playing ? "   (playing)" : ""));
      row.title.label.SetTintColor(playing ? ThemeColors.ElectricBlue() : ThemeColors.Bittersweet());
      let on: Int32;
      let vip: Int32;
      let off: Int32;
      catalog.CountStates(st, on, vip, off);
      row.summary.SetText(IntToString(on) + " on  " + IntToString(vip) + " VIP  " + IntToString(off) + " off");
      row.weight.SetText(IntToString(st.weight));
    } else {
      let t: ref<CBXTrack> = catalog.tracks[this.m_ref[entry]];
      let current: ref<CBXTrack> = catalog.FindTrack(state.trackName, this.m_service.GetSettings());
      let playing: Bool = IsDefined(current) && current.index == t.index;
      let locked: Bool = t.gated && !t.seenNatural;
      row.title.label.SetText("      " + t.title + (locked ? "  (locked)" : "") + (playing ? "   <<" : ""));
      row.title.label.SetTintColor(playing ? ThemeColors.ElectricBlue() : ThemeColors.PureWhite());
      let st: CBXTrackState = t.state;
      row.on.SetLook(Equals(st, CBXTrackState.On) ? ThemeColors.LightGreen() : ThemeColors.RedOxide(), Equals(st, CBXTrackState.On) ? 0.55 : 0.35);
      row.vip.SetLook(Equals(st, CBXTrackState.Vip) ? ThemeColors.Dandelion() : ThemeColors.RedOxide(), Equals(st, CBXTrackState.Vip) ? 0.55 : 0.35);
      row.off.SetLook(Equals(st, CBXTrackState.Off) ? ThemeColors.Bittersweet() : ThemeColors.RedOxide(), Equals(st, CBXTrackState.Off) ? 0.55 : 0.35);
    }
  }

  // ------------------------------------------------------------ actions

  public func OnRowHover(slot: Int32) {
    let entry: Int32 = this.m_offset + slot;
    if entry >= 0 && entry < ArraySize(this.m_kind) && entry != this.m_cursor {
      this.m_cursor = entry;
      this.Refresh();
    }
  }

  private func Now() -> Float {
    return EngineTime.ToFloat(GameInstance.GetEngineTime(this.GetGame()));
  }

  public func OnButton(slot: Int32, action: Int32) {
    if !IsDefined(this.m_service) {
      return;
    }
    this.m_lastClick = this.Now();
    switch action {
      case 20:
        this.CycleMode();
        return;
      case 21:
        this.m_system.Skip();
        this.Refresh();
        return;
      case 22:
        this.Scroll(-CBXMenu.VisibleRows() + 1);
        return;
      case 23:
        this.Scroll(CBXMenu.VisibleRows() - 1);
        return;
      default:
        break;
    }
    let entry: Int32 = this.m_offset + slot;
    if entry < 0 || entry >= ArraySize(this.m_kind) {
      return;
    }
    this.m_cursor = entry;
    this.Activate(entry, action);
  }

  private func Activate(entry: Int32, action: Int32) {
    let catalog: ref<CBXCatalog> = this.Catalog();
    if this.m_kind[entry] == 0 {
      let st: ref<CBXStation> = catalog.stations[this.m_ref[entry]];
      switch action {
        case 1:
          this.m_expanded[st.index] = !this.m_expanded[st.index];
          this.RebuildEntries();
          this.ClampOffset();
          break;
        case 2:
          this.m_service.SetStationWeight(st, st.weight - 1);
          break;
        case 3:
          this.m_service.SetStationWeight(st, st.weight + 1);
          break;
        case 4:
          this.m_system.TuneStation(st);
          break;
        default:
          break;
      }
    } else {
      let t: ref<CBXTrack> = catalog.tracks[this.m_ref[entry]];
      switch action {
        case 1:
          if t.gated && !t.seenNatural {
            this.m_system.Toast("Choombox: this track unlocks with a quest");
          } else {
            this.m_system.Play(t.index, "menu");
          }
          break;
        case 10:
          this.m_service.SetTrackState(t, CBXTrackState.On);
          break;
        case 11:
          this.m_service.SetTrackState(t, CBXTrackState.Vip);
          break;
        case 12:
          this.m_service.SetTrackState(t, CBXTrackState.Off);
          break;
        default:
          break;
      }
    }
    this.Refresh();
  }

  private func CycleMode() {
    let s: ref<CBXSettings> = this.m_service.GetSettings();
    let next: Int32 = (EnumInt(s.mode) + 1) % 3;
    this.m_service.SetMode(IntEnum<CBXMode>(next));
    this.Refresh();
  }

  private func Scroll(delta: Int32) {
    this.m_offset += delta;
    this.ClampOffset();
    this.m_cursor = Min(Max(this.m_cursor, this.m_offset), this.m_offset + CBXMenu.VisibleRows() - 1);
    this.m_cursor = Min(this.m_cursor, ArraySize(this.m_kind) - 1);
    this.Refresh();
  }

  private func MoveCursor(delta: Int32) {
    this.m_cursor = Min(Max(this.m_cursor + delta, 0), ArraySize(this.m_kind) - 1);
    this.EnsureCursorVisible();
    this.Refresh();
  }

  // Left/right on the selected row: track state or station weight.
  private func Adjust(delta: Int32) {
    let entry: Int32 = this.m_cursor;
    if entry < 0 || entry >= ArraySize(this.m_kind) {
      return;
    }
    if this.m_kind[entry] == 0 {
      this.Activate(entry, delta < 0 ? 2 : 3);
      return;
    }
    let t: ref<CBXTrack> = this.Catalog().tracks[this.m_ref[entry]];
    let next: Int32 = Min(Max(EnumInt(t.state) + delta, 0), 2);
    this.Activate(entry, 10 + next);
  }

  protected cb func OnGlobalReleaseInput(evt: ref<inkPointerEvent>) -> Bool {
    if super.OnGlobalReleaseInput(evt) {
      return true;
    }
    if evt.IsHandled() || evt.IsAction(n"click") || evt.IsAction(n"mouse_left") {
      return false;
    }
    if evt.IsAction(n"up_button") || evt.IsAction(n"popup_navigate_up") || evt.IsAction(n"navigate_up") {
      this.MoveCursor(-1);
    } else if evt.IsAction(n"down_button") || evt.IsAction(n"popup_navigate_down") || evt.IsAction(n"navigate_down") {
      this.MoveCursor(1);
    } else if evt.IsAction(n"left_button") || evt.IsAction(n"popup_navigate_left") || evt.IsAction(n"navigate_left") {
      this.Adjust(-1);
    } else if evt.IsAction(n"right_button") || evt.IsAction(n"popup_navigate_right") || evt.IsAction(n"navigate_right") {
      this.Adjust(1);
    } else if evt.IsAction(n"one_click_confirm") || evt.IsAction(n"select") {
      if this.Now() - this.m_lastClick < 0.3 {
        return false;
      }
      if this.m_cursor >= 0 && this.m_cursor < ArraySize(this.m_kind) {
        this.Activate(this.m_cursor, 1);
      }
    } else {
      return false;
    }
    evt.Handle();
    return true;
  }

  protected cb func OnRelativeInput(evt: ref<inkPointerEvent>) -> Bool {
    if evt.IsAction(n"mouse_wheel") {
      let axis: Float = evt.GetAxisData();
      if axis > 0.0 {
        this.Scroll(-3);
      } else if axis < 0.0 {
        this.Scroll(3);
      }
      evt.Handle();
    }
    return false;
  }
}
