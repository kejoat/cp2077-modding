// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Shared constants: views, panes, sort keys and filter facets (DESIGN.md §2).
// Everything here is pure logic; tests/ssf_ref.py mirrors it 1:1.

module SortSearchFilter

// A screen with its own enable toggle in Mod Settings.
public enum SSFViewKind {
  Backpack = 0,
  Vendor = 1,
  Stash = 2,
  Crafting = 3,
  Quests = 4,
  Codex = 5,
  Shards = 6,
  Cyberware = 7,
  ItemChooser = 8,
  Wardrobe = 9,
  Messages = 10
  // 11 was the vehicle call list (0.4.3), removed in 0.4.6 (issue #24)
}

// One list with its own query. The item lists (0-4), the cyberware chooser
// (10, 0.3.0), the inventory's item chooser and the messages (11 and 13,
// 0.4.0) also have a remembered sort and filters; the text lists (5-9, phase
// 2-3) have a search only; the wardrobe (12) uses its vanilla sort list.
public enum SSFPaneId {
  Backpack = 0,
  VendorPlayer = 1,
  VendorStock = 2,
  StashPlayer = 3,
  StashStorage = 4,
  Crafting = 5,
  Upgrading = 6,
  Quests = 7,
  Codex = 8,
  Shards = 9,
  Cyberware = 10,
  ItemChooser = 11,
  Wardrobe = 12,
  Messages = 13
}

public enum SSFSortKey {
  Stat = 0,
  Quality = 1,
  Value = 2,
  ValuePerWeight = 3,
  Weight = 4,
  Name = 5,
  Type = 6,
  Newest = 7,
  Level = 8,
  Capacity = 9,
  Time = 10
}

public enum SSFConflictMode {
  StepAside = 0,
  RunAnyway = 1
}

public abstract class SSFPanes {
  // The item lists (0-4): backpack, vendor and stash panes.
  public static func Count() -> Int32 = 5;
  // Size of the remembered-state arrays: one slot per pane id (0-13). Only
  // the panes with HasMemory use theirs.
  public static func Slots() -> Int32 = 14;

  // Panes with a remembered sort and filters: the item lists, the cyberware
  // chooser, the inventory's item chooser and the messages.
  public static func HasMemory(pane: SSFPaneId) -> Bool {
    let i: Int32 = EnumInt(pane);
    return (i >= 0 && i < SSFPanes.Count()) || i == EnumInt(SSFPaneId.Cyberware)
      || i == EnumInt(SSFPaneId.ItemChooser) || i == EnumInt(SSFPaneId.Messages);
  }

  public static func IsCyberware(pane: SSFPaneId) -> Bool {
    return Equals(pane, SSFPaneId.Cyberware);
  }

  public static func IsMessages(pane: SSFPaneId) -> Bool {
    return Equals(pane, SSFPaneId.Messages);
  }

  // Lists without a vanilla sort button: SSF draws its own and opens its own
  // sort list (SSFSortIds.PaneOrdered).
  public static func HasOwnSort(pane: SSFPaneId) -> Bool {
    return Equals(pane, SSFPaneId.Cyberware) || Equals(pane, SSFPaneId.Messages);
  }

  // Journal quests, database, shards: the toolbar is the search box and the
  // count only (no sort button, no Filters button; 0.4.25, issue #108).
  public static func SearchOnly(pane: SSFPaneId) -> Bool {
    return Equals(pane, SSFPaneId.Quests) || Equals(pane, SSFPaneId.Codex) || Equals(pane, SSFPaneId.Shards);
  }

  // Codex and shards: lists of headers with collapsible entries.
  public static func IsNested(pane: SSFPaneId) -> Bool {
    return Equals(pane, SSFPaneId.Codex) || Equals(pane, SSFPaneId.Shards);
  }

  public static func Kind(pane: SSFPaneId) -> SSFViewKind {
    switch pane {
      case SSFPaneId.VendorPlayer:
      case SSFPaneId.VendorStock:
        return SSFViewKind.Vendor;
      case SSFPaneId.StashPlayer:
      case SSFPaneId.StashStorage:
        return SSFViewKind.Stash;
      case SSFPaneId.Crafting:
      case SSFPaneId.Upgrading:
        return SSFViewKind.Crafting;
      case SSFPaneId.Quests:
        return SSFViewKind.Quests;
      case SSFPaneId.Codex:
        return SSFViewKind.Codex;
      case SSFPaneId.Shards:
        return SSFViewKind.Shards;
      case SSFPaneId.Cyberware:
        return SSFViewKind.Cyberware;
      case SSFPaneId.ItemChooser:
        return SSFViewKind.ItemChooser;
      case SSFPaneId.Wardrobe:
        return SSFViewKind.Wardrobe;
      case SSFPaneId.Messages:
        return SSFViewKind.Messages;
      default:
        return SSFViewKind.Backpack;
    }
    return SSFViewKind.Backpack;
  }

  // Short key used in the remembered-state string.
  public static func Key(pane: SSFPaneId) -> String {
    switch pane {
      case SSFPaneId.VendorPlayer:
        return "vp";
      case SSFPaneId.VendorStock:
        return "vs";
      case SSFPaneId.StashPlayer:
        return "sp";
      case SSFPaneId.StashStorage:
        return "ss";
      case SSFPaneId.Cyberware:
        return "cw";
      case SSFPaneId.ItemChooser:
        return "ic";
      case SSFPaneId.Messages:
        return "ms";
      default:
        return "b";
    }
    return "b";
  }

  public static func FromKey(key: String) -> Int32 {
    if Equals(key, "b") {
      return 0;
    }
    if Equals(key, "vp") {
      return 1;
    }
    if Equals(key, "vs") {
      return 2;
    }
    if Equals(key, "sp") {
      return 3;
    }
    if Equals(key, "ss") {
      return 4;
    }
    if Equals(key, "cw") {
      return 10;
    }
    if Equals(key, "ic") {
      return 11;
    }
    if Equals(key, "ms") {
      return 13;
    }
    return -1;
  }

  public static func Label(pane: SSFPaneId) -> String {
    switch pane {
      case SSFPaneId.VendorPlayer:
        return "vendor (your items)";
      case SSFPaneId.VendorStock:
        return "vendor (stock)";
      case SSFPaneId.StashPlayer:
        return "stash (your items)";
      case SSFPaneId.StashStorage:
        return "stash (stored)";
      case SSFPaneId.Crafting:
        return "crafting";
      case SSFPaneId.Upgrading:
        return "upgrades";
      case SSFPaneId.Quests:
        return "journal quests";
      case SSFPaneId.Codex:
        return "database";
      case SSFPaneId.Shards:
        return "shards";
      case SSFPaneId.Cyberware:
        return "cyberware";
      case SSFPaneId.ItemChooser:
        return "item chooser";
      case SSFPaneId.Wardrobe:
        return "wardrobe";
      case SSFPaneId.Messages:
        return "messages";
      default:
        return "backpack";
    }
    return "backpack";
  }
}

// Filter facets: one bit each. Groups combine with AND, values inside a group
// with OR (DESIGN.md §3.2). No shift operator in redscript, so the masks are
// written out.
public abstract class SSFFacet {
  // Type group (bits 0-10)
  public static func Power() -> Int32 = 1;
  public static func Tech() -> Int32 = 2;
  public static func Smart() -> Int32 = 4;
  public static func Blade() -> Int32 = 8;
  public static func Blunt() -> Int32 = 16;
  public static func Clothing() -> Int32 = 32;
  public static func Cyberware() -> Int32 = 64;
  public static func Mods() -> Int32 = 128;
  public static func Consumables() -> Int32 = 256;
  public static func Programs() -> Int32 = 512;
  public static func OtherType() -> Int32 = 1024;
  // Quality group (bits 11-15)
  public static func Common() -> Int32 = 2048;
  public static func Uncommon() -> Int32 = 4096;
  public static func Rare() -> Int32 = 8192;
  public static func Epic() -> Int32 = 16384;
  public static func Legendary() -> Int32 = 32768;
  // Plus group (bit 16): + or ++ items
  public static func Plus() -> Int32 = 65536;
  // State group (bits 17-23)
  public static func Equipped() -> Int32 = 131072;
  public static func Quest() -> Int32 = 262144;
  public static func Favourite() -> Int32 = 524288;
  public static func Sellable() -> Int32 = 1048576;
  public static func Iconic() -> Int32 = 2097152;
  public static func New() -> Int32 = 4194304;
  public static func Affordable() -> Int32 = 8388608;
  // Cyberware chooser (0.3.0). Upgradable joins the state group; Can equip
  // and the chooser's Affordable are groups of their own (AND); Owned and
  // For sale form the source group (OR).
  public static func Upgradable() -> Int32 = 16777216;
  public static func CanEquip() -> Int32 = 33554432;
  public static func Owned() -> Int32 = 67108864;
  public static func ForSale() -> Int32 = 134217728;
  public static func CwAffordable() -> Int32 = 268435456;

  public static func TypeMask() -> Int32 = 2047;
  public static func QualityMask() -> Int32 = 63488;
  public static func PlusMask() -> Int32 = 65536;
  public static func StateMask() -> Int32 = 33423360;
  public static func EquipMask() -> Int32 = 33554432;
  public static func SourceMask() -> Int32 = 201326592;
  public static func AffordMask() -> Int32 = 268435456;
  // Bits that can change while a menu is open; read live, never cached.
  public static func VolatileMask() -> Int32 = 13238272;
  public static func AllMask() -> Int32 = 536870911;

  public static func Count() -> Int32 = 29;

  // 0 outside 0..30 (keeps the loop short and the result a valid Int32).
  public static func Bit(index: Int32) -> Int32 {
    if index < 0 || index > 30 {
      return 0;
    }
    let v: Int32 = 1;
    let i: Int32 = 0;
    while i < index {
      v = v * 2;
      i += 1;
    }
    return v;
  }

  public static func Label(index: Int32) -> String {
    switch index {
      case 0: return "Power";
      case 1: return "Tech";
      case 2: return "Smart";
      case 3: return "Blade";
      case 4: return "Blunt";
      case 5: return "Clothing";
      case 6: return "Cyberware";
      case 7: return "Mods";
      case 8: return "Consumables";
      case 9: return "Quickhacks";
      case 10: return "Other";
      case 11: return "Common";
      case 12: return "Uncommon";
      case 13: return "Rare";
      case 14: return "Epic";
      case 15: return "Legendary";
      case 16: return "+ / ++ only";
      case 17: return "Equipped";
      case 18: return "Quest";
      case 19: return "Favourite";
      case 20: return "Sellable";
      case 21: return "Iconic";
      case 22: return "New";
      case 23: return "Affordable";
      case 24: return "Upgradable";
      case 25: return "Can equip";
      case 26: return "Owned";
      case 27: return "For sale";
      case 28: return "Affordable";
      default: return "";
    }
    return "";
  }

  // Column in the flyout: 0 type, 1 quality (incl. plus), 2 state.
  public static func Column(index: Int32) -> Int32 {
    if index <= 10 {
      return 0;
    }
    if index <= 16 {
      return 1;
    }
    return 2;
  }

  // AND over groups, OR inside a group. An empty group does not filter.
  public static func Pass(active: Int32, bits: Int32) -> Bool {
    if active == 0 {
      return true;
    }
    if !SSFFacet.GroupPass(active, bits, SSFFacet.TypeMask()) {
      return false;
    }
    if !SSFFacet.GroupPass(active, bits, SSFFacet.QualityMask()) {
      return false;
    }
    if !SSFFacet.GroupPass(active, bits, SSFFacet.PlusMask()) {
      return false;
    }
    if !SSFFacet.GroupPass(active, bits, SSFFacet.StateMask()) {
      return false;
    }
    if !SSFFacet.GroupPass(active, bits, SSFFacet.EquipMask()) {
      return false;
    }
    if !SSFFacet.GroupPass(active, bits, SSFFacet.SourceMask()) {
      return false;
    }
    return SSFFacet.GroupPass(active, bits, SSFFacet.AffordMask());
  }

  public static func GroupPass(active: Int32, bits: Int32, group: Int32) -> Bool {
    let wanted: Int32 = active & group;
    if wanted == 0 {
      return true;
    }
    return (bits & wanted) != 0;
  }

  public static func CountBits(mask: Int32) -> Int32 {
    let n: Int32 = 0;
    let i: Int32 = 0;
    while i < SSFFacet.Count() {
      if (mask & SSFFacet.Bit(i)) != 0 {
        n += 1;
      }
      i += 1;
    }
    return n;
  }
}

// Which facets the filters panel shows for a pane, in which column, and the
// column headers. Item lists and the inventory's item chooser: type, quality,
// state (Affordable only for the vendor stock). Cyberware chooser (0.3.0):
// quality, state, availability; the vendor-only entries (New, Owned, For
// sale, Affordable) only at a ripperdoc. Messages (0.4.0): Unread (bit 25,
// a group of its own) and Quest (bit 18), so the two narrow together. Pure;
// tests mirror it.
public abstract class SSFFacetLayout {
  public static func Entries(pane: SSFPaneId, vendor: Bool, out indices: array<Int32>, out columns: array<Int32>) {
    ArrayClear(indices);
    ArrayClear(columns);
    if SSFPanes.IsCyberware(pane) {
      let i: Int32 = 11;
      while i <= 16 {
        ArrayPush(indices, i);
        ArrayPush(columns, 0);
        i += 1;
      }
      SSFFacetLayout.Add(indices, columns, 21, 1);
      SSFFacetLayout.Add(indices, columns, 24, 1);
      if vendor {
        SSFFacetLayout.Add(indices, columns, 22, 1);
      }
      SSFFacetLayout.Add(indices, columns, 25, 2);
      if vendor {
        SSFFacetLayout.Add(indices, columns, 28, 2);
        SSFFacetLayout.Add(indices, columns, 26, 2);
        SSFFacetLayout.Add(indices, columns, 27, 2);
      }
      return;
    }
    if SSFPanes.IsMessages(pane) {
      SSFFacetLayout.Add(indices, columns, 25, 0);
      SSFFacetLayout.Add(indices, columns, 18, 0);
      return;
    }
    let showAffordable: Bool = Equals(pane, SSFPaneId.VendorStock);
    // The item chooser never lists equipped items (vanilla asks
    // GetPlayerInventoryDataRef with skipEquipped), so no Equipped there.
    let showEquipped: Bool = NotEquals(pane, SSFPaneId.ItemChooser);
    let k: Int32 = 0;
    while k < 24 {
      if (k != 23 || showAffordable) && (k != 17 || showEquipped) {
        ArrayPush(indices, k);
        ArrayPush(columns, SSFFacet.Column(k));
      }
      k += 1;
    }
  }

  private static func Add(out indices: array<Int32>, out columns: array<Int32>, index: Int32, column: Int32) {
    ArrayPush(indices, index);
    ArrayPush(columns, column);
  }

  public static func Header(pane: SSFPaneId, column: Int32) -> String {
    if SSFPanes.IsMessages(pane) {
      return column == 0 ? "MESSAGES" : "";
    }
    if SSFPanes.IsCyberware(pane) {
      switch column {
        case 0: return "QUALITY";
        case 1: return "STATE";
        default: return "AVAILABILITY";
      }
      return "";
    }
    switch column {
      case 0: return "TYPE";
      case 1: return "QUALITY";
      default: return "STATE";
    }
    return "";
  }

  // The label of a facet in this pane's panel (the messages reuse two bits
  // under their own names).
  public static func Label(pane: SSFPaneId, index: Int32) -> String {
    if SSFPanes.IsMessages(pane) {
      if index == 25 {
        return "Unread";
      }
      if index == 18 {
        return "Quest";
      }
    }
    return SSFFacet.Label(index);
  }

  public static func Hint(pane: SSFPaneId) -> String {
    if SSFPanes.IsMessages(pane) {
      return "Both narrow the list (AND).";
    }
    if SSFPanes.IsCyberware(pane) {
      return "Within quality, state and source: OR. Everything else narrows (AND).";
    }
    return "Groups combine with AND, entries inside a group with OR.";
  }
}

// Quality tier (0 common .. 4 legendary) and plus level (0, 1 = +, 2 = ++)
// from the game's quality enum.
public abstract class SSFQualityMap {
  public static func Tier(q: gamedataQuality) -> Int32 {
    switch q {
      case gamedataQuality.Uncommon:
      case gamedataQuality.UncommonPlus:
        return 1;
      case gamedataQuality.Rare:
      case gamedataQuality.RarePlus:
        return 2;
      case gamedataQuality.Epic:
      case gamedataQuality.EpicPlus:
        return 3;
      case gamedataQuality.Legendary:
      case gamedataQuality.LegendaryPlus:
      case gamedataQuality.LegendaryPlusPlus:
      case gamedataQuality.Iconic:
        return 4;
      default:
        return 0;
    }
    return 0;
  }

  public static func PlusLevel(q: gamedataQuality) -> Int32 {
    switch q {
      case gamedataQuality.CommonPlus:
      case gamedataQuality.UncommonPlus:
      case gamedataQuality.RarePlus:
      case gamedataQuality.EpicPlus:
      case gamedataQuality.LegendaryPlus:
        return 1;
      case gamedataQuality.LegendaryPlusPlus:
        return 2;
      default:
        return 0;
    }
    return 0;
  }

  public static func TierBit(tier: Int32) -> Int32 {
    return SSFFacet.Bit(11 + Max(0, Min(tier, 4)));
  }
}

// Where a sort list opens (DESIGN.md "Implementation notes 0.2.0"): its left
// edge on the button's left edge, directly under the button, or above it when
// the list would leave the 2160 px high menu (the button hints sit at the
// bottom). All values are in the menu's 4K layout units. Pure; tests mirror it.
public abstract class SSFDropdownMath {
  public static func ScreenHeight() -> Float = 2160.0;
  public static func BottomReserve() -> Float = 120.0;
  // Height of one vanilla dropdownElement (74) minus the list's -10 spacing.
  public static func RowHeight() -> Float = 64.0;

  public static func ListHeight(rows: Int32) -> Float {
    return Cast<Float>(Max(rows, 0)) * SSFDropdownMath.RowHeight() + 10.0;
  }

  public static func OpensBelow(buttonY: Float, buttonH: Float, listH: Float) -> Bool {
    if buttonY + buttonH + listH <= SSFDropdownMath.ScreenHeight() - SSFDropdownMath.BottomReserve() {
      return true;
    }
    // Not enough room above either: below is the lesser evil (vanilla).
    return buttonY - listH < 0.0;
  }

  // Top edge of the visible list, in the same space as buttonY.
  public static func ListTop(buttonY: Float, buttonH: Float, listH: Float) -> Float {
    if SSFDropdownMath.OpensBelow(buttonY, buttonH, listH) {
      return buttonY + buttonH;
    }
    return buttonY - listH;
  }

  // Layout units per arranged unit: GetChildSize may report scaled pixels.
  // 0 = not laid out yet (the caller leaves the vanilla position).
  public static func Scale(arranged: Float, local: Float) -> Float {
    if arranged <= 0.0 || local <= 0.0 {
      return 0.0;
    }
    return arranged / local;
  }
}

// The toolbar as a row on top of a list (0.4.1, owner feedback: on top in
// every view, under the filter row). Pure; tests mirror it.
public abstract class SSFRowMath {
  // Height of the toolbar row: the Codeware search box (HubTextInput) is 80
  // high, the sort and filter buttons 74.
  public static func Height() -> Float = 80.0;
  // The smallest list height SSF leaves when it shrinks a list.
  public static func MinListHeight() -> Float = 100.0;

  // How far a row inserted above a list moves the list down: the row plus
  // the gap above it (the panel's child margin or the toolbar's top margin)
  // and below it.
  public static func Shift(above: Float, below: Float) -> Float {
    return SSFRowMath.Height() + MaxF(above, 0.0) + MaxF(below, 0.0);
  }

  // How much shorter the list gets so that its bottom edge stays where it
  // was, minus space below the list that is free now (crafting: the 75 px
  // gap where the old toolbar sat).
  public static func ShrinkBy(shift: Float, freeBelow: Float) -> Float {
    return MaxF(shift - MaxF(freeBelow, 0.0), 0.0);
  }

  public static func Shrunk(height: Float, by: Float) -> Float {
    if by <= 0.0 {
      return height;
    }
    return MaxF(height - by, SSFRowMath.MinListHeight());
  }

  // A filter row with `gap` above it (vendor / stash: 117) and the toolbar
  // under it with `spacing` above: the filter row's new top margin, so that
  // nothing below the two rows moves. -1 if the gap is too small (then the
  // row keeps its margin and the list moves down).
  public static func RowTopInGap(gap: Float, spacing: Float) -> Float {
    let top: Float = gap - SSFRowMath.Height() - spacing;
    if top < spacing {
      return -1.0;
    }
    return top;
  }
}

// Visibility in a nested list (codex, shards) while a search runs: entries
// show when they match, whatever their header's collapsed state; a header
// shows when one of its entries matches. Vanilla's category filter
// (FilterItems) applies to both. Pure; tests mirror it.
public abstract class SSFNested {
  // Hard bound on one pass over a list's source (loop audit).
  public static func MaxItems() -> Int32 = 20000;

  public static func Visible(isHeader: Bool, levelMatched: Bool, categoryPass: Bool, textMatch: Bool) -> Bool {
    if !categoryPass {
      return false;
    }
    if isHeader {
      return levelMatched;
    }
    return textMatch;
  }

  // "Expand / collapse all" (0.4.35, issue #189): the toggled levels with
  // every one of `groups` in them (contained) or none; the others stay.
  public static func WithGroups(levels: array<Int32>, groups: array<Int32>, contained: Bool) -> array<Int32> {
    let next: array<Int32> = levels;
    let n: Int32 = ArraySize(groups);
    let i: Int32 = 0;
    while i < n {
      if NotEquals(ArrayContains(next, groups[i]), contained) {
        if contained {
          ArrayPush(next, groups[i]);
        } else {
          ArrayRemove(next, groups[i]);
        }
      }
      i += 1;
    }
    return next;
  }
}

// The "shown / total" text. Nested lists count entries, and only while a
// search runs (their headers and collapsed levels make the raw sizes useless).
public abstract class SSFCountText {
  public static func Format(shown: Int32, total: Int32, nested: Bool, searching: Bool) -> String {
    if nested && !searching {
      return "";
    }
    return IntToString(shown) + " / " + IntToString(total);
  }
}

// The focus key window (0.4.6, issue #42): from the press of the focus key
// (Ctrl+F) until shortly after its release, SSF captures input, so the
// vanilla action of that key (F = use the hovered item) is swallowed on the
// press and on the release, and the box gets the focus back if the release
// took it away. Ticks of the toolbar's focus timer. Pure; tests mirror it.
public abstract class SSFFocusWindow {
  // Seconds per tick.
  public static func Tick() -> Float = 0.06;
  // Ticks after the release before the window closes: the item event the
  // release queued is handled by then.
  public static func AfterRelease() -> Int32 = 2;
  // Ticks before the window closes when no release is seen and the box has
  // the focus (about 2 s; typing then swallows the late release).
  public static func MaxTicks() -> Int32 = 34;
  // 0.4.8 (issue #42): ticks before the window closes when no release is
  // seen and the box has no focus (about 5 s): a long press must not end
  // with the release landing on the hovered item.
  public static func HardTicks() -> Int32 = 84;

  public static func Done(released: Bool, afterRelease: Int32, ticks: Int32, focused: Bool) -> Bool {
    if released && afterRelease >= SSFFocusWindow.AfterRelease() {
      return true;
    }
    return ticks >= SSFFocusWindow.HardTicks() || (focused && ticks >= SSFFocusWindow.MaxTicks());
  }

  // A press of the focus key counts: alone when Ctrl is not needed, else
  // with Ctrl held.
  public static func Armed(needsCtrl: Bool, ctrlDown: Bool) -> Bool {
    return !needsCtrl || ctrlDown;
  }
}

// SSF's "Type" order (0.4.8, issue #64). Vanilla's type order
// (ItemCompareBuilder.GetItemTypeOrder: equipment area * 10000 + type index
// * 100) has no index for item types added in 2.0 (Prt_HandgunMuzzle,
// Prt_RifleMuzzle, the clothing fabric enhancers, ...): they get index 0 like
// ammo, and with the name as the next key the silencers were mixed into the
// ammo boxes. SSF gives such types the index of their sibling (muzzles next
// to Prt_Muzzle) and adds the item type itself as the next key, so every item
// type forms one block. Pure; tests mirror it.
public abstract class SSFTypeOrder {
  public static func TypeIndex(order: Int32) -> Int32 {
    return (order % 10000) / 100;
  }

  // The vanilla type index of a sibling type, or 0.
  public static func Sibling(itemType: Int32) -> Int32 {
    switch itemType {
      // Prt_HandgunMuzzle, Prt_RifleMuzzle -> Prt_Muzzle
      case 48:
      case 63:
        return 18;
      // Prt_Boots / Face / Head / OuterTorso / Pants / TorsoFabricEnhancer -> Prt_FabricEnhancer
      case 42:
      case 45:
      case 49:
      case 55:
      case 56:
      case 74:
        return 2;
      // Cyb_HealingAbility -> Cyb_Ability
      case 14:
        return 5;
      default:
        return 0;
    }
    return 0;
  }

  public static func Of(vanillaOrder: Int32, itemType: Int32) -> Int32 {
    if vanillaOrder <= 0 {
      return 0;
    }
    let order: Int32 = vanillaOrder;
    if SSFTypeOrder.TypeIndex(order) == 0 {
      order += SSFTypeOrder.Sibling(itemType) * 100;
    }
    return order * 128 + Max(0, Min(itemType, 127));
  }

  // 0.4.9 (issue #64): the crafting and upgrade lists (CraftingDataView, vanilla
  // "Type" mode). -1 / 0 / 1; 0 when both are the same type (vanilla's next
  // keys decide) or when either order is unknown (0: vanilla decides).
  public static func Cmp(aOrder: Int32, aType: Int32, bOrder: Int32, bType: Int32) -> Int32 {
    let a: Int32 = SSFTypeOrder.Of(aOrder, aType);
    let b: Int32 = SSFTypeOrder.Of(bOrder, bType);
    if a <= 0 || b <= 0 || a == b {
      return 0;
    }
    return a < b ? -1 : 1;
  }
}

// The focus key latch (0.4.9, issue #42): every path that sees the focus key
// while it counts (the menu's press and release callbacks, the raw key event,
// and the guard hooks on the item tiles and the menus) sets it. While it is
// set, no item action and no menu key other than a mouse click reaches
// vanilla, even before the focus key window is open: a key event that carries
// only another action of the same key (F = use_item) and the item event it
// queues are dropped too. Engine seconds. Pure; tests mirror it.
// 0.4.10 (issue #42): "click" is not a mouse click. The game binds F to it as
// well (UIMenuShared click = menu_click: left mouse, Enter, pad A, F), so the
// F key's click part reached the item tile and the backpack's equip path (the
// short UI flash). While the latch is set only the mouse_left action passes.
public abstract class SSFFocusLatch {
  public static func Seconds() -> Float = 0.5;

  public static func Active(isSet: Bool, setAt: Float, now: Float) -> Bool {
    return isSet && now >= setAt && now - setAt <= SSFFocusLatch.Seconds();
  }

  // An event passes the set latch only as the mouse_left action (F is never
  // bound to it).
  public static func Passes(isMouseLeft: Bool) -> Bool {
    return isMouseLeft;
  }

  // After the latch: how long the trace of the item handlers keeps logging,
  // so a remaining flash names its handler.
  public static func TraceSeconds() -> Float = 1.5;

  public static func Recent(isSet: Bool, setAt: Float, now: Float) -> Bool {
    return isSet && now >= setAt && now - setAt <= SSFFocusLatch.TraceSeconds();
  }
}

// The food and alcohol buttons (food: 0.4.10, issue #71; alcohol, vendors and
// stash: 0.4.30, issue #176). The game (2.50, 2.51) has no food filter:
// Consumables (ItemFilterCategory 3, the pill) lists food, drinks, alcohol,
// healing items, boosters and Black Lace. SSF splits that list into up to
// three parts with a button each: pill = the rest, burger = food and drinks
// (item type Con_Edible), glass = alcohol (also Con_Edible, but with the game's
// item tag Alcohol). The split of Cyberpsycho's quickslot chooser (#61). Every
// button keeps the game's filter value Consumables where the game stores it;
// the pane's part says which one is picked. Pure; tests mirror it.
public abstract class SSFFoodSplit {
  public static func Consumables() -> Int32 = 3;

  // The parts. 0 is the game's own pill button.
  public static func Pill() -> Int32 = 0;
  public static func Food() -> Int32 = 1;
  public static func Alcohol() -> Int32 = 2;

  // The part of a consumable. Without the alcohol button alcohol stays with
  // food and drinks, without the food button food stays with the pill.
  public static func PartOf(food: Bool, alcohol: Bool, splitFood: Bool, splitAlcohol: Bool) -> Int32 {
    if alcohol && splitAlcohol {
      return SSFFoodSplit.Alcohol();
    }
    return food && splitFood ? SSFFoodSplit.Food() : SSFFoodSplit.Pill();
  }

  // The icons: the game's burger (looting shadow icon of consumables) and
  // glass (the choice icon of bars), both of the map-pin atlas that holds the
  // game's filter icons. Vanilla records, in 2.50 and 2.51.
  public static func Icon(part: Int32) -> String {
    return part == SSFFoodSplit.Alcohol() ? "ChoiceIcons.BarIcon" : "UIIcon.LootingShadow_Consumable";
  }

  // The tooltip (the game has no text for these filters).
  public static func Label(part: Int32) -> CName {
    return part == SSFFoodSplit.Alcohol() ? n"Alcohol" : n"Food and drinks";
  }

  // 1 keep, 0 drop, -1 the game's verdict stands (split off, other filters).
  public static func Keeps(split: Bool, filter: Int32, active: Int32, part: Int32) -> Int32 {
    if !split || filter != SSFFoodSplit.Consumables() {
      return -1;
    }
    return active == part ? 1 : 0;
  }

  // The parts found in a list, as a mask: pill 1, food 2, alcohol 4.
  public static func Bit(part: Int32) -> Int32 {
    if part == SSFFoodSplit.Alcohol() {
      return 4;
    }
    return part == SSFFoodSplit.Food() ? 2 : 1;
  }

  public static func Has(parts: Int32, part: Int32) -> Bool {
    return (parts & SSFFoodSplit.Bit(part)) != 0;
  }

  // The first part with items: the button the game itself makes for
  // Consumables shows it (the pill, or without other consumables the burger or
  // the glass), so no button is ever empty.
  public static func First(parts: Int32) -> Int32 {
    if parts == 0 || SSFFoodSplit.Has(parts, SSFFoodSplit.Pill()) {
      return SSFFoodSplit.Pill();
    }
    return SSFFoodSplit.Has(parts, SSFFoodSplit.Food()) ? SSFFoodSplit.Food() : SSFFoodSplit.Alcohol();
  }

  // How many buttons SSF adds to the game's one (0.4.32, issue #183).
  public static func Extra(parts: Int32) -> Int32 {
    let n: Int32 = 0;
    if SSFFoodSplit.Has(parts, SSFFoodSplit.Pill()) {
      n += 1;
    }
    if SSFFoodSplit.Has(parts, SSFFoodSplit.Food()) {
      n += 1;
    }
    if SSFFoodSplit.Has(parts, SSFFoodSplit.Alcohol()) {
      n += 1;
    }
    return Max(n - 1, 0);
  }

  // The part to show: the picked one while it has items. When its last item is
  // gone: alcohol -> food -> pill, food -> pill -> alcohol, pill -> food ->
  // alcohol.
  public static func Resolve(wanted: Int32, parts: Int32) -> Int32 {
    if parts == 0 || SSFFoodSplit.Has(parts, wanted) {
      return wanted;
    }
    if wanted == SSFFoodSplit.Alcohol() && SSFFoodSplit.Has(parts, SSFFoodSplit.Food()) {
      return SSFFoodSplit.Food();
    }
    return SSFFoodSplit.First(parts);
  }

  // Where a new button goes among the grid's children (count includes it):
  // right after the button before it; -1 = leave it where it was spawned.
  public static func InsertIndex(previousIndex: Int32, count: Int32) -> Int32 {
    if previousIndex < 0 || previousIndex + 1 >= count {
      return -1;
    }
    return previousIndex + 1;
  }

  // ------------------------------------------------- vendor and stash rows
  // Their buttons are a radio group filled from the game's filter list, one
  // button per value. SSF adds own values for food and alcohol there, outside
  // the game's range (0 .. 15) and other than Cyberpsycho's (40, 41). They
  // live only in the open menu (the game does not save these filters); the
  // data view always gets Consumables plus the pane's part.
  public static func RowValue(part: Int32) -> Int32 {
    if part == SSFFoodSplit.Alcohol() {
      return 51;
    }
    return part == SSFFoodSplit.Food() ? 50 : SSFFoodSplit.Consumables();
  }

  // The part of a filter value; -1 = another filter.
  public static func RowPart(value: Int32) -> Int32 {
    if value == 51 {
      return SSFFoodSplit.Alcohol();
    }
    if value == 50 {
      return SSFFoodSplit.Food();
    }
    return value == SSFFoodSplit.Consumables() ? SSFFoodSplit.Pill() : -1;
  }

  // One of SSF's own values (not the game's Consumables).
  public static func IsRowValue(value: Int32) -> Bool {
    return SSFFoodSplit.RowPart(value) > 0;
  }

  // Buttons per line. The game breaks the row after 6 (147 units each) to
  // leave room for its sort button. Only when SSF's extra buttons would add a
  // line, and only while the sort button sits in SSF's toolbar (free), the
  // line gets longer: at most 9 fit the 1378 wide pane. So the row is never
  // more lines high than the game's own.
  public static func MaxPerLine() -> Int32 = 9;

  public static func Lines(count: Int32, perLine: Int32) -> Int32 {
    return perLine > 0 ? (count + perLine - 1) / perLine : 0;
  }

  public static func PerLine(vanilla: Int32, before: Int32, count: Int32, free: Bool) -> Int32 {
    if !free || vanilla <= 0 || count <= before {
      return vanilla;
    }
    let lines: Int32 = Max(1, SSFFoodSplit.Lines(before, vanilla));
    let n: Int32 = vanilla;
    while n < SSFFoodSplit.MaxPerLine() && SSFFoodSplit.Lines(count, n) > lines {
      n += 1;
    }
    return n;
  }
}

// The weapon slot chooser's weapon type buttons (0.4.11, issue #72): Power,
// Tech, Smart, Blade, Throwable and Blunt (0.4.13, issue #74) among the game's category buttons, built from the
// game's own button with the game's weapon type icons (the ones of the item
// preview and the tooltip header, UIItemsHelper.GetWeaponEvolutionTexturePart).
// Melee needs none: the game's knife button is the Melee category. A key is
// gamedataWeaponEvolution + 1 (Blade 0 ... Throwable 6), 0 = none.
// 0.4.12: they are tabs like the game's (one selected tab in the whole row):
// a type tab shows every weapon of its type (the game's category is All
// then), a game tab drops the type. Order: Ranged > Power > Tech > Smart >
// Melee > Blade > Throwable > Blunt > the game's others. Pure; tests mirror it.
// 0.4.13: a weapon may have several keys: its evolution's, plus Blade or Blunt
// by its item type (a throwing knife: Throwable and Blade).
public abstract class SSFWeaponTypes {
  // the buttons (spawn order): Power (4), Tech (6), Smart (5), Blade (1),
  // Throwable (7), Blunt (2)
  public static func Keys() -> array<Int32> {
    let keys: array<Int32>;
    ArrayPush(keys, 4);
    ArrayPush(keys, 6);
    ArrayPush(keys, 5);
    ArrayPush(keys, 1);
    ArrayPush(keys, 7);
    ArrayPush(keys, 2);
    return keys;
  }

  // The game's blade and blunt item types (gamedataItemType, melee weapons).
  public static func BladeItem(t: gamedataItemType) -> Bool {
    switch t {
      case gamedataItemType.Wea_Knife:
      case gamedataItemType.Wea_Katana:
      case gamedataItemType.Wea_Machete:
      case gamedataItemType.Wea_LongBlade:
      case gamedataItemType.Wea_ShortBlade:
      case gamedataItemType.Wea_Sword:
      case gamedataItemType.Wea_Axe:
        return true;
      default:
        return false;
    }
  }

  public static func BluntItem(t: gamedataItemType) -> Bool {
    switch t {
      case gamedataItemType.Wea_Hammer:
      case gamedataItemType.Wea_OneHandedClub:
      case gamedataItemType.Wea_TwoHandedClub:
        return true;
      default:
        return false;
    }
  }

  // All type keys of a weapon: its evolution's, plus Blade / Blunt by item type.
  public static func KeysOf(evolution: Int32, t: gamedataItemType) -> array<Int32> {
    let keys: array<Int32>;
    let own: Int32 = SSFWeaponTypes.Key(evolution);
    if own > 0 {
      ArrayPush(keys, own);
    }
    if SSFWeaponTypes.BladeItem(t) && own != 1 {
      ArrayPush(keys, 1);
    }
    if SSFWeaponTypes.BluntItem(t) && own != 2 {
      ArrayPush(keys, 2);
    }
    return keys;
  }

  // gamedataWeaponEvolution as Int32 -> key (None, Count, Invalid -> 0)
  public static func Key(evolution: Int32) -> Int32 {
    if evolution < 0 || evolution > 6 || evolution == 2 {
      return 0;
    }
    return evolution + 1;
  }

  // The atlas of the game's weapon type icons (2.51; hexagon icons, 68 x 78
  // at 4K, white, tinted by the button's style like the other filter icons).
  public static func Atlas() -> ResRef {
    return r"base\\gameplay\\gui\\common\\icons\\atlas_common.inkatlas";
  }

  public static func Part(key: Int32) -> CName {
    switch key {
      case 4:
        return n"ico_power";
      case 6:
        return n"ico_tech-1";
      case 5:
        return n"ico_smart";
      case 7:
        return n"ico_throwables";
      case 1:
        return n"ico_blades";
      case 2:
        return n"ico_blunt";
      default:
        return n"None";
    }
  }

  // The game's own names (onscreens secondary keys; the filter tooltip shows
  // the label key's text like the game's "UI-Filters-*" keys).
  public static func Label(key: Int32) -> CName {
    switch key {
      case 4:
        return n"Gameplay-RPG-Gameplay-PowerWeaponName";
      case 6:
        return n"Gameplay-RPG-Gameplay-TechWeaponName";
      case 5:
        return n"Gameplay-RPG-Gameplay-SmartWeaponName";
      case 7:
        return n"Gameplay-RPG-Gameplay-ThrowableWeaponName";
      case 1:
        return n"Gameplay-RPG-Gameplay-BladeWeaponName";
      case 2:
        return n"Gameplay-RPG-Gameplay-BluntWeaponName";
      default:
        return n"UI-Filters-AllItems";
    }
  }

  public static func Keeps(picked: Int32, rowKeys: array<Int32>) -> Bool {
    return picked <= 0 || ArrayContains(rowKeys, picked);
  }

  // The picked type filters only while its tab is the selected one: then the
  // game's category is All (a game tab sets its own category, so a type left
  // over from before never narrows a game tab's list).
  public static func Applies(picked: Int32, categoryIsAll: Bool) -> Bool {
    return picked > 0 && categoryIsAll;
  }

  // A button shows while the list has such a weapon, or while it is picked
  // (the selected tab stays).
  public static func Shown(key: Int32, present: Bool, picked: Int32) -> Bool {
    return present || (key > 0 && key == picked);
  }

  // The icon's scale in the game's button: the hexagons (78 high at 4K) fill
  // the 80 px frame; the game's glyphs are about 60 high (0.4.12).
  public static func IconScale() -> Float = 0.72;

  // Place of a tab in the row: the game's Ranged (category 0) first, then
  // Power, Tech, Smart, the game's Melee (category 1), Blade, Throwable, Blunt, and the
  // game's other categories (Mods, Attachments, ...) after them in the
  // game's order. key > 0 = an SSF type tab, else category = the game's.
  public static func TabRank(category: Int32, key: Int32) -> Int32 {
    switch key {
      case 4:
        return 1;
      case 6:
        return 2;
      case 5:
        return 3;
      case 1:
        return 5;
      case 7:
        return 6;
      case 2:
        return 7;
      default:
        break;
    }
    if key > 0 {
      return 8;
    }
    if category == 0 {
      return 0;
    }
    if category == 1 {
      return 4;
    }
    return 8;
  }

  // The row's children in their new order (indices into ranks), stable: tabs
  // of the same rank keep their order.
  public static func TabOrder(ranks: array<Int32>) -> array<Int32> {
    let order: array<Int32>;
    let n: Int32 = Min(ArraySize(ranks), 64);
    let i: Int32 = 0;
    while i < n {
      let at: Int32 = ArraySize(order);
      while at > 0 && ranks[order[at - 1]] > ranks[i] {
        at -= 1;
      }
      ArrayInsert(order, at, i);
      i += 1;
    }
    return order;
  }

  // Gamepad prev / next over count tabs (the game's and SSF's together),
  // with the game's wrap-around; from the selected tab's index.
  public static func NavIndex(current: Int32, count: Int32, next: Bool) -> Int32 {
    if count <= 0 {
      return 0;
    }
    if current < 0 || current >= count {
      return next ? 0 : count - 1;
    }
    if next {
      return current < count - 1 ? current + 1 : 0;
    }
    return current > 0 ? current - 1 : count - 1;
  }
}

// The item chooser's rows (0.4.11, issue #72): the game keeps a 90 px gap
// between its filter row and the item grid; SSF's 80 px row sits in it. Gap()
// above and below SSF's row; the game's filter row moves up by Lift() so the
// items keep their place. Pure; tests mirror it.
public abstract class SSFChooserGaps {
  public static func Gap() -> Float = 15.0;

  public static func VanillaGap() -> Float = 90.0;

  public static func RowHeight() -> Float = 80.0;

  public static func Lift() -> Float {
    return MaxF(0.0, 2.0 * SSFChooserGaps.Gap() + SSFChooserGaps.RowHeight() - SSFChooserGaps.VanillaGap());
  }
}

// The search box's measurer watchdog (0.4.9, issue #62): Codeware's
// TextMeasurer waits until its hidden text has a width; a character that
// never gets one (measured width 0) keeps it busy for good. In the
// all-characters pass of SSF's offset repair this kept TextMeasurer.IsMeasuring
// true, and Codeware then refuses typing, Backspace, Delete, the arrows,
// Home and End (only Ctrl+A / C / X / V still act). SSF replaces a measurer
// that is busy on one position for StuckTicks hold ticks (60 per second; a
// new character is measured in one or two), gives the stuck
// character an estimated width and measures the rest again. Pure; tests mirror it.
public abstract class SSFMeasureGuard {
  public static func StuckTicks() -> Int32 = 20;

  public static func Stuck(busyTicks: Int32) -> Bool {
    return busyTicks >= SSFMeasureGuard.StuckTicks();
  }

  // The first position (1-based) whose right edge is unknown (< 0), or 0.
  public static func FirstUnknown(offsets: array<Float>) -> Int32 {
    let n: Int32 = Min(ArraySize(offsets), 4096);
    let i: Int32 = 0;
    while i < n {
      if offsets[i] < 0.0 {
        return i + 1;
      }
      i += 1;
    }
    return 0;
  }

  // Width for a character that cannot be measured (a space in the box's font
  // is about a quarter of the font size).
  public static func Estimate(fontSize: Int32) -> Float {
    return Cast<Float>(Max(fontSize, 10)) * 0.25;
  }
}

// The search box's character offsets (0.4.8, issue #62): the right edge of
// each character, which must grow from left to right; an unknown (-1) or a
// smaller value means a measure was lost and the cursor is drawn at the wrong
// place. Pure; tests mirror it.
public abstract class SSFTextOffsets {
  public static func Broken(offsets: array<Float>) -> Bool {
    let prev: Float = 0.0;
    let n: Int32 = Min(ArraySize(offsets), 4096);
    let i: Int32 = 0;
    while i < n {
      if offsets[i] <= prev {
        return true;
      }
      prev = offsets[i];
      i += 1;
    }
    return false;
  }
}

// Ctrl state from several sources (0.4.8, issue #42): the raw key event,
// the Input Loader action SSFModifier and the modifier flag of any key
// event. Only a release of the Ctrl key itself clears it; a flag that says
// "not held" never clears it (0.4.6 cleared it on every raw key event, so an
// unreliable flag could hide a held Ctrl from the guard). The focus key's
// own event flag is checked on top (SSFService.FocusArmed). Pure; tests
// mirror it.
public abstract class SSFCtrlTrack {
  public static func Next(current: Bool, isCtrlKey: Bool, pressed: Bool, released: Bool, flag: Bool) -> Bool {
    if isCtrlKey {
      if pressed {
        return true;
      }
      if released {
        return false;
      }
      return current;
    }
    return current || flag;
  }
}

// Room for new text in the search box (0.4.6, issue #46): the selected text
// is replaced, so it counts as free. Pure; tests mirror it.
public abstract class SSFTextRoom {
  public static func Room(maxLength: Int32, length: Int32, selected: Int32) -> Int32 {
    return Max(0, maxLength - (length - Max(0, Min(selected, length))));
  }
}
