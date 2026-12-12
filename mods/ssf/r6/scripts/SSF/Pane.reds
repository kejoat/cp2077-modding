// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// One list (pane) with its own query, attached to the game's data view
// (DESIGN.md §2). The hooks below are the core: both wrap the native data
// view's script virtuals and only narrow vanilla's verdict (FilterItem) or
// replace the order while an SSF sort is chosen (SortItem). VendorDataView
// inherits both from BackpackDataView, so one pair covers the backpack, both
// vendor panes and both stash panes. Data views without an SSF pane (none in
// vanilla today) are untouched.

module SortSearchFilter

@addField(BackpackDataView)
public let ssf_pane: ref<SSFPane>;

@wrapMethod(BackpackDataView)
public func FilterItem(data: ref<IScriptable>) -> Bool {
  let pass: Bool = wrappedMethod(data);
  let pane: ref<SSFPane> = this.ssf_pane;
  if !IsDefined(pane) {
    return pass;
  }
  pane.NoteFilterPass();
  if !pass || !pane.query.IsFiltering() {
    return pass;
  }
  return pane.Accept(data as WrappedInventoryItemData);
}

@wrapMethod(BackpackDataView)
public func SortItem(left: ref<IScriptable>, right: ref<IScriptable>) -> Bool {
  let pane: ref<SSFPane> = this.ssf_pane;
  if IsDefined(pane) && pane.query.IsSorting() {
    let a: ref<SSFRow> = SSFRowBuilder.Get(left as WrappedInventoryItemData, pane);
    let b: ref<SSFRow> = SSFRowBuilder.Get(right as WrappedInventoryItemData, pane);
    if IsDefined(a) && IsDefined(b) {
      return pane.query.Less(a, b);
    }
  }
  return wrappedMethod(left, right);
}

public class SSFPane {
  public let id: SSFPaneId;
  public let kind: SSFViewKind;
  public let query: ref<SSFQuery>;
  public let searchDescriptions: Bool;
  private let m_view: wref<BackpackDataView>;
  private let m_source: wref<ScriptableDataSource>;
  private let m_toolbar: wref<SSFToolbar>;

  public static func Create(id: SSFPaneId, view: ref<BackpackDataView>, source: ref<ScriptableDataSource>) -> ref<SSFPane> {
    let p: ref<SSFPane> = new SSFPane();
    p.id = id;
    p.kind = SSFPanes.Kind(id);
    p.query = new SSFQuery();
    p.m_view = view;
    p.m_source = source;
    let svc: ref<SSFService> = SSFService.Get();
    if IsDefined(svc) {
      let s: ref<SSFSettings> = svc.GetSettings();
      p.searchDescriptions = s.searchDescriptions;
      if s.rememberFilters {
        p.query.facets = svc.RememberedMask(id);
      }
    }
    view.ssf_pane = p;
    SSFDebug("attached to the " + SSFPanes.Label(id) + " list");
    return p;
  }

  public func SetToolbar(t: ref<SSFToolbar>) {
    this.m_toolbar = t;
  }

  public func GetView() -> wref<BackpackDataView> {
    return this.m_view;
  }

  // Facets first (cheap bit test), then the text tokens.
  public func Accept(w: ref<WrappedInventoryItemData>) -> Bool {
    if !IsDefined(w) || !IsDefined(w.Item) {
      return true;
    }
    let row: ref<SSFRow> = SSFRowBuilder.Get(w, this);
    if this.query.facets != 0 {
      let bits: Int32 = row.staticBits;
      if (this.query.facets & SSFFacet.VolatileMask()) != 0 {
        bits = bits | SSFPane.VolatileBits(w);
      }
      if !SSFFacet.Pass(this.query.facets, bits) {
        return false;
      }
    }
    return this.query.MatchText(row.search);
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

  public func NoteFilterPass() {
    if IsDefined(this.m_toolbar) {
      this.m_toolbar.ScheduleCount();
    }
  }

  public func SetSearch(text: String) {
    if this.query.SetText(text) {
      this.ApplyFilter();
      SSFDebug(SSFPanes.Label(this.id) + ": search '" + this.query.text + "', "
        + IntToString(ArraySize(this.query.includes)) + " words, " + IntToString(ArraySize(this.query.excludes))
        + " excluded, " + IntToString(this.Visible()) + " of " + IntToString(this.Total()) + " shown");
    }
  }

  public func SetFacets(mask: Int32) {
    let clean: Int32 = mask & SSFFacet.AllMask();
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

  public func ApplyFilter() {
    let view: ref<BackpackDataView> = this.m_view;
    if IsDefined(view) {
      view.Filter();
    }
  }

  // Re-sorts through vanilla's own path (it enables sorting for the call if
  // the view has it switched off); SortItem above then uses SSF's order.
  public func ApplySort() {
    let view: ref<BackpackDataView> = this.m_view;
    if IsDefined(view) {
      view.SetSortMode(view.GetSortMode());
    }
  }

  public func Visible() -> Int32 {
    let view: ref<BackpackDataView> = this.m_view;
    if !IsDefined(view) {
      return 0;
    }
    return Cast<Int32>(view.Size());
  }

  public func Total() -> Int32 {
    let source: ref<ScriptableDataSource> = this.m_source;
    if !IsDefined(source) {
      return 0;
    }
    return Cast<Int32>(source.GetArraySize());
  }
}
