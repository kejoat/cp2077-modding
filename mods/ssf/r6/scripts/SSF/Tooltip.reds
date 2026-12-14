// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// The tooltip's meta text as search text (0.4.6, issues #41 and #45): with
// "Search descriptions too" the item search also covers what the item
// tooltip shows besides the name and the description, localized and
// formatted the way the tooltip formats it:
//
// - effect lines: the UI data of the item's OnEquip / OnAttach logic
//   packages (UIInventoryItemModsManager.FetchModsDataPackages; consumable
//   effects such as "-50% accuracy" or "30 sec Duration", cyberware and mod
//   effects), each a loc key with {float_0} / {int_0} / {name_0} / {stat_0}
//   placeholders that the tooltip fills from
//   UILocalizationDataPackage.FromLogicUIDataPackage (here: the same package,
//   filled in script the way InvalidateTextParams builds the ink params);
// - installed mods, including the iconic weapons' dedicated mod (the yellow
//   text): the parts of the item (gameItemData.GetItemParts), each with its
//   own packages (UIInventoryItemModsManager.FillSpecialAbilities);
// - stat lines: the item type's UIStatsMap secondary stats with the item's
//   values, formatted like ItemTooltipStatController.SetData (name, sign,
//   decimals, %, seconds, damage range).
//
// The type line (UIItemsHelper.GetItemTypeKey, "Consumable") is part of the
// default type text (SSFRowBuilder.TypeText).
//
// Cost: built once per item instance (ItemID) or record (crafting recipes)
// and kept in SSFService's cache until the menu closes; the row caches keep
// the lower-cased result, so typing never rebuilds it. Stat properties and
// stat maps are cached per stat / item type for the game run. Only reads
// game data. Every loop is bounded.

module SortSearchFilter

public class SSFTipEntry {
  public let text: String;
  public let stamp: Int32;
}

public abstract class SSFTooltipText {
  public static func MaxPackages() -> Int32 = 32;
  public static func MaxParts() -> Int32 = 16;
  public static func MaxStats() -> Int32 = 40;
  public static func MaxPlaceholders() -> Int32 = 16;

  // Effect lines, mod lines and stat lines of an item, one per line,
  // localized, not lower-cased. data may be null (crafting recipes without
  // an item): then the record's packages without the item's values.
  public static func Of(record: wref<Item_Record>, data: wref<gameItemData>) -> String {
    if !IsDefined(record) {
      return "";
    }
    let svc: ref<SSFService> = SSFService.Get();
    let key: Uint64 = IsDefined(data) ? ItemID.GetCombinedHash(data.GetID()) : TDBID.ToNumber(record.GetID());
    let stamp: Int32 = SSFTooltipText.Stamp(data);
    if IsDefined(svc) {
      let cached: ref<SSFTipEntry> = svc.GetTip(key);
      if IsDefined(cached) && cached.stamp == stamp {
        return cached.text;
      }
    }
    let text: String = SSFTooltipText.Build(record, data);
    if IsDefined(svc) {
      let entry: ref<SSFTipEntry> = new SSFTipEntry();
      entry.text = text;
      entry.stamp = stamp;
      svc.PutTip(key, entry);
    }
    return text;
  }

  // Changes when the item's quality or its installed parts change (an
  // upgrade or a mod while the menu is open).
  public static func Stamp(data: wref<gameItemData>) -> Int32 {
    if !IsDefined(data) {
      return 0;
    }
    let parts: array<InnerItemData>;
    data.GetItemParts(parts);
    let quality: Int32 = Cast<Int32>(data.GetStatValueByType(gamedataStatType.Quality) + 0.5);
    let plus: Int32 = Cast<Int32>(data.GetStatValueByType(gamedataStatType.IsItemPlus) + 0.5);
    return quality * 1000 + plus * 100 + Min(ArraySize(parts), 99);
  }

  public static func Build(record: wref<Item_Record>, data: wref<gameItemData>) -> String {
    let out: String = SSFTooltipText.Packages(record, data);
    out = out + SSFTooltipText.Parts(data);
    out = out + SSFTooltipText.Stats(record, data);
    return out;
  }

  // The item's own effect lines (FetchModsDataPackages: OnEquip, then
  // OnAttach, only packages with a description).
  public static func Packages(record: wref<Item_Record>, data: wref<gameItemData>) -> String {
    let packages: array<wref<GameplayLogicPackage_Record>>;
    record.OnEquip(packages);
    let out: String = SSFTooltipText.PackageLines(packages, data);
    ArrayClear(packages);
    record.OnAttach(packages);
    return out + SSFTooltipText.PackageLines(packages, data);
  }

  private static func PackageLines(packages: array<wref<GameplayLogicPackage_Record>>, data: wref<gameItemData>) -> String {
    let out: String = "";
    let n: Int32 = Min(ArraySize(packages), SSFTooltipText.MaxPackages());
    let i: Int32 = 0;
    while i < n {
      let package: wref<GameplayLogicPackage_Record> = packages[i];
      if IsDefined(package) {
        let ui: wref<GameplayLogicPackageUIData_Record> = package.UIData();
        if IsDefined(ui) && StrLen(ui.LocalizedDescription()) > 0 {
          let values: ref<UILocalizationDataPackage>;
          if IsDefined(data) {
            values = UILocalizationDataPackage.FromLogicUIDataPackage(ui, data);
          } else {
            values = UILocalizationDataPackage.FromLogicUIDataPackage(ui);
          }
          let line: String = SSFTooltipText.Format(SSFTextRows.Loc(ui.LocalizedDescription()), values);
          if StrLen(line) > 0 {
            out = out + "\n" + line;
          }
        }
      }
      i += 1;
    }
    return out;
  }

  // Installed mods (also the iconic weapons' dedicated mod, the tooltip's
  // yellow text): each part's OnAttach and OnEquip packages, filled with the
  // part's own values (FillSpecialAbilities).
  public static func Parts(data: wref<gameItemData>) -> String {
    if !IsDefined(data) {
      return "";
    }
    let parts: array<InnerItemData>;
    data.GetItemParts(parts);
    let out: String = "";
    let n: Int32 = Min(ArraySize(parts), SSFTooltipText.MaxParts());
    let i: Int32 = 0;
    while i < n {
      let part: InnerItemData = parts[i];
      let partRecord: wref<Item_Record> = InnerItemData.GetStaticData(part);
      if IsDefined(partRecord) && !partRecord.TagsContains(n"DummyPart") {
        let packages: array<wref<GameplayLogicPackage_Record>>;
        partRecord.OnAttach(packages);
        out = out + SSFTooltipText.PartLines(packages, part);
        ArrayClear(packages);
        partRecord.OnEquip(packages);
        out = out + SSFTooltipText.PartLines(packages, part);
      }
      i += 1;
    }
    return out;
  }

  private static func PartLines(packages: array<wref<GameplayLogicPackage_Record>>, part: InnerItemData) -> String {
    let out: String = "";
    let n: Int32 = Min(ArraySize(packages), SSFTooltipText.MaxPackages());
    let i: Int32 = 0;
    while i < n {
      let package: wref<GameplayLogicPackage_Record> = packages[i];
      if IsDefined(package) {
        let ui: wref<GameplayLogicPackageUIData_Record> = package.UIData();
        if IsDefined(ui) && StrLen(ui.LocalizedDescription()) > 0 {
          let values: ref<UILocalizationDataPackage> = UILocalizationDataPackage.FromLogicUIDataPackage(ui, null, part);
          let line: String = SSFTooltipText.Format(SSFTextRows.Loc(ui.LocalizedDescription()), values);
          if StrLen(line) > 0 {
            out = out + "\n" + line;
          }
        }
      }
      i += 1;
    }
    return out;
  }

  // Fills the placeholders the way the ink text does with the package's
  // params (UILocalizationDataPackage.InvalidateTextParams): {float_N},
  // {int_N}, {name_N} (localized), {stat_N}; a format after a comma is
  // ignored, unknown placeholders are dropped. Bounded.
  public static func Format(template: String, values: ref<UILocalizationDataPackage>) -> String {
    if !StrContains(template, "{") {
      return template;
    }
    let out: String = "";
    let rest: String = template;
    let guard: Int32 = 0;
    while guard < SSFTooltipText.MaxPlaceholders() {
      guard += 1;
      if !StrContains(rest, "{") {
        break;
      }
      out = out + StrBeforeFirst(rest, "{");
      let after: String = StrAfterFirst(rest, "{");
      if !StrContains(after, "}") {
        out = out + "{";
        rest = after;
        break;
      }
      let inner: String = StrBeforeFirst(after, "}");
      rest = StrAfterFirst(after, "}");
      out = out + SSFTooltipText.Param(inner, values);
    }
    return out + rest;
  }

  public static func Param(inner: String, values: ref<UILocalizationDataPackage>) -> String {
    if !IsDefined(values) {
      return "";
    }
    let key: String = StrContains(inner, ",") ? StrBeforeFirst(inner, ",") : inner;
    let kind: String = SSFTipFormat.Kind(key);
    let index: Int32 = SSFTipFormat.Index(key);
    if index < 0 {
      return "";
    }
    if Equals(kind, "float") {
      let floats: array<Float> = values.floatValues;
      return index < ArraySize(floats) ? SSFTipFormat.Number(floats[index]) : "";
    }
    if Equals(kind, "int") {
      let ints: array<Int32> = values.intValues;
      return index < ArraySize(ints) ? IntToString(ints[index]) : "";
    }
    if Equals(kind, "name") {
      let names: array<CName> = values.nameValues;
      return index < ArraySize(names) ? GetLocalizedText(NameToString(names[index])) : "";
    }
    if Equals(kind, "stat") {
      let stats: array<Float> = values.statValues;
      if index < ArraySize(stats) {
        return SSFTipFormat.Number(stats[index]);
      }
      let statNames: array<CName> = values.statNames;
      if ArraySize(stats) == 0 && index < ArraySize(statNames) {
        return GetLocalizedText(NameToString(statNames[index]));
      }
    }
    return "";
  }

  // The tooltip's stat lines (ItemTooltipDetailsModule: the stats map's
  // secondary stats with the item's values; armor of clothing, grenades,
  // attribute requirements and modifier power are not in that list).
  public static func Stats(record: wref<Item_Record>, data: wref<gameItemData>) -> String {
    if !IsDefined(data) || !IsDefined(record.ItemType()) {
      return "";
    }
    let svc: ref<SSFService> = SSFService.Get();
    if !IsDefined(svc) {
      return "";
    }
    let itemType: gamedataItemType = record.ItemType().Type();
    if UIInventoryItemsManager.IsItemTypeGrenade(itemType) {
      return "";
    }
    let map: wref<UIStatsMap_Record> = svc.GetStatsMap(itemType);
    if !IsDefined(map) {
      return "";
    }
    let isClothing: Bool = UIInventoryItemsManager.IsItemTypeCloting(itemType);
    let stats: array<wref<Stat_Record>>;
    map.SecondaryStats(stats);
    let out: String = "";
    let n: Int32 = Min(ArraySize(stats), SSFTooltipText.MaxStats());
    let i: Int32 = 0;
    while i < n {
      let stat: wref<Stat_Record> = stats[i];
      if IsDefined(stat) {
        let statType: gamedataStatType = stat.StatType();
        let skip: Bool = (isClothing && Equals(statType, gamedataStatType.Armor))
          || Equals(statType, gamedataStatType.ModifierPower)
          || UIItemsHelper.IsAttributeAllocationStat(statType);
        if !skip {
          let value: Float = data.GetStatValueByType(statType);
          let roundValue: Bool = TweakDBInterface.GetBool(stat.GetID() + t".roundValue", false);
          if !SSFTipFormat.IsEmptyStat(value, roundValue) {
            let props: ref<UIItemStatProperties> = svc.GetStatProperties(statType);
            let line: String = SSFTooltipText.StatLine(statType, value, props);
            if StrLen(line) > 0 {
              out = out + "\n" + line;
            }
          }
        }
      }
      i += 1;
    }
    return out;
  }

  // ItemTooltipStatController.SetData(UIInventoryItemStat): name, then the
  // value text.
  public static func StatLine(statType: gamedataStatType, value: Float, props: ref<UIItemStatProperties>) -> String {
    if !IsDefined(props) {
      return "";
    }
    let text: String = SSFTipFormat.StatValue(value, props.MultiplyBy100InText(), props.FlipNegative(), props.RoundValue(),
      props.DisplayPlus(), props.DisplayPercent(), props.DecimalPlaces(), RPGManager.IsDamageStat(statType));
    if props.InMeters() {
      text = text + GetLocalizedText(NameToString(MeasurementUtils.GetUnitLocalizationKey(UILocalizationHelper.GetSystemBaseUnit())));
    }
    if props.InSeconds() || Equals(statType, gamedataStatType.MaxDuration) {
      text = text + " " + GetLocalizedText("UI-Quickhacks-Seconds");
    }
    let name: String = SSFTextRows.Loc(props.GetName());
    return StrLen(name) > 0 ? name + " " + text : text;
  }
}

// Number and stat value text, pure (tests mirror it).
public abstract class SSFTipFormat {
  // "float_12" -> "float"; "" when there is no "_".
  public static func Kind(key: String) -> String {
    return StrContains(key, "_") ? StrBeforeFirst(key, "_") : "";
  }

  // "float_12" -> 12; -1 when there is no number.
  public static func Index(key: String) -> Int32 {
    if !StrContains(key, "_") {
      return -1;
    }
    return StringToInt(StrAfterFirst(key, "_"), -1);
  }

  // A number as the ink params show it: at most two decimals, no trailing
  // zeros ("10", "2.5", "-50").
  public static func Number(v: Float) -> String {
    if v != v {
      return "0";
    }
    return NoTrailZeros(FloatToStringPrec(v, 2));
  }

  // InternalFetchStatByType's skipEmpty rule.
  public static func IsEmptyStat(value: Float, roundValue: Bool) -> Bool {
    if roundValue {
      return RoundF(AbsF(value)) <= 0;
    }
    return AbsF(value) <= 0.001;
  }

  // The value part of a stat line (ItemTooltipStatController.SetData).
  public static func StatValue(value: Float, by100: Bool, flipNegative: Bool, roundValue: Bool, plus: Bool, percent: Bool,
    decimals: Int32, isDamage: Bool) -> String {
    let current: Float = by100 ? value * 100.0 : value;
    if flipNegative {
      current = AbsF(current);
    }
    let shown: Float = plus ? AbsF(current) : current;
    let text: String = "";
    if AbsF(current) >= 0.001 {
      text = roundValue ? IntToString(RoundF(shown)) : NoTrailZeros(FloatToStringPrec(shown, decimals));
    }
    if isDamage {
      text = FloatToStringPrec(current * 0.9, 0) + "-" + FloatToStringPrec(current * 1.1, 0);
    }
    let out: String = "";
    if plus {
      out = current < 0.0 ? "-" : "+";
    }
    out = out + text;
    if percent {
      out = out + "%";
    }
    return out;
  }
}
