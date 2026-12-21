// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// v0.1.7: the quickslot row on the HUD. Hosted by the game's own quickslot
// widget (HotkeysWidgetController, dpad_hint.inkwidget, bottom left): one
// horizontal panel is added to its quickslot panel (m_dpadHintsPanel, the
// inkHorizontalPanel that holds the healing, grenade and cyberware cells), so
// the row continues the vanilla row with its spacing, hides with it (scenes,
// menus) and fades with it. HUD offset and scale are a render transform on
// the panel (layout untouched).
//
// Each cell copies the look of the vanilla grenade cell (assets read from
// dpad_hint.inkwidget, 2.51): frame images itemSlot_bg / itemSlot_fg /
// itemSlot_dec from new_phone_assets.inkatlas, bound to the DpadDefault
// properties of dpad_style.inkstyle, so the cell state (Default,
// Unavailable, ActiveInterruptible) recolours it like the vanilla cells. The
// count sits in the vanilla counter badge (counterLabel). Only widgets are
// touched here, no game state.
//
// v0.1.9 (owner report: our cells sat higher, closer together and with the
// key inside/under the frame): the cell has the vanilla cell's structure
// (library item "gadget": a flex of the cell size, inside a vertical panel
// with the frame, a gap, then the key box), and its sizes and gaps are read
// at run time from the vanilla grenade cell and the host panel (fallbacks:
// the values of the 2.51 file) and logged once ("quickslot HUD: ..."). The
// key is the game's own input icon (inkInputDisplayController of the
// library item ButtonHintListItem, buttonhints.inkwidget, set to the bound
// key with SetInputKey); text in a box only if that cannot be spawned.
//
// v0.2.0 (issue #26): inside the frame sits the game's own item display of a
// HUD cell (library item HotkeyItem of dpad_hint.inkwidget, an
// InventoryItemDisplayController without a hotkey binding; the vanilla cell's
// game controller fills it with Setup(item, DPAD_RADIAL)), so icon, rarity,
// empty-slot icon and the count look like the vanilla cell's. The count is
// the slot's own (charges, grenade charges, quantity), passed as the item's
// quantity. If HotkeyItem cannot be spawned the 0.1.9 icon and badge are used.
//
// v0.2.1 (owner report with a screenshot: our cells smaller, closer together,
// lower, the keys higher than the vanilla ones):
// - the frame had the vanilla cell's flex size (100 x 100), but the vanilla
//   frame (item_wrapper) is a flex that grows to its largest image (fg 123 x
//   116), so vanilla cells are 123 wide and 208 high (frame, gap 17, key box
//   75). Our frame now has the size of the largest image of the vanilla
//   grenade cell's item_wrapper (read at run time, 123 x 116 fallback), so
//   width, height, gap and the key line match.
// - order (owner): [healing][grenade][our slots][Sandevistan][other ability
//   cells]. Our row is placed right after the game's grenade cell in the
//   vanilla panel (ReorderChild on our own row only). With Cyberware-EX's
//   three ability cells (Cyberdeck, Sandevistan, Berserk) the Sandevistan
//   cell is moved in front of the Cyberdeck cell; its old place is kept and
//   restored when the row is removed (option off, HUD rebuilt).
// - spacing: the row has no child margin of its own; every visible cell but
//   the first gets the vanilla gap on its left, and the vanilla panel's gap
//   follows the row, so all gaps are the vanilla one.
// - the HUD item display is spawned from the host's own library first
//   (HotkeysWidgetController is dpad_hint.inkwidget's controller), the
//   external spawn stays as a fallback (0.2.0 logged "0 game HotkeyItem").
//
// v0.2.4 (owner screenshot of 0.2.3: the item icons and count badges of our
// cells sat half a cell below and right of the cell):
// - the frame is built like the vanilla frame (item_wrapper, a flex): an
//   inkFlex holding the images, and the item display's slot is a 100 x 100
//   canvas centred in it (the vanilla itemSlot). HotkeyItem is spawned into
//   it with its own layout, as the vanilla HotkeyItemController does (0.2.3
//   put the slot in a canvas frame and stretched the spawned root with
//   SetAnchor(Fill), which drew its content from the slot's centre);
// - an empty cell shows the icon of "Empty quickslot icon";
// - the HUD cells of Overclock and Berserk taken off the ability key are
//   shown only while their own key is set, with that key as the label
//   (OsKey.reds); they sit right after the Sandevistan cell already
//   (SetSandeFirst).
//
// v0.2.7 (issue #35, owner: the cooldown fill of our cells sat up and left
// of the frame): the fill was an own rectangle (anchor BottomCenter, anchor
// point (0.5, 1), 108 wide, margin bottom -4) inside the frame flex, which
// lays its children out differently from that. Now it is built like the
// vanilla cells' charge bar (dpad_hint.inkwidget, item_wrapper >
// chargebarSize > chargebarOpacity): a canvas "chargebarSize" (anchor
// Centered, anchor point (0.5, 0.5), HAlign Center, VAlign Bottom, pivot
// (0.5, 1)) whose height the game's ChargedHotkeyItemBaseController sets
// from 119 x 0 (startSize) to 119 x 116 (endSize) with the charge, holding
// the image itemSlot_bg (anchor BottomCenter, anchor point (0.5, 1), tint
// DpadDefault.hoverBackgroundColor, opacity 0.2 healing / 0.12 gadget and
// cyberware cells), drawn on top of the frame like vanilla. The vanilla
// canvas clips its fixed-size image with an inkMaskEffect, which a script
// cannot add without Codeware; so the image here takes the canvas size.
//
// v0.2.8 (issue #35, owner: the fill now sits in the frame, but the
// stretched picture showed squashed cut corners): the fill is two plain
// rectangles with a straight top edge inside a canvas of the frame's size
// (CPLogic.ChargeFill*: the frame picture itemSlot_fg measured in pixels).
// The upper one is as wide as the frame is at the charge line, so its top
// corners stay inside the cut corners at every height; the lower one fills
// the bottom rows right of the bottom-left cut. Same colour binding and
// opacity as the vanilla bar. Clipping a full-size picture (as vanilla
// does) needs a mask effect, which only Codeware can add from a script.

module Cyberpsycho

public class CPQsCell {
  public let root: wref<inkFlex>;
  // v0.2.0: the game's HUD item display (null: own icon and badge).
  public let item: wref<InventoryItemDisplayController>;
  public let itemWidget: wref<inkWidget>;
  public let itemShown: ItemID;
  public let itemCount: Int32;
  public let itemMode: Int32;
  public let keyHint: wref<inkInputDisplayController>;
  public let keyCode: EInputKey;
  public let icon: wref<inkImage>;
  // v0.2.7 (issue #35): the vanilla charge bar (canvas + image).
  // v0.2.8: a canvas of the frame's size with two rectangles.
  public let charge: wref<inkCanvas>;
  public let chargeFill: wref<inkRectangle>;
  public let chargeFoot: wref<inkRectangle>;
  // v0.2.9: the steps through the cut corners (CPLogic.ChargeBands), the
  // lowest first.
  public let chargeBands: array<wref<inkRectangle>>;
  public let counter: wref<inkCanvas>;
  public let counterText: wref<inkText>;
  public let key: wref<inkText>;
  public let iconRecord: TweakDBID;
  public let lastState: Int32;
  // v0.2.4: empty-cell icon last requested (none: not yet).
  public let emptyIcon: CName;
}

public class CPQuickslotHud {
  private let m_host: wref<inkGameController>;
  private let m_parent: wref<inkCompoundWidget>;
  private let m_row: wref<inkHorizontalPanel>;
  private let m_cells: array<ref<CPQsCell>>;
  private let m_inventory: wref<InventoryDataManagerV2>;

  public static func Style() -> ResRef {
    return r"base\\gameplay\\gui\\widgets\\dpad_hint\\dpad_style.inkstyle";
  }

  public static func Atlas() -> ResRef {
    return r"base\\gameplay\\gui\\widgets\\phone\\new_phone_assets.inkatlas";
  }

  public static func Font() -> String {
    return "base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily";
  }

  // Geometry of the vanilla cells (2.51 file values, replaced by what Measure
  // reads from the live widgets).
  private let m_cellSize: Vector2;
  private let m_frameSize: Vector2;
  private let m_gap: Float;
  // v0.2.1: the Sandevistan cell moved in front of the Cyberdeck cell (its
  // old index, -1: not moved).
  private let m_sandeMoved: wref<inkWidget>;
  private let m_sandeOldIndex: Int32;
  private let m_keyGap: Float;
  private let m_keySize: Vector2;

  public static func DpadHint() -> ResRef {
    return r"base\\gameplay\\gui\\widgets\\dpad_hint\\dpad_hint.inkwidget";
  }

  public func Build(host: ref<inkGameController>, parent: ref<inkCompoundWidget>, player: ref<PlayerPuppet>) {
    this.m_host = host;
    this.m_parent = parent;
    if IsDefined(player) {
      let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
      if IsDefined(data) {
        this.m_inventory = data.GetInventoryManager();
      }
    }
    let report: String = this.Measure(parent);
    let row: ref<inkHorizontalPanel> = new inkHorizontalPanel();
    row.SetName(n"cyberpsycho_quickslots");
    row.SetFitToContent(true);
    row.SetChildMargin(inkMargin(0.0, 0.0, 0.0, 0.0));
    row.SetHAlign(inkEHorizontalAlign.Left);
    row.SetVAlign(inkEVerticalAlign.Center);
    row.SetRenderTransformPivot(Vector2(0.0, 0.0));
    // Issue #125: hidden until the system's first refresh (SetRowVisible), so the
    // cells never show their placeholder item or "INVALID INPUT" key labels.
    row.SetVisible(false);
    row.Reparent(parent);
    this.m_row = row;
    let order: String = this.PlaceRow(parent, row);
    ArrayClear(this.m_cells);
    let icons: Int32 = 0;
    let displays: Int32 = 0;
    let i: Int32 = 0;
    while i < CPQuickslots.MaxSlots() {
      let cell: ref<CPQsCell> = this.BuildCell(row, i);
      if IsDefined(cell.keyHint) {
        icons += 1;
      }
      if IsDefined(cell.item) {
        displays += 1;
      }
      ArrayPush(this.m_cells, cell);
      i += 1;
    }
    this.Respace();
    CPLog("quickslot HUD: " + report + "; " + order + "; key labels: " + IntToString(icons) + " of "
      + IntToString(CPQuickslots.MaxSlots()) + " as game input icons (else text); item displays: " + IntToString(displays)
      + " game HotkeyItem (else own icon)" + (IsDefined(this.m_inventory) ? "" : ", no inventory data"));
  }

  // Reads the vanilla cell geometry: the host panel's gap, the grenade
  // cell's size (library item "gadget"), its inner panel's gap between frame
  // and key, and the key box (inputDisplayController > container).
  private func Measure(parent: ref<inkCompoundWidget>) -> String {
    this.m_cellSize = Vector2(100.0, 100.0);
    this.m_frameSize = Vector2(123.0, 116.0);
    this.m_gap = 10.0;
    this.m_keyGap = 17.0;
    this.m_keySize = Vector2(75.0, 75.0);
    let found: String = "none";
    let panelMargin: inkMargin = parent.GetChildMargin();
    this.m_gap = panelMargin.right;
    let cell: wref<inkWidget> = this.FindChild(parent, n"gadget");
    if !IsDefined(cell) {
      cell = this.FindChild(parent, n"consumable");
    }
    if IsDefined(cell) {
      found = NameToString(cell.GetName());
      let size: Vector2 = cell.GetSize();
      if size.X > 10.0 && size.Y > 10.0 {
        this.m_cellSize = size;
      }
      let cellBox: wref<inkCompoundWidget> = cell as inkCompoundWidget;
      if IsDefined(cellBox) && cellBox.GetNumChildren() > 0 {
        let inner: wref<inkCompoundWidget> = cellBox.GetWidgetByIndex(0) as inkCompoundWidget;
        if IsDefined(inner) {
          let innerMargin: inkMargin = inner.GetChildMargin();
          this.m_keyGap = innerMargin.top;
          let frame: wref<inkCompoundWidget> = inner.GetWidgetByIndex(0) as inkCompoundWidget;
          if IsDefined(frame) {
            let biggest: Vector2 = this.LargestChild(frame);
            if biggest.X > 10.0 && biggest.Y > 10.0 {
              this.m_frameSize = biggest;
            }
          }
          if inner.GetNumChildren() > 1 {
            let keyPanel: wref<inkCompoundWidget> = inner.GetWidgetByIndex(1) as inkCompoundWidget;
            if IsDefined(keyPanel) && keyPanel.GetNumChildren() > 0 {
              let keySize: Vector2 = keyPanel.GetWidgetByIndex(0).GetSize();
              if keySize.X > 10.0 && keySize.Y > 10.0 {
                this.m_keySize = keySize;
              }
            }
          }
        }
      }
    }
    return "vanilla cell " + found + " " + FloatToStringPrec(this.m_cellSize.X, 0) + "x"
      + FloatToStringPrec(this.m_cellSize.Y, 0) + ", frame " + FloatToStringPrec(this.m_frameSize.X, 0) + "x"
      + FloatToStringPrec(this.m_frameSize.Y, 0) + ", gap " + FloatToStringPrec(this.m_gap, 0) + ", key gap "
      + FloatToStringPrec(this.m_keyGap, 0) + ", key box " + FloatToStringPrec(this.m_keySize.X, 0) + "x"
      + FloatToStringPrec(this.m_keySize.Y, 0) + ", panel children " + IntToString(parent.GetNumChildren());
  }

  // The largest child of the vanilla frame (its images; the flex grows to it).
  private func LargestChild(frame: ref<inkCompoundWidget>) -> Vector2 {
    let w: Float = 0.0;
    let h: Float = 0.0;
    let i: Int32 = 0;
    while i < frame.GetNumChildren() {
      let child: wref<inkWidget> = frame.GetWidgetByIndex(i);
      if IsDefined(child) {
        let size: Vector2 = child.GetSize();
        w = MaxF(w, size.X);
        h = MaxF(h, size.Y);
      }
      i += 1;
    }
    return Vector2(w, h);
  }

  private func IndexOf(parent: ref<inkCompoundWidget>, name: CName) -> Int32 {
    let i: Int32 = 0;
    while i < parent.GetNumChildren() {
      let w: wref<inkWidget> = parent.GetWidgetByIndex(i);
      if IsDefined(w) && Equals(w.GetName(), name) {
        return i;
      }
      i += 1;
    }
    return -1;
  }

  // Our row right after the game's grenade cell; with Cyberware-EX's
  // ability cells the Sandevistan cell in front of the Cyberdeck cell
  // (restored in Destroy). Only reorders within the vanilla panel.
  private func PlaceRow(parent: ref<inkCompoundWidget>, row: ref<inkHorizontalPanel>) -> String {
    this.m_sandeOldIndex = -1;
    let gadget: Int32 = this.IndexOf(parent, n"gadget");
    let text: String = "row at the end";
    if gadget >= 0 {
      parent.ReorderChild(row, gadget + 1);
      text = "row after the grenade cell (index " + IntToString(gadget + 1) + ")";
    }
    if this.SetSandeFirst(true) {
      text += ", Sandevistan cell moved before the Cyberdeck cell";
    }
    return text;
  }

  // On: Cyberware-EX's Sandevistan cell in front of its Cyberdeck cell (old
  // index kept). Off: back to the old index. Called with the row's
  // visibility, so with the quickslots off (or the row hidden) the vanilla
  // order is back.
  private func SetSandeFirst(on: Bool) -> Bool {
    let parent: ref<inkCompoundWidget> = this.m_parent;
    if !IsDefined(parent) {
      return false;
    }
    let moved: wref<inkWidget> = this.m_sandeMoved;
    if !on {
      if IsDefined(moved) && this.m_sandeOldIndex >= 0 {
        parent.ReorderChild(moved, Min(this.m_sandeOldIndex, parent.GetNumChildren() - 1));
      }
      this.m_sandeMoved = null;
      this.m_sandeOldIndex = -1;
      return false;
    }
    if IsDefined(moved) {
      return true;
    }
    let deck: Int32 = this.IndexOf(parent, n"Cyberdeck");
    let sande: Int32 = this.IndexOf(parent, n"Sandevistan");
    if !CPLogic.HudSandeFirst(deck, sande) {
      return false;
    }
    let cell: wref<inkWidget> = parent.GetWidgetByIndex(sande);
    parent.ReorderChild(cell, deck);
    this.m_sandeMoved = cell;
    this.m_sandeOldIndex = sande;
    return true;
  }

  // Gaps: the vanilla gap left of every visible cell but the first.
  private func Respace() {
    let first: Bool = true;
    let i: Int32 = 0;
    while i < ArraySize(this.m_cells) {
      let root: ref<inkFlex> = this.m_cells[i].root;
      if IsDefined(root) && root.IsVisible() {
        root.SetMargin(inkMargin(first ? 0.0 : this.m_gap, 0.0, 0.0, 0.0));
        first = false;
      }
      i += 1;
    }
  }

  private func FindChild(parent: ref<inkCompoundWidget>, name: CName) -> wref<inkWidget> {
    let i: Int32 = 0;
    while i < parent.GetNumChildren() {
      let w: wref<inkWidget> = parent.GetWidgetByIndex(i);
      if IsDefined(w) && Equals(w.GetName(), name) {
        return w;
      }
      i += 1;
    }
    return null;
  }

  private func BuildCell(row: ref<inkHorizontalPanel>, index: Int32) -> ref<CPQsCell> {
    let cell: ref<CPQsCell> = new CPQsCell();
    // Vanilla structure: a flex of the cell size (the panel lays this out),
    // inside it a vertical panel from the top: frame, gap, key box.
    let root: ref<inkFlex> = new inkFlex();
    root.SetName(StringToName("cyberpsycho_slot" + IntToString(index + 1)));
    root.SetSize(this.m_cellSize);
    root.SetHAlign(inkEHorizontalAlign.Center);
    root.SetVAlign(inkEVerticalAlign.Center);
    root.SetStyle(CPQuickslotHud.Style());
    root.SetState(n"Default");
    root.SetVisible(false);
    root.Reparent(row);
    cell.root = root;

    let panel: ref<inkVerticalPanel> = new inkVerticalPanel();
    panel.SetFitToContent(true);
    panel.SetChildMargin(inkMargin(0.0, this.m_keyGap, 0.0, 0.0));
    panel.SetHAlign(inkEHorizontalAlign.Center);
    panel.SetVAlign(inkEVerticalAlign.Top);
    panel.Reparent(root);

    // v0.2.4: a flex like the vanilla item_wrapper (children aligned to its
    // centre), sized to the vanilla frame's largest image.
    let frame: ref<inkFlex> = new inkFlex();
    frame.SetSize(this.m_frameSize);
    frame.SetHAlign(inkEHorizontalAlign.Center);
    frame.SetVAlign(inkEVerticalAlign.Top);
    frame.Reparent(panel);
    this.FrameImage(frame, n"itemSlot_bg", Vector2(120.0, 113.0), n"DpadDefault.background", n"DpadDefault.backgroundOpacity",
      HDRColor(0.0549, 0.0549, 0.0902, 1.0), 0.85);

    this.FrameImage(frame, n"itemSlot_fg", Vector2(123.0, 116.0), n"DpadDefault.borderColor", n"DpadDefault.borderOpacity",
      HDRColor(0.3686, 0.9647, 1.0, 1.0), 0.8);
    let decor: ref<inkImage> = this.FrameImage(frame, n"itemSlot_dec", Vector2(122.0, 113.0), n"DpadDefault.borderColor", n"",
      HDRColor(0.3686, 0.9647, 1.0, 1.0), 0.1);
    decor.SetOpacity(0.1);

    let icon: ref<inkImage> = new inkImage();
    icon.SetAnchor(inkEAnchor.Centered);
    icon.SetAnchorPoint(Vector2(0.5, 0.5));
    icon.SetHAlign(inkEHorizontalAlign.Center);
    icon.SetVAlign(inkEVerticalAlign.Center);
    icon.SetSize(Vector2(84.0, 84.0));
    icon.SetFitToContent(false);
    icon.SetContentHAlign(inkEHorizontalAlign.Fill);
    icon.SetContentVAlign(inkEVerticalAlign.Fill);
    icon.SetVisible(false);
    icon.Reparent(frame);
    cell.icon = icon;
    this.SpawnItemDisplay(frame, cell);
    this.BuildChargeBar(frame, cell);

    // Count badge, bottom right of the frame (vanilla CounterCanvas).
    let counter: ref<inkCanvas> = new inkCanvas();
    counter.SetAnchor(inkEAnchor.BottomRight);
    counter.SetAnchorPoint(Vector2(1.0, 1.0));
    counter.SetHAlign(inkEHorizontalAlign.Right);
    counter.SetVAlign(inkEVerticalAlign.Bottom);
    counter.SetMargin(inkMargin(0.0, 0.0, -6.0, -8.0));
    counter.SetSize(Vector2(38.0, 36.0));
    counter.SetVisible(false);
    counter.Reparent(frame);
    let badge: ref<inkImage> = new inkImage();
    badge.SetAtlasResource(CPQuickslotHud.Atlas());
    badge.SetTexturePart(n"counterLabel");
    badge.SetAnchor(inkEAnchor.Fill);
    badge.SetTintColor(HDRColor(0.3686, 0.9647, 1.0, 1.0));
    badge.SetStyle(CPQuickslotHud.Style());
    badge.BindProperty(n"tintColor", n"DpadDefault.borderColor");
    badge.BindProperty(n"opacity", n"DpadDefault.counterOpacity");
    badge.Reparent(counter);
    let count: ref<inkText> = this.Text(counter, 34, n"Semi-Bold", HDRColor(0.0, 0.0, 0.0, 1.0));
    count.SetAnchor(inkEAnchor.Fill);
    count.SetFitToContent(false);
    count.SetStyle(CPQuickslotHud.Style());
    count.BindProperty(n"opacity", n"DpadDefault.counterOpacity");
    cell.counter = counter;
    cell.counterText = count;

    // Key box where vanilla shows the button icon, the same size.
    let keyBox: ref<inkCanvas> = new inkCanvas();
    keyBox.SetSize(this.m_keySize);
    keyBox.SetHAlign(inkEHorizontalAlign.Center);
    keyBox.Reparent(panel);
    cell.keyHint = CPQsKeyIcon.Spawn(this.m_host, keyBox);
    if !IsDefined(cell.keyHint) {
      let keyBg: ref<inkRectangle> = new inkRectangle();
      keyBg.SetAnchor(inkEAnchor.Centered);
      keyBg.SetAnchorPoint(Vector2(0.5, 0.5));
      keyBg.SetSize(Vector2(64.0, 64.0));
      keyBg.SetTintColor(HDRColor(0.0549, 0.0549, 0.0902, 1.0));
      keyBg.SetOpacity(0.7);
      keyBg.Reparent(keyBox);
      let key: ref<inkText> = this.Text(keyBox, 32, n"Semi-Bold", HDRColor(0.3686, 0.9647, 1.0, 1.0));
      key.SetAnchor(inkEAnchor.Fill);
      key.SetFitToContent(false);
      key.SetStyle(CPQuickslotHud.Style());
      key.BindProperty(n"tintColor", n"DpadDefault.iconColor");
      cell.key = key;
    }
    cell.keyCode = EInputKey.IK_None;
    cell.iconRecord = TDBID.None();
    cell.lastState = 9;
    return cell;
  }

  // v0.2.0: the vanilla cell's inner item display (HotkeyItem), centred in
  // the frame like the vanilla itemSlot (100 x 100). v0.2.4: the spawned
  // root keeps the layout of the file (top left of the slot, 100 x 100), as
  // in the vanilla cell; its icon, empty icon and count badge then sit where
  // the vanilla cell has them.
  private func SpawnItemDisplay(frame: ref<inkFlex>, cell: ref<CPQsCell>) {
    let host: ref<inkGameController> = this.m_host;
    if !IsDefined(host) || !IsDefined(this.m_inventory) {
      return;
    }
    let slot: ref<inkCanvas> = new inkCanvas();
    slot.SetName(n"itemSlot");
    slot.SetSize(Vector2(100.0, 100.0));
    slot.SetAnchor(inkEAnchor.Centered);
    slot.SetAnchorPoint(Vector2(0.5, 0.5));
    slot.SetHAlign(inkEHorizontalAlign.Center);
    slot.SetVAlign(inkEVerticalAlign.Center);
    slot.Reparent(frame);
    let w: wref<inkWidget> = host.SpawnFromLocal(slot, n"HotkeyItem");
    if !IsDefined(w) {
      w = host.SpawnFromExternal(slot, CPQuickslotHud.DpadHint(), n"HotkeyItem");
    }
    if !IsDefined(w) {
      frame.RemoveChild(slot);
      return;
    }
    let ctrl: wref<InventoryItemDisplayController> = w.GetController() as InventoryItemDisplayController;
    if !IsDefined(ctrl) {
      frame.RemoveChild(slot);
      return;
    }
    cell.item = ctrl;
    cell.itemWidget = slot;
    cell.itemShown = ItemID.None();
    cell.itemCount = -1;
    cell.itemMode = -1;
  }

  // v0.2.7 (issue #35): the vanilla charge bar, on top of the frame, the
  // item display and the icon (vanilla order). v0.2.8: a canvas laid over
  // the frame exactly like the frame pictures (frame size, centred), holding
  // two rectangles placed in frame units (PlaceChargeFill).
  private func BuildChargeBar(frame: ref<inkFlex>, cell: ref<CPQsCell>) {
    let bar: ref<inkCanvas> = new inkCanvas();
    bar.SetName(n"chargebarSize");
    bar.SetAnchor(inkEAnchor.Centered);
    bar.SetAnchorPoint(Vector2(0.5, 0.5));
    bar.SetHAlign(inkEHorizontalAlign.Center);
    bar.SetVAlign(inkEVerticalAlign.Center);
    bar.SetSize(Vector2(CPLogic.ChargeFrameWidth(), CPLogic.ChargeFrameHeight()));
    bar.SetOpacity(CPLogic.ChargeBarOpacity(false));
    bar.SetVisible(false);
    bar.Reparent(frame);
    cell.charge = bar;
    cell.chargeFill = this.ChargeRect(bar, n"chargebarBody");
    cell.chargeFoot = this.ChargeRect(bar, n"chargebarFoot");
    ArrayClear(cell.chargeBands);
    let i: Int32 = 0;
    while i < CPLogic.ChargeBands() {
      ArrayPush(cell.chargeBands, this.ChargeRect(bar, n"chargebarStep"));
      i += 1;
    }
  }

  private func ChargeRect(bar: ref<inkCanvas>, name: CName) -> ref<inkRectangle> {
    let rect: ref<inkRectangle> = new inkRectangle();
    rect.SetName(name);
    rect.SetAnchor(inkEAnchor.TopLeft);
    rect.SetAnchorPoint(Vector2(0.0, 0.0));
    rect.SetSize(Vector2(0.0, 0.0));
    rect.SetTintColor(HDRColor(0.3686, 0.9647, 1.0, 1.0));
    rect.SetStyle(CPQuickslotHud.Style());
    rect.BindProperty(n"tintColor", n"DpadDefault.hoverBackgroundColor");
    rect.SetVisible(false);
    rect.Reparent(bar);
    return rect;
  }

  // v0.2.8 (issue #35): the fill up to the charge line (frame units, see
  // CPLogic.ChargeFillTop); the foot below y 104. v0.2.9: the body is full
  // width from the cut corners' bottom (y 25) down; above it, steps of 5 rows
  // as wide as the frame at their top row, the top one ending at the line.
  private func PlaceChargeFill(cell: ref<CPQsCell>, fraction: Float) {
    let top: Float = CPLogic.ChargeFillTop(fraction);
    let footTop: Float = CPLogic.ChargeFootTop();
    let cut: Float = CPLogic.ChargeCutBottom();
    let body: ref<inkRectangle> = cell.chargeFill;
    if IsDefined(body) {
      let showBody: Bool = top < footTop;
      if showBody {
        let bodyTop: Float = MaxF(top, cut);
        let left: Float = CPLogic.ChargeBodyLeft(bodyTop);
        body.SetMargin(inkMargin(left, bodyTop, 0.0, 0.0));
        body.SetSize(Vector2(CPLogic.ChargeBodyRight(bodyTop) - left, footTop - bodyTop));
      }
      if NotEquals(body.IsVisible(), showBody) {
        body.SetVisible(showBody);
      }
    }
    let i: Int32 = 0;
    while i < ArraySize(cell.chargeBands) {
      let band: ref<inkRectangle> = cell.chargeBands[i];
      let bandBottom: Float = cut - CPLogic.ChargeStep() * Cast<Float>(i);
      let showBand: Bool = top < bandBottom;
      if IsDefined(band) {
        if showBand {
          // a fixed width per step: the frame's width at the step's top row
          let stepTop: Float = bandBottom - CPLogic.ChargeStep();
          let bandTop: Float = MaxF(top, stepTop);
          let bandLeft: Float = CPLogic.ChargeBodyLeft(stepTop);
          band.SetMargin(inkMargin(bandLeft, bandTop, 0.0, 0.0));
          band.SetSize(Vector2(CPLogic.ChargeBodyRight(stepTop) - bandLeft, bandBottom - bandTop));
        }
        if NotEquals(band.IsVisible(), showBand) {
          band.SetVisible(showBand);
        }
      }
      i += 1;
    }
    let foot: ref<inkRectangle> = cell.chargeFoot;
    if IsDefined(foot) {
      let start: Float = MaxF(top, footTop);
      let height: Float = CPLogic.ChargeFillBottom() - start;
      let showFoot: Bool = height > 0.0;
      if showFoot {
        foot.SetMargin(inkMargin(CPLogic.ChargeFootLeft(), start, 0.0, 0.0));
        foot.SetSize(Vector2(CPLogic.ChargeFillRight() - CPLogic.ChargeFootLeft(), height));
      }
      if NotEquals(foot.IsVisible(), showFoot) {
        foot.SetVisible(showFoot);
      }
    }
  }

  private func FrameImage(frame: ref<inkFlex>, part: CName, size: Vector2, tint: CName, opacity: CName, color: HDRColor,
    alpha: Float) -> ref<inkImage> {
    let img: ref<inkImage> = new inkImage();
    img.SetAtlasResource(CPQuickslotHud.Atlas());
    img.SetTexturePart(part);
    img.SetAnchor(inkEAnchor.Centered);
    img.SetAnchorPoint(Vector2(0.5, 0.5));
    img.SetHAlign(inkEHorizontalAlign.Center);
    img.SetVAlign(inkEVerticalAlign.Center);
    img.SetSize(size);
    img.SetTintColor(color);
    img.SetOpacity(alpha);
    img.SetStyle(CPQuickslotHud.Style());
    img.BindProperty(n"tintColor", tint);
    if NotEquals(opacity, n"") {
      img.BindProperty(n"opacity", opacity);
    }
    img.Reparent(frame);
    return img;
  }

  private func Text(parent: ref<inkCompoundWidget>, size: Int32, fontStyle: CName, color: HDRColor) -> ref<inkText> {
    let t: ref<inkText> = new inkText();
    t.SetFontFamily(CPQuickslotHud.Font());
    t.SetFontStyle(fontStyle);
    t.SetFontSize(size);
    t.SetTintColor(color);
    t.SetHorizontalAlignment(textHorizontalAlignment.Center);
    t.SetVerticalAlignment(textVerticalAlignment.Center);
    t.Reparent(parent);
    return t;
  }

  public func Destroy() {
    let parent: ref<inkCompoundWidget> = this.m_parent;
    let row: ref<inkHorizontalPanel> = this.m_row;
    if IsDefined(parent) && IsDefined(row) {
      parent.RemoveChild(row);
    }
    this.SetSandeFirst(false);
    ArrayClear(this.m_cells);
  }

  // Offset and scale from the settings.
  public func ApplyLayout(s: ref<CPSettings>) {
    let row: ref<inkHorizontalPanel> = this.m_row;
    if !IsDefined(row) {
      return;
    }
    let scale: Float = Cast<Float>(Min(Max(s.quickslotHudScale, 50), 200)) / 100.0;
    row.SetScale(Vector2(scale, scale));
    row.SetTranslation(Vector2(Cast<Float>(s.quickslotHudX), Cast<Float>(s.quickslotHudY)));
  }

  public func SetRowVisible(visible: Bool) {
    let row: ref<inkHorizontalPanel> = this.m_row;
    if IsDefined(row) && NotEquals(row.IsVisible(), visible) {
      row.SetVisible(visible);
      this.SetSandeFirst(visible);
    }
  }

  public func HostRemoteControlling() -> Bool {
    let host: ref<HotkeysWidgetController> = this.m_host as HotkeysWidgetController;
    return IsDefined(host) && host.CyberpsychoRemoteControlling();
  }

  public func SetSlot(index: Int32, v: ref<CPQsView>) {
    if index < 0 || index >= ArraySize(this.m_cells) || !IsDefined(v) {
      return;
    }
    let cell: ref<CPQsCell> = this.m_cells[index];
    let root: ref<inkFlex> = cell.root;
    if !IsDefined(root) {
      return;
    }
    if NotEquals(root.IsVisible(), v.shown) {
      root.SetVisible(v.shown);
      this.Respace();
    }
    if !v.shown {
      return;
    }
    if NotEquals(cell.keyCode, v.keyCode) {
      cell.keyCode = v.keyCode;
      let hint: ref<inkInputDisplayController> = cell.keyHint;
      if IsDefined(hint) {
        CPQsKeyIcon.Set(hint, v.keyCode);
      }
    }
    if IsDefined(cell.key) && NotEquals(cell.key.GetText(), v.key) {
      cell.key.SetText(v.key);
    }
    // v0.2.0: the game's item display, set up only when item or count change.
    // Modes: 0 empty look (the display's empty image, or none), 1 owned item.
    // v0.2.6 (issue #30): an assigned slot whose item is used up (or not
    // installed) has the empty look too. Up to 0.2.5 it was mode 2: display
    // hidden and the item's picture drawn into the cell's own fallback image
    // (stretched to that image's box) under a red (Unavailable) frame.
    let display: ref<InventoryItemDisplayController> = cell.item;
    let useDisplay: Bool = IsDefined(display) && IsDefined(this.m_inventory);
    let owned: Bool = v.assigned && ItemID.IsValid(v.item);
    if useDisplay {
      let mode: Int32 = owned ? 1 : 0;
      let count: Int32 = v.showCount ? Max(v.count, 0) : 0;
      if mode != cell.itemMode || v.item != cell.itemShown || count != cell.itemCount {
        cell.itemMode = mode;
        cell.itemShown = v.item;
        cell.itemCount = count;
        let data: InventoryItemData;
        if mode == 1 {
          data = this.m_inventory.GetItemDataFromIDInLoadout(v.item);
          InventoryItemData.SetQuantity(data, count);
        }
        display.cyberpsychoEmptyIcon = v.emptyIcon;
        cell.emptyIcon = v.emptyIcon;
        display.Setup(data, ItemDisplayContext.DPAD_RADIAL);
        display.CyberpsychoApplyEmptyIcon();
        if IsDefined(cell.itemWidget) && !cell.itemWidget.IsVisible() {
          cell.itemWidget.SetVisible(true);
        }
      } else {
        if mode == 0 && NotEquals(cell.emptyIcon, v.emptyIcon) {
          // The setting changed while the cell stays empty.
          cell.emptyIcon = v.emptyIcon;
          display.cyberpsychoEmptyIcon = v.emptyIcon;
          display.CyberpsychoApplyEmptyIcon();
        }
      }
    }
    // Own icon (fallback without the game's item display, owned items only):
    // requested only when the record changes. v0.2.6: never for a used-up
    // item (that was the stretched picture of issue #30).
    if useDisplay || !owned {
      if cell.icon.IsVisible() {
        cell.icon.SetVisible(false);
      }
      cell.iconRecord = TDBID.None();
    }
    if !useDisplay && owned && v.record != cell.iconRecord {
      cell.iconRecord = v.record;
      if TDBID.IsValid(v.record) {
        let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(v.record);
        let iconName: String = UIInventoryItemsManager.ResolveItemIconName(v.record, rec, false);
        if StrLen(iconName) > 0 {
          InkImageUtils.RequestSetImage(this.m_host, cell.icon, TDBID.Create(iconName));
          cell.icon.SetVisible(true);
        } else {
          cell.icon.SetVisible(false);
        }
      } else {
        cell.icon.SetVisible(false);
      }
    }
    if v.state != cell.lastState {
      cell.lastState = v.state;
      let alpha: Float = v.state == 2 ? 0.45 : 1.0;
      switch v.state {
        case 1:
          root.SetState(n"Default");
          break;
        case 2:
          root.SetState(n"Unavailable");
          break;
        case 3:
          root.SetState(n"ActiveInterruptible");
          break;
        default:
          root.SetState(n"Default");
          break;
      }
      cell.icon.SetOpacity(alpha);
      if IsDefined(cell.itemWidget) {
        cell.itemWidget.SetOpacity(alpha);
      }
    }
    // Count badge (own badge only without the game's item display; v0.2.6:
    // not for a used-up item, the cell looks empty).
    let showCount: Bool = owned && v.showCount && !useDisplay;
    if NotEquals(cell.counter.IsVisible(), showCount) {
      cell.counter.SetVisible(showCount);
    }
    if showCount {
      let text: String = IntToString(Max(v.count, 0));
      if NotEquals(cell.counterText.GetText(), text) {
        cell.counterText.SetText(text);
        cell.counter.SetSize(Vector2(18.0 + 20.0 * Cast<Float>(StrLen(text)), 36.0));
      }
    }
    // Recharge: a fill rising from the bottom of the frame while it refills.
    // v0.2.7 (issue #35): the vanilla bar (BuildChargeBar). v0.2.8: two
    // rectangles with a straight top inside the frame (PlaceChargeFill).
    let cooling: Bool = CPLogic.ChargeBarShown(v.assigned, v.fraction);
    if NotEquals(cell.charge.IsVisible(), cooling) {
      cell.charge.SetVisible(cooling);
    }
    if cooling {
      this.PlaceChargeFill(cell, v.fraction);
      cell.charge.SetOpacity(v.barOpacity);
    }
    // An empty slot shows only its frame, the display's empty look and key.
    if !v.assigned && cell.icon.IsVisible() {
      cell.icon.SetVisible(false);
    }
  }

}

// The game's input icon: ButtonHintListItem (buttonhints.inkwidget) is
// spawned, its input display is moved into the box, the rest dropped. Used
// by the HUD cells and (v0.2.0) the Quick Access cells in the inventory.
public abstract class CPQsKeyIcon {
  public static func Spawn(host: ref<inkGameController>, box: ref<inkCanvas>) -> wref<inkInputDisplayController> {
    if !IsDefined(host) || !IsDefined(box) {
      return null;
    }
    let item: wref<inkWidget> = host.SpawnFromExternal(box, r"base\\gameplay\\gui\\common\\buttonhints.inkwidget",
      n"ButtonHintListItem");
    if !IsDefined(item) {
      return null;
    }
    let hint: wref<ButtonHintListItem> = item.GetController() as ButtonHintListItem;
    let display: wref<inkWidget>;
    let ctrl: wref<inkInputDisplayController>;
    if IsDefined(hint) {
      display = hint.CyberpsychoInputDisplay();
    }
    if IsDefined(display) {
      ctrl = display.GetController() as inkInputDisplayController;
    }
    if !IsDefined(ctrl) {
      box.RemoveChild(item);
      return null;
    }
    display.Reparent(box);
    display.SetAnchor(inkEAnchor.Centered);
    display.SetAnchorPoint(Vector2(0.5, 0.5));
    display.SetHAlign(inkEHorizontalAlign.Center);
    display.SetVAlign(inkEVerticalAlign.Center);
    box.RemoveChild(item);
    return ctrl;
  }

  public static func Set(ctrl: ref<inkInputDisplayController>, key: EInputKey) {
    if !IsDefined(ctrl) {
      return;
    }
    let data: inkInputKeyData;
    inkInputKeyData.SetInputKey(data, key);
    ctrl.SetInputKey(data);
  }
}

// The input display of a spawned button hint (its own field is private).
@addMethod(ButtonHintListItem)
public func CyberpsychoInputDisplay() -> wref<inkWidget> {
  return inkWidgetRef.Get(this.m_inputDisplay);
}

// ---------------------------------------------------------------- host hooks
// HotkeysWidgetController is an ink game controller: these run on the UI
// (game) thread and only build or remove widgets and register the row with
// the system.
@addField(HotkeysWidgetController)
private let m_cyberpsychoHud: ref<CPQuickslotHud>;

@addField(HotkeysWidgetController)
private let m_cyberpsychoPsm: wref<IBlackboard>;

@addField(HotkeysWidgetController)
private let m_cyberpsychoDeviceBB: ref<CallbackHandle>;

@addField(HotkeysWidgetController)
private let m_cyberpsychoRemoteBB: ref<CallbackHandle>;

@addField(HotkeysWidgetController)
private let m_cyberpsychoRemoteDataBB: ref<CallbackHandle>;

@addField(HotkeysWidgetController)
private let m_cyberpsychoRemoteData: Bool;

@addMethod(HotkeysWidgetController)
public func CyberpsychoRemoteControlling() -> Bool {
  return this.m_cyberpsychoRemoteData;
}

@addMethod(HotkeysWidgetController)
private func CyberpsychoRefreshHud() {
  let player: ref<PlayerPuppet> = this.GetPlayerControlledObject() as PlayerPuppet;
  if !IsDefined(player) {
    return;
  }
  let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(player.GetGame());
  if IsDefined(sys) {
    sys.GetQuickslots().RefreshHud(player, sys);
  }
}

@addMethod(HotkeysWidgetController)
protected cb func OnCyberpsychoControlChanged(value: Bool) -> Bool {
  this.CyberpsychoRefreshHud();
  return true;
}

@addMethod(HotkeysWidgetController)
protected cb func OnCyberpsychoRemoteVehicleChanged(value: EntityID) -> Bool {
  this.CyberpsychoRefreshHud();
  return true;
}

@addMethod(HotkeysWidgetController)
protected cb func OnCyberpsychoRemoteDataChanged(value: Variant) -> Bool {
  let data: RemoteControlDrivingUIData = FromVariant<RemoteControlDrivingUIData>(value);
  this.m_cyberpsychoRemoteData = IsDefined(data.remoteControlledVehicle);
  this.CyberpsychoRefreshHud();
  return true;
}

@addMethod(HotkeysWidgetController)
private func CyberpsychoAttachHud(player: ref<GameObject>) {
  if !IsDefined(player) {
    return;
  }
  let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(player.GetGame());
  let w: wref<inkWidget> = inkWidgetRef.Get(this.m_dpadHintsPanel);
  let parent: ref<inkCompoundWidget> = w as inkCompoundWidget;
  if !IsDefined(sys) || !IsDefined(parent) {
    return;
  }
  this.CyberpsychoDetachHud();
  let hud: ref<CPQuickslotHud> = new CPQuickslotHud();
  hud.Build(this, parent, player as PlayerPuppet);
  this.m_cyberpsychoHud = hud;
  this.m_cyberpsychoRemoteData = this.m_isRemoteControllingVehicle;
  let puppet: ref<PlayerPuppet> = player as PlayerPuppet;
  if IsDefined(puppet) {
    let psm: ref<IBlackboard> = puppet.GetPlayerStateMachineBlackboard();
    if IsDefined(psm) {
      let def: ref<PlayerStateMachineDef> = GetAllBlackboardDefs().PlayerStateMachine;
      this.m_cyberpsychoPsm = psm;
      this.m_cyberpsychoDeviceBB = psm.RegisterListenerBool(def.IsControllingDevice, this, n"OnCyberpsychoControlChanged");
      this.m_cyberpsychoRemoteBB = psm.RegisterListenerEntityID(def.EntityIDVehicleRemoteControlled, this, n"OnCyberpsychoRemoteVehicleChanged");
    }
  }
  let vehicleBB: wref<IBlackboard> = this.GetBlackboardSystem().Get(GetAllBlackboardDefs().UI_ActiveVehicleData);
  if IsDefined(vehicleBB) {
    this.m_cyberpsychoRemoteDataBB = vehicleBB.RegisterListenerVariant(GetAllBlackboardDefs().UI_ActiveVehicleData.RemoteControlledVehicleData, this, n"OnCyberpsychoRemoteDataChanged");
  }
  sys.AttachHud(hud);
}

@addMethod(HotkeysWidgetController)
private func CyberpsychoDetachHud() {
  let psm: ref<IBlackboard> = this.m_cyberpsychoPsm;
  let def: ref<PlayerStateMachineDef> = GetAllBlackboardDefs().PlayerStateMachine;
  if IsDefined(psm) && IsDefined(def) {
    if IsDefined(this.m_cyberpsychoDeviceBB) {
      psm.UnregisterListenerBool(def.IsControllingDevice, this.m_cyberpsychoDeviceBB);
    }
    if IsDefined(this.m_cyberpsychoRemoteBB) {
      psm.UnregisterListenerEntityID(def.EntityIDVehicleRemoteControlled, this.m_cyberpsychoRemoteBB);
    }
  }
  let vehicleBB: wref<IBlackboard> = this.GetBlackboardSystem().Get(GetAllBlackboardDefs().UI_ActiveVehicleData);
  if IsDefined(vehicleBB) && IsDefined(this.m_cyberpsychoRemoteDataBB) {
    vehicleBB.UnregisterListenerVariant(GetAllBlackboardDefs().UI_ActiveVehicleData.RemoteControlledVehicleData, this.m_cyberpsychoRemoteDataBB);
  }
  this.m_cyberpsychoDeviceBB = null;
  this.m_cyberpsychoRemoteBB = null;
  this.m_cyberpsychoRemoteDataBB = null;
  this.m_cyberpsychoRemoteData = false;
  this.m_cyberpsychoPsm = null;
  let hud: ref<CPQuickslotHud> = this.m_cyberpsychoHud;
  if !IsDefined(hud) {
    return;
  }
  let owner: ref<GameObject> = this.GetPlayerControlledObject();
  if IsDefined(owner) {
    let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(owner.GetGame());
    if IsDefined(sys) {
      sys.DetachHud(hud);
    }
  }
  hud.Destroy();
  this.m_cyberpsychoHud = null;
}

@wrapMethod(HotkeysWidgetController)
protected cb func OnPlayerAttach(player: ref<GameObject>) -> Bool {
  let result: Bool = wrappedMethod(player);
  this.CyberpsychoAttachHud(player);
  return result;
}

@wrapMethod(HotkeysWidgetController)
protected cb func OnPlayerDetach(player: ref<GameObject>) -> Bool {
  this.CyberpsychoDetachHud();
  return wrappedMethod(player);
}
