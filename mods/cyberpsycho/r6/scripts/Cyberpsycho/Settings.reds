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

enum CPQuickslotClear {
  Off = 0,
  Slot1 = 1,
  Slot2 = 2,
  Slot3 = 3,
  Slot4 = 4,
  Slot5 = 5,
  Slot6 = 6,
  All = 9,
}

// v0.2.4: the icon of an empty quickslot cell (inventory and HUD).
// v0.2.6 (issue #31, owner decision): None, the frame only, is the default.
// v0.2.7 (issue #44, owner): Plus first and the default; Pill and None are
// gone (None left the copied grenade cell's own empty image visible).
enum CPEmptySlotIcon {
  Plus = 0,
  Food = 1,
  Inhaler = 2,
  Grenade = 3,
}

enum CPChargeModel {
  Shared = 0,
  PerItem = 1,
}

public class CPSettings {
  // ---------------------------------------------------------------- Cyberpsychosis (v0.3.0, issue #99)
  // Master toggle first and default off (vanilla-first); with it off nothing
  // of the feature acts (Psychosis.reds, DESIGN.md "Cyberpsychosis").
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Cyberpsychosis")
  @runtimeProperty("ModSettings.description", "Default: off. On: you may install cyberware over your capacity (also without Edgerunner), and going over carries a growing risk of a psychotic episode. Without Edgerunner the risk starts right at your capacity; with it, the free over-capacity below is safe. The risk builds up while you play and strikes mostly at stress moments (combat starts, you take damage, low health, a kill); at 5 % over about one episode in three hours, at 25 % over about one in five minutes. An episode starts with warning signs, then the screen turns red, healing items, grenades, gadgets and vehicles are locked, NCPD gets one star and civilians flee. Afterwards you black out and feel drained for a while. Not during Fury. Off: nothing of this happens and capacity rules are vanilla.")
  public let psychosisEnabled: Bool = false;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis")
  @runtimeProperty("ModSettings.displayName", "Free over-capacity (Edgerunner)")
  @runtimeProperty("ModSettings.description", "Default: 50 (the Edgerunner perk's own allowance). With Edgerunner you may install this many points over capacity without any risk; the risk starts beyond it. The perk's health cost and Fury work as in the game. Without the perk there is no free part.")
  @runtimeProperty("ModSettings.min", "50")
  @runtimeProperty("ModSettings.max", "500")
  @runtimeProperty("ModSettings.step", "10")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let psychosisPool: Int32 = 50;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis")
  @runtimeProperty("ModSettings.displayName", "Maximum overload (% of capacity)")
  @runtimeProperty("ModSettings.description", "Default: 25. How far beyond the free part you may install cyberware, in percent of your capacity (with Edgerunner on top of the free part, without it from your capacity on). Only this part carries the risk, and the more you install, the more often episodes come. 0: nothing beyond the free part.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let psychosisMaxOverload: Int32 = 25;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis")
  @runtimeProperty("ModSettings.displayName", "Minutes between episodes at 5 % over")
  @runtimeProperty("ModSettings.description", "Default: 180 (about one episode in three hours of play). The expected time between episodes when your risky over-capacity is 5 % of your capacity. Between 5 % and 25 % the time falls evenly on a log scale; below 5 % episodes are rarer still, inside the free part there are none.")
  @runtimeProperty("ModSettings.min", "15")
  @runtimeProperty("ModSettings.max", "600")
  @runtimeProperty("ModSettings.step", "15")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let psychosisIntervalLow: Int32 = 180;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis")
  @runtimeProperty("ModSettings.displayName", "Minutes between episodes at 25 % over")
  @runtimeProperty("ModSettings.description", "Default: 5. The expected time between episodes at 25 % risky over-capacity. Above 25 % episodes come even more often. Never more than the value at 5 %.")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "60")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let psychosisIntervalHigh: Int32 = 5;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis")
  @runtimeProperty("ModSettings.displayName", "Cooldown after an episode (minutes)")
  @runtimeProperty("ModSettings.description", "Default: 10. No new episode for this many minutes of play after one ended (the risk does not build up meanwhile).")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "60")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let psychosisCooldown: Int32 = 10;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis")
  @runtimeProperty("ModSettings.displayName", "Warning signs (seconds)")
  @runtimeProperty("ModSettings.description", "Default: 5. Screen glitch, HUD flicker, a message and V drawing a weapon before the episode starts. 0: the episode starts at once.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "15")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let psychosisWarning: Int32 = 5;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis")
  @runtimeProperty("ModSettings.displayName", "Episode length (seconds)")
  @runtimeProperty("ModSettings.description", "Default: 45. The red screen for the whole episode (not changed by the Berserk screen effect setting); healing items, grenades, gadgets and vehicles are locked, and V keeps a weapon drawn. Ends early if V dies or a scene starts.")
  @runtimeProperty("ModSettings.min", "15")
  @runtimeProperty("ModSettings.max", "180")
  @runtimeProperty("ModSettings.step", "5")
  public let psychosisDuration: Int32 = 45;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis")
  @runtimeProperty("ModSettings.displayName", "NCPD star")
  @runtimeProperty("ModSettings.description", "Default: on. An episode gives you one NCPD star (only where the police can react and while you have none).")
  public let psychosisHeat: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis")
  @runtimeProperty("ModSettings.displayName", "Civilians flee")
  @runtimeProperty("ModSettings.description", "Default: on. During an episode civilians within about 30 m panic and run.")
  public let psychosisPanic: Bool = true;

  // v0.3.1 (issue #100): the episode takes over aim and trigger (Takeover.reds).
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis")
  @runtimeProperty("ModSettings.displayName", "Take over aim and trigger")
  @runtimeProperty("ModSettings.description", "Default: on. During an episode your chrome takes over: V draws the fastest-firing gun from the three weapon slots (SMG, assault rifle or machine gun first, then pistol, then shotgun), sprays from the hip at people nearby (hostiles and police first, else anyone) and into empty space with a wild wobble, in short bursts whether or not anyone is in the crosshair, reloading as needed. This comes in rounds until the episode ends, with a few seconds of control in between. Without a gun V goes for the nearest victim with a melee weapon, arms cyberware or fists. Your aim and fire input is ignored meanwhile; you can still move. Afterwards you get control back.")
  public let psychosisTakeover: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis")
  @runtimeProperty("ModSettings.displayName", "Takeover: bursts per round")
  @runtimeProperty("ModSettings.description", "Default: 3. The chrome takes over in rounds until the episode ends: each round is 1 to this many bursts (default 1, 2 or 3), then you get control back for 4 to 8 seconds, then the next round. With a melee weapon a round is 3 to 6 seconds of swinging.")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "5")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let psychosisTakeoverBursts: Int32 = 3;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis")
  @runtimeProperty("ModSettings.displayName", "Takeover: aim sway (%)")
  @runtimeProperty("ModSettings.description", "Default: 100. How much V's aim wobbles while the chrome is in control. 0: steady aim; 200: wild.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "200")
  @runtimeProperty("ModSettings.step", "10")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let psychosisTakeoverSway: Int32 = 100;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis")
  @runtimeProperty("ModSettings.displayName", "Free ammo during takeover")
  @runtimeProperty("ModSettings.description", "Default: off. On: shots the chrome fires during the episode do not cost you ammo; your reserve is back to what it was when the episode ends. Magazines still empty and reload as usual.")
  public let psychosisTakeoverFreeAmmo: Bool = false;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis")
  @runtimeProperty("ModSettings.displayName", "Screams")
  @runtimeProperty("ModSettings.description", "Default: on. V lets out a long scream when the episode starts and screams, shouts and laughs every 2 to 5 seconds while it lasts (V's own voice).")
  public let psychosisScreams: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis")
  @runtimeProperty("ModSettings.displayName", "Blackout")
  @runtimeProperty("ModSettings.description", "Default: on. After an episode the screen fades to black and time passes (only out of combat; in combat the episode just ends).")
  public let psychosisBlackout: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis")
  @runtimeProperty("ModSettings.displayName", "Blackout time passed (minutes)")
  @runtimeProperty("ModSettings.description", "Default: 60. In-game minutes that pass during the blackout. 0: the screen goes dark but no time passes.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "240")
  @runtimeProperty("ModSettings.step", "15")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let psychosisBlackoutMinutes: Int32 = 60;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis")
  @runtimeProperty("ModSettings.displayName", "Drained afterwards (seconds)")
  @runtimeProperty("ModSettings.description", "Default: 60. After the episode V moves slower and the view is blurred for this long. 0: no debuff.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "300")
  @runtimeProperty("ModSettings.step", "15")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let psychosisDebuff: Int32 = 60;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis")
  @runtimeProperty("ModSettings.displayName", "Black Lace raises the risk")
  @runtimeProperty("ModSettings.description", "Default: 2.0. While Black Lace is active the risk builds up this many times faster. 1.0: no effect.")
  @runtimeProperty("ModSettings.min", "1.0")
  @runtimeProperty("ModSettings.max", "5.0")
  @runtimeProperty("ModSettings.step", "0.5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let psychosisBlackLace: Float = 2.0;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis")
  @runtimeProperty("ModSettings.displayName", "Sell immunosuppressants")
  @runtimeProperty("ModSettings.description", "Default: on. Every ripperdoc sells Immunosuppressants (3 per restock): a consumable that lowers the risk for as long as a booster lasts. Only listed while Cyberpsychosis is on.")
  public let psychosisImmunoStock: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis")
  @runtimeProperty("ModSettings.displayName", "Immunosuppressant lowers the risk by (%)")
  @runtimeProperty("ModSettings.description", "Default: 50. While an Immunosuppressant works, the risk builds up this much slower. 100: no episodes at all.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let psychosisImmunoReduction: Int32 = 50;

  // ---------------------------------------------------------------- Capacity
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware capacity")
  @runtimeProperty("ModSettings.category.order", "2")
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
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let capacityAtLevel1: Int32 = 24;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware capacity")
  @runtimeProperty("ModSettings.displayName", "Capacity per level")
  @runtimeProperty("ModSettings.description", "Added for every level after level 1. Vanilla: 3. WARNING: totals above 450 exceed the vanilla engine cap (untested by the game).")
  @runtimeProperty("ModSettings.min", "0.0")
  @runtimeProperty("ModSettings.max", "10.0")
  @runtimeProperty("ModSettings.step", "0.5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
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
  @runtimeProperty("ModSettings.category.order", "3")
  @runtimeProperty("ModSettings.displayName", "Enabled")
  @runtimeProperty("ModSettings.description", "Default: off (no slot changes). Sets the number of cyberware slots per body part. Needs Cyberware-EX; without it these sliders do nothing (the slot repair below works without it). Lowering a count moves the cyberware from the removed slots to your inventory. Changes wait until you are out of combat. Buying slots at a ripperdoc is switched off while this is on. To uninstall, set every count to its minimum and load the save once.")
  public let slotsEnabled: Bool = false;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware slots (needs Cyberware-EX)")
  @runtimeProperty("ModSettings.displayName", "Operating system")
  @runtimeProperty("ModSettings.description", "Vanilla and default: 1. 3 lets you run a cyberdeck, a Sandevistan and a Berserk at the same time (one of each type).")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "4")
  @runtimeProperty("ModSettings.step", "1")
  public let slotsOS: Int32 = 1;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware slots (needs Cyberware-EX)")
  @runtimeProperty("ModSettings.displayName", "Arms")
  @runtimeProperty("ModSettings.description", "Vanilla and default: 1. 2 lets you carry a Projectile Launcher and a melee arm (Mantis Blades, Gorilla Arms or Monowire) together.")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "4")
  @runtimeProperty("ModSettings.step", "1")
  public let slotsArms: Int32 = 1;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware slots (needs Cyberware-EX)")
  @runtimeProperty("ModSettings.displayName", "Frontal cortex")
  @runtimeProperty("ModSettings.description", "Vanilla: 3. Up to 9 (Cyberware-EX alone allows 6; this mod raises its maximum).")
  @runtimeProperty("ModSettings.min", "3")
  @runtimeProperty("ModSettings.max", "9")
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
  @runtimeProperty("ModSettings.description", "Vanilla: 3. Up to 7 (Cyberware-EX alone allows 6; this mod raises its maximum).")
  @runtimeProperty("ModSettings.min", "3")
  @runtimeProperty("ModSettings.max", "7")
  @runtimeProperty("ModSettings.step", "1")
  public let slotsCardio: Int32 = 3;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware slots (needs Cyberware-EX)")
  @runtimeProperty("ModSettings.displayName", "Nervous system")
  @runtimeProperty("ModSettings.description", "Vanilla: 3. Up to 7 (Cyberware-EX alone allows 6; this mod raises its maximum).")
  @runtimeProperty("ModSettings.min", "3")
  @runtimeProperty("ModSettings.max", "7")
  @runtimeProperty("ModSettings.step", "1")
  public let slotsNervous: Int32 = 3;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware slots (needs Cyberware-EX)")
  @runtimeProperty("ModSettings.displayName", "Integumentary system")
  @runtimeProperty("ModSettings.description", "Vanilla: 3. Up to 7 (Cyberware-EX alone allows 6; this mod raises its maximum).")
  @runtimeProperty("ModSettings.min", "3")
  @runtimeProperty("ModSettings.max", "7")
  @runtimeProperty("ModSettings.step", "1")
  public let slotsIntegumentary: Int32 = 3;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware slots (needs Cyberware-EX)")
  @runtimeProperty("ModSettings.displayName", "Skeleton")
  @runtimeProperty("ModSettings.description", "Vanilla: 3 (the third needs a perk in vanilla; with Cyberware-EX it is always open). Up to 8 (Cyberware-EX alone allows 6; this mod raises its maximum).")
  @runtimeProperty("ModSettings.min", "3")
  @runtimeProperty("ModSettings.max", "8")
  @runtimeProperty("ModSettings.step", "1")
  public let slotsSkeleton: Int32 = 3;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware slots (needs Cyberware-EX)")
  @runtimeProperty("ModSettings.displayName", "Hands")
  @runtimeProperty("ModSettings.description", "Vanilla: 2 (the second needs a perk in vanilla; with Cyberware-EX it is always open). Up to 5 (Cyberware-EX alone allows 4; this mod raises its maximum).")
  @runtimeProperty("ModSettings.min", "2")
  @runtimeProperty("ModSettings.max", "5")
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

  // ---------------------------------------------------------------- Cyberware screen (v0.1.6)
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware screen")
  @runtimeProperty("ModSettings.category.order", "5")
  @runtimeProperty("ModSettings.displayName", "Compact layout")
  @runtimeProperty("ModSettings.description", "Rearranges the body parts on the Cyberware screen (ripperdoc and inventory) so that many slots fit: face slots beside the head, legs at the bottom behind the body, rows of about 4 to 5 slots beside the body and wider rows at the bottom. A body part with more slots than its row holds continues in a second row with the same label. Off: the layout of the game (or of Cyberware-EX). Takes effect the next time the screen opens.")
  public let compactLayout: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware screen")
  @runtimeProperty("ModSettings.displayName", "Faceplate slot")
  @runtimeProperty("ModSettings.description", "Opens the second face slot that a Phantom Liberty quest normally unlocks, for the Behavioral Imprint-synced Faceplate. Face slot 1 then takes optics only and slot 2 the faceplate only. The quest's own progress is not changed. Off: a faceplate in slot 2 goes back to your inventory (unless the quest has unlocked the slot). Applied a few seconds after closing the menu, out of combat. Turn it off before uninstalling the mod.")
  public let faceplateSlot: Bool = false;

  // v0.2.1 (owner request, issue #17).
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware screen")
  @runtimeProperty("ModSettings.displayName", "Hide face slot without faceplate")
  @runtimeProperty("ModSettings.description", "With the faceplate slot on: the second face cell (Faceplate) appears on the Cyberware screen (inventory and ripperdoc) only while you own a Behavioral Imprint-synced Faceplate (in the inventory or equipped). An equipped faceplate always keeps it visible. Only the cell is hidden; the slot itself and your save are not changed. Checked when the screen opens.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let faceplateOnlyWhenOwned: Bool = true;

  // v0.2.6 (owner request, issue #33).
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware screen")
  @runtimeProperty("ModSettings.displayName", "Hide tooltips of empty slots")
  @runtimeProperty("ModSettings.description", "On: pointing at an empty cyberware slot (inventory and ripperdoc) shows no \"No cyberware to install\" tooltip with the body part's description. Installed cyberware keeps its tooltip with the stats, a slot that needs a perk keeps its perk tooltip, and the body part's label keeps its tooltip. Off: as in the game.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let hideEmptySlotTooltips: Bool = true;

  // v0.2.11 (owner decision, issue #86).
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware screen")
  @runtimeProperty("ModSettings.displayName", "Keep optics at ripperdocs")
  @runtimeProperty("ModSettings.description", "On: installed optics cannot be removed at a ripperdoc, as in the game (Cyberware-EX allows it). Replacing them with other optics still works, and so does removing the faceplate from its own slot. Off: Cyberware-EX's removal works (needs Cyberware-EX).")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let keepOpticsAtRipperdocs: Bool = true;

  // v0.2.12 (issue #89).
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware screen")
  @runtimeProperty("ModSettings.displayName", "Ripperdocs sell all lower qualities")
  @runtimeProperty("ModSettings.description", "Ripperdocs also sell the lower qualities of their cyberware, not only the quality of your level (the game: below level 10 Common, 10 to 19 Uncommon, 20 to 29 Rare, 30 to 39 Epic, from 40 Legendary). Items a ripperdoc offers only after a quest stay as in the game. Use SSF's filters for the longer lists. Off: as in the game.")
  public let ripperdocAllQualities: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware screen")
  @runtimeProperty("ModSettings.displayName", "Buy back sold unique cyberware")
  @runtimeProperty("ModSettings.description", "Unique cyberware you sold (iconic pieces and quest rewards that ripperdocs do not normally sell) can be bought back at any ripperdoc, also after the shop restocks. Only pieces you sold yourself, kept per save; while you own the piece it is not offered. Off: only the game's buyback at the vendor you sold it to.")
  public let ripperdocBuyBackUnique: Bool = true;

  // v0.2.14 (issue #91): RipperdocBoosters.reds, r6/tweaks/Cyberpsycho/boosters.yaml.
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Cyberware screen")
  @runtimeProperty("ModSettings.displayName", "Ripperdocs sell boosters")
  @runtimeProperty("ModSettings.description", "Default: off. On: every ripperdoc's Trade tab also sells Stamina Booster, RAM Jolt and Capacity Booster at the game's prices, 3 of each, refilled when the shop restocks. A ripperdoc you visited before gets them the first time you open its Trade tab. Off: they are no longer listed (takes effect when the tab opens again).")
  public let ripperdocBoosters: Bool = false;

  // ---------------------------------------------------------------- Insta-swap
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Insta-swap")
  @runtimeProperty("ModSettings.category.order", "6")
  @runtimeProperty("ModSettings.displayName", "Equip cyberware anywhere")
  @runtimeProperty("ModSettings.description", "Equip, swap and unequip cyberware for free in the Cyberware tab of the inventory, without a ripperdoc. Blocked while you are in combat. Capacity, level and perk requirements stay. Buying, selling and upgrading still need a ripperdoc.")
  public let equipAnywhere: Bool = true;

  // ---------------------------------------------------------------- Quickslots (v0.1.7)
  // Own slots with an own HUD row. What a slot holds is saved per save (quest
  // facts), not here; the old per-slot content fields (slot1Content ..) and
  // their keys (cyberpsychoQS1Key ..) are gone, values Mod Settings saved for
  // them are ignored.
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.category.order", "7")
  @runtimeProperty("ModSettings.displayName", "Enabled")
  @runtimeProperty("ModSettings.description", "Extra quickslots with their own keys, extra cells in the inventory's Quick Access panel and a row of cells on the HUD next to the game's own quickslots (keys need Input Loader). To fill a slot, open the inventory and click one of the extra cells after the game's healing and grenade cells in Quick Access, then pick the item like for the game's own cells: grenades, healing items, food, drinks, boosters and installed Projectile Launcher, Optical Camo or Blood Pump (the filter buttons above the list narrow it down). The unequip key on a cell empties it. Sandevistan, Berserk and Overclock are not quickslot items: use the ability key (E) or the own keys under Ability key. Assignments are saved with your save game.")
  public let quickslotsEnabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Number of slots")
  @runtimeProperty("ModSettings.description", "How many slots (and keys) are used, up to 6 (keys 5 to 0).")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "6")
  @runtimeProperty("ModSettings.step", "1")
  public let quickslotCount: Int32 = 4;

  // v0.2.0 (issue #26): the slots as cells of the inventory's Quick Access
  // panel, assigned through the game's item chooser.
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Cells in the inventory")
  @runtimeProperty("ModSettings.description", "On: the slots appear as extra cells in the inventory's Quick Access panel after the game's healing and grenade cells, with their key in the corner. Click a cell and pick the item from the game's list, which shows only what the slot can hold; the unequip key empties the cell. Off: no extra cells (use the backpack shortcut below). Takes effect the next time the inventory opens.")
  public let quickslotInventoryPanel: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Cells per row in the inventory")
  @runtimeProperty("ModSettings.description", "How many cells of Quick Access stand side by side, the game's healing and grenade cells included, before a new row starts below (aligned with the Cyberware section above). Default 4: healing, grenade, slot 1, slot 2 in the first row, slots 3 to 6 in the second. Takes effect the next time the inventory opens.")
  @runtimeProperty("ModSettings.min", "2")
  @runtimeProperty("ModSettings.max", "9")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  // v0.2.1: new name (0.2.0's quickslotInventoryColumns counted from the
  // grenade cell, default 3); a value saved for the old name is ignored.
  public let quickslotInventoryPerRow: Int32 = 4;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Backpack shortcut")
  @runtimeProperty("ModSettings.description", "The 0.1.9 way of assigning, as an extra: in the backpack (or the Cyberware tab) point at an item and press a slot's key; pressing it again on the same item empties the slot. Off: the slot keys do nothing in menus.")
  public let quickslotHoverAssign: Bool = false;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Healing through the healing key")
  @runtimeProperty("ModSettings.description", "Off: a MaxDoc or Bounce Back in a slot is used the way the game uses one from a loot container, and the game's healing cell keeps its item (only the heal values of the slot's item are lent for the use). On: the 0.1.9 way, the item is put into the game's healing cell for the use and the previous one goes back right after. Blood Pump always uses the second way.")
  public let quickslotHealSwap: Bool = false;

  // v0.2.7 (issue #36): Quickslots.reds, CPLogic.CamoSandeAction.
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Optical Camo like Sandevistan")
  @runtimeProperty("ModSettings.description", "For Optical Camo in a quickslot. Off (as in the game): the camo starts only with a full charge; ending it early with a second press still leaves it locked (red) until it is fully recharged. On: press to turn the camo on, press again to turn it off. While it is on its charge drains, while it is off it refills, and you can turn it on again whenever charge is left. Only running completely empty locks it (red) until it is fully recharged. Drain and refill speed stay the game's (the camo's duration and recharge time). The game's own gadget key (where the game puts Optical Camo) still needs a full charge.")
  public let quickslotCamoLikeSandevistan: Bool = false;

  // v0.2.8 (issue #59): Healing.reds (UseBlackLaceAnimated), BlackLace.reds,
  // r6/tweaks/Cyberpsycho/blacklace.yaml.
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Black Lace with the inhaler animation")
  @runtimeProperty("ModSettings.description", "On: Black Lace from a quickslot is used like a MaxDoc: V raises the Black Lace inhaler with the MaxDoc's hand animation, and Black Lace takes effect when it is inhaled. Its effects, duration and count are the game's; the healing item, its cell and its charges are not touched. Where the game would not allow healing at that moment (Berserk, climbing, swimming, another item in use), Black Lace is used at once as before. Off: used at once, as from the backpack.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let quickslotBlackLaceAnimation: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Hide empty slots")
  @runtimeProperty("ModSettings.description", "Default: on. Empty slots are not drawn; with no slot filled the row disappears. Off: all empty slots are shown.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let quickslotHideEmpty: Bool = true;

  // v0.2.4 (owner): own empty-cell icon instead of the grenade outline.
  // v0.2.6 (issue #31): new name (quickslotEmptyCellIcon), default None.
  // v0.2.7 (issue #44, owner): Plus is the default, Pill and None are gone;
  // new name and enum again, so every stored choice (also one of the removed
  // values) starts over at Plus once; values saved for the old names are
  // ignored.
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Empty quickslot icon")
  @runtimeProperty("ModSettings.description", "What an empty quickslot cell shows, in the inventory and on the HUD. Plus (default): the game's generic empty slot. Food: the game's outline-style consumable icon. Inhaler: the icon of the game's empty healing cell. Grenade: the icon of the game's empty grenade cell (the look before 0.2.4). A slot whose item is used up looks empty too. Takes effect the next time the inventory opens or a cell changes.")
  @runtimeProperty("ModSettings.displayValues.Plus", "Plus")
  @runtimeProperty("ModSettings.displayValues.Food", "Food")
  @runtimeProperty("ModSettings.displayValues.Inhaler", "Inhaler")
  @runtimeProperty("ModSettings.displayValues.Grenade", "Grenade")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let quickslotEmptySlotIcon: CPEmptySlotIcon = CPEmptySlotIcon.Plus;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "HUD horizontal offset")
  @runtimeProperty("ModSettings.description", "Moves the row to the right (positive) or left (negative), in HUD units (the screen is 3840 wide). 0: right next to the game's own quickslots, bottom left.")
  @runtimeProperty("ModSettings.min", "-1000")
  @runtimeProperty("ModSettings.max", "3200")
  @runtimeProperty("ModSettings.step", "10")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let quickslotHudX: Int32 = 0;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "HUD vertical offset")
  @runtimeProperty("ModSettings.description", "Moves the row down (positive) or up (negative), in HUD units (the screen is 2160 high).")
  @runtimeProperty("ModSettings.min", "-2000")
  @runtimeProperty("ModSettings.max", "200")
  @runtimeProperty("ModSettings.step", "10")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let quickslotHudY: Int32 = 0;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "HUD scale (%)")
  @runtimeProperty("ModSettings.min", "50")
  @runtimeProperty("ModSettings.max", "200")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let quickslotHudScale: Int32 = 100;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Show messages")
  @runtimeProperty("ModSettings.description", "Short on-screen messages: slot assigned, recharge time left, missing item.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let quickslotMessages: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Slot 1 key")
  @runtimeProperty("ModSettings.description", "Default 5. Uses the item in slot 1. With the backpack shortcut on, it also assigns the item under the cursor to slot 1.")
  public let cyberpsychoSlot1Key: EInputKey = EInputKey.IK_5;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Slot 2 key")
  @runtimeProperty("ModSettings.description", "Default 6. Uses the item in slot 2. With the backpack shortcut on, it also assigns the item under the cursor to slot 2.")
  public let cyberpsychoSlot2Key: EInputKey = EInputKey.IK_6;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Slot 3 key")
  @runtimeProperty("ModSettings.description", "Default 7. Uses the item in slot 3. With the backpack shortcut on, it also assigns the item under the cursor to slot 3.")
  public let cyberpsychoSlot3Key: EInputKey = EInputKey.IK_7;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Slot 4 key")
  @runtimeProperty("ModSettings.description", "Default 8. Uses the item in slot 4. With the backpack shortcut on, it also assigns the item under the cursor to slot 4.")
  // v0.2.1: slots 4-6 default to 8, 9, 0 (were F6, F10, F4), so six slots
  // read 5 6 7 8 9 0. v0.2.4: a stored old default (F6, F10, F4) is moved to
  // the new one once per save (CPMigrateKeys); any other key you set stays.
  public let cyberpsychoSlot4Key: EInputKey = EInputKey.IK_8;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Slot 5 key")
  @runtimeProperty("ModSettings.description", "Default 9. Uses the item in slot 5. With the backpack shortcut on, it also assigns the item under the cursor to slot 5.")
  public let cyberpsychoSlot5Key: EInputKey = EInputKey.IK_9;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Slot 6 key")
  @runtimeProperty("ModSettings.description", "Default 0. Uses the item in slot 6. With the backpack shortcut on, it also assigns the item under the cursor to slot 6.")
  public let cyberpsychoSlot6Key: EInputKey = EInputKey.IK_0;
  // v0.2.4: slots 7 and 8 are gone (at most six); values Mod Settings saved
  // for cyberpsychoSlot7Key / 8Key are ignored.

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Assigned (this save)")
  @runtimeProperty("ModSettings.description", "Read only: written by the mod after loading a save and after every change. Your edits are overwritten.")
  @runtimeProperty("ModSettings.maxLength", "600")
  public let quickslotStatus: String = "Load a save to see the slots.";

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Quickslots")
  @runtimeProperty("ModSettings.displayName", "Clear a slot")
  @runtimeProperty("ModSettings.description", "Pick a slot (or all) and go back to the game: the slot is emptied in the current save and this option returns to No.")
  @runtimeProperty("ModSettings.displayValues.Off", "No")
  @runtimeProperty("ModSettings.displayValues.Slot1", "Slot 1")
  @runtimeProperty("ModSettings.displayValues.Slot2", "Slot 2")
  @runtimeProperty("ModSettings.displayValues.Slot3", "Slot 3")
  @runtimeProperty("ModSettings.displayValues.Slot4", "Slot 4")
  @runtimeProperty("ModSettings.displayValues.Slot5", "Slot 5")
  @runtimeProperty("ModSettings.displayValues.Slot6", "Slot 6")
  @runtimeProperty("ModSettings.displayValues.All", "All slots")
  public let quickslotClear: CPQuickslotClear = CPQuickslotClear.Off;

  // ---------------------------------------------------------------- Healing
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Healing items")
  @runtimeProperty("ModSettings.category.order", "8")
  @runtimeProperty("ModSettings.displayName", "No mutual cancel")
  @runtimeProperty("ModSettings.description", "Vanilla: using a MaxDoc, Bounce Back or Blood Pump ends the effect of the others (a running Bounce Back regeneration stops). On: each keeps running.")
  public let healNoCancel: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Healing items")
  @runtimeProperty("ModSettings.displayName", "Regeneration survives swaps")
  @runtimeProperty("ModSettings.description", "Vanilla: a running Bounce Back or Blood Pump regeneration reads its strength from the item in the healing hotkey, so swapping the item weakens or stops it. On: the strength at the moment of use is kept until the effect ends.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let healKeepRegenOnSwap: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Healing items")
  @runtimeProperty("ModSettings.displayName", "Overlapping regenerations")
  @runtimeProperty("ModSettings.description", "Vanilla: when one health regeneration ends, it resets regeneration to the base value even if another one is still running. On: the other one continues.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let healStackRegen: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Healing items")
  @runtimeProperty("ModSettings.displayName", "Charges")
  @runtimeProperty("ModSettings.description", "Shared (default, vanilla): all healing items use one pool of charges. Per item: MaxDoc, Bounce Back and Blood Pump each have their own charges and recharge time (below); the charge display shows the item in the healing hotkey. In this mode perks and cyberware that change the number of charges or the recharge speed have no effect.")
  @runtimeProperty("ModSettings.displayValues.Shared", "Shared (vanilla)")
  @runtimeProperty("ModSettings.displayValues.PerItem", "Per item")
  public let healChargeModel: CPChargeModel = CPChargeModel.Shared;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Healing items")
  @runtimeProperty("ModSettings.displayName", "MaxDoc charges")
  @runtimeProperty("ModSettings.description", "Per item mode only. Vanilla shared pool: 2.")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "6")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let maxDocCharges: Int32 = 2;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Healing items")
  @runtimeProperty("ModSettings.displayName", "MaxDoc recharge time (s)")
  @runtimeProperty("ModSettings.description", "Seconds per charge, per item mode only. Vanilla: 28.")
  @runtimeProperty("ModSettings.min", "5.0")
  @runtimeProperty("ModSettings.max", "120.0")
  @runtimeProperty("ModSettings.step", "1.0")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let maxDocRecharge: Float = 28.0;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Healing items")
  @runtimeProperty("ModSettings.displayName", "Bounce Back charges")
  @runtimeProperty("ModSettings.description", "Per item mode only. Vanilla shared pool: 2.")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "6")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let bounceBackCharges: Int32 = 2;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Healing items")
  @runtimeProperty("ModSettings.displayName", "Bounce Back recharge time (s)")
  @runtimeProperty("ModSettings.description", "Seconds per charge, per item mode only. Vanilla: 28.")
  @runtimeProperty("ModSettings.min", "5.0")
  @runtimeProperty("ModSettings.max", "120.0")
  @runtimeProperty("ModSettings.step", "1.0")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let bounceBackRecharge: Float = 28.0;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Healing items")
  @runtimeProperty("ModSettings.displayName", "Blood Pump charges")
  @runtimeProperty("ModSettings.description", "Per item mode only. Vanilla shared pool: 2.")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "6")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let bloodPumpCharges: Int32 = 2;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Healing items")
  @runtimeProperty("ModSettings.displayName", "Blood Pump recharge time (s)")
  @runtimeProperty("ModSettings.description", "Seconds per charge, per item mode only. Vanilla: 28.")
  @runtimeProperty("ModSettings.min", "5.0")
  @runtimeProperty("ModSettings.max", "120.0")
  @runtimeProperty("ModSettings.step", "1.0")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let bloodPumpRecharge: Float = 28.0;

  // ---------------------------------------------------------------- Berserk
  // v0.1.7: category renamed from "Automatic Berserk" (it now also holds the
  // ranged-weapons option); stored values are kept (they belong to the fields).
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Berserk")
  @runtimeProperty("ModSettings.category.order", "9")
  @runtimeProperty("ModSettings.displayName", "Allow ranged weapons")
  @runtimeProperty("ModSettings.description", "Vanilla: Berserk is melee only: it swaps to a melee weapon (or fists) when it starts and blocks firearms. On: you keep the gun in your hands, can shoot and switch to other firearms; all other Berserk effects stay (no healing items, no grenades, its stats). The full HUD stays during Berserk (crosshair, ammo, loot and quest markers, quest list; Berserk's reduced HUD mode is lifted), its screen effect stays as set under Screen effects. Takes effect at once, also during a running Berserk.")
  public let berserkAllowRanged: Bool = false;

  // v0.2.7 (issue #40): Berserk.reds, CPBerserkItems.
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Berserk")
  @runtimeProperty("ModSettings.displayName", "Allow healing items")
  @runtimeProperty("ModSettings.description", "Off (as in the game): Berserk blocks healing items (MaxDoc, Bounce Back, Blood Pump). On: they work during Berserk with the healing key and from the quickslots, with the game's charges and recharge times. Everything else of Berserk stays.")
  public let berserkAllowHealing: Bool = false;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Berserk")
  @runtimeProperty("ModSettings.displayName", "Allow grenades")
  @runtimeProperty("ModSettings.description", "Off (as in the game): Berserk blocks grenades. On: grenades can be thrown during Berserk with the grenade key and from the quickslots, with the game's charges and recharge times. Only grenades: Optical Camo and the Projectile Launcher stay blocked. Everything else of Berserk stays.")
  public let berserkAllowGrenades: Bool = false;

  // v0.2.8 (issue #60): Berserk.reds, CPBerserkCells.
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Berserk")
  @runtimeProperty("ModSettings.displayName", "Keep the HUD cells")
  @runtimeProperty("ModSettings.description", "Off (as in the game): Berserk hides the healing, grenade, car and radio cells of the HUD. On: they stay. A cell whose item Berserk blocks is shown red, the way the game shows any item you cannot use right now; with the two options above on, healing items and grenades look and work as usual. Applies from the next Berserk.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let berserkKeepHudCells: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Berserk")
  @runtimeProperty("ModSettings.displayName", "Automatic Berserk at low health")
  @runtimeProperty("ModSettings.description", "Starts an installed Berserk in combat when your health drops to the threshold and the Berserk is charged. Fires once, then waits until health is back above the re-arm value (or the fight ends). Not in vehicles or scenes.")
  public let autoBerserk: Bool = false;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Berserk")
  @runtimeProperty("ModSettings.displayName", "Health threshold (%)")
  @runtimeProperty("ModSettings.min", "5")
  @runtimeProperty("ModSettings.max", "90")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let berserkHealthBelow: Int32 = 30;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Berserk")
  @runtimeProperty("ModSettings.displayName", "Re-arm above health (%)")
  @runtimeProperty("ModSettings.description", "Raised automatically to at least the threshold + 5.")
  @runtimeProperty("ModSettings.min", "10")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let berserkRearmAbove: Int32 = 50;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Berserk")
  @runtimeProperty("ModSettings.displayName", "Minimum time between starts (s)")
  @runtimeProperty("ModSettings.min", "0.0")
  @runtimeProperty("ModSettings.max", "120.0")
  @runtimeProperty("ModSettings.step", "1.0")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let berserkMinInterval: Float = 10.0;

  // ---------------------------------------------------------------- Overclock
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Automatic Overclock")
  @runtimeProperty("ModSettings.category.order", "10")
  @runtimeProperty("ModSettings.displayName", "Quickhack failed for lack of RAM")
  @runtimeProperty("ModSettings.description", "Default: off. On: when you pick a quickhack that you cannot afford, Overclock starts so you can upload it again (paid with health). Needs the Overclock perk. Never starts during Berserk.")
  public let overclockOnDeniedHack: Bool = false;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Automatic Overclock")
  @runtimeProperty("ModSettings.displayName", "Low RAM while healthy")
  @runtimeProperty("ModSettings.description", "Default: off. On: in combat, starts Overclock when RAM is at or below the RAM threshold and health is at or above the health threshold. Re-arms when RAM is back above the re-arm value.")
  public let overclockOnRamLow: Bool = false;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Automatic Overclock")
  @runtimeProperty("ModSettings.displayName", "RAM threshold (%)")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let overclockRamBelow: Int32 = 20;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Automatic Overclock")
  @runtimeProperty("ModSettings.displayName", "Health threshold (%)")
  @runtimeProperty("ModSettings.description", "Minimum health for the low-RAM triggers (Overclock pays missing RAM with health).")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let overclockMinHealth: Int32 = 60;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Automatic Overclock")
  @runtimeProperty("ModSettings.displayName", "Re-arm above RAM (%)")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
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
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let overclockCrowdRamBelow: Int32 = 40;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Automatic Overclock")
  @runtimeProperty("ModSettings.displayName", "Crowd size")
  @runtimeProperty("ModSettings.min", "2")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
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
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let overclockCancelBelowHealth: Int32 = 25;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Automatic Overclock")
  @runtimeProperty("ModSettings.displayName", "Minimum time between starts (s)")
  @runtimeProperty("ModSettings.description", "Anti-spam interval shared by all Overclock triggers.")
  @runtimeProperty("ModSettings.min", "0.0")
  @runtimeProperty("ModSettings.max", "120.0")
  @runtimeProperty("ModSettings.step", "1.0")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let overclockMinInterval: Float = 15.0;

  // ---------------------------------------------------------------- Ability key (v0.1.9, OsKey.reds)
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Ability key")
  @runtimeProperty("ModSettings.category.order", "11")
  @runtimeProperty("ModSettings.displayName", "Remove Overclock from the ability key")
  @runtimeProperty("ModSettings.description", "Off: as in the game (with Cyberware-EX the ability key uses Overclock alone or on hold). On: the ability key (E) no longer starts Overclock; use the Overclock key below. Its HUD cell shows only while that key is set (right after the Sandevistan cell, with that key). Sandevistan stays on the ability key.")
  public let osKeyRemoveOverclock: Bool = false;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Ability key")
  @runtimeProperty("ModSettings.displayName", "Remove Berserk from the ability key")
  @runtimeProperty("ModSettings.description", "Off: as in the game (with Cyberware-EX the ability key uses Berserk while blocking). On: the ability key (E) no longer starts Berserk; use the Berserk key below. Its HUD cell shows only while that key is set (after the Sandevistan and Overclock cells, with that key). Sandevistan stays on the ability key.")
  public let osKeyRemoveBerserk: Bool = false;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Ability key")
  @runtimeProperty("ModSettings.displayName", "Overclock key")
  @runtimeProperty("ModSettings.description", "Default: none. Starts or ends Overclock (cyberdeck with the Overclock perk), whatever the options above say. Pick a key the game does not use: with the game's default keys, T (phone), Z (pocket radio) or Y (vehicle paint) would do both; the log file names such a key. To clear a key, point at this row and press the reset key (R or the middle mouse button): the default is none (shown as F24, a key no normal keyboard has).")
  // v0.2.4 (owner): unassigned by default (was Num 3; a stored Num 3 is
  // cleared once per save by CPMigrateKeys).
  public let cyberpsychoOverclockKey: EInputKey = EInputKey.IK_F24;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Ability key")
  @runtimeProperty("ModSettings.displayName", "Berserk key")
  @runtimeProperty("ModSettings.description", "Default: none. Starts Berserk when it is charged, whatever the options above say. Pick a key the game does not use: with the game's default keys, T (phone), Z (pocket radio) or Y (vehicle paint) would do both; the log file names such a key. To clear a key, point at this row and press the reset key (R or the middle mouse button): the default is none (shown as F24, a key no normal keyboard has).")
  // v0.2.4 (owner): unassigned by default (was Num 4, migrated like above).
  // v0.2.5: the "none" default is F24, a key no normal keyboard has: IK_None
  // in the input mapping crashed the game at startup.
  public let cyberpsychoBerserkKey: EInputKey = EInputKey.IK_F24;

  // ---------------------------------------------------------------- Arm switching (v0.2.2, Arms.reds)
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Arm switching")
  @runtimeProperty("ModSettings.category.order", "12")
  @runtimeProperty("ModSettings.displayName", "Enabled")
  @runtimeProperty("ModSettings.description", "For two or more arm slots (Cyberware-EX) with several melee arms installed (Mantis Blades, Gorilla Arms, Monowire): the arm key (4) draws the arm you used last instead of always the first one, and the options below switch between them. A switch is the game's own weapon draw (same animation and rules). The Projectile Launcher is not a melee arm and stays on the grenade key. Off: the game's behaviour (the arm key always draws the first melee arm). Nothing is saved by the mod.")
  public let armSwitching: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Arm switching")
  @runtimeProperty("ModSettings.displayName", "Cycle arms with the arm key")
  @runtimeProperty("ModSettings.description", "While a melee arm is drawn and two or more are installed, pressing the arm key (4) again draws the next one instead of putting it away. Put arms away with the holster key (B). With one melee arm the key works as in the game. Off: the arm key draws or holsters as in the game.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let armCycleOnKey: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Arm switching")
  @runtimeProperty("ModSettings.displayName", "Show the arm's name")
  @runtimeProperty("ModSettings.description", "A short notice with the arm's name when you switch arms.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let armShowName: Bool = true;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Arm switching")
  @runtimeProperty("ModSettings.displayName", "Next arm key")
  @runtimeProperty("ModSettings.description", "Default Num 5. Draws the next installed melee arm: with an arm drawn the one after it, otherwise the one after the arm you used last. While you attack, block, reload, switch, throw or heal, the switch waits up to 2 seconds for a free moment. Needs Input Loader.")
  public let cyberpsychoNextArmKey: EInputKey = EInputKey.IK_NumPad5;

  // ---------------------------------------------------------------- Screen effects (v0.1.8, issue #25)
  // Owner asked for a 0-100 % slider per ability. The game's effects have no
  // strength parameter (ScreenFx.reds, DESIGN.md), so these are honest modes
  // instead: Vanilla / Short flash / Off, and Vanilla / Off for Sandevistan.
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Screen effects")
  @runtimeProperty("ModSettings.category.order", "13")
  @runtimeProperty("ModSettings.displayName", "Overclock screen effect")
  @runtimeProperty("ModSettings.description", "The purple full-screen effect while Overclock runs (vignette, colour shift, brighter image). Vanilla: as in the game. Short flash: plays once when Overclock starts (about a second), then fades. Off: not shown. Overclock itself works as always. There is no percentage: the game's effect has no strength value to scale. Applies from the next start; leaving Vanilla also ends an effect that is running.")
  @runtimeProperty("ModSettings.displayValues.Vanilla", "Vanilla")
  @runtimeProperty("ModSettings.displayValues.Short", "Short flash")
  @runtimeProperty("ModSettings.displayValues.Off", "Off")
  public let screenFxOverclock: CPScreenFx = CPScreenFx.Vanilla;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Screen effects")
  @runtimeProperty("ModSettings.displayName", "Berserk screen effect")
  @runtimeProperty("ModSettings.description", "The full-screen overlay while Berserk runs. Vanilla: as in the game. Short flash: plays once when Berserk starts (one to two seconds), then fades. Off: not shown. Berserk itself works as always (also its short slow-down at the start). There is no percentage: the game's effect has no strength value to scale. Applies from the next start; leaving Vanilla also ends an effect that is running.")
  @runtimeProperty("ModSettings.displayValues.Vanilla", "Vanilla")
  @runtimeProperty("ModSettings.displayValues.Short", "Short flash")
  @runtimeProperty("ModSettings.displayValues.Off", "Off")
  public let screenFxBerserk: CPScreenFx = CPScreenFx.Vanilla;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Screen effects")
  @runtimeProperty("ModSettings.displayName", "Sandevistan screen effect")
  @runtimeProperty("ModSettings.description", "The game draws the Sandevistan look itself while its slow motion runs. Off switches that look off; slow motion and every other Sandevistan effect stay. Only Vanilla or Off: the game offers no strength value and no short version for it. Applied a moment after closing the menu, when no slow motion runs. Not yet tested in the game: if nothing changes at once, load a save or restart the game. Other slow-motion moments that use the Sandevistan look lose it too.")
  @runtimeProperty("ModSettings.displayValues.Vanilla", "Vanilla")
  @runtimeProperty("ModSettings.displayValues.Off", "Off")
  public let screenFxSandevistan: CPScreenFxSandevistan = CPScreenFxSandevistan.Vanilla;

  // v0.2.7 (issue #37): ScreenFx.reds (StartStatusEffectVFX wrap).
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Screen effects")
  @runtimeProperty("ModSettings.displayName", "Black Lace flash")
  @runtimeProperty("ModSettings.description", "On: using Black Lace shows the game's short screen flash of a MaxDoc, so the use is visible (the game shows none for Black Lace). Works for every use: quickslot, backpack or radial menu. Black Lace itself is not changed. Off: as in the game.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let screenFxBlackLaceFlash: Bool = true;

  // ---------------------------------------------------------------- Advanced
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.category.order", "14")
  @runtimeProperty("ModSettings.displayName", "Show advanced settings")
  @runtimeProperty("ModSettings.description", "Lists the fine-tuning options too: timings, thresholds, sizes, rarely needed fixes and the debug log. They appear in their categories on this page. Off: only the main options are listed; the hidden ones keep their values and keep working.")
  public let showAdvanced: Bool = false;

  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Debug log")
  @runtimeProperty("ModSettings.description", "Verbose log for bug reports: capacity values, slot changes, quickslot actions, healing charges, trigger decisions.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let debugLog: Bool = false;

  // A persistent mode, not a one-shot button (Mod Settings has no buttons,
  // and values must not be written back from settings callbacks, issue #20).
  // Repairing a clean save changes nothing, so it can stay on.
  @runtimeProperty("ModSettings.mod", "Cyberpsycho")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Repair cyberware slots (old saves)")
  @runtimeProperty("ModSettings.description", "For saves that still carry extra slots from a slot mod that is no longer installed (for example Cyberware-EX): those slots show in the Cyberware screen but do not work. Vanilla counts: every body part goes back to its vanilla number of slots; cyberware in the removed slots moves to your inventory. Current settings: with Cyberware-EX the slot counts set under Cyberware slots, without it the same as Vanilla counts. Works without Cyberware-EX. Runs a few seconds after loading or after you close the menu, never in combat or in a menu. Locked quest cyberware keeps its slot and is reported. A clean save is left alone, so this can stay on. Before uninstalling a slot mod, choose Vanilla counts and load the save once.")
  @runtimeProperty("ModSettings.displayValues.Off", "Off")
  @runtimeProperty("ModSettings.displayValues.Vanilla", "Vanilla counts")
  @runtimeProperty("ModSettings.displayValues.CurrentSettings", "Current settings")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let slotRepair: CPSlotRepair = CPSlotRepair.Off;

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
  // above is in exactly one of the two (checked by the Python tests), except
  // the row the mod writes itself (quickslotStatus): rewriting it must not
  // count as a change.
  public func SlotSnapshot() -> String {
    return CPSnapB(this.slotsEnabled) + CPSnapI(this.slotsOS) + CPSnapI(this.slotsArms)
      + CPSnapI(this.slotsFrontal) + CPSnapI(this.slotsCardio)
      + CPSnapI(this.slotsNervous) + CPSnapI(this.slotsIntegumentary) + CPSnapI(this.slotsSkeleton)
      + CPSnapI(this.slotsHands) + CPSnapI(this.slotsLegs) + CPSnapI(EnumInt(this.slotRepair))
      + CPSnapB(this.faceplateSlot);
  }

  public func Snapshot() -> String {
    let s: String = CPSnapB(this.capacityEnabled) + CPSnapI(this.capacityAtLevel1) + CPSnapF(this.capacityPerLevel)
      + CPSnapI(this.capacityBonus) + CPSnapB(this.compactLayout) + CPSnapB(this.faceplateOnlyWhenOwned)
      + CPSnapB(this.hideEmptySlotTooltips) + CPSnapB(this.keepOpticsAtRipperdocs) + CPSnapB(this.ripperdocAllQualities)
      + CPSnapB(this.ripperdocBuyBackUnique) + CPSnapB(this.ripperdocBoosters) + CPSnapB(this.equipAnywhere) + CPSnapB(this.quickslotsEnabled)
      + CPSnapB(this.quickslotMessages) + CPSnapB(this.quickslotInventoryPanel) + CPSnapI(this.quickslotInventoryPerRow)
      + CPSnapB(this.quickslotHoverAssign) + CPSnapB(this.quickslotHealSwap);
    s += CPSnapI(this.quickslotCount) + CPSnapB(this.quickslotHideEmpty) + CPSnapI(this.quickslotHudX)
      + CPSnapI(this.quickslotHudY) + CPSnapI(this.quickslotHudScale) + CPSnapI(EnumInt(this.quickslotClear))
      + CPSnapI(EnumInt(this.cyberpsychoSlot1Key)) + CPSnapI(EnumInt(this.cyberpsychoSlot2Key))
      + CPSnapI(EnumInt(this.cyberpsychoSlot3Key)) + CPSnapI(EnumInt(this.cyberpsychoSlot4Key))
      + CPSnapI(EnumInt(this.cyberpsychoSlot5Key)) + CPSnapI(EnumInt(this.cyberpsychoSlot6Key))
      + CPSnapI(EnumInt(this.quickslotEmptySlotIcon)) + CPSnapB(this.quickslotCamoLikeSandevistan)
      + CPSnapB(this.quickslotBlackLaceAnimation);
    s += CPSnapB(this.healNoCancel) + CPSnapB(this.healKeepRegenOnSwap)
      + CPSnapB(this.healStackRegen) + CPSnapI(EnumInt(this.healChargeModel))
      + CPSnapI(this.maxDocCharges) + CPSnapF(this.maxDocRecharge)
      + CPSnapI(this.bounceBackCharges) + CPSnapF(this.bounceBackRecharge)
      + CPSnapI(this.bloodPumpCharges) + CPSnapF(this.bloodPumpRecharge);
    s += CPSnapB(this.berserkAllowRanged) + CPSnapB(this.berserkAllowHealing) + CPSnapB(this.berserkAllowGrenades)
      + CPSnapB(this.berserkKeepHudCells) + CPSnapB(this.autoBerserk) + CPSnapI(this.berserkHealthBelow) + CPSnapI(this.berserkRearmAbove)
      + CPSnapF(this.berserkMinInterval) + CPSnapB(this.overclockOnDeniedHack) + CPSnapB(this.overclockOnRamLow)
      + CPSnapI(this.overclockRamBelow) + CPSnapI(this.overclockMinHealth) + CPSnapI(this.overclockRearmRamAbove)
      + CPSnapB(this.overclockOnCrowd) + CPSnapI(this.overclockCrowdRamBelow) + CPSnapI(this.overclockCrowdEnemies)
      + CPSnapB(this.overclockAutoCancel) + CPSnapI(this.overclockCancelBelowHealth)
      + CPSnapF(this.overclockMinInterval) + CPSnapB(this.debugLog);
    s += CPSnapI(EnumInt(this.screenFxOverclock)) + CPSnapI(EnumInt(this.screenFxBerserk))
      + CPSnapI(EnumInt(this.screenFxSandevistan)) + CPSnapB(this.screenFxBlackLaceFlash);
    s += CPSnapB(this.osKeyRemoveOverclock) + CPSnapB(this.osKeyRemoveBerserk)
      + CPSnapI(EnumInt(this.cyberpsychoOverclockKey)) + CPSnapI(EnumInt(this.cyberpsychoBerserkKey));
    s += CPSnapB(this.armSwitching) + CPSnapB(this.armCycleOnKey) + CPSnapB(this.armShowName)
      + CPSnapI(EnumInt(this.cyberpsychoNextArmKey));
    s += CPSnapB(this.psychosisEnabled) + CPSnapI(this.psychosisPool) + CPSnapI(this.psychosisMaxOverload)
      + CPSnapI(this.psychosisIntervalLow) + CPSnapI(this.psychosisIntervalHigh)
      + CPSnapI(this.psychosisCooldown) + CPSnapI(this.psychosisWarning)
      + CPSnapI(this.psychosisDuration) + CPSnapB(this.psychosisHeat) + CPSnapB(this.psychosisPanic)
      + CPSnapB(this.psychosisTakeover) + CPSnapI(this.psychosisTakeoverBursts) + CPSnapI(this.psychosisTakeoverSway)
      + CPSnapB(this.psychosisTakeoverFreeAmmo)
      + CPSnapB(this.psychosisScreams)
      + CPSnapB(this.psychosisBlackout) + CPSnapI(this.psychosisBlackoutMinutes) + CPSnapI(this.psychosisDebuff)
      + CPSnapF(this.psychosisBlackLace) + CPSnapB(this.psychosisImmunoStock) + CPSnapI(this.psychosisImmunoReduction);
    return s;
  }

  public func SlotKey(index: Int32) -> EInputKey {
    switch index {
      case 0: return this.cyberpsychoSlot1Key;
      case 1: return this.cyberpsychoSlot2Key;
      case 2: return this.cyberpsychoSlot3Key;
      case 3: return this.cyberpsychoSlot4Key;
      case 4: return this.cyberpsychoSlot5Key;
      case 5: return this.cyberpsychoSlot6Key;
      default: return EInputKey.IK_None;
    }
  }

  public func SlotCount() -> Int32 {
    return CPLogic.ClampSlotCount(this.quickslotCount);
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

// Quickslots (v0.1.7): writes the read-only "Assigned" row and returns "Clear
// a slot" to No. Mod Settings has no read-only row, so this is a String
// setting the mod rewrites, the way apartment-companions does it. Called only
// from the tick (never inside a settings or menu callback, issue #20), and
// only when the text changed or a clear was done (compare before write).
// Skipped while a settings page has unsaved changes. True when Mod Settings
// took the values (or nothing had to change).
@if(ModuleExists("ModSettingsModule"))
public func CPWriteQuickslotRows(status: String, resetClear: Bool) -> Bool {
  let ms: ref<ModSettings> = ModSettings.GetInstance();
  if !IsDefined(ms) || ms.changesRequested {
    return false;
  }
  let mod: CName = n"Cyberpsycho";
  let categories: array<CName> = ModSettings.GetCategories(mod);
  let changed: Bool = false;
  for category in categories {
    let vars: array<ref<ConfigVar>> = ModSettings.GetVars(mod, category);
    for v in vars {
      let name: CName = v.GetName();
      if Equals(name, n"quickslotStatus") {
        let sv: ref<ModConfigVarString> = v as ModConfigVarString;
        if IsDefined(sv) && NotEquals(sv.GetValue(), status) {
          sv.SetValue(status);
          changed = true;
        }
      } else {
        if resetClear && Equals(name, n"quickslotClear") {
          let ev: ref<ModConfigVarEnum> = v as ModConfigVarEnum;
          if IsDefined(ev) && ev.GetValue() != 0 {
            ev.SetIndex(ev.GetIndexFor(0));
            changed = true;
          }
        }
      }
    }
  }
  if changed {
    ModSettings.AcceptChanges();
  }
  return true;
}

@if(!ModuleExists("ModSettingsModule"))
public func CPWriteQuickslotRows(status: String, resetClear: Bool) -> Bool {
  return false;
}

// v0.2.4 key migration (owner test of 0.2.3: the stored keys were still the
// 0.2.0 defaults F6 / F10 / F4, Num 3 / Num 4). Every key field whose stored
// value is exactly an old default gets the new default (CPLogic.MigratedKey);
// a key the owner chose (any other value) is never touched. Called only from
// the tick, outside menus and never inside a settings callback (issue #20);
// compares before it writes. Returns the number of keys moved, -1 when Mod
// Settings is busy (unsaved changes on a page: try again later).
@if(ModuleExists("ModSettingsModule"))
public func CPMigrateKeys() -> Int32 {
  let ms: ref<ModSettings> = ModSettings.GetInstance();
  if !IsDefined(ms) || ms.changesRequested {
    return -1;
  }
  let mod: CName = n"Cyberpsycho";
  let categories: array<CName> = ModSettings.GetCategories(mod);
  let moved: Int32 = 0;
  for category in categories {
    let vars: array<ref<ConfigVar>> = ModSettings.GetVars(mod, category);
    for v in vars {
      let kv: ref<ModConfigVarKeyBinding> = v as ModConfigVarKeyBinding;
      if IsDefined(kv) {
        let field: String = NameToString(v.GetName());
        let current: String = EnumValueToString("EInputKey", Cast<Int64>(EnumInt(kv.GetValue())));
        let target: String = CPLogic.MigratedKey(field, current);
        if StrLen(target) > 0 {
          kv.SetValue(IntEnum<EInputKey>(Cast<Int32>(EnumValueFromName(n"EInputKey", StringToName(target)))));
          CPLog("settings: " + field + " was the old default " + current + ", now " + target);
          moved += 1;
        }
      }
    }
  }
  if moved > 0 {
    ModSettings.AcceptChanges();
  }
  return moved;
}

@if(!ModuleExists("ModSettingsModule"))
public func CPMigrateKeys() -> Int32 {
  return 0;
}
