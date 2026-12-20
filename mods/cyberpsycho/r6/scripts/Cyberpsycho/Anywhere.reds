// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Feature 3: insta-swap. The inventory's Cyberware tab is the ripperdoc
// screen controller in "Inventory" mode (vanilla 2.51). OnSlotClick blocks
// it twice there:
// 1. click/tap returns early with the "visit a ripperdoc" warning;
// 2. every action then needs m_isActivePanel, which only the vendor hub sets
//    (OnVendorHubMenuChanged); in the inventory it stays false, so even with
//    the screen mode switched the click did nothing (the v0.1.0 bug).
// So in the inventory we no longer run the vanilla handler for these
// actions: equip (click/tap on an owned, unequipped item) and unequip run the
// controller's own EquipCyberware / UnequipCyberware, which send the plain
// EquipRequest / UnequipRequest the ripperdoc uses. Buying, selling and
// upgrading are other actions and stay blocked. Blocked in combat
// (decision 5). Without Cyberware-EX, a slot left over from a removed slot
// mod is never filled (run the slot repair instead).

module Cyberpsycho

// v0.2.3: one per frame while an equip from the Cyberware screen is watched
// (see "Equip watcher" below). boosted: the item's side upgrade record (the
// License to Chrome copy of skeleton cyberware), invalid if it has none.
public class CPSwapCheck extends Event {
  public let item: ItemID;
  public let name: String;
  public let area: gamedataEquipmentArea;
  public let slot: Int32;
  public let hops: Int32;
  public let boosted: TweakDBID;
  public let waitsForBoost: Bool;
  public let kicked: Bool;
  // v0.2.6 (issue #34): body-part redraws done for this equip.
  public let redraws: Int32;
}

// "" when insta-swap may run now, else the reason (for the debug log).
@addMethod(RipperDocGameController)
private func CyberpsychoSwapBlockReason() -> String {
  if !Equals(this.m_screen, CyberwareScreenType.Inventory) {
    return "not the inventory screen";
  }
  let player: ref<PlayerPuppet> = this.m_player;
  if !IsDefined(player) {
    player = this.GetPlayerControlledObject() as PlayerPuppet;
  }
  if !IsDefined(player) {
    return "no player";
  }
  let s: ref<CPSettings> = CPGetSettings(player.GetGame());
  if !IsDefined(s) {
    return "Cyberpsycho system not ready";
  }
  if !s.equipAnywhere {
    return "Equip cyberware anywhere is off";
  }
  if player.IsInCombat() {
    return "in combat";
  }
  return "";
}

@addMethod(RipperDocGameController)
private func CyberpsychoNotify(type: UIMenuNotificationType) {
  let notification: ref<UIMenuNotificationEvent> = new UIMenuNotificationEvent();
  notification.m_notificationType = type;
  this.m_uiSystem.QueueEvent(notification);
}

// Equip or unequip in the inventory screen. Returns true when a request
// was sent.
@addMethod(RipperDocGameController)
private func CyberpsychoInventorySwap(evt: ref<ItemDisplayClickEvent>, equip: Bool) -> Bool {
  let item: wref<UIInventoryItem> = evt.uiInventoryItem;
  if !IsDefined(item) || evt.displayContextData.IsVendorItem() {
    return false;
  }
  // EquipCyberware / UnequipCyberware work on m_hoverArea (set by hover in
  // vanilla); use the clicked item's own area.
  let area: gamedataEquipmentArea = item.GetEquipmentArea();
  this.m_hoverArea = area;
  let game: GameInstance = this.GetPlayerControlledObject().GetGame();
  if equip {
    if item.IsEquipped() || !this.m_hasEquipEventTriggered {
      return false;
    }
    let grid: wref<CyberwareInventoryMiniGrid> = this.GetMinigrid(this.m_hoverArea);
    if IsDefined(grid) && CPSlots.IsOrphan(this.m_hoverArea, grid.GetSlotToEquipe(item.GetID())) {
      CPToast(game, "that slot is left over from a removed slot mod; set Repair cyberware slots in Mod Settings");
      CPTrace(game, "insta-swap: refused, target slot is an orphan (" + ToString(this.m_hoverArea) + ")");
      return false;
    }
    this.m_audioSystem.Play(n"ui_menu_onpress");
    this.m_isInEquipPopup = true;
    // v0.2.3: the log line and the landing check moved into the
    // EquipCyberware wrap below (ripperdoc and inventory alike).
    CPTrace(game, "insta-swap: equip " + item.GetName());
    return this.EquipCyberware(item.GetItemData());
  }
  if !item.IsEquipped() {
    return false;
  }
  // Optics stay (vanilla rule); the faceplate in its own slot (v0.1.6) may go.
  if Equals(area, gamedataEquipmentArea.EyesCW) && !(CPFace.IsFaceplate(item.GetID()) && CPFace.Enforced(game)) {
    this.CyberpsychoNotify(UIMenuNotificationType.FaceUnequipBlocked);
    return false;
  }
  if this.m_isTutorial || this.m_vikTutorial {
    this.CyberpsychoNotify(UIMenuNotificationType.TutorialUnequipBlocked);
    return false;
  }
  this.m_isInEquipPopup = true;
  CPTrace(game, "insta-swap: unequip " + item.GetName());
  return this.UnequipCyberware(item.GetItemData());
}

// v0.2.1 diagnostics (owner report: skeleton slots 4-7 took no item while
// every other raised body part worked). Slot array size, whether the slot
// has a record, its unlock state and its OnInsertion packages (the skeleton's
// power-up package; Cyberware-EX creates one per extra slot at run time).
@addMethod(RipperDocGameController)
private func CyberpsychoSlotInfo(area: gamedataEquipmentArea, index: Int32) -> String {
  let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(this.m_player);
  if !IsDefined(data) {
    return "(no equipment data)";
  }
  let size: Int32 = data.CyberpsychoSlotCount(area);
  if index < 0 || index >= size {
    return "(of " + IntToString(size) + ": OUT OF RANGE)";
  }
  let visibleWhenLocked: Bool = false;
  let locked: Bool = data.IsSlotLocked(area, index, visibleWhenLocked);
  let record: ref<EquipSlot_Record> = TweakDBInterface.GetEquipSlotRecord(data.CyberpsychoSlotRecord(area, index));
  let held: ItemID = data.CyberpsychoItemInSlot(area, index);
  return "(of " + IntToString(size) + ", record " + (IsDefined(record) ? "ok, on-insertion packages "
    + IntToString(record.GetOnInsertionCount()) : "MISSING") + (locked ? ", LOCKED" : ", unlocked")
    + (ItemID.IsValid(held) ? ", holds an item" : ", empty") + ")";
}

// ---------------------------------------------------------------- v0.2.3: equip watcher (issue #17)
// Owner report: with the skeleton raised to 7 (Cyberware-EX), an item picked
// for slots 4-7 did not show up in the slot and dropped out of the item list
// until the list was opened again; every other raised body part worked.
// The skeleton-only parts of the equip, from the 2.51 scripts:
// - every skeleton slot record has an OnInsertion package with a
//   PowerUpCyberwareEffector (targetEquipSlotIndex 0..2 in the vanilla record;
//   Cyberware-EX clones one per extra slot at run time, CreatePowerUpRecord).
//   EquipItem applies it right after setting the slot. With License to Chrome
//   (Tech_Central_Milestone_3) at level 3 it queues a ReplaceEquipmentRequest
//   that puts the item's side upgrade (the boosted "2" copy) into the slot.
// - the Cyberware screen expects exactly that: HandleItemEquipped returns
//   early for a skeleton item with a side upgrade while the perk is at 3
//   (m_isMusculoskeletalUpgrade3Unlocked) and finishes the equip only when the
//   boosted copy is added to the inventory (OnUIInventoryItemAdded). Until
//   then it does not refresh the slots or the list, m_isInEquipPopup stays set
//   and m_hasEquipEventTriggered stays false (so the next equip is refused).
//   FilterItem hides the original while its boosted copy is equipped.
// So when the power-up of an extra slot does not run, the screen waits for
// ever: the slot looks empty and the item is gone from the list until the
// screen is rebuilt. Why the cloned effector does not run could not be shown
// from the scripts (inferred; the records and the clone look right), so the
// watcher fixes the effect, not the clone:
// - after SwapKickHop frames, if the item sits in its extra skeleton slot,
//   the screen waits for the boost and it has not come, the watcher starts
//   the vanilla power-up for that slot itself (PowerUpCyberwareEffector
//   .PowerUpCyberwareInSlot, the same call the effector and Cyberware-EX's
//   perk hook make) once;
// - after SwapDeadlineHop frames without the screen finishing, the screen is
//   brought back (equip state reset, items, bars, slots, list refreshed);
//   if the item did not land at all it is logged, reported, and visible in
//   the list again (it never left the inventory).
// Every area is watched; only the power-up step is skeleton-only.
// Threads: ink controller callbacks (UI thread); the power-up only queues a
// request on the equipment system, as the vanilla effector does.
@wrapMethod(RipperDocGameController)
private final func EquipCyberware(itemData: wref<gameItemData>) -> Bool {
  let area: gamedataEquipmentArea = this.m_hoverArea;
  let target: Int32 = -1;
  let picked: String = "";
  let grid: wref<CyberwareInventoryMiniGrid> = this.GetMinigrid(area);
  if IsDefined(grid) && IsDefined(itemData) {
    target = grid.GetSlotToEquipe(itemData.GetID());
    picked = grid.CyberpsychoPickedText();
  }
  let sent: Bool = wrappedMethod(itemData);
  if sent && IsDefined(itemData) && IsDefined(this.m_player) {
    this.CyberpsychoWatchEquip(itemData.GetID(), area, target, picked);
  }
  return sent;
}

// ---------------------------------------------------------------- v0.2.11: optics stay at ripperdocs (issue #86)
// Vanilla blocks removing optics at a ripperdoc (OnSlotClick: Eyes area +
// unequip_item -> FaceUnequipBlocked). Cyberware-EX's own OnSlotClick wrap
// handles that click first (Eyes, m_isActivePanel) and calls UnequipCyberware
// directly; its wrap runs outside ours (bundle order SSF > Cyberware-EX >
// Cyberpsycho > vanilla), so an OnSlotClick wrap here never sees the click.
// This wrap of the shared unequip step blocks a plain removal (no item to
// equip in its place) of an Eyes item on the ripperdoc screen while the
// setting is on. A replacement (the equip path passes itemToEquip) and the
// faceplate in its own slot (Cyberpsycho's faceplate slot) still go through.
// Works the same without Cyberware-EX (vanilla never gets here for optics).
@wrapMethod(RipperDocGameController)
private final func UnequipCyberware(itemData: wref<gameItemData>, opt itemToEquip: wref<gameItemData>, opt skipRefresh: Bool) -> Bool {
  if this.CyberpsychoKeepsOptics(itemData, itemToEquip) {
    this.m_isInEquipPopup = false;
    this.CyberpsychoNotify(UIMenuNotificationType.FaceUnequipBlocked);
    CPTrace(this.m_player.GetGame(), "optics stay at ripperdocs: removal blocked");
    return false;
  }
  return wrappedMethod(itemData, itemToEquip, skipRefresh);
}

@addMethod(RipperDocGameController)
private func CyberpsychoKeepsOptics(itemData: wref<gameItemData>, itemToEquip: wref<gameItemData>) -> Bool {
  if !IsDefined(itemData) || IsDefined(itemToEquip) || !IsDefined(this.m_player)
      || !Equals(this.m_screen, CyberwareScreenType.Ripperdoc) {
    return false;
  }
  let game: GameInstance = this.m_player.GetGame();
  let s: ref<CPSettings> = CPGetSettings(game);
  if !IsDefined(s) || !s.keepOpticsAtRipperdocs {
    return false;
  }
  let id: ItemID = itemData.GetID();
  if NotEquals(EquipmentSystem.GetEquipAreaType(id), gamedataEquipmentArea.EyesCW) {
    return false;
  }
  return !(CPFace.IsFaceplate(id) && CPFace.Enforced(game));
}

// ---------------------------------------------------------------- v0.2.4: the clicked cell's slot (issue #17)
// Owner log of 0.2.3 (skeleton raised to 7): "Spring Joints into skeleton
// slot 3 (empty)", "Bionic Joints into slot 4 (empty)", then Dense Marrow and
// Universal Booster both "into slot 4 (holds an item)", although the owner
// clicked cells further right; each replaced item went back to the
// inventory. The 0.2.3 "the boost never comes" idea was wrong: every boost
// arrived after 1 to 3 frames. Cause, from the scripts: the screen never
// asks which cell was clicked. Clicking a cell only selects it
// (SetMinigridSelection -> SelectSlot(position of the cell in m_gridData));
// the equip then takes GetSlotToEquipe, which in the game and in
// Cyberware-EX's replacement returns the slot of an item with the same
// cyberwareType, else the LOWEST empty unlocked slot, and only when there is
// none the selection, as a position in the widget list (m_gridData), not as
// the cell's slot index (every grid refresh clears the selection, then slot
// 0). So a pick for cell 5, 6 or 7 went to the lowest empty slot (3, then
// 4), and later to a selected position. Why that position was 4 for the last
// two picks cannot be read from the scripts (a lower empty or locked cell,
// or a selection left from an earlier click; the new log line names the
// clicked cell). Our split rows move widgets only, never m_gridData, so
// positions and slot indices agree (checked and logged on every split).
// Fix: when a cell of this body
// part is selected, the equip goes to that cell's own slot index
// (InventoryItemDisplayController.GetSlotIndex, set when the cell was set up,
// whatever row it is drawn in); the game's "same kind replaces" rule stays
// first (CPLogic.CellEquipTarget). Without a selection the game's choice
// stands. Locked cells are never a target.
@addMethod(CyberwareInventoryMiniGrid)
public func CyberpsychoPickedSlot() -> Int32 {
  let sel: Int32 = this.m_selectedSlotIndex;
  if sel < 0 || sel >= ArraySize(this.m_gridData) {
    return -1;
  }
  let cell: wref<InventoryItemDisplayController> = this.m_gridData[sel];
  if !IsDefined(cell) || cell.IsLocked() {
    return -1;
  }
  return cell.GetSlotIndex();
}

// The slot of an unlocked cell whose item has the same cyberwareType as the
// item (not "None"), else -1.
@addMethod(CyberwareInventoryMiniGrid)
public func CyberpsychoSameTypeSlot(itemID: ItemID) -> Int32 {
  let wanted: CName = TweakDBInterface.GetCName(ItemID.GetTDBID(itemID) + t".cyberwareType", n"None");
  if Equals(wanted, n"None") {
    return -1;
  }
  let i: Int32 = 0;
  while i < ArraySize(this.m_gridData) {
    let cell: wref<InventoryItemDisplayController> = this.m_gridData[i];
    if IsDefined(cell) && !cell.IsLocked() {
      let held: wref<UIInventoryItem> = cell.GetUIInventoryItem();
      if IsDefined(held) && Equals(TweakDBInterface.GetCName(held.GetTweakDBID() + t".cyberwareType", n"None"), wanted) {
        return cell.GetSlotIndex();
      }
    }
    i += 1;
  }
  return -1;
}

@addMethod(CyberwareInventoryMiniGrid)
public func CyberpsychoCellTarget(itemID: ItemID, wrapped: Int32) -> Int32 {
  return CPLogic.CellEquipTarget(this.CyberpsychoSameTypeSlot(itemID), this.CyberpsychoPickedSlot(), wrapped);
}

// For the equip log line: the clicked cell (its position and slot index).
@addMethod(CyberwareInventoryMiniGrid)
public func CyberpsychoPickedText() -> String {
  let sel: Int32 = this.m_selectedSlotIndex;
  if sel < 0 || sel >= ArraySize(this.m_gridData) {
    return "no cell selected";
  }
  return "clicked cell slot " + IntToString(this.CyberpsychoPickedSlot() + 1) + " (position " + IntToString(sel + 1) + ")";
}

// Self-check after the split (Screen.reds): every cell's own slot index must
// equal its place in the grid's list; one log line per body part if not.
@addMethod(CyberwareInventoryMiniGrid)
public func CyberpsychoCheckCellIndices() -> String {
  let i: Int32 = 0;
  while i < ArraySize(this.m_gridData) {
    let cell: wref<InventoryItemDisplayController> = this.m_gridData[i];
    if IsDefined(cell) && cell.GetSlotIndex() != i {
      return "position " + IntToString(i + 1) + " holds the cell of slot " + IntToString(cell.GetSlotIndex() + 1);
    }
    i += 1;
  }
  return "";
}

@addMethod(RipperDocGameController)
private func CyberpsychoItemName(item: ItemID) -> String {
  let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(item));
  if !IsDefined(rec) {
    return "(unknown item)";
  }
  return GetLocalizedTextByKey(rec.DisplayName());
}

@addMethod(RipperDocGameController)
private func CyberpsychoWatchEquip(item: ItemID, area: gamedataEquipmentArea, target: Int32, picked: String) {
  let check: ref<CPSwapCheck> = new CPSwapCheck();
  check.item = item;
  check.name = this.CyberpsychoItemName(item);
  check.area = area;
  check.slot = target;
  let side: ref<Item_Record>;
  if RPGManager.CyberwareHasSideUpgrade(item, side) && IsDefined(side) {
    check.boosted = side.GetID();
  }
  check.waitsForBoost = Equals(area, gamedataEquipmentArea.MusculoskeletalSystemCW)
    && this.m_isMusculoskeletalUpgrade3Unlocked && TDBID.IsValid(check.boosted);
  let line: String = "equip: " + check.name + " into " + CPSlots.AreaName(area) + " slot " + IntToString(target + 1)
    + " " + this.CyberpsychoSlotInfo(area, target) + ", " + picked
    + (check.waitsForBoost ? ", License to Chrome boost expected" : "");
  // Logged always for the skeleton and for slots above the record (the
  // owner's test), else only with Debug log on.
  if Equals(area, gamedataEquipmentArea.MusculoskeletalSystemCW) || target >= CPSlots.VanillaCount(area) {
    CPLog(line);
  } else {
    CPTrace(this.m_player.GetGame(), line);
  }
  this.QueueEvent(check);
}

// 0 not there, 1 the item (at: its index), 2 its boosted copy in the target slot.
@addMethod(RipperDocGameController)
private func CyberpsychoSwapInSlot(data: ref<EquipmentSystemPlayerData>, evt: ref<CPSwapCheck>, out at: Int32) -> Int32 {
  at = -1;
  let size: Int32 = data.CyberpsychoSlotCount(evt.area);
  if evt.slot >= 0 && evt.slot < size {
    let held: ItemID = data.CyberpsychoItemInSlot(evt.area, evt.slot);
    if ItemID.IsValid(held) && held == evt.item {
      at = evt.slot;
      return 1;
    }
    if ItemID.IsValid(held) && TDBID.IsValid(evt.boosted) && ItemID.GetTDBID(held) == evt.boosted {
      at = evt.slot;
      return 2;
    }
  }
  // Another index (a wrap may move it, e.g. the face rule).
  let elsewhere: Int32 = data.GetSlotIndex(evt.item, evt.area);
  if elsewhere >= 0 {
    at = elsewhere;
    return 1;
  }
  return 0;
}

// The screen's own end-of-equip steps (HandleItemEquipped), for an equip the
// screen is still waiting for: equip state reset, items, bars, slots, list.
@addMethod(RipperDocGameController)
private func CyberpsychoSwapRecover() {
  this.m_isInEquipPopup = false;
  this.m_isPurchaseEquip = false;
  this.m_hasEquipEventTriggered = true;
  this.m_handleItemEquippedOnItemAdded = TDBID.None();
  this.m_equippedSlotIndex = -1;
  this.CyberpsychoRedraw();
}

// ---------------------------------------------------------------- v0.2.6: redraw after the equip (issue #34)
// Owner log of 0.2.5: every skeleton pick was in the clicked slot after 1 to
// 3 frames and the screen had finished the equip, yet the cell looked empty
// until another cell changed (and the next pick into that "empty" cell
// replaced its item). The screen's refresh after an equip is
// HandleItemEquipped -> UpdateMinigrids: every grid's UpdateData sets each
// cell up with UIInventoryScriptableSystem.GetPlayerAreaItems(area), i.e. the
// item in each slot looked up in the screen's own item list (m_playerItems).
// Two things can make that refresh draw the slot empty although the equip is
// done: the screen listens to UI_Equipment.itemEquipped with a *delayed*
// blackboard listener, so for skeleton cyberware with the License to Chrome
// boost the original's and the copy's equip can arrive as one call for the
// copy, and the screen then refreshes at once instead of waiting for the
// copy (HandleItemEquipped only waits when it saw the original); and the
// copy is a new item that the item list learns about only a little later
// (UIInventoryItemAdded, which refreshes the item list but not the grids).
// Either way the cell is set up with "no item" and nothing draws it again
// [inferred from the scripts and the log; the exact order is not visible
// offline]. Fix: the 0.2.3 watcher now also checks the cell: once the item
// (or its copy) is in the slot and the screen has finished, the cell of that
// slot must show that item; if it does not and the screen's item list knows
// the item, the body parts are redrawn with the game's own refresh steps
// (CyberpsychoRedraw), at most SwapMaxRedraws times, and checked again on the
// next frame. Ripperdoc and inventory alike (every EquipCyberware is watched).
@addMethod(CyberwareInventoryMiniGrid)
public func CyberpsychoCellShows(slot: Int32, item: ItemID) -> Bool {
  let i: Int32 = 0;
  while i < ArraySize(this.m_gridData) {
    let cell: wref<InventoryItemDisplayController> = this.m_gridData[i];
    if IsDefined(cell) && cell.GetSlotIndex() == slot {
      let shown: wref<UIInventoryItem> = cell.GetUIInventoryItem();
      return IsDefined(shown) && shown.GetID() == item;
    }
    i += 1;
  }
  // No cell for that slot (not drawn): nothing to redraw.
  return true;
}

// The game's own refresh steps after an equip (HandleItemEquipped): items,
// both bars, every body part's cells (UpdateMinigrids: also our row split,
// Screen.reds), the item list next frame.
@addMethod(RipperDocGameController)
private func CyberpsychoRedraw() {
  this.PreparePlayerItems();
  this.UpdateCapacityBar(false);
  this.UpdateArmorBar(false);
  this.UpdateMinigrids();
  this.RefreshInventoryNextFrame();
}

@addMethod(RipperDocGameController)
protected cb func OnCyberpsychoSwapCheck(evt: ref<CPSwapCheck>) -> Bool {
  if !IsDefined(evt) || !IsDefined(this.m_player) {
    return false;
  }
  let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(this.m_player);
  if !IsDefined(data) {
    return false;
  }
  let game: GameInstance = this.m_player.GetGame();
  let at: Int32 = -1;
  let inSlot: Int32 = this.CyberpsychoSwapInSlot(data, evt, at);
  let extra: Bool = at >= CPSlots.VanillaCount(evt.area);
  let kicked: Bool = evt.kicked;
  let redraws: Int32 = evt.redraws;
  let place: String = CPSlots.AreaName(evt.area) + " slot " + IntToString(at + 1);
  // v0.2.6 (issue #34): does the cell of that slot show what is in it?
  let cellOk: Bool = true;
  let uiKnows: Bool = false;
  if inSlot != 0 && at >= 0 {
    let held: ItemID = data.CyberpsychoItemInSlot(evt.area, at);
    let grid: wref<CyberwareInventoryMiniGrid> = this.GetMinigrid(evt.area);
    if IsDefined(grid) {
      cellOk = grid.CyberpsychoCellShows(at, held);
    }
    let known: wref<UIInventoryItem> = this.m_uiInventorySystem.GetPlayerItem(held);
    uiKnows = IsDefined(known);
  }
  // Logged always for the skeleton and for slots above the record (as the
  // equip line), else only with Debug log on.
  let loud: Bool = Equals(evt.area, gamedataEquipmentArea.MusculoskeletalSystemCW) || extra;
  switch CPLogic.SwapWatchAction(evt.hops, inSlot, evt.waitsForBoost, extra, kicked, this.m_hasEquipEventTriggered,
      cellOk, uiKnows, redraws) {
    case 1:
      CPTrace(game, "equip: " + evt.name + (inSlot == 2 ? " (boosted)" : "") + " is in " + place + " after "
        + IntToString(evt.hops) + " frames" + (redraws > 0 ? ", cell redrawn " + IntToString(redraws) + "x" : ""));
      return false;
    case 5:
      redraws += 1;
      this.CyberpsychoRedraw();
      let line: String = "equip: " + evt.name + (inSlot == 2 ? " (boosted)" : "") + " is in " + place
        + " but its cell looked empty after " + IntToString(evt.hops) + " frames; body parts redrawn ("
        + IntToString(redraws) + ")";
      if loud {
        CPLog(line);
      } else {
        CPTrace(game, line);
      }
      break;
    case 6:
      CPLog("equip: " + evt.name + " is in " + place + ", but its cell still does not show it after "
        + IntToString(evt.hops) + " frames and " + IntToString(redraws) + " redraws"
        + (uiKnows ? "" : " (the screen's item list does not know the item yet)") + "; reopen the screen");
      return false;
    case 2:
      PowerUpCyberwareEffector.PowerUpCyberwareInSlot(this.m_player, evt.area, at);
      kicked = true;
      CPLog("equip: " + evt.name + " sits in " + place + " but its License to Chrome boost did not come after "
        + IntToString(evt.hops) + " frames (the slot's power-up did not run); started the power-up for that slot");
      break;
    case 3:
      CPLog("equip: " + evt.name + " did NOT land in " + CPSlots.AreaName(evt.area) + " slot " + IntToString(evt.slot + 1)
        + " after " + IntToString(evt.hops) + " frames " + this.CyberpsychoSlotInfo(evt.area, evt.slot)
        + "; the screen was refreshed, the item stays in the inventory");
      this.CyberpsychoSwapRecover();
      CPToast(game, evt.name + " could not be installed; it stays in the inventory");
      return false;
    case 4:
      CPLog("equip: " + evt.name + (inSlot == 2 ? " (boosted)" : "") + " is in " + place + ", but the screen was still waiting after "
        + IntToString(evt.hops) + " frames" + (evt.waitsForBoost ? " (for the License to Chrome boost)" : "")
        + "; screen refreshed");
      this.CyberpsychoSwapRecover();
      return false;
    default:
      break;
  }
  let again: ref<CPSwapCheck> = new CPSwapCheck();
  again.item = evt.item;
  again.name = evt.name;
  again.area = evt.area;
  again.slot = evt.slot;
  again.hops = evt.hops + 1;
  again.boosted = evt.boosted;
  again.waitsForBoost = evt.waitsForBoost;
  again.kicked = kicked;
  again.redraws = redraws;
  this.QueueEvent(again);
  return false;
}

@wrapMethod(RipperDocGameController)
protected cb func OnSlotClick(evt: ref<ItemDisplayClickEvent>) -> Bool {
  let isEquip: Bool = evt.actionName.IsAction(n"click") || evt.actionName.IsAction(n"tap");
  let isUnequip: Bool = evt.actionName.IsAction(n"unequip_item");
  if (isEquip || isUnequip) && Equals(this.m_screen, CyberwareScreenType.Inventory) {
    let reason: String = this.CyberpsychoSwapBlockReason();
    if Equals(reason, "") {
      this.CyberpsychoInventorySwap(evt, isEquip);
      return false;
    }
    if IsDefined(this.m_player) {
      CPTrace(this.m_player.GetGame(), "insta-swap: not allowed: " + reason);
      if Equals(reason, "in combat") {
        CPToast(this.m_player.GetGame(), "insta-swap is blocked in combat");
      }
    }
  }
  return wrappedMethod(evt);
}

// Button hints: vanilla adds item hints in the inventory screen not at all
// (OnSlotHover calls SetButtonHintsHover only outside it), so they are
// added here; OnSlotUnhover removes "select" and "unequip_item" again.
@wrapMethod(RipperDocGameController)
protected cb func OnSlotHover(evt: ref<ItemDisplayHoverOverEvent>) -> Bool {
  // v0.2.6 (issue #33): vanilla shows the category tooltip for an empty cell
  // from inside this callback; the flag makes our ShowCategoryTooltip wrap
  // skip that one request (the label's own hover tooltip is not affected).
  this.cpSkipCategoryTooltip = this.CyberpsychoSkipEmptyTooltip(evt);
  let result: Bool = wrappedMethod(evt);
  this.cpSkipCategoryTooltip = false;
  // v0.1.7: quickslot assignment needs the hovered item (QuickslotMenu.reds).
  this.CyberpsychoQsHover(evt);
  let item: wref<UIInventoryItem> = evt.uiInventoryItem;
  if !IsDefined(item) || Equals(evt.displayContextData.GetDisplayContext(), ItemDisplayContext.Vendor)
    || NotEquals(this.CyberpsychoSwapBlockReason(), "") {
    return result;
  }
  if item.IsEquipped() {
    if NotEquals(item.GetEquipmentArea(), gamedataEquipmentArea.EyesCW)
      || CPFace.IsFaceplate(item.GetID()) && CPFace.Enforced(this.GetPlayerControlledObject().GetGame()) {
      this.m_buttonHintsController.AddButtonHint(n"unequip_item", GetLocalizedText("UI-UserActions-Unequip"));
    }
  } else {
    this.m_buttonHintsController.AddButtonHint(n"select", GetLocalizedText("UI-UserActions-Equip"));
  }
  return result;
}

// ---------------------------------------------------------------- v0.2.6: no tooltip on empty cells (issue #33)
// Hovering an empty, unlocked cell makes the game show its category tooltip
// ("NO CYBERWARE TO INSTALL" and the body part's blurb, RipperdocCategoryTooltip)
// at the body part's first or last cell: OnSlotHover -> ShowCategoryTooltip,
// then return. With the compact layout that spot is often far from the cell
// and covers other cells. With "Hide tooltips of empty slots" on, that one
// request is skipped; the hover itself (highlight, doll, hints, the button
// state for gamepad navigation) runs as before. Installed items keep their
// tooltip (ShowCWTooltip), locked / perk-gated cells their perk tooltip, the
// body-part label its category tooltip (OnCategoryHoverOverEvent).
@addField(RipperDocGameController)
private let cpSkipCategoryTooltip: Bool;

@addMethod(RipperDocGameController)
private func CyberpsychoSkipEmptyTooltip(evt: ref<ItemDisplayHoverOverEvent>) -> Bool {
  if !IsDefined(evt) || !IsDefined(this.m_player) {
    return false;
  }
  let display: wref<InventoryItemDisplayController> = evt.display;
  if !IsDefined(display) {
    return false;
  }
  let s: ref<CPSettings> = CPGetSettings(this.m_player.GetGame());
  return CPLogic.SkipEmptySlotTooltip(IsDefined(s) && s.hideEmptySlotTooltips, IsDefined(evt.uiInventoryItem),
    display.IsLocked());
}

@wrapMethod(RipperDocGameController)
private final func ShowCategoryTooltip(equipArea: gamedataEquipmentArea) {
  if this.cpSkipCategoryTooltip {
    this.cpSkipCategoryTooltip = false;
    return;
  }
  wrappedMethod(equipArea);
}

// ---------------------------------------------------------------- v0.2.6: empty cells like the ripperdoc's (issue #32)
// The inventory's Cyberware tab is drawn as a read-only screen
// (CyberwareInventoryMiniGrid.OnSlotSpawned, inventory only): an empty cell
// gets SetCyberwareEmptyInInventroy (hides its dark background, the circuit
// lines and the "+" (icon_add), shows the "socket" picture
// (cyberwareEmptyIcon, fullscreen_elements.inkatlas part "socket") and the
// state ReadOnly), a filled cell SetCyberwarePrieviewInInventroy (faint
// frame). A redraw (UpdateMinigrids -> UpdateData -> Setup, which only
// happens because insta-swap equips and unequips there) sets the content but
// never undoes either: so after an unequip a cell drawn empty showed the
// "+" and the circuit lines over the socket ("+" in a small square), a cell
// drawn filled and emptied later the plain look, and a cell drawn empty and
// filled later the ripperdoc's filled look. Not Cyberware-EX's style (it
// does not touch these widgets) and not the compact layout (it only moves
// the widgets). With insta-swap on, every cell of the inventory tab now gets
// one look after every draw: empty cells the ripperdoc's empty cell (dark
// background, circuit lines, "+", no socket), filled cells the game's
// inventory look. Widget lists from slots.inkwidget (itemDisplay).
@addMethod(InventoryItemDisplayController)
public func CyberpsychoInventoryLook(look: Int32) {
  if look == 0 {
    return;
  }
  let root: wref<inkWidget> = this.GetRootWidget();
  if IsDefined(root) && Equals(root.GetState(), n"ReadOnly") {
    root.SetState(n"Default");
  }
  inkWidgetRef.SetVisible(this.m_cyberwareEmptyImage, false);
  if look == 2 {
    // Idempotent: hides the background and lines again, faint frame.
    this.SetCyberwarePrieviewInInventroy();
    return;
  }
  // What NewRefreshUI leaves for an empty cell when nothing hid it before
  // (the ripperdoc): background and lines on, equipped widgets off.
  let i: Int32 = 0;
  while i < ArraySize(this.m_hideWhenCyberwareInInventory) {
    inkWidgetRef.SetVisible(this.m_hideWhenCyberwareInInventory[i], true);
    i += 1;
  }
  i = 0;
  while i < ArraySize(this.m_equippedWidgets) {
    inkWidgetRef.SetVisible(this.m_equippedWidgets[i], false);
    i += 1;
  }
  i = 0;
  while i < ArraySize(this.m_hideWhenEquippedWidgets) {
    inkWidgetRef.SetVisible(this.m_hideWhenEquippedWidgets[i], true);
    i += 1;
  }
  i = 0;
  while i < ArraySize(this.m_showInEmptyWidgets) {
    inkWidgetRef.SetVisible(this.m_showInEmptyWidgets[i], true);
    i += 1;
  }
  i = 0;
  while i < ArraySize(this.m_hideInEmptyWidgets) {
    inkWidgetRef.SetVisible(this.m_hideInEmptyWidgets[i], false);
    i += 1;
  }
  inkWidgetRef.SetVisible(this.m_itemEmptyImage, true);
}

@addMethod(CyberwareInventoryMiniGrid)
public func CyberpsychoCellLook(cell: wref<InventoryItemDisplayController>) {
  if !IsDefined(cell) || !IsDefined(this.m_player) {
    return;
  }
  let s: ref<CPSettings> = CPGetSettings(this.m_player.GetGame());
  let look: Int32 = CPLogic.InventoryCellLook(Equals(this.m_screen, CyberwareScreenType.Inventory),
    IsDefined(s) && s.equipAnywhere, cell.IsPerkRequiredCyberware(), cell.IsLocked(),
    IsDefined(cell.GetUIInventoryItem()));
  cell.CyberpsychoInventoryLook(look);
  this.CyberpsychoCellArrow(cell, s);
}

// v0.3.10 (issue #159): upgrade arrow. The game starts the looping animation
// itemDisplay_upgrade through InventoryItemDisplayController
// .SetUpgradableCyberware(RPGManager.CanUpgradeCyberware(..)) in this grid's
// SetupData / OnSlotSpawned and UpdateData (the only callers; the paperdoll
// and the backpack have no such arrow). Called after each of them (our
// OnSlotSpawned wrap and the UpdateMinigrids wrap), so a reused cell is
// stopped again too: SetUpgradableCyberware(false) stops the running
// animation and starts none. CanUpgradeCyberware itself is not touched (the
// tooltip hint and the ripperdoc stay as they are).
@addMethod(CyberwareInventoryMiniGrid)
public func CyberpsychoCellArrow(cell: wref<InventoryItemDisplayController>, s: ref<CPSettings>) {
  if IsDefined(s) && CPLogic.HideUpgradeArrow(Equals(this.m_screen, CyberwareScreenType.Inventory),
      s.upgradeArrowOnlyAtRipperdoc) {
    cell.SetUpgradableCyberware(false);
  }
}

// After a redraw of every body part (UpdateMinigrids, Screen.reds).
@addMethod(CyberwareInventoryMiniGrid)
public func CyberpsychoCellLooks() {
  let i: Int32 = 0;
  while i < ArraySize(this.m_gridData) {
    this.CyberpsychoCellLook(this.m_gridData[i]);
    i += 1;
  }
}
