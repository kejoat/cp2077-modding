// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// All player-facing texts (English, v0.2.0). Pure functions, mirrored by
// tests/apco_ref.py; the tests check that every text there appears here.

module ApartmentCompanions

public abstract class ApcoTexts {
  public static func IguanaStatus(stage: ApcoIguanaStage, elapsed: Int32, remaining: Int32, exact: Bool, byMod: Bool) -> String {
    switch stage {
      case ApcoIguanaStage.Off:
        return "Iguana features are off.";
      case ApcoIguanaStage.NoEggYet:
        return "No iguana egg yet. It lies in Yorinobu's penthouse in Konpeki Plaza during \"The Heist\". Take it there: it can't be picked up later.";
      case ApcoIguanaStage.EggMissed:
        return "The iguana egg was not taken during \"The Heist\" and can't be found later. Turn on \"Restore missed egg\" to get it back.";
      case ApcoIguanaStage.EggWaitPlayingForTime:
        return "You carry the iguana egg. Keep it: after \"Playing for Time\", place it in the bowl in V's apartment (Megabuilding H10).";
      case ApcoIguanaStage.EggReady:
        return "Place the iguana egg in the bowl in V's apartment (Megabuilding H10) to start hatching.";
      case ApcoIguanaStage.Incubating:
        return ApcoTexts.Incubating(elapsed, remaining, exact);
      case ApcoIguanaStage.Hatched:
        if byMod {
          return "The iguana has hatched (sped up by Apartment Companions).";
        }
        return "The iguana has hatched.";
      default:
        return "";
    }
  }

  public static func Incubating(elapsed: Int32, remaining: Int32, exact: Bool) -> String {
    if elapsed < 0 {
      return "Iguana egg placed. Tracking starts with the next update.";
    }
    if remaining <= 0 {
      return "The iguana egg is hatching now.";
    }
    if exact {
      return "Iguana egg placed " + ApcoLogic.FormatDuration(elapsed) + " ago. Hatches within "
        + ApcoLogic.FormatDaysUp(remaining) + ".";
    }
    return "Iguana egg placed before the mod was installed (tracked for " + ApcoLogic.FormatDuration(elapsed)
      + "). Hatches within " + ApcoLogic.FormatDaysUp(remaining) + ".";
  }

  public static func CatStatus(stage: ApcoCatStage, hasFood: Bool) -> String {
    switch stage {
      case ApcoCatStage.Off:
        return "Cat hints are off.";
      case ApcoCatStage.Adopted:
        return "Nibbles is adopted.";
      case ApcoCatStage.BeforePlayingForTime:
        return "Nibbles, the stray cat outside V's apartment door (Megabuilding H10), can be adopted after \"Playing for Time\".";
      case ApcoCatStage.Ready:
        if hasFood {
          return "You carry cat food. Leave it at the spot outside V's apartment door, walk away, come back after about 4 hours and pick Nibbles up.";
        }
        return "To adopt Nibbles: buy cat food from a food vendor, leave it at the spot outside V's apartment door, walk away, come back after about 4 hours and pick the cat up.";
      default:
        return "";
    }
  }

  public static func HeistNearEgg() -> String {
    return "There's an iguana egg in this penthouse. Take it: it can hatch in V's apartment later.";
  }

  public static func EggTaken() -> String {
    return "Iguana egg taken. After \"Playing for Time\", place it in the bowl in V's apartment.";
  }

  public static func EggRestored() -> String {
    return "The missed iguana egg is back in your inventory.";
  }

  public static func Hatched() -> String {
    return "The iguana has hatched. It's waiting in V's apartment.";
  }

  public static func NothingToHatch() -> String {
    return "Hatch now: there is no egg in the bowl.";
  }

  // Petting (v0.2.0): the prompt and the message after petting. Since 0.2.7
  // the title is the caption tag of a dialog hub (shown in capitals, like the
  // iguana's "IGUANA") and the action its yellow choice.
  public static func PetPromptTitle() -> String {
    return "Nibbles";
  }

  public static func PetPromptAction() -> String {
    return "Pet";
  }

  public static func Petted(purr: Bool, buff: Bool) -> String {
    let text: String = "You pet Nibbles.";
    if purr {
      text += " Nibbles purrs.";
    }
    if buff {
      text += " Purring Companion: stamina regenerates 5% faster for 10 minutes.";
    }
    return text;
  }

  public static func StatusPlaceholder() -> String {
    return "Load a save to see the status.";
  }
}
