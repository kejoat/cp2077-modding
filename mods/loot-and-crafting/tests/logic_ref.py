# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Reference model of the pure logic in r6/scripts/LootAndCrafting/Logic.reds.

Each function mirrors the redscript function named in its docstring one to one,
so the decisions can be tested without the game.
"""

from __future__ import annotations

from dataclasses import dataclass

# LACClass
NONE, RANGED, MELEE, CLOTHING, WEAPON_MOD, CYBER_MOD, QUICKHACK, FOOD, JUNK, CYBERWARE = range(10)

# LACMaxQuality
MAX_NONE, MAX_COMMON, MAX_UNCOMMON, MAX_RARE, MAX_EPIC, MAX_LEGENDARY = range(6)

# LACVerdict
(SCRAP, OTHER_MOD, NO_RULE, SILENT, PURCHASED, CRAFTED, NOT_LOOTED, PROTECTED, EQUIPPED, FAVOURITE, BROKEN,
 UNKNOWN_QUALITY, QUALITY_TOO_HIGH, NOT_DISASSEMBLABLE) = range(14)

_CLASSES = {
    RANGED: ["Wea_AssaultRifle", "Wea_Handgun", "Wea_Revolver", "Wea_Rifle", "Wea_PrecisionRifle",
             "Wea_SniperRifle", "Wea_Shotgun", "Wea_ShotgunDual", "Wea_SubmachineGun", "Wea_LightMachineGun",
             "Wea_HeavyMachineGun", "Wea_GrenadeLauncher"],
    MELEE: ["Wea_Axe", "Wea_Chainsword", "Wea_Hammer", "Wea_Katana", "Wea_Knife", "Wea_LongBlade", "Wea_Machete",
            "Wea_Melee", "Wea_OneHandedClub", "Wea_ShortBlade", "Wea_Sword", "Wea_TwoHandedClub"],
    CLOTHING: ["Clo_Face", "Clo_Feet", "Clo_Head", "Clo_InnerChest", "Clo_Legs", "Clo_OuterChest"],
    WEAPON_MOD: ["Prt_Mod", "Prt_RangedMod", "Prt_PowerMod", "Prt_TechMod", "Prt_SmartMod", "Prt_AR_SMG_LMGMod",
                 "Prt_HandgunMod", "Prt_Precision_Sniper_RifleMod", "Prt_ShotgunMod", "Prt_MeleeMod", "Prt_BladeMod",
                 "Prt_BluntMod", "Prt_ThrowableMod", "Prt_Muzzle", "Prt_HandgunMuzzle", "Prt_RifleMuzzle",
                 "Prt_Scope", "Prt_ShortScope", "Prt_LongScope", "Prt_PowerSniperScope", "Prt_TechSniperScope"],
    CYBER_MOD: ["Prt_Fragment", "Prt_Capacitor"],
    QUICKHACK: ["Prt_Program"],
    FOOD: ["Con_Edible", "Con_LongLasting"],
    JUNK: ["Gen_Junk", "Gen_Jewellery"],
    CYBERWARE: ["Cyberware", "Cyb_Ability", "Cyb_HealingAbility", "Cyb_Launcher", "Cyb_MantisBlades",
                "Cyb_NanoWires", "Cyb_StrongArms"],
}
_TYPE_TO_CLASS = {t: c for c, types in _CLASSES.items() for t in types}


def classify(item_type: str) -> int:
    """LACClassify."""
    return _TYPE_TO_CLASS.get(item_type, NONE)


@dataclass
class Facts:
    """LACScrapFacts."""

    other_scrapper: bool = False
    max_quality: int = MAX_NONE
    tier: int = 0
    silent: bool = False
    purchased: bool = False
    crafted: bool = False
    only_looted: bool = True
    looted: bool = True
    protected: bool = False
    equipped: bool = False
    favourite: bool = False
    broken: bool = False
    can_disassemble: bool = True


def decide(f: Facts) -> int:
    """LACDecide: cheapest checks first; the first failing rule names the verdict."""
    if f.other_scrapper:
        return OTHER_MOD
    if f.max_quality <= 0:
        return NO_RULE
    if f.silent:
        return SILENT
    if f.purchased:
        return PURCHASED
    if f.crafted:
        return CRAFTED
    if f.only_looted and not f.looted:
        return NOT_LOOTED
    if f.protected:
        return PROTECTED
    if f.equipped:
        return EQUIPPED
    if f.favourite:
        return FAVOURITE
    if f.broken:
        return BROKEN
    if f.tier < 0 or f.tier > 4:
        return UNKNOWN_QUALITY
    if f.tier + 1 > f.max_quality:
        return QUALITY_TOO_HIGH
    if not f.can_disassemble:
        return NOT_DISASSEMBLABLE
    return SCRAP


def tier_from_stat(q: float) -> int:
    """LACTierFromStat."""
    t = int(q + 0.01)
    if q < -0.01 or t > 4:
        return -1
    return t


def tier_from_record_value(v: int) -> int:
    """LACTierFromRecordValue (Quality record value 0..10, -1 random/iconic)."""
    if v < 0:
        return -1
    return min(v // 2, 4)


def is_looted(add_time: float, loot_time: float, window: float) -> bool:
    """LACIsLooted."""
    if loot_time < 0.0:
        return False
    return add_time - window <= loot_time <= add_time + window


def linear_m(kc: float, kl: float) -> float:
    """LACLinearM."""
    return 0.0 if kl <= 0.0 else kl


def linear_a(kc: float, kl: float) -> float:
    """LACLinearA."""
    return 0.0 if kl <= 0.0 else kc / kl - 1.0


def linear_b(kc: float, kl: float) -> float:
    """LACLinearB."""
    return 0.0 if kl <= 0.0 else (kl - kc) / (4.0 * kl)


def linear_factor(kc: float, kl: float, tier: int) -> float:
    """LACLinearFactor: M * (1 + A + B * quality)."""
    return linear_m(kc, kl) * (1.0 + linear_a(kc, kl) + linear_b(kc, kl) * tier)


def game_price_factor(m: float, am_terms: list[float]) -> float:
    """How the game combines the mod's modifiers with other AdditiveMultiplier terms
    of the same sellPrice list: Multiplier x (1 + sum of AdditiveMultipliers)."""
    return m * (1.0 + sum(am_terms))


def filter_recipes(keys: list[str | None], ranks: list[int], collapse: bool) -> list[bool]:
    """LACFilterRecipes. keys[i] None = never filtered; ranks[i] < 0 = never filtered."""
    best: dict[str, int] = {}
    for k, r in zip(keys, ranks):
        if k is not None and r >= 0:
            if k not in best or r > best[k]:
                best[k] = r
    taken: set[str] = set()
    keep = []
    for k, r in zip(keys, ranks):
        ok = True
        if k is not None and r >= 0:
            if r < best[k]:
                ok = False
            elif collapse:
                if k in taken:
                    ok = False
                else:
                    taken.add(k)
        keep.append(ok)
    return keep
