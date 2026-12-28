// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Backpack test (0.1.13, issue #187): dummy filter buttons, to test a crowded
// backpack toolbar. They are requested inside RefreshFilterButtons, the same
// way vanilla requests its own, so a mod that counts m_filterSpawnRequests
// afterwards counts them like real buttons, whatever the wrap order. A dummy
// behaves like "All items" and is never preselected. With the setting at 0
// only the original runs. Nothing is saved and no items are added.

module CPDiag

@wrapMethod(BackpackMainGameController)
private final func RefreshFilterButtons(const filters: script_ref<[ItemFilterCategory]>) -> Void {
  wrappedMethod(filters);
  if !IsDefined(this.m_player) {
    return;
  }
  let sys: ref<CPDiagSystem> = CPDiagSystem.Get(this.m_player.GetGame());
  if !IsDefined(sys) {
    return;
  }
  let extra: Int32 = Clamp(sys.ExtraBackpackFilters(), 0, 6);
  if extra <= 0 {
    return;
  }
  let real: Int32 = ArraySize(this.m_filterSpawnRequests);
  let i: Int32 = 0;
  while i < extra {
    let callbackData: ref<BackpackFilterButtonSpawnedCallbackData> = new BackpackFilterButtonSpawnedCallbackData();
    callbackData.category = ItemFilterCategory.AllItems;
    // Matches no filter type, so OnFilterButtonSpawned never activates a dummy.
    callbackData.savedFilter = -2;
    ArrayPush(this.m_filterSpawnRequests, this.AsyncSpawnFromLocal(inkWidgetRef.Get(this.m_filterButtonsGrid), n"backpackFilterButtonItem", this, n"OnFilterButtonSpawned", callbackData));
    i += 1;
  }
  sys.WriteTraceLine("backpack filter buttons: real " + IntToString(real) + ", extra " + IntToString(extra));
}
