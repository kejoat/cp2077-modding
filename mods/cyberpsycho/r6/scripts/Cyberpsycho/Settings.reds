// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Settings page (Mods > Cyberpsycho) through Mod Settings. Defaults follow the
// owner's decisions of 2026-12-12 (DESIGN.md, "Decisions"): OS 3 / Arms 2
// slots, insta-swap on (blocked in combat), quickslots on, healing items
// independent with their own charges, the two Overclock triggers "quickhack
// failed for lack of RAM" and "low RAM while healthy" on. Everything else is
// vanilla. Without Mod Settings installed these defaults apply.

module Cyberpsycho

enum CPSlotContent {
  Empty = 0,
  MaxDoc = 1,
  BounceBack = 2,
  BloodPump = 3,
  Grenades = 4,
  Sandevistan = 5,
  Berserk = 6,
  Overclock = 7,
  Launcher = 8,
}

enum CPChargeModel {
  Shared = 0,
  PerItem = 1,
}

public class CPSettings {
  // ---------------------------------------------------------------- Capacity
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware capacity")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Enabled")
  @runtimeProperty("ModSettings.description", "Replaces the vanilla capacity formula (24 at level 1, +3 per level) with the values below. Shards, perks, the Engineer skill and the capacity booster still add on top. Applied on load and right after a change; nothing is saved in the save game.")
  public let capacityEnabled: Bool = false;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware capacity")
  @runtimeProperty("ModSettings.displayName", "Capacity at level 1")
  @runtimeProperty("ModSettings.description", "Vanilla: 24. WARNING: a total above 450 goes past the engine's own capacity limit, which this mod raises; such values are untested by the game (bars, menus).")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "450")
  @runtimeProperty("ModSettings.step", "1")
  public let capacityAtLevel1: Int32 = 24;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware capacity")
  @runtimeProperty("ModSettings.displayName", "Capacity per level")
  @runtimeProperty("ModSettings.description", "Added for every level after level 1. Vanilla: 3. WARNING: totals above 450 exceed the vanilla engine cap (untested by the game).")
  @runtimeProperty("ModSettings.min", "0.0")
  @runtimeProperty("ModSettings.max", "10.0")
  @runtimeProperty("ModSettings.step", "0.5")
  public let capacityPerLevel: Float = 3.0;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware capacity")
  @runtimeProperty("ModSettings.displayName", "Extra capacity")
  @runtimeProperty("ModSettings.description", "A flat bonus on top. Vanilla: 0. WARNING: totals above 450 exceed the vanilla engine cap (untested by the game).")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "500")
  @runtimeProperty("ModSettings.step", "10")
  public let capacityBonus: Int32 = 0;

  // ---------------------------------------------------------------- Slots
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware slots (needs Cyberware-EX)")
  @runtimeProperty("ModSettings.category.order", "2")
  @runtimeProperty("ModSettings.displayName", "Enabled")
  @runtimeProperty("ModSettings.description", "Sets the number of cyberware slots per body part. Needs Cyberware-EX; without it these sliders do nothing (the slot repair below works without it). Lowering a count moves the cyberware from the removed slots to your inventory. Changes wait until you are out of combat. Buying slots at a ripperdoc is switched off while this is on. To uninstall, set every count to its minimum and load the save once.")
  public let slotsEnabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware slots (needs Cyberware-EX)")
  @runtimeProperty("ModSettings.displayName", "Operating system")
  @runtimeProperty("ModSettings.description", "Vanilla: 1. 3 lets you run a cyberdeck, a Sandevistan and a Berserk at the same time (one of each type).")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "4")
  @runtimeProperty("ModSettings.step", "1")
  public let slotsOS: Int32 = 3;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware slots (needs Cyberware-EX)")
  @runtimeProperty("ModSettings.displayName", "Arms")
  @runtimeProperty("ModSettings.description", "Vanilla: 1. 2 lets you carry a Projectile Launcher and a melee arm (Mantis Blades, Gorilla Arms or Monowire) together.")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "4")
  @runtimeProperty("ModSettings.step", "1")
  public let slotsArms: Int32 = 2;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware slots (needs Cyberware-EX)")
  @runtimeProperty("ModSettings.displayName", "Frontal cortex")
  @runtimeProperty("ModSettings.description", "Vanilla: 3.")
  @runtimeProperty("ModSettings.min", "3")
  @runtimeProperty("ModSettings.max", "6")
  @runtimeProperty("ModSettings.step", "1")
  public let slotsFrontal: Int32 = 3;

  // No eyes/face slider (v0.1.3, owner decision): the face area holds one
  // optics item plus the quest-gated mask slot, so extra slots are pointless.
  // It always stays vanilla; the slot pass only cuts slots an older version
  // added (CPSlots.Setting returns 0 for it, like the immune system). A value
  // saved by Mod Settings for the old "slotsEyes" field is simply ignored.

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware slots (needs Cyberware-EX)")
  @runtimeProperty("ModSettings.displayName", "Circulatory system")
  @runtimeProperty("ModSettings.description", "Vanilla: 3.")
  @runtimeProperty("ModSettings.min", "3")
  @runtimeProperty("ModSettings.max", "6")
  @runtimeProperty("ModSettings.step", "1")
  public let slotsCardio: Int32 = 3;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware slots (needs Cyberware-EX)")
  @runtimeProperty("ModSettings.displayName", "Nervous system")
  @runtimeProperty("ModSettings.description", "Vanilla: 3.")
  @runtimeProperty("ModSettings.min", "3")
  @runtimeProperty("ModSettings.max", "6")
  @runtimeProperty("ModSettings.step", "1")
  public let slotsNervous: Int32 = 3;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware slots (needs Cyberware-EX)")
  @runtimeProperty("ModSettings.displayName", "Integumentary system")
  @runtimeProperty("ModSettings.description", "Vanilla: 3.")
  @runtimeProperty("ModSettings.min", "3")
  @runtimeProperty("ModSettings.max", "6")
  @runtimeProperty("ModSettings.step", "1")
  public let slotsIntegumentary: Int32 = 3;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware slots (needs Cyberware-EX)")
  @runtimeProperty("ModSettings.displayName", "Skeleton")
  @runtimeProperty("ModSettings.description", "Vanilla: 3 (the third needs a perk in vanilla; with Cyberware-EX it is always open).")
  @runtimeProperty("ModSettings.min", "3")
  @runtimeProperty("ModSettings.max", "6")
  @runtimeProperty("ModSettings.step", "1")
  public let slotsSkeleton: Int32 = 3;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware slots (needs Cyberware-EX)")
  @runtimeProperty("ModSettings.displayName", "Hands")
  @runtimeProperty("ModSettings.description", "Vanilla: 2 (the second needs a perk in vanilla; with Cyberware-EX it is always open).")
  @runtimeProperty("ModSettings.min", "2")
  @runtimeProperty("ModSettings.max", "4")
  @runtimeProperty("ModSettings.step", "1")
  public let slotsHands: Int32 = 2;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware slots (needs Cyberware-EX)")
  @runtimeProperty("ModSettings.displayName", "Legs")
  @runtimeProperty("ModSettings.description", "Vanilla: 1.")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "4")
  @runtimeProperty("ModSettings.step", "1")
  public let slotsLegs: Int32 = 1;

  // ---------------------------------------------------------------- Slot repair
  // A persistent mode, not a one-shot button (Mod Settings has no buttons,
  // and values must not be written back from settings callbacks, issue #20).
  // Repairing a clean save changes nothing, so it can stay on.
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware slot repair (old saves)")
  @runtimeProperty("ModSettings.category.order", "3")
  @runtimeProperty("ModSettings.displayName", "Repair cyberware slots")
  @runtimeProperty("ModSettings.description", "For saves that still carry extra slots from a slot mod that is no longer installed (for example Cyberware-EX): those slots show in the Cyberware screen but do not work. Vanilla counts: every body part goes back to its vanilla number of slots; cyberware in the removed slots moves to your inventory. Current settings: with Cyberware-EX the slot counts above, without it the same as Vanilla counts. Works without Cyberware-EX. Runs a few seconds after loading or after you close the menu, never in combat or in a menu. Locked quest cyberware keeps its slot and is reported. A clean save is left alone, so this can stay on. Before uninstalling a slot mod, choose Vanilla counts and load the save once.")
  @runtimeProperty("ModSettings.displayValues.Off", "Off")
  @runtimeProperty("ModSettings.displayValues.Vanilla", "Vanilla counts")
  @runtimeProperty("ModSettings.displayValues.CurrentSettings", "Current settings")
  public let slotRepair: CPSlotRepair = CPSlotRepair.Off;

  // ---------------------------------------------------------------- Cyberware screen (v0.1.6)
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware screen")
  @runtimeProperty("ModSettings.category.order", "4")
  @runtimeProperty("ModSettings.displayName", "Compact layout")
  @runtimeProperty("ModSettings.description", "Rearranges the body parts on the Cyberware screen (ripperdoc and inventory) so that many slots fit: face slots beside the head, legs at the bottom behind the body, rows of about 4 to 5 slots beside the body and wider rows at the bottom. A body part with more slots than its row holds continues in a second row with the same label. Off: the layout of the game (or of Cyberware-EX). Takes effect the next time the screen opens.")
  public let compactLayout: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware screen")
  @runtimeProperty("ModSettings.displayName", "Faceplate slot")
  @runtimeProperty("ModSettings.description", "Opens the second face slot that a Phantom Liberty quest normally unlocks, for the Behavioral Imprint-synced Faceplate. Face slot 1 then takes optics only and slot 2 the faceplate only. The quest's own progress is not changed. Off: a faceplate in slot 2 goes back to your inventory (unless the quest has unlocked the slot). Applied a few seconds after closing the menu, out of combat. Turn it off before uninstalling the mod.")
  public let faceplateSlot: Bool = false;

  // ---------------------------------------------------------------- Insta-swap
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Insta-swap")
  @runtimeProperty("ModSettings.category.order", "5")
  @runtimeProperty("ModSettings.displayName", "Equip cyberware anywhere")
  @runtimeProperty("ModSettings.description", "Equip, swap and unequip cyberware for free in the Cyberware tab of the inventory, without a ripperdoc. Blocked while you are in combat. Capacity, level and perk requirements stay. Buying, selling and upgrading still need a ripperdoc.")
  public let equipAnywhere: Bool = true;

  // ---------------------------------------------------------------- Quickslots
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.category.order", "6")
  @runtimeProperty("ModSettings.displayName", "Enabled")
  @runtimeProperty("ModSettings.description", "Eight extra keys (needs Input Loader). A healing slot uses that item directly (it is put into the healing hotkey first). A grenade slot picks the next grenade type you own for the grenade key (hold the key for the previous one); throw with the normal grenade key. Ability slots trigger a Sandevistan, Berserk or Overclock you have installed. The launcher slot puts your Projectile Launcher on the grenade key. Keyboard only.")
  public let quickslotsEnabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Show messages")
  @runtimeProperty("ModSettings.description", "Short on-screen messages: new grenade type, recharge time left, missing item.")
  public let quickslotMessages: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Slot 1")
  @runtimeProperty("ModSettings.displayValues.Empty", "Empty")
  @runtimeProperty("ModSettings.displayValues.MaxDoc", "MaxDoc")
  @runtimeProperty("ModSettings.displayValues.BounceBack", "Bounce Back")
  @runtimeProperty("ModSettings.displayValues.BloodPump", "Blood Pump")
  @runtimeProperty("ModSettings.displayValues.Grenades", "Grenades (cycle)")
  @runtimeProperty("ModSettings.displayValues.Sandevistan", "Sandevistan")
  @runtimeProperty("ModSettings.displayValues.Berserk", "Berserk")
  @runtimeProperty("ModSettings.displayValues.Overclock", "Overclock")
  @runtimeProperty("ModSettings.displayValues.Launcher", "Projectile Launcher")
  public let slot1Content: CPSlotContent = CPSlotContent.MaxDoc;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Slot 1 key")
  public let cyberpsychoQS1Key: EInputKey = EInputKey.IK_F1;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Slot 2")
  @runtimeProperty("ModSettings.displayValues.Empty", "Empty")
  @runtimeProperty("ModSettings.displayValues.MaxDoc", "MaxDoc")
  @runtimeProperty("ModSettings.displayValues.BounceBack", "Bounce Back")
  @runtimeProperty("ModSettings.displayValues.BloodPump", "Blood Pump")
  @runtimeProperty("ModSettings.displayValues.Grenades", "Grenades (cycle)")
  @runtimeProperty("ModSettings.displayValues.Sandevistan", "Sandevistan")
  @runtimeProperty("ModSettings.displayValues.Berserk", "Berserk")
  @runtimeProperty("ModSettings.displayValues.Overclock", "Overclock")
  @runtimeProperty("ModSettings.displayValues.Launcher", "Projectile Launcher")
  public let slot2Content: CPSlotContent = CPSlotContent.BounceBack;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Slot 2 key")
  public let cyberpsychoQS2Key: EInputKey = EInputKey.IK_F2;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Slot 3")
  @runtimeProperty("ModSettings.displayValues.Empty", "Empty")
  @runtimeProperty("ModSettings.displayValues.MaxDoc", "MaxDoc")
  @runtimeProperty("ModSettings.displayValues.BounceBack", "Bounce Back")
  @runtimeProperty("ModSettings.displayValues.BloodPump", "Blood Pump")
  @runtimeProperty("ModSettings.displayValues.Grenades", "Grenades (cycle)")
  @runtimeProperty("ModSettings.displayValues.Sandevistan", "Sandevistan")
  @runtimeProperty("ModSettings.displayValues.Berserk", "Berserk")
  @runtimeProperty("ModSettings.displayValues.Overclock", "Overclock")
  @runtimeProperty("ModSettings.displayValues.Launcher", "Projectile Launcher")
  public let slot3Content: CPSlotContent = CPSlotContent.BloodPump;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Slot 3 key")
  public let cyberpsychoQS3Key: EInputKey = EInputKey.IK_F3;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Slot 4")
  @runtimeProperty("ModSettings.displayValues.Empty", "Empty")
  @runtimeProperty("ModSettings.displayValues.MaxDoc", "MaxDoc")
  @runtimeProperty("ModSettings.displayValues.BounceBack", "Bounce Back")
  @runtimeProperty("ModSettings.displayValues.BloodPump", "Blood Pump")
  @runtimeProperty("ModSettings.displayValues.Grenades", "Grenades (cycle)")
  @runtimeProperty("ModSettings.displayValues.Sandevistan", "Sandevistan")
  @runtimeProperty("ModSettings.displayValues.Berserk", "Berserk")
  @runtimeProperty("ModSettings.displayValues.Overclock", "Overclock")
  @runtimeProperty("ModSettings.displayValues.Launcher", "Projectile Launcher")
  public let slot4Content: CPSlotContent = CPSlotContent.Grenades;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Slot 4 key")
  public let cyberpsychoQS4Key: EInputKey = EInputKey.IK_F4;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Slot 5")
  @runtimeProperty("ModSettings.displayValues.Empty", "Empty")
  @runtimeProperty("ModSettings.displayValues.MaxDoc", "MaxDoc")
  @runtimeProperty("ModSettings.displayValues.BounceBack", "Bounce Back")
  @runtimeProperty("ModSettings.displayValues.BloodPump", "Blood Pump")
  @runtimeProperty("ModSettings.displayValues.Grenades", "Grenades (cycle)")
  @runtimeProperty("ModSettings.displayValues.Sandevistan", "Sandevistan")
  @runtimeProperty("ModSettings.displayValues.Berserk", "Berserk")
  @runtimeProperty("ModSettings.displayValues.Overclock", "Overclock")
  @runtimeProperty("ModSettings.displayValues.Launcher", "Projectile Launcher")
  public let slot5Content: CPSlotContent = CPSlotContent.Sandevistan;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Slot 5 key")
  public let cyberpsychoQS5Key: EInputKey = EInputKey.IK_F6;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Slot 6")
  @runtimeProperty("ModSettings.displayValues.Empty", "Empty")
  @runtimeProperty("ModSettings.displayValues.MaxDoc", "MaxDoc")
  @runtimeProperty("ModSettings.displayValues.BounceBack", "Bounce Back")
  @runtimeProperty("ModSettings.displayValues.BloodPump", "Blood Pump")
  @runtimeProperty("ModSettings.displayValues.Grenades", "Grenades (cycle)")
  @runtimeProperty("ModSettings.displayValues.Sandevistan", "Sandevistan")
  @runtimeProperty("ModSettings.displayValues.Berserk", "Berserk")
  @runtimeProperty("ModSettings.displayValues.Overclock", "Overclock")
  @runtimeProperty("ModSettings.displayValues.Launcher", "Projectile Launcher")
  public let slot6Content: CPSlotContent = CPSlotContent.Berserk;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Slot 6 key")
  public let cyberpsychoQS6Key: EInputKey = EInputKey.IK_F7;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Slot 7")
  @runtimeProperty("ModSettings.displayValues.Empty", "Empty")
  @runtimeProperty("ModSettings.displayValues.MaxDoc", "MaxDoc")
  @runtimeProperty("ModSettings.displayValues.BounceBack", "Bounce Back")
  @runtimeProperty("ModSettings.displayValues.BloodPump", "Blood Pump")
  @runtimeProperty("ModSettings.displayValues.Grenades", "Grenades (cycle)")
  @runtimeProperty("ModSettings.displayValues.Sandevistan", "Sandevistan")
  @runtimeProperty("ModSettings.displayValues.Berserk", "Berserk")
  @runtimeProperty("ModSettings.displayValues.Overclock", "Overclock")
  @runtimeProperty("ModSettings.displayValues.Launcher", "Projectile Launcher")
  public let slot7Content: CPSlotContent = CPSlotContent.Overclock;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Slot 7 key")
  public let cyberpsychoQS7Key: EInputKey = EInputKey.IK_F8;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Slot 8")
  @runtimeProperty("ModSettings.displayValues.Empty", "Empty")
  @runtimeProperty("ModSettings.displayValues.MaxDoc", "MaxDoc")
  @runtimeProperty("ModSettings.displayValues.BounceBack", "Bounce Back")
  @runtimeProperty("ModSettings.displayValues.BloodPump", "Blood Pump")
  @runtimeProperty("ModSettings.displayValues.Grenades", "Grenades (cycle)")
  @runtimeProperty("ModSettings.displayValues.Sandevistan", "Sandevistan")
  @runtimeProperty("ModSettings.displayValues.Berserk", "Berserk")
  @runtimeProperty("ModSettings.displayValues.Overclock", "Overclock")
  @runtimeProperty("ModSettings.displayValues.Launcher", "Projectile Launcher")
  public let slot8Content: CPSlotContent = CPSlotContent.Launcher;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Slot 8 key")
  public let cyberpsychoQS8Key: EInputKey = EInputKey.IK_F10;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Healing slot puts the old item back")
  @runtimeProperty("ModSettings.description", "After a healing slot was used, the item that was in the healing hotkey before goes back there.")
  public let healRestorePrevious: Bool = true;

  // ---------------------------------------------------------------- Healing
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Healing items")
  @runtimeProperty("ModSettings.category.order", "7")
  @runtimeProperty("ModSettings.displayName", "No mutual cancel")
  @runtimeProperty("ModSettings.description", "Vanilla: using a MaxDoc, Bounce Back or Blood Pump ends the effect of the others (a running Bounce Back regeneration stops). On: each keeps running.")
  public let healNoCancel: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Healing items")
  @runtimeProperty("ModSettings.displayName", "Regeneration survives swaps")
  @runtimeProperty("ModSettings.description", "Vanilla: a running Bounce Back or Blood Pump regeneration reads its strength from the item in the healing hotkey, so swapping the item weakens or stops it. On: the strength at the moment of use is kept until the effect ends.")
  public let healKeepRegenOnSwap: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Healing items")
  @runtimeProperty("ModSettings.displayName", "Overlapping regenerations")
  @runtimeProperty("ModSettings.description", "Vanilla: when one health regeneration ends, it resets regeneration to the base value even if another one is still running. On: the other one continues.")
  public let healStackRegen: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Healing items")
  @runtimeProperty("ModSettings.displayName", "Charges")
  @runtimeProperty("ModSettings.description", "Shared: vanilla, all healing items use one pool of charges. Per item: MaxDoc, Bounce Back and Blood Pump each have their own charges and recharge time (below); the charge display shows the item in the healing hotkey. In this mode perks and cyberware that change the number of charges or the recharge speed have no effect.")
  @runtimeProperty("ModSettings.displayValues.Shared", "Shared (vanilla)")
  @runtimeProperty("ModSettings.displayValues.PerItem", "Per item")
  public let healChargeModel: CPChargeModel = CPChargeModel.PerItem;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Healing items")
  @runtimeProperty("ModSettings.displayName", "MaxDoc charges")
  @runtimeProperty("ModSettings.description", "Per item mode only. Vanilla shared pool: 2.")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "6")
  @runtimeProperty("ModSettings.step", "1")
  public let maxDocCharges: Int32 = 2;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Healing items")
  @runtimeProperty("ModSettings.displayName", "MaxDoc recharge time (s)")
  @runtimeProperty("ModSettings.description", "Seconds per charge, per item mode only. Vanilla: 28.")
  @runtimeProperty("ModSettings.min", "5.0")
  @runtimeProperty("ModSettings.max", "120.0")
  @runtimeProperty("ModSettings.step", "1.0")
  public let maxDocRecharge: Float = 28.0;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Healing items")
  @runtimeProperty("ModSettings.displayName", "Bounce Back charges")
  @runtimeProperty("ModSettings.description", "Per item mode only. Vanilla shared pool: 2.")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "6")
  @runtimeProperty("ModSettings.step", "1")
  public let bounceBackCharges: Int32 = 2;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Healing items")
  @runtimeProperty("ModSettings.displayName", "Bounce Back recharge time (s)")
  @runtimeProperty("ModSettings.description", "Seconds per charge, per item mode only. Vanilla: 28.")
  @runtimeProperty("ModSettings.min", "5.0")
  @runtimeProperty("ModSettings.max", "120.0")
  @runtimeProperty("ModSettings.step", "1.0")
  public let bounceBackRecharge: Float = 28.0;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Healing items")
  @runtimeProperty("ModSettings.displayName", "Blood Pump charges")
  @runtimeProperty("ModSettings.description", "Per item mode only. Vanilla shared pool: 2.")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "6")
  @runtimeProperty("ModSettings.step", "1")
  public let bloodPumpCharges: Int32 = 2;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Healing items")
  @runtimeProperty("ModSettings.displayName", "Blood Pump recharge time (s)")
  @runtimeProperty("ModSettings.description", "Seconds per charge, per item mode only. Vanilla: 28.")
  @runtimeProperty("ModSettings.min", "5.0")
  @runtimeProperty("ModSettings.max", "120.0")
  @runtimeProperty("ModSettings.step", "1.0")
  public let bloodPumpRecharge: Float = 28.0;

  // ---------------------------------------------------------------- Berserk
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Automatic Berserk")
  @runtimeProperty("ModSettings.category.order", "8")
  @runtimeProperty("ModSettings.displayName", "Low health trigger")
  @runtimeProperty("ModSettings.description", "Starts an installed Berserk in combat when your health drops to the threshold and the Berserk is charged. Fires once, then waits until health is back above the re-arm value (or the fight ends). Not in vehicles or scenes.")
  public let autoBerserk: Bool = false;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Automatic Berserk")
  @runtimeProperty("ModSettings.displayName", "Health threshold (%)")
  @runtimeProperty("ModSettings.min", "5")
  @runtimeProperty("ModSettings.max", "90")
  @runtimeProperty("ModSettings.step", "5")
  public let berserkHealthBelow: Int32 = 30;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Automatic Berserk")
  @runtimeProperty("ModSettings.displayName", "Re-arm above health (%)")
  @runtimeProperty("ModSettings.description", "Raised automatically to at least the threshold + 5.")
  @runtimeProperty("ModSettings.min", "10")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  public let berserkRearmAbove: Int32 = 50;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Automatic Berserk")
  @runtimeProperty("ModSettings.displayName", "Minimum time between starts (s)")
  @runtimeProperty("ModSettings.min", "0.0")
  @runtimeProperty("ModSettings.max", "120.0")
  @runtimeProperty("ModSettings.step", "1.0")
  public let berserkMinInterval: Float = 10.0;

  // ---------------------------------------------------------------- Overclock
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Automatic Overclock")
  @runtimeProperty("ModSettings.category.order", "9")
  @runtimeProperty("ModSettings.displayName", "Quickhack failed for lack of RAM")
  @runtimeProperty("ModSettings.description", "When you pick a quickhack that you cannot afford, Overclock starts so you can upload it again (paid with health). Needs the Overclock perk. Never starts during Berserk.")
  public let overclockOnDeniedHack: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Automatic Overclock")
  @runtimeProperty("ModSettings.displayName", "Low RAM while healthy")
  @runtimeProperty("ModSettings.description", "In combat: starts Overclock when RAM is at or below the RAM threshold and health is at or above the health threshold. Re-arms when RAM is back above the re-arm value.")
  public let overclockOnRamLow: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Automatic Overclock")
  @runtimeProperty("ModSettings.displayName", "RAM threshold (%)")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  public let overclockRamBelow: Int32 = 20;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Automatic Overclock")
  @runtimeProperty("ModSettings.displayName", "Health threshold (%)")
  @runtimeProperty("ModSettings.description", "Minimum health for the low-RAM triggers (Overclock pays missing RAM with health).")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  public let overclockMinHealth: Int32 = 60;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Automatic Overclock")
  @runtimeProperty("ModSettings.displayName", "Re-arm above RAM (%)")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  public let overclockRearmRamAbove: Int32 = 50;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Automatic Overclock")
  @runtimeProperty("ModSettings.displayName", "Low RAM with many enemies")
  @runtimeProperty("ModSettings.description", "In combat: starts Overclock when RAM is at or below the crowd RAM threshold, health is at or above the health threshold and at least the given number of enemies is fighting you.")
  public let overclockOnCrowd: Bool = false;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Automatic Overclock")
  @runtimeProperty("ModSettings.displayName", "Crowd RAM threshold (%)")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  public let overclockCrowdRamBelow: Int32 = 40;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Automatic Overclock")
  @runtimeProperty("ModSettings.displayName", "Crowd size")
  @runtimeProperty("ModSettings.min", "2")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "1")
  public let overclockCrowdEnemies: Int32 = 3;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Automatic Overclock")
  @runtimeProperty("ModSettings.displayName", "Auto-cancel at low health")
  @runtimeProperty("ModSettings.description", "Ends a running Overclock (started by you or by this mod) when health drops below the cancel threshold, so health payments cannot take you lower.")
  public let overclockAutoCancel: Bool = false;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Automatic Overclock")
  @runtimeProperty("ModSettings.displayName", "Cancel below health (%)")
  @runtimeProperty("ModSettings.min", "5")
  @runtimeProperty("ModSettings.max", "90")
  @runtimeProperty("ModSettings.step", "5")
  public let overclockCancelBelowHealth: Int32 = 25;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Automatic Overclock")
  @runtimeProperty("ModSettings.displayName", "Minimum time between starts (s)")
  @runtimeProperty("ModSettings.description", "Anti-spam interval shared by all Overclock triggers.")
  @runtimeProperty("ModSettings.min", "0.0")
  @runtimeProperty("ModSettings.max", "120.0")
  @runtimeProperty("ModSettings.step", "1.0")
  public let overclockMinInterval: Float = 15.0;

  // ---------------------------------------------------------------- Debug
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Debug")
  @runtimeProperty("ModSettings.category.order", "10")
  @runtimeProperty("ModSettings.displayName", "Debug log")
  @runtimeProperty("ModSettings.description", "Verbose log for bug reports: capacity values, slot changes, quickslot actions, healing charges, trigger decisions.")
  public let debugLog: Bool = false;

  public static func Create() -> ref<CPSettings> {
    let s: ref<CPSettings> = new CPSettings();
    CPRegisterSettings(s);
    return s;
  }

  public func Release() {
    CPUnregisterSettings(this);
  }

  // Snapshots of this mod's own values (issue #23): Mod Settings calls every
  // mod's change listener whenever any mod saves, so the listener compares
  // these and only flags work when something of ours changed. Every field
  // above is in exactly one of the two (checked by the Python tests).
  public func SlotSnapshot() -> String {
    return CPSnapB(this.slotsEnabled) + CPSnapI(this.slotsOS) + CPSnapI(this.slotsArms)
      + CPSnapI(this.slotsFrontal) + CPSnapI(this.slotsCardio)
      + CPSnapI(this.slotsNervous) + CPSnapI(this.slotsIntegumentary) + CPSnapI(this.slotsSkeleton)
      + CPSnapI(this.slotsHands) + CPSnapI(this.slotsLegs) + CPSnapI(EnumInt(this.slotRepair))
      + CPSnapB(this.faceplateSlot);
  }

  public func Snapshot() -> String {
    let s: String = CPSnapB(this.capacityEnabled) + CPSnapI(this.capacityAtLevel1) + CPSnapF(this.capacityPerLevel)
      + CPSnapI(this.capacityBonus) + CPSnapB(this.compactLayout) + CPSnapB(this.equipAnywhere) + CPSnapB(this.quickslotsEnabled)
      + CPSnapB(this.quickslotMessages);
    s += CPSnapI(EnumInt(this.slot1Content)) + CPSnapI(EnumInt(this.cyberpsychoQS1Key))
      + CPSnapI(EnumInt(this.slot2Content)) + CPSnapI(EnumInt(this.cyberpsychoQS2Key))
      + CPSnapI(EnumInt(this.slot3Content)) + CPSnapI(EnumInt(this.cyberpsychoQS3Key))
      + CPSnapI(EnumInt(this.slot4Content)) + CPSnapI(EnumInt(this.cyberpsychoQS4Key))
      + CPSnapI(EnumInt(this.slot5Content)) + CPSnapI(EnumInt(this.cyberpsychoQS5Key))
      + CPSnapI(EnumInt(this.slot6Content)) + CPSnapI(EnumInt(this.cyberpsychoQS6Key))
      + CPSnapI(EnumInt(this.slot7Content)) + CPSnapI(EnumInt(this.cyberpsychoQS7Key))
      + CPSnapI(EnumInt(this.slot8Content)) + CPSnapI(EnumInt(this.cyberpsychoQS8Key));
    s += CPSnapB(this.healRestorePrevious) + CPSnapB(this.healNoCancel) + CPSnapB(this.healKeepRegenOnSwap)
      + CPSnapB(this.healStackRegen) + CPSnapI(EnumInt(this.healChargeModel))
      + CPSnapI(this.maxDocCharges) + CPSnapF(this.maxDocRecharge)
      + CPSnapI(this.bounceBackCharges) + CPSnapF(this.bounceBackRecharge)
      + CPSnapI(this.bloodPumpCharges) + CPSnapF(this.bloodPumpRecharge);
    s += CPSnapB(this.autoBerserk) + CPSnapI(this.berserkHealthBelow) + CPSnapI(this.berserkRearmAbove)
      + CPSnapF(this.berserkMinInterval) + CPSnapB(this.overclockOnDeniedHack) + CPSnapB(this.overclockOnRamLow)
      + CPSnapI(this.overclockRamBelow) + CPSnapI(this.overclockMinHealth) + CPSnapI(this.overclockRearmRamAbove)
      + CPSnapB(this.overclockOnCrowd) + CPSnapI(this.overclockCrowdRamBelow) + CPSnapI(this.overclockCrowdEnemies)
      + CPSnapB(this.overclockAutoCancel) + CPSnapI(this.overclockCancelBelowHealth)
      + CPSnapF(this.overclockMinInterval) + CPSnapB(this.debugLog);
    return s;
  }

  public func SlotContent(index: Int32) -> CPSlotContent {
    switch index {
      case 0: return this.slot1Content;
      case 1: return this.slot2Content;
      case 2: return this.slot3Content;
      case 3: return this.slot4Content;
      case 4: return this.slot5Content;
      case 5: return this.slot6Content;
      case 6: return this.slot7Content;
      case 7: return this.slot8Content;
      default: return CPSlotContent.Empty;
    }
  }

  public func IsPerItemCharges() -> Bool {
    return Equals(this.healChargeModel, CPChargeModel.PerItem);
  }

  // kind: CPHealKind as Int32 (0 MaxDoc, 1 Bounce Back, 2 Blood Pump)
  public func HealMaxCharges(kind: Int32) -> Float {
    switch kind {
      case 0: return Cast<Float>(this.maxDocCharges);
      case 1: return Cast<Float>(this.bounceBackCharges);
      case 2: return Cast<Float>(this.bloodPumpCharges);
      default: return 2.0;
    }
  }

  public func HealRecharge(kind: Int32) -> Float {
    switch kind {
      case 0: return this.maxDocRecharge;
      case 1: return this.bounceBackRecharge;
      case 2: return this.bloodPumpRecharge;
      default: return 28.0;
    }
  }
}

public func CPSnapB(v: Bool) -> String {
  return v ? "1," : "0,";
}

public func CPSnapI(v: Int32) -> String {
  return IntToString(v) + ",";
}

public func CPSnapF(v: Float) -> String {
  return FloatToString(v) + ",";
}

// Mod Settings is optional: these compile to no-ops without it.
@if(ModuleExists("ModSettingsModule"))
public func CPRegisterSettings(s: ref<CPSettings>) {
  ModSettings.RegisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func CPRegisterSettings(s: ref<CPSettings>) {}

@if(ModuleExists("ModSettingsModule"))
public func CPUnregisterSettings(s: ref<CPSettings>) {
  ModSettings.UnregisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func CPUnregisterSettings(s: ref<CPSettings>) {}

@if(ModuleExists("ModSettingsModule"))
public func CPRegisterChangeListener(listener: ref<IScriptable>) {
  ModSettings.RegisterListenerToModifications(listener);
}

@if(!ModuleExists("ModSettingsModule"))
public func CPRegisterChangeListener(listener: ref<IScriptable>) {}

@if(ModuleExists("ModSettingsModule"))
public func CPUnregisterChangeListener(listener: ref<IScriptable>) {
  ModSettings.UnregisterListenerToModifications(listener);
}

@if(!ModuleExists("ModSettingsModule"))
public func CPUnregisterChangeListener(listener: ref<IScriptable>) {}
