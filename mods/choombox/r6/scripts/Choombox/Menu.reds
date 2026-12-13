// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// The Choombox menu (DESIGN.md §5, decision 4): a native-looking Codeware
// InGamePopup, medium size and centred. The game pauses while it is open
// (time dilation 0, as vanilla tutorial popups do); the radio keeps playing
// [unverified]. Content:
//   - PLAY / STOP (radio on/off) and now playing
//   - mode switch, skip, scroll buttons
//   - volume bar (the game's own car radio or Radioport volume setting); a
//     drag captures the mouse until the button is released (0.2.1)
//   - one row per dial station (click = expand/collapse its tracks, - / + =
//     station weight 0..10 for cross-station shuffle, TUNE = switch to it)
//   - track rows (click the title = play now, one button = track state; each
//     click cycles ON > VIP > OFF > ON)
// Mouse, mouse wheel, keyboard and gamepad: up/down select a row, left/right
// change the state (cycle) or weight, confirm = expand or play, back = close.
// The list is drawn into a fixed set of rows (a window over all entries), so
// no virtual list or scroll area is needed.
//
// Performance (issue #14): widgets are built once in OnCreate. Every setter
// goes through a cache (button text and look, row text, colours, visibility),
// so a redraw only touches widgets whose value changed. Hover moves redraw two
// rows, the 0.5 s director tick redraws nothing unless the playing track
// changed, and the receiver state is read once per redraw, not once per row.
// Tracks of a station are only listed once its dropdown is open.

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
  // Cache of what the widgets show now (0 = nothing set yet).
  public let lookId: Int32;
  public let text: String;

  // Sets the label text only when it changed.
  public func SetText(value: String) {
    if NotEquals(value, this.text) {
      this.text = value;
      this.label.SetText(value);
    }
  }

  // id names the look (colour and opacity): the same id again does nothing.
  public func SetLook(color: HDRColor, opacity: Float, id: Int32) {
    if id == this.lookId {
      return;
    }
    this.lookId = id;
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

  // Registered for the volume cells only (start of a drag).
  protected cb func OnPress(evt: ref<inkPointerEvent>) -> Bool {
    if evt.IsAction(n"click") && IsDefined(this.menu) {
      this.menu.OnButtonPress(this.action);
    }
    return false;
  }

  protected cb func OnHoverOver(evt: ref<inkPointerEvent>) -> Bool {
    if !this.hovered {
      this.hovered = true;
      this.Update();
    }
    if IsDefined(this.menu) {
      if this.slot >= 0 {
        this.menu.OnRowHover(this.slot);
      } else if CBXMenu.IsVolumeCell(this.action) {
        this.menu.OnVolumeCellHover(this.action);
      }
    }
    return false;
  }

  protected cb func OnHoverOut(evt: ref<inkPointerEvent>) -> Bool {
    if this.hovered {
      this.hovered = false;
      this.Update();
    }
    return false;
  }
}

// Removes the drag hooks one frame after a drag ended, so a global input
// callback is never unregistered while the ink system is dispatching it
// (0.2.1). Not affected by time dilation: the menu pauses the game.
public class CBXDragUnhookCallback extends DelayCallback {
  public let menu: wref<CBXMenu>;

  public func Call() {
    if IsDefined(this.menu) {
      this.menu.UnhookDragFromDelay();
    }
  }
}

public class CBXMenuRow extends IScriptable {
  public let root: wref<inkCanvas>;
  public let bg: wref<inkRectangle>;
  public let title: ref<CBXButton>;
  public let summary: wref<inkText>;
  public let weightLabel: wref<inkText>;
  public let minus: ref<CBXButton>;
  public let weight: wref<inkText>;
  public let plus: ref<CBXButton>;
  public let tune: ref<CBXButton>;
  // One button per track: its label and colour show ON, VIP or OFF.
  public let cycle: ref<CBXButton>;
  // What is applied now (see CBXMenu.DrawRow).
  public let shown: Bool;
  public let cursorOn: Bool;
  // -1 nothing yet, 0 station row, 1 track row.
  public let kind: Int32;
  public let titleColor: Int32;
  public let summaryText: String;
  public let weightText: String;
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
  private let m_hint1: wref<inkText>;
  private let m_hint2: wref<inkText>;
  // PLAY / STOP; look id 41 = STOP shown (radio on), 42 = PLAY shown.
  private let m_power: ref<CBXButton>;
  // Volume bar: label, - / +, 20 cells, value.
  private let m_volLabel: wref<inkText>;
  private let m_volMinus: ref<CBXButton>;
  private let m_volPlus: ref<CBXButton>;
  private let m_volCells: array<ref<CBXButton>>;
  private let m_volText: wref<inkText>;
  private let m_volAvailable: Bool;
  private let m_volName: CName;
  private let m_volValue: Int32;
  private let m_volMin: Int32;
  private let m_volMax: Int32;
  private let m_volStep: Int32;
  private let m_volDragging: Bool;
  // Mouse capture during a volume drag (0.2.1): global relative-move and
  // release callbacks, registered at the press and removed after the release.
  private let m_dragHooked: Bool;
  private let m_dragUnhookPending: Bool;
  private let m_volShownText: String;
  private let m_volShownLit: Int32;
  private let m_nowText: String;
  private let m_modeText: String;
  private let m_positionText: String;
  // What is playing, read once per redraw (not once per row).
  private let m_playOn: Bool;
  private let m_playEnum: Int32;
  private let m_playTrack: Int32;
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
    return 14;
  }

  // y of the first list row (below now playing, the button line and volume).
  public static func ListTop() -> Float {
    return 200.0;
  }

  // Button actions: 20-23 mode/skip/up/down, 24/25 volume - / +, 26 PLAY/STOP,
  // 30..49 volume cells.
  public static func VolumeCellAction(cell: Int32) -> Int32 {
    return 30 + cell;
  }

  public static func IsVolumeCell(action: Int32) -> Bool {
    return action >= 30 && action < 30 + CBXRadioLogic.VolumeCells();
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

    this.m_power = this.MakeButton(body, -1, 26, "PLAY", 0.0, 0.0, 200.0, 56.0);
    let now: ref<inkText> = this.MakeText(body, "", 40, 220.0, 2.0, ThemeColors.ElectricBlue());
    this.m_nowPlaying = now;
    this.m_mode = this.MakeButton(body, -1, 20, "", 0.0, 64.0, 520.0, 56.0);
    this.m_skip = this.MakeButton(body, -1, 21, "NEXT TRACK", 540.0, 64.0, 260.0, 56.0);
    this.m_up = this.MakeButton(body, -1, 22, "UP", 820.0, 64.0, 130.0, 56.0);
    this.m_down = this.MakeButton(body, -1, 23, "DOWN", 960.0, 64.0, 130.0, 56.0);
    this.m_position = this.MakeText(body, "", 30, 1110.0, 74.0, ThemeColors.ElectricBlue());
    this.m_hint1 = this.MakeText(body, "Track button: click to cycle ON > VIP > OFF (VIP plays more often, OFF is skipped).", 24, 0.0, 1080.0, ThemeColors.Dandelion());
    this.m_hint2 = this.MakeText(body, "WEIGHT 0-10: how often a station is picked in cross-station shuffle (0 = never). Used only in that mode.", 24, 0.0, 1112.0, ThemeColors.Dandelion());
    this.m_playEnum = -1;
    this.m_playTrack = -1;
    this.MakeVolumeBar(body, 132.0);

    let i: Int32 = 0;
    while i < CBXMenu.VisibleRows() {
      ArrayPush(this.m_rows, this.MakeRow(body, i, CBXMenu.ListTop() + Cast<Float>(i) * CBXMenu.RowHeight()));
      i += 1;
    }
    this.InitEntries();
  }

  // Label, -, 20 cells (one per 5 % step of the game's setting), +, value.
  private func MakeVolumeBar(parent: ref<inkCompoundWidget>, y: Float) {
    this.m_volLabel = this.MakeText(parent, "RADIO VOLUME", 28, 0.0, y + 8.0, ThemeColors.ElectricBlue());
    this.m_volMinus = this.MakeButton(parent, -1, 24, "-", 300.0, y, 56.0, 52.0);
    let cells: Int32 = CBXRadioLogic.VolumeCells();
    let i: Int32 = 0;
    while i < cells {
      let cell: ref<CBXButton> = this.MakeButton(parent, -1, CBXMenu.VolumeCellAction(i), "", 372.0 + Cast<Float>(i) * 46.0,
        y + 6.0, 40.0, 40.0);
      cell.root.RegisterToCallback(n"OnPress", cell, n"OnPress");
      ArrayPush(this.m_volCells, cell);
      i += 1;
    }
    this.m_volPlus = this.MakeButton(parent, -1, 25, "+", 372.0 + Cast<Float>(cells) * 46.0 + 10.0, y, 56.0, 52.0);
    this.m_volText = this.MakeText(parent, "", 30, 372.0 + Cast<Float>(cells) * 46.0 + 86.0, y + 8.0,
      ThemeColors.Dandelion());
    this.m_volShownLit = -1;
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
    b.text = text;
    b.SetLook(ThemeColors.RedOxide(), 0.6, 1);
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
    row.kind = -1;
    // Title: a wide transparent button (station rows are narrower).
    row.title = this.MakeButton(root, slot, 1, "", 0.0, 0.0, 1270.0, 56.0);
    row.title.label.SetAnchor(inkEAnchor.CenterLeft);
    row.title.label.SetAnchorPoint(Vector2(0.0, 0.5));
    row.title.label.SetMargin(inkMargin(16.0, 0.0, 0.0, 0.0));
    row.title.label.SetFontSize(36);
    row.title.SetLook(ThemeColors.RedOxide(), 0.0, 2);
    row.summary = this.MakeText(root, "", 28, 715.0, 12.0, ThemeColors.ElectricBlue());
    row.weightLabel = this.MakeText(root, "WEIGHT", 26, 1010.0, 14.0, ThemeColors.ElectricBlue());
    row.minus = this.MakeButton(root, slot, 2, "-", 1110.0, 0.0, 56.0, 56.0);
    row.weight = this.MakeText(root, "", 34, 1180.0, 8.0, ThemeColors.Dandelion());
    row.plus = this.MakeButton(root, slot, 3, "+", 1235.0, 0.0, 56.0, 56.0);
    row.tune = this.MakeButton(root, slot, 4, "TUNE", 1305.0, 0.0, 203.0, 56.0);
    row.cycle = this.MakeButton(root, slot, 10, "ON", 1290.0, 0.0, 218.0, 56.0);
    return row;
  }

  // ------------------------------------------------------------ lifecycle

  protected cb func OnAttach() {
    super.OnAttach();
    this.RegisterToGlobalInputCallback(n"OnPostOnRelative", this, n"OnRelativeInput");
    if IsDefined(this.m_system) {
      let controller: wref<inkGameController> = this.GetGameController();
      this.m_system.OnMenuShown(IsDefined(controller) ? controller.GetSystemRequestsHandler() : null);
    }
    this.LoadVolume();
    this.Refresh();
  }

  protected cb func OnDetach() {
    this.UnregisterFromGlobalInputCallback(n"OnPostOnRelative", this, n"OnRelativeInput");
    this.UnhookDrag();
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
        // Closed during a volume drag: keep and save the last value.
        if this.m_volDragging {
          this.m_volDragging = false;
          this.m_system.RequestVolume(this.m_volName, this.m_volValue, true);
        }
        this.UnhookDrag();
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

  // Full redraw after an action, scroll or open. Every setter below checks its
  // cache first, so unchanged widgets are not touched.
  public func Refresh() {
    if !IsDefined(this.m_body) || !IsDefined(this.m_service) {
      return;
    }
    this.ReadPlaying();
    this.UpdateNowPlaying();
    this.UpdatePower();
    this.DrawVolume();
    let s: ref<CBXSettings> = this.m_service.GetSettings();
    let modeText: String = "MODE: " + CBXMenu.ModeLabel(s.mode);
    if NotEquals(modeText, this.m_modeText) {
      this.m_modeText = modeText;
      this.m_mode.SetText(modeText);
    }
    let total: Int32 = ArraySize(this.m_kind);
    let last: Int32 = Min(this.m_offset + CBXMenu.VisibleRows(), total);
    let positionText: String = IntToString(this.m_offset + 1) + "-" + IntToString(last) + " / " + IntToString(total);
    if NotEquals(positionText, this.m_positionText) {
      this.m_positionText = positionText;
      this.m_position.SetText(positionText);
    }
    this.DrawRows();
  }

  // Called by the director tick while the menu is open (every 0.5 s): one
  // receiver read, a redraw only when the station or track changed.
  public func RefreshPlaying() {
    if !IsDefined(this.m_body) || !IsDefined(this.m_system) {
      return;
    }
    if this.ReadPlaying() {
      this.UpdateNowPlaying();
      this.UpdatePower();
      this.DrawRows();
    }
  }

  // STOP while a radio plays, PLAY while it is off (cached look and text).
  private func UpdatePower() {
    if !IsDefined(this.m_power) {
      return;
    }
    if this.m_playOn {
      this.m_power.SetText("STOP");
      this.m_power.SetLook(ThemeColors.Bittersweet(), 0.55, 41);
    } else {
      this.m_power.SetText("PLAY");
      this.m_power.SetLook(ThemeColors.LightGreen(), 0.55, 42);
    }
  }

  // ------------------------------------------------------------ volume

  // Reads the game's volume setting once when the menu opens: while the menu
  // is open (game paused) only the menu changes it, so the menu's own value is
  // what is shown afterwards (no read-back flicker during a drag).
  private func LoadVolume() {
    let player: ref<PlayerPuppet> = IsDefined(this.m_system) ? this.m_system.GetPlayer() : null;
    this.m_volName = CBXRadioControl.VolumeVarName(player);
    let v: ref<ConfigVarInt> = CBXRadioControl.VolumeVar(player, this.m_volName);
    this.m_volAvailable = IsDefined(v);
    if this.m_volAvailable {
      this.m_volMin = v.GetMinValue();
      this.m_volMax = v.GetMaxValue();
      this.m_volStep = Max(v.GetStepValue(), 1);
      this.m_volValue = v.GetValue();
    }
    let car: Bool = Equals(this.m_volName, n"CarRadioVolume");
    this.m_volLabel.SetText(car ? "CAR RADIO VOLUME" : "RADIOPORT VOLUME");
    this.m_volLabel.SetVisible(this.m_volAvailable);
    this.m_volMinus.root.SetVisible(this.m_volAvailable);
    this.m_volPlus.root.SetVisible(this.m_volAvailable);
    this.m_volText.SetVisible(this.m_volAvailable);
    for cell in this.m_volCells {
      cell.root.SetVisible(this.m_volAvailable);
    }
    this.m_volShownLit = -1;
  }

  private func DrawVolume() {
    if !this.m_volAvailable {
      return;
    }
    let text: String = IntToString(this.m_volValue) + "%";
    if NotEquals(text, this.m_volShownText) {
      this.m_volShownText = text;
      this.m_volText.SetText(text);
    }
    let lit: Int32 = CBXRadioLogic.LitCells(this.m_volValue, ArraySize(this.m_volCells), this.m_volMin, this.m_volMax);
    if lit == this.m_volShownLit {
      return;
    }
    this.m_volShownLit = lit;
    let i: Int32 = 0;
    while i < ArraySize(this.m_volCells) {
      if i < lit {
        this.m_volCells[i].SetLook(ThemeColors.ElectricBlue(), 0.85, 31);
      } else {
        this.m_volCells[i].SetLook(ThemeColors.RedOxide(), 0.35, 32);
      }
      i += 1;
    }
  }

  // Shows the value now; the system applies it a frame later (never inside
  // this ink callback) and saves the game's settings only when persist is set.
  private func SetVolume(value: Int32, persist: Bool) {
    if !this.m_volAvailable || !IsDefined(this.m_system) {
      return;
    }
    let v: Int32 = Min(Max(value, this.m_volMin), this.m_volMax);
    if v == this.m_volValue && !persist {
      return;
    }
    this.m_volValue = v;
    this.DrawVolume();
    this.m_system.RequestVolume(this.m_volName, v, persist);
  }

  private func VolumeForAction(action: Int32) -> Int32 {
    return CBXRadioLogic.VolumeForCell(action - 30, ArraySize(this.m_volCells), this.m_volMin, this.m_volMax);
  }

  // Press on a cell: the drag starts and captures the mouse until the button
  // is released, wherever the cursor goes (0.2.1, issue #14).
  public func OnButtonPress(action: Int32) {
    if CBXMenu.IsVolumeCell(action) {
      this.m_volDragging = true;
      this.HookDrag();
      this.SetVolume(this.VolumeForAction(action), false);
    }
  }

  public func OnVolumeCellHover(action: Int32) {
    if this.m_volDragging {
      this.SetVolume(this.VolumeForAction(action), false);
    }
  }

  // Ends a drag: the value is kept and saved (deferred by the system).
  private func EndVolumeDrag() {
    if this.m_volDragging {
      this.m_volDragging = false;
      this.SetVolume(this.m_volValue, true);
    }
    this.RequestUnhookDrag();
  }

  private func StepVolume(delta: Int32) {
    this.m_volDragging = false;
    this.RequestUnhookDrag();
    this.SetVolume(CBXRadioLogic.StepVolume(this.m_volValue, delta, this.m_volStep, this.m_volMin, this.m_volMax), true);
  }

  // Registered from the cell's own OnPress callback (not from a global one).
  private func HookDrag() {
    if this.m_dragHooked {
      return;
    }
    this.m_dragHooked = true;
    this.RegisterToGlobalInputCallback(n"OnPostOnRelative", this, n"OnDragMove");
    this.RegisterToGlobalInputCallback(n"OnPostOnRelease", this, n"OnDragRelease");
  }

  private func UnhookDrag() {
    if !this.m_dragHooked {
      return;
    }
    this.m_dragHooked = false;
    this.UnregisterFromGlobalInputCallback(n"OnPostOnRelative", this, n"OnDragMove");
    this.UnregisterFromGlobalInputCallback(n"OnPostOnRelease", this, n"OnDragRelease");
  }

  private func RequestUnhookDrag() {
    if !this.m_dragHooked || this.m_dragUnhookPending {
      return;
    }
    let game: GameInstance = this.GetGame();
    if !GameInstance.IsValid(game) {
      this.UnhookDrag();
      return;
    }
    this.m_dragUnhookPending = true;
    let cb: ref<CBXDragUnhookCallback> = new CBXDragUnhookCallback();
    cb.menu = this;
    GameInstance.GetDelaySystem(game).DelayCallback(cb, 0.0, false);
  }

  public func UnhookDragFromDelay() {
    this.m_dragUnhookPending = false;
    // A new drag may have started in the meantime: keep its hooks.
    if !this.m_volDragging {
      this.UnhookDrag();
    }
  }

  // Mouse moved while the button is held: the cursor's x relative to the
  // first cell decides the value, also outside the bar (left = minimum, right
  // = maximum). The cell layout (start every 46 units) is set in MakeVolumeBar.
  protected cb func OnDragMove(evt: ref<inkPointerEvent>) -> Bool {
    if !this.m_volDragging || ArraySize(this.m_volCells) == 0 {
      return false;
    }
    if !evt.IsAction(n"mouse_x") && !evt.IsAction(n"mouse_y") {
      return false;
    }
    let first: wref<inkCanvas> = this.m_volCells[0].root;
    if !IsDefined(first) {
      return false;
    }
    let local: Vector2 = WidgetUtils.GlobalToLocal(first, evt.GetScreenSpacePosition());
    this.SetVolume(CBXRadioLogic.VolumeForDrag(local.X, 46.0, ArraySize(this.m_volCells), this.m_volMin, this.m_volMax), false);
    return false;
  }

  // Button released anywhere (inside or outside the menu): end of the drag.
  protected cb func OnDragRelease(evt: ref<inkPointerEvent>) -> Bool {
    if this.m_volDragging && (evt.IsAction(n"click") || evt.IsAction(n"mouse_left")) {
      this.EndVolumeDrag();
    }
    return false;
  }

  private func DrawRows() {
    let i: Int32 = 0;
    while i < ArraySize(this.m_rows) {
      this.DrawRow(this.m_rows[i], this.m_offset + i);
      i += 1;
    }
  }

  // Reads what is playing into the cache; true when it changed.
  private func ReadPlaying() -> Bool {
    let state: ref<CBXReceiverState> = this.m_system.CurrentState();
    let on: Bool = state.IsOn();
    let stationEnum: Int32 = on ? state.stationEnum : -1;
    let track: Int32 = -1;
    if on {
      let t: ref<CBXTrack> = this.Catalog().FindTrack(state.trackName, this.m_service.GetSettings());
      if IsDefined(t) {
        track = t.index;
      }
    }
    let changed: Bool = NotEquals(on, this.m_playOn) || stationEnum != this.m_playEnum || track != this.m_playTrack;
    this.m_playOn = on;
    this.m_playEnum = stationEnum;
    this.m_playTrack = track;
    if changed {
      this.m_nowText = "";
    }
    return changed;
  }

  private func UpdateNowPlaying() {
    if !IsDefined(this.m_nowPlaying) {
      return;
    }
    let text: String;
    if !this.m_playOn {
      text = "RADIO OFF  -  pick a station with TUNE or click a track";
    } else {
      let catalog: ref<CBXCatalog> = this.Catalog();
      let st: ref<CBXStation> = catalog.GetStationByEnum(this.m_playEnum);
      let state: ref<CBXReceiverState> = this.m_system.CurrentState();
      let stationName: String = IsDefined(st) ? st.displayName : NameToString(state.audioName);
      let receiver: String = Equals(state.kind, CBXReceiverKind.Vehicle) ? "CAR" : "RADIOPORT";
      let title: String = "(between songs)";
      if this.m_playTrack >= 0 {
        title = catalog.tracks[this.m_playTrack].title;
      }
      text = receiver + "  |  " + stationName + "  |  " + title;
    }
    if NotEquals(text, this.m_nowText) {
      this.m_nowText = text;
      this.m_nowPlaying.SetText(text);
    }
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

  public static func StateLabel(state: CBXTrackState) -> String {
    switch state {
      case CBXTrackState.Vip:
        return "VIP";
      case CBXTrackState.Off:
        return "OFF";
      default:
        return "ON";
    }
  }

  private func SetTitleColor(row: ref<CBXMenuRow>, id: Int32) {
    if row.titleColor == id {
      return;
    }
    row.titleColor = id;
    if id == 1 {
      row.title.label.SetTintColor(ThemeColors.ElectricBlue());
    } else if id == 2 {
      row.title.label.SetTintColor(ThemeColors.Bittersweet());
    } else {
      row.title.label.SetTintColor(ThemeColors.PureWhite());
    }
  }

  // Draws one slot; only widgets whose cached value differs are touched.
  private func DrawRow(row: ref<CBXMenuRow>, entry: Int32) {
    if entry < 0 || entry >= ArraySize(this.m_kind) {
      if row.shown {
        row.shown = false;
        row.root.SetVisible(false);
      }
      return;
    }
    if !row.shown {
      row.shown = true;
      row.root.SetVisible(true);
    }
    let cursor: Bool = entry == this.m_cursor;
    if NotEquals(cursor, row.cursorOn) {
      row.cursorOn = cursor;
      row.bg.SetOpacity(cursor ? 0.45 : 0.0);
    }
    let catalog: ref<CBXCatalog> = this.Catalog();
    let isStation: Bool = this.m_kind[entry] == 0;
    let kind: Int32 = isStation ? 0 : 1;
    if kind != row.kind {
      row.kind = kind;
      row.summary.SetVisible(isStation);
      row.weightLabel.SetVisible(isStation);
      row.minus.root.SetVisible(isStation);
      row.weight.SetVisible(isStation);
      row.plus.root.SetVisible(isStation);
      row.tune.root.SetVisible(isStation);
      row.cycle.root.SetVisible(!isStation);
      row.title.root.SetSize(Vector2(isStation ? 700.0 : 1270.0, 56.0));
    }
    if isStation {
      let st: ref<CBXStation> = catalog.stations[this.m_ref[entry]];
      let playing: Bool = this.m_playOn && this.m_playEnum == st.enumIndex;
      row.title.SetText((this.m_expanded[st.index] ? "v  " : ">  ") + StrUpper(st.displayName) + (playing ? "   (playing)" : ""));
      this.SetTitleColor(row, playing ? 1 : 2);
      let on: Int32;
      let vip: Int32;
      let off: Int32;
      catalog.CountStates(st, on, vip, off);
      let summary: String = IntToString(on) + " on  " + IntToString(vip) + " VIP  " + IntToString(off) + " off";
      if NotEquals(summary, row.summaryText) {
        row.summaryText = summary;
        row.summary.SetText(summary);
      }
      let weight: String = IntToString(st.weight);
      if NotEquals(weight, row.weightText) {
        row.weightText = weight;
        row.weight.SetText(weight);
      }
    } else {
      let t: ref<CBXTrack> = catalog.tracks[this.m_ref[entry]];
      let playing: Bool = this.m_playTrack == t.index;
      let locked: Bool = t.gated && !t.seenNatural;
      row.title.SetText("      " + t.title + (locked ? "  (locked)" : "") + (playing ? "   <<" : ""));
      this.SetTitleColor(row, playing ? 1 : 3);
      let st: CBXTrackState = t.state;
      row.cycle.SetText(CBXMenu.StateLabel(st));
      if Equals(st, CBXTrackState.Vip) {
        row.cycle.SetLook(ThemeColors.Dandelion(), 0.55, 12);
      } else if Equals(st, CBXTrackState.Off) {
        row.cycle.SetLook(ThemeColors.Bittersweet(), 0.55, 13);
      } else {
        row.cycle.SetLook(ThemeColors.LightGreen(), 0.55, 11);
      }
    }
  }

  // ------------------------------------------------------------ actions

  // Mouse over a row: only the old and the new cursor row are redrawn.
  public func OnRowHover(slot: Int32) {
    let entry: Int32 = this.m_offset + slot;
    if entry >= 0 && entry < ArraySize(this.m_kind) && entry != this.m_cursor {
      let old: Int32 = this.m_cursor;
      this.m_cursor = entry;
      this.RedrawEntry(old);
      this.RedrawEntry(entry);
    }
  }

  private func RedrawEntry(entry: Int32) {
    let slot: Int32 = entry - this.m_offset;
    if slot >= 0 && slot < ArraySize(this.m_rows) {
      this.DrawRow(this.m_rows[slot], entry);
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
    if CBXMenu.IsVolumeCell(action) {
      // Release on a cell ends a drag (or is a plain click): set and save.
      this.m_volDragging = false;
      this.RequestUnhookDrag();
      this.SetVolume(this.VolumeForAction(action), true);
      return;
    }
    switch action {
      case 24:
        this.StepVolume(-1);
        return;
      case 25:
        this.StepVolume(1);
        return;
      case 26:
        this.m_system.ToggleRadio();
        return;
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
        default:
          // 10 / 13: cycle ON > VIP > OFF > ON (13 = backwards, keyboard left).
          if action == 10 || action == 13 {
            this.m_service.SetTrackState(t, IntEnum<CBXTrackState>(CBXCodec.CycleState(EnumInt(t.state), action == 13 ? -1 : 1)));
          }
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
    this.Activate(entry, delta < 0 ? 13 : 10);
  }

  protected cb func OnGlobalReleaseInput(evt: ref<inkPointerEvent>) -> Bool {
    if super.OnGlobalReleaseInput(evt) {
      return true;
    }
    // A volume drag released outside the cells ends here.
    if this.m_volDragging && (evt.IsAction(n"click") || evt.IsAction(n"mouse_left")) {
      this.EndVolumeDrag();
    }
    if evt.IsHandled() || evt.IsAction(n"click") || evt.IsAction(n"mouse_left") {
      return false;
    }
    // The vanilla radio popup's volume actions [unverified in this popup].
    if evt.IsAction(n"radio_volume_down") {
      this.StepVolume(-1);
      evt.Handle();
      return true;
    }
    if evt.IsAction(n"radio_volume_up") {
      this.StepVolume(1);
      evt.Handle();
      return true;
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
