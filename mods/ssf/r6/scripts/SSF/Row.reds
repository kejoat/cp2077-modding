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
  // Messages: time of the last message (game time in seconds).
  public let time: Float;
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
  // The text a tile and tooltip show next to the name, lower case, read once
  // per row: the localized item type ("Sniper Rifle", clothing slot,
  // "Cyberware", ...) and, for weapons, the evolution ("Power", "Tech", ...).
  // Searched by default together with the name (issue #15).
  public static func TypeText(record: wref<Item_Record>) -> String {
    if !IsDefined(record) {
      return "";
    }
    let out: String = "";
    let itemType: wref<ItemType_Record> = record.ItemType();
    if IsDefined(itemType) {
      out = GetLocalizedText(LocKeyToString(itemType.LocalizedType()));
    }
    // 0.4.4 (owner report: "smart" did not find the Ashura): the class name
    // comes from Gameplay-RPG-Gameplay-<Class>WeaponName ("Smart");
    // the UI helper for the class returns its description text. The
    // tooltip's combined label (UI-WeaponItemType-<type>_<Class>, "Smart
    // Sniper Rifle") is added when the game has one.
    let weapon: wref<WeaponItem_Record> = record as WeaponItem_Record;
    if IsDefined(weapon) && IsDefined(weapon.Evolution()) {
      let evoName: String = EnumValueToString("gamedataWeaponEvolution", Cast<Int64>(EnumInt(weapon.Evolution().Type())));
      if StrLen(evoName) > 0 && NotEquals(evoName, "Invalid") {
        let evo: String = SSFRowBuilder.LocOrEmpty("Gameplay-RPG-Gameplay-" + evoName + "WeaponName");
        if StrLen(evo) > 0 {
          out = evo + " " + out;
        }
        if IsDefined(itemType) {
          let typeName: String = EnumValueToString("gamedataItemType", Cast<Int64>(EnumInt(itemType.Type())));
          let combined: String = SSFRowBuilder.LocOrEmpty("UI-WeaponItemType-" + typeName + "_" + evoName);
          if StrLen(combined) > 0 {
            out = out + " " + combined;
          }
        }
      }
    }
    // 0.4.6 (issue #41): the tooltip's type line, which can differ from the
    // record's type label ("Consumable" for food and drinks)
    let line: String = SSFRowBuilder.TooltipType(record);
    if StrLen(line) > 0 {
      out = out + " " + line;
    }
    return UTF8StrLower(out);
  }

  // The tooltip header's type line (ItemTooltipHeaderController.NEW_Update:
  // UIItemsHelper.GetItemTypeKey, plus the melee cyberware's second type);
  // "" when the game has no text for it.
  public static func TooltipType(record: wref<Item_Record>) -> String {
    if !IsDefined(record) || !IsDefined(record.ItemType()) {
      return "";
    }
    let itemType: gamedataItemType = record.ItemType().Type();
    let area: gamedataEquipmentArea = gamedataEquipmentArea.Invalid;
    if IsDefined(record.EquipArea()) {
      area = record.EquipArea().Type();
    }
    let evolution: gamedataWeaponEvolution = gamedataWeaponEvolution.Invalid;
    let weapon: wref<WeaponItem_Record> = record as WeaponItem_Record;
    if IsDefined(weapon) && IsDefined(weapon.Evolution()) {
      evolution = weapon.Evolution().Type();
    }
    let key: String = UIItemsHelper.GetItemTypeKey(area, record.GetID(), itemType, evolution);
    if StrLen(key) == 0 || Equals(key, "MISSING KEY") {
      return "";
    }
    let text: String = SSFRowBuilder.LocOrEmpty(key);
    if StrLen(text) == 0 {
      return "";
    }
    switch itemType {
      case gamedataItemType.Cyb_Launcher:
      case gamedataItemType.Cyb_MantisBlades:
      case gamedataItemType.Cyb_NanoWires:
        return text + " - " + GetLocalizedText(UIItemsHelper.GetMellewareSecondaryTypeText(itemType));
      case gamedataItemType.Cyb_StrongArms:
        return text + " - " + GetLocalizedText(UIItemsHelper.GetMellewareSecondaryTypeText(itemType)) + " - " + GetLocalizedText("LocKey#77968");
      case gamedataItemType.Wea_Fists:
        return text + " - " + GetLocalizedText("LocKey#77968");
      default:
        return text;
    }
    return text;
  }

  // "Search descriptions too": the description, the weapon's gameplay text
  // and the tooltip's meta text (effects, mods incl. the iconic yellow text,
  // stats; SSFTooltipText, 0.4.6), lower-cased, bounded.
  public static func DescriptionText(description: String, record: wref<Item_Record>, data: wref<gameItemData>) -> String {
    let text: String = SSFTextRows.WithGameplay(description, SSFTextRows.Gameplay(record));
    let meta: String = SSFTooltipText.Of(record, data);
    if StrLen(meta) > 0 {
      text = StrLen(text) > 0 ? text + meta : StrAfterFirst(meta, "\n");
    }
    return UTF8StrLower(StrLeft(text, SSFTextRows.MaxDescription()));
  }

  // A localized string by its key, or "" when the game has none (it returns
  // the key itself or an empty string for unknown keys).
  public static func LocOrEmpty(key: String) -> String {
    let t: String = GetLocalizedText(key);
    if StrLen(t) == 0 || Equals(t, key) {
      return "";
    }
    return t;
  }

  public static func WithType(name: String, record: wref<Item_Record>) -> String {
    let t: String = SSFRowBuilder.TypeText(record);
    if StrLen(t) > 0 {
      return name + "\n" + t;
    }
    return name;
  }

  public static func Get(w: ref<WrappedInventoryItemData>, pane: ref<SSFPane>) -> ref<SSFRow> {
    if !IsDefined(w) {
      return null;
    }
    if !IsDefined(w.ssf_row) {
      w.ssf_row = SSFRowBuilder.Build(w, pane);
    }
    return w.ssf_row;
  }

  // Debug (0.4.8, issue #64): an item type without a vanilla type index and
  // without an SSF sibling, once per type and game run.
  public static func NoteTypeOrder(vanillaOrder: Int32, itemType: Int32) {
    if vanillaOrder > 0 && SSFTypeOrder.TypeIndex(vanillaOrder) == 0 && SSFTypeOrder.Sibling(itemType) == 0 {
      let svc: ref<SSFService> = SSFService.Get();
      if IsDefined(svc) && svc.IsDebug() && svc.FirstTypeNote(itemType) {
        SSFLog("type order: " + EnumValueToString("gamedataItemType", Cast<Int64>(itemType)) + " has no vanilla type index (order "
          + IntToString(vanillaOrder) + ")");
      }
    }
  }

  public static func Build(w: ref<WrappedInventoryItemData>, pane: ref<SSFPane>) -> ref<SSFRow> {
    let item: ref<UIInventoryItem> = w.Item;
    if !IsDefined(item) {
      // the inventory's item chooser and the wardrobe (0.4.0) fill only the
      // old InventoryItemData part of the wrapper
      return SSFRowBuilder.BuildFromData(w, pane);
    }
    let row: ref<SSFRow> = new SSFRow();
    row.name = UTF8StrLower(item.GetName());
    row.search = SSFRowBuilder.WithType(row.name, RPGManager.GetItemRecord(item.GetID()));
    if IsDefined(pane) && pane.searchDescriptions {
      let desc: String = SSFRowBuilder.DescriptionText(SSFTextRows.Loc(item.GetDescription()), item.GetItemRecord(), item.GetItemData());
      if StrLen(desc) > 0 {
        row.search = row.search + "\n" + desc;
      }
    }
    // 0.4.8 (issue #64): every item type one block (SSFTypeOrder)
    row.typeOrder = SSFTypeOrder.Of(item.GetItemTypeOrder(), EnumInt(item.GetItemType()));
    SSFRowBuilder.NoteTypeOrder(item.GetItemTypeOrder(), EnumInt(item.GetItemType()));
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

  // Rows of the lists that only carry InventoryItemData (0.4.0): the same
  // keys and static bits as above, read from the item data, its game item
  // data and the sort data vanilla builds for the item chooser.
  public static func BuildFromData(w: ref<WrappedInventoryItemData>, pane: ref<SSFPane>) -> ref<SSFRow> {
    let row: ref<SSFRow> = new SSFRow();
    if InventoryItemData.IsEmpty(w.ItemData) {
      return row;
    }
    let id: ItemID = InventoryItemData.GetID(w.ItemData);
    let gid: ref<gameItemData> = InventoryItemData.GetGameItemData(w.ItemData);
    // InventoryItemData keeps the name and description as loc keys
    // ("LocKey#123", LocKeyToString in InventoryDataManagerV2), not as text.
    row.name = UTF8StrLower(SSFTextRows.Loc(InventoryItemData.GetName(w.ItemData)));
    row.search = SSFRowBuilder.WithType(row.name, RPGManager.GetItemRecord(id));
    if IsDefined(pane) && pane.searchDescriptions {
      let desc: String = SSFRowBuilder.DescriptionText(SSFTextRows.Loc(InventoryItemData.GetDescription(w.ItemData)),
        RPGManager.GetItemRecord(id), gid);
      if StrLen(desc) > 0 {
        row.search = row.search + "\n" + desc;
      }
    }
    let vanillaOrder: Int32 = ItemCompareBuilder.GetItemTypeOrder(w.ItemData);
    let itemType: Int32 = EnumInt(InventoryItemData.GetItemType(w.ItemData));
    row.typeOrder = SSFTypeOrder.Of(vanillaOrder, itemType);
    SSFRowBuilder.NoteTypeOrder(vanillaOrder, itemType);
    let q: gamedataQuality = UIItemsHelper.QualityNameToEnum(InventoryItemData.GetQuality(w.ItemData));
    let plusStat: Float = 0.0;
    if IsDefined(gid) {
      q = RPGManager.GetItemDataQuality(gid);
      plusStat = RPGManager.GetItemPlus(gid);
      row.weight = SSFRow.Finite(RPGManager.GetItemWeight(gid));
    }
    row.tier = SSFQualityMap.Tier(q);
    row.plus = Max(SSFQualityMap.PlusLevel(q), Cast<Int32>(plusStat + 0.5));
    row.quality = SSFRow.QualityKey(row.tier, row.plus);
    row.value = SSFRow.Finite(InventoryItemData.GetPrice(w.ItemData));
    row.valuePerWeight = SSFRow.Finite(SSFRow.ValuePerWeight(row.value, row.weight));
    let isWeapon: Bool = InventoryItemData.IsWeapon(w.ItemData);
    row.stat = SSFRow.Finite(isWeapon ? InventoryItemData.GetDPSF(w.ItemData) : InventoryItemData.GetArmorF(w.ItemData));
    row.level = InventoryItemData.GetRequiredLevel(w.ItemData);
    row.isNew = w.IsNew || InventoryItemData.IsNew(w.ItemData);
    row.uid = ItemID.GetCombinedHash(id);
    row.staticBits = SSFRowBuilder.TypeBitFromData(w.ItemData, id, isWeapon) | SSFQualityMap.TierBit(row.tier);
    if row.plus > 0 {
      row.staticBits = row.staticBits | SSFFacet.Plus();
    }
    let quest: Bool = IsDefined(gid) && (gid.HasTag(n"Quest") || gid.HasTag(n"UnequipBlocked"));
    if quest {
      row.staticBits = row.staticBits | SSFFacet.Quest();
    }
    if IsDefined(gid) && RPGManager.IsItemIconic(gid) {
      row.staticBits = row.staticBits | SSFFacet.Iconic();
    }
    if !quest && NotEquals(InventoryItemData.GetItemType(w.ItemData), gamedataItemType.Gen_CraftingMaterial) {
      row.staticBits = row.staticBits | SSFFacet.Sellable();
    }
    return row;
  }

  public static func TypeBitFromData(data: InventoryItemData, id: ItemID, isWeapon: Bool) -> Int32 {
    let category: gamedataItemCategory = RPGManager.GetItemCategory(id);
    if isWeapon && NotEquals(category, gamedataItemCategory.Cyberware) {
      switch RPGManager.GetWeaponEvolution(id) {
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
    if InventoryItemData.IsGarment(data) || Equals(category, gamedataItemCategory.Clothing) {
      return SSFFacet.Clothing();
    }
    if Equals(InventoryItemData.GetItemType(data), gamedataItemType.Prt_Program) {
      return SSFFacet.Programs();
    }
    if InventoryItemData.IsPart(data) || Equals(category, gamedataItemCategory.Part) {
      return SSFFacet.Mods();
    }
    if Equals(category, gamedataItemCategory.Cyberware) {
      return SSFFacet.Cyberware();
    }
    if Equals(category, gamedataItemCategory.Consumable) || Equals(category, gamedataItemCategory.Gadget) {
      return SSFFacet.Consumables();
    }
    return SSFFacet.OtherType();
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
