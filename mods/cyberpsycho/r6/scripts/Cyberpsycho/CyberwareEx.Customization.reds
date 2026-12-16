// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// v0.1.7: raises Cyberware-EX's slot maxima for four body parts through its
// documented customization module (soft dependency, Cyberware-EX 1.7.2):
// when a module "CyberwareEx.Customization" with a class UserConfig exists,
// Cyberware-EX reads its slot maxima, prices and modes from there
// (OverrideConfig.SlotOverrides -> UserConfig.SlotOverrides). Its own classes
// cannot be wrapped from another mod (redscript INVALID_ANN_USE), so this is
// the supported way.
//
// Everything is Cyberware-EX's own default (taken from its DefaultConfig /
// OverrideConfig at run time, nothing copied) except the maxima in
// CPSlots.RaisedMax: frontal cortex 9 (v0.1.9; 8 in v0.1.7), skeleton 8
// (v0.2.13, issue #90; 7 before), integumentary 7, circulatory 7 (owner
// requests 2026-12-13), nervous system 7 (v0.2.7, issue #39), hands 5
// (v0.2.13, issue #90). Without Cyberware-EX the class is
// not compiled and the module stays empty.
//
// Conflict: Cyberware-EX customization add-ons define the same class; with
// one of them installed the scripts do not compile. Install only one.

module CyberwareEx.Customization

@if(ModuleExists("CyberwareEx"))
import CyberwareEx.*
import Cyberpsycho.*

@if(ModuleExists("CyberwareEx"))
public abstract class UserConfig {
  public static func SlotOverrides() -> array<OverrideArea> {
    let areas: array<OverrideArea> = OverrideConfig.DefaultSlotOverrides();
    let i: Int32 = 0;
    while i < ArraySize(areas) {
      areas[i].maxSlots = CPSlots.RaisedMax(areas[i].areaType, areas[i].maxSlots);
      i += 1;
    }
    return areas;
  }

  public static func SlotExpansions() -> array<ExpansionArea> {
    return DefaultConfig.SlotExpansions();
  }

  public static func UpgradePrice() -> Int32 {
    return DefaultConfig.UpgradePrice();
  }

  public static func ResetPrice() -> Int32 {
    return DefaultConfig.ResetPrice();
  }

  public static func CombinedAbilityMode() -> Bool {
    return DefaultConfig.CombinedAbilityMode();
  }
}
