# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Weapon skin picker (loot-and-crafting, issue #149): the data side.

A weapon "skin" is a vanilla item record ``Items.Preset_<Weapon>_<Variant>`` that looks different from the record a
weapon recipe crafts (``Items.Craftable_<Quality>_<Weapon>`` inherits ``Items.Preset_<Weapon>_Default``) and is
otherwise the same weapon. The picker offers only such pure skins (owner decisions 2026-12-19):

- same display name, stats (stat groups and modifiers), slots (``slotPartList`` and the preset part lists), quality,
  blueprint, packages (OnEquip / OnAttach / OnLooted), attacks and every other flat of the recipe's base record;
- allowed to differ: the look (``visualTags``), the icon (``hudIcon``, ``iconPath``), the description text, NPC-only
  data (``npcRPGData``, ``enableNpcRPGData``) and tags that only name the look (a tag equal to one of the visual
  tags) or route loot (``Courier_RareFind``);
- obtainable in a new game: queryable and not only behind the tags the generic weapon queries leave out, or
  referenced by a real source (loot table, vendor, NPC loadout, airdrop; not debug, test or base-values records);
- one record per look (visual tag); the crafted look itself is the first entry and is never swapped.

Stat variants (Phantom Liberty Krausser weapons, Arasaka Masamune / Nue / Saratoga, iconics, quest and debug presets)
fail the rule above and are listed with their reason by ``--report``. Nothing here is a hand-written list of weapons
or skins.

Standard library only. Regenerate the script list after a game update:

    python -I mods/loot-and-crafting/tools/skins.py --game "<game folder>" --write [--report]

``--game`` defaults to CP2077_GAME_DIR. ``tests/test_data.py`` fails when SkinTargets.reds drifts from the game data;
``tests/test_logic.py`` tests the rule itself with small handmade records.
"""

from __future__ import annotations

import argparse
import collections
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
MOD = os.path.normpath(os.path.join(HERE, ".."))
sys.path.insert(0, os.path.join(MOD, "tests"))
sys.path.insert(0, HERE)

SKIN_REDS = os.path.join(MOD, "r6", "scripts", "LootAndCrafting", "SkinTargets.reds")

# Flats a pure skin may change. Everything else must equal the recipe's base record.
ALLOWED_DIFF = frozenset({
    "visualTags",          # the look
    "tags",                # checked separately (skin_tag_problem)
    "hudIcon",             # HUD weapon icon
    "iconPath",            # inventory icon override
    "localizedDescription",  # flavour text
    "npcRPGData",          # stats an NPC wielder uses, not the player's item
    "enableNpcRPGData",
})
# Tags that only route loot: the Phantom Liberty rare-find pools. No script or stat reads them for the item itself.
LOOT_ROUTING_TAGS = frozenset({"Courier_RareFind"})
# The generic weapon loot queries leave records with these tags out: such a record needs a real reference.
QUERY_EXCLUDED_TAGS = frozenset({"Courier_RareFind", "Krausser", "Dogtown_Weapon"})
# Tags that mark a record as not a regular player weapon.
NOT_A_SKIN_TAGS = frozenset({"IconicWeapon", "DeprecatedIconic", "CyberpsychoWeapon", "Quest", "HideInUI",
                             "Left_Hand", "Left_Hand_Retrofix", "Krausser"})
# Files whose references do not make a record obtainable in a normal game.
NOT_A_SOURCE_PATH = re.compile(r"debug|test|base_values|unit_test|cheat|sandbox|playground|gym", re.I)


# ---------------------------------------------------------------------------------------------------------------
# The rule (pure: resolved flats as dicts; tested with handmade data)
# ---------------------------------------------------------------------------------------------------------------

def _tags(flats):
    return set(flats.get("tags") or [])


def _visual(flats):
    return list(flats.get("visualTags") or [])


def look_words(flats):
    """The visual tags and their stems without a number suffix (look "Neon_03" also tags "Neon")."""
    out = set()
    for v in _visual(flats):
        out.add(v)
        out.add(re.sub(r"_\d+$", "", v))
    return out


def skin_tag_problem(base, cand):
    """Tags the candidate adds or drops that are neither a look word nor a loot-routing tag (sorted list)."""
    looks = look_words(base) | look_words(cand)
    changed = _tags(base) ^ _tags(cand)
    return sorted(t for t in changed if t not in looks and t not in LOOT_ROUTING_TAGS)


def skin_differences(base, cand):
    """Why ``cand`` is not a pure skin of ``base`` (empty list = pure). Both are resolved flats."""
    out = []
    for key in sorted(set(base) | set(cand)):
        if key in ALLOWED_DIFF:
            continue
        if base.get(key) != cand.get(key):
            out.append(key)
    bad = skin_tag_problem(base, cand)
    if bad:
        out.append("tags " + ",".join(bad))
    blocked = sorted(_tags(cand) & NOT_A_SKIN_TAGS)
    if blocked:
        out.append("not a regular weapon (" + ",".join(blocked) + ")")
    if len(_visual(cand)) != 1:
        out.append("visualTags must hold one look")
    return out


def is_obtainable(name, flats, not_queryable, real_refs, query_tags=frozenset()):
    """Referenced by a real source, or queryable and reachable by a loot query: either no tag the generic weapon
    queries skip, or a tag that some query requires (e.g. Query.Courier_RareFind_WeaponQuery)."""
    if real_refs:
        return True
    if name in not_queryable:
        return False
    tags = _tags(flats)
    return not (tags & QUERY_EXCLUDED_TAGS) or bool(tags & QUERY_EXCLUDED_TAGS & set(query_tags))


def pick_per_look(entries, base_name):
    """One record per look. ``entries`` = [(name, look)]; the base keeps its own look; else the shortest name
    (then alphabetical) wins. Returns [(name, look)] with the base first, the rest ordered by look."""
    best = {}
    for name, look in entries:
        cur = best.get(look)
        if cur is None or name == base_name or (cur != base_name and (len(name), name) < (len(cur), cur)):
            best[look] = name
    base_look = next((lk for n, lk in entries if n == base_name), None)
    first = [(best[base_look], base_look)] if base_look in best else []
    rest = sorted(((n, lk) for lk, n in best.items() if lk != base_look), key=lambda e: e[1].lower())
    return first + rest


# ---------------------------------------------------------------------------------------------------------------
# Game data
# ---------------------------------------------------------------------------------------------------------------

def _ancestors(db, name):
    out, cur, depth = [], db.base_of(name), 0
    while cur and depth < 64:
        out.append(cur)
        cur, depth = db.base_of(cur), depth + 1
    return out


def craftable_weapons(db):
    """{Craftable_* weapon record: its base Preset_* record}. Iconic recipes are left out."""
    out = {}
    for name in db.raw:
        if not name.startswith("Items.Craftable_"):
            continue
        base = next((a for a in _ancestors(db, name) if a.startswith("Items.Preset_")), None)
        if not base:
            continue
        flats = db.resolve(name)
        if not flats.get("CraftingData"):
            continue
        if _tags(flats) & {"IconicWeapon", "CraftableIconic", "DeprecatedIconic"}:
            continue
        out[name] = base
    return out


def real_references(db):
    """{record: [referring records outside debug / test / base-values files]} over every flat of every record."""
    idx = collections.defaultdict(set)

    def walk(v, out):
        if isinstance(v, str):
            out.append(v)
        elif isinstance(v, list):
            for x in v:
                walk(x, out)
        elif isinstance(v, dict):
            for x in v.values():
                walk(x, out)

    for name, (_base, fields, path) in db.raw.items():
        if NOT_A_SOURCE_PATH.search(path):
            continue
        for _field, _op, value in fields:
            found = []
            walk(value, found)
            for s in found:
                if s != name and s.startswith("Items.Preset_"):
                    idx[s].add(name)
    return {k: sorted(v) for k, v in idx.items()}


def query_required_tags(db):
    """Tags some item query requires (the ``tags`` flat of Query.* records)."""
    out = set()
    for name in db.raw:
        if name.startswith("Query."):
            out.update(t for t in (db.resolve(name).get("tags") or []) if isinstance(t, str))
    return frozenset(out)


def skin_families(db, not_queryable, refs=None):
    """Returns (families, craftables, report).

    families: {base Preset record: [(record, look)], base first}, only bases with at least two looks;
    craftables: {Craftable record: base} for those bases; report: [(base, candidate, reasons)] of every rejected
    candidate that shares the base's appearance and item type."""
    refs = real_references(db) if refs is None else refs
    qtags = query_required_tags(db)
    crafts = craftable_weapons(db)
    by_app = collections.defaultdict(list)
    for name in db.raw:
        if name.startswith("Items.Preset_"):
            app = db.resolve(name).get("appearanceResourceName")
            if app:
                by_app[app].append(name)
    families, report = {}, []
    for base in sorted(set(crafts.values())):
        rb = db.resolve(base)
        entries = []
        for cand in sorted(by_app.get(rb.get("appearanceResourceName"), [])):
            rc = db.resolve(cand)
            if rc.get("itemType") != rb.get("itemType"):
                continue
            reasons = [] if cand == base else skin_differences(rb, rc)
            if not reasons and cand != base and not is_obtainable(cand, rc, not_queryable, refs.get(cand), qtags):
                reasons = ["not obtainable (not queryable, no real source)"]
            if reasons:
                report.append((base, cand, reasons))
                continue
            look = _visual(rc)[0] if _visual(rc) else ""
            entries.append((cand, look))
        looks = pick_per_look(entries, base)
        if len(looks) >= 2:
            families[base] = looks
    craftables = {c: b for c, b in crafts.items() if b in families}
    return families, craftables, report


# ---------------------------------------------------------------------------------------------------------------
# SkinTargets.reds
# ---------------------------------------------------------------------------------------------------------------

HEADER = """// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Weapon skin picker (issue #149): the weapon recipes that have more than one
// look and the vanilla records of those looks. 2.51 + Phantom Liberty.
// GENERATED by tools/skins.py --write from the REDmod tweak sources. Do not
// edit by hand; tests/test_data.py fails when this file drifts from the game
// data. Only pure skins are listed (same name, stats, slots, quality and
// packages as the recipe's own look; see tools/skins.py). The first record of
// each family is the look the recipe crafts anyway (never swapped).

module LootAndCrafting
"""


def write_skin_reds(families, craftables, path=None):
    path = path or SKIN_REDS
    bases = sorted(families)
    index = {b: i for i, b in enumerate(bases)}
    crafts = sorted(craftables)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(HEADER)
        f.write("\n// Weapon recipe records with more than one look.\n")
        f.write("public func LACSkinCraftables() -> array<TweakDBID> {\n  let a: array<TweakDBID>;\n")
        for c in crafts:
            f.write(f'  ArrayPush(a, t"{c}");\n')
        f.write("  return a;\n}\n")
        f.write("\n// The family (index into the look lists below) of each recipe above.\n")
        f.write("public func LACSkinCraftableFamily() -> array<Int32> {\n  let a: array<Int32>;\n")
        for c in crafts:
            f.write(f"  ArrayPush(a, {index[craftables[c]]});\n")
        f.write("  return a;\n}\n")
        f.write("\n// The looks, flattened: the family of each entry and its vanilla record\n"
                "// (per family the recipe's own look first, then by look name).\n")
        f.write("public func LACSkinFamilyOf() -> array<Int32> {\n  let a: array<Int32>;\n")
        for b in bases:
            for _rec, _look in families[b]:
                f.write(f"  ArrayPush(a, {index[b]});\n")
        f.write("  return a;\n}\n")
        f.write("\npublic func LACSkinRecords() -> array<TweakDBID> {\n  let a: array<TweakDBID>;\n")
        for b in bases:
            for rec, _look in families[b]:
                f.write(f'  ArrayPush(a, t"{rec}");\n')
        f.write("  return a;\n}\n")


def skins_from_script(path=None):
    """(families as {family index: [record]}, craftables as {record: family index}) read back from the .reds."""
    with open(path or SKIN_REDS, encoding="utf-8") as f:
        text = f.read()

    def body(fn):
        start = text.index(f"func {fn}(")
        return text[start:text.index("\n}\n", start)]

    def ids(fn):
        return re.findall(r'ArrayPush\(a, t"([^"]+)"\);', body(fn))

    def ints(fn):
        return [int(x) for x in re.findall(r"ArrayPush\(a, (-?\d+)\);", body(fn))]

    fam = collections.defaultdict(list)
    for i, rec in zip(ints("LACSkinFamilyOf"), ids("LACSkinRecords")):
        fam[i].append(rec)
    crafts = dict(zip(ids("LACSkinCraftables"), ints("LACSkinCraftableFamily")))
    return dict(fam), crafts


def main(argv=None):
    import recipe_review as RR  # noqa: E402  (same folder)

    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--game", default=os.environ.get("CP2077_GAME_DIR"))
    ap.add_argument("--write", action="store_true", help="regenerate r6/scripts/LootAndCrafting/SkinTargets.reds")
    ap.add_argument("--report", action="store_true", help="print every rejected candidate with its reasons")
    args = ap.parse_args(argv)
    if not args.game:
        sys.exit("--game or CP2077_GAME_DIR required")
    db, nq = RR.load_db(args.game)
    families, craftables, report = skin_families(db, nq)
    if args.report:
        for base, cand, reasons in report:
            print(f"excluded {cand.split('.', 1)[1]} (look of {base.split('.', 1)[1]}): {'; '.join(reasons)}")
        for base in sorted(families):
            print(f"{base.split('.', 1)[1]}: " + ", ".join(lk for _r, lk in families[base]))
    if args.write:
        write_skin_reds(families, craftables)
    total = sum(len(v) for v in families.values())
    print(f"{len(families)} weapons with more than one look, {total} looks ({total - len(families)} extra), "
          f"{len(craftables)} recipes")


if __name__ == "__main__":
    main()
