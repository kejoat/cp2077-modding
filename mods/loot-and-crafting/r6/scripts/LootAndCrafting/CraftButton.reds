// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// A blocked craft / upgrade button does not react to a hold (0.4.17, issue
// #152). Vanilla 2.50 / 2.51 bug: ProgressBarButton hides only the key icon of
// a blocked button. The icon's sibling, the key's own hold indicator (a cyan
// square the native inkInputDisplayController fills while the action
// craft_item is held), stays and shows up beside "BLOCKED". The button also
// plays the hold start and stop sounds without checking whether it is
// available. The craft itself was always refused.
//
// The crafting and the upgrade tab use the same ProgressBarButton class with
// the same widget names, so both are covered, for every key and the pad. The
// "Insufficient Components" message on a press stays: it says why.

module LootAndCrafting

// The hold start sound played for the current press, so its stop sound is due.
@addField(ProgressBarButton)
private let m_lacHoldSound: Bool;

// Shows the key's hold indicator only on a button that can be used. The
// holder contains the icon and the indicator the game spawns next to it.
@addMethod(ProgressBarButton)
private final func LACShowHoldIndicator(show: Bool) {
  let holder: wref<inkWidget> = this.GetWidget(n"textPanel/FastTravelInputDisplayController/HoldHolder");
  if IsDefined(holder) {
    holder.SetVisible(show);
    holder.SetOpacity(show ? 1.0 : 0.0);
  }
}

// Called on every selection and after every craft or upgrade.
@wrapMethod(ProgressBarButton)
public final func SetAvaibility(current: EProgressBarState) {
  let was: Bool = this.m_available;
  wrappedMethod(current);
  this.LACShowHoldIndicator(this.m_available);
  // The components ran out during a running hold: roll the fill back now
  // (a finished craft has already cleared it).
  if LACCraftFillStale(was, this.m_available, this.m_justFinished) {
    this.Reset();
  }
}

@wrapMethod(ProgressBarButton)
protected cb func OnPressButton(evt: ref<inkPointerEvent>) -> Bool {
  if evt.IsAction(n"craft_item") {
    this.m_lacHoldSound = this.m_available;
    if !this.m_available {
      return false;
    }
  }
  return wrappedMethod(evt);
}

@wrapMethod(ProgressBarButton)
protected cb func OnReleaseButton(evt: ref<inkPointerEvent>) -> Bool {
  if evt.IsAction(n"craft_item") {
    let sound: Bool = LACCraftReleaseSounds(this.m_available, this.m_lacHoldSound);
    this.m_lacHoldSound = false;
    if !sound {
      this.Reset();
      return false;
    }
  }
  return wrappedMethod(evt);
}

// Holding a recipe or item tile: vanilla keeps "the hold sound started" after
// the pointer left the tile and plays the stop sound again on the next
// release, also when the craft has become blocked since.
@wrapMethod(CraftingMainLogicController)
protected cb func OnHoverOutSelectedItem(evt: ref<inkPointerEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  if !this.m_isCraftable {
    this.m_firstClicked = false;
  }
  return result;
}
