// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// One list (pane) with its own query, attached to the game's data view
// (DESIGN.md §2). The hooks below are the core of the item lists: both wrap
// the native data view's script virtuals and only narrow vanilla's verdict
// (FilterItem) or replace the order while an SSF sort is chosen (SortItem).
// VendorDataView inherits both from BackpackDataView, so one pair covers the
// backpack, both vendor panes and both stash panes. The text lists of phase
// 2-3 (crafting, journal, database, shards) have their own FilterItem wraps in
// Crafting.reds and Journal.reds; they use the same pane class with a search
// only. Data views without an SSF pane are untouched.

module SortSearchFilter

@addField(BackpackDataView)
public let ssf_pane: ref<SSFPane>;

// Both wraps are leaf code (issue #20 audit): they never call Filter, Sort,
// SetSortMode, a refresh, a timer or Mod Settings, only read the row cache.
// A nested call (an item getter that ends up filtering the same view) gets
// vanilla's answer instead of recursing into SSF.
@wrapMethod(BackpackDataView)
public func FilterItem(data: ref<IScriptable>) -> Bool {
  let pass: Bool = wrappedMethod(data);
  let pane: ref<SSFPane> = this.ssf_pane;
  if !IsDefined(pane) || !pane.EnterHook() {
    return pass;
  }
  pane.countDirty = true;
  let result: Bool = pass;
  // 0.4.10 (issue #71), 0.4.30 (issue #176): pill, burger or glass
  // (SSFFoodSplit), read from the pane only
  if result && pane.Splits() && SSFFoodSplit.Keeps(true, EnumInt(this.m_itemFilterType), pane.part,
      pane.PartOf(data as WrappedInventoryItemData)) == 0 {
    result = false;
  }
  if result && pane.query.IsFiltering() {
    result = pane.Accept(data as WrappedInventoryItemData);
  }
  pane.LeaveHook();
  return result;
}

@wrapMethod(BackpackDataView)
public func SortItem(left: ref<IScriptable>, right: ref<IScriptable>) -> Bool {
  let pane: ref<SSFPane> = this.ssf_pane;
  if IsDefined(pane) && pane.query.IsSorting() && pane.EnterHook() {
    let a: ref<SSFRow> = SSFRowBuilder.Get(left as WrappedInventoryItemData, pane);
    let b: ref<SSFRow> = SSFRowBuilder.Get(right as WrappedInventoryItemData, pane);
    let ok: Bool = IsDefined(a) && IsDefined(b);
    let less: Bool = ok && pane.query.Less(a, b);
    pane.LeaveHook();
    if ok {
      return less;
    }
  }
  return wrappedMethod(left, right);
}

// 0.4.30 (issue #176): the food and alcohol buttons of the vendor and stash
// rows have own filter values. The view keeps the game's value Consumables and
// the pane the part, so the game's own test (incl. buyback) still decides.
// pill <-> burger <-> glass does not change the game's value: filter here, as
// the game does for a changed value. Other lists and values: the game's way.
@wrapMethod(BackpackDataView)
public final func SetFilterType(type: ItemFilterCategory) {
  let pane: ref<SSFPane> = this.ssf_pane;
  let part: Int32 = IsDefined(pane) && pane.rowSplit ? SSFFoodSplit.RowPart(EnumInt(type)) : -1;
  if part < 0 {
    wrappedMethod(type);
    return;
  }
  let refilter: Bool = part != pane.part && Equals(this.m_itemFilterType, ItemFilterCategory.Consumables);
  pane.part = part;
  wrappedMethod(ItemFilterCategory.Consumables);
  if refilter {
    pane.ApplyFilter();
  }
}

public class SSFPane {
  public let id: SSFPaneId;
  public let kind: SSFViewKind;
  public let query: ref<SSFQuery>;
  public let searchDescriptions: Bool;
  // journal quests: also the description text (0.4.8, issue #63)
  public let searchQuestDescriptions: Bool;
  // Crafting and upgrades (0.4.4): their grid marks the selection by index,
  // so it is moved back onto the selected item after a search change.
  public let craftingLogic: wref<CraftingMainLogicController>;
  // Nested lists (database, shards): the virtual list, reset after a search change
  public let nestedList: wref<VirtualNestedListController>;
  // Journal with Better Journal - Accordion List (0.4.36, issue #191): the
  // screen whose own list gets the search text, and the text it has now. The
  // game's list is hidden there and SSF leaves it alone.
  public let accordion: wref<questLogGameController>;
  private let m_accordionTerm: String;
  // Set by FilterItem (the visible count may have changed); the toolbar's
  // count poll reads and clears it. FilterItem itself starts nothing.
  public let countDirty: Bool;
  // Food and alcohol buttons (0.4.10, issue #71; 0.4.30, issue #176): which
  // buttons the list has (settings) and the picked part (SSFFoodSplit).
  // Written by the backpack's filter button hooks and, for vendor and stash
  // (rowSplit), by SetFilterType; read by FilterItem.
  public let splitFood: Bool;
  public let splitAlcohol: Bool;
  public let rowSplit: Bool;
  public let part: Int32;
  // Vendor and stash filter row: the number of buttons without and with SSF's
  public let rowBefore: Int32;
  public let rowCount: Int32;
  // Weapon slot chooser (0.4.11, issue #72): the picked weapon type button
  // (SSFWeaponTypes key, 0 = none). Written by the chooser's own button
  // callback and its refresh wrap, read by ItemModeGridView.FilterItem.
  public let weaponType: Int32;
  // 0.4.25 (issue #108): the screen's search box and Filters button are
  // switched on (Mod Settings, read once when the pane is made). Off: the
  // toolbar leaves the element out and the query never takes a search text
  // or a filter for it (SetSearch / SetFacets / the restored filters), so
  // nothing filters that the player cannot see or clear.
  public let searchOn: Bool;
  public let filtersOn: Bool;
  // 0.4.35 (issue #189): the expand / collapse all buttons are switched on
  public let groupsOn: Bool;
  private let m_view: wref<ScriptableDataView>;
  private let m_itemView: wref<BackpackDataView>;
  // Cyberware chooser (0.3.0): SSF's own data view, the player (equip
  // requirements) and whether the screen is a ripperdoc (stock shown).
  private let m_cwView: wref<SSFCyberwareDataView>;
  private let m_player: wref<GameObject>;
  public let vendor: Bool;
  // the view's sorting switch as vanilla left it (restored for "Default")
  private let m_cwSortWasEnabled: Bool;
  private let m_source: wref<ScriptableDataSource>;
  private let m_toolbar: wref<SSFToolbar>;
  // 0.4.0: the inventory's item chooser and the wardrobe (CommonItemsGridView
  // subclasses with vanilla sort modes), the messages (SSF's own view, own
  // sort list) and the journal for the messages' text search.
  private let m_gridView: wref<CommonItemsGridView>;
  private let m_ownView: wref<ScriptableDataView>;
  private let m_journal: wref<JournalManager>;
  // Nested lists (codex, shards): the levels (header groups) that have a
  // matching entry for the current search, and the entry counts. Rebuilt from
  // the source when the search changes or the source was replaced.
  private let m_levels: array<Int32>;
  private let m_levelsValid: Bool;
  private let m_levelsSize: Int32;
  private let m_levelsFirst: wref<IScriptable>;
  public let nestedMatched: Int32;
  public let nestedTotal: Int32;
  // Re-entrancy guards: inside FilterItem / SortItem, and inside SSF's own
  // Filter() / SetSortMode() call.
  private let m_inHook: Bool;
  private let m_applying: Bool;

  // An item list (backpack, vendor, stash): search, sorts and filters.
  public static func Create(id: SSFPaneId, view: ref<BackpackDataView>, source: ref<ScriptableDataSource>) -> ref<SSFPane> {
    let p: ref<SSFPane> = SSFPane.Make(id, view, source);
    p.m_itemView = view;
    let svc: ref<SSFService> = SSFService.Get();
    if IsDefined(svc) && svc.GetSettings().rememberFilters && p.filtersOn {
      p.query.facets = svc.RememberedMask(id);
    }
    view.ssf_pane = p;
    SSFDebug("attached to the " + SSFPanes.Label(id) + " list");
    return p;
  }

  // The cyberware chooser: search, SSF's own sort list and filters. The
  // remembered sort and filters are restored here; the adapter applies the
  // sort once the list has items (RipperdocInventoryController.ShowArea).
  public static func CreateCyberware(view: ref<SSFCyberwareDataView>, source: ref<ScriptableDataSource>, player: ref<GameObject>, vendor: Bool) -> ref<SSFPane> {
    let p: ref<SSFPane> = SSFPane.Make(SSFPaneId.Cyberware, view, source);
    p.m_cwView = view;
    p.m_player = player;
    p.vendor = vendor;
    p.m_cwSortWasEnabled = view.IsSortingEnabled();
    let svc: ref<SSFService> = SSFService.Get();
    if IsDefined(svc) {
      let s: ref<SSFSettings> = svc.GetSettings();
      if s.rememberFilters && p.filtersOn {
        p.query.facets = svc.RememberedMask(SSFPaneId.Cyberware);
      }
      if s.rememberSort {
        p.query.SetSortId(svc.RememberedSort(SSFPaneId.Cyberware));
      }
    }
    view.ssf_pane = p;
    SSFDebug("attached to the cyberware list (" + (vendor ? "ripperdoc" : "inventory") + ")");
    return p;
  }

  // The inventory's item chooser (0.4.0): search, the extended vanilla sort
  // list and filters, like the backpack. Remembered sort and filters are
  // restored by the adapter (it owns the sort button).
  public static func CreateChooser(view: ref<ItemModeGridView>, source: ref<ScriptableDataSource>) -> ref<SSFPane> {
    let p: ref<SSFPane> = SSFPane.Make(SSFPaneId.ItemChooser, view, source);
    p.m_gridView = view;
    let svc: ref<SSFService> = SSFService.Get();
    if IsDefined(svc) && svc.GetSettings().rememberFilters && p.filtersOn {
      p.query.facets = svc.RememberedMask(SSFPaneId.ItemChooser) & (SSFFacet.AllMask() - SSFFacet.Equipped());
    }
    view.ssf_pane = p;
    SSFDebug("attached to the item chooser list");
    return p;
  }

  // The wardrobe's item grid (0.4.0): search; its vanilla sort list now
  // sorts (SSFWardrobeDataView.SortItem). No filters, no memory.
  public static func CreateWardrobe(view: ref<SSFWardrobeDataView>, source: ref<ScriptableDataSource>) -> ref<SSFPane> {
    let p: ref<SSFPane> = SSFPane.Make(SSFPaneId.Wardrobe, view, source);
    p.m_gridView = view;
    view.ssf_pane = p;
    SSFDebug("attached to the wardrobe list");
    return p;
  }

  // The messages (0.4.0): search (contact and thread title; message texts
  // with "Search descriptions too"), SSF's own sort list and two filters.
  public static func CreateMessages(view: ref<SSFMessagesDataView>, source: ref<ScriptableDataSource>, journal: ref<JournalManager>) -> ref<SSFPane> {
    let p: ref<SSFPane> = SSFPane.Make(SSFPaneId.Messages, view, source);
    p.m_ownView = view;
    p.m_journal = journal;
    let svc: ref<SSFService> = SSFService.Get();
    if IsDefined(svc) {
      let s: ref<SSFSettings> = svc.GetSettings();
      if s.rememberFilters && p.filtersOn {
        p.query.facets = svc.RememberedMask(SSFPaneId.Messages);
      }
      if s.rememberSort {
        p.query.SetSortId(svc.RememberedSort(SSFPaneId.Messages));
      }
    }
    view.ssf_pane = p;
    SSFDebug("attached to the messages list");
    return p;
  }

  // A text list (crafting, journal, database, shards): search only. The
  // caller stores the pane on its data view's own ssf_pane field.
  public static func CreateText(id: SSFPaneId, view: ref<ScriptableDataView>, source: ref<ScriptableDataSource>) -> ref<SSFPane> {
    let p: ref<SSFPane> = SSFPane.Make(id, view, source);
    SSFDebug("attached to the " + SSFPanes.Label(id) + " list");
    return p;
  }

  private static func Make(id: SSFPaneId, view: ref<ScriptableDataView>, source: ref<ScriptableDataSource>) -> ref<SSFPane> {
    let p: ref<SSFPane> = new SSFPane();
    p.id = id;
    p.kind = SSFPanes.Kind(id);
    p.query = new SSFQuery();
    p.m_view = view;
    p.m_source = source;
    p.searchOn = true;
    p.filtersOn = true;
    let svc: ref<SSFService> = SSFService.Get();
    if IsDefined(svc) {
      p.searchDescriptions = svc.GetSettings().searchDescriptions;
      p.searchQuestDescriptions = svc.GetSettings().searchQuestDescriptions;
      let s: ref<SSFSettings> = svc.GetSettings();
      p.searchOn = svc.SearchAllowed(id);
      p.filtersOn = s.FiltersOn(p.kind);
      p.groupsOn = s.groupButtons;
      if !p.searchOn || !p.filtersOn {
        SSFDebug(SSFPanes.Label(id) + ": search box " + (p.searchOn ? "on" : "off") + ", Filters button "
          + (p.filtersOn ? "on" : "off"));
      }
    }
    return p;
  }

  public func IsItemList() -> Bool {
    return IsDefined(this.m_itemView);
  }

  public func IsCyberware() -> Bool {
    return SSFPanes.IsCyberware(this.id);
  }

  // The item chooser and the wardrobe (vanilla sort modes on a
  // CommonItemsGridView).
  public func IsGridList() -> Bool {
    return IsDefined(this.m_gridView);
  }

  public func IsMessages() -> Bool {
    return SSFPanes.IsMessages(this.id);
  }

  // Crafting, journal, database, shards: search only, re-sorted after a
  // filter pass like vanilla does.
  public func IsTextList() -> Bool {
    return !this.IsItemList() && !this.IsCyberware() && !this.IsGridList() && !this.IsMessages();
  }

  // Lists with the Filters panel: the item lists, the cyberware chooser, the
  // item chooser and the messages (not the wardrobe and the text lists).
  public func HasFilters() -> Bool {
    return this.IsItemList() || this.IsCyberware() || this.IsMessages()
      || Equals(this.id, SSFPaneId.ItemChooser);
  }

  // What the toolbar builds (0.4.25, issue #108): the screen has the element
  // and its switch is on.
  public func ShowsSearch() -> Bool {
    return this.searchOn;
  }

  public func ShowsFilters() -> Bool {
    return this.filtersOn && this.HasFilters();
  }

  // Expand / collapse all: lists with groups (database, shards), next to the
  // search box only (issue #189).
  public func ShowsGroups() -> Bool {
    return this.groupsOn && this.searchOn && this.IsNested();
  }

  // Lists whose toolbar holds only the search box, the count and (database,
  // shards) the group buttons: without the box there is no toolbar.
  public func SearchOnly() -> Bool {
    return SSFPanes.SearchOnly(this.id);
  }

  // No vanilla sort button (cyberware chooser, messages): the toolbar draws one.
  public func OwnSort() -> Bool {
    return SSFPanes.HasOwnSort(this.id);
  }

  public func GetJournal() -> wref<JournalManager> {
    return this.m_journal;
  }

  public func GetGridView() -> wref<CommonItemsGridView> {
    return this.m_gridView;
  }

  public func GetPlayer() -> wref<GameObject> {
    return this.m_player;
  }

  public func GetToolbar() -> wref<SSFToolbar> {
    return this.m_toolbar;
  }

  public func IsNested() -> Bool {
    return SSFPanes.IsNested(this.id);
  }

  // Food and drinks: item type Con_Edible (backpack rows, 0.4.10).
  public static func IsFood(w: ref<WrappedInventoryItemData>) -> Bool {
    return IsDefined(w) && IsDefined(w.Item) && Equals(w.Item.GetItemType(), gamedataItemType.Con_Edible);
  }

  // Alcohol: the game's item tag, which its own scripts test too. The item
  // type is Con_Edible, like food (0.4.30).
  public static func IsAlcohol(w: ref<WrappedInventoryItemData>) -> Bool {
    if !IsDefined(w) || !IsDefined(w.Item) {
      return false;
    }
    let data: wref<gameItemData> = w.Item.GetRealItemData();
    return IsDefined(data) && data.HasTag(n"Alcohol");
  }

  public func Splits() -> Bool {
    return this.splitFood || this.splitAlcohol;
  }

  public func PartOf(w: ref<WrappedInventoryItemData>) -> Int32 {
    return SSFFoodSplit.PartOf(this.splitFood && SSFPane.IsFood(w), this.splitAlcohol && SSFPane.IsAlcohol(w),
      this.splitFood, this.splitAlcohol);
  }

  // The parts (SSFFoodSplit.Bit) among the list's consumables. Buyback stacks
  // do not count: the game lists them only under its Buyback button.
  public func PresentParts() -> Int32 {
    let parts: Int32 = 0;
    let source: ref<ScriptableDataSource> = this.m_source;
    if !IsDefined(source) {
      return 0;
    }
    for data in source.GetArray() {
      let row: ref<WrappedInventoryItemData> = data as WrappedInventoryItemData;
      let trade: ref<VendorUIInventoryItemData> = data as VendorUIInventoryItemData;
      if IsDefined(row) && IsDefined(row.Item) && !(IsDefined(trade) && trade.IsBuybackStack)
          && Equals(row.Item.GetFilterCategory(), ItemFilterCategory.Consumables) {
        parts = parts | SSFFoodSplit.Bit(this.PartOf(row));
      }
    }
    return parts;
  }

  // A filter change the game does not refilter for (pill <-> burger keep the
  // game's filter value): the toolbar applies it shortly after (0.4.10).
  public func RequestRefilter() {
    if IsDefined(this.m_toolbar) {
      this.m_toolbar.RequestRefilter();
    }
  }

  public func SetToolbar(t: ref<SSFToolbar>) {
    this.m_toolbar = t;
  }

  public func GetItemView() -> wref<BackpackDataView> {
    return this.m_itemView;
  }

  public func GetSource() -> wref<ScriptableDataSource> {
    return this.m_source;
  }

  // ------------------------------------------------------------ nested lists

  // True if the level cache fits the source (same size, same first item).
  public func LevelsValid(size: Int32, first: wref<IScriptable>) -> Bool {
    return this.m_levelsValid && this.m_levelsSize == size && this.m_levelsFirst == first;
  }

  public func SetLevels(levels: array<Int32>, size: Int32, first: wref<IScriptable>, matched: Int32, total: Int32) {
    this.m_levels = levels;
    this.m_levelsSize = size;
    this.m_levelsFirst = first;
    this.nestedMatched = matched;
    this.nestedTotal = total;
    this.m_levelsValid = true;
  }

  public func LevelMatched(level: Int32) -> Bool {
    return ArrayContains(this.m_levels, level);
  }

  // Facets first (cheap bit test), then the text tokens. Rows with a
  // UIInventoryItem (backpack, vendor, stash) or only InventoryItemData (item
  // chooser, wardrobe; 0.4.0).
  public func Accept(w: ref<WrappedInventoryItemData>) -> Bool {
    if !IsDefined(w) {
      return true;
    }
    let hasItem: Bool = IsDefined(w.Item);
    if !hasItem && InventoryItemData.IsEmpty(w.ItemData) {
      return true;
    }
    let row: ref<SSFRow> = SSFRowBuilder.Get(w, this);
    if this.query.facets != 0 {
      let bits: Int32 = row.staticBits;
      if (this.query.facets & SSFFacet.VolatileMask()) != 0 {
        bits = bits | (hasItem ? SSFPane.VolatileBits(w) : SSFPane.VolatileDataBits(w));
      }
      if !SSFFacet.Pass(this.query.facets, bits) {
        return false;
      }
    }
    return this.query.MatchText(row.search);
  }

  // Cyberware chooser: every bit is cached in the row (the game builds new
  // wrappers on every refresh of the list, so nothing goes stale).
  public func AcceptCyberware(w: ref<RipperdocWrappedUIInventoryItem>) -> Bool {
    if !IsDefined(w) || !IsDefined(w.InventoryItem) {
      return true;
    }
    let row: ref<SSFRow> = SSFCyberwareRows.Get(w, this);
    if this.query.facets != 0 && !SSFFacet.Pass(this.query.facets, row.staticBits) {
      return false;
    }
    return this.query.MatchText(row.search);
  }

  // Messages: everything is in the row (the list is rebuilt with new
  // objects when it changes).
  public func AcceptMessage(c: ref<ContactData>) -> Bool {
    if !IsDefined(c) {
      return true;
    }
    let row: ref<SSFRow> = SSFMessageRows.Get(c, this);
    if this.query.facets != 0 && !SSFFacet.Pass(this.query.facets, row.staticBits) {
      return false;
    }
    return this.query.MatchText(row.search);
  }

  // Item chooser / wardrobe rows: the wrapper's flags and the item data.
  public static func VolatileDataBits(w: ref<WrappedInventoryItemData>) -> Int32 {
    let bits: Int32 = SSFFacet.Affordable();
    if InventoryItemData.IsEquipped(w.ItemData) {
      bits = bits | SSFFacet.Equipped();
    }
    if w.IsPlayerFavourite {
      bits = bits | SSFFacet.Favourite();
    }
    if w.IsNew || InventoryItemData.IsNew(w.ItemData) {
      bits = bits | SSFFacet.New();
    }
    return bits;
  }

  public static func VolatileBits(w: ref<WrappedInventoryItemData>) -> Int32 {
    let bits: Int32 = 0;
    let item: ref<UIInventoryItem> = w.Item;
    if item.IsEquipped() {
      bits = bits | SSFFacet.Equipped();
    }
    if item.IsPlayerFavourite() || w.IsPlayerFavourite {
      bits = bits | SSFFacet.Favourite();
    }
    if item.IsNew() || w.IsNew {
      bits = bits | SSFFacet.New();
    }
    let vendorRow: ref<VendorUIInventoryItemData> = w as VendorUIInventoryItemData;
    if !IsDefined(vendorRow) || !vendorRow.IsVendorItem || vendorRow.IsEnoughMoney {
      bits = bits | SSFFacet.Affordable();
    }
    return bits;
  }

  public func EnterHook() -> Bool {
    if this.m_inHook {
      return false;
    }
    this.m_inHook = true;
    return true;
  }

  public func LeaveHook() {
    this.m_inHook = false;
  }

  // True while the view is filtering or sorting (vanilla's pass or SSF's).
  public func IsBusy() -> Bool {
    return this.m_inHook || this.m_applying;
  }

  // A switched-off search box never filters (issue #108).
  public func SetSearch(text: String) {
    let wanted: String = this.searchOn ? text : "";
    if this.query.SetText(wanted) {
      if IsDefined(this.accordion) {
        this.SendToAccordion();
        return;
      }
      this.m_levelsValid = false;
      this.ApplyFilter();
      this.ResetNestedList();
      if IsDefined(this.craftingLogic) {
        this.craftingLogic.SSFSyncToggle();
      }
      SSFDebug(SSFPanes.Label(this.id) + ": search '" + this.query.text + "', "
        + IntToString(ArraySize(this.query.includes)) + " words, " + IntToString(ArraySize(this.query.excludes))
        + " excluded, " + IntToString(this.Visible()) + " of " + IntToString(this.Total()) + " shown");
    }
  }

  // Only a changed term: "word" and "word " are the same search.
  private func SendToAccordion() {
    let term: String = SSFAccordion.Term(this.query.includes);
    if Equals(term, this.m_accordionTerm) {
      return;
    }
    this.m_accordionTerm = term;
    SSFAccordionSearch(this.accordion, term);
    SSFDebug(SSFPanes.Label(this.id) + ": search '" + term + "' handed to the accordion list"
      + (ArraySize(this.query.excludes) > 0 ? ", excluded words left out" : ""));
  }

  // The filter changes how many rows the nested list has, and with it which
  // row a selection or toggle index points at; the virtual list then keeps
  // stale row widgets (blank frames, labels at the wrong place, 0.4.2). After
  // a search change the selection and toggle are dropped and the list goes to
  // the top, as after a category change. The expanded groups are not touched
  // (vanilla's toggled levels), so clearing the search restores them.
  public func ResetNestedList() {
    let list: wref<VirtualNestedListController> = this.nestedList;
    if !IsDefined(list) || !this.IsNested() {
      return;
    }
    list.UnSelectCurrentItem();
    list.UnToggleCurrentItem();
    if list.GetDataSize() > 0 {
      list.ScrollToIndex(0u);
    }
  }

  // Opens or closes all groups of the list as shown (0.4.35, issue #189).
  // Rows appear and disappear as on a search change, so the list goes to the
  // top the same way. False: refused (a search shows every match whatever the
  // groups' state, or a filter pass is running).
  public func SetAllGroups(expand: Bool) -> Bool {
    let list: wref<VirtualNestedListController> = this.nestedList;
    if !IsDefined(list) || !this.IsNested() || this.query.HasSearch() || this.IsBusy() {
      return false;
    }
    this.m_applying = true;
    let changed: Bool = list.SSFSetGroups(expand);
    this.m_applying = false;
    if changed {
      this.countDirty = true;
      this.ResetNestedList();
    }
    SSFDebug(SSFPanes.Label(this.id) + ": " + (expand ? "expand" : "collapse") + " all groups"
      + (changed ? ", " + IntToString(list.GetDataSize()) + " rows" : ", nothing to do"));
    return true;
  }

  // A switched-off Filters button never filters and never overwrites the
  // remembered filters (issue #108): the mask stays 0.
  public func SetFacets(mask: Int32) {
    let clean: Int32 = this.filtersOn ? (mask & SSFFacet.AllMask()) : 0;
    if clean == this.query.facets {
      return;
    }
    this.query.facets = clean;
    let svc: ref<SSFService> = SSFService.Get();
    if IsDefined(svc) {
      svc.RememberMask(this.id, clean);
    }
    this.ApplyFilter();
    SSFDebug(SSFPanes.Label(this.id) + ": filters " + IntToString(clean) + ", "
      + IntToString(this.Visible()) + " of " + IntToString(this.Total()) + " shown");
  }

  // id: an SSF sort id, or 0 to hand sorting back to vanilla.
  public func SetSortId(id: Int32, remember: Bool) {
    this.query.SetSortId(id);
    if remember {
      let svc: ref<SSFService> = SSFService.Get();
      if IsDefined(svc) {
        svc.RememberSort(this.id, id);
      }
    }
    SSFDebug(SSFPanes.Label(this.id) + ": sort " + IntToString(id));
  }

  // Never from inside FilterItem / SortItem and never nested: a request
  // while busy is dropped (the running pass already uses the new query).
  // Text lists re-sort once after filtering, as vanilla does after its own
  // filter changes (nested lists need it so that revealed entries sit under
  // their header); the view's sorting switch is restored afterwards.
  public func ApplyFilter() {
    let view: ref<ScriptableDataView> = this.m_view;
    if !IsDefined(view) || this.IsBusy() {
      return;
    }
    this.m_applying = true;
    view.Filter();
    if this.IsTextList() {
      let wasSorting: Bool = view.IsSortingEnabled();
      if !wasSorting {
        view.EnableSorting();
      }
      view.Sort();
      if !wasSorting {
        view.DisableSorting();
      }
    }
    this.m_applying = false;
    this.countDirty = true;
  }

  // Re-sorts through vanilla's own path (it enables sorting for the call if
  // the view has it switched off); SortItem above then uses SSF's order.
  // Item lists and the cyberware chooser (the text lists keep vanilla's order).
  public func ApplySort() {
    if this.IsCyberware() {
      this.ApplyCyberwareSort();
      return;
    }
    if this.IsMessages() {
      this.ApplyOwnSort();
      return;
    }
    if this.IsGridList() {
      this.ApplyGridSort();
      return;
    }
    let view: ref<BackpackDataView> = this.m_itemView;
    if !IsDefined(view) || this.IsBusy() {
      return;
    }
    this.m_applying = true;
    view.SetSortMode(view.GetSortMode());
    this.m_applying = false;
  }

  // Item chooser and wardrobe: vanilla's own re-sort (CommonItemsGridView.
  // SetSortMode enables sorting for the call when it is off).
  public func ApplyGridSort() {
    let view: ref<CommonItemsGridView> = this.m_gridView;
    if !IsDefined(view) || this.IsBusy() {
      return;
    }
    this.m_applying = true;
    view.SetSortMode(view.GetSortMode());
    this.m_applying = false;
  }

  // Messages: vanilla sorts the list once when it is filled and then turns
  // sorting off. SSF sorts once the same way (SSFMessagesDataView.SortItem
  // gives SSF's order or, for "Default", vanilla's) and restores the switch.
  public func ApplyOwnSort() {
    let view: ref<ScriptableDataView> = this.m_ownView;
    if !IsDefined(view) || this.IsBusy() {
      return;
    }
    this.m_applying = true;
    let wasSorting: Bool = view.IsSortingEnabled();
    if !wasSorting {
      view.EnableSorting();
    }
    view.Sort();
    if !wasSorting {
      view.DisableSorting();
    }
    this.m_applying = false;
    this.countDirty = true;
  }

  // The chooser's plain data view has no sort modes: an SSF sort switches the
  // view's sorting on and sorts (SSFCyberwareDataView.SortItem); "Default"
  // gives the switch back and re-sets the source with its own items, which
  // rebuilds the list in the game's order. Never nested, never while busy.
  public func ApplyCyberwareSort() {
    let view: ref<SSFCyberwareDataView> = this.m_cwView;
    let source: ref<ScriptableDataSource> = this.m_source;
    if !IsDefined(view) || !IsDefined(source) || this.IsBusy() {
      return;
    }
    this.m_applying = true;
    if this.query.IsSorting() {
      if !view.IsSortingEnabled() {
        view.EnableSorting();
      }
      view.Sort();
    } else {
      if view.IsSortingEnabled() && !this.m_cwSortWasEnabled {
        view.DisableSorting();
      }
      let items: array<ref<IScriptable>> = source.GetArray();
      source.Reset(items);
    }
    this.m_applying = false;
    this.countDirty = true;
  }

  public func Visible() -> Int32 {
    if this.IsNested() {
      return this.nestedMatched;
    }
    let view: ref<ScriptableDataView> = this.m_view;
    if !IsDefined(view) {
      return 0;
    }
    return Cast<Int32>(view.Size());
  }

  public func Total() -> Int32 {
    if this.IsNested() {
      return this.nestedTotal;
    }
    let source: ref<ScriptableDataSource> = this.m_source;
    if !IsDefined(source) {
      return 0;
    }
    return Cast<Int32>(source.GetArraySize());
  }

  public func CountText() -> String {
    return SSFCountText.Format(this.Visible(), this.Total(), this.IsNested(), this.query.HasSearch());
  }
}
