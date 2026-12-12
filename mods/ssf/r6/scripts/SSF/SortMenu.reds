// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// SSF entries in the vanilla sort dropdown (DESIGN.md §2 "Extending the
// vanilla sort dropdown"). Only the lists of SSF's screens are extended
// (the adapters call Extend after vanilla's SetupDropdown); the shared static
// option list is not touched, so crafting and the item chooser stay vanilla.
// The labels are set on the widgets directly, so they need no localization
// table: vanilla keys where one exists (localized for free), else English.

module SortSearchFilter

public abstract class SSFSortMenu {
  // The sort id behind a dropdown entry; -1 if the entry is not a sort mode.
  public static func IdOf(d: ref<DropdownItemData>) -> Int32 {
    if !IsDefined(d) {
      return -1;
    }
    if NotEquals(ToString(VariantTypeName(d.identifier)), "ItemSortMode") {
      return -1;
    }
    return EnumInt(FromVariant<ItemSortMode>(d.identifier));
  }

  public static func IdOfVariant(v: Variant) -> Int32 {
    if NotEquals(ToString(VariantTypeName(v)), "ItemSortMode") {
      return -1;
    }
    return EnumInt(FromVariant<ItemSortMode>(v));
  }

  public static func MakeItem(id: Int32) -> ref<DropdownItemData> {
    let d: ref<DropdownItemData> = new DropdownItemData();
    d.identifier = ToVariant(IntEnum<ItemSortMode>(id));
    let key: String = SSFSortIds.LocKey(id);
    if StrLen(key) == 0 {
      key = SSFSortIds.EnglishLabel(id);
    }
    d.labelKey = StringToName(key);
    d.direction = SSFSortIds.ArrowDown(id) ? DropdownItemDirection.Down : DropdownItemDirection.Up;
    return d;
  }

  // Vanilla entries (minus the replaced ones unless kept), other mods'
  // entries unchanged, then SSF's. Idempotent: old SSF entries are dropped.
  public static func Extend(base: array<ref<DropdownItemData>>, keepVanilla: Bool) -> array<ref<DropdownItemData>> {
    let out: array<ref<DropdownItemData>>;
    for d in base {
      let id: Int32 = SSFSortMenu.IdOf(d);
      let drop: Bool = SSFSortIds.IsSsf(id) || (!keepVanilla && SSFSortIds.IsReplacedVanilla(id));
      if !drop {
        ArrayPush(out, d);
      }
    }
    let ids: array<Int32> = SSFSortIds.Ordered();
    for i in ids {
      ArrayPush(out, SSFSortMenu.MakeItem(i));
    }
    return out;
  }

  public static func Find(data: array<ref<DropdownItemData>>, id: Int32) -> ref<DropdownItemData> {
    for d in data {
      if SSFSortMenu.IdOf(d) == id {
        return d;
      }
    }
    return null;
  }

  // Called from the two label wraps, which run for every dropdown in the
  // game (also the main menu's mod browser): never creates or registers the
  // settings, only reads them.
  public static func Label(id: Int32) -> String {
    let svc: ref<SSFService> = SSFService.Get();
    let marked: Bool = IsDefined(svc) && svc.PeekSettings().keepVanillaSorts;
    return SSFSortIds.Label(id, marked);
  }

  // Re-sets the shared list with SSF's entries. Returns the new data.
  public static func Install(list: ref<DropdownListController>, owner: ref<inkGameController>, opt button: ref<DropdownButtonController>) -> array<ref<DropdownItemData>> {
    let empty: array<ref<DropdownItemData>>;
    if !IsDefined(list) {
      return empty;
    }
    let svc: ref<SSFService> = SSFService.Get();
    let keep: Bool = IsDefined(svc) && svc.GetSettings().keepVanillaSorts;
    let base: array<ref<DropdownItemData>> = list.GetData();
    let data: array<ref<DropdownItemData>> = SSFSortMenu.Extend(base, keep);
    if IsDefined(button) {
      list.Setup(owner, data, button);
    } else {
      list.Setup(owner, data);
    }
    return data;
  }

  // Chooses what a pane shows on open: the remembered SSF sort, else the SSF
  // equivalent of a vanilla mode that is no longer listed, else vanilla's.
  // Returns the sort id applied (0 = vanilla keeps its own).
  public static func Restore(pane: ref<SSFPane>, data: array<ref<DropdownItemData>>, button: ref<DropdownButtonController>) -> Int32 {
    let view: ref<BackpackDataView> = pane.GetItemView();
    if !IsDefined(view) {
      return 0;
    }
    let svc: ref<SSFService> = SSFService.Get();
    let s: ref<SSFSettings> = svc.GetSettings();
    let id: Int32 = 0;
    if s.rememberSort {
      id = svc.RememberedSort(pane.id);
    }
    if !SSFSortIds.IsSsf(id) {
      let vanilla: Int32 = EnumInt(view.GetSortMode());
      if !s.keepVanillaSorts && SSFSortIds.IsReplacedVanilla(vanilla) {
        id = SSFSortIds.FromVanilla(vanilla);
      }
    }
    if !SSFSortIds.IsSsf(id) {
      return 0;
    }
    let entry: ref<DropdownItemData> = SSFSortMenu.Find(data, id);
    if IsDefined(entry) && IsDefined(button) {
      button.SetData(entry);
    }
    pane.SetSortId(id, false);
    pane.ApplySort();
    return id;
  }
}

// Labels of SSF entries, in the open list and on the closed button. These
// two wraps run for every dropdown of the game: SSF entries exist only after
// an adapter armed the service, so anything else returns after vanilla.
@wrapMethod(DropdownElementController)
public final func Setup(data: ref<DropdownItemData>) {
  wrappedMethod(data);
  let svc: ref<SSFService> = SSFService.Get();
  if !IsDefined(svc) || !svc.IsArmed() {
    return;
  }
  let id: Int32 = SSFSortMenu.IdOf(data);
  if SSFSortIds.IsSsf(id) {
    inkTextRef.SetText(this.m_text, SSFSortMenu.Label(id));
  }
}

@wrapMethod(DropdownButtonController)
public final func SetData(data: ref<DropdownItemData>) {
  wrappedMethod(data);
  let svc: ref<SSFService> = SSFService.Get();
  if !IsDefined(svc) || !svc.IsArmed() {
    return;
  }
  let id: Int32 = SSFSortMenu.IdOf(data);
  if SSFSortIds.IsSsf(id) {
    inkTextRef.SetText(this.m_label, SSFSortMenu.Label(id));
  }
}
