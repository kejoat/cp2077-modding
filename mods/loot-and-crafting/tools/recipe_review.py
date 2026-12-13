# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Recipe review generator for RECIPES.md (loot-and-crafting, issue #12).

Reads CDPR's REDmod TweakDB sources of the installed game (2.51 + Phantom Liberty) and writes one CSV row per
crafting recipe target (the item record a known recipe crafts), with:

- what it crafts (category, item type, quality, ++ marker, iconic), its ingredients;
- every recipe item that teaches it and where those come from (starting craft book, loot tables, loot queries,
  vendors, access-point rewards, "learn on loot" packages, quest rewards, script grants);
- whether it is obtainable in a new game, only on old saves, only through quests, or not at all;
- whether vanilla hides it (save migration lists);
- the loot-and-crafting keys: recipe family, rank, twin package, and what "learn recipes by scrapping" maps to it.

Standard library only. Run from anywhere:

    python -I mods/loot-and-crafting/tools/recipe_review.py --game "<game folder>" [--loc <dir>] [--out <csv>]

``--game`` defaults to the environment variable CP2077_GAME_DIR. ``--loc`` is an optional folder with WolvenKit JSON
exports of ``onscreens.json`` (base and ep1) for English names. The script-side lists (recipes the 2.51 scripts add
or hide) are in ``data/vanilla_script_recipes.json`` next to the CSV; ``--scripts <decompiled .reds>`` regenerates
that file from a decompiled ``final.redscripts``.
"""

from __future__ import annotations

import argparse
import collections
import csv
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
MOD = os.path.normpath(os.path.join(HERE, ".."))
DATA = os.path.join(MOD, "data")
sys.path.insert(0, os.path.join(MOD, "tests"))
sys.path.insert(0, HERE)

import tweak_parser  # noqa: E402

QUALITY_ORDER = ["Common", "CommonPlus", "Uncommon", "UncommonPlus", "Rare", "RarePlus", "Epic", "EpicPlus",
                 "Legendary", "LegendaryPlus", "LegendaryPlusPlus"]
TIER_WORDS = ["Common", "Uncommon", "Rare", "Epic", "Legendary"]

# Loot-table files whose tables belong to one quest (main, side, Phantom Liberty quest loot).
QUEST_LOOT_PATH = re.compile(r"loot[\\/](main_quests|side_quests)[\\/]|quest_loot\.tweak$|ep1_quest_loot\.tweak$")
QUEST_NAME = re.compile(r"^(q\d|sq\d|mq\d|Q\d|SQ\d|MQ\d|ep1_q|Ep1_q)", re.I)

RECIPE_EXEMPT_TYPES = {"Gen_CraftingMaterial", "Con_Ammo", "Con_Edible", "Con_Inhaler", "Con_Injector",
                       "Con_LongLasting", "Con_Skillbook", "Gad_Grenade"}  # = LACRecipeExempt

# Access-point quickhack recipe pools read by AccessPointControllerPS.GetQuickhackReward (2.51 scripts).
BREACH_POOLS = {
    "Items.AllUncommonProgramsRecipes": "access point breach, player level 3-13",
    "Items.AllRareProgramsRecipes": "access point breach, player level 14-21",
    "Items.AllEpicProgramsRecipes": "access point breach, player level 22-29",
    "Items.AllLegendaryProgramsRecipes": "access point breach, player level 30+",
    "Items.AllLegendaryPlusPlusProgramsRecipes": "access point breach bonus, player level 51+",
}

# Real new-game builds (PlayerDevelopmentData.RefreshDevelopmentSystem and the PL standalone start).
NEW_GAME_BUILDS = ["ProgressionBuilds.StreetKidStarting", "ProgressionBuilds.NomadStarting",
                   "ProgressionBuilds.CorporateStarting", "ProgressionBuilds.StartingBuild",
                   "ProgressionBuilds.EP1_Standalone_StartingBuild"]


# ---------------------------------------------------------------------------------------------------------------
# Loading
# ---------------------------------------------------------------------------------------------------------------

def load_db(game):
    root = os.path.join(game, "tools", "redmod", "tweaks")
    if not os.path.isdir(root):
        sys.exit(f"no REDmod tweak sources under {root}")
    db = tweak_parser.TweakDB.load(root)
    return db, not_queryable(root)


_ATTR = re.compile(r"\[([^\[\]]*)\]\s*([A-Za-z_][A-Za-z0-9_.]*)\s*(?::|\{)")
_PKG = re.compile(r"^\s*package\s+([A-Za-z0-9_.]+)", re.M)


def not_queryable(root):
    """Record names marked [ notQueryable ] (the tweak compiler leaves them out of ItemQuery results)."""
    out = set()
    for dirpath, _dirs, files in os.walk(root):
        for fn in files:
            if not fn.endswith(".tweak"):
                continue
            with open(os.path.join(dirpath, fn), encoding="utf-8", errors="replace") as f:
                text = f.read()
            pkgs = [(m.start(), m.group(1)) for m in _PKG.finditer(text)]
            for m in _ATTR.finditer(text):
                if "notQueryable" not in m.group(1):
                    continue
                pkg = ""
                for pos, name in pkgs:
                    if pos < m.start():
                        pkg = name
                name = m.group(2)
                out.add(name if "." in name else f"{pkg}.{name}")
    return out


def load_loc(folder):
    """LocKey number -> English text from WolvenKit JSON exports of onscreens.json (any *.json under folder)."""
    out = {}
    if not folder:
        return out
    for dirpath, _dirs, files in os.walk(folder):
        for fn in files:
            if not fn.endswith(".json"):
                continue
            with open(os.path.join(dirpath, fn), encoding="utf-8") as f:
                data = json.load(f)
            try:
                entries = data["Data"]["RootChunk"]["root"]["Data"]["entries"]
            except (KeyError, TypeError):
                continue
            for e in entries:
                text = e.get("femaleVariant") or e.get("maleVariant") or ""
                out[str(e.get("primaryKey"))] = text
                if e.get("secondaryKey"):
                    out[e["secondaryKey"]] = text
    return out


def extract_script_lists(reds_path):
    """Recipe IDs the 2.51 scripts add, hide or give, per function (from a decompiled final.redscripts)."""
    with open(reds_path, encoding="utf-8", errors="replace") as f:
        text = f.read()
    funcs = {}
    for m in re.finditer(r"\n  (?:private|public|protected)[^\n]*? func (\w+)\(", text):
        start = m.end()
        end = text.find("\n  }\n", start)
        body = text[start:end]
        add = re.findall(r'AddRecipe\(\s*t"([^"]+)"', body)
        hide = re.findall(r'HideRecipe\(\s*t"([^"]+)",\s*true', body)
        hide += re.findall(r'HideConsumableRecipe\([^,]+,\s*t"([^"]+)"\)', body)
        give = [g for g in re.findall(r'GiveItemByTDBID\([^,]+,\s*t"([^"]+)"', body) if "Recipe" in g]
        if add or hide or give:
            key = m.group(1)
            n = 2
            while key in funcs:
                key = f"{m.group(1)}#{n}"
                n += 1
            funcs[key] = {"add": add, "hide": hide, "give": give}
    return funcs


# ---------------------------------------------------------------------------------------------------------------
# Record helpers
# ---------------------------------------------------------------------------------------------------------------

class Data:
    def __init__(self, db, nq, loc, script):
        self.db = db
        self.nq = nq
        self.loc = loc
        self.script = script
        self.refs = self._refs()

    # -- generic --
    def r(self, name):
        return self.db.resolve(name) if name in self.db.raw else {}

    def root_type(self, name):
        cur, depth = name, 0
        while cur in self.db.raw and depth < 64:
            base = self.db.raw[cur][0]
            if base is None:
                return None
            if base not in self.db.raw:
                return base.split(".")[-1]
            cur, depth = base, depth + 1
        return None

    def ancestors(self, name):
        out, cur, depth = [], self.db.base_of(name), 0
        while cur and depth < 64:
            out.append(cur)
            cur, depth = self.db.base_of(cur), depth + 1
        return out

    def own_fields(self, name):
        return {f for f, _op, _v in self.db.raw[name][1]} if name in self.db.raw else set()

    def _refs(self):
        idx = collections.defaultdict(list)

        def walk(v, out):
            if isinstance(v, str):
                out.append(v)
            elif isinstance(v, list):
                for x in v:
                    walk(x, out)
            elif isinstance(v, dict):
                for x in v.values():
                    walk(x, out)

        for name, (_base, fields, _path) in self.db.raw.items():
            for field, _op, value in fields:
                out = []
                walk(value, out)
                for s in out:
                    if s != name and s in self.db.raw:
                        idx[s].append((name, field))
        return {k: sorted(set(v)) for k, v in idx.items()}

    def text(self, lockey):
        if not lockey:
            return ""
        key = lockey.split("#", 1)[1] if lockey.startswith("LocKey#") else lockey
        return self.loc.get(key, "")

    def quality(self, name):
        q = self.r(name).get("quality") or ""
        return q.replace("Quality.", "")

    def qvalue(self, name):
        q = self.r(name).get("quality")
        return self.r(q).get("value", -1) if q else -1

    def plus_plus(self, name):
        r = self.r(name)
        if "Tier6Shard" in (r.get("tags") or []):
            return True
        for m in r.get("statModifiers") or []:
            st = self.r(m).get("statType") if isinstance(m, str) else (m or {}).get("statType")
            if st == "BaseStats.IsItemIconic":
                return True
        return False

    def rank(self, name):
        v = self.qvalue(name)
        if v < 0:
            return -1
        if self.plus_plus(name) and 8 <= v < 10:
            return 10
        return v

    def package(self, name):
        """CraftingData identity: a named package, or the record that defines the inline one."""
        pkg = self.r(name).get("CraftingData")
        if not pkg:
            return ""
        if isinstance(pkg, str):
            return pkg
        cur = name
        while cur and "CraftingData" not in self.own_fields(cur):
            cur = self.db.base_of(cur)
        return (cur or name) + ".CraftingData"

    def ingredients(self, name):
        pkg = self.r(name).get("CraftingData")
        if not pkg:
            return None
        body = pkg if isinstance(pkg, dict) else self.r(pkg)
        out = []
        for el in body.get("craftingRecipe") or []:
            e = el if isinstance(el, dict) else self.r(el)
            out.append((e.get("ingredient") or "", e.get("amount", 0)))
        return out

    def item_type(self, name):
        t = (self.r(name).get("itemType") or "").replace("ItemType.", "")
        if not t:
            # schema defaults (package RTDB) are not in the sources: Grenade -> Gad_Grenade etc.
            t = {"Grenade": "Gad_Grenade"}.get(self.root_type(name) or "", "")
        return t

    def tags(self, name):
        return [t for t in (self.r(name).get("tags") or []) if isinstance(t, str)]

    def category(self, name):
        t = self.item_type(name)
        tags = self.tags(name)
        if "CraftingPart" in tags or t == "Gen_CraftingMaterial":
            return "component"
        if t == "Con_Ammo" or name.startswith("Ammo."):
            return "ammo"
        if t == "Gad_Grenade":
            return "grenade"
        if t.startswith("Con_"):
            return "consumable"
        if t == "Prt_Program":
            return "quickhack"
        if t.startswith("Wea_"):
            if "IconicWeapon" in tags or "DeprecatedIconic" in tags:
                return "iconic weapon"
            return "weapon"
        if t in ("Prt_Muzzle", "Prt_HandgunMuzzle", "Prt_RifleMuzzle", "Prt_Scope", "Prt_ShortScope",
                 "Prt_LongScope", "Prt_PowerSniperScope", "Prt_TechSniperScope"):
            return "attachment"
        if t.startswith("Prt_") and t.endswith("Mod"):
            return "weapon mod"
        if t.startswith("Prt_"):
            return "cyberware mod"
        if t.startswith("Clo_"):
            return "clothing"
        if (self.r(name).get("itemCategory") or "") == "ItemCategory.Cyberware" or t.startswith("Cyb"):
            return "cyberware"
        return "other"

    def name_text(self, name):
        return self.text(self.r(name).get("displayName") or "")

    def loot_context(self, table):
        path = self.db.raw[table][2] if table in self.db.raw else ""
        short = table.split(".", 1)[-1]
        if re.search(r"item_pass_loot_tables|samples\.tweak|[\\/]gym_|test_records", path):
            return "debug"
        if QUEST_LOOT_PATH.search(path) or QUEST_NAME.match(short):
            return "quest"
        if re.search(r"[\\/](ma|ms|sts)[\\/]|minor_activity|ma_npcs_rewards|sts_loot", path) or \
                re.match(r"^(ma_|Loot_ma_|sts_|ms_)", short):
            return "activity"
        return "general"


# ---------------------------------------------------------------------------------------------------------------
# Sources
# ---------------------------------------------------------------------------------------------------------------

class Source:
    """kind: start, start-pl, start-item, loot, loot-query, vendor, vendor-query, breach, onloot, reward, script,
    old-save, debug. context: general, quest, activity, debug, old-save."""

    __slots__ = ("kind", "detail", "context")

    def __init__(self, kind, detail, context="general"):
        self.kind, self.detail, self.context = kind, detail, context

    def key(self):
        return (self.kind, self.detail, self.context)

    def __repr__(self):
        return f"{self.kind}:{self.detail}" + ("" if self.context == "general" else f"[{self.context}]")


def item_queries(d: Data):
    """Every ItemQuery record that a loot table or vendor uses, with its users."""
    out = {}
    for name in d.db.raw:
        if not name.startswith("Query."):
            continue
        if d.root_type(name) not in ("ItemQuery", "ItemArrayQuery"):
            continue
        users = [(r, f) for r, f in d.refs.get(name, []) if r.split(".")[0] in ("LootTables", "Vendors")]
        if not users:
            continue
        q = d.r(name)
        rt = q.get("recordType") or ""
        if not rt or rt not in d.db.raw:
            continue
        out[name] = (rt, set(q.get("tags") or []), set(q.get("tagsToExclude") or []), users)
    return out


def query_matches(d: Data, record, rt, tags, excl):
    if record in d.nq:
        return False
    if rt != record and rt not in d.ancestors(record):
        return False
    rtags = set(d.tags(record))
    return tags <= rtags and not (excl & rtags)


def vendors_of(d: Data, vendor_item):
    return [r for r, f in d.refs.get(vendor_item, []) if r.startswith("Vendors.") and f == "itemStock"]


_VENDOR_KIDS = {}


def vendor_label(d: Data, vendor):
    """Vendor name, plus how many vendor records inherit its stock (base records such as Vendors.Gunsmith)."""
    if not _VENDOR_KIDS:
        for n in d.db.raw:
            if n.startswith("Vendors."):
                for a in d.ancestors(n):
                    _VENDOR_KIDS[a] = _VENDOR_KIDS.get(a, 0) + 1
    kids = _VENDOR_KIDS.get(vendor, 0)
    short = vendor.split(".", 1)[1]
    return f"{short} (+{kids} inheriting)" if kids else short


def recipe_item_sources(d: Data, rec, queries):
    src = []
    for ref, field in d.refs.get(rec, []):
        pkg = ref.split(".")[0]
        if pkg in ("Debug", "TEST") or ref.startswith("Query.") or pkg == "Prereqs":
            continue
        if field == "hideOnItemsAdded":
            continue
        if pkg == "LootTables":
            ctx = d.loot_context(ref)
            src.append(Source("loot", ref.split(".", 1)[1], ctx))
        elif pkg == "Vendors" and field == "itemStock":
            src.append(Source("vendor", vendor_label(d, ref)))
        elif pkg == "Vendors":
            for v in vendors_of(d, ref):
                src.append(Source("vendor", vendor_label(d, v)))
        elif ref in BREACH_POOLS:
            src.append(Source("breach", BREACH_POOLS[ref]))
        elif field == "OnLooted":
            looted = ref.split(".", 1)[1]
            tags = d.tags(ref)
            ctx = "quest" if ("Quest" in tags or QUEST_NAME.match(looted)) else "general"
            src.append(Source("onloot", looted, ctx))
        elif pkg == "ProgressionBuilds":
            if ref in NEW_GAME_BUILDS:
                src.append(Source("start-item", ref.split(".", 1)[1]))
            else:
                src.append(Source("debug", ref, "debug"))
        elif pkg in ("QuestRewards", "RPGActionRewards", "Rewards"):
            src.append(Source("reward", ref.split(".", 1)[1], "quest"))
        elif pkg == "ControlledLoot":
            src.append(Source("loot", ref.split(".", 1)[1]))
        else:
            src.append(Source("other", f"{ref}.{field}", "unknown"))
    if rec not in d.nq:
        for qname, (rt, tags, excl, users) in queries.items():
            if query_matches(d, rec, rt, tags, excl):
                for ref, _f in users:
                    if ref.split(".")[0] in ("Debug", "TEST"):
                        continue
                    if ref.startswith("LootTables."):
                        src.append(Source("loot-query", f"{ref.split('.', 1)[1]} ({qname.split('.', 1)[1]})",
                                          d.loot_context(ref)))
                    else:
                        src.append(Source("vendor-query", f"{ref.split('.', 1)[1]} ({qname.split('.', 1)[1]})"))
    for fn, lists in d.script.items():
        if rec in lists.get("give", []):
            src.append(Source("script", f"{fn} gives {rec.split('.', 1)[1]}", "quest"))
    return src


SCRIPT_CONTEXT = {
    # CraftingSystem.OnRestored steps that add recipes (2.51). Only AddCraftbookRecipes and AddAmmoRecipes run for
    # every save; the rest compensate for content owned on an old save.
    "AddCraftbookRecipes": ("start", "general"),
    "AddAmmoRecipes": ("start", "general"),
}


# ---------------------------------------------------------------------------------------------------------------
# Main analysis
# ---------------------------------------------------------------------------------------------------------------

def recipe_target(d: Data, rec):
    cr = d.r(rec).get("craftingResult")
    if isinstance(cr, dict):
        return cr.get("item") or ""
    if isinstance(cr, str) and cr:
        return d.r(cr).get("item") or ""
    return ""


def analyse(d: Data):
    queries = item_queries(d)
    recipe_items = [n for n in d.db.raw if d.root_type(n) == "ItemRecipe" and recipe_target(d, n)]
    by_target = collections.defaultdict(list)
    for rec in recipe_items:
        by_target[recipe_target(d, rec)].append(rec)

    targets = collections.OrderedDict()

    def add(t, src):
        targets.setdefault(t, [])
        if src is not None:
            targets[t].append(src)

    for rec in recipe_items:
        add(recipe_target(d, rec), None)
    # starting craft books
    for cb, kind in (("Craftbooks.playerCanCraft", "start"), ("Craftbooks.playerCanCraft_Ep1_standalone", "start-pl"),
                     ("Craftbooks.allRecipesCraftbook", "debug"), ("Craftbooks.defaultVendorCraftbook", "debug"),
                     ("Craftbooks.advancedVendorCraftbook", "debug")):
        for t in d.r(cb).get("craftableItem") or []:
            if kind == "debug":
                add(t, Source("debug", cb, "debug"))
            elif kind == "start-pl" and t in (d.r("Craftbooks.playerCanCraft").get("craftableItem") or []):
                continue
            else:
                add(t, Source(kind, cb.split(".", 1)[1]))
    # quest rewards with a direct recipe list
    for name in d.db.raw:
        rr = d.r(name).get("recipes")
        if name.split(".")[0] in ("QuestRewards", "RPGActionRewards") and isinstance(rr, list):
            for t in rr:
                add(t, Source("reward", name.split(".", 1)[1], "quest"))
    # script grants
    for fn, lists in d.script.items():
        kind, ctx = SCRIPT_CONTEXT.get(fn.split("#")[0], ("old-save", "old-save"))
        for t in lists.get("add", []):
            add(t, Source(kind if kind != "start" else "start", f"script {fn}", ctx))
    # every craftable record, to find the ones nothing teaches
    for name in d.db.raw:
        if name.startswith(("Items.", "Ammo.")) and d.r(name).get("CraftingData") and d.root_type(name) != "ItemRecipe":
            add(name, None)

    hidden = collections.defaultdict(list)
    for fn, lists in d.script.items():
        for t in lists.get("hide", []):
            hidden[t].append(fn)

    rows = []
    item_src_cache = {}
    for t, direct in targets.items():
        if t not in d.db.raw:
            rows.append({"target": t, "missing": True, "direct": direct, "recipes": by_target.get(t, [])})
            continue
        rec_sources = {}
        for rec in sorted(by_target.get(t, [])):
            if rec not in item_src_cache:
                item_src_cache[rec] = recipe_item_sources(d, rec, queries)
            rec_sources[rec] = item_src_cache[rec]
        rows.append({"target": t, "missing": False, "direct": direct, "recipes": sorted(by_target.get(t, [])),
                     "rec_sources": rec_sources, "hidden": hidden.get(t, [])})
    return rows, by_target, queries


def obtainability(row):
    """new-game | quest-only | old-save | debug-only | none"""
    srcs = list(row["direct"])
    for s in (row.get("rec_sources") or {}).values():
        srcs.extend(s)
    ctx = {s.context for s in srcs}
    if ctx & {"general", "activity"}:
        return "new-game"
    if "quest" in ctx:
        return "quest-only"
    if "old-save" in ctx:
        return "old-save"
    if "debug" in ctx:
        return "debug-only"
    if "unknown" in ctx:
        return "unknown"
    return "none"


def compact_sources(row, limit=6):
    out = collections.OrderedDict()
    for s in row["direct"]:
        out.setdefault(s.kind, set()).add(s.detail)
    for rec, srcs in (row.get("rec_sources") or {}).items():
        for s in srcs:
            out.setdefault(s.kind, set()).add(s.detail)
    parts = []
    for kind, details in out.items():
        ds = sorted(details)
        more = f" +{len(ds) - limit}" if len(ds) > limit else ""
        parts.append(f"{kind}: " + ", ".join(ds[:limit]) + more)
    return " | ".join(parts)


# -- loot-and-crafting mirrors ---------------------------------------------------------------------------------------

def lac_filterable(d: Data, t):
    return not (d.item_type(t) in RECIPE_EXEMPT_TYPES or "CraftingPart" in d.tags(t)) and \
        bool(d.r(t).get("displayName"))


def lac_family(d: Data, t):
    return (d.r(t).get("displayName") or "", d.item_type(t), "IconicWeapon" in d.tags(t))


LEARN_GUARD_TAGS = ("Quest", "UnequipBlocked", "IconicWeapon", "DeprecatedIconic", "CraftingPart")
LEARN_CATEGORIES = ("weapon", "weapon mod", "attachment", "quickhack", "cyberware mod")


def learnable_targets(d: Data, table):
    """The recipes "Learn recipes by scrapping" may teach (RecipeTargets.reds): every recipe target a new game can
    obtain in vanilla (start, loot, vendors, breach, learn-on-loot; not quest-only, old-save or debug), with a fixed
    quality and ingredients, of a category the feature covers, and none of the learn guards."""
    out = []
    for r in table:
        t = r["target"]
        if r.get("obtainable") != "new-game" or r.get("category") not in LEARN_CATEGORIES:
            continue
        if any(x in d.tags(t) for x in LEARN_GUARD_TAGS) or d.item_type(t) in RECIPE_EXEMPT_TYPES:
            continue
        if (d.r(t).get("itemCategory") or "") == "ItemCategory.Cyberware" or d.qvalue(t) < 0:
            continue
        if not d.ingredients(t):
            continue
        out.append(t)
    return sorted(out)


def lac_learn_source(d: Data, name, learnable, gaps=()):
    """LACLearnSourceFor on a record: 'own', 'family' or ''. `gaps`: the tier-gap list when "Fill tier gaps by
    scrapping" is on (LACLearnableRecipeIndex.Contains(id, allowGaps))."""
    tags = d.tags(name)
    if any(x in tags for x in LEARN_GUARD_TAGS):
        return ""
    if d.item_type(name) in RECIPE_EXEMPT_TYPES:
        return ""
    if (d.r(name).get("itemCategory") or "") == "ItemCategory.Cyberware":
        return ""
    if name in learnable or name in gaps:
        return "own"
    if d.item_type(name).startswith("Wea_"):
        return "family"
    return ""


def lac_learn_target(d: Data, name, tier, learnable, gaps=()):
    """LACLearnFromScrap's choice of recipe (without the craft book): own record, or the first listed recipe of
    the same weapon (display name, item type) at the scrapped tier (learnable list first, then the gap list)."""
    src = lac_learn_source(d, name, learnable, gaps)
    if src == "own":
        return name
    if src == "family" and 0 <= tier <= 4:
        key = (d.r(name).get("displayName"), d.item_type(name), tier * 2)
        for t in list(learnable) + list(gaps):
            if (d.r(t).get("displayName"), d.item_type(t), d.qvalue(t)) == key:
                return t
    return None


# -- 0.2.5: tier gaps (P3) and "Recipes only by scrapping" (P4) ------------------------------------------------------

TIER_OF_RANK = {0: "Common", 2: "Uncommon", 4: "Rare", 6: "Epic", 8: "Legendary"}
GAP_CATEGORIES = ("weapon mod", "quickhack", "attachment")
# A weapon mod is crafted from two of the tier below. At the bottom of a chain the two missing lower-tier mods are
# replaced by their component value: 10 components of that tier each, what a craftable attachment (the other weapon
# part with a recipe) costs. So a bottom-tier gap costs 2 x 10 components of the tier below.
GAP_MOD_COMPONENTS = 20


def item_obtainable(d: Data, name):
    """True if a new game can get the item itself (loot tables and queries, vendors, starting items)."""
    cache = d.__dict__.setdefault("_item_ob", {})
    if name not in cache:
        srcs = recipe_item_sources(d, name, d.queries)
        cache[name] = any(s.context in ("general", "activity") and s.kind != "onloot" for s in srcs)
    return cache[name]


def _gap_candidate(d: Data, name):
    if not name.startswith("Items.") or d.root_type(name) == "ItemRecipe" or d.r(name).get("deprecated") is True:
        return False
    if any(x in d.tags(name) for x in LEARN_GUARD_TAGS) or d.item_type(name) in RECIPE_EXEMPT_TYPES:
        return False
    return bool(d.r(name).get("displayName")) and d.rank(name) >= 0 and disassemblable(d, name)


def _component(tier_rank):
    return f"Items.{TIER_OF_RANK[tier_rank]}Material1"


def scrap_gaps(d: Data, learnable):
    """P3 (owner, 2026-12-13): recipes scrapping teaches only with "Fill tier gaps by scrapping". An item whose
    family (display name + item type) has learnable recipes, but none at the item's own tier. Each entry:
    {target, category, rank, kind: 'existing' (the record already has crafting data) | 'new' (crafting data from
    gap_recipes.yaml), ingredients: [(record, amount)], rule}. Not gaps: Common weapon mods (no mod has a Common
    recipe; they are the base material of every chain), families without any learnable recipe, Random-quality loot
    attachments (no fixed-tier record to teach)."""
    ls = set(learnable)
    fam_learn = collections.defaultdict(dict)
    for t in learnable:
        fam_learn[(d.r(t).get("displayName"), d.item_type(t))][d.rank(t)] = t
    out = []
    # weapons: a learnable weapon missing a base tier; only an existing craftable record can fill it
    by_key = collections.defaultdict(list)
    for n in d.db.raw:
        if n.startswith("Items.") and d.item_type(n).startswith("Wea_") and d.ingredients(n):
            by_key[(d.r(n).get("displayName"), d.item_type(n), d.qvalue(n))].append(n)
    for key, ranks in sorted(fam_learn.items(), key=lambda x: str(x[0])):
        if not key[1].startswith("Wea_"):
            continue
        for q in sorted(TIER_OF_RANK):
            if q in ranks:
                continue
            cands = sorted(n for n in by_key.get((key[0], key[1], q), []) if n not in ls and _gap_candidate(d, n)
                           and n.startswith("Items.Craftable_"))
            if cands:
                out.append({"target": cands[0], "category": "weapon", "rank": q, "kind": "existing",
                            "ingredients": d.ingredients(cands[0]), "rule": "existing craftable record"})
    # weapon mods, quickhacks, attachments: the record itself at its own tier
    for n in sorted(d.db.raw):
        if n in ls or d.category(n) not in GAP_CATEGORIES or not _gap_candidate(d, n):
            continue
        key = (d.r(n).get("displayName"), d.item_type(n))
        learn_ranks = fam_learn.get(key)
        rank = d.rank(n)
        if not learn_ranks or rank in learn_ranks:
            continue
        cat = d.category(n)
        if cat == "weapon mod" and rank == 0:
            continue
        ing = d.ingredients(n)
        if ing:
            out.append({"target": n, "category": cat, "rank": rank, "kind": "existing", "ingredients": ing,
                        "rule": "existing crafting data"})
            continue
        if rank % 2 or rank > 8:
            continue
        neighbour = learn_ranks[min(learn_ranks, key=lambda r: abs(r - rank))]
        n_ing = d.ingredients(neighbour)
        if all(re.fullmatch(r"Items\.(Common|Uncommon|Rare|Epic|Legendary)Material1", i) for i, _a in n_ing):
            ing = [(_component(rank), a) for _i, a in n_ing]
            rule = f"as {neighbour.split('.', 1)[1]}, components of its own tier"
        elif cat == "weapon mod" and rank >= 2:
            ing = [(_component(rank - 2), GAP_MOD_COMPONENTS)]
            rule = "bottom of the mod chain: 2 x 10 components of the tier below"
        else:
            continue
        out.append({"target": n, "category": cat, "rank": rank, "kind": "new", "ingredients": ing, "rule": rule})
    return out


def scrap_source_obtainable(d: Data, target):
    """Can a new game get an item whose scrapping teaches `target` (LACLearnFromScrap)? Own record for weapon mods,
    attachments and quickhacks; any weapon of the same display name and item type for weapons (looted weapons have
    Random quality and roll their tier)."""
    if not d.item_type(target).startswith("Wea_"):
        return item_obtainable(d, target)
    cache = d.__dict__.setdefault("_weapon_keys", None)
    if cache is None:
        cache = collections.defaultdict(list)
        for n in d.db.raw:
            if n.startswith("Items.") and d.item_type(n).startswith("Wea_") and d.root_type(n) != "ItemRecipe" \
                    and lac_learn_source(d, n, ()) == "family" and disassemblable(d, n):
                cache[(d.r(n).get("displayName"), d.item_type(n))].append(n)
        d._weapon_keys = cache
    return any(item_obtainable(d, n) for n in cache.get((d.r(target).get("displayName"), d.item_type(target)), []))


VENDOR_KINDS = ("vendor", "vendor-query")


def vendor_recipe_plan(d: Data, rows, table, learnable):
    """P4 (owner, 2026-12-13), option "Recipes only by scrapping": what happens to each recipe item a vendor sells.
    Removed from the stock: recipes scrapping can teach (target on the learnable list) whose scrap source a new game
    can obtain. Kept: everything else; `unobtainable` marks the ones that would have no other new-game source."""
    ls = set(learnable)
    byt = {r["target"]: r for r in table}
    plan = []
    for row in rows:
        if row["missing"]:
            continue
        t = row["target"]
        other = any(s.context in ("general", "activity") for s in row["direct"])
        sold = []
        for rec, srcs in row["rec_sources"].items():
            if any(s.kind in VENDOR_KINDS for s in srcs):
                sold.append(rec)
            if any(s.kind not in VENDOR_KINDS and s.context in ("general", "activity") for s in srcs):
                other = True
        if not sold:
            continue
        learn = t in ls
        scrap_ok = learn and scrap_source_obtainable(d, t)
        for rec in sorted(sold):
            plan.append({"recipe": rec, "target": t, "category": byt[t]["category"], "rank": byt[t]["rank"],
                         "action": "remove" if scrap_ok else "keep", "learnable": learn, "scrap_ok": scrap_ok,
                         "other_source": other, "unobtainable": not scrap_ok and not other})
    return plan


GAP_YAML_HEADER = """# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
#
# Crafting data for the tier gaps that "Fill tier gaps by scrapping" teaches
# (owner decision P3, RECIPES.md). GENERATED by tools/recipe_review.py
# --write-targets; tests/test_data.py fails on drift. These item records exist
# in the game without crafting data; the recipe is only ever known if scrapping
# taught it. Ingredients are derived from the neighbouring tiers (rule per
# record in the comment; see RECIPES.md).
"""


def gap_yaml(gaps):
    lines = [GAP_YAML_HEADER]
    elems = {}
    for g in gaps:
        if g["kind"] != "new":
            continue
        for i, a in g["ingredients"]:
            elems[(i, a)] = f"LootAndCrafting.GapIngredient_{i.split('.', 1)[1]}_x{a}"
    for (i, a), name in sorted(elems.items(), key=lambda x: x[1]):
        lines.append(f"{name}:\n  $type: RecipeElement\n  ingredient: {i}\n  amount: {a}\n")
    for g in gaps:
        if g["kind"] != "new":
            continue
        short = g["target"].split(".", 1)[1]
        pkg = f"LootAndCrafting.GapCraft_{short}"
        lines.append(f"# {short}: {g['rule']}")
        lines.append(f"{pkg}:\n  $type: CraftingPackage\n  craftingRecipe:")
        for i, a in g["ingredients"]:
            lines.append(f"    - {elems[(i, a)]}")
        lines.append(f"\n{g['target']}:\n  CraftingData: {pkg}\n")
    return "\n".join(lines).rstrip() + "\n"


def write_gap_yaml(gaps, path=None):
    path = path or os.path.join(MOD, "r6", "tweaks", "LootAndCrafting", "gap_recipes.yaml")
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(gap_yaml(gaps))


TARGETS_HEADER = """// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Recipes "Learn recipes by scrapping" may teach (LearnRecipes.reds), for game
// 2.51 + Phantom Liberty. GENERATED by tools/recipe_review.py --write-targets
// from the REDmod tweak sources; tests/test_data.py recomputes it and fails on
// drift. The rule: a recipe target that a new game can obtain in vanilla
// (starting craft book, loot tables and queries, vendors, access-point breach,
// "learn on loot" packages of weapon mods; not quest-only, old-save or debug),
// with a fixed quality and ingredients, a weapon, weapon mod, attachment or
// quickhack, not iconic, quest, component, cyberware, ammo, consumable or
// grenade. Weapon entries also serve the looted-weapon lookup by display name,
// item type and quality (see RECIPES.md).

module LootAndCrafting

public func LACLearnableRecipeTargets() -> array<TweakDBID> {
  let a: array<TweakDBID>;
"""


GAPS_HEADER = """
// Tier gaps (owner decision P3, 0.2.5): taught only with "Fill tier gaps by
// scrapping". Items whose family has learnable recipes but none at the item's
// own tier; the record is the recipe (weapons: the existing craftable record
// of that tier). Records marked "new" get their crafting data from
// r6/tweaks/LootAndCrafting/gap_recipes.yaml. See RECIPES.md.

public func LACGapRecipeTargets() -> array<TweakDBID> {
  let a: array<TweakDBID>;
"""


def write_targets_reds(targets, gaps=(), path=None):
    path = path or os.path.join(MOD, "r6", "scripts", "LootAndCrafting", "RecipeTargets.reds")
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(TARGETS_HEADER)
        for t in targets:
            f.write(f'  ArrayPush(a, t"{t}");\n')
        f.write("  return a;\n}\n")
        f.write(GAPS_HEADER)
        for g in gaps:
            note = " // new" if g["kind"] == "new" else ""
            f.write(f'  ArrayPush(a, t"{g["target"]}");{note}\n')
        f.write("  return a;\n}\n")


def gaps_from_script():
    """The gap list in RecipeTargets.reds, in file order."""
    path = os.path.join(MOD, "r6", "scripts", "LootAndCrafting", "RecipeTargets.reds")
    with open(path, encoding="utf-8") as f:
        text = f.read()
    return re.findall(r'ArrayPush\(a, t"([^"]+)"\);', text[text.index("LACGapRecipeTargets"):])


def compute(game, loc=None, script_json=None):
    """Load everything and build the table (also used by tests/test_data.py)."""
    with open(script_json or os.path.join(DATA, "vanilla_script_recipes.json"), encoding="utf-8") as f:
        script = json.load(f)
    db, nq = load_db(game)
    d = Data(db, nq, load_loc(loc), script)
    rows, by_target, queries = analyse(d)
    d.queries = queries
    table = build_rows(d, rows)
    table.sort(key=lambda r: (r.get("category", ""), r["target"]))
    return d, rows, by_target, table


# Schema default of Item.objectActions (items/schema.tweak). Records that never set the field (weapon mods,
# attachments, cyberware mods) inherit it, so they can be disassembled; `objectActions = []` turns it off.
DEFAULT_OBJECT_ACTIONS = ["ItemAction.Drop", "ItemAction.Disassemble"]


def disassemblable(d: Data, name):
    acts = d.r(name).get("objectActions")
    if acts is None:
        acts = DEFAULT_OBJECT_ACTIONS
    return any(isinstance(a, str) and a.endswith("Disassemble") for a in acts)


def targets_from_script():
    """The list in RecipeTargets.reds, in file order."""
    path = os.path.join(MOD, "r6", "scripts", "LootAndCrafting", "RecipeTargets.reds")
    with open(path, encoding="utf-8") as f:
        text = f.read()
    end = text.find("LACGapRecipeTargets")
    return re.findall(r'ArrayPush\(a, t"([^"]+)"\);', text if end < 0 else text[:end])


# ---------------------------------------------------------------------------------------------------------------
# Output
# ---------------------------------------------------------------------------------------------------------------

COLUMNS = ["target", "name", "category", "item_type", "quality", "rank", "plus_plus", "iconic", "obtainable",
           "sources", "recipe_items", "hidden_by_vanilla", "ingredients", "package", "family_key", "lac_filtered",
           "learn_by_scrap", "scrap_gap", "vendor_scrap_only", "notes"]


def tier_label(rank):
    if rank < 0:
        return "random/none"
    if rank >= 10:
        return "Tier 5++"
    return f"Tier {rank // 2 + 1}" + ("+" if rank % 2 else "")


def build_rows(d: Data, rows):
    out = []
    for row in rows:
        t = row["target"]
        if row["missing"]:
            out.append({"target": t, "notes": "target record missing", "obtainable": obtainability(row),
                        "sources": compact_sources(row), "recipe_items": ";".join(row["recipes"])})
            continue
        ing = d.ingredients(t)
        notes = []
        if ing is None:
            notes.append("no CraftingData")
        rank = d.rank(t)
        out.append({
            "target": t,
            "name": d.name_text(t),
            "category": d.category(t),
            "item_type": d.item_type(t),
            "quality": d.quality(t),
            "rank": tier_label(rank),
            "plus_plus": "yes" if d.plus_plus(t) else "",
            "iconic": "yes" if ("IconicWeapon" in d.tags(t) or "DeprecatedIconic" in d.tags(t)) else "",
            "obtainable": obtainability(row),
            "sources": compact_sources(row),
            "recipe_items": ";".join(r.split(".", 1)[1] for r in row["recipes"]),
            "hidden_by_vanilla": ";".join(row["hidden"]),
            "ingredients": "" if ing is None else ";".join(f"{i.split('.', 1)[-1]}x{a}" for i, a in ing),
            "package": d.package(t),
            "family_key": "|".join(str(x) for x in lac_family(d, t)) if lac_filterable(d, t) and rank >= 0 else "",
            "lac_filtered": "yes" if lac_filterable(d, t) and rank >= 0 else "",
            "notes": "; ".join(notes),
        })
    return out


def annotate(d: Data, rows, table):
    """The 0.2.5 columns: learn_by_scrap, scrap_gap (P3) and vendor_scrap_only (P4: what "Recipes only by
    scrapping" does with the vendor's recipe items for this target: remove, keep, or keep (the only source))."""
    learnable = learnable_targets(d, table)
    learn_set = set(learnable)
    gaps = scrap_gaps(d, learnable)
    gap_set = {g["target"] for g in gaps}
    plan = vendor_recipe_plan(d, rows, table, learnable)
    vendor = {}
    for p in plan:
        vendor[p["target"]] = "remove" if p["action"] == "remove" else ("keep (only source)" if p["unobtainable"]
                                                                        else "keep")
    for r in table:
        r["learn_by_scrap"] = "yes" if r["target"] in learn_set else ""
        r["scrap_gap"] = "yes" if r["target"] in gap_set else ""
        r["vendor_scrap_only"] = vendor.get(r["target"], "")
    return learnable, gaps, plan


def keep_names(table, path):
    """Without --loc: keep the English names of the existing CSV."""
    if not os.path.exists(path):
        return
    with open(path, encoding="utf-8", newline="") as f:
        names = {r["target"]: r.get("name", "") for r in csv.DictReader(f)}
    for r in table:
        if not r.get("name"):
            r["name"] = names.get(r["target"], "")


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--game", default=os.environ.get("CP2077_GAME_DIR"))
    ap.add_argument("--loc", default=None)
    ap.add_argument("--scripts", default=None, help="decompiled final.redscripts: regenerate the script lists")
    ap.add_argument("--out", default=os.path.join(DATA, "recipes.csv"))
    ap.add_argument("--findings", default=None, help="write the findings (text) here")
    ap.add_argument("--write-targets", action="store_true", help="regenerate r6/scripts/.../RecipeTargets.reds")
    args = ap.parse_args(argv)
    if not args.game:
        sys.exit("--game or CP2077_GAME_DIR required")
    script_json = os.path.join(DATA, "vanilla_script_recipes.json")
    if args.scripts:
        lists = extract_script_lists(args.scripts)
        os.makedirs(DATA, exist_ok=True)
        with open(script_json, "w", encoding="utf-8", newline="\n") as f:
            json.dump(lists, f, indent=1, sort_keys=True)
            f.write("\n")
    d, rows, by_target, table = compute(args.game, args.loc, script_json)
    learnable, gaps, _plan = annotate(d, rows, table)
    if not args.loc:
        keep_names(table, args.out)
    if args.write_targets:
        write_targets_reds(learnable, gaps)
        write_gap_yaml(gaps)
        print(f"{len(learnable)} learnable recipe targets, {len(gaps)} tier gaps -> RecipeTargets.reds, "
              "gap_recipes.yaml")
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    with open(args.out, "w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, fieldnames=COLUMNS, lineterminator="\n")
        w.writeheader()
        for r in table:
            w.writerow({k: r.get(k, "") for k in COLUMNS})
    if args.findings:
        import recipe_findings  # noqa: E402  (same folder)
        with open(args.findings, "w", encoding="utf-8", newline="\n") as f:
            recipe_findings.write(d, rows, by_target, table, f)
    print(f"{len(table)} recipe targets -> {args.out}")


if __name__ == "__main__":
    main()
