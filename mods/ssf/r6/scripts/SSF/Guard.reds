// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Hotkey guard for the menus around SSF's screens (DESIGN.md §3.3). Codeware's
// text input does not consume key events, so while an SSF search box has
// focus (or the filters are open) these handlers return early:
//   - hub hotkeys: map, crafting, journal, inventory, perks, close hub
//   - hub "back" (Esc / right mouse) and the 1 / 3 tab switch
//   - vendor and stash hub: tab switch and "back"
// Every hook is a @wrapMethod that calls vanilla unchanged when SSF is not
// capturing input. Keys that the game handles natively before any script
// cannot be blocked this way (risk R1, see README "Known limits").

module SortSearchFilter

@wrapMethod(MenuScenario_HubMenu)
protected cb func OnCloseHubMenuRequest() -> Bool {
  if SSFGuardHotkey("close hub") {
    return false;
  }
  return wrappedMethod();
}

@wrapMethod(MenuScenario_HubMenu)
protected cb func OnHotkeySwitchToMap() -> Bool {
  if SSFGuardHotkey("map") {
    return false;
  }
  return wrappedMethod();
}

@wrapMethod(MenuScenario_HubMenu)
protected cb func OnHotkeySwitchToCrafting() -> Bool {
  if SSFGuardHotkey("crafting") {
    return false;
  }
  return wrappedMethod();
}

@wrapMethod(MenuScenario_HubMenu)
protected cb func OnHotkeySwitchToJournal() -> Bool {
  if SSFGuardHotkey("journal") {
    return false;
  }
  return wrappedMethod();
}

@wrapMethod(MenuScenario_HubMenu)
protected cb func OnHotkeySwitchToInventory() -> Bool {
  if SSFGuardHotkey("inventory") {
    return false;
  }
  return wrappedMethod();
}

@wrapMethod(MenuScenario_HubMenu)
protected cb func OnHotkeySwitchToPerks() -> Bool {
  if SSFGuardHotkey("perks") {
    return false;
  }
  return wrappedMethod();
}

@wrapMethod(MenuScenario_Vendor)
protected cb func OnCloseHubMenuRequest() -> Bool {
  if SSFGuardHotkey("close vendor") {
    return false;
  }
  return wrappedMethod();
}

@wrapMethod(MenuScenario_Storage)
protected cb func OnCloseHubMenuRequest() -> Bool {
  if SSFGuardHotkey("close stash") {
    return false;
  }
  return wrappedMethod();
}

@wrapMethod(MenuHubGameController)
protected cb func OnButtonRelease(evt: ref<inkPointerEvent>) -> Bool {
  if SSFGuardPointer(evt, "hub") {
    return false;
  }
  return wrappedMethod(evt);
}

@wrapMethod(SubMenuPanelLogicController)
protected cb func OnButtonPressed(evt: ref<inkPointerEvent>) -> Bool {
  if SSFGuardPress(evt, "hub tabs") {
    return false;
  }
  return wrappedMethod(evt);
}

@wrapMethod(VendorHubMenuGameController)
protected cb func OnButtonRelease(evt: ref<inkPointerEvent>) -> Bool {
  if SSFGuardPointer(evt, "vendor hub") {
    return false;
  }
  return wrappedMethod(evt);
}
