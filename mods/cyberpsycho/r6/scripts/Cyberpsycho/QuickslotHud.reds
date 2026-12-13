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

module Cyberpsycho

public class CPQsCell {
  public let root: wref<inkFlex>;
  public let keyHint: wref<inkInputDisplayController>;
  public let keyCode: EInputKey;
  public let icon: wref<inkImage>;
  public let charge: wref<inkRectangle>;
  public let counter: wref<inkCanvas>;
  public let counterText: wref<inkText>;
  public let key: wref<inkText>;
  public let iconRecord: TweakDBID;
  public let lastState: Int32;
}

public class CPQuickslotHud {
  private let m_host: wref<inkGameController>;
  private let m_parent: wref<inkCompoundWidget>;
  private let m_row: wref<inkHorizontalPanel>;
  private let m_cells: array<ref<CPQsCell>>;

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
  private let m_gap: Float;
  private let m_keyGap: Float;
  private let m_keySize: Vector2;

  public func Build(host: ref<inkGameController>, parent: ref<inkCompoundWidget>) {
    this.m_host = host;
    this.m_parent = parent;
    let report: String = this.Measure(parent);
    let row: ref<inkHorizontalPanel> = new inkHorizontalPanel();
    row.SetName(n"cyberpsycho_quickslots");
    row.SetFitToContent(true);
    row.SetChildMargin(inkMargin(0.0, 0.0, this.m_gap, 0.0));
    row.SetHAlign(inkEHorizontalAlign.Left);
    row.SetVAlign(inkEVerticalAlign.Center);
    row.SetRenderTransformPivot(Vector2(0.0, 0.0));
    row.Reparent(parent);
    this.m_row = row;
    ArrayClear(this.m_cells);
    let icons: Int32 = 0;
    let i: Int32 = 0;
    while i < CPQuickslots.MaxSlots() {
      let cell: ref<CPQsCell> = this.BuildCell(row, i);
      if IsDefined(cell.keyHint) {
        icons += 1;
      }
      ArrayPush(this.m_cells, cell);
      i += 1;
    }
    CPLog("quickslot HUD: " + report + "; key labels: " + IntToString(icons) + " of "
      + IntToString(CPQuickslots.MaxSlots()) + " as game input icons (else text)");
  }

  // Reads the vanilla cell geometry: the host panel's gap, the grenade
  // cell's size (library item "gadget"), its inner panel's gap between frame
  // and key, and the key box (inputDisplayController > container).
  private func Measure(parent: ref<inkCompoundWidget>) -> String {
    this.m_cellSize = Vector2(100.0, 100.0);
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
      + FloatToStringPrec(this.m_cellSize.Y, 0) + ", gap " + FloatToStringPrec(this.m_gap, 0) + ", key gap "
      + FloatToStringPrec(this.m_keyGap, 0) + ", key box " + FloatToStringPrec(this.m_keySize.X, 0) + "x"
      + FloatToStringPrec(this.m_keySize.Y, 0) + ", panel children " + IntToString(parent.GetNumChildren());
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
    root.Reparent(row);
    cell.root = root;

    let panel: ref<inkVerticalPanel> = new inkVerticalPanel();
    panel.SetFitToContent(true);
    panel.SetChildMargin(inkMargin(0.0, this.m_keyGap, 0.0, 0.0));
    panel.SetHAlign(inkEHorizontalAlign.Center);
    panel.SetVAlign(inkEVerticalAlign.Top);
    panel.Reparent(root);

    let frame: ref<inkCanvas> = new inkCanvas();
    frame.SetSize(this.m_cellSize);
    frame.SetHAlign(inkEHorizontalAlign.Center);
    frame.Reparent(panel);
    this.FrameImage(frame, n"itemSlot_bg", Vector2(120.0, 113.0), n"DpadDefault.background", n"DpadDefault.backgroundOpacity",
      HDRColor(0.0549, 0.0549, 0.0902, 1.0), 0.85);

    let charge: ref<inkRectangle> = new inkRectangle();
    charge.SetAnchor(inkEAnchor.BottomCenter);
    charge.SetAnchorPoint(Vector2(0.5, 1.0));
    charge.SetMargin(inkMargin(0.0, 0.0, 0.0, -4.0));
    charge.SetSize(Vector2(108.0, 0.0));
    charge.SetTintColor(HDRColor(0.3686, 0.9647, 1.0, 1.0));
    charge.SetStyle(CPQuickslotHud.Style());
    charge.BindProperty(n"tintColor", n"DpadDefault.hoverBackgroundColor");
    charge.SetOpacity(0.18);
    charge.SetVisible(false);
    charge.Reparent(frame);
    cell.charge = charge;

    this.FrameImage(frame, n"itemSlot_fg", Vector2(123.0, 116.0), n"DpadDefault.borderColor", n"DpadDefault.borderOpacity",
      HDRColor(0.3686, 0.9647, 1.0, 1.0), 0.8);
    let decor: ref<inkImage> = this.FrameImage(frame, n"itemSlot_dec", Vector2(122.0, 113.0), n"DpadDefault.borderColor", n"",
      HDRColor(0.3686, 0.9647, 1.0, 1.0), 0.1);
    decor.SetOpacity(0.1);

    let icon: ref<inkImage> = new inkImage();
    icon.SetAnchor(inkEAnchor.Centered);
    icon.SetAnchorPoint(Vector2(0.5, 0.5));
    icon.SetSize(Vector2(84.0, 84.0));
    icon.SetFitToContent(false);
    icon.SetContentHAlign(inkEHorizontalAlign.Fill);
    icon.SetContentVAlign(inkEVerticalAlign.Fill);
    icon.SetVisible(false);
    icon.Reparent(frame);
    cell.icon = icon;

    // Count badge, bottom right of the frame (vanilla CounterCanvas).
    let counter: ref<inkCanvas> = new inkCanvas();
    counter.SetAnchor(inkEAnchor.BottomRight);
    counter.SetAnchorPoint(Vector2(1.0, 1.0));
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
    cell.keyHint = this.SpawnKeyIcon(keyBox);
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

  // The game's input icon: ButtonHintListItem (buttonhints.inkwidget) is
  // spawned, its input display is moved into the key box, the rest dropped.
  private func SpawnKeyIcon(keyBox: ref<inkCanvas>) -> wref<inkInputDisplayController> {
    let host: ref<inkGameController> = this.m_host;
    if !IsDefined(host) {
      return null;
    }
    let item: wref<inkWidget> = host.SpawnFromExternal(keyBox, r"base\\gameplay\\gui\\common\\buttonhints.inkwidget",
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
      keyBox.RemoveChild(item);
      return null;
    }
    display.Reparent(keyBox);
    display.SetAnchor(inkEAnchor.Centered);
    display.SetAnchorPoint(Vector2(0.5, 0.5));
    display.SetHAlign(inkEHorizontalAlign.Center);
    display.SetVAlign(inkEVerticalAlign.Center);
    keyBox.RemoveChild(item);
    return ctrl;
  }

  private func FrameImage(frame: ref<inkCanvas>, part: CName, size: Vector2, tint: CName, opacity: CName, color: HDRColor,
    alpha: Float) -> ref<inkImage> {
    let img: ref<inkImage> = new inkImage();
    img.SetAtlasResource(CPQuickslotHud.Atlas());
    img.SetTexturePart(part);
    img.SetAnchor(inkEAnchor.Centered);
    img.SetAnchorPoint(Vector2(0.5, 0.5));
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
    }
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
    }
    if !v.shown {
      return;
    }
    if NotEquals(cell.keyCode, v.keyCode) {
      cell.keyCode = v.keyCode;
      let hint: ref<inkInputDisplayController> = cell.keyHint;
      if IsDefined(hint) {
        let data: inkInputKeyData;
        inkInputKeyData.SetInputKey(data, v.keyCode);
        hint.SetInputKey(data);
      }
    }
    if IsDefined(cell.key) && NotEquals(cell.key.GetText(), v.key) {
      cell.key.SetText(v.key);
    }
    // Icon: requested only when the record changes.
    if v.record != cell.iconRecord {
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
      switch v.state {
        case 1:
          root.SetState(n"Default");
          cell.icon.SetOpacity(1.0);
          break;
        case 2:
          root.SetState(n"Unavailable");
          cell.icon.SetOpacity(0.45);
          break;
        case 3:
          root.SetState(n"ActiveInterruptible");
          cell.icon.SetOpacity(1.0);
          break;
        default:
          root.SetState(n"Default");
          cell.icon.SetOpacity(1.0);
          break;
      }
    }
    // Count badge.
    let showCount: Bool = v.assigned && v.showCount;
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
    // Recharge: a bar rising from the bottom of the frame while it refills.
    let cooling: Bool = v.assigned && v.fraction < 0.999;
    if NotEquals(cell.charge.IsVisible(), cooling) {
      cell.charge.SetVisible(cooling);
    }
    if cooling {
      cell.charge.SetSize(Vector2(108.0, 104.0 * ClampF(v.fraction, 0.0, 1.0)));
    }
    // An empty slot shows only its frame and key.
    if !v.assigned && cell.icon.IsVisible() {
      cell.icon.SetVisible(false);
    }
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
  hud.Build(this, parent);
  this.m_cyberpsychoHud = hud;
  sys.AttachHud(hud);
}

@addMethod(HotkeysWidgetController)
private func CyberpsychoDetachHud() {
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
