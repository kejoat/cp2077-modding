// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Row cache (DESIGN.md §2): everything search and sort need, read once per
// item per menu open and stored on the item's wrapper. The game builds new
// wrappers on every list refresh, so the cache never outlives a refresh.
// Volatile states (equipped, favourite, new, affordable) are not cached; the
// pane reads them live when a state filter is on.

module SortSearchFilter

@addField(WrappedInventoryItemData)
public let ssf_row: ref<SSFRow>;

public class SSFRow {
  public let name: String;
  public let search: String;
  public let typeOrder: Int32;
  public let tier: Int32;
  public let plus: Int32;
  public let quality: Int32;
  public let value: Float;
  public let weight: Float;
  public let valuePerWeight: Float;
  public let stat: Float;
  public let level: Int32;
  // Cyberware: capacity cost (the HumanityAvailable equip requirement).
  public let capacity: Float;
  public let isNew: Bool;
  public let uid: Uint64;
  public let staticBits: Int32;

  // Pure helpers shared with the tests.
  public static func QualityKey(tier: Int32, plus: Int32) -> Int32 {
    return tier * 10 + plus;
  }

  // NaN compares neither < nor > anything, which would break the strict weak
  // order the native sort relies on; such a value counts as 0.
  public static func Finite(x: Float) -> Float {
    if x != x {
      return 0.0;
    }
    return x;
  }

  public static func ValuePerWeight(value: Float, weight: Float) -> Float {
    if weight > 0.001 {
      return value / weight;
    }
    // weightless items first when sorting by value per weight
    return value * 1000.0;
  }
}

public abstract class SSFRowBuilder {
  public static func Get(w: ref<WrappedInventoryItemData>, pane: ref<SSFPane>) -> ref<SSFRow> {
    if !IsDefined(w) {
      return null;
    }
    if !IsDefined(w.ssf_row) {
      w.ssf_row = SSFRowBuilder.Build(w, pane);
    }
    return w.ssf_row;
  }

  public static func Build(w: ref<WrappedInventoryItemData>, pane: ref<SSFPane>) -> ref<SSFRow> {
    let row: ref<SSFRow> = new SSFRow();
    let item: ref<UIInventoryItem> = w.Item;
    if !IsDefined(item) {
      return row;
    }
    row.name = UTF8StrLower(item.GetName());
    row.search = row.name;
    if IsDefined(pane) && pane.searchDescriptions {
      let desc: String = item.GetDescription();
      if StrLen(desc) > 0 {
        row.search = row.search + "\n" + UTF8StrLower(desc);
      }
    }
    row.typeOrder = item.GetItemTypeOrder();
    let q: gamedataQuality = item.GetQuality();
    row.tier = SSFQualityMap.Tier(q);
    row.plus = Max(SSFQualityMap.PlusLevel(q), Cast<Int32>(item.GetItemPlus() + 0.5));
    row.quality = SSFRow.QualityKey(row.tier, row.plus);
    row.value = SSFRow.Finite(SSFRowBuilder.Value(w, item, pane));
    row.weight = SSFRow.Finite(item.GetWeight());
    row.valuePerWeight = SSFRow.Finite(SSFRow.ValuePerWeight(row.value, row.weight));
    let stat: wref<UIInventoryItemStat> = item.GetPrimaryStat();
    if IsDefined(stat) {
      row.stat = SSFRow.Finite(stat.Value);
    }
    row.level = item.GetRequiredLevel();
    row.isNew = item.IsNew();
    row.uid = ItemID.GetCombinedHash(item.GetID());
    row.staticBits = SSFRowBuilder.TypeBit(item) | SSFQualityMap.TierBit(row.tier);
    if row.plus > 0 {
      row.staticBits = row.staticBits | SSFFacet.Plus();
    }
    if item.IsQuestItem() {
      row.staticBits = row.staticBits | SSFFacet.Quest();
    }
    if item.IsIconic() {
      row.staticBits = row.staticBits | SSFFacet.Iconic();
    }
    if item.IsSellable() {
      row.staticBits = row.staticBits | SSFFacet.Sellable();
    }
    return row;
  }

  // Vendor stock shows the buy price; every other list the sell price.
  public static func Value(w: ref<WrappedInventoryItemData>, item: ref<UIInventoryItem>, pane: ref<SSFPane>) -> Float {
    let vendorRow: ref<VendorUIInventoryItemData> = w as VendorUIInventoryItemData;
    if IsDefined(vendorRow) && vendorRow.IsVendorItem && vendorRow.ItemPrice > 0.0 {
      return vendorRow.ItemPrice;
    }
    if IsDefined(pane) && Equals(pane.id, SSFPaneId.VendorStock) {
      return item.GetBuyPrice();
    }
    return item.GetSellPrice();
  }

  public static func TypeBit(item: ref<UIInventoryItem>) -> Int32 {
    if item.IsWeapon() && !item.IsCyberwareWeapon() {
      switch item.GetWeaponEvolution() {
        case gamedataWeaponEvolution.Power:
          return SSFFacet.Power();
        case gamedataWeaponEvolution.Tech:
          return SSFFacet.Tech();
        case gamedataWeaponEvolution.Smart:
          return SSFFacet.Smart();
        case gamedataWeaponEvolution.Blade:
        case gamedataWeaponEvolution.Throwable:
          return SSFFacet.Blade();
        case gamedataWeaponEvolution.Blunt:
          return SSFFacet.Blunt();
        default:
          return SSFFacet.OtherType();
      }
    }
    if item.IsClothing() {
      return SSFFacet.Clothing();
    }
    if item.IsProgram() {
      return SSFFacet.Programs();
    }
    if item.IsPart() {
      return SSFFacet.Mods();
    }
    if item.IsAnyCyberware() || item.IsCyberwareWeapon() {
      return SSFFacet.Cyberware();
    }
    let cat: ItemFilterCategory = item.GetFilterCategory();
    if item.IsHealingItem() || Equals(cat, ItemFilterCategory.Consumables) || Equals(cat, ItemFilterCategory.Grenades) {
      return SSFFacet.Consumables();
    }
    return SSFFacet.OtherType();
  }
}
