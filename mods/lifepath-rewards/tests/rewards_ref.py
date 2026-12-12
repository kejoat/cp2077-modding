# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Reference model of the pure decision logic in r6/scripts/LifepathRewards.

Each function mirrors a redscript function of the same name in Rewards.reds one
to one, so the logic can be tested without the game. The per-reward flow of
System.reds (Process, OnTriggerFact) is modelled by `process` and `on_trigger`.
"""

from __future__ import annotations

# gamedataLifePath
CORPORATE, NOMAD, STREETKID, COUNT, INVALID = range(5)
# LPRReward
TUNED_ARCH, GALENA, JACKET, OUTFITS, STICKERS, APPARITION = range(6)
ALL_REWARDS = [TUNED_ARCH, GALENA, JACKET, OUTFITS, STICKERS, APPARITION]
# LPRStep
WAIT, GRANT = range(2)
# LPRArchAction
ALREADY_OWNED, CHECK_FAILED, SET_FACT, ENABLE_TUNED, REPLACE_NORMAL = range(5)
# markers
MARKER_NONE, MARKER_DUE, MARKER_GRANTED, MARKER_DECLINED = range(4)

OWNER = {
    TUNED_ARCH: NOMAD,
    GALENA: NOMAD,
    JACKET: STREETKID,
    APPARITION: CORPORATE,
    OUTFITS: INVALID,
    STICKERS: INVALID,
}

TRIGGER_FACTS = {
    TUNED_ARCH: ["q003_jackie_met_motorcycle"],
    GALENA: ["q103_done"],
    JACKET: ["sq018_done"],
    OUTFITS: ["q001_checked_stash", "q001_01_go_to_sleep_done"],
    STICKERS: ["q000_done"],
    APPARITION: ["q110_done"],
}

MARKER_FACT = {
    TUNED_ARCH: "lpr_tuned_arch",
    GALENA: "lpr_galena",
    JACKET: "lpr_semurai_jacket",
    OUTFITS: "lpr_outfits",
    STICKERS: "lpr_stickers",
    APPARITION: "lpr_apparition",
}

OUTFIT_OF = {
    CORPORATE: ["Items.Q000_Corpo_FormalJacket2", "Items.Q000_Corpo_FormalJacket", "Items.Q000_Corpo_FormalPants",
                "Items.Q000_Corpo_FormalShoes"],
    NOMAD: ["Items.Q000_Nomad_noPatch_Vest", "Items.Q000_Nomad_Vest", "Items.Q000_Nomad_TShirt",
            "Items.Q000_Nomad_Pants", "Items.Q000_Nomad_Boots"],
    STREETKID: ["Items.Q000_StreetKid_TShirt", "Items.Q000_StreetKid_Pants", "Items.Q000_StreetKid_Shoes"],
}

STICKER_IDS = ["PhotoModeStickers.txt_034", "PhotoModeStickers.txt_033", "PhotoModeStickers.txt_032"]


def outfit_of(lp):
    """LPROutfitOf"""
    return list(OUTFIT_OF.get(lp, []))


def outfit_items_for(lp):
    """LPROutfitItemsFor: the outfits of the two other lifepaths."""
    result = []
    if lp in (INVALID, COUNT):
        return result
    for p in (CORPORATE, NOMAD, STREETKID):
        if p != lp:
            result.extend(outfit_of(p))
    return result


def applies(master, toggle, lifepath, owner):
    """LPRApplies"""
    if not master or not toggle:
        return False
    if lifepath in (INVALID, COUNT):
        return False
    return owner != lifepath


def should_mark_due(applies_, value, marker):
    """LPRShouldMarkDue"""
    return applies_ and value > 0 and marker == MARKER_NONE


def decide(applies_, trigger_passed, marker, catch_up):
    """LPRDecide"""
    if not applies_:
        return WAIT
    if marker >= MARKER_GRANTED:
        return WAIT
    if marker == MARKER_DUE:
        return GRANT
    if not trigger_passed:
        return WAIT
    return GRANT if catch_up else WAIT


def arch_decide(tuned_owned, normal_owned, heroes_done, check_passed):
    """LPRArchDecide"""
    if tuned_owned:
        return ALREADY_OWNED
    if not check_passed:
        return CHECK_FAILED
    if normal_owned:
        return REPLACE_NORMAL
    if heroes_done:
        return ENABLE_TUNED
    return SET_FACT


def check_passes(player_value, check_value):
    """LPRCheckPasses"""
    return player_value >= check_value


def marker_after(given, wanted):
    """LPRMarkerAfter"""
    if wanted > 0 and given == 0:
        return MARKER_DECLINED
    return MARKER_GRANTED


def trigger_value(r, facts):
    """RewardSystem.TriggerValue: highest value of the reward's trigger facts."""
    return max([facts.get(f, 0) for f in TRIGGER_FACTS[r]] + [0])


def on_trigger(facts, lifepath, settings):
    """RewardSystem.OnTriggerFact: mark every applicable reward whose trigger is set as due."""
    for r in ALL_REWARDS:
        a = applies(settings["enabled"], settings[r], lifepath, OWNER[r])
        if should_mark_due(a, trigger_value(r, facts), facts.get(MARKER_FACT[r], 0)):
            facts[MARKER_FACT[r]] = MARKER_DUE


def process(facts, lifepath, settings):
    """RewardSystem.Process without the grant side effects: the rewards to grant now."""
    if not settings["enabled"]:
        return []
    due = []
    for r in ALL_REWARDS:
        a = applies(settings["enabled"], settings[r], lifepath, OWNER[r])
        step = decide(a, trigger_value(r, facts) > 0, facts.get(MARKER_FACT[r], 0), settings["catch_up"])
        if step == GRANT:
            due.append(r)
    return due


def default_settings(**overrides):
    s = {"enabled": True, "catch_up": True}
    s.update({r: True for r in ALL_REWARDS})
    s.update(overrides)
    return s
