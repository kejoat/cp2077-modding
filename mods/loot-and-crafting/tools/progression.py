# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""0.4.0 progression package (loot-and-crafting, issue #12): the data side.

Builds, from the REDmod tweak sources, everything the 0.4.0 switches need and proves the hard rule "never lock out
anything that is otherwise unobtainable" (``progression_check``):

- consumable swaps: grenades and health items in generic loot drop their recipe instead; the Plus (and Common)
  qualities that vanilla has no recipe for get one (``consumable_recipes``, written to consumable_recipes.yaml);
- quickhack swaps: quickhack items in generic loot drop the recipe of the same quickhack, at most Rare; quickhack
  queries drop the Uncommon/Rare quickhack recipe queries (``quickhack_swaps``); Epic and better quickhack recipes
  leave generic loot (class ``qhrecipe``);
- the quickhack upgrade chain: crafting tier N+1 consumes the tier-N quickhack (``quickhack_chain``);
- component sources: item components and quickhack components leave generic loot; netrunner NPCs keep a rare
  quickhack component drop (``netrunner_tables``);
- the explicit grenade / health item grants of quests, rewards and scripts (``explicit_consumable_grants``).

Imported by recipe_review.py (``--write-targets`` writes the generated files) and tests/test_data.py.
"""

from __future__ import annotations

import collections
import json
import math
import os
import re

import recipe_review as RR

COMPONENTS = ("Items.CommonMaterial1", "Items.UncommonMaterial1", "Items.RareMaterial1", "Items.EpicMaterial1",
              "Items.LegendaryMaterial1")
QH_COMPONENT_BY_TIER = {1: "Items.QuickHackUncommonMaterial1", 2: "Items.QuickHackRareMaterial1",
                        3: "Items.QuickHackEpicMaterial1", 4: "Items.QuickHackLegendaryMaterial1"}
# Quickhack recipe queries that loot may hand out (vanilla records, excludeUnlocked = true): Rare is the cap.
QH_RECIPE_QUERY = {0: "Query.UncommonQuickhackRecipeQuery", 1: "Query.UncommonQuickhackRecipeQuery",
                   2: "Query.RareQuickhackRecipeQuery"}
LOOT_RECIPE_CAP_TIER = 2  # Rare
# The quickhack component loot table whose elements netrunner NPCs keep at a quarter of the chance.
NETRUNNER_SOURCE_TABLE = "LootTables.QuickhackMaterialsTable"
NETRUNNER_CHANCE = 0.25
GATE_RECORD_COUNT = 7


def tier_of_rank(rank):
    """Rank (quality value 0..10) -> tier 0..4 (Tier 5++ counts as 4 here)."""
    return min(max(rank, 0) // 2, 4)


def is_player_quickhack(d, name):
    """A quickhack the player can hold: Prt_Program with tag SoftwareShard; not quest items, not the Haunted
    cyberdeck's hidden dummy parts (BlackWall programs: DummyPart, HideInUI), not recipe items."""
    tags = d.tags(name)
    return d.item_type(name) == "Prt_Program" and "SoftwareShard" in tags and "Quest" not in tags \
        and "DummyPart" not in tags and "HideInUI" not in tags and d.root_type(name) != "ItemRecipe"


# Quickhack item pools that access-point breach rewards draw from (AccessPointControllerPS.GetQuickhackReward,
# AddHackReward); with "Recipes instead of quickhacks" the reward is the item's recipe of the same tier.
BREACH_HACK_POOLS = ("Items.AllCommonPrograms", "Items.AllUncommonPrograms", "Items.AllRarePrograms",
                     "Items.AllEpicPrograms", "Items.AllLegendaryPrograms", "Items.AllLegendaryPlusPlusPrograms")


def breach_pool_hacks(d):
    out = set()
    for pool in BREACH_HACK_POOLS:
        out.update(x for x in (d.r(pool).get("programs") or []) if isinstance(x, str))
    return out


def vendor_hacks(d):
    """Player quickhack items that vendors sell (their stock entry is replaced by the same-tier recipe)."""
    out = set()
    for n in d.db.raw:
        if n.startswith("Items.") and is_player_quickhack(d, n):
            if any(s.kind in RR.VENDOR_KINDS for s in RR.recipe_item_sources(d, n, d.queries)):
                out.add(n)
    return out


def recipe_items_by_target(d):
    cache = d.__dict__.get("_rec_by_target")
    if cache is None:
        cache = collections.defaultdict(list)
        for n in d.db.raw:
            if d.root_type(n) == "ItemRecipe":
                t = RR.recipe_target(d, n)
                if t:
                    cache[t].append(n)
        d._rec_by_target = cache
    return cache


def _row_map(table):
    return {r["target"]: r for r in table}


def best_recipe_item(d, target, byt):
    """The recipe item to hand out for a target: a new-game one if any, else the first by name."""
    recs = sorted(recipe_items_by_target(d).get(target, []))
    if not recs:
        return None
    row = byt.get(target) or {}
    srcs = (row.get("sources") or "")
    for r in recs:
        if r.split(".", 1)[1] in srcs:
            return r
    return recs[0]


# ---------------------------------------------------------------------------------------------------------------
# Consumables (owner decision 2026-12-13, 0.4.0): grenades and health items are only craftable
# ---------------------------------------------------------------------------------------------------------------

def consumable_family(d, name):
    """Grenades: display name + item type (variants such as sticky or homing share the name). Health items: the
    item type alone (Con_Inhaler = MaxDoc, Con_Injector = Bounce Back; every tier has its own name)."""
    t = d.item_type(name)
    if t in ("Con_Inhaler", "Con_Injector"):
        return (None, t)
    return (d.r(name).get("displayName"), t)


def craftable_consumables(d, table):
    """{family: {rank: target}} of grenade / health item targets with a new-game recipe and ingredients."""
    out = collections.defaultdict(dict)
    for r in table:
        t = r["target"]
        if r.get("obtainable") != "new-game" or RR.loot_item_class(d, t) not in ("grenade", "health"):
            continue
        if not d.ingredients(t) or d.rank(t) < 0:
            continue
        out[consumable_family(d, t)].setdefault(d.rank(t), t)
    return out


def _component_tier(rec):
    return COMPONENTS.index(rec) if rec in COMPONENTS else None


def _retier(ings, tier):
    return [(COMPONENTS[tier] if _component_tier(i) is not None else i, a) for i, a in ings]


def _merge(*lists):
    out = collections.OrderedDict()
    for lst in lists:
        for i, a in lst:
            out[i] = out.get(i, 0) + a
    return list(out.items())


def consumable_ingredients(d, name, fam):
    """Ingredients of a new consumable recipe, derived from the neighbouring tiers of the same item (`fam`: rank ->
    craftable target). Base: the recipe of the item's own tier (or the nearest tier's amounts with components of the
    item's own tier). A Plus quality adds half (rounded up) of the next tier's recipe, or half of its own at
    Legendary. Returns (ingredients, rule) or (None, reason)."""
    if not fam:
        return None, "no craftable quality of this item"
    r = d.rank(name)
    if r < 0:
        return None, "no fixed quality"
    t = tier_of_rank(r)
    base_rank = 2 * t
    if base_rank in fam:
        base = d.ingredients(fam[base_rank])
        rule = f"{fam[base_rank].split('.', 1)[1]}"
    else:
        near = min(fam, key=lambda x: (abs(x - base_rank), x))
        base = _retier(d.ingredients(fam[near]), t)
        rule = f"amounts of {fam[near].split('.', 1)[1]} with Tier {t + 1} components"
    if r % 2 == 0:
        return base, rule
    upper = fam.get(base_rank + 2)
    extra = d.ingredients(upper) if upper else base
    half = [(i, int(math.ceil(a / 2))) for i, a in extra]
    rule += f" + half of {upper.split('.', 1)[1] if upper else 'the same again (no higher tier)'}"
    return _merge(base, half), rule


def consumable_recipes(d, table):
    """Grenade and health item records that drop in generic loot but have no new-game recipe, and the recipe
    0.4.0 creates for them. [{item, recipe, base_recipe, quality, ingredients, rule}]."""
    byt = _row_map(table)
    fams = craftable_consumables(d, table)
    out = []
    for n in sorted(generic_loot_items(d)):
        if RR.loot_item_class(d, n) not in ("grenade", "health"):
            continue
        if byt.get(n, {}).get("obtainable") == "new-game" and d.ingredients(n):
            continue  # vanilla recipe
        fam = fams.get(consumable_family(d, n))
        ings, rule = consumable_ingredients(d, n, fam)
        if not ings:
            continue
        nearest = fam[min(fam, key=lambda x: (abs(x - d.rank(n)), -x))]
        out.append({"item": n, "recipe": f"LootAndCrafting.Recipe_{n.split('.', 1)[1]}",
                    "base_recipe": best_recipe_item(d, nearest, byt), "quality": d.r(n).get("quality"),
                    "ingredients": ings, "rule": rule})
    return out


def generic_loot_items(d):
    """Every item record a generic loot table (general/activity) can drop, directly or through a query."""
    cache = d.__dict__.get("_generic_items")
    if cache is None:
        cache = set()
        for t in RR.loot_tables(d):
            if d.loot_context(t) not in ("general", "activity"):
                continue
            r = d.r(t)
            for el in r.get("lootItems") or []:
                e = el if isinstance(el, dict) else d.r(el)
                if e.get("itemID"):
                    cache.add(e["itemID"])
            for el in r.get("queries") or []:
                e = el if isinstance(el, dict) else d.r(el)
                if isinstance(e.get("query"), str):
                    cache.update(RR.query_matches_items(d, e["query"]))
        d._generic_items = cache
    return cache


def consumable_swap_map(d, table):
    """Grenade / health item -> recipe item its generic loot drops instead (vanilla new-game recipe item, or the
    new 0.4.0 recipe). Items without any recipe (C4, no craftable quality) are not in the map: they stay in loot."""
    byt = _row_map(table)
    out = {}
    for n in sorted(generic_loot_items(d)):
        if RR.loot_item_class(d, n) not in ("grenade", "health"):
            continue
        if byt.get(n, {}).get("obtainable") == "new-game" and d.ingredients(n):
            rec = best_recipe_item(d, n, byt)
            if rec:
                out[n] = rec
    for c in consumable_recipes(d, table):
        out[c["item"]] = c["recipe"]
    return out


# ---------------------------------------------------------------------------------------------------------------
# Quickhacks
# ---------------------------------------------------------------------------------------------------------------

def quickhack_family(d, name):
    return (d.r(name).get("displayName"), d.item_type(name))


def quickhack_recipe_targets(d):
    """{family: {rank: target}} of every quickhack record that has crafting data and a recipe item."""
    out = collections.defaultdict(dict)
    rbt = recipe_items_by_target(d)
    for t in rbt:
        if t in d.db.raw and is_player_quickhack(d, t) and d.ingredients(t) and d.rank(t) >= 0 \
                and d.r(t).get("deprecated") is not True:
            out[quickhack_family(d, t)].setdefault(d.rank(t), t)
    return out


def quickhack_swaps(d, table):
    """Per player quickhack record: the recipe item of the same quickhack at its own tier (`same`, breach bonus
    swap) and at most Rare (`capped`, loot swap); None where no such recipe exists."""
    byt = _row_map(table)
    fams = quickhack_recipe_targets(d)
    out = {}
    for n in sorted(d.db.raw):
        if not n.startswith("Items.") or not is_player_quickhack(d, n) or d.rank(n) < 0:
            continue
        fam = fams.get(quickhack_family(d, n), {})
        r = d.rank(n)
        same = fam.get(r)
        capped = None
        for cr in sorted(fam, reverse=True):
            if cr <= min(r, 2 * LOOT_RECIPE_CAP_TIER):
                capped = fam[cr]
                break
        out[n] = {"same": best_recipe_item(d, same, byt) if same else None,
                  "capped": best_recipe_item(d, capped, byt) if capped else None}
    return out


def quickhack_query_swap(d, q):
    """The recipe query a quickhack loot query drops instead: by the highest tier it can return, capped at Rare."""
    items = RR.query_matches_items(d, q)
    tiers = [tier_of_rank(d.rank(i)) for i in items if d.rank(i) >= 0]
    if not tiers:
        return None
    return QH_RECIPE_QUERY[min(max(tiers), LOOT_RECIPE_CAP_TIER)]


def quickhack_chain(d, craftable, stable=None):
    """Owner item 4: crafting quickhack tier N+1 consumes the tier-N quickhack. For each craftable quickhack
    target, the record of the same quickhack one tier lower (the next lower existing tier; Tier 5++ needs Tier 5),
    only if that lower record is itself craftable (`craftable`: set of targets with an obtainable recipe) and its
    recipe has a source that does not depend on the player's level (`stable`: vendors, the vendor recipe swap, the
    starting craft book), so the chain never starts at an item a player could miss for good. {target: lower}."""
    fams = collections.defaultdict(dict)
    for t in craftable:
        if t in d.db.raw and is_player_quickhack(d, t) and d.rank(t) >= 0:
            fams[quickhack_family(d, t)].setdefault(d.rank(t), t)
    out = {}
    for fam in fams.values():
        ranks = sorted(fam)
        for i, r in enumerate(ranks):
            if i == 0:
                continue
            lower = fam[ranks[i - 1]]
            if stable is None or lower in stable:
                out[fam[r]] = lower
    return out


def vanilla_quickhack_needs_lower(d):
    """Quickhack crafting packages that already list a quickhack ingredient (vanilla 2.51: none)."""
    out = []
    for t in quickhack_recipe_targets(d).values():
        for n in t.values():
            if any(d.item_type(i) == "Prt_Program" for i, _a in d.ingredients(n) or []):
                out.append(n)
    return out


# ---------------------------------------------------------------------------------------------------------------
# Components
# ---------------------------------------------------------------------------------------------------------------

def netrunner_tables(d):
    """Generic NPC loot tables of netrunners that include the quickhack component table: they get the extra rare
    drop when "No crafting components in loot" is on."""
    users = {r for r, f in d.refs.get(NETRUNNER_SOURCE_TABLE, []) if f == "lootTableInclusions"}
    return sorted(t for t in users if "Netrunner" in t.split(".", 1)[1] and d.loot_context(t) in ("general", "activity"))


def netrunner_drop_rates(d):
    """Expected quickhack components per netrunner body with the extra drop, by player-level band (vanilla
    QuickhackMaterialsTable elements at NETRUNNER_CHANCE times their chance; min..max count averaged)."""
    out = []
    for el in d.r(NETRUNNER_SOURCE_TABLE).get("lootItems") or []:
        e = el if isinstance(el, dict) else d.r(el)
        p = e.get("playerPrereqID")
        band = p if isinstance(p, str) else "player level below Tier 2"
        chance = float(e.get("dropChance", 1.0)) * NETRUNNER_CHANCE
        mean = (e.get("dropCountMin", 1) + e.get("dropCountMax", 1)) / 2
        out.append({"item": e.get("itemID"), "band": band, "chance": chance, "count": (e.get("dropCountMin", 1),
                    e.get("dropCountMax", 1)), "expected": round(chance * mean, 3)})
    return out


# ---------------------------------------------------------------------------------------------------------------
# Explicit grenade / health item grants (owner decision 2026-12-13: they must keep working)
# ---------------------------------------------------------------------------------------------------------------

def load_script_grants():
    path = os.path.join(RR.DATA, "vanilla_script_item_grants.json")
    if not os.path.exists(path):
        return {}
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def extract_script_grants(reds_path):
    """Item IDs the 2.51 scripts give by record (GiveItemByTDBID / GiveItem(ItemID.FromTDBID)), per function."""
    with open(reds_path, encoding="utf-8", errors="replace") as f:
        text = f.read()
    funcs = {}
    for m in re.finditer(r"\n  (?:private|public|protected)[^\n]*? func (\w+)\(", text):
        start = m.end()
        end = text.find("\n  }\n", start)
        body = text[start:end]
        give = re.findall(r'GiveItemByTDBID\(\s*[^,]+,\s*t"(Items\.[^"]+)"', body)
        give += re.findall(r'GiveItem\(\s*[^,]+,\s*ItemID\.FromTDBID\(t"(Items\.[^"]+)"\)', body)
        if give:
            key = m.group(1)
            n = 2
            while key in funcs:
                key = f"{m.group(1)}#{n}"
                n += 1
            funcs[key] = sorted(set(give))
    return funcs


def explicit_consumable_grants(d):
    """Every quest loot table, quest reward, starting build and script that names a grenade or health item
    explicitly. None of these is a generic loot table, so the loot swap never touches them. [{kind, source, item}]."""
    out = []
    for n in sorted(d.db.raw):
        if RR.loot_item_class(d, n) not in ("grenade", "health") or d.root_type(n) == "ItemRecipe":
            continue
        for s in RR.recipe_item_sources(d, n, d.queries):
            if s.kind in ("loot", "loot-query") and s.context == "quest":
                out.append({"kind": "quest loot table", "source": s.detail, "item": n})
            elif s.kind == "reward":
                out.append({"kind": "quest reward", "source": s.detail, "item": n})
            elif s.kind == "start-item":
                out.append({"kind": "starting items", "source": s.detail, "item": n})
            elif s.kind == "onloot" and s.context == "quest":
                out.append({"kind": "quest item package", "source": s.detail, "item": n})
        for fn, items in load_script_grants().items():
            if n in items:
                out.append({"kind": "script", "source": fn, "item": n})
    seen, uniq = set(), []
    for g in out:
        k = (g["kind"], g["source"], g["item"])
        if k not in seen:
            seen.add(k)
            uniq.append(g)
    return uniq


# ---------------------------------------------------------------------------------------------------------------
# Eddy fees (item 9): the pure rule, mirrored by LACFee in Logic.reds
# ---------------------------------------------------------------------------------------------------------------

def fee(base, mult_pct, tier, category_pct=100):
    """Eddies for crafting (or upgrading to) a tier 0..5 (5 = Tier 5++)."""
    if base <= 0 or category_pct <= 0:
        return 0
    v = base * (mult_pct / 100.0) ** tier * category_pct / 100.0
    return int(math.floor(v + 0.5))


# ---------------------------------------------------------------------------------------------------------------
# The obtainability check (hard rule) with every switch on
# ---------------------------------------------------------------------------------------------------------------

def progression_check(d, rows, table, learnable, gaps, plan):
    """With every 0.4.0 switch on (and "Recipes only by scrapping" on as the worst case), what stays obtainable.

    Returns {lost_items, lost_recipes, quickhack_tiers, consumables, weapons_legendary, notes}. `lost_*` must be
    empty (tests/test_data.py, test_progression_nothing_lost)."""
    byt = _row_map(table)
    learn = set(learnable) | {g["target"] for g in gaps}
    gated = RR.gated_item_records(d, plan)
    swaps = plan.get("swap_items", {})
    swap_queries = plan.get("swap_queries", {})
    # recipe items that generic loot still hands out with the switches on
    loot_recipes = set()
    for item, rec in swaps.items():
        loot_recipes.add(rec)
    for q in set(swap_queries.values()):
        loot_recipes.update(RR.query_matches_items(d, q))
    lost_items, lost_recipes = [], []
    qh_swaps = quickhack_swaps(d, table)
    pool_hacks = breach_pool_hacks(d)
    sold_hacks = vendor_hacks(d)

    def recipe_sources(t):
        """Recipe sources of a target after the switches (strings)."""
        row = byt.get(t) or {}
        out = set()
        rowfull = next((r for r in rows if r["target"] == t), None)
        cat = row.get("category")
        rank = d.rank(t) if t in d.db.raw else -1
        if rowfull and not rowfull["missing"]:
            for s in rowfull["direct"]:
                if s.context in ("general", "activity"):
                    out.add(s.kind)
            for rec, srcs in rowfull["rec_sources"].items():
                for s in srcs:
                    if s.context not in ("general", "activity"):
                        continue
                    if s.kind in ("loot", "loot-query") and cat == "quickhack" and rank >= 6:
                        continue  # Epic+ quickhack recipes leave generic loot
                    if s.kind in RR.VENDOR_KINDS and cat == "weapon" and t in learn and not (rank == 8) and \
                            RR.scrap_source_obtainable(d, t):
                        continue  # "Recipes only by scrapping" (worst case) takes it off sale; scrapping teaches it
                    if s.kind == "onloot":
                        continue  # loot of weapon mods is gone (0.3.0); counted as scrap below
                    out.add(s.kind)
        for rec in recipe_items_by_target(d).get(t, []):
            if rec in loot_recipes:
                out.add("loot swap")
        same = {sw["same"] for x, sw in qh_swaps.items() if x in pool_hacks and sw["same"]}
        if set(recipe_items_by_target(d).get(t, [])) & same:
            out.add("breach (recipe instead of item)")
        same = {sw["same"] for x, sw in qh_swaps.items() if x in sold_hacks and sw["same"]}
        if set(recipe_items_by_target(d).get(t, [])) & same:
            out.add("vendor (recipe instead of item)")
        for c in plan.get("new_consumable_recipes", []):
            if c["item"] == t and c["recipe"] in loot_recipes:
                out.add("loot swap (new recipe)")
        if t in learn and cat in ("weapon mod", "attachment") and RR.obtainable_after_gate(d, t, gated):
            out.add("scrap")
        if t in learn and cat == "weapon" and rank < 8 and RR.scrap_source_obtainable(d, t):
            out.add("scrap")
        return out

    # 1. recipes: every target that a new game could get stays obtainable
    by_recipe = {}
    for r in table:
        t = r["target"]
        if r.get("obtainable") != "new-game":
            continue
        if r.get("category") in ("cyberware", "clothing", "other"):
            continue
        by_recipe[t] = sorted(recipe_sources(t))
        if not by_recipe[t]:
            lost_recipes.append(t)
    for c in plan.get("new_consumable_recipes", []):
        by_recipe[c["item"]] = sorted(recipe_sources(c["item"]))
        if not by_recipe[c["item"]]:
            lost_recipes.append(c["item"])
    # 2. quickhacks: every (quickhack, tier) whose recipe a new game could get is craftable, chain included
    craftable = {t for t in byt if byt[t].get("obtainable") == "new-game" and byt[t].get("category") == "quickhack"}
    craftable |= {t for t in learn if t in d.db.raw and d.item_type(t) == "Prt_Program" and recipe_sources(t)}
    stable = {t for t in craftable if any(x.startswith(("vendor", "start")) for x in recipe_sources(t))}
    chain = quickhack_chain(d, craftable, stable)
    qh = {}
    for t in sorted(craftable):
        ok = bool(recipe_sources(t))
        lower = chain.get(t)
        qh[t] = {"sources": sorted(recipe_sources(t)), "lower": lower, "ok": ok}
    # 2b. quickhack items: every player quickhack a new game could get as an item stays obtainable (craftable with
    # an obtainable recipe, or a source the switches leave alone: quest loot, rewards, starting items)
    for n in sorted(d.db.raw):
        if not n.startswith("Items.") or not is_player_quickhack(d, n) or not RR.item_obtainable(d, n):
            continue
        if n in qh and qh[n]["ok"]:
            continue
        other = {s for s in RR.other_item_sources(d, n) if not s.startswith("vendor")}
        if not other:
            lost_items.append(n)
    # 3. consumables: every grenade / health item a new game could hold is craftable or keeps its sources
    cons = {}
    for n in sorted(generic_loot_items(d)):
        c = RR.loot_item_class(d, n)
        if c not in ("grenade", "health"):
            continue
        if n in swaps:
            rec = swaps[n]
            cons[n] = f"recipe {rec.split('.', 1)[1]} from loot"
        elif n in gated:
            lost_items.append(n)
        else:
            cons[n] = "stays in loot (no recipe of any quality)"
    # 4. Legendary weapons: the loot cap applies only to weapons whose Legendary recipe stays obtainable
    legend = {}
    for t in learnable:
        if d.item_type(t).startswith("Wea_") and d.rank(t) == 8:
            srcs = recipe_sources(t)
            legend[t] = sorted(srcs)
            if not srcs:
                lost_recipes.append(t)
    # 5. components
    notes = []
    for comp in COMPONENTS:
        notes.append(f"{comp}: disassembly (scaled by the scrap yield, at least 1) and the component upgrade recipes")
    for comp in QH_COMPONENT_BY_TIER.values():
        notes.append(f"{comp}: breach rewards (script), quickhack disassembly, netrunner drop")
    return {"lost_items": sorted(set(lost_items)), "lost_recipes": sorted(set(lost_recipes)), "quickhacks": qh,
            "recipes": by_recipe,
            "chain": chain, "consumables": cons, "weapons_legendary": legend, "notes": notes}


# ---------------------------------------------------------------------------------------------------------------
# Writers
# ---------------------------------------------------------------------------------------------------------------

CONSUMABLE_YAML_HEADER = """# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
#
# Recipes for the grenade and health item qualities vanilla cannot craft (owner
# decision 2026-12-13, 0.4.0: grenades and health items are only craftable).
# GENERATED by tools/recipe_review.py --write-targets; tests/test_data.py fails
# on drift. Each item record exists in the game and drops in generic loot; with
# "No consumables in loot" on, that loot drops the recipe below instead. The
# recipe item copies the nearest vanilla recipe of the same item; ingredients
# are derived from the neighbouring tiers (rule per record; RECIPES.md).
"""


def consumable_yaml(recipes, part_recipes=()):
    lines = [CONSUMABLE_YAML_HEADER]
    elems = {}
    for c in recipes:
        for i, a in c["ingredients"]:
            elems[(i, a)] = f"LootAndCrafting.ConsumableIngredient_{i.split('.', 1)[1]}_x{a}"
    for (i, a), name in sorted(elems.items(), key=lambda x: x[1]):
        lines.append(f"{name}:\n  $type: RecipeElement\n  ingredient: {i}\n  amount: {a}\n")
    for c in recipes:
        short = c["item"].split(".", 1)[1]
        pkg = f"LootAndCrafting.ConsumableCraft_{short}"
        lines.append(f"# {short}: {c['rule']}")
        lines.append(f"{pkg}:\n  $type: CraftingPackage\n  craftingRecipe:")
        for i, a in c["ingredients"]:
            lines.append(f"    - {elems[(i, a)]}")
        lines.append(f"\n{c['item']}:\n  CraftingData: {pkg}\n")
        lines.append(f"LootAndCrafting.RecipeResult_{short}:\n  $type: CraftingResult\n  item: {c['item']}\n")
        lines.append(f"{c['recipe']}:\n  $base: {c['base_recipe']}\n  quality: {c['quality']}\n"
                     f"  craftingResult: LootAndCrafting.RecipeResult_{short}\n")
    if part_recipes:
        lines.append(PART_YAML_NOTE)
    for c in part_recipes:
        short = c["item"].split(".", 1)[1]
        lines.append(f"LootAndCrafting.RecipeResult_{short}:\n  $type: CraftingResult\n  item: {c['item']}\n")
        lines.append(f"{c['recipe']}:\n  $base: {c['base_recipe']}\n  quality: {c['quality']}\n"
                     f"  craftingResult: LootAndCrafting.RecipeResult_{short}\n")
    return "\n".join(lines).rstrip() + "\n"


PART_YAML_NOTE = """# Weapon mod and attachment recipe items (owner decision 2026-12-13, 0.4.0:
# vendors sell recipes, not the pieces). Only for targets that have no vanilla
# recipe item; each copies the nearest vanilla mod or attachment recipe item of
# the same item type (price, icon) and crafts the target, whose crafting data
# is vanilla or comes from gap_recipes.yaml. Handed out only by the vendor
# stock swap (VendorRecipes.reds)."""


def write_recipes_yaml(recipes, part_recipes=(), path=None):
    path = path or os.path.join(RR.MOD, "r6", "tweaks", "LootAndCrafting", "progression_recipes.yaml")
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(consumable_yaml(recipes, part_recipes))


PROGRESSION_HEADER = """// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Progression data (0.4.0, issue #12) for game 2.51 + Phantom Liberty.
// GENERATED by tools/recipe_review.py --write-targets from the REDmod tweak
// sources; tests/test_data.py recomputes it and fails on drift.
// - quickhack swaps: per player quickhack record the recipe item of the same
//   quickhack at its own tier (breach bonus) and at most Rare (loot);
// - quickhack chain: crafting the first list's record consumes one of the
//   second list's (the same quickhack one tier lower; only where that lower
//   tier can itself be crafted);
// - part chain: weapon mods and attachments of the first list are crafted from
//   X pieces of the second list's record plus Y components (LACPartChainCost);
// - vendor parts: a mod or attachment piece in a vendor's stock is replaced by
//   the recipe item named here (Common to Epic; see RECIPES.md).
// See RECIPES.md, "Progression (0.4.0)".

module LootAndCrafting
"""


def _reds_list(f, name, typ, values):
    f.write(f"\npublic func {name}() -> array<{typ}> {{\n  let a: array<{typ}>;\n")
    for v in values:
        if typ == "TweakDBID":
            f.write(f'  ArrayPush(a, t"{v}");\n')
        else:
            f.write(f'  ArrayPush(a, "{v}");\n')
    f.write("  return a;\n}\n")


def write_progression_reds(swaps, chain, part_chain_map=None, vendor_parts_map=None, path=None):
    path = path or os.path.join(RR.MOD, "r6", "scripts", "LootAndCrafting", "ProgressionTargets.reds")
    ids = sorted(swaps)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(PROGRESSION_HEADER)
        _reds_list(f, "LACQuickhackSwapIDs", "TweakDBID", ids)
        _reds_list(f, "LACQuickhackSwapSame", "String", [swaps[i]["same"] or "" for i in ids])
        _reds_list(f, "LACQuickhackSwapCapped", "String", [swaps[i]["capped"] or "" for i in ids])
        keys = sorted(chain)
        _reds_list(f, "LACQuickhackChainTargets", "TweakDBID", keys)
        _reds_list(f, "LACQuickhackChainLowers", "TweakDBID", [chain[k] for k in keys])
        pc = part_chain_map or {}
        keys = sorted(pc)
        _reds_list(f, "LACPartChainTargets", "TweakDBID", keys)
        _reds_list(f, "LACPartChainLowers", "TweakDBID", [pc[k] for k in keys])
        vp = vendor_parts_map or {}
        keys = sorted(k for k, v in vp.items() if v)
        _reds_list(f, "LACVendorPartIDs", "TweakDBID", keys)
        _reds_list(f, "LACVendorPartRecipes", "String", [vp[k] for k in keys])


def progression_from_script():
    path = os.path.join(RR.MOD, "r6", "scripts", "LootAndCrafting", "ProgressionTargets.reds")
    with open(path, encoding="utf-8") as f:
        text = f.read()

    def body(fn):
        start = text.index(f"func {fn}(")
        return text[start:text.index("\n}\n", start)]

    def ids(fn):
        return re.findall(r'ArrayPush\(a, t"([^"]+)"\);', body(fn))

    def strs(fn):
        return re.findall(r'ArrayPush\(a, "([^"]*)"\);', body(fn))

    sw = {i: {"same": s or None, "capped": c or None} for i, s, c in
          zip(ids("LACQuickhackSwapIDs"), strs("LACQuickhackSwapSame"), strs("LACQuickhackSwapCapped"))}
    chain = dict(zip(ids("LACQuickhackChainTargets"), ids("LACQuickhackChainLowers")))
    parts = dict(zip(ids("LACPartChainTargets"), ids("LACPartChainLowers")))
    vendor = dict(zip(ids("LACVendorPartIDs"), strs("LACVendorPartRecipes")))
    return sw, chain, parts, vendor


def vendor_part_recipe_map(d, table, learnable, gaps):
    """{sold piece: recipe item it is replaced by} and the new part recipe items."""
    vm = vendor_part_targets(d, learnable, gaps)
    recs, new = part_recipe_items(d, table, vm.values())
    return {p: (recs[t] if t else None) for p, t in vm.items()}, new, vm


# ---------------------------------------------------------------------------------------------------------------
# Weapon mods and attachments (owner decisions 2026-12-13, 0.4.0): upgrade cost, vendors sell recipes
# ---------------------------------------------------------------------------------------------------------------

MOD_CATEGORIES = ("weapon mod", "attachment")
VENDOR_RECIPE_MAX_RANK = 6  # Epic: vendors sell mod and attachment recipes Common to Epic


def part_family(d, name):
    return (d.r(name).get("displayName"), d.item_type(name))


def craftable_parts(d, learnable, gaps):
    """{family: {rank: target}} of weapon mod and attachment targets that can be crafted (learnable or tier gap,
    fixed quality); the first target per rank (sorted) wins."""
    out = collections.defaultdict(dict)
    for t in sorted(set(learnable) | {g["target"] for g in gaps}):
        if t in d.db.raw and d.category(t) in MOD_CATEGORIES and d.rank(t) >= 0:
            out[part_family(d, t)].setdefault(d.rank(t), t)
    return out


def part_ingredients(d, t, gaps):
    """Ingredients of a part target: vanilla crafting data, or the generated gap package."""
    for g in gaps:
        if g["target"] == t and g["kind"] == "new":
            return g["ingredients"]
    return d.ingredients(t) or []


def mod_chain(d, learnable, gaps):
    """Weapon mod targets whose recipe uses pieces of the same mod one tier lower: {target: lower piece}. And the
    bottom-of-chain gaps (only components of the tier below): {target: component record}. The 0.4.0 cost rule
    rewrites both at runtime (LACModCost*): X lower pieces (slider) + Y components of the target tier."""
    chain, bottom = {}, {}
    for fam in craftable_parts(d, learnable, gaps).values():
        for rank, t in fam.items():
            if d.category(t) != "weapon mod":
                continue
            ings = part_ingredients(d, t, gaps)
            parts = [i for i, _a in ings if i in d.db.raw and d.category(i) in MOD_CATEGORIES]
            if parts:
                chain[t] = parts[0]
            elif rank >= 2 and ings and all(i in COMPONENTS for i, _a in ings) and \
                    any(_component_tier(i) == tier_of_rank(rank) - 1 for i, _a in ings):
                bottom[t] = COMPONENTS[tier_of_rank(rank) - 1]
    return chain, bottom


def vendor_parts(d):
    """Weapon mod and attachment records that vendors sell (items or queries)."""
    cache = d.__dict__.get("_vendor_parts")
    if cache is None:
        cache = set()
        for n in d.db.raw:
            if not n.startswith("Items.") or d.root_type(n) == "ItemRecipe" or d.category(n) not in MOD_CATEGORIES:
                continue
            if any(s.kind in RR.VENDOR_KINDS for s in RR.recipe_item_sources(d, n, d.queries)):
                cache.add(n)
        d._vendor_parts = cache
    return cache


def vendor_part_targets(d, learnable, gaps):
    """Owner decision: vendors sell mod and attachment recipes (Common to Epic), never the pieces. Per sold piece
    the recipe target it is replaced by: its own record up to Epic; a Legendary piece the Epic of the same mod (the
    Legendary recipe then comes from the upgrade chain), or its own if the mod has no lower tier; a Random-quality
    attachment the lowest craftable quality of the same attachment. None: no craftable quality, the piece stays on
    sale. {piece: target or None}."""
    fams = craftable_parts(d, learnable, gaps)
    out = {}
    for p in sorted(vendor_parts(d)):
        fam = fams.get(part_family(d, p), {})
        r = d.rank(p)
        target = None
        if fam:
            if r < 0:
                target = fam[min(fam)]
            elif r in fam and r <= VENDOR_RECIPE_MAX_RANK:
                target = fam[r]
            else:
                lower = [x for x in fam if x <= min(r, VENDOR_RECIPE_MAX_RANK)]
                target = fam[max(lower)] if lower else fam.get(r)
        out[p] = target
    return out


def part_recipe_items(d, table, targets):
    """Recipe item per part target: the vanilla one, or a new LootAndCrafting.Recipe_<target> (generated; the
    nearest vanilla recipe item of the same item type is its base). ({target: recipe item}, [new recipes])."""
    byt = _row_map(table)
    by_type = collections.defaultdict(list)
    for t, recs in recipe_items_by_target(d).items():
        if t in d.db.raw and d.category(t) in MOD_CATEGORIES:
            for r in recs:
                by_type[d.item_type(t)].append((d.rank(t), r))
    any_part = sorted(r for v in by_type.values() for _q, r in v)
    out, new = {}, []
    for t in sorted(set(x for x in targets if x)):
        rec = best_recipe_item(d, t, byt)
        if rec:
            out[t] = rec
            continue
        cands = sorted(by_type.get(d.item_type(t), []), key=lambda x: (abs(x[0] - d.rank(t)), x[1]))
        base = cands[0][1] if cands else any_part[0]
        name = f"LootAndCrafting.Recipe_{t.split('.', 1)[1]}"
        out[t] = name
        new.append({"item": t, "recipe": name, "base_recipe": base, "quality": d.r(t).get("quality"),
                    "ingredients": None, "rule": "vendor recipe"})
    return out, new


def _onloot_teaches(d, rows):
    """piece -> recipe targets its "learn on loot" package teaches (runs on every add to the player's inventory,
    crafting included: PlayerPuppet.OnItemAddedToInventory -> RPGManager.ProcessOnLootedPackages)."""
    teaches = collections.defaultdict(set)
    for row in rows:
        if row["missing"]:
            continue
        for _rec, srcs in row["rec_sources"].items():
            for s in srcs:
                if s.kind == "onloot":
                    teaches["Items." + s.detail].add(row["target"])
    return teaches


def part_check(d, rows, table, learnable, gaps, plan, vendor_map):
    """Every craftable weapon mod and attachment target stays reachable with every switch on. A recipe comes from a
    vendor (the piece swap), from the upgrade chain (crafting the tier below runs that piece's "learn on loot"
    package, which teaches the next tier, as in vanilla), from scrapping a piece the player can still get (quest
    loot, generic loot that keeps it, installed on an obtainable weapon), or from the starting craft book.
    Returns ({target: [sources]}, [lost targets])."""
    learn = set(learnable) | {g["target"] for g in gaps}
    gated = RR.gated_item_records(d, plan)
    vend_targets = {t for t in vendor_map.values() if t}
    byt = _row_map(table)
    teaches = _onloot_teaches(d, rows)
    reach = {}
    for t in sorted(x for x in learn if x in d.db.raw and d.category(x) in MOD_CATEGORIES):
        srcs = set()
        if t in vend_targets:
            srcs.add("vendor recipe")
        if any(x.startswith("start") for x in (byt.get(t, {}).get("sources") or "").split(" | ")):
            srcs.add("starting craft book")
        other = RR.other_item_sources(d, t) - {"vendor", "vendor-query"}
        if other or (RR.item_obtainable(d, t) and t not in gated and not vendor_only(d, t)):
            srcs.add("scrap")
        reach[t] = srcs
    changed = True
    while changed:
        changed = False
        for p, ts in teaches.items():
            if reach.get(p):
                for t in ts:
                    if t in reach and "upgrade chain" not in reach[t]:
                        reach[t].add("upgrade chain")
                        changed = True
    lost = sorted(t for t, s in reach.items() if not s)
    return {t: sorted(s) for t, s in reach.items()}, lost


def vendor_only(d, n):
    """True if the item's only new-game sources are vendors (they sell recipes instead with the switch on)."""
    srcs = [s for s in RR.recipe_item_sources(d, n, d.queries) if s.context in ("general", "activity")
            and s.kind != "onloot"]
    return bool(srcs) and all(s.kind in RR.VENDOR_KINDS for s in srcs)


def part_chain(d, learnable, gaps):
    """Owner decision (0.4.0): every weapon mod family and every attachment model is one upgrade chain over the
    qualities it exists in. The lowest craftable quality is made from components (its package: vanilla, or the
    0.3.0 gap package); each higher one from X pieces of the next lower craftable quality of the same family plus
    Y components of its own tier (LACPartChainCost at runtime). {target: lower piece}."""
    out = {}
    for fam in craftable_parts(d, learnable, gaps).values():
        ranks = sorted(fam)
        for i in range(1, len(ranks)):
            out[fam[ranks[i]]] = fam[ranks[i - 1]]
    return out


def part_item_check(d, rows, table, learnable, gaps, plan, vendor_map):
    """Every craftable weapon mod / attachment item is obtainable with every switch on: its recipe is reachable
    (`part_check`) and, for a chain step, the lower piece is itself obtainable (fixed point; pieces that the
    switches leave obtainable as items count too). Returns ({target: True/False}, [lost targets])."""
    reach, _lost = part_check(d, rows, table, learnable, gaps, plan, vendor_map)
    chain = part_chain(d, learnable, gaps)
    gated = RR.gated_item_records(d, plan)
    have = {}
    for t in reach:
        other = RR.other_item_sources(d, t) - {"vendor", "vendor-query", "weapon preset"}
        have[t] = bool(other) or (RR.item_obtainable(d, t) and t not in gated and not vendor_only(d, t))
    changed = True
    while changed:
        changed = False
        for t, srcs in reach.items():
            if have[t] or not srcs:
                continue
            lower = chain.get(t)
            if lower is None or have.get(lower):
                have[t] = True
                changed = True
    return have, sorted(t for t, ok in have.items() if not ok)


def part_coverage(d, learnable, gaps, vendor_map, recipes):
    """Rows for RECIPES.md, one per weapon mod family / attachment model: qualities that exist as items (fixed
    quality, a new game can hold them), and per craftable quality where the recipe comes from and what it costs."""
    exist = collections.defaultdict(set)
    for n in d.db.raw:
        if n.startswith("Items.") and d.root_type(n) != "ItemRecipe" and d.category(n) in MOD_CATEGORIES \
                and d.rank(n) >= 0 and RR.part_exists(d, n):
            exist[part_family(d, n)].add(d.rank(n))
    fams = craftable_parts(d, learnable, gaps)
    chain = part_chain(d, learnable, gaps)
    gapset = {g["target"]: g for g in gaps}
    out = []
    for key in sorted(set(exist) | set(fams), key=lambda k: (d.item_type(next(iter(fams.get(k, {}).values()), "")) if
                                                              fams.get(k) else "", str(k))):
        fam = fams.get(key, {})
        name = None
        for t in fam.values():
            name = t
            break
        steps = []
        for r in sorted(fam):
            t = fam[r]
            origin = "gap 0.2.5/0.3.0" if t in gapset else "vanilla"
            if t in chain:
                cost = f"X x {chain[t].split('.', 1)[1]} + Y Tier {tier_of_rank(r) + 1} components"
            else:
                ings = part_ingredients(d, t, gaps)
                cost = ", ".join(f"{a} {i.split('.', 1)[1]}" for i, a in ings) + " (components only)"
            steps.append({"target": t, "rank": r, "origin": origin, "cost": cost})
        out.append({"family": key, "category": d.category(name) if name else "", "example": name,
                    "exists": sorted(exist.get(key, set())), "steps": steps})
    return out
