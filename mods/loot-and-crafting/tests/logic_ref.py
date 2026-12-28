# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Reference model of the pure logic in r6/scripts/LootAndCrafting/Logic.reds.

Each function mirrors the redscript function named in its docstring one to one,
so the decisions can be tested without the game.
"""

from __future__ import annotations

import math
from dataclasses import dataclass

# LACClass
NONE, RANGED, MELEE, CLOTHING, WEAPON_MOD, CYBER_MOD, QUICKHACK, FOOD, JUNK, CYBERWARE = range(10)

# LACMaxQuality
MAX_NONE, MAX_COMMON, MAX_UNCOMMON, MAX_RARE, MAX_EPIC, MAX_LEGENDARY = range(6)

# LACVerdict
(SCRAP, OTHER_MOD, NO_RULE, SILENT, PURCHASED, CRAFTED, NOT_LOOTED, PROTECTED, EQUIPPED, FAVOURITE, BROKEN,
 UNKNOWN_QUALITY, QUALITY_TOO_HIGH, NOT_DISASSEMBLABLE, JUNK_KEPT, VALUABLE) = range(16)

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
    keep_junk: bool = False
    keep_valuable: bool = False
    value_known: bool = False
    sell_value: int = 0
    min_value: int = 0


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
    if f.keep_junk:
        return JUNK_KEPT
    if f.keep_valuable and f.value_known and f.sell_value >= f.min_value:
        return VALUABLE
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


RECIPE_EXEMPT_TYPES = ["Gen_CraftingMaterial", "Con_Ammo", "Con_Edible", "Con_Inhaler", "Con_Injector",
                       "Con_LongLasting", "Con_Skillbook", "Gad_Grenade"]


def recipe_rank(quality_value: int, plus_plus: bool) -> int:
    """LACRecipeRank: quality record value; Legendary with the ++ marker counts as Legendary++ (10)."""
    if quality_value < 0:
        return -1
    if plus_plus and 8 <= quality_value < 10:
        return 10
    return quality_value


def recipe_exempt(item_type: str | None, crafting_part: bool) -> bool:
    """LACRecipeExempt (learn by scrapping): components (tag CraftingPart / Gen_CraftingMaterial), ammo, consumables,
    grenades."""
    if crafting_part:
        return True
    return item_type in RECIPE_EXEMPT_TYPES


# 0.4.9 (issue #48): the hide-lower filter's own list; grenades and healing items are filtered.
RECIPE_HIDE_EXEMPT_TYPES = ["Gen_CraftingMaterial", "Con_Ammo", "Con_Edible", "Con_LongLasting", "Con_Skillbook"]

# LACRecipeConsumableType: the family of these is vanilla's consumable tag.
CONSUMABLE_FAMILY_TYPES = ["Gad_Grenade", "Con_Inhaler", "Con_Injector"]

# ConsumablesChargesHelper.GetConsumableTag (2.51 scripts): the first tag of this list the record has, else "None".
CONSUMABLE_TAGS = ["FragGrenade", "FlashGrenade", "SmokeGrenade", "EMPGrenade", "BiohazardGrenade",
                   "IncendiaryGrenade", "ReconGrenade", "CuttingGrenade", "Inhaler", "Injector"]


def recipe_hide_exempt(item_type: str | None, crafting_part: bool) -> bool:
    """LACRecipeHideExempt: components, ammo, food and drink, boosters, skill shards."""
    if crafting_part:
        return True
    return item_type in RECIPE_HIDE_EXEMPT_TYPES


def consumable_tag(tags) -> str:
    """ConsumablesChargesHelper.GetConsumableTag."""
    for tag in CONSUMABLE_TAGS:
        if tag in (tags or []):
            return tag
    return "None"


def recipe_family_key(e: dict) -> tuple:
    """LACRecipeTable.FamilyOf: grenades and healing items by (consumable tag, type), everything else by
    (display-name key, label, type, iconic)."""
    if e.get("type") in CONSUMABLE_FAMILY_TYPES:
        tag = consumable_tag(e.get("tags"))
        if tag != "None":
            return ("consumable", tag, e.get("type"))
    return (e["name"], e.get("label", e["name"]), e.get("type"), e.get("iconic", False))


def filter_recipes(families: list[int], ranks: list[int], twins: list[int], collapse: bool,
                   needed: list[bool] | None = None) -> list[bool]:
    """LACFilterRecipes. families[i] / ranks[i] < 0 = never filtered; twins[i] < 0 = unique; needed[i]: a better
    listed recipe is crafted from this one (0.4.18, needed_steps).

    A recipe is hidden only when the list holds a recipe of the same family with a higher rank and it is not needed.
    With collapse, only the first recipe of a twin group (identical records) stays.
    """
    best: dict[int, int] = {}
    for f, r in zip(families, ranks):
        if f >= 0 and r >= 0:
            best[f] = max(best.get(f, -1), r)
    taken: set[int] = set()
    keep = []
    for f, r, t, need in zip(families, ranks, twins, needed or [False] * len(families)):
        ok = True
        if f >= 0 and r >= 0:
            if r < best[f] and not need:
                ok = False
            elif collapse and t >= 0:
                if t in taken:
                    ok = False
                else:
                    taken.add(t)
        keep.append(ok)
    return keep


class RecipeTable:
    """LACRecipeTable: dense family and twin indices (keys are tuples here, CName/label/type/iconic in game)."""

    def __init__(self):
        self.families: list[tuple] = []
        self.twins: list[tuple] = []

    def family_of(self, key: tuple) -> int:
        if key not in self.families:
            self.families.append(key)
        return self.families.index(key)

    def twin_of(self, family: int, rank: int, package) -> int:
        if package is None:
            return -1
        key = (family, rank, package)
        if key not in self.twins:
            self.twins.append(key)
        return self.twins.index(key)


def filter_recipe_list(entries: list[dict], collapse: bool) -> list[bool]:
    """The GetRecipesList wrapper: entries are dicts with name, label, type, iconic, crafting_part,
    quality, plus_plus, package, tags (record data of each target)."""
    table = RecipeTable()
    families, ranks, twins = [], [], []
    for e in entries:
        f = r = t = -1
        if not recipe_hide_exempt(e.get("type"), e.get("crafting_part", False)) and e.get("name"):
            r = recipe_rank(e["quality"], e.get("plus_plus", False))
            if r >= 0:
                f = table.family_of(recipe_family_key(e))
                t = table.twin_of(f, r, e.get("package"))
        families.append(f)
        ranks.append(r)
        twins.append(t)
    return filter_recipes(families, ranks, twins, collapse)


def keeps_chain_steps(item_type: str, mod_chain: bool, quickhack_chain: bool) -> bool:
    """LACKeepsChainSteps (0.4.18)."""
    if item_type == "Prt_Program":
        return quickhack_chain
    return mod_chain and classify(item_type) == WEAPON_MOD


def needed_steps(listed: list[str], lower: dict[str, str]) -> list[bool]:
    """LACNeededSteps (0.4.18): ``lower`` = {recipe: the piece one tier lower it is crafted from}, already limited to
    the chains that are switched on. Steps between that are not listed do not break the walk."""
    steps: list[str] = []
    for step in listed:
        for _ in range(5):
            step = lower.get(step, "")
            if not step or step in steps:
                break
            steps.append(step)
    return [x in steps for x in listed]


# Learn recipes by scrapping (LACLearnSource)
LEARN_NONE, LEARN_OWN, LEARN_FAMILY = range(3)


def learn_source(guarded: bool, exempt: bool, cyberware: bool, own_listed: bool, weapon: bool) -> int:
    """LACLearnSourceFor. own_listed: the record is in LACLearnableRecipeTargets (RecipeTargets.reds)."""
    if guarded or exempt or cyberware:
        return LEARN_NONE
    if own_listed:
        return LEARN_OWN
    if weapon:
        return LEARN_FAMILY
    return LEARN_NONE


def learn_rank(tier: int) -> int:
    """LACLearnRank: weapon tier 0..4 to the recipe's quality record value (Plus ignored)."""
    if tier < 0 or tier > 4:
        return -1
    return tier * 2


def tier_label(rank: int) -> str:
    """LACTierLabel (and LACTierText in English)."""
    if rank < 0:
        return ""
    if rank >= 10:
        return "Tier 5++"
    return f"Tier {rank // 2 + 1}" + ("+" if rank % 2 == 1 else "")


LEARN_MESSAGE_NAMES = 4  # LACLearnMessageNames


def learn_message(names: list[str], more: int) -> str:
    """LACLearnMessage with the English texts."""
    if not names and more <= 0:
        return ""
    msg = ("Recipe learned: " if len(names) + more == 1 else "Recipes learned: ") + ", ".join(names)
    if more > 0:
        msg += f" and {more} more"
    return msg


class LearnBatch:
    """LACSystem.NoteLearnedRecipe / FlushLearnedRecipes: names of one batch, one message."""

    def __init__(self):
        self.names: list[str] = []
        self.more = 0
        self.pending = False
        self.scheduled = 0

    def note(self, label: str):
        if len(self.names) < LEARN_MESSAGE_NAMES:
            self.names.append(label)
        else:
            self.more += 1
        if not self.pending:
            self.pending = True
            self.scheduled += 1

    def flush(self) -> str:
        self.pending = False
        msg = learn_message(self.names, self.more)
        self.names, self.more = [], 0
        return msg


# Crafting screen (0.2.3): hide-lower toggle and neutral recipe icons

def hide_button_title(on: bool) -> str:
    """LACHideButtonTitle with the English texts."""
    return "Hide lower-quality recipes: " + ("ON" if on else "OFF")


def toggle_state_name(on: bool, hover: bool) -> str:
    """LACToggleStateName: states of the vanilla filter button style."""
    if on:
        return "ToggledHover" if hover else "Toggled"
    return "Hover" if hover else "Default"


PERSIST_NOTHING, PERSIST_LATER, PERSIST_WRITE = range(3)  # LACPersistStep


def persist_step(dirty: bool, menu_open: bool, busy: bool) -> int:
    """LACPersistStepFor."""
    if not dirty:
        return PERSIST_NOTHING
    if menu_open or busy:
        return PERSIST_LATER
    return PERSIST_WRITE


def neutral_icon_applies(option: bool, crafting_context: bool, has_recipe: bool) -> bool:
    """LACNeutralIconApplies."""
    return option and crafting_context and has_recipe


class PersistModel:
    """LACSystem: FlipHideLower / OnCraftingMenuOpened / OnCraftingMenuClosed / PersistHideLower,
    with Mod Settings as `stored` (compare before write, AcceptChanges counted in `writes`)."""

    def __init__(self, stored: bool):
        self.stored = stored
        self.value = stored  # LACSettings.hideLowerRecipes (in memory)
        self.wanted = stored
        self.dirty = False
        self.pending = False
        self.menu_open = False
        self.scheduled = 0
        self.writes = 0

    def open_menu(self):
        self.menu_open = True

    def flip(self) -> bool:
        self.value = not self.value
        self.wanted = self.value
        self.dirty = True
        return self.value

    def close_menu(self):
        self.menu_open = False
        if not self.dirty or self.pending:
            return
        self.pending = True
        self.scheduled += 1

    def other_mod_accepts(self):
        """Another mod's AcceptChanges pushes the stored values into every listener class."""
        self.value = self.stored

    def fire_delay(self):
        self.pending = False
        if persist_step(self.dirty, self.menu_open, False) != PERSIST_WRITE:
            return
        self.dirty = False
        self.value = self.wanted
        if self.stored != self.wanted:
            self.stored = self.wanted
            self.writes += 1


# ----- 0.2.5 recipe decisions (issue #12, owner decisions P1-P4) -----

# gamedataQuality enum values of the 2.51 scripts (alphabetical order).
GAMEDATA_QUALITY = {"Common": 0, "CommonPlus": 1, "Epic": 2, "EpicPlus": 3, "Iconic": 4, "Legendary": 5,
                    "LegendaryPlus": 6, "LegendaryPlusPlus": 7, "Random": 8, "Rare": 9, "RarePlus": 10,
                    "Uncommon": 11, "UncommonPlus": 12}
TIER_NAMES = ["Common", "Uncommon", "Rare", "Epic", "Legendary"]
RANDOM_RECIPE_STEPS = [("Uncommon", 75), ("Rare", 55), ("Epic", 35), ("Legendary", 15)]


def vanilla_random_recipe_cost(expected_tier: int) -> dict[str, int]:
    """CraftingSystem.GetItemCraftingCost (2.51) for a Quality.Random target: `expectedQuality >= <Quality>` on the
    alphabetical gamedataQuality values. Component tier -> amount."""
    expected = GAMEDATA_QUALITY[TIER_NAMES[expected_tier]]
    return {q: a for q, a in RANDOM_RECIPE_STEPS if expected >= GAMEDATA_QUALITY[q]}


def random_recipe_extra(expected_tier: int, step: int) -> int:
    """LACRandomRecipeExtra: step 1 Uncommon .. 4 Legendary components, cumulative by the expected tier."""
    if step < 1 or step > 4 or expected_tier < step:
        return 0
    return RANDOM_RECIPE_STEPS[step - 1][1]


def fixed_random_recipe_cost(expected_tier: int) -> dict[str, int]:
    """The cost the 0.2.5 wrapper builds (before the perk reduction)."""
    return {q: random_recipe_extra(expected_tier, i + 1) for i, (q, _a) in enumerate(RANDOM_RECIPE_STEPS)
            if random_recipe_extra(expected_tier, i + 1) > 0}


def quality_name_tier(name: str) -> int:
    """LACQualityNameTier."""
    return {"Uncommon": 1, "Rare": 2, "Epic": 3, "Legendary": 4}.get(name, 0)


def reduced_cost(quantity: int, reduction: float) -> int:
    """LACReducedCost = vanilla's CraftingCostReduction step."""
    import math
    if reduction > 0.0 and quantity > 1:
        return math.ceil(quantity * (1.0 - reduction))
    return quantity


# LACLearnAction
ACTION_NONE, ACTION_ADD, ACTION_UNHIDE = range(3)


def learn_action_for(known: bool, hidden: bool, hide_lower: bool, higher_known: bool, copy_known: bool) -> int:
    """LACLearnActionFor (P2)."""
    if not known:
        return ACTION_NONE if copy_known else ACTION_ADD
    if not hidden:
        return ACTION_NONE
    if hide_lower and higher_known:
        return ACTION_NONE
    return ACTION_UNHIDE


def learnable_allowed(listed: bool, gap: bool, fill_gaps: bool) -> bool:
    """LACLearnableAllowed (P3)."""
    if not listed:
        return False
    return not gap or fill_gaps


def vendor_drops_recipe(only_by_scrapping: bool, learn_on: bool, is_recipe: bool, target_learnable: bool,
                        scrap_source_gone: bool = False) -> bool:
    """LACVendorDropsRecipe (P4; 0.4.0: never when the switches took the scrap source away)."""
    return only_by_scrapping and learn_on and is_recipe and target_learnable and not scrap_source_gone


# -- 0.3.0: crafting-first economy (owner, 2026-12-13) --------------------------------------------------------------

LOOT_GRENADE, LOOT_HEALTH, LOOT_QHCOMP, LOOT_MOD = 1, 2, 3, 4
LOOT_COMPONENT, LOOT_QUICKHACK, LOOT_QHRECIPE = 5, 6, 7  # 0.4.0


def loot_gate_open(cls: int, no_consumable_loot: bool, no_mod_loot: bool, no_component_loot: bool = False,
                   quickhack_recipes: bool = False) -> bool:
    """LACLootGateOpenFor (items 1 and 3; 0.4.0 classes)."""
    if cls in (1, 2):
        return not no_consumable_loot
    if cls in (3, 5):
        return not no_component_loot
    if cls == 4:
        return not no_mod_loot
    if cls in (6, 7):
        return not quickhack_recipes
    return True


def loot_swap_open(cls: int, no_consumable_loot: bool, no_component_loot: bool, quickhack_recipes: bool,
                   netrunner: bool) -> bool:
    """LACLootSwapOpenFor (0.4.0): the twin that drops the recipe, and the netrunner component drop."""
    if cls in (1, 2):
        return no_consumable_loot
    if cls == 6:
        return quickhack_recipes
    if cls == 3:
        return no_component_loot and netrunner
    return False


def vendor_drops_item(cls: int, no_grenades: bool, no_health: bool, no_qh_components: bool,
                      no_item_components: bool = False) -> bool:
    """LACVendorDropsItem (item 1, vendor stock; 0.4.0 item components)."""
    return {1: no_grenades, 2: no_health, 3: no_qh_components, 5: no_item_components}.get(cls, False)


# -- 0.4.0: progression package (owner, 2026-12-13) -----------------------------------------------------------------

QUALITY_RANK = {"Common": 0, "CommonPlus": 1, "Uncommon": 2, "UncommonPlus": 3, "Rare": 4, "RarePlus": 5, "Epic": 6,
                "EpicPlus": 7, "Legendary": 8, "LegendaryPlus": 9, "LegendaryPlusPlus": 10}


def quality_rank(q: str) -> int:
    """LACQualityRank."""
    return QUALITY_RANK.get(q, -1)


def fee_tier(rank: int) -> int:
    """LACFeeTier: 0..4, 5 for Tier 5++."""
    if rank >= 10:
        return 5
    if rank < 0:
        return 0
    return rank // 2


def fee(base: int, mult_pct: int, tier: int, category_pct: int) -> int:
    """LACFee (item 9)."""
    if base <= 0 or category_pct <= 0:
        return 0
    return int(math.floor(base * (mult_pct / 100.0) ** tier * category_pct / 100.0 + 0.5))


HALF_FEE_TYPES = {"Gad_Grenade", "Con_Inhaler", "Con_Injector", "Prt_Mod", "Prt_BladeMod", "Prt_BluntMod",
                  "Prt_MeleeMod", "Prt_PowerMod", "Prt_SmartMod", "Prt_TechMod", "Prt_ThrowableMod", "Prt_RangedMod",
                  "Prt_HandgunMod", "Prt_ShotgunMod", "Prt_AR_SMG_LMGMod", "Prt_Precision_Sniper_RifleMod",
                  "Prt_Muzzle", "Prt_HandgunMuzzle", "Prt_RifleMuzzle", "Prt_Scope", "Prt_ShortScope",
                  "Prt_LongScope", "Prt_PowerSniperScope", "Prt_TechSniperScope"}


def fee_category_pct(item_type: str) -> int:
    """LACFeeCategoryPct."""
    if item_type in ("Con_Ammo", "Gen_CraftingMaterial"):
        return 0
    return 50 if item_type in HALF_FEE_TYPES else 100


def scrap_yield(quantity: int, pct: int) -> int:
    """LACScrapYield (item 7)."""
    if quantity <= 0:
        return quantity
    return max(1, int(math.floor(quantity * pct / 100.0 + 0.5)))


CRAFTED_UPGRADE_CAP = 10  # LACCraftedUpgradeCap: effective tier rank of Tier 5++ (0.4.6; was 9 = 5+)


def crafted_upgrade_target(switch_on: bool, weapon: bool, iconic_or_quest: bool, crafted: bool,
                           quality_tier: int) -> bool:
    """LACCraftedUpgradeTarget (item 1, 0.4.3): the crafted-Legendary rule owns the item (rank independent)."""
    return switch_on and weapon and not iconic_or_quest and crafted and quality_tier == 4


def upgrade_allowed(switch_on: bool, weapon: bool, iconic_or_quest: bool, crafted: bool, quality_tier: int,
                    rank: int) -> bool:
    """LACUpgradeAllowed (item 1, 0.4.3)."""
    if not switch_on or not weapon or iconic_or_quest:
        return True
    return crafted and quality_tier == 4 and rank < CRAFTED_UPGRADE_CAP


def effective_rank(quality_tier: int, plus: int) -> int:
    """BaseStats.EffectiveTier = Quality x 2 + IsItemPlus (base_values.tweak)."""
    return quality_tier * 2 + plus


def upgrade_listed(switch_on: bool, iconic: bool, weapon: bool, quest: bool, crafted: bool, quality_tier: int,
                   plus: int) -> bool:
    """Upgrade tab list (0.4.3): vanilla lists iconic weapons (below max tier); the wrap adds crafted Legendary
    weapons below 5++ (0.4.6)."""
    if iconic:
        return True
    rank = effective_rank(quality_tier, plus)
    return crafted_upgrade_target(switch_on, weapon, quest, crafted, quality_tier) \
        and upgrade_allowed(switch_on, weapon, quest, crafted, quality_tier, rank)


def upgrade_step(quality_tier: int, plus: int, was_upgraded: float) -> tuple[int, float]:
    """CraftingSystem.UpgradeItem wrap for the crafted rule: vanilla raises WasItemUpgraded, the wrap restores it
    and raises IsItemPlus by one. Returns (plus, was_upgraded) afterwards."""
    return plus + 1, was_upgraded


def caps_loot(switch_on: bool, weapon: bool, iconic_or_quest: bool, crafted: bool, purchased: bool, tier: int,
              has_legendary_recipe: bool) -> bool:
    """LACCapsLoot (item 2)."""
    return switch_on and weapon and not iconic_or_quest and not crafted and not purchased and tier >= 4 \
        and has_legendary_recipe


def part_chain_pieces(slider: int) -> int:
    """LACPartChainPieces."""
    return max(1, min(5, slider))


def chain_totals(x: int, y: int, top_tier: int = 4, common_components: int = 10) -> dict[int, int]:
    """Components (by tier 0..4) a mod of `top_tier` costs from scratch with the part chain (Common from
    `common_components` Tier 1 components). For the README table."""
    out = {t: 0 for t in range(top_tier + 1)}
    pieces = 1
    for t in range(top_tier, 0, -1):
        out[t] += pieces * y
        pieces *= x
    out[0] += pieces * common_components
    return out


def can_remove_part(rules_on: bool, legacy_unequip: bool, weapon_part: bool, part_iconic: bool, weapon_mod: bool,
                    vanilla_allows: bool, weapon_free: bool) -> bool:
    """LACCanRemovePart (item 5, owner decision: parts are fixed once installed, except on iconic/quest weapons)."""
    if rules_on and weapon_part and not part_iconic:
        return weapon_free
    if vanilla_allows:
        return True
    return legacy_unequip and weapon_mod


def blocks_replace(rules_on: bool, occupied: bool, weapon_part: bool, part_iconic: bool, weapon_free: bool) -> bool:
    """LACBlocksReplace (item 5)."""
    return rules_on and occupied and weapon_part and not part_iconic and not weapon_free


def learns_installed_parts(learn_on: bool, parts_on: bool, weapon: bool) -> bool:
    """LACLearnsInstalledParts (item 4)."""
    return learn_on and parts_on and weapon


def snapshot_changed(last: str, now: str) -> bool:
    """LACSnapshotChanged (issue #23): the Mod Settings listener acts only when this mod's own values changed."""
    return last != now


# Mirrors LACShortNumber / LACShortUnit / LACIngredientCount (Progression.reds).
def short_unit(n: int, unit: int, suffix: str) -> str:
    whole = n // unit
    if whole >= 10:
        return f"{whole}{suffix}"
    tenth = (n % unit) // (unit // 10)
    return f"{whole}{suffix}" if tenth == 0 else f"{whole}.{tenth}{suffix}"


def short_number(n: int) -> str:
    if n < 0:
        return "-" + short_number(-n)
    if n < 1000:
        return str(n)
    if n < 1_000_000:
        return short_unit(n, 1000, "K")
    if n < 1_000_000_000:
        return short_unit(n, 1_000_000, "M")
    return short_unit(n, 1_000_000_000, "B")


def ingredient_count(n: int) -> str:
    return short_number(n) if n >= 10000 else str(n)


# ---- recipes vendors always have (Logic.reds, 0.4.18, issue #163) ----

MOD_VENDOR_KINDS = {"Prt_Mod": 1, "Prt_RangedMod": 1, "Prt_PowerMod": 1, "Prt_TechMod": 1, "Prt_SmartMod": 1,
                    "Prt_AR_SMG_LMGMod": 1, "Prt_HandgunMod": 1, "Prt_Precision_Sniper_RifleMod": 1,
                    "Prt_ShotgunMod": 1, "Prt_MeleeMod": 2, "Prt_BladeMod": 2, "Prt_BluntMod": 2,
                    "Prt_ThrowableMod": 2}
TIER5_LEVEL = 33


def mod_vendor_kind(item_type: str) -> int:
    """LACModVendorKind: 1 gunsmiths, 2 melee vendors, 0 not a weapon mod."""
    return MOD_VENDOR_KINDS.get(item_type, 0)


def tier_sale_level(tier: int) -> int:
    """LACTierSaleLevel (0.5.0): first level at which the game sells weapon recipes of a tier."""
    return {1: 9, 2: 17, 3: 25, 4: 33}.get(tier, 0)


def sells_base_mod(no_mod_loot: bool, mod_recipes: bool, never_sold: bool, known: bool, tier: int = 0,
                   level: int = 1) -> bool:
    """LACSellsBaseMod."""
    return no_mod_loot and (mod_recipes or never_sold) and not known and level >= tier_sale_level(tier)


def sells_tier5_recipe(switch_on: bool, level: int, off_sale: bool, known: bool) -> bool:
    """LACSellsTier5Recipe."""
    return switch_on and level >= TIER5_LEVEL and not off_sale and not known


# ---- "Unknown recipes stay on sale" (Logic.reds, 0.5.0, issue #169) ----

def offers_type(item_type: str) -> bool:
    """LACOffersType."""
    return classify(item_type) in (RANGED, MELEE) or item_type in CONSUMABLE_FAMILY_TYPES


def is_upper_level_limit(stat_type: str, comparison: str) -> bool:
    """LACIsUpperLevelLimit."""
    return stat_type == "Level" and comparison in ("Less", "LessOrEqual")


def offers_recipe(switch_on: bool, off_sale: bool, known: bool, owns_better: bool) -> bool:
    """LACOffersRecipe."""
    return switch_on and not off_sale and not known and not owns_better


# ---- weapon skin picker (Logic.reds, 0.4.17, issue #149) ----

SKIN_TIER_NAMES = ["Common", "CommonPlus", "Uncommon", "UncommonPlus", "Rare", "RarePlus", "Epic", "EpicPlus",
                   "Legendary", "LegendaryPlus", "LegendaryPlusPlus"]

# EInputKey values (2.51) of the keys LACModifierKeyHeld knows.
IK_SHIFT, IK_CTRL, IK_ALT = 16, 17, 18
IK_LSHIFT, IK_RSHIFT, IK_LCONTROL, IK_RCONTROL = 160, 161, 162, 163
IK_PAD_LEFT_TRIGGER = 150


def skin_tier_name(rank: int) -> str:
    """LACSkinTierName: the ForceItemTier name of rank Quality * 2 + IsItemPlus, clamped to 0..10."""
    return SKIN_TIER_NAMES[max(0, min(10, rank))]


def modifier_key_held(key: int, ctrl_l: bool, ctrl_r: bool, shift_l: bool, shift_r: bool, alt: bool) -> bool:
    """LACModifierKeyHeld: a Ctrl / Shift / Alt look key read from the craft key's own event; other keys: False."""
    return {
        IK_LCONTROL: ctrl_l, IK_RCONTROL: ctrl_r, IK_CTRL: ctrl_l or ctrl_r,
        IK_LSHIFT: shift_l, IK_RSHIFT: shift_r, IK_SHIFT: shift_l or shift_r,
        IK_ALT: alt,
    }.get(key, False)


def skin_picker_opens(enabled: bool, held: bool, looks: int, popup_available: bool) -> bool:
    """LACSkinPickerOpens."""
    return enabled and held and looks >= 2 and popup_available


def skin_cursor_move(cursor: int, delta: int, count: int) -> int:
    """LACSkinCursorMove: clamped, no wrap."""
    if count <= 0:
        return 0
    return max(0, min(count - 1, cursor + delta))


def skin_window_top(cursor: int, top: int, count: int, visible: int) -> int:
    """LACSkinWindowTop: first visible entry keeping the cursor in view, moving as little as possible."""
    if count <= visible or visible <= 0:
        return 0
    t = top
    if cursor < t:
        t = cursor
    if cursor >= t + visible:
        t = cursor - visible + 1
    return max(0, min(count - visible, t))


def pending_skin_valid(pending: bool, same_recipe: bool, set_at: float, now: float, max_age: float) -> bool:
    """LACPendingSkinValid."""
    return pending and same_recipe and set_at <= now and now - set_at <= max_age


def skin_back_blocked(is_open: bool, closed_at: float, now: float, window: float) -> bool:
    """LACSkinBackBlocked: Esc / back is swallowed while the picker is open or just closed."""
    if is_open:
        return True
    return closed_at >= 0.0 and closed_at <= now and now - closed_at <= window


def skin_hint_label(hold_text: str) -> str:
    """LACSkinHintLabel with the English texts: the text after the look key's glyph in the crafting hint bar."""
    return "+ " + hold_text + ": Choose look"


def craft_fill_stale(was_available: bool, available: bool, finished: bool) -> bool:
    """LACCraftFillStale: the button became blocked during a running fill."""
    return was_available and not available and not finished


def craft_release_sounds(available: bool, sound_started: bool) -> bool:
    """LACCraftReleaseSounds: silent on a blocked button unless this press started the hold sound."""
    return available or sound_started


# ---------------------------------------------------------------- Find-EX's search box (0.6.1, issue #188)

def search_box_place(buttons: int):
    """LACSearchBoxLeft / Width: (left, width), or None where the box is left alone."""
    left = buttons * 150.0
    width = 1375.0 - left
    return None if width < 100.0 else (left, width)

