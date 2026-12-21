// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// v0.2.0 (issue #26): the quickslots as cells of the inventory's Quick Access
// panel, assigned like the game's own two cells.
//
// How the game builds the panel (2.51 scripts + inventory_screen.inkwidget):
// the grenade column is an inkUniformGrid with an
// InventoryItemDisplayEquipmentArea controller (area QuickSlot, one slot set
// in the file). gameuiInventoryGameController.OnEquipmentAreaCategoryCreated
// spawns that many `itemDisplay` cells (PopulateArea) and binds cell i to
// (QuickSlot, i). So:
// - the slot count is raised before vanilla runs (cells 1 .. n are ours, the
//   game's grenade cell stays cell 0); vanilla spawns and binds them like its
//   own cell; afterwards the grid is set to rows of N cells and each of our
//   cells gets its key icon;
// - a cell shows InventoryDataManagerV2.GetEquippedItemIdInArea(QuickSlot, i),
//   which in vanilla ignores i (always the grenade hotkey): for our cells it
//   returns the slot's item;
// - the item chooser (item mode) of such a cell is bound to (QuickSlot, i):
//   its list (UpdateAvailableHotykeyItems), the pick (EquipItem) and the
//   unequip (OnItemChooserUnequipItem, and the unequip key on the cell,
//   OnEquipmentClick) go to the slot instead of the grenade hotkey. Nothing
//   is written to the game's hotkeys or equipment slots.
// - Which code opens item mode for a gear cell is not in the scripts (native).
//   If it does not open for our cells, OnEquipmentClick queues a check that
//   opens it with the cell's data (OpenItemMode) [unverified in game].
//
// v0.2.1 (owner test of 0.2.0): the chooser is recognised by the area it was
// bound to (0.2.0 asked its main item's area, Invalid for an empty cell, so
// picks went the vanilla way into the grenade hotkey); no secondary-weapon
// icon on cells 3+ (IsLeftWeapon); "Quickslot n" as cell name and chooser
// title; one grid [X][M][5][6] / [7][8][9][0] like the Cyberware section.
//
// v0.2.4 (owner test of 0.2.3): the key label sits at the same inset from the
// top and left edge of the cell's frame (it was centred in a box placed over
// the rarity stripe, so wide keys touched the frame); the chooser shows the
// backpack's filter buttons (All items, Grenades, Consumables, Cyberware:
// the game's own filter categories, buttons and icons) and filters the list;
// installed OS cyberware is no longer listed, Optical Camo is; an empty cell
// shows the icon chosen in "Empty quickslot icon".
//
// Defensive: every hook falls back to vanilla when the panel is off, the
// system or player is missing, or the cell is not ours; failures are logged.
// The HUD cells and the keys do not depend on any of this.
//
// Threads: all of these are ink controllers (gameuiInventoryGameController,
// InventoryItemModeLogicController) or the inventory's UI data manager
// (InventoryDataManagerV2), i.e. the UI (game) thread. The display hook only
// reads; the slot facts are written from the chooser's click (like the 0.1.7
// menu keys); the Mod Settings row follows from the tick.

module Cyberpsycho

public abstract class CPQuickAccess {
  // Settings when the panel cells are wanted, else null.
  public static func Settings(game: GameInstance) -> ref<CPSettings> {
    let s: ref<CPSettings> = CPGetSettings(game);
    if !IsDefined(s) || !s.quickslotsEnabled || !s.quickslotInventoryPanel {
      return null;
    }
    return s;
  }

  // Our slot for a cell (area, index), or -1.
  public static func SlotOfCell(game: GameInstance, area: gamedataEquipmentArea, cellIndex: Int32) -> Int32 {
    if cellIndex < 1 {
      return -1;
    }
    let s: ref<CPSettings> = CPQuickAccess.Settings(game);
    if !IsDefined(s) {
      return -1;
    }
    return CPLogic.QaSlotOf(Equals(area, gamedataEquipmentArea.QuickSlot), cellIndex, s.SlotCount());
  }

  public static func State(game: GameInstance) -> ref<CPQuickslotState> {
    let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(game);
    if !IsDefined(sys) {
      return null;
    }
    return sys.GetQuickslots();
  }

  public static func CellItem(game: GameInstance, slot: Int32) -> ItemID {
    let state: ref<CPQuickslotState> = CPQuickAccess.State(game);
    if !IsDefined(state) {
      return ItemID.None();
    }
    return state.CellItem(slot);
  }

  // A pick in the chooser: the item goes into the slot (moved out of another
  // slot that held it). False when the item cannot go into a slot.
  public static func Assign(player: ref<PlayerPuppet>, slot: Int32, item: ItemID) -> Bool {
    if !IsDefined(player) || Equals(CPQuickslots.KindOf(item), CPQsKind.None) {
      return false;
    }
    let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(player.GetGame());
    if !IsDefined(sys) {
      return false;
    }
    let text: String = sys.GetQuickslots().Assign(player, sys.GetSettings(), slot, item, false);
    CPDebug(sys.GetSettings(), "quick access: " + text);
    return StrLen(text) > 0;
  }

  public static func Clear(player: ref<PlayerPuppet>, slot: Int32) -> Bool {
    if !IsDefined(player) {
      return false;
    }
    let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(player.GetGame());
    if !IsDefined(sys) || !sys.GetQuickslots().IsAssigned(slot) {
      return false;
    }
    sys.GetQuickslots().ClearSlot(player, slot);
    CPDebug(sys.GetSettings(), "quick access: slot " + IntToString(slot + 1) + " emptied");
    return true;
  }

  // Item types the chooser lists for our cells (owned items); installed
  // cyberware (launcher, Optical Camo, Blood Pump) is added from the equip
  // slots.
  public static func ChooserTypes() -> array<gamedataItemType> {
    let types: array<gamedataItemType>;
    ArrayPush(types, gamedataItemType.Con_Inhaler);
    ArrayPush(types, gamedataItemType.Con_Injector);
    ArrayPush(types, gamedataItemType.Gad_Grenade);
    ArrayPush(types, gamedataItemType.Con_Edible);
    ArrayPush(types, gamedataItemType.Con_LongLasting);
    return types;
  }

  public static func ChooserCyberwareAreas() -> array<gamedataEquipmentArea> {
    let areas: array<gamedataEquipmentArea>;
    // v0.2.4: no operating system (Sandevistan, Berserk, cyberdeck are not
    // slot items any more); the integumentary system for Optical Camo.
    ArrayPush(areas, gamedataEquipmentArea.ArmsCW);
    ArrayPush(areas, gamedataEquipmentArea.CardiovascularSystemCW);
    ArrayPush(areas, gamedataEquipmentArea.IntegumentarySystemCW);
    return areas;
  }

  // v0.2.4: the UIIcon record of the empty-cell icon (setting); v0.2.7
  // (issue #44): Plus by default.
  public static func EmptyIcon(game: GameInstance) -> CName {
    let s: ref<CPSettings> = CPGetSettings(game);
    let choice: Int32 = IsDefined(s) ? EnumInt(s.quickslotEmptySlotIcon) : EnumInt(CPEmptySlotIcon.Plus);
    return StringToName(CPLogic.EmptyIconRecord(choice));
  }

  // Name of our cell (hover, chooser title).
  public static func SlotTitle(slot: Int32) -> String {
    return "Quickslot " + IntToString(slot + 1);
  }

  public static func Log(game: GameInstance, key: String, line: String) {
    let state: ref<CPQuickslotState> = CPQuickAccess.State(game);
    if !IsDefined(state) || state.TakeQaLog(key) {
      CPLog(line);
    }
  }
}

// Deferred check after a click on one of our cells (see the header).
public class CPQuickAccessOpenCheck extends Event {
  public let display: wref<InventoryItemDisplayController>;
  public let slot: Int32;
  public let hops: Int32;
}

// ---------------------------------------------------------------- the grenade area's cell count
@addField(InventoryItemDisplayEquipmentArea)
private let m_cyberpsychoBase: Int32;

@addField(InventoryItemDisplayEquipmentArea)
private let m_cyberpsychoBaseRead: Bool;

@addMethod(InventoryItemDisplayEquipmentArea)
public func CyberpsychoIsQuickSlotArea() -> Bool {
  let areas: array<gamedataEquipmentArea> = this.GetEquipmentAreas();
  return ArraySize(areas) == 1 && Equals(areas[0], gamedataEquipmentArea.QuickSlot);
}

// Sets the number of cells (the file's own count is kept as the base).
@addMethod(InventoryItemDisplayEquipmentArea)
public func CyberpsychoSetCells(enabled: Bool, panel: Bool, count: Int32) -> Int32 {
  if !this.m_cyberpsychoBaseRead {
    this.m_cyberpsychoBase = this.m_numberOfSlots;
    this.m_cyberpsychoBaseRead = true;
  }
  this.m_numberOfSlots = CPLogic.QaCellCount(enabled, panel, count, this.m_cyberpsychoBase);
  return this.m_numberOfSlots;
}

// ---------------------------------------------------------------- inventory screen
@addField(gameuiInventoryGameController)
private let m_cyberpsychoOpenCheck: Bool;

@addMethod(gameuiInventoryGameController)
private func CyberpsychoPlayer() -> ref<PlayerPuppet> {
  let player: ref<PlayerPuppet> = this.m_player;
  if !IsDefined(player) {
    player = this.GetPlayerControlledObject() as PlayerPuppet;
  }
  return player;
}

// Before vanilla populates the grenade area: raise its cell count.
@addMethod(gameuiInventoryGameController)
private func CyberpsychoRaiseQuickAccess(e: ref<EquipmentAreaCategoryCreated>) -> Bool {
  if !IsDefined(e) {
    return false;
  }
  let player: ref<PlayerPuppet> = this.CyberpsychoPlayer();
  if !IsDefined(player) {
    return false;
  }
  let s: ref<CPSettings> = CPGetSettings(player.GetGame());
  if !IsDefined(s) {
    return false;
  }
  let raised: Bool = false;
  let i: Int32 = 0;
  while i < ArraySize(e.equipmentAreasControllers) {
    let area: wref<InventoryItemDisplayEquipmentArea> = e.equipmentAreasControllers[i];
    if IsDefined(area) && area.CyberpsychoIsQuickSlotArea() {
      area.CyberpsychoSetCells(s.quickslotsEnabled, s.quickslotInventoryPanel, s.quickslotCount);
      raised = true;
    }
    i += 1;
  }
  return raised;
}

@addMethod(gameuiInventoryGameController)
private func CyberpsychoAreaDisplays(area: gamedataEquipmentArea) -> ref<EquipmentAreaDisplays> {
  let i: Int32 = 0;
  while i < ArraySize(this.m_equipmentAreaCategories) {
    let category: ref<EquipmentAreaCategory> = this.m_equipmentAreaCategories[i];
    if IsDefined(category) {
      let j: Int32 = 0;
      while j < ArraySize(category.areaDisplays) {
        let displays: ref<EquipmentAreaDisplays> = category.areaDisplays[j];
        if IsDefined(displays) && ArraySize(displays.equipmentAreas) == 1 && Equals(displays.equipmentAreas[0], area) {
          return displays;
        }
        j += 1;
      }
    }
    i += 1;
  }
  return null;
}

// After vanilla populated it. v0.2.1 (owner): one grid like the Cyberware
// section above it (cells 216 wide, gap 8, left edge of the panel):
//   [X][M][5][6]
//   [7][8][9][0]
// X = the game's healing cell, M = the game's grenade cell, then ours. The
// healing cell's widget is moved into the grenade grid as its first child
// (its controller, binding and refresh stay with the healing area; only the
// widget's parent changes) and the then empty healing grid is hidden (it
// does not take space when hidden). The screen is rebuilt every time the
// inventory opens, so with the option off nothing is moved. Key icons on our
// cells; one log line per distinct result.
@addMethod(gameuiInventoryGameController)
private func CyberpsychoLayoutQuickAccess() {
  let player: ref<PlayerPuppet> = this.CyberpsychoPlayer();
  let displays: ref<EquipmentAreaDisplays> = this.CyberpsychoAreaDisplays(gamedataEquipmentArea.QuickSlot);
  if !IsDefined(displays) || !IsDefined(player) {
    return;
  }
  let game: GameInstance = player.GetGame();
  let s: ref<CPSettings> = CPQuickAccess.Settings(game);
  let cells: Int32 = ArraySize(displays.displayControllers);
  let ours: Int32 = IsDefined(s) ? Min(cells - 1, s.SlotCount()) : 0;
  let gridText: String = "no grid";
  let healText: String = "healing cell in its own column";
  let grid: ref<inkUniformGrid> = displays.displaysRoot as inkUniformGrid;
  if IsDefined(grid) && ours > 0 {
    let healing: ref<EquipmentAreaDisplays> = this.CyberpsychoAreaDisplays(gamedataEquipmentArea.Consumable);
    let columns: Int32 = CPLogic.QaColumns(s.quickslotInventoryPerRow);
    if IsDefined(healing) && ArraySize(healing.displayControllers) == 1 && IsDefined(healing.displayControllers[0]) {
      let xRoot: wref<inkWidget> = healing.displayControllers[0].GetRootWidget();
      let xGrid: wref<inkWidget> = healing.displaysRoot;
      if IsDefined(xRoot) && IsDefined(xGrid) {
        xRoot.Reparent(grid, 0);
        xGrid.SetVisible(false);
        healText = "healing cell first in the grid (" + IntToString(grid.GetNumChildren()) + " children)";
      }
    }
    grid.SetOrientation(inkEOrientation.Horizontal);
    grid.SetWrappingWidgetCount(Cast<Uint32>(columns));
    // The Cyberware section's gap (its slot panel: childMargin right 8), also between rows.
    grid.SetChildMargin(inkMargin(0.0, 0.0, CPLogic.QaGap(), CPLogic.QaGap()));
    gridText = "rows of " + IntToString(columns);
  }
  let icons: Int32 = 0;
  let i: Int32 = 1;
  while i <= ours {
    let ctrl: wref<InventoryItemDisplayController> = displays.displayControllers[i];
    if IsDefined(ctrl) && this.CyberpsychoKeyIcon(ctrl, s.SlotKey(i - 1)) {
      icons += 1;
    }
    i += 1;
  }
  if IsDefined(s) {
    CPQuickAccess.Log(game, "cells " + IntToString(cells) + " " + gridText + " " + IntToString(icons) + healText,
      "quick access: grenade column has " + IntToString(cells) + " cells (" + IntToString(ours) + " quickslots, wanted "
      + IntToString(s.SlotCount()) + "), " + gridText + ", " + healText + ", key icons " + IntToString(icons));
  }
}

// The slot's key in the top left corner of the cell: the game's own input
// icon (as on the HUD), text if that cannot be spawned.
// v0.2.4 (owner: labels at uneven places, touching the frame): the key box
// is a child of the cell's frame (itemWrapper/container of slots.inkwidget,
// the flex right of the rarity stripe) at a fixed inset from its top and
// left edge, and the icon is pinned to the box's top left (it was centred
// in a 56 x 56 box over the stripe, so its place depended on the key's
// width). Fallback without that widget: the frame's offset in the cell
// (rarity stripe 23 + gap 2) plus the inset.
@addMethod(gameuiInventoryGameController)
private func CyberpsychoKeyIcon(ctrl: ref<InventoryItemDisplayController>, key: EInputKey) -> Bool {
  let root: ref<inkCompoundWidget> = ctrl.GetRootWidget() as inkCompoundWidget;
  if !IsDefined(root) {
    return false;
  }
  let inset: Float = CPQuickAccessLayout.KeyInset();
  let frame: ref<inkCompoundWidget> = root.GetWidget(n"itemWrapper/container") as inkCompoundWidget;
  let host: ref<inkCompoundWidget> = root;
  let offset: Float = CPQuickAccessLayout.FrameLeft();
  if IsDefined(frame) {
    host = frame;
    offset = 0.0;
  }
  let old: wref<inkWidget> = host.GetWidget(n"cyberpsycho_key");
  if IsDefined(old) {
    host.RemoveChild(old);
  }
  let box: ref<inkCanvas> = new inkCanvas();
  box.SetName(n"cyberpsycho_key");
  box.SetFitToContent(true);
  box.SetAnchor(inkEAnchor.TopLeft);
  box.SetAnchorPoint(Vector2(0.0, 0.0));
  box.SetHAlign(inkEHorizontalAlign.Left);
  box.SetVAlign(inkEVerticalAlign.Top);
  box.SetMargin(inkMargin(offset + inset, inset, 0.0, 0.0));
  box.SetInteractive(false);
  box.Reparent(host);
  let icon: wref<inkInputDisplayController> = CPQsKeyIcon.Spawn(this, box);
  if IsDefined(icon) {
    let w: wref<inkWidget> = icon.GetRootWidget();
    if IsDefined(w) {
      w.SetAnchor(inkEAnchor.TopLeft);
      w.SetAnchorPoint(Vector2(0.0, 0.0));
      w.SetHAlign(inkEHorizontalAlign.Left);
      w.SetVAlign(inkEVerticalAlign.Top);
      w.SetMargin(inkMargin(0.0, 0.0, 0.0, 0.0));
    }
    CPQsKeyIcon.Set(icon, key);
    return true;
  }
  let label: ref<inkText> = new inkText();
  label.SetFontFamily(CPQuickslotHud.Font());
  label.SetFontStyle(n"Semi-Bold");
  label.SetFontSize(30);
  label.SetTintColor(HDRColor(0.3686, 0.9647, 1.0, 1.0));
  label.SetAnchor(inkEAnchor.TopLeft);
  label.SetHorizontalAlignment(textHorizontalAlignment.Left);
  label.SetVerticalAlignment(textVerticalAlignment.Top);
  label.SetText(CPLogic.KeyLabel(EnumValueToString("EInputKey", Cast<Int64>(EnumInt(key)))));
  label.Reparent(box);
  return false;
}

// Geometry of the Quick Access cell (slots.inkwidget, library item
// itemDisplay: container 216 x 194 > itemWrapper hpanel > rarityContainer 23,
// padding 2, container flex = the frame).
public abstract class CPQuickAccessLayout {
  public static func KeyInset() -> Float {
    return 10.0;
  }

  public static func FrameLeft() -> Float {
    return 25.0;
  }
}

@wrapMethod(gameuiInventoryGameController)
protected cb func OnEquipmentAreaCategoryCreated(e: ref<EquipmentAreaCategoryCreated>) -> Bool {
  let raised: Bool = this.CyberpsychoRaiseQuickAccess(e);
  let result: Bool = wrappedMethod(e);
  if raised {
    this.CyberpsychoLayoutQuickAccess();
  }
  return result;
}

// Our cells: the unequip key empties the slot (vanilla would clear the
// grenade hotkey); a click opens the chooser if the game does not.
@wrapMethod(gameuiInventoryGameController)
protected cb func OnEquipmentClick(evt: ref<ItemDisplayClickEvent>) -> Bool {
  let ctrl: wref<InventoryItemDisplayController> = IsDefined(evt) ? evt.display : null;
  let player: ref<PlayerPuppet> = this.CyberpsychoPlayer();
  let slot: Int32 = -1;
  if IsDefined(ctrl) && IsDefined(player) && NotEquals(this.m_mode, InventoryModes.Item) {
    slot = CPQuickAccess.SlotOfCell(player.GetGame(), ctrl.GetEquipmentArea(), ctrl.GetSlotIndex());
  }
  if slot < 0 {
    return wrappedMethod(evt);
  }
  if evt.actionName.IsAction(n"unequip_item") {
    if CPQuickAccess.Clear(player, slot) {
      ctrl.InvalidateContent();
      this.PlaySound(n"ItemAdditional", n"OnUnequip");
    }
    return false;
  }
  let result: Bool = wrappedMethod(evt);
  if (evt.actionName.IsAction(n"select") || evt.actionName.IsAction(n"click")) && !this.m_cyberpsychoOpenCheck {
    this.m_cyberpsychoOpenCheck = true;
    let check: ref<CPQuickAccessOpenCheck> = new CPQuickAccessOpenCheck();
    check.display = ctrl;
    check.slot = slot;
    this.QueueEvent(check);
  }
  return result;
}

// Two event hops after the click: if item mode is still closed, open it with
// the cell's data (the chooser is then bound to the cell's area and index).
@addMethod(gameuiInventoryGameController)
protected cb func OnCyberpsychoQuickAccessOpenCheck(evt: ref<CPQuickAccessOpenCheck>) -> Bool {
  let player: ref<PlayerPuppet> = this.CyberpsychoPlayer();
  if !IsDefined(evt) || !IsDefined(player) {
    this.m_cyberpsychoOpenCheck = false;
    return false;
  }
  let game: GameInstance = player.GetGame();
  if Equals(this.m_mode, InventoryModes.Item) {
    this.m_cyberpsychoOpenCheck = false;
    CPQuickAccess.Log(game, "open native", "quick access: the game opened the item chooser for a quickslot cell itself");
    return false;
  }
  if evt.hops < 1 {
    let again: ref<CPQuickAccessOpenCheck> = new CPQuickAccessOpenCheck();
    again.display = evt.display;
    again.slot = evt.slot;
    again.hops = evt.hops + 1;
    this.QueueEvent(again);
    return false;
  }
  this.m_cyberpsychoOpenCheck = false;
  let ctrl: wref<InventoryItemDisplayController> = evt.display;
  if !IsDefined(ctrl) {
    CPLog("quick access: cell gone before the chooser could open (slot " + IntToString(evt.slot + 1) + ")");
    return false;
  }
  CPQuickAccess.Log(game, "open own", "quick access: the game did not open the item chooser for a quickslot cell; opened by the mod");
  this.OpenItemMode(ctrl.GetItemDisplayData());
  return true;
}

// ---------------------------------------------------------------- what a cell shows
@wrapMethod(InventoryDataManagerV2)
public final func GetEquippedItemIdInArea(equipArea: gamedataEquipmentArea, opt slot: Int32) -> ItemID {
  if slot >= 1 && Equals(equipArea, gamedataEquipmentArea.QuickSlot) {
    let player: ref<PlayerPuppet> = this.m_Player;
    if IsDefined(player) {
      let game: GameInstance = player.GetGame();
      let own: Int32 = CPQuickAccess.SlotOfCell(game, equipArea, slot);
      if own >= 0 {
        return CPQuickAccess.CellItem(game, own);
      }
    }
  }
  return wrappedMethod(equipArea, slot);
}

// ---------------------------------------------------------------- item chooser (item mode)
// v0.2.1: the area the chooser was opened for. The chooser's own
// GetEquipmentArea() returns the area of its main item (the item in the cell),
// which is Invalid for an empty cell and Consumable for a MaxDoc: 0.2.0 asked
// that, so every pick in an empty quickslot cell went the vanilla way
// (the vanilla hotkey assignment, RB: into the game's grenade cell) and the vanilla
// grenade list was shown.
@addMethod(InventoryGenericItemChooser)
public func CyberpsychoBoundArea() -> gamedataEquipmentArea {
  return this.equipmentArea;
}

@addMethod(InventoryItemModeLogicController)
private func CyberpsychoChooserSlot() -> Int32 {
  let chooser: wref<InventoryGenericItemChooser> = this.itemChooser;
  let player: ref<PlayerPuppet> = this.m_player;
  if !IsDefined(chooser) || !IsDefined(player) {
    return -1;
  }
  return CPQuickAccess.SlotOfCell(player.GetGame(), chooser.CyberpsychoBoundArea(), chooser.GetSlotIndex());
}

// The list for one of our cells: owned grenades, MaxDoc, Bounce Back, food,
// drinks, boosters, and installed Projectile Launcher, Optical Camo, Blood
// Pump (CPQuickslots.KindOf decides; v0.2.4: no OS cyberware); without the
// slot's own item (it is the chooser's main item), without items queued to
// be dropped.
@addMethod(InventoryItemModeLogicController)
private func CyberpsychoUpdateSlotItems(slot: Int32) {
  let player: ref<PlayerPuppet> = this.m_player;
  let game: GameInstance = player.GetGame();
  let current: ItemID = CPQuickAccess.CellItem(game, slot);
  let items: array<InventoryItemData>;
  let ids: array<ItemID>;
  let tags: array<CName>;
  let types: array<gamedataItemType> = CPQuickAccess.ChooserTypes();
  for t in types {
    let fresh: array<InventoryItemData> = this.m_InventoryManager.GetPlayerItemsByType(t, false, tags, this.m_itemDropQueue);
    let k: Int32 = 0;
    while k < ArraySize(fresh) {
      let id: ItemID = InventoryItemData.GetID(fresh[k]);
      if ItemID.IsValid(id) && id != current && !ArrayContains(ids, id)
        && NotEquals(CPQuickslots.KindOf(id), CPQsKind.None) && InventoryItemData.GetQuantity(fresh[k]) > 0 {
        // Not "equipped" in this list: the chooser's click selects an
        // equipped entry instead of picking it (the item in the game's own
        // healing or grenade cell would not be pickable otherwise).
        InventoryItemData.SetIsEquipped(fresh[k], false);
        ArrayPush(ids, id);
        ArrayPush(items, fresh[k]);
      }
      k += 1;
    }
  }
  let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
  if IsDefined(data) {
    let areas: array<gamedataEquipmentArea> = CPQuickAccess.ChooserCyberwareAreas();
    for area in areas {
      let count: Int32 = CPSlots.UsableCount(data, area);
      let i: Int32 = 0;
      while i < count {
        let id: ItemID = data.GetItemInEquipSlot(area, i);
        if ItemID.IsValid(id) && id != current && !ArrayContains(ids, id)
          && NotEquals(CPQuickslots.KindOf(id), CPQsKind.None) {
          let itemData: InventoryItemData = this.m_InventoryManager.GetItemDataFromIDInLoadout(id);
          if !InventoryItemData.IsEmpty(itemData) {
            // As vanilla does for abilities in this list (see above).
            InventoryItemData.SetIsEquipped(itemData, false);
            ArrayPush(ids, id);
            ArrayPush(items, itemData);
          }
        }
        i += 1;
      }
    }
  }
  // v0.2.4: the backpack's filter buttons. The categories found in this list
  // (Grenades, Consumables, Cyberware: the game's own tests, item tags) plus
  // All items in front; the vanilla buttons, icons and data-view filter. The
  // filter picked last stays while the list is rebuilt (a pick, an unequip);
  // the game resets it to All items whenever a chooser opens (SetupMode).
  this.m_filterManager.Clear(true);
  this.m_filterManager.AddFilterToCheck(ItemFilterCategory.Grenades);
  this.m_filterManager.AddFilterToCheck(ItemFilterCategory.Consumables);
  this.m_filterManager.AddFilterToCheck(ItemFilterCategory.Cyberware);
  // v0.2.8 (issue #61): food and drinks get their own button (CPLogic
  // .FoodFilter); Consumables keeps the rest of the backpack's consumables.
  // v0.3.13 (issue #176): alcohol too (CPLogic.AlcoholFilter).
  this.m_itemGridDataView.cyberpsychoFoodSplit = true;
  this.UpdateAvailableItemsGrid(items);
  this.m_filterManager.GetSortedFiltersList();
  this.m_filterManager.InsertFilter(0, ItemFilterCategory.AllItems);
  this.CyberpsychoFoodButtons(items);
  let current: ItemFilterCategory = this.m_itemGridDataView.GetFilterType();
  let filter: ItemFilterCategory = IntEnum<ItemFilterCategory>(CPLogic.ChooserFilter(EnumInt(current),
    this.m_filterManager.Contains(current)));
  this.m_savedFilter = filter;
  this.m_activeFilter = null;
  ArrayClear(this.m_filters);
  let filters: inkCompoundRef = this.m_itemGridContainerController.GetFiltersGrid();
  this.CreateFilterButtons(filters);
  this.m_currentFilter = filter;
  this.m_itemGridDataView.SetFilterTypeAndSortMode(filter, this.m_itemGridDataView.GetSortMode());
  CPDebug(CPGetSettings(game), "quick access: chooser for slot " + IntToString(slot + 1) + " lists "
    + IntToString(ArraySize(items)) + " items, " + IntToString(this.m_filterManager.GetFiltersListSize())
    + " filters, active " + IntToString(EnumInt(filter)));
}

// ---------------------------------------------------------------- v0.2.8: Food button (issue #61)
// The game (2.51) has no food filter: ItemFilterCategory knows no food, and
// the backpack lists food, drinks, boosters, Black Lace and healing items
// under Consumables (tag "Consumable", icon UIIcon.Filter_Consumables, the
// map-pin pill). Our chooser adds a button with its own value
// (CPLogic.FoodFilter, outside the game's range, so no game list ever shows
// it) for food and drinks (item type Con_Edible), with the map-pin burger
// (UIIcon.CyberpsychoFilterFood, icons.yaml) and the tooltip "Food and
// drinks". Consumables then keeps the rest, as the backpack sorts it:
// healing items, boosters and Black Lace. Cyberware items stay under
// Cyberware. The list's data view marks itself (cyberpsychoFoodSplit) so
// that only our chooser's filtering changes; the game's own choosers clear
// the mark.
// v0.3.13 (issue #176): alcohol (also Con_Edible; the game's item tag
// "Alcohol") gets a button of its own after Food, with the map-pin glass (the
// game's own record of its bar icon) and the tooltip "Alcohol"; Food then
// lists food and drinks without alcohol. The same split and icons as SSF's
// buttons in the backpack, at vendors and in the stash. A button shows only
// while the list has such items.
@addField(ItemModeGridView)
public let cyberpsychoFoodSplit: Bool;

@addMethod(ItemCategoryFliterManager)
public final func CyberpsychoRemoveFilter(filter: ItemFilterCategory) {
  ArrayRemove(this.m_filters, filter);
}

@addMethod(InventoryItemModeLogicController)
private func CyberpsychoFoodButtons(items: array<InventoryItemData>) {
  let food: Bool = false;
  let alcohol: Bool = false;
  let other: Bool = false;
  for data in items {
    let id: ItemID = InventoryItemData.GetID(data);
    let gameData: wref<gameItemData> = InventoryItemData.GetGameItemData(data);
    if IsDefined(gameData) && gameData.HasTag(n"Alcohol") {
      alcohol = true;
    } else {
      if Equals(RPGManager.GetItemType(id), gamedataItemType.Con_Edible) {
        food = true;
      } else {
        if IsDefined(gameData) && gameData.HasTag(n"Consumable") {
          other = true;
        }
      }
    }
  }
  if !food && !alcohol {
    return;
  }
  if !other {
    this.m_filterManager.CyberpsychoRemoveFilter(ItemFilterCategory.Consumables);
  }
  // the same place for both, Food last: Consumables, Food, Alcohol
  let at: Int32 = CPLogic.FoodFilterIndex(this.m_filterManager.GetIntFiltersList());
  if alcohol {
    this.m_filterManager.InsertFilter(at, IntEnum<ItemFilterCategory>(CPLogic.AlcoholFilter()));
  }
  if food {
    this.m_filterManager.InsertFilter(at, IntEnum<ItemFilterCategory>(CPLogic.FoodFilter()));
  }
}

@wrapMethod(ItemModeGridView)
public func FilterItem(data: ref<IScriptable>) -> Bool {
  if this.cyberpsychoFoodSplit {
    let wrapped: ref<WrappedInventoryItemData> = data as WrappedInventoryItemData;
    if IsDefined(wrapped) {
      let id: ItemID = InventoryItemData.GetID(wrapped.ItemData);
      if ItemID.IsValid(id) {
        let gameData: wref<gameItemData> = InventoryItemData.GetGameItemData(wrapped.ItemData);
        let consumable: Bool = IsDefined(gameData) && gameData.HasTag(n"Consumable");
        let food: Bool = Equals(RPGManager.GetItemType(id), gamedataItemType.Con_Edible);
        let alcohol: Bool = IsDefined(gameData) && gameData.HasTag(n"Alcohol");
        let keep: Int32 = CPLogic.ChooserFilterKeeps(EnumInt(this.m_itemFilterType), consumable, food, alcohol);
        if keep >= 0 {
          return keep == 1;
        }
      }
    }
  }
  return wrappedMethod(data);
}

@wrapMethod(BackpackFilterButtonController)
public final func Setup(filterType: ItemFilterCategory) {
  let value: Int32 = EnumInt(filterType);
  if value != CPLogic.FoodFilter() && value != CPLogic.AlcoholFilter() {
    wrappedMethod(filterType);
    return;
  }
  this.m_filterType = filterType;
  // the glass: a record of the game (its bar icon), same atlas as the burger
  InkImageUtils.RequestSetImage(this, this.m_icon,
    value == CPLogic.AlcoholFilter() ? "ChoiceIcons.BarIcon" : "UIIcon.CyberpsychoFilterFood");
}

@wrapMethod(BackpackFilterButtonController)
public final func GetLabelKey() -> CName {
  if EnumInt(this.m_filterType) == CPLogic.FoodFilter() {
    return n"Food and drinks";
  }
  if EnumInt(this.m_filterType) == CPLogic.AlcoholFilter() {
    return n"Alcohol";
  }
  return wrappedMethod();
}

@wrapMethod(InventoryItemModeLogicController)
private final func UpdateAvailableHotykeyItems(hotkey: EHotkey, opt itemsToSkip: array<ItemID>) {
  let slot: Int32 = Equals(hotkey, EHotkey.RB) ? this.CyberpsychoChooserSlot() : -1;
  if slot < 0 {
    // v0.2.8: the game's own chooser filters as the game does.
    this.m_itemGridDataView.cyberpsychoFoodSplit = false;
    wrappedMethod(hotkey, itemsToSkip);
    return;
  }
  this.CyberpsychoUpdateSlotItems(slot);
  let player: ref<PlayerPuppet> = this.m_player;
  if IsDefined(player) {
    CPQuickAccess.Log(player.GetGame(), "own list", "quick access: the chooser of a quickslot cell shows the slot's own list");
  }
}

// After a pick or an unequip in one of our choosers: list, cell and main item.
@addMethod(InventoryItemModeLogicController)
private func CyberpsychoAfterSlotChange() {
  this.m_viewMode = ItemViewModes.Item;
  this.RefreshAvailableItems();
  this.NotifyItemUpdate();
  let chooser: wref<InventoryGenericItemChooser> = this.m_selectedItemChooser;
  if IsDefined(chooser) {
    chooser.RefreshItems();
  }
}

@wrapMethod(InventoryItemModeLogicController)
private final func EquipItem(const itemData: script_ref<InventoryItemData>, slotIndex: Int32) {
  let slot: Int32 = this.CyberpsychoChooserSlot();
  if slot < 0 || InventoryItemData.IsPart(itemData) || InventoryItemData.IsEmpty(itemData) {
    wrappedMethod(itemData, slotIndex);
    return;
  }
  // Never the vanilla equip for our cells (it would assign the game's hotkey).
  let player: ref<PlayerPuppet> = this.m_player;
  let ok: Bool = CPQuickAccess.Assign(player, slot, InventoryItemData.GetID(itemData));
  if IsDefined(player) {
    CPQuickAccess.Log(player.GetGame(), ok ? "pick ok" : "pick refused", "quick access: chooser pick for slot "
      + IntToString(slot + 1) + (ok ? " stored in the slot (the game's hotkeys untouched)" : " refused: the item cannot go into a slot"));
  }
  if ok {
    this.CyberpsychoAfterSlotChange();
  }
}

@wrapMethod(InventoryItemModeLogicController)
protected cb func OnItemChooserUnequipItem(evt: ref<ItemChooserUnequipItem>) -> Bool {
  let slot: Int32 = this.CyberpsychoChooserSlot();
  if slot < 0 {
    return wrappedMethod(evt);
  }
  if CPQuickAccess.Clear(this.m_player, slot) {
    this.CyberpsychoAfterSlotChange();
  }
  return true;
}

// ---------------------------------------------------------------- cell look (v0.2.1)
// The inventory's gear cell (library item itemDisplay of slots.inkwidget) is
// an InventoryWeaponDisplayController. Its IsLeftWeapon() is "slot index 3 to
// 5" whatever the area (the weapon area's dual-wield slots), so our cells 3
// and 4 showed the secondary-weapon empty icon (UpdateIcon) and name
// (GetSlotName). For the healing and grenade areas there is no left weapon.
@wrapMethod(InventoryWeaponDisplayController)
public final func IsLeftWeapon() -> Bool {
  let area: gamedataEquipmentArea = this.GetEquipmentArea();
  if Equals(area, gamedataEquipmentArea.QuickSlot) || Equals(area, gamedataEquipmentArea.Consumable) {
    return false;
  }
  return wrappedMethod();
}

// The empty cell's name (hover) for our cells: "Quickslot n" instead of
// "Combat Gadgets"; the game's own cells keep theirs.
@wrapMethod(InventoryWeaponDisplayController)
public func GetSlotName() -> String {
  let slot: Int32 = CPQuickAccess.SlotOfCell(GetGameInstance(), this.GetEquipmentArea(), this.GetSlotIndex());
  if slot >= 0 {
    return CPQuickAccess.SlotTitle(slot);
  }
  return wrappedMethod();
}

// The chooser's title for our cells ("GADGET" in vanilla).
@wrapMethod(gameuiInventoryGameController)
public final func GetCategoryHeader(displayData: InventoryItemDisplayData) -> String {
  let player: ref<PlayerPuppet> = this.CyberpsychoPlayer();
  if IsDefined(player) {
    let slot: Int32 = CPQuickAccess.SlotOfCell(player.GetGame(), displayData.m_equipmentArea, displayData.m_slotIndex);
    if slot >= 0 {
      return CPQuickAccess.SlotTitle(slot);
    }
  }
  return wrappedMethod(displayData);
}

// ---------------------------------------------------------------- empty-cell icon (v0.2.4)
// Owner: our empty cells showed the game's grenade outline (the icon of every
// empty QuickSlot cell, UIItemsHelper.GetSlotShadowIcon). After the game set
// the empty icon, our cells (inventory: area QuickSlot, index >= 1; HUD: the
// HotkeyItem displays of our row, marked by the HUD) request the icon of the
// setting "Empty quickslot icon" into the same image. Only when the empty
// image is shown; a filled cell is untouched.
// v0.2.6 (issue #31): the choice None (the default) hides the empty image,
// so the cell shows only its frame (and the key label, which is a widget of
// its own); hover and selection are states of the frame and stay. The game
// sets the image's visibility again on every icon update (UpdateIcon /
// NewUpdateIcon), so the hide is redone after each; cyberpsychoEmptyHidden
// remembers our own hide so another choice can show the image again without
// a full update (the HUD cell when the setting changes).
@addField(InventoryItemDisplayController)
public let cyberpsychoEmptyIcon: CName;

@addField(InventoryItemDisplayController)
public let cyberpsychoEmptyHidden: Bool;

@addMethod(InventoryItemDisplayController)
public func CyberpsychoApplyEmptyIcon() {
  if !inkWidgetRef.IsVisible(this.m_itemEmptyImage) && !this.cyberpsychoEmptyHidden {
    return;
  }
  let icon: CName = this.cyberpsychoEmptyIcon;
  if Equals(icon, n"") && Equals(this.GetEquipmentArea(), gamedataEquipmentArea.QuickSlot) {
    let game: GameInstance = GetGameInstance();
    if CPQuickAccess.SlotOfCell(game, gamedataEquipmentArea.QuickSlot, this.GetSlotIndex()) >= 0 {
      icon = CPQuickAccess.EmptyIcon(game);
    }
  }
  if Equals(icon, n"") {
    return;
  }
  if Equals(icon, n"None") {
    inkWidgetRef.SetVisible(this.m_itemEmptyImage, false);
    this.cyberpsychoEmptyHidden = true;
    return;
  }
  if this.cyberpsychoEmptyHidden {
    inkWidgetRef.SetVisible(this.m_itemEmptyImage, true);
    this.cyberpsychoEmptyHidden = false;
  }
  InkImageUtils.RequestSetImage(this, this.m_itemEmptyImage, icon);
}

@wrapMethod(InventoryItemDisplayController)
protected func UpdateIcon() {
  wrappedMethod();
  // The game has just decided the empty image's visibility itself.
  this.cyberpsychoEmptyHidden = false;
  this.CyberpsychoApplyEmptyIcon();
}

@wrapMethod(InventoryItemDisplayController)
public func NewUpdateIcon(itemData: ref<UIInventoryItem>) {
  wrappedMethod(itemData);
  this.cyberpsychoEmptyHidden = false;
  this.CyberpsychoApplyEmptyIcon();
}
