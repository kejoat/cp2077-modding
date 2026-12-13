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
  // cyberware (abilities, launcher, Blood Pump) is added from the equip slots.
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
    ArrayPush(areas, gamedataEquipmentArea.SystemReplacementCW);
    ArrayPush(areas, gamedataEquipmentArea.ArmsCW);
    ArrayPush(areas, gamedataEquipmentArea.CardiovascularSystemCW);
    return areas;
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
private func CyberpsychoQuickSlotDisplays() -> ref<EquipmentAreaDisplays> {
  let i: Int32 = 0;
  while i < ArraySize(this.m_equipmentAreaCategories) {
    let category: ref<EquipmentAreaCategory> = this.m_equipmentAreaCategories[i];
    if IsDefined(category) {
      let j: Int32 = 0;
      while j < ArraySize(category.areaDisplays) {
        let displays: ref<EquipmentAreaDisplays> = category.areaDisplays[j];
        if IsDefined(displays) && ArraySize(displays.equipmentAreas) == 1
          && Equals(displays.equipmentAreas[0], gamedataEquipmentArea.QuickSlot) {
          return displays;
        }
        j += 1;
      }
    }
    i += 1;
  }
  return null;
}

// After vanilla populated it: rows of N cells, key icons on our cells, one
// log line per distinct result.
@addMethod(gameuiInventoryGameController)
private func CyberpsychoLayoutQuickAccess() {
  let player: ref<PlayerPuppet> = this.CyberpsychoPlayer();
  let displays: ref<EquipmentAreaDisplays> = this.CyberpsychoQuickSlotDisplays();
  if !IsDefined(displays) || !IsDefined(player) {
    return;
  }
  let game: GameInstance = player.GetGame();
  let s: ref<CPSettings> = CPQuickAccess.Settings(game);
  let cells: Int32 = ArraySize(displays.displayControllers);
  let ours: Int32 = IsDefined(s) ? Min(cells - 1, s.SlotCount()) : 0;
  let gridText: String = "no grid";
  let grid: ref<inkUniformGrid> = displays.displaysRoot as inkUniformGrid;
  if IsDefined(grid) && ours > 0 {
    let columns: Int32 = CPLogic.QaColumns(s.quickslotInventoryColumns);
    grid.SetOrientation(inkEOrientation.Horizontal);
    grid.SetWrappingWidgetCount(Cast<Uint32>(columns));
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
    CPQuickAccess.Log(game, "cells " + IntToString(cells) + " " + gridText + " " + IntToString(icons),
      "quick access: grenade column has " + IntToString(cells) + " cells (" + IntToString(ours) + " quickslots, wanted "
      + IntToString(s.SlotCount()) + "), " + gridText + ", key icons " + IntToString(icons));
  }
}

// The slot's key in the top left corner of the cell: the game's own input
// icon (as on the HUD), text if that cannot be spawned.
@addMethod(gameuiInventoryGameController)
private func CyberpsychoKeyIcon(ctrl: ref<InventoryItemDisplayController>, key: EInputKey) -> Bool {
  let root: ref<inkCompoundWidget> = ctrl.GetRootWidget() as inkCompoundWidget;
  if !IsDefined(root) {
    return false;
  }
  let old: wref<inkWidget> = root.GetWidget(n"cyberpsycho_key");
  if IsDefined(old) {
    root.RemoveChild(old);
  }
  let box: ref<inkCanvas> = new inkCanvas();
  box.SetName(n"cyberpsycho_key");
  box.SetSize(Vector2(56.0, 56.0));
  box.SetAnchor(inkEAnchor.TopLeft);
  box.SetMargin(inkMargin(10.0, 8.0, 0.0, 0.0));
  box.SetInteractive(false);
  box.Reparent(root);
  let icon: wref<inkInputDisplayController> = CPQsKeyIcon.Spawn(this, box);
  if IsDefined(icon) {
    CPQsKeyIcon.Set(icon, key);
    return true;
  }
  let label: ref<inkText> = new inkText();
  label.SetFontFamily(CPQuickslotHud.Font());
  label.SetFontStyle(n"Semi-Bold");
  label.SetFontSize(30);
  label.SetTintColor(HDRColor(0.3686, 0.9647, 1.0, 1.0));
  label.SetAnchor(inkEAnchor.Fill);
  label.SetHorizontalAlignment(textHorizontalAlignment.Left);
  label.SetVerticalAlignment(textVerticalAlignment.Top);
  label.SetText(CPLogic.KeyLabel(EnumValueToString("EInputKey", Cast<Int64>(EnumInt(key)))));
  label.Reparent(box);
  return false;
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
@addMethod(InventoryItemModeLogicController)
private func CyberpsychoChooserSlot() -> Int32 {
  let chooser: wref<InventoryGenericItemChooser> = this.itemChooser;
  let player: ref<PlayerPuppet> = this.m_player;
  if !IsDefined(chooser) || !IsDefined(player) {
    return -1;
  }
  return CPQuickAccess.SlotOfCell(player.GetGame(), chooser.GetEquipmentArea(), chooser.GetSlotIndex());
}

// The list for one of our cells: owned grenades, MaxDoc, Bounce Back, food,
// drinks, boosters, and installed Sandevistan, Berserk, cyberdeck,
// Projectile Launcher, Blood Pump (CPQuickslots.KindOf decides); without the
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
  this.UpdateAvailableItemsGrid(items);
  let filters: inkCompoundRef = this.m_itemGridContainerController.GetFiltersGrid();
  this.CreateFilterButtons(filters);
  CPDebug(CPGetSettings(game), "quick access: chooser for slot " + IntToString(slot + 1) + " lists "
    + IntToString(ArraySize(items)) + " items");
}

@wrapMethod(InventoryItemModeLogicController)
private final func UpdateAvailableHotykeyItems(hotkey: EHotkey, opt itemsToSkip: array<ItemID>) {
  let slot: Int32 = Equals(hotkey, EHotkey.RB) ? this.CyberpsychoChooserSlot() : -1;
  if slot < 0 {
    wrappedMethod(hotkey, itemsToSkip);
    return;
  }
  this.CyberpsychoUpdateSlotItems(slot);
}

// After a pick or an unequip in one of our choosers: list, cell and main item.
@addMethod(InventoryItemModeLogicController)
private func CyberpsychoAfterSlotChange() {
  this.m_viewMode = ItemViewModes.Item;
  this.m_currentFilter = ItemFilterCategory.Invalid;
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
  if CPQuickAccess.Assign(this.m_player, slot, InventoryItemData.GetID(itemData)) {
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
