// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// The query model (DESIGN.md §2): search tokens, facet mask, sort key and
// direction. Pure logic over SSFRow; tests/ssf_ref.py mirrors it 1:1.
//
// Search syntax (case-insensitive, the text is lower-cased with Codeware's
// UTF8StrLower first):
//   word        every word must occur in the name (AND)
//   -word       the word must not occur
//   "a phrase"  quotes keep spaces; -"a phrase" excludes the phrase
// The tokenizer walks bytes; the separators (space, quote, dash) are ASCII, so
// multi-byte UTF-8 characters pass through unchanged.

module SortSearchFilter

public class SSFQuery {
  public let text: String;
  public let includes: array<String>;
  public let excludes: array<String>;
  public let facets: Int32;
  // 0 = no SSF sort (vanilla sorts), else an SSF sort id (SSFSortIds).
  public let sortId: Int32;

  // The box takes 64 characters; anything longer is cut (bounds the tokenizer).
  public static func MaxText() -> Int32 = 128;

  public func SetText(raw: String) -> Bool {
    let lowered: String = UTF8StrLower(raw);
    if StrLen(lowered) > SSFQuery.MaxText() {
      lowered = StrLeft(lowered, SSFQuery.MaxText());
    }
    if Equals(lowered, this.text) {
      return false;
    }
    this.text = lowered;
    ArrayClear(this.includes);
    ArrayClear(this.excludes);
    SSFQuery.Tokenize(lowered, this.includes, this.excludes);
    return true;
  }

  public func HasSearch() -> Bool {
    return ArraySize(this.includes) + ArraySize(this.excludes) > 0;
  }

  public func IsFiltering() -> Bool {
    return this.HasSearch() || this.facets != 0;
  }

  public func IsSorting() -> Bool {
    return SSFSortIds.IsSsf(this.sortId);
  }

  public func SetSortId(id: Int32) {
    this.sortId = SSFSortIds.IsSsf(id) ? id : 0;
  }

  // A digit or a decimal point: after a "-" it makes a signed number.
  public static func IsNumberStart(c: String) -> Bool {
    return StrLen(c) == 1 && StrContains("0123456789.", c);
  }

  // Every pass of every loop moves i forward; `steps` is a hard bound on top
  // of that (loop audit, issue #20), so a mistake here cannot hang the game.
  public static func Tokenize(s: String, out inc: array<String>, out exc: array<String>) {
    let n: Int32 = StrLen(s);
    let i: Int32 = 0;
    let steps: Int32 = 0;
    while i < n && steps <= n {
      steps += 1;
      let c: String = StrMid(s, i, 1);
      if Equals(c, " ") || Equals(c, "\t") {
        i += 1;
      } else {
        let negate: Bool = false;
        if Equals(c, "-") && i + 1 < n {
          let next: String = StrMid(s, i + 1, 1);
          // 0.4.6 (issue #41): "-50%" is a number with its sign (tooltip
          // values), not "exclude 50%"
          if NotEquals(next, " ") && NotEquals(next, "\t") && !SSFQuery.IsNumberStart(next) {
            negate = true;
            i += 1;
            c = next;
          }
        }
        let token: String = "";
        if Equals(c, "\"") {
          i += 1;
          let start: Int32 = i;
          while i < n && NotEquals(StrMid(s, i, 1), "\"") {
            i += 1;
          }
          token = StrMid(s, start, i - start);
          // skip the closing quote (if any)
          i += 1;
        } else {
          let start2: Int32 = i;
          while i < n && NotEquals(StrMid(s, i, 1), " ") && NotEquals(StrMid(s, i, 1), "\t") {
            i += 1;
          }
          token = StrMid(s, start2, i - start2);
        }
        // a lone "-" or empty quotes add nothing
        if StrLen(token) > 0 && !(Equals(token, "-") && !negate) {
          if negate {
            ArrayPush(exc, token);
          } else {
            ArrayPush(inc, token);
          }
        }
      }
    }
  }

  // Search part only (facets are checked by the pane, which knows the
  // volatile bits).
  public func MatchText(haystack: String) -> Bool {
    for t in this.includes {
      if !StrContains(haystack, t) {
        return false;
      }
    }
    for x in this.excludes {
      if StrContains(haystack, x) {
        return false;
      }
    }
    return true;
  }

  public func Less(a: ref<SSFRow>, b: ref<SSFRow>) -> Bool {
    return SSFCompare.Less(a, b, SSFSortIds.Key(this.sortId), SSFSortIds.IsDesc(this.sortId));
  }
}

// Sort identifiers in the vanilla dropdown: 100 + key * 2 (+1 = descending).
// The values are cast with IntEnum<ItemSortMode> and never stored in the
// game's UIScriptableSystem (DESIGN.md §2).
public abstract class SSFSortIds {
  public static func Base() -> Int32 = 100;
  public static func KeyCount() -> Int32 = 11;

  public static func Make(key: Int32, desc: Bool) -> Int32 {
    return SSFSortIds.Base() + key * 2 + (desc ? 1 : 0);
  }

  public static func IsSsf(id: Int32) -> Bool {
    return id >= SSFSortIds.Base() && id < SSFSortIds.Base() + SSFSortIds.KeyCount() * 2;
  }

  public static func Key(id: Int32) -> Int32 {
    return (id - SSFSortIds.Base()) / 2;
  }

  public static func IsDesc(id: Int32) -> Bool {
    return (id - SSFSortIds.Base()) % 2 == 1;
  }

  // Vanilla modes that SSF replaces with its own entries (unless "Keep
  // vanilla sort entries" is on): Name, Quality, Weight, Price, Type, DPS.
  public static func IsReplacedVanilla(mode: Int32) -> Bool {
    return mode >= 2 && mode <= 12;
  }

  // The SSF entry that matches a vanilla mode, or 0. Vanilla QualityAsc
  // sorts best first (it calls the descending builder), so it maps to
  // Quality descending.
  public static func FromVanilla(mode: Int32) -> Int32 {
    switch mode {
      case 2: return SSFSortIds.Make(EnumInt(SSFSortKey.Name), false);
      case 3: return SSFSortIds.Make(EnumInt(SSFSortKey.Name), true);
      case 4: return SSFSortIds.Make(EnumInt(SSFSortKey.Quality), true);
      case 5: return SSFSortIds.Make(EnumInt(SSFSortKey.Quality), false);
      case 6: return SSFSortIds.Make(EnumInt(SSFSortKey.Weight), false);
      case 7: return SSFSortIds.Make(EnumInt(SSFSortKey.Weight), true);
      case 8: return SSFSortIds.Make(EnumInt(SSFSortKey.Value), false);
      case 9: return SSFSortIds.Make(EnumInt(SSFSortKey.Value), true);
      case 10: return SSFSortIds.Make(EnumInt(SSFSortKey.Type), false);
      case 11: return SSFSortIds.Make(EnumInt(SSFSortKey.Stat), false);
      case 12: return SSFSortIds.Make(EnumInt(SSFSortKey.Stat), true);
      default: return 0;
    }
    return 0;
  }

  // Order of the SSF entries in the dropdown. The arrow follows vanilla:
  // "down" for the natural order (A-Z, biggest first).
  public static func Ordered() -> array<Int32> {
    let out: array<Int32>;
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Name), false));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Name), true));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Stat), true));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Stat), false));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Quality), true));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Quality), false));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Value), true));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Value), false));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.ValuePerWeight), true));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.ValuePerWeight), false));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Weight), true));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Weight), false));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Type), false));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Type), true));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Newest), true));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Newest), false));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Level), true));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Level), false));
    return out;
  }

  // Name and type read A-Z with the "down" arrow; numbers biggest first.
  public static func ArrowDown(id: Int32) -> Bool {
    let key: Int32 = SSFSortIds.Key(id);
    if key == EnumInt(SSFSortKey.Name) || key == EnumInt(SSFSortKey.Type) {
      return !SSFSortIds.IsDesc(id);
    }
    return SSFSortIds.IsDesc(id);
  }

  // Vanilla localization key where one exists (localized for free), else "".
  public static func LocKey(id: Int32) -> String {
    switch SSFSortIds.Key(id) {
      case 1: return "UI-Sorting-Quality";
      case 2: return "UI-Sorting-Price";
      case 4: return "UI-Sorting-Weight";
      case 5: return "UI-Sorting-Name";
      case 6: return "UI-Sorting-ItemType";
      default: return "";
    }
    return "";
  }

  public static func EnglishLabel(id: Int32) -> String {
    switch SSFSortIds.Key(id) {
      case 0: return "DPS / Armor";
      case 1: return "Quality";
      case 2: return "Value";
      case 3: return "Value / weight";
      case 4: return "Weight";
      case 5: return "Name";
      case 6: return "Type";
      case 7: return "Newest";
      case 8: return "Required level";
      case 9: return "Capacity cost";
      case 10: return "Last message";
      default: return "";
    }
    return "";
  }

  // The cyberware chooser's own sort list (0.3.0): 0 = the game's order
  // (owned items, then the ripperdoc's stock), then name, quality, capacity
  // cost, armor and price, each both ways.
  public static func CyberwareOrdered() -> array<Int32> {
    let out: array<Int32>;
    ArrayPush(out, 0);
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Name), false));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Name), true));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Quality), true));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Quality), false));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Capacity), false));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Capacity), true));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Stat), true));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Stat), false));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Value), true));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Value), false));
    return out;
  }

  // Labels in the cyberware sort list (long) and on its button (short).
  public static func CyberwareLabel(id: Int32, compact: Bool) -> String {
    if !SSFSortIds.IsSsf(id) {
      return "Default order";
    }
    let label: String;
    switch SSFSortIds.Key(id) {
      case 0: label = "Armor"; break;
      case 2: label = "Price"; break;
      case 9: label = "Capacity"; break;
      default: label = SSFSortIds.EnglishLabel(id);
    }
    let desc: Bool = SSFSortIds.IsDesc(id);
    if SSFSortIds.Key(id) == EnumInt(SSFSortKey.Name) {
      return label + (desc ? " (Z-A)" : " (A-Z)");
    }
    if compact {
      return label + (desc ? " (high)" : " (low)");
    }
    return label + (desc ? " (highest first)" : " (lowest first)");
  }

  // The wardrobe's vanilla sort list (0.4.0): vanilla ignores the chosen
  // mode there (always appearance names); SSF sorts by it. Default keeps the
  // game's order; New items = newest first; the rest as in the backpack.
  public static func FromWardrobe(mode: Int32) -> Int32 {
    if mode == 1 {
      return SSFSortIds.Make(EnumInt(SSFSortKey.Newest), true);
    }
    return SSFSortIds.FromVanilla(mode);
  }

  // The messages' own sort list (0.4.0): 0 = the game's order (quest, unread,
  // newest), then last message both ways and contact name both ways.
  public static func MessagesOrdered() -> array<Int32> {
    let out: array<Int32>;
    ArrayPush(out, 0);
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Time), true));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Time), false));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Name), false));
    ArrayPush(out, SSFSortIds.Make(EnumInt(SSFSortKey.Name), true));
    return out;
  }

  public static func MessagesLabel(id: Int32, compact: Bool) -> String {
    if !SSFSortIds.IsSsf(id) {
      return "Default order";
    }
    let desc: Bool = SSFSortIds.IsDesc(id);
    if SSFSortIds.Key(id) == EnumInt(SSFSortKey.Time) {
      if compact {
        return desc ? "Newest" : "Oldest";
      }
      return desc ? "Newest first" : "Oldest first";
    }
    if SSFSortIds.Key(id) == EnumInt(SSFSortKey.Name) {
      return desc ? "Contact (Z-A)" : "Contact (A-Z)";
    }
    return SSFSortIds.EnglishLabel(id);
  }

  // SSF's own sort list of a pane (panes without a vanilla sort button).
  public static func PaneOrdered(pane: SSFPaneId) -> array<Int32> {
    if SSFPanes.IsMessages(pane) {
      return SSFSortIds.MessagesOrdered();
    }
    return SSFSortIds.CyberwareOrdered();
  }

  public static func PaneLabel(pane: SSFPaneId, id: Int32, compact: Bool) -> String {
    if SSFPanes.IsMessages(pane) {
      return SSFSortIds.MessagesLabel(id, compact);
    }
    return SSFSortIds.CyberwareLabel(id, compact);
  }

  public static func Label(id: Int32, marked: Bool) -> String {
    let key: String = SSFSortIds.LocKey(id);
    let text: String = "";
    if StrLen(key) > 0 {
      text = GetLocalizedText(key);
    }
    if StrLen(text) == 0 || Equals(text, key) {
      text = SSFSortIds.EnglishLabel(id);
    }
    if marked {
      text = text + " *";
    }
    return text;
  }
}

// Comparator with fixed tie-breakers so the order is total and stable no
// matter how the native sort works (risk R3): primary key (direction
// applies), then name A-Z, then quality best first, then the item's hash.
public abstract class SSFCompare {
  public static func CmpF(a: Float, b: Float) -> Int32 {
    if a < b {
      return -1;
    }
    if a > b {
      return 1;
    }
    return 0;
  }

  public static func CmpI(a: Int32, b: Int32) -> Int32 {
    if a < b {
      return -1;
    }
    if a > b {
      return 1;
    }
    return 0;
  }

  public static func CmpS(a: String, b: String) -> Int32 {
    let c: Int32 = StrCmp(a, b);
    if c < 0 {
      return -1;
    }
    if c > 0 {
      return 1;
    }
    return 0;
  }

  public static func CmpB(a: Bool, b: Bool) -> Int32 {
    if Equals(a, b) {
      return 0;
    }
    return a ? 1 : -1;
  }

  public static func Primary(a: ref<SSFRow>, b: ref<SSFRow>, key: Int32) -> Int32 {
    switch key {
      case 0: return SSFCompare.CmpF(a.stat, b.stat);
      case 1: return SSFCompare.CmpI(a.quality, b.quality);
      case 2: return SSFCompare.CmpF(a.value, b.value);
      case 3: return SSFCompare.CmpF(a.valuePerWeight, b.valuePerWeight);
      case 4: return SSFCompare.CmpF(a.weight, b.weight);
      case 5: return SSFCompare.CmpS(a.name, b.name);
      case 6: return SSFCompare.CmpI(a.typeOrder, b.typeOrder);
      case 7: return SSFCompare.CmpB(a.isNew, b.isNew);
      case 8: return SSFCompare.CmpI(a.level, b.level);
      case 9: return SSFCompare.CmpF(a.capacity, b.capacity);
      case 10: return SSFCompare.CmpF(a.time, b.time);
      default: return 0;
    }
    return 0;
  }

  public static func Less(a: ref<SSFRow>, b: ref<SSFRow>, key: Int32, desc: Bool) -> Bool {
    let c: Int32 = SSFCompare.Primary(a, b, key);
    if desc {
      c = -c;
    }
    if c != 0 {
      return c < 0;
    }
    c = SSFCompare.CmpS(a.name, b.name);
    if c != 0 {
      return c < 0;
    }
    c = SSFCompare.CmpI(b.quality, a.quality);
    if c != 0 {
      return c < 0;
    }
    return a.uid < b.uid;
  }
}
