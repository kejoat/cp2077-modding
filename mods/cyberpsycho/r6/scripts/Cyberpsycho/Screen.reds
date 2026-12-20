// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// "Compact layout" of the Cyberware screen (v0.1.6). One controller draws both
// variants: RipperDocGameController (ripperdoc and the inventory's Cyberware
// tab). Vanilla spawns one grid per body part (CyberwareInventoryMiniGrid,
// library items CWInventoryMiniGridLeft / Right of ripperdoc.inkwidget) into a
// fixed anchor (inkCompoundRef, margin = position) and fills it with one slot
// widget per entry of the saved slot array, all in one row. Cyberware-EX does
// not lay the groups out: it only shifts the two meters outward (in their
// OnInitialize / intro-finished callbacks), so with more slots its rows just
// get longer. Order here: SpawnMinigrids -> (async) OnMinigridSpawned per
// grid -> SetupData -> (async) OnSlotSpawned per slot.
//
// What this file does, with the layout from CPLayoutLogic.Compute (Layout.reds):
// - SpawnMinigrids: count the drawn slots, compute the layout, log it, put
//   the legs anchor behind the body (before paperDollWrapper in "wrapper").
// - OnMinigridSpawned: move the grid's anchor (before vanilla caches it as
//   the grid's home margin).
// - When the grid's last slot widget has spawned: add the other rows of that
//   body part as extra grids (the same library items, so the same look and
//   label) inside the vanilla grid's root, and reparent the slot widgets into
//   them. Being children of the root they fade, slide and hide with it.
// - When vanilla moves a grid away from home (item list, selector) the slots
//   go back into the vanilla grid ("fold"); back home they are split again.
//   UpdateMinigrids folds before vanilla touches the widgets and re-splits
//   after it (and re-lays out if a slot count changed).
// - v0.2.13 (issue #90): both meters are drawn above the slot rows again
//   (Cyberware-EX moves them below), and their hover areas are trimmed to
//   the bars; see "meters above the slots" at the end.
// The slot widgets, their controllers, callbacks and indices are never
// replaced, only reparented. Off: nothing here runs (Cyberware-EX's screen).

module Cyberpsycho

@addField(RipperDocGameController)
private let cpLayout: array<ref<CPLayoutSeg>>;

@addField(RipperDocGameController)
private let cpLayoutOn: Bool;

@addField(RipperDocGameController)
private let cpLayoutKey: String;

@addField(CyberwareInventoryMiniGrid)
private let cpHolder: wref<inkCompoundWidget>;

@addField(CyberwareInventoryMiniGrid)
private let cpSegs: array<wref<CyberwareInventoryMiniGrid>>;

@addField(CyberwareInventoryMiniGrid)
private let cpSegFirst: array<Int32>;

@addField(CyberwareInventoryMiniGrid)
private let cpSegCount: array<Int32>;

@addField(CyberwareInventoryMiniGrid)
private let cpMainCount: Int32;

@addField(CyberwareInventoryMiniGrid)
private let cpManaged: Bool;

@addField(CyberwareInventoryMiniGrid)
private let cpHollow: Bool;

@addField(CyberwareInventoryMiniGrid)
private let cpSplit: Bool;

@addField(CyberwareInventoryMiniGrid)
private let cpAway: Bool;

@if(ModuleExists("CyberwareEx"))
public func CPCwexInstalled() -> Bool {
  return true;
}

@if(!ModuleExists("CyberwareEx"))
public func CPCwexInstalled() -> Bool {
  return false;
}

public abstract class CPScreen {
  public static func AreaOf(id: Int32) -> gamedataEquipmentArea {
    switch id {
      case 0: return gamedataEquipmentArea.FrontalCortexCW;
      case 1: return gamedataEquipmentArea.MusculoskeletalSystemCW;
      case 2: return gamedataEquipmentArea.NervousSystemCW;
      case 3: return gamedataEquipmentArea.IntegumentarySystemCW;
      case 4: return gamedataEquipmentArea.SystemReplacementCW;
      case 5: return gamedataEquipmentArea.HandsCW;
      case 6: return gamedataEquipmentArea.ArmsCW;
      case 7: return gamedataEquipmentArea.CardiovascularSystemCW;
      case 8: return gamedataEquipmentArea.EyesCW;
      case 9: return gamedataEquipmentArea.LegsCW;
      default: return gamedataEquipmentArea.Invalid;
    }
  }

  public static func IdOf(area: gamedataEquipmentArea) -> Int32 {
    let i: Int32 = 0;
    while i < 10 {
      if Equals(CPScreen.AreaOf(i), area) {
        return i;
      }
      i += 1;
    }
    return -1;
  }

  public static func HasCwex() -> Bool {
    return CPCwexInstalled();
  }

  public static func SideName(side: Int32) -> String {
    switch side {
      case 0: return "left";
      case 1: return "right";
      default: return "centre";
    }
  }

  // Segments of one body part, by first slot.
  public static func SegsOf(layout: array<ref<CPLayoutSeg>>, id: Int32) -> array<ref<CPLayoutSeg>> {
    let out: array<ref<CPLayoutSeg>>;
    let first: Int32 = 0;
    let found: Bool = true;
    while found {
      found = false;
      let i: Int32 = 0;
      while i < ArraySize(layout) {
        if layout[i].area == id && layout[i].first == first {
          ArrayPush(out, layout[i]);
          first += Max(layout[i].count, 1);
          found = true;
        }
        i += 1;
      }
    }
    return out;
  }

  public static func Describe(counts: array<Int32>, layout: array<ref<CPLayoutSeg>>, cwex: Bool) -> String {
    let s: String = "counts";
    let i: Int32 = 0;
    while i < ArraySize(counts) {
      s += " " + CPSlots.AreaName(CPScreen.AreaOf(i)) + "=" + IntToString(counts[i]);
      i += 1;
    }
    s += "; Cyberware-EX " + (cwex ? "yes" : "no");
    // v0.2.13 (issue #90): cells under the armor meter's value labels.
    s += "; under the armor meter " + IntToString(CPLayoutLogic.UnderCells(layout, CPLayoutLogic.MeterLimitRight(cwex)));
    i = 0;
    while i < ArraySize(layout) {
      let g: ref<CPLayoutSeg> = layout[i];
      s += " | " + CPSlots.AreaName(CPScreen.AreaOf(g.area)) + " slots " + IntToString(g.first + 1) + "-"
        + IntToString(g.first + g.count) + ": " + CPScreen.SideName(g.side) + " row " + IntToString(g.row)
        + ", inner edge x=" + IntToString(g.edge) + ", label y=" + IntToString(g.top) + ", width "
        + IntToString(CPLayoutLogic.Width(g.count)) + (g.crammed ? " (CRAMMED: does not fit)" : "");
      i += 1;
    }
    return s;
  }
}

// ------------------------------------------------------------ controller
@wrapMethod(RipperDocGameController)
private final func SpawnMinigrids() {
  // v0.2.1: decided once per screen opening, before the layout counts.
  let hideFace: Bool = CPFaceCell.Decide(this.m_player);
  if hideFace && IsDefined(this.m_player) {
    CPTrace(this.m_player.GetGame(), "screen: no faceplate owned, the faceplate cell is hidden");
  }
  this.CyberpsychoComputeLayout();
  wrappedMethod();
}

@addMethod(RipperDocGameController)
private func CyberpsychoCounts() -> array<Int32> {
  let counts: array<Int32>;
  let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(this.m_player);
  let i: Int32 = 0;
  while i < 10 {
    let n: Int32 = IsDefined(data) ? Max(data.CyberpsychoVisibleCount(CPScreen.AreaOf(i)), 0) : 0;
    // v0.2.1: a hidden faceplate cell is not counted (it is drawn when unlocked).
    if n > 1 && CPFaceCell.Hidden(data, this.m_player.GetGame(), CPScreen.AreaOf(i), 1) {
      n -= 1;
    }
    ArrayPush(counts, n);
    i += 1;
  }
  return counts;
}

@addMethod(RipperDocGameController)
private func CyberpsychoVariantName() -> String {
  return Equals(this.m_screen, CyberwareScreenType.Ripperdoc) ? "ripperdoc" : "inventory";
}

@addMethod(RipperDocGameController)
private func CyberpsychoComputeLayout() -> Bool {
  ArrayClear(this.cpLayout);
  this.cpLayoutOn = false;
  if !IsDefined(this.m_player) {
    return false;
  }
  let s: ref<CPSettings> = CPGetSettings(this.m_player.GetGame());
  if !IsDefined(s) || !s.compactLayout {
    return false;
  }
  let counts: array<Int32> = this.CyberpsychoCounts();
  let cwex: Bool = CPScreen.HasCwex();
  this.cpLayout = CPLayoutLogic.Compute(counts, CPLayoutLogic.MeterLimitLeft(cwex), CPLayoutLogic.MeterLimitRight(cwex),
    CPLayoutLogic.UnderLimitRight(cwex));
  this.cpLayoutOn = ArraySize(this.cpLayout) > 0;
  let key: String = CPScreen.Describe(counts, this.cpLayout, cwex);
  let changed: Bool = NotEquals(key, this.cpLayoutKey);
  this.cpLayoutKey = key;
  let legs: String = "";
  if this.cpLayoutOn {
    legs = this.CyberpsychoLegsBehindBody();
  }
  // v0.1.9: one line per screen variant and layout (the ripperdoc and the
  // inventory tab used to share one line).
  let variant: String = this.CyberpsychoVariantName();
  let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(this.m_player.GetGame());
  if IsDefined(sys) && sys.TakeLayoutLog(variant + ": " + key) {
    CPLog("screen layout (" + variant + "): " + key + " | legs anchor: " + legs);
  }
  return changed;
}

// The legs row sits behind the body: its anchor has to be drawn before
// paperDollWrapper in the shared canvas "wrapper", so the doll draws over it
// (the doll widgets are not interactive, so the slots still get the mouse).
// v0.1.9: the anchor swaps places with the widget right before the doll
// (tooltipAnchors in 2.51, a 0x0 canvas whose two children only serve as
// tooltip positions), so every other child keeps its index. The doll's zoom
// and fade animations (ripperdoc_animations.inkanim) address their widgets
// by child index (wrapper child 7 = paperDollWrapper). v0.1.6-0.1.8 inserted
// the legs anchor at the doll's index instead, so those animations hit the
// legs grid: opening a body part's item list (what buying at a ripperdoc
// does) faded its label and slots out for good, and the doll stopped
// zooming. Returns what was done, for the log.
@addMethod(RipperDocGameController)
private func CyberpsychoLegsBehindBody() -> String {
  let legs: wref<inkWidget> = inkWidgetRef.Get(this.m_legsAnchor);
  if !IsDefined(legs) {
    return "no legs anchor";
  }
  let wrapper: wref<inkCompoundWidget> = legs.GetParentWidget() as inkCompoundWidget;
  if !IsDefined(wrapper) {
    return "no parent";
  }
  let doll: Int32 = -1;
  let own: Int32 = -1;
  let i: Int32 = 0;
  while i < wrapper.GetNumChildren() {
    let w: wref<inkWidget> = wrapper.GetWidgetByIndex(i);
    if IsDefined(w) && Equals(w.GetName(), n"paperDollWrapper") {
      doll = i;
    }
    if w == legs {
      own = i;
    }
    i += 1;
  }
  let info: String = NameToString(wrapper.GetName()) + " children " + IntToString(wrapper.GetNumChildren())
    + ", legs " + IntToString(own) + ", doll " + IntToString(doll);
  if doll < 1 || own < 0 {
    return info + ": not found, left in front of the body";
  }
  if own < doll {
    return info + ": already behind the body";
  }
  let before: wref<inkWidget> = wrapper.GetWidgetByIndex(doll - 1);
  let beforeName: String = NameToString(before.GetName());
  // before -> the legs' index, then the legs -> the index right before the
  // doll; ReorderChild removes and inserts, so the doll and everything
  // between keep their indices.
  wrapper.ReorderChild(before, own);
  wrapper.ReorderChild(legs, doll - 1);
  let dollNow: Int32 = -1;
  let legsNow: Int32 = -1;
  i = 0;
  while i < wrapper.GetNumChildren() {
    let w: wref<inkWidget> = wrapper.GetWidgetByIndex(i);
    if IsDefined(w) && Equals(w.GetName(), n"paperDollWrapper") {
      dollNow = i;
    }
    if w == legs {
      legsNow = i;
    }
    i += 1;
  }
  let result: String = info + ": swapped with " + beforeName + " -> legs " + IntToString(legsNow) + ", doll "
    + IntToString(dollNow);
  if dollNow != doll || legsNow >= dollNow {
    result += " (UNEXPECTED: the doll's animations may hit the wrong widget)";
  }
  CPTrace(this.m_player.GetGame(), "screen: " + result);
  return result;
}

// Origin of a body part's vanilla grid (its anchor margin); false if the
// layout has no row for it.
@addMethod(RipperDocGameController)
private func CyberpsychoHostOrigin(id: Int32, out x: Int32, out y: Int32) -> Bool {
  let segs: array<ref<CPLayoutSeg>> = CPScreen.SegsOf(this.cpLayout, id);
  if ArraySize(segs) == 0 {
    return false;
  }
  x = CPLayoutLogic.HostOriginX(segs[0], CPLayoutLogic.VariantLeft(id));
  y = segs[0].top;
  return true;
}

@wrapMethod(RipperDocGameController)
protected cb func OnMinigridSpawned(widget: ref<inkWidget>, userData: ref<IScriptable>) -> Bool {
  let grid: ref<GridUserData> = userData as GridUserData;
  if this.cpLayoutOn && IsDefined(grid) {
    let id: Int32 = CPScreen.IdOf(grid.equipArea);
    let x: Int32;
    let y: Int32;
    if id >= 0 && this.CyberpsychoHostOrigin(id, x, y) {
      let old: inkMargin = inkWidgetRef.GetMargin(grid.parent);
      inkWidgetRef.SetMargin(grid.parent, inkMargin(Cast<Float>(x), Cast<Float>(y), 0.0, 0.0));
      CPTrace(this.m_player.GetGame(), "screen: " + CPSlots.AreaName(grid.equipArea) + " anchor " + FloatToString(old.left)
        + "," + FloatToString(old.top) + " -> " + IntToString(x) + "," + IntToString(y));
    }
  }
  return wrappedMethod(widget, userData);
}

// Called by a grid when one of its slot widgets has spawned.
@addMethod(RipperDocGameController)
public func CyberpsychoOnGridSlotSpawned(grid: wref<CyberwareInventoryMiniGrid>) {
  if !this.cpLayoutOn || !IsDefined(grid) || grid.CyberpsychoIsManaged() {
    return;
  }
  let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(this.m_player);
  if !IsDefined(data) {
    return;
  }
  let displays: array<wref<InventoryItemDisplayController>> = grid.GetInventoryItemDisplays();
  if ArraySize(displays) < data.CyberpsychoSlotCount(grid.GetEquipmentArea()) {
    return;
  }
  this.CyberpsychoBuildSegments(grid);
  grid.CyberpsychoUnfold();
}

// Extra rows of one body part as extra grids inside the vanilla grid's root.
@addMethod(RipperDocGameController)
private func CyberpsychoBuildSegments(grid: wref<CyberwareInventoryMiniGrid>) {
  let id: Int32 = CPScreen.IdOf(grid.GetEquipmentArea());
  let segs: array<ref<CPLayoutSeg>> = CPScreen.SegsOf(this.cpLayout, id);
  if id < 0 || ArraySize(segs) == 0 {
    return;
  }
  let hostLeft: Bool = CPLayoutLogic.VariantLeft(id);
  let hostX: Int32;
  let hostY: Int32;
  this.CyberpsychoHostOrigin(id, hostX, hostY);
  let hollow: Bool = CPLayoutLogic.IsHollow(segs[0], hostLeft);
  if ArraySize(segs) == 1 && !hollow {
    return;
  }
  let root: wref<inkCompoundWidget> = grid.GetRootWidget() as inkCompoundWidget;
  if !IsDefined(root) {
    return;
  }
  let holder: ref<inkCanvas> = new inkCanvas();
  holder.SetName(n"cyberpsychoRows");
  holder.SetAnchor(inkEAnchor.TopLeft);
  holder.SetHAlign(inkEHorizontalAlign.Left);
  holder.SetVAlign(inkEVerticalAlign.Top);
  holder.SetSize(Vector2(0.0, 0.0));
  root.AddChildWidget(holder);
  root.ReorderChild(holder, 0);
  let ctrls: array<wref<CyberwareInventoryMiniGrid>>;
  let firsts: array<Int32>;
  let counts: array<Int32>;
  let label: String = grid.CyberpsychoLabel();
  let k: Int32 = hollow ? 0 : 1;
  while k < ArraySize(segs) {
    let g: ref<CPLayoutSeg> = segs[k];
    let w: wref<inkWidget> = this.SpawnFromLocal(holder, g.side == 0 ? n"CWInventoryMiniGridLeft" : n"CWInventoryMiniGridRight");
    let ctrl: wref<CyberwareInventoryMiniGrid>;
    if IsDefined(w) {
      ctrl = w.GetController() as CyberwareInventoryMiniGrid;
    }
    if IsDefined(ctrl) {
      w.SetAnchor(inkEAnchor.TopLeft);
      w.SetHAlign(inkEHorizontalAlign.Left);
      w.SetVAlign(inkEVerticalAlign.Top);
      w.SetMargin(inkMargin(Cast<Float>(CPLayoutLogic.OriginX(g) - hostX), Cast<Float>(g.top - hostY), 0.0, 0.0));
      let text: String = label;
      if id == CPLayoutLogic.IdFace() && g.first >= 1 {
        text = "Faceplate";
      }
      ctrl.CyberpsychoInitRow(grid.GetEquipmentArea(), text, g.count);
      ArrayPush(ctrls, ctrl);
      ArrayPush(firsts, g.first);
      ArrayPush(counts, g.count);
    } else {
      CPLog("screen: could not spawn a row grid for " + CPSlots.AreaName(grid.GetEquipmentArea()) + "; its slots stay in one row");
    }
    k += 1;
  }
  grid.CyberpsychoSetRows(holder, ctrls, firsts, counts, hollow ? 0 : segs[0].count, hollow);
}

// Slot counts can change while the screen is open (Cyberware-EX's slot
// purchase when the slot sliders are off). Vanilla's UpdateData pops and
// pushes widgets of the vanilla grid only, so the rows are folded around it.
@wrapMethod(RipperDocGameController)
private final func UpdateMinigrids() {
  if !this.cpLayoutOn {
    wrappedMethod();
    this.CyberpsychoCellLooks();
    return;
  }
  let i: Int32 = 0;
  while i < ArraySize(this.m_equipmentMinigrids) {
    this.m_equipmentMinigrids[i].CyberpsychoFold();
    i += 1;
  }
  wrappedMethod();
  if this.CyberpsychoComputeLayout() && this.cpLayoutOn {
    i = 0;
    while i < ArraySize(this.m_equipmentMinigrids) {
      let grid: wref<CyberwareInventoryMiniGrid> = this.m_equipmentMinigrids[i];
      let x: Int32;
      let y: Int32;
      if this.CyberpsychoHostOrigin(CPScreen.IdOf(grid.GetEquipmentArea()), x, y) {
        grid.CyberpsychoSetHome(inkMargin(Cast<Float>(x), Cast<Float>(y), 0.0, 0.0));
      }
      grid.CyberpsychoDropRows();
      this.CyberpsychoBuildSegments(grid);
      i += 1;
    }
    // v0.3.11 (issue #170): the tutorial frames follow (Tutorial.reds).
    this.CyberpsychoPlaceFrames();
  }
  i = 0;
  while i < ArraySize(this.m_equipmentMinigrids) {
    this.m_equipmentMinigrids[i].CyberpsychoUnfold();
    i += 1;
  }
  this.CyberpsychoCellLooks();
}

// v0.2.6 (issue #32): every cell's look after a redraw (Anywhere.reds).
@addMethod(RipperDocGameController)
private func CyberpsychoCellLooks() {
  let i: Int32 = 0;
  while i < ArraySize(this.m_equipmentMinigrids) {
    this.m_equipmentMinigrids[i].CyberpsychoCellLooks();
    i += 1;
  }
}

// ------------------------------------------------------------ grid
@wrapMethod(CyberwareInventoryMiniGrid)
protected cb func OnSlotSpawned(widget: ref<inkWidget>, userData: ref<IScriptable>) -> Bool {
  let result: Bool = wrappedMethod(widget, userData);
  // v0.2.6 (issue #32): one look for empty / filled cells (Anywhere.reds).
  if IsDefined(widget) {
    this.CyberpsychoCellLook(widget.GetController() as InventoryItemDisplayController);
  }
  let owner: wref<RipperDocGameController> = this.m_parentObject as RipperDocGameController;
  if IsDefined(owner) {
    owner.CyberpsychoOnGridSlotSpawned(this);
  }
  return result;
}

@addMethod(CyberwareInventoryMiniGrid)
public func CyberpsychoIsManaged() -> Bool {
  return this.cpManaged;
}

@addMethod(CyberwareInventoryMiniGrid)
public func CyberpsychoLabel() -> String {
  return inkTextRef.GetText(this.m_label);
}

@addMethod(CyberwareInventoryMiniGrid)
public func CyberpsychoGridWidget() -> wref<inkCompoundWidget> {
  return inkWidgetRef.Get(this.m_gridContainer) as inkCompoundWidget;
}

// A row grid of our own: same library item as vanilla's, never registered
// with the controller (vanilla never iterates it).
@addMethod(CyberwareInventoryMiniGrid)
public func CyberpsychoInitRow(area: gamedataEquipmentArea, label: String, count: Int32) {
  this.m_equipArea = area;
  inkTextRef.SetText(this.m_label, label);
  inkWidgetRef.SetVisible(this.m_isNew, false);
  inkUniformGridRef.SetWrappingWidgetCount(this.m_gridContainer, Cast<Uint32>(Max(count, 1)));
}

@addMethod(CyberwareInventoryMiniGrid)
public func CyberpsychoSetRows(holder: wref<inkCompoundWidget>, rows: array<wref<CyberwareInventoryMiniGrid>>,
    firsts: array<Int32>, counts: array<Int32>, mainCount: Int32, hollow: Bool) {
  this.cpHolder = holder;
  this.cpSegs = rows;
  this.cpSegFirst = firsts;
  this.cpSegCount = counts;
  this.cpMainCount = mainCount;
  this.cpHollow = hollow;
  this.cpManaged = true;
}

@addMethod(CyberwareInventoryMiniGrid)
public func CyberpsychoDropRows() {
  this.CyberpsychoFold();
  if IsDefined(this.cpHolder) {
    let root: wref<inkCompoundWidget> = this.GetRootWidget() as inkCompoundWidget;
    if IsDefined(root) {
      root.RemoveChild(this.cpHolder);
    }
  }
  this.cpHolder = null;
  ArrayClear(this.cpSegs);
  ArrayClear(this.cpSegFirst);
  ArrayClear(this.cpSegCount);
  this.cpManaged = false;
  this.cpHollow = false;
}

@addMethod(CyberwareInventoryMiniGrid)
public func CyberpsychoSetHome(margin: inkMargin) {
  this.m_margin = margin;
  if !this.cpAway {
    inkWidgetRef.SetMargin(this.m_parent, margin);
  }
}

// Drawn like the grid draws it: unlocked or visible while locked.
@addMethod(CyberwareInventoryMiniGrid)
private func CyberpsychoSlotDrawn(index: Int32) -> Bool {
  let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(this.m_player);
  if !IsDefined(data) {
    return true;
  }
  if CPFaceCell.Hidden(data, this.m_player.GetGame(), this.m_equipArea, index) {
    return false;
  }
  let visibleWhenLocked: Bool = false;
  return !data.IsSlotLocked(this.m_equipArea, index, visibleWhenLocked) || visibleWhenLocked;
}

@addMethod(CyberwareInventoryMiniGrid)
private func CyberpsychoRowFor(drawn: Int32) -> Int32 {
  let k: Int32 = 0;
  while k < ArraySize(this.cpSegFirst) {
    if drawn >= this.cpSegFirst[k] && drawn < this.cpSegFirst[k] + this.cpSegCount[k] {
      return k;
    }
    k += 1;
  }
  return -1;
}

// Split: drawn slot n goes to the row that holds it (the vanilla grid keeps
// its own share and the hidden slots).
@addMethod(CyberwareInventoryMiniGrid)
public func CyberpsychoUnfold() {
  if !this.cpManaged || this.cpAway || this.cpSplit {
    return;
  }
  let drawn: Int32 = 0;
  let i: Int32 = 0;
  while i < ArraySize(this.m_gridData) {
    let w: wref<inkWidget> = this.m_gridData[i].GetRootWidget();
    if IsDefined(w) && this.CyberpsychoSlotDrawn(i) {
      let k: Int32 = this.CyberpsychoRowFor(drawn);
      if k >= 0 && IsDefined(this.cpSegs[k]) {
        w.Reparent(this.cpSegs[k].CyberpsychoGridWidget());
      }
      drawn += 1;
    }
    i += 1;
  }
  inkUniformGridRef.SetWrappingWidgetCount(this.m_gridContainer, Cast<Uint32>(Max(this.cpMainCount, 1)));
  if IsDefined(this.cpHolder) {
    this.cpHolder.SetVisible(true);
  }
  // v0.2.4 (issue #17): the rows only move widgets; every cell keeps its own
  // slot index. Logged if the grid's list and the indices ever disagree.
  let mismatch: String = this.CyberpsychoCheckCellIndices();
  if StrLen(mismatch) > 0 {
    CPLog("screen: " + CPSlots.AreaName(this.m_equipArea) + ": " + mismatch);
  }
  if this.cpHollow {
    inkWidgetRef.SetVisible(this.m_label, false);
  }
  this.cpSplit = true;
}

// Back into the vanilla grid, in index order (item list, selector, refresh).
@addMethod(CyberwareInventoryMiniGrid)
public func CyberpsychoFold() {
  if !this.cpSplit {
    return;
  }
  let grid: wref<inkCompoundWidget> = this.CyberpsychoGridWidget();
  if !IsDefined(grid) {
    return;
  }
  let gridWidget: wref<inkWidget> = grid;
  let i: Int32 = 0;
  while i < ArraySize(this.m_gridData) {
    let w: wref<inkWidget> = this.m_gridData[i].GetRootWidget();
    if IsDefined(w) {
      let parent: wref<inkWidget> = w.GetParentWidget();
      if parent != gridWidget {
        w.Reparent(grid);
      }
    }
    i += 1;
  }
  i = 0;
  while i < ArraySize(this.m_gridData) {
    let w: wref<inkWidget> = this.m_gridData[i].GetRootWidget();
    if IsDefined(w) {
      grid.ReorderChild(w, i);
    }
    i += 1;
  }
  inkUniformGridRef.SetWrappingWidgetCount(this.m_gridContainer, Cast<Uint32>(Max(ArraySize(this.m_gridData), 1)));
  if IsDefined(this.cpHolder) {
    this.cpHolder.SetVisible(false);
  }
  inkWidgetRef.SetVisible(this.m_label, true);
  this.cpSplit = false;
}

@addMethod(CyberwareInventoryMiniGrid)
private func CyberpsychoLeaveHome() {
  if this.cpManaged {
    this.cpAway = true;
    this.CyberpsychoFold();
  }
}

@addMethod(CyberwareInventoryMiniGrid)
private func CyberpsychoAtHome() -> Bool {
  return Equals(inkWidgetRef.GetMargin(this.m_parent), this.m_margin);
}

@addMethod(CyberwareInventoryMiniGrid)
private func CyberpsychoArrived() {
  if this.cpAway && this.CyberpsychoAtHome() {
    this.cpAway = false;
    this.CyberpsychoUnfold();
  }
}

// Coming back animated: split when the move animation has finished.
@addMethod(CyberwareInventoryMiniGrid)
private func CyberpsychoComeHome() {
  if !this.cpManaged || !this.cpAway {
    return;
  }
  if this.CyberpsychoAtHome() {
    this.CyberpsychoArrived();
    return;
  }
  if IsDefined(this.m_marginAnimation) {
    this.m_marginAnimation.RegisterToCallback(inkanimEventType.OnFinish, this, n"OnCyberpsychoHome");
  }
}

@addMethod(CyberwareInventoryMiniGrid)
protected cb func OnCyberpsychoHome(proxy: ref<inkAnimProxy>) -> Bool {
  this.CyberpsychoArrived();
  return false;
}

@wrapMethod(CyberwareInventoryMiniGrid)
public final func SetPosition(margin: inkMargin, duration: Float) {
  this.CyberpsychoLeaveHome();
  wrappedMethod(margin, duration);
}

@wrapMethod(CyberwareInventoryMiniGrid)
public final func SetPosition_Animation(margin: inkMargin, duration: Float, opt isReversed: Bool, opt customOffset: Float,
    opt interpolationMode: inkanimInterpolationMode, opt interpolationType: inkanimInterpolationType) {
  if !isReversed {
    this.CyberpsychoLeaveHome();
  }
  wrappedMethod(margin, duration, isReversed, customOffset, interpolationMode, interpolationType);
  if isReversed {
    this.CyberpsychoComeHome();
  }
}

@wrapMethod(CyberwareInventoryMiniGrid)
public final func SetPositionImmediate(margin: inkMargin) {
  let home: Bool = Equals(margin, this.m_margin);
  if !home {
    this.CyberpsychoLeaveHome();
  }
  wrappedMethod(margin);
  if home {
    this.CyberpsychoArrived();
  }
}

// Safety net: back home without an animation that reported it.
@wrapMethod(CyberwareInventoryMiniGrid)
public final func ResetPosition(opt immediate: Bool, opt duration: Float) {
  wrappedMethod(immediate, duration);
  if !IsDefined(this.m_marginAnimation) || !this.m_marginAnimation.IsPlaying() {
    this.CyberpsychoArrived();
  }
}

// ---------------------------------------------------------------- meters (v0.1.7)
// The compact layout moves the capacity meter (left) and the armor meter
// (right) outward by CPLayoutLogic.MeterShift, so the rows beside them hold
// one slot more (frontal cortex 4 + 4, skeleton 4 in the hand row, hands 4),
// and (v0.1.9) up by CPLayoutLogic.MeterLift, so a row below the meter may
// reach the screen margin (nervous system 6 in one row).
// Cyberware-EX sets the meters' margins at the end of their OnInitialize
// (its wrap runs after ours), so the shift is made once, relative to
// whatever margin is set by then, when the first bar has spawned (an async
// callback after OnInitialize). The meters are UI logic controllers: widgets
// only.
@addField(RipperdocMetersCapacity)
private let cpShifted: Bool;

@addField(RipperdocMetersArmor)
private let cpShifted: Bool;

public func CPMetersShiftOn() -> Bool {
  let s: ref<CPSettings> = CPGetSettings(GetGameInstance());
  return IsDefined(s) && s.compactLayout;
}

@wrapMethod(RipperdocMetersCapacity)
protected cb func OnBarSpawned(widget: ref<inkWidget>, data: ref<IScriptable>) -> Bool {
  if !this.cpShifted && CPMetersShiftOn() {
    this.cpShifted = true;
    let root: ref<inkWidget> = this.GetRootWidget();
    let margin: inkMargin = root.GetMargin();
    margin.left = margin.left - Cast<Float>(CPLayoutLogic.MeterShift());
    margin.top = margin.top - Cast<Float>(CPLayoutLogic.MeterLift());
    root.SetMargin(margin);
    CPMeters.TrimHover(inkWidgetRef.Get(this.m_hoverArea), false);
  }
  return wrappedMethod(widget, data);
}

@wrapMethod(RipperdocMetersArmor)
protected cb func OnBarSpawned(widget: ref<inkWidget>, data: ref<IScriptable>) -> Bool {
  if !this.cpShifted && CPMetersShiftOn() {
    this.cpShifted = true;
    let root: ref<inkWidget> = this.GetRootWidget();
    let margin: inkMargin = root.GetMargin();
    margin.right = margin.right - Cast<Float>(CPLayoutLogic.MeterShift());
    margin.top = margin.top - Cast<Float>(CPLayoutLogic.MeterLift());
    root.SetMargin(margin);
    CPMeters.TrimHover(inkWidgetRef.Get(this.m_hoverArea), true);
  }
  return wrappedMethod(widget, data);
}

// ---------------------------------------------------------------- meters above the slots (v0.2.13, issue #90)
// Vanilla draws both meters above every slot: they are children of the
// screen's root canvas after "wrapper", the canvas of all body part anchors
// (ripperdoc.inkwidget). Cyberware-EX moves each meter into "wrapper" right
// after paperDollWrapper when the meter's intro starts (its wrap of
// OnIntroAnimationFinished_METER), so every slot anchor after it draws over
// the meter, and long rows hide its numbers and bars. With the compact
// layout on, the mod moves each meter on inside "wrapper", to right before
// the item list ("Inventory"): above the doll and all slot rows, below the
// item list, the selectors and the upgrade panel. That also gives OcularNew
// its vanilla index 14 back (inkanim targets are child-index paths;
// Cyberware-EX's insertion shifts it). Cyberware-EX's wrap runs after ours
// (folder order), so the move is queued as an event (handled after it) and
// repeated when the meter's intro has finished; it is idempotent. Without
// Cyberware-EX the meters stay where vanilla has them (already on top).
// The hover areas of the meters are interactive (meter tooltips). Drawn
// above the slots they would take the mouse from the cells under them, so
// TrimHover cuts them to the bars: the armor meter's starts 40 left of its
// origin instead of 200 (cells may now reach under its value labels,
// CPLayoutLogic.UnderLimitRight), the capacity meter's ends 20 higher (the
// deep left row 3 starts at CPLayoutLogic.MeterBottom).
public class CPMeterOnTopEvent extends Event {}

public abstract class CPMeters {
  // Armor hover: margin.left -200, width 400 in 2.51; capacity hover: height
  // 1100 (ripperdoc.inkwidget). Trimmed relative to what is set, once.
  public static func HoverLeftArmor() -> Float {
    return -40.0;
  }

  public static func HoverTrimCapacity() -> Float {
    return 20.0;
  }

  public static func TrimHover(area: wref<inkWidget>, armor: Bool) {
    if !IsDefined(area) {
      return;
    }
    let margin: inkMargin = area.GetMargin();
    let size: Vector2 = area.GetSize();
    if armor {
      let cut: Float = CPMeters.HoverLeftArmor() - margin.left;
      if cut > 0.0 && size.X > cut {
        margin.left = CPMeters.HoverLeftArmor();
        size.X = size.X - cut;
        area.SetMargin(margin);
        area.SetSize(size);
      }
    } else {
      if size.Y > CPMeters.HoverTrimCapacity() {
        size.Y = size.Y - CPMeters.HoverTrimCapacity();
        area.SetSize(size);
      }
    }
  }

  // Moves a meter that Cyberware-EX put into "wrapper" to right before the
  // item list there. Returns what was done ("" when nothing was to do).
  public static func OnTop(root: wref<inkWidget>) -> String {
    if !IsDefined(root) {
      return "";
    }
    let parent: wref<inkCompoundWidget> = root.GetParentWidget() as inkCompoundWidget;
    if !IsDefined(parent) || NotEquals(parent.GetName(), n"wrapper") {
      return "";
    }
    let n: Int32 = parent.GetNumChildren();
    let own: Int32 = -1;
    let inv: Int32 = -1;
    let i: Int32 = 0;
    while i < n {
      let w: wref<inkWidget> = parent.GetWidgetByIndex(i);
      if w == root {
        own = i;
      }
      if IsDefined(w) && Equals(w.GetName(), n"Inventory") {
        inv = i;
      }
      i += 1;
    }
    if own < 0 {
      return "";
    }
    if inv < 0 {
      inv = n;
    }
    // ReorderChild removes, then inserts: a child before the target lands
    // one lower.
    let target: Int32 = own < inv ? inv - 1 : inv;
    if target == own {
      return "";
    }
    parent.ReorderChild(root, target);
    return NameToString(root.GetName()) + " " + IntToString(own) + " -> " + IntToString(target) + " of "
      + IntToString(n) + " in wrapper (above the slot rows)";
  }

  public static func Raise(root: wref<inkWidget>) {
    if !CPMetersShiftOn() {
      return;
    }
    let done: String = CPMeters.OnTop(root);
    if NotEquals(done, "") {
      CPTrace(GetGameInstance(), "screen: meter " + done);
    }
  }
}

@wrapMethod(RipperdocMetersCapacity)
protected cb func OnIntroAnimationFinished_METER(proxy: ref<inkAnimProxy>) -> Bool {
  let result: Bool = wrappedMethod(proxy);
  if CPMetersShiftOn() {
    this.QueueEvent(new CPMeterOnTopEvent());
  }
  return result;
}

@wrapMethod(RipperdocMetersCapacity)
protected cb func OnMeterIntroFinished_LEFT(proxy: ref<inkAnimProxy>) -> Bool {
  let result: Bool = wrappedMethod(proxy);
  CPMeters.Raise(this.GetRootWidget());
  return result;
}

@addMethod(RipperdocMetersCapacity)
protected cb func OnCPMeterOnTop(evt: ref<CPMeterOnTopEvent>) -> Bool {
  CPMeters.Raise(this.GetRootWidget());
  return false;
}

@wrapMethod(RipperdocMetersArmor)
protected cb func OnIntroAnimationFinished_METER(proxy: ref<inkAnimProxy>) -> Bool {
  let result: Bool = wrappedMethod(proxy);
  if CPMetersShiftOn() {
    this.QueueEvent(new CPMeterOnTopEvent());
  }
  return result;
}

@wrapMethod(RipperdocMetersArmor)
protected cb func OnMeterIntroFinished_RIGHT(proxy: ref<inkAnimProxy>) -> Bool {
  let result: Bool = wrappedMethod(proxy);
  CPMeters.Raise(this.GetRootWidget());
  return result;
}

@addMethod(RipperdocMetersArmor)
protected cb func OnCPMeterOnTop(evt: ref<CPMeterOnTopEvent>) -> Bool {
  CPMeters.Raise(this.GetRootWidget());
  return false;
}
