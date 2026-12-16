// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Ripperdoc stock trace (0.1.6, issue #85). One log line each time a
// ripperdoc's Cyberware screen builds its list of cyberware for sale
// (RipperDocGameController.PrepareVendorItems: on opening, and after a buy or
// sale). It says at which step the vendor's cyberware drops out, following
// vanilla Vendor.GetCyberwareForSale and RipperDocGameController's own pass:
//   stock entries (Vendor.m_stock) > cyberware among them > the player may
//   buy (PlayerCanBuy: the entry's generation prereqs, i.e. the player level
//   band) > not owned (vanilla hides records V already owns unless they use
//   variants) > for sale > with an item on the vendor's NPC (FillVendorInventory
//   gives them; without it the screen drops the entry) > on the screen
//   (entries in the controller's per-area cache).
// Only reads: no stock, inventory or screen state is changed (PlayerCanBuy
// gets a local copy of the entry). Bounded by Vendor.GetMaxItemStacksPerVendor
// (1000 entries); runs only when the screen builds the list, on the game
// thread, and only while the setting is on.
//
// 0.1.7 (issue #85, second look): the stock reached the per-area cache (100 of
// 100 in game) but a body slot's list still showed only owned cyberware. Two
// more lines per opened slot follow the list from the cache to the grid:
//   "ripperdoc list:" (after DisplayInventory) the slot's area, its cache
//     entries, and why vanilla's FilterItem would drop them (no item object,
//     equipped, recipe, side upgrade equipped, other area) or pass them;
//   "ripperdoc grid:" (after RipperdocInventoryController.ShowArea, inside
//     every other mod's wrap of it) the player / vendor entries it received,
//     the entries in the grid's data source, how many vendor entries the
//     grid's data view (vanilla's or another mod's) lets through, the view's
//     size and class.

module CPDiag

@wrapMethod(RipperDocGameController)
private final func PrepareVendorItems() {
  wrappedMethod();
  if !IsDefined(this.m_player) || !IsDefined(this.m_VendorDataManager) {
    return;
  }
  let sys: ref<CPDiagSystem> = CPDiagSystem.Get(this.m_player.GetGame());
  if !IsDefined(sys) || !sys.VendorTraceWanted() {
    return;
  }
  let vendorObject: wref<GameObject> = this.m_VendorDataManager.GetVendorInstance();
  if !IsDefined(vendorObject) {
    sys.WriteTraceLine("ripperdoc stock: no vendor object");
    return;
  }
  let vendor: ref<Vendor> = MarketSystem.GetInstance(this.m_player.GetGame()).GetVendor(vendorObject);
  let report: String = "no vendor in the market system";
  if IsDefined(vendor) {
    report = vendor.CPDiagCyberwareReport();
  }
  let shown: Int32 = 0;
  let i: Int32 = 0;
  while i < ArraySize(this.m_cachedVendorItems) {
    shown += ArraySize(this.m_cachedVendorItems[i]);
    i += 1;
  }
  sys.WriteTraceLine("ripperdoc stock: " + report + ", on the screen " + IntToString(shown)
    + ", screen " + EnumValueToString("CyberwareScreenType", Cast<Int64>(EnumInt(this.m_screen)))
    + ", tutorial " + BoolToString(this.m_isTutorial));
}

@addMethod(Vendor)
public final func CPDiagCyberwareReport() -> String {
  let game: GameInstance = this.m_gameInstance;
  let player: ref<PlayerPuppet> = GetPlayer(game);
  if !IsDefined(player) {
    return "no player";
  }
  let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(game);
  let level: Float = GameInstance.GetStatsSystem(game).GetStatValue(Cast<StatsObjectID>(player.GetEntityID()), gamedataStatType.Level);
  let total: Int32 = ArraySize(this.m_stock);
  let cap: Int32 = Vendor.GetMaxItemStacksPerVendor(true);
  let cyberware: Int32 = 0;
  let buyable: Int32 = 0;
  let owned: Int32 = 0;
  let forSale: Int32 = 0;
  let noItem: Int32 = 0;
  let i: Int32 = 0;
  while i < ArraySize(this.m_stock) && i < cap {
    let stack: SItemStack = this.m_stock[i];
    let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(stack.itemID));
    if IsDefined(rec) && rec.TagsContains(n"Cyberware") {
      cyberware += 1;
      if this.PlayerCanBuy(stack) {
        buyable += 1;
        if !rec.UsesVariants() && ts.HasItem(player, ItemID.CreateQuery(ItemID.GetTDBID(stack.itemID))) {
          owned += 1;
        } else {
          forSale += 1;
          if !IsDefined(ts.GetItemData(this.m_vendorObject, stack.itemID)) {
            noItem += 1;
          }
        }
      }
    }
    i += 1;
  }
  let npc: ref<NPCPuppet> = this.m_vendorObject as NPCPuppet;
  let active: String = IsDefined(npc) ? BoolToString(ScriptedPuppet.IsActive(npc)) : "not an NPC";
  return TDBID.ToStringDEBUG(this.m_tweakID) + ": player level " + FloatToStringPrec(level, 0)
    + ", stock " + IntToString(total) + ", cyberware " + IntToString(cyberware)
    + ", buyable (level band) " + IntToString(buyable) + ", of those already owned " + IntToString(owned)
    + ", for sale " + IntToString(forSale) + ", for sale but no item on the vendor " + IntToString(noItem)
    + ", vendor inventory filled " + BoolToString(this.m_inventoryInit) + ", vendor NPC active " + active;
}

@wrapMethod(RipperDocGameController)
private final func DisplayInventory(visible: Bool) {
  wrappedMethod(visible);
  if !visible || !IsDefined(this.m_player) || !Equals(this.m_screen, CyberwareScreenType.Ripperdoc) {
    return;
  }
  let sys: ref<CPDiagSystem> = CPDiagSystem.Get(this.m_player.GetGame());
  if !IsDefined(sys) || !sys.VendorTraceWanted() {
    return;
  }
  let area: gamedataEquipmentArea = this.m_filterArea;
  let index: Int32 = this.EquipmentAreaToIndex(area);
  let cached: Int32 = -1;
  if index >= 0 {
    cached = ArraySize(this.m_cachedVendorItems[index]);
  }
  let data: array<wref<WrappedUIInventoryItem>> = this.GetVendorItems(area);
  let playerData: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetInstance(this.m_player).GetPlayerData(this.m_player);
  let noItem: Int32 = 0;
  let equipped: Int32 = 0;
  let recipe: Int32 = 0;
  let side: Int32 = 0;
  let otherArea: Int32 = 0;
  let firstOther: String = "";
  let pass: Int32 = 0;
  let i: Int32 = 0;
  while i < ArraySize(data) {
    let w: wref<WrappedUIInventoryItem> = data[i];
    if !IsDefined(w) || !IsDefined(w.Item) {
      noItem += 1;
    } else {
      let item: wref<UIInventoryItem> = w.Item;
      if item.IsEquipped() {
        equipped += 1;
      } else {
        if item.IsRecipe() {
          recipe += 1;
        } else {
          if IsDefined(playerData) && playerData.IsSideUpgradeEquipped(item.GetID()) {
            side += 1;
          } else {
            if NotEquals(area, gamedataEquipmentArea.Invalid) && NotEquals(area, item.GetEquipmentArea()) {
              otherArea += 1;
              if otherArea == 1 {
                firstOther = EnumValueToString("gamedataEquipmentArea", Cast<Int64>(EnumInt(item.GetEquipmentArea())));
              }
            } else {
              pass += 1;
            }
          }
        }
      }
    }
    i += 1;
  }
  sys.WriteTraceLine("ripperdoc list: area " + EnumValueToString("gamedataEquipmentArea", Cast<Int64>(EnumInt(area)))
    + " (cache index " + IntToString(index) + ", cached " + IntToString(cached) + "), vendor entries "
    + IntToString(ArraySize(data)) + ": no item object " + IntToString(noItem) + ", equipped " + IntToString(equipped)
    + ", recipe " + IntToString(recipe) + ", side upgrade equipped " + IntToString(side) + ", other area "
    + IntToString(otherArea) + (otherArea > 0 ? " (first " + firstOther + ")" : "") + ", pass " + IntToString(pass));
}

@wrapMethod(RipperdocInventoryController)
public final func ShowArea(playerItems: array<ref<RipperdocWrappedUIInventoryItem>>, vendorItems: array<ref<RipperdocWrappedUIInventoryItem>>, area: gamedataEquipmentArea) {
  let receivedPlayer: Int32 = ArraySize(playerItems);
  let receivedVendor: Int32 = ArraySize(vendorItems);
  wrappedMethod(playerItems, vendorItems, area);
  let game: GameInstance = GetGameInstance();
  if !GameInstance.IsValid(game) {
    return;
  }
  let sys: ref<CPDiagSystem> = CPDiagSystem.Get(game);
  if !IsDefined(sys) || !sys.VendorTraceWanted() || !IsDefined(this.m_backpackItemsDataSource) {
    return;
  }
  let entries: array<ref<IScriptable>> = this.m_backpackItemsDataSource.GetArray();
  let vendorEntries: Int32 = 0;
  let playerEntries: Int32 = 0;
  let noItem: Int32 = 0;
  let vendorPass: Int32 = 0;
  let i: Int32 = 0;
  while i < ArraySize(entries) {
    let w: ref<RipperdocWrappedUIInventoryItem> = entries[i] as RipperdocWrappedUIInventoryItem;
    if IsDefined(w) {
      if !IsDefined(w.InventoryItem) {
        noItem += 1;
      }
      if IsDefined(w.DisplayContext) && w.DisplayContext.IsVendorItem() {
        vendorEntries += 1;
        if IsDefined(this.m_backpackItemsDataView) && this.m_backpackItemsDataView.FilterItem(w) {
          vendorPass += 1;
        }
      } else {
        playerEntries += 1;
      }
    }
    i += 1;
  }
  let viewSize: Int32 = -1;
  let viewClass: String = "none";
  if IsDefined(this.m_backpackItemsDataView) {
    viewSize = Cast<Int32>(this.m_backpackItemsDataView.Size());
    viewClass = NameToString(this.m_backpackItemsDataView.GetClassName());
  }
  sys.WriteTraceLine("ripperdoc grid: area " + EnumValueToString("gamedataEquipmentArea", Cast<Int64>(EnumInt(area)))
    + ", received player " + IntToString(receivedPlayer) + " / vendor " + IntToString(receivedVendor)
    + ", data source player " + IntToString(playerEntries) + " / vendor " + IntToString(vendorEntries)
    + " (no item object " + IntToString(noItem) + "), vendor entries the view lets through " + IntToString(vendorPass)
    + ", view size " + IntToString(viewSize) + ", view " + viewClass);
}
