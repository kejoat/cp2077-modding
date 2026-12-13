# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Findings for RECIPES.md: game data checks and loot-and-crafting checks over the recipe table that
recipe_review.py builds. Called by ``recipe_review.py --findings <file>``; writes plain text."""

from __future__ import annotations

import collections
import re

import recipe_review as RR

TIERS = ["Common", "Uncommon", "Rare", "Epic", "Legendary"]


def base_key(target):
    """A name-based guess of 'the same base item' (only to flag family collisions for a human look)."""
    s = target.split(".", 1)[-1]
    s = s.replace("Proficiency_", "")
    s = re.sub(r"^Craftable_(Common|Uncommon|Rare|Epic|Legendary)_", "Craftable_", s)
    s = re.sub(r"^(Common|Uncommon|Rare|Epic|Legendary)_", "", s)
    s = re.sub(r"_(Common|Uncommon|Rare|Epic|Legendary)$", "", s)
    s = re.sub(r"Lvl\d(PlusPlus)?Program$", "Program", s)
    s = re.sub(r"(Common|Uncommon|Rare|Epic|Legendary)(Plus)*$", "", s)
    s = re.sub(r"_\d+$", "", s)
    return s


def write(d, rows, by_target, table, f):
    w = lambda *a: print(*a, file=f)  # noqa: E731
    byt = {r["target"]: r for r in table}
    rowmap = {r["target"]: r for r in rows}
    obtainable = {t for t, r in byt.items() if r.get("obtainable") == "new-game"}

    # ---------------------------------------------------------------------------------------------------
    w("== counts per category x obtainability")
    c = collections.Counter((r.get("category", ""), r.get("obtainable", "")) for r in table)
    obs = ["new-game", "quest-only", "old-save", "debug-only", "none", "unknown"]
    w("category".ljust(16), *[o.ljust(11) for o in obs])
    for cat in sorted({r.get("category", "") for r in table}):
        w(cat.ljust(16), *[str(c[(cat, o)]).ljust(11) for o in obs])
    w("recipe items:", sum(len(v) for v in by_target.values()), "targets:", len(table))
    w("new-game obtainable by rank:", collections.Counter(byt[t]["rank"] for t in obtainable))

    # ---------------------------------------------------------------------------------------------------
    w("\n== unknown source kinds (to classify)")
    for r in rows:
        for rec, srcs in (r.get("rec_sources") or {}).items():
            for s in srcs:
                if s.context == "unknown":
                    w(" ", r["target"], rec, s)

    # ---------------------------------------------------------------------------------------------------
    w("\n== duplicate recipe items (several recipe items teach the same target)")
    for t, recs in sorted(by_target.items()):
        if len(recs) > 1:
            info = []
            for rec in sorted(recs):
                srcs = rowmap[t]["rec_sources"].get(rec, []) if t in rowmap and not rowmap[t]["missing"] else []
                ctx = sorted({s.context for s in srcs}) or ["no source"]
                info.append(f"{rec.split('.', 1)[1]}[{','.join(ctx)}]")
            w(f"  {t} ({byt.get(t, {}).get('obtainable', '?')}): " + " ".join(info))

    # ---------------------------------------------------------------------------------------------------
    w("\n== same item + same tier under different target records (filterable, obtainable or not)")
    groups = collections.defaultdict(list)
    for t, r in byt.items():
        if r.get("family_key"):
            groups[(r["family_key"], r["rank"])].append(t)
    for (fk, rank), ts in sorted(groups.items()):
        if len(ts) > 1:
            pk = {d.package(t) for t in ts}
            own = {t: sorted(d.own_fields(t)) for t in ts}
            w(f"  {rank} {byt[ts[0]]['name']!r} [{fk}]: " +
              ", ".join(f"{t.split('.', 1)[1]}({byt[t]['obtainable']}, own={len(own[t])})" for t in sorted(ts)) +
              f"  packages={len(pk)}")

    # ---------------------------------------------------------------------------------------------------
    w("\n== recipe item vs target: name / quality mismatches")
    for t, recs in sorted(by_target.items()):
        if t not in d.db.raw:
            w(f"  missing target {t} <- {recs}")
            continue
        if byt[t].get("obtainable") not in ("new-game", "quest-only"):
            continue
        for rec in recs:
            rr = d.r(rec)
            notes = []
            rn, tn = d.text(rr.get("displayName") or ""), d.name_text(t)
            if rr.get("displayName") and rr.get("displayName") != d.r(t).get("displayName") and \
                    (rn != tn or not d.loc) and not rn.startswith("Crafting Spec:"):
                notes.append(f"name {rn!r} vs item {tn!r}")
            rq, tq = d.quality(rec), d.quality(t)
            if rq and tq and rq != tq and tq != "Random":
                notes.append(f"quality recipe {rq} vs item {tq}")
            m = re.match(r"^(Common|Uncommon|Rare|Epic|Legendary)", rec.split(".", 1)[1].replace("Recipe_", ""))
            if m and tq not in ("Random", "") and not tq.startswith(m.group(1)):
                notes.append(f"recipe id says {m.group(1)}, item is {tq}")
            m = re.search(r"(?:^|_)(Common|Uncommon|Rare|Epic|Legendary)(?:_|$)", t.split(".", 1)[1])
            if m and tq not in ("Random", "") and not tq.startswith(m.group(1)):
                notes.append(f"item id says {m.group(1)}, item is {tq}")
            if notes:
                w(f"  {rec} -> {t} [{byt[t].get('obtainable')}]: " + "; ".join(notes))

    # ---------------------------------------------------------------------------------------------------
    w("\n== ingredient problems")
    for t in sorted(byt):
        if t not in d.db.raw:
            continue
        ing = d.ingredients(t)
        ob = byt[t].get("obtainable")
        if ing is None:
            if ob in ("new-game", "quest-only") and d.quality(t) != "Random":
                w(f"  {t} [{ob}]: no CraftingData (crafts for free)")
            continue
        if not ing:
            w(f"  {t} [{ob}]: empty craftingRecipe")
        for i, a in ing:
            if i not in d.db.raw:
                w(f"  {t} [{ob}]: ingredient {i!r} does not exist")
            elif a <= 0:
                w(f"  {t} [{ob}]: ingredient {i} amount {a}")
            elif i == t:
                w(f"  {t} [{ob}]: ingredient is the item itself")
            elif d.r(i).get("deprecated") is True:
                w(f"  {t} [{ob}]: ingredient {i} is deprecated")

    # ---------------------------------------------------------------------------------------------------
    w("\n== obtainable targets that vanilla hides (save-migration lists)")
    for t in sorted(obtainable):
        if byt[t].get("hidden_by_vanilla"):
            w(f"  {t}: {byt[t]['hidden_by_vanilla']}")

    # ---------------------------------------------------------------------------------------------------
    w("\n== iconic recipe targets (category iconic weapon)")
    for t in sorted(byt):
        r = byt[t]
        if r.get("category") == "iconic weapon" and r.get("obtainable") in ("new-game", "quest-only", "old-save"):
            w(f"  {t} {r['name']!r} q={r['quality']} [{r['obtainable']}] {r['sources'][:150]}")

    # ---------------------------------------------------------------------------------------------------
    w("\n== tier coverage per family (obtainable recipes; weapons, mods, quickhacks)")
    fam = collections.defaultdict(dict)
    for t, r in byt.items():
        if r.get("category") in ("weapon", "weapon mod", "quickhack", "attachment", "iconic weapon") and \
                r.get("obtainable") in ("new-game", "quest-only"):
            fam[(r["category"], r["name"], r["item_type"], bool(r.get("iconic")))].setdefault(r["rank"], []).append(t)
    for (cat, name, it, ic), ranks in sorted(fam.items()):
        tiers = sorted(ranks)
        if cat in ("weapon", "weapon mod", "quickhack") and len(tiers) < 5:
            w(f"  {cat} {name!r} {it}{' iconic' if ic else ''}: " +
              ", ".join(f"{k}={','.join(x.split('.', 1)[1] for x in v)}" for k, v in sorted(ranks.items())))

    # ---------------------------------------------------------------------------------------------------
    w("\n== component chains")
    for prefix in ("", "QuickHack"):
        for n in ("1", "2"):
            chain = []
            for q in ["Common"] + TIERS[1:]:
                rec = f"Items.{prefix}{q}Material{n}"
                if rec not in d.db.raw:
                    chain.append(f"{q}: -")
                    continue
                ing = d.ingredients(rec)
                ob = byt.get(rec, {}).get("obtainable", "no recipe")
                chain.append(f"{q}: {ob} {'' if ing is None else [(i.split('.', 1)[1], a) for i, a in ing]}")
            w(f"  {prefix or 'Crafting'} Material{n}: " + " | ".join(chain))

    # ---------------------------------------------------------------------------------------------------
    w("\n== loot-and-crafting: families with more than one base item (possible false hides)")
    fams = collections.defaultdict(list)
    for t, r in byt.items():
        if r.get("family_key"):
            fams[r["family_key"]].append(t)
    for fk, ts in sorted(fams.items()):
        bases = {base_key(t) for t in ts}
        if len(bases) > 1:
            w(f"  {byt[ts[0]]['name']!r} [{fk}]: " +
              ", ".join(f"{t.split('.', 1)[1]}({byt[t]['rank']},{byt[t]['obtainable']})" for t in sorted(ts)))

    w("\n== loot-and-crafting: twin groups (merged copies) whose members are not empty copies")
    for (fk, rank), ts in sorted(groups.items()):
        pk = collections.defaultdict(list)
        for t in ts:
            pk[d.package(t)].append(t)
        for p, members in pk.items():
            if len(members) > 1:
                nonempty = [m for m in members if d.own_fields(m) - {"CraftingData"}]
                bases = {d.db.base_of(m) for m in members}
                w(f"  twins {rank} {[m.split('.', 1)[1] for m in members]} package={p} "
                  f"non-empty={[m.split('.', 1)[1] for m in nonempty]}")

    w("\n== loot-and-crafting: component targets not exempt")
    for t, r in byt.items():
        if r.get("category") == "component" and r.get("lac_filtered"):
            w(f"  {t}")

    # ---------------------------------------------------------------------------------------------------
    learnable = RR.learnable_targets(d, table)
    learn_set = set(learnable)
    listed = RR.targets_from_script()
    w("\n== learn-by-scrap: RecipeTargets.reds vs generated list")
    w(f"  generated {len(learnable)}, in RecipeTargets.reds {len(listed)}, "
      f"missing {sorted(set(learnable) - set(listed))[:20]}, extra {sorted(set(listed) - learn_set)[:20]}")
    w("  by category:", dict(collections.Counter(byt[t]["category"] for t in learnable)))

    w("\n== learn-by-scrap 0.2.3 rule (own record with crafting data and fixed quality) taught these "
      "not-new-game recipes")
    bad = collections.defaultdict(list)
    for name in sorted(d.db.raw):
        if not name.startswith("Items.") or d.root_type(name) == "ItemRecipe" or not RR.disassemblable(d, name):
            continue
        tags = d.tags(name)
        if any(x in tags for x in RR.LEARN_GUARD_TAGS) or d.item_type(name) in RR.RECIPE_EXEMPT_TYPES:
            continue
        if (d.r(name).get("itemCategory") or "") == "ItemCategory.Cyberware":
            continue
        if d.ingredients(name) and d.qvalue(name) >= 0:
            ob = byt.get(name, {}).get("obtainable", "no recipe entry")
            if ob != "new-game":
                bad[(byt.get(name, {}).get("category", "?"), ob)].append(name.split(".", 1)[1])
    for k, v in sorted(bad.items()):
        w(f"  {k}: {len(v)}: {' '.join(v[:60])}{' ...' if len(v) > 60 else ''}")

    w("\n== learn-by-scrap: ambiguous weapon keys in the list (same name+type+rank)")
    keys = collections.defaultdict(list)
    for t in learnable:
        if d.item_type(t).startswith("Wea_"):
            keys[(d.r(t).get("displayName"), d.item_type(t), d.qvalue(t))].append(t)
    for k, v in keys.items():
        if len(v) > 1:
            w(f"  {k}: {v}")

    w("\n== learn-by-scrap: disassemblable weapon records -> recipe per tier")
    miss = collections.Counter()
    total = 0
    nomatch = collections.Counter()
    for name in sorted(d.db.raw):
        if not name.startswith("Items.") or RR.lac_learn_source(d, name, learn_set) != "family":
            continue
        if not RR.disassemblable(d, name):
            continue
        total += 1
        found = 0
        for tier in range(5):
            if RR.lac_learn_target(d, name, tier, learnable) is None:
                miss[tier] += 1
            else:
                found += 1
        if not found:
            nomatch[(d.name_text(name), d.item_type(name))] += 1
    w(f"  family-path weapon records: {total}; no recipe per tier: {dict(miss)}")
    w("  no recipe at any tier:", ", ".join(f"{n or '(no name)'} {t} x{c}" for (n, t), c in
                                            sorted(nomatch.items(), key=lambda x: -x[1])))

    # ---------------------------------------------------------------------------------------------------
    gaps = RR.scrap_gaps(d, learnable)
    w("\n== 0.2.5 P3: tier gaps that \"Fill tier gaps by scrapping\" teaches")
    for g in gaps:
        w(f"  {g['target']} {g['category']} {RR.tier_label(g['rank'])} {g['kind']}: "
          f"{[(i.split('.', 1)[1], a) for i, a in g['ingredients']]} ({g['rule']})")

    plan = RR.vendor_recipe_plan(d, rows, table, learnable)
    w("\n== 0.2.5 P4: \"Recipes only by scrapping\": vendor recipe items")
    w("  by action and category:", dict(collections.Counter((p["action"], p["category"]) for p in plan)))
    w("  learnable but the scrap source is not obtainable:",
      [p["recipe"] for p in plan if p["learnable"] and not p["scrap_ok"]])
    for p in plan:
        if p["action"] == "keep":
            w(f"  keep {p['recipe']} -> {p['target']} {p['category']} {p['rank']}"
              f"{' (only source)' if p['unobtainable'] else ''}")
