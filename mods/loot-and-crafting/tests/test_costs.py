# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests of the cost sliders (0.5.0, issue #162): reference calculation, script mirror, wiring, game data.

The game data part needs CP2077_GAME_DIR (like test_data.py). Run from the repository root:
    python -I -m unittest discover -s mods/loot-and-crafting/tests
"""

from __future__ import annotations

import os
import re
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import cost_ref as C  # noqa: E402
import logic_ref as R  # noqa: E402
import test_data as TD  # noqa: E402

SCRIPTS = TD.SCRIPTS
GAME = os.environ.get("CP2077_GAME_DIR")


def read_script(name: str) -> str:
    with open(os.path.join(SCRIPTS, name), encoding="utf-8") as f:
        return f.read()


def code(name: str) -> str:
    return "\n".join(line for line in read_script(name).splitlines() if not line.lstrip().startswith("//")) + "\n"


def func(text: str, name: str) -> str:
    body = text[text.index(f"func {name}("):]
    return body[:body.index("\n}\n")]


class ReferenceCosts(unittest.TestCase):
    """An average piece: price class 1.0, upgradeCostMult 1.0, not core cyberware."""

    def steps(self, s):
        return [C.cyberware_step(v, 1.0, 1.0, s) for v in range(1, 11)]

    def assertSteps(self, s, want):
        got = self.steps(s)
        self.assertEqual([c for c, _ in got], [c for c, _ in want])
        for (_, eddies), (_, expected) in zip(got, want):  # an exact half may round either way in 32-bit floats
            self.assertAlmostEqual(eddies, expected, delta=1)

    def test_game_prices(self):
        got = [round(C.cyberware_price(v, 1.0, C.NEUTRAL)) for v in (0, 2, 4, 6, 8)]
        self.assertEqual(got, [2800, 5400, 10530, 20520, 39892])
        self.assertEqual(round(C.cyberware_price(10, 1.0, C.NEUTRAL)), 63828)

    def test_neutral_is_exactly_0_4_17(self):
        for mult in (0.5, 1.0, 1.5, 2.5, 3.5):
            for core in (False, True):
                for v in range(1, 11):
                    self.assertEqual(C.cyberware_step(v, mult, 1.0, C.NEUTRAL, core), (C.vanilla_step_cost(v, mult, core), 0))
        for tier, comp in ((0, 10), (1, 20), (2, 30), (3, 40), (4, 50), (5, 100)):
            self.assertEqual(C.quickhack_craft(tier, comp, C.NEUTRAL), (comp, R.fee(100, 250, tier, 100)))
        for tier in range(5):  # the game's own price: recipe factor x tier factor, no base price
            self.assertAlmostEqual(C.part_recipe_price(100, tier, tier, 0.7, C.NEUTRAL), 0.7 * C.TIER[tier])

    def test_defaults(self):
        self.assertEqual([round(C.cyberware_price(v, 1.0, C.DEFAULT)) for v in (0, 2, 4, 6, 8)],
                         [8400, 16200, 31590, 61560, 119677])
        self.assertSteps(C.DEFAULT,
                         [(60, 1260), (45, 2640), (60, 2430), (45, 5265), (60, 4739), (45, 10247), (60, 9234), (30, 19825),
                          (40, 17952), (100, 17952)])
        self.assertEqual([C.quickhack_craft(t, 10, C.DEFAULT)[1] for t in range(6)], [200, 500, 1250, 3126, 7812, 19532])
        for t, want in enumerate((980, 1890, 3686, 7182, 13962)):
            self.assertAlmostEqual(C.part_recipe_price(100, t, t, 0.7, C.DEFAULT), want, delta=1)

    def test_strict(self):
        self.assertEqual([round(C.cyberware_price(v, 1.0, C.STRICT)) for v in (0, 2, 4, 6, 8)],
                         [14000, 27000, 52650, 102600, 199462])
        self.assertSteps(C.STRICT,
                         [(100, 2100), (75, 4400), (100, 4050), (75, 8775), (100, 7898), (75, 17078), (100, 15390),
                          (30, 33041), (40, 29919), (100, 29919)])
        self.assertEqual(C.quickhack_craft(2, 30, C.STRICT), (60, 3125))
        self.assertEqual(C.quickhack_craft(5, 100, C.STRICT), (100, 48830))
        # the issue's numbers for a weapon mod recipe at x5
        for t, want in enumerate((2450, 4725, 9214, 17955, 34906)):
            self.assertAlmostEqual(C.part_recipe_price(100, t, t, 0.7, C.STRICT), want, delta=1)

    def test_recipe_base_ignores_the_recipes_own_quality(self):
        # the game's mod recipes have no quality (Tier 1); the price still follows the part
        for t in range(5):
            for recipe_tier in range(5):
                self.assertAlmostEqual(C.part_recipe_price(100, t, recipe_tier, 0.7, dict(C.DEFAULT, modRecipePrice=1.0)),
                                       0.7 * 100 * C.TIER[t])
        # an unknown tier counts as the recipe's own
        self.assertAlmostEqual(C.part_recipe_base(60, -1, 0, 0.7), 60)

    def test_rounding_and_limits(self):
        self.assertEqual(C.scale_count(7, 2.5), 18)
        self.assertEqual(C.scale_count(0, 5.0), 0)
        self.assertEqual(C.scale_count(1, 0.1), 1)
        self.assertEqual(C.upgrade_fee(80028, 59839, 50), 0)  # an iconic that gets cheaper: never a refund
        self.assertEqual(C.upgrade_fee(0, 0, 100), 0)

    def test_level_of_the_tier(self):
        # issue #168, owner's table: 1, 1+, 2, 2+, 3, 3+, 4, 4+, 5, 5+, 5++ (full tiers: test_tier_levels_match_the_shop)
        levels = [C.cyberware_tier_level(v) for v in range(11)]
        self.assertEqual(levels, [0, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50])
        self.assertEqual(levels, sorted(levels))  # a skipped step never asks for less than the steps before it
        rich = (10 ** 6, 10 ** 9)
        for v in range(1, 11):
            for level in range(1, 61):
                want = level >= C.cyberware_tier_level(v)
                self.assertEqual(C.can_upgrade(v, level, *rich, C.DEFAULT), want, (v, level))
                self.assertTrue(C.can_upgrade(v, level, *rich, C.DEFAULT, gate=False))
        self.assertFalse(C.can_upgrade(2, 60, 0, 10 ** 9, C.DEFAULT))
        self.assertFalse(C.can_upgrade(2, 60, 10 ** 6, 0, C.DEFAULT))

    def test_no_profit(self):
        """Buying, upgrading or buying back never earns money, at any setting."""
        for sell_pct in (1.0, 2.0):  # sell slider up to 200 %
            for discount in (0.0, 0.15):
                for v in range(0, 11):
                    for rip in (1.0, 3.0, 10.0):
                        s = dict(C.DEFAULT, ripperdocPrice=rip)
                        sell = C.cyberware_price(v, 1.0, C.NEUTRAL) * 0.2 * sell_pct
                        self.assertLess(sell, C.cyberware_price(v, 1.0, s) * (1 - discount))
        # with the fee of the defaults even an upgrade whose components are free never pays, sell scaling at 100 %
        for v in range(1, 11):
            gain = (C.cyberware_price(v, 1.0, C.NEUTRAL) - C.cyberware_price(v - 1, 1.0, C.NEUTRAL)) * 0.2
            self.assertLess(gain, C.cyberware_step(v, 1.0, 1.0, C.DEFAULT)[1] * 0.85, v)


class ScriptMirror(unittest.TestCase):
    def test_logic_matches_reference(self):
        src = code("CostLogic.reds")
        self.assertIn("if count <= 0 || mult == 1.0 {", src)
        self.assertIn("return Max(1, FloorF(Cast<Float>(count) * mult + 0.5));", src)
        self.assertIn("return tierReached >= 4 ? multTier5 : mult;", src)
        self.assertIn("return tier >= 5 ? multPlusPlus : mult;", src)
        self.assertIn("if sharePct <= 0 || nextPrice <= currentPrice {", src)
        self.assertIn("return FloorF((nextPrice - currentPrice) * Cast<Float>(sharePct) / 100.0 + 0.5);", src)
        self.assertIn("let base: Float = hasAdditive ? additive : 1.0;", src)
        self.assertIn("return MaxF(0.0, base * multiplier * (1.0 + additiveMultiplier));", src)
        self.assertIn("return partFactor * ratio * LACRecipePriceShare() / recipeMultiplier;", src)
        self.assertIn("LACRecipePriceShare() -> Float = 0.7", src)
        tiers = [float(x) for x in re.findall(r"return ([0-9.]+);", func(src, "LACPriceTierFactor"))]
        self.assertEqual(tiers, C.TIER)

    def test_settings_defaults(self):
        settings = read_script("Settings.reds")
        for field, want in C.DEFAULT.items():
            m = re.search(rf"public let {field}: (Float|Int32) = ([0-9.]+);", settings)
            self.assertIsNotNone(m, field)
            self.assertEqual(float(m.group(2)), want, field)

    def test_sliders_reach_neutral_and_strict(self):
        settings = read_script("Settings.reds")
        for field in C.DEFAULT:
            end = settings.index(f"public let {field}:")
            block = settings[settings.rindex("\n\n", 0, end):end]
            lo, hi, step = (float(re.search(rf'ModSettings\.{k}", "([0-9.]+)"', block).group(1)) for k in ("min", "max", "step"))
            self.assertEqual(lo, C.NEUTRAL[field], field)
            for setup in (C.DEFAULT, C.STRICT):
                self.assertTrue(lo <= setup[field] <= hi, field)
                self.assertEqual((setup[field] - lo) % step, 0, field)

    def test_yaml_defaults(self):
        y = TD.load_yaml_files()["buy_prices.yaml"]
        for rec, field in (("BuyCyberware", "ripperdocPrice"), ("BuyQuickhackRecipe", "quickhackRecipePrice"),
                           ("BuyPartRecipe", "modRecipePrice")):
            self.assertEqual(y["LootAndCrafting." + rec], {"$type": "ConstantStatModifier", "statType": "BaseStats.Price",
                                                           "modifierType": "Multiplier", "value": C.DEFAULT[field]})
        self.assertEqual(y["LootAndCrafting.BuyPartBases"], {"$type": "StatModifierGroup"})


class Wiring(unittest.TestCase):
    def test_upgrade_fee_is_set_checked_and_taken_once(self):
        src = code("CyberwareCosts.reds")
        self.assertEqual(src.count("costData.moneyRequired = fee;"), 1)
        self.assertIn("return can && LACMoneyOf(owner) >= fee;", func(src, "CanUpgradeCyberware"))
        pay = func(src, "HandleBuyShardPopupClosed")
        self.assertEqual(pay.count("wrappedMethod("), 1)
        self.assertEqual(src.count("RemoveItemByTDBID("), 1)
        # the amount the popup showed, only after a confirmed popup, after vanilla took the components
        self.assertLess(pay.index("resultData.confirm &&"), pay.index("fee = resultData.costData.moneyRequired;"))
        self.assertLess(pay.index("resultData.confirm = false;"), pay.index("wrappedMethod("))
        self.assertLess(pay.index("wrappedMethod("), pay.index("RemoveItemByTDBID("))

    def test_level_gate_is_one_answer(self):
        src = code("CyberwareCosts.reds")
        can = func(src, "CanUpgradeCyberware")
        # the quality asked for (skipped steps too); the cost is still written afterwards
        gate = can.index("LACCyberwareLevelMissing(owner, RPGManager.ConvertQualityToCombinedValue(upgradeItemQuality), s) > 0")
        self.assertLess(can.index("if !isEquipped || (!can && !updateOutputOnFailure) {"), gate)
        self.assertLess(gate, can.index("costData.moneyRequired = fee;"))
        # payment refuses before vanilla takes the components
        pay = func(src, "HandleBuyShardPopupClosed")
        self.assertLess(pay.index("LACCyberwareLevelMissing("), pay.index("wrappedMethod("))
        self.assertIn("UIMenuNotificationType.PlayerReqLevelToLow", pay)
        tip = func(src, "UpdateData")
        self.assertIn("LACCyberwareLevelMissing(player, RPGManager.ConvertQualityToCombinedValue(data.upgradeQuality), s)", tip)
        # only the title text changes, after the game wrote its own; layout, font and colour of the title stay the game's
        self.assertLess(tip.index("wrappedMethod(data);"),
                        tip.index("inkTextRef.SetText(this.m_rarityLabel, LACLevelText(level));"))
        self.assertEqual(tip.count("m_rarityLabel"), 1)
        for call in ("SetTranslation", "SetHAlign", "SetFontSize", "SetWrapping", "UnbindProperty"):
            self.assertNotIn(call, src)
        # 0.6.0: a language without its own text keeps the game's "Level requirement:" instead of our English
        texts = code("Texts.reds")
        text = func(texts, "LACLevelText")
        self.assertIn('Equals(language.GetValue(), n"en-us")', func(texts, "LACEnglishTexts"))
        self.assertIn('if Equals(text, english) && !LACEnglishTexts() {', text)
        self.assertIn('return GetLocalizedText("LocKey#34993") + " " + IntToString(level);', text)
        self.assertIn("return 5 * Max(0, Min(10, qualityValue));", func(code("CostLogic.reds"), "LACCyberwareTierLevel"))
        self.assertIn("public let cyberwareLevelGate: Bool = true;", read_script("Settings.reds"))
        self.assertIn("!s.cyberwareLevelGate", func(src, "LACCyberwareLevelMissing"))
        self.assertIn("gamedataStatType.Level)", func(code("VendorStock.reds"), "LACPlayerLevel"))

    def test_stale_outputs_are_not_used(self):
        body = func(code("CyberwareCosts.reds"), "CanUpgradeCyberware")
        self.assertLess(body.index("if !isEquipped || (!can && !updateOutputOnFailure) {"), body.index("LACCyberwareUpgradeFee("))

    def test_quickhack_costs_pass_the_shared_function(self):
        prog = code("Progression.reds")
        body = func(prog, "LACProgressionCost")
        # before the suppress check: CraftItem removes exactly the scaled list
        self.assertLess(body.index("LACQuickhackComponentCost(itemRecord, out, s);"), body.index("if this.m_lacSuppressExtras {"))
        self.assertIn("fee = LACCraftFeeFor(t, fee, s);", func(prog, "LACCraftExtras"))
        self.assertIn("gamedataItemType.Gen_CraftingMaterial", func(code("QuickhackCosts.reds"), "LACQuickhackComponentCost"))

    def test_prices_touch_buying_only_and_no_free_item(self):
        src = code("BuyPrices.reds")
        self.assertNotIn("sellPrice", src)
        self.assertNotIn("SellPrice", src)
        self.assertIn("if ArraySize(ids) == 0 || ArrayContains(ids, modifier) {", func(src, "LACAppendBuyModifier"))
        self.assertIn("LACApplyPrices(s) + LACApplyBuyPrices(s)", read_script("System.reds"))

    def test_rules_by_crafted_item(self):
        src = code("BuyPrices.reds")
        self.assertIn('TweakDBInterface.GetRecords(n"ItemRecipe")', src)
        self.assertIn("LACIsQuickhackRecord(crafted)", src)
        self.assertNotRegex(src, r't"Items\.')

    def test_freeze_rules(self):
        for name in ("CostLogic.reds", "CyberwareCosts.reds", "QuickhackCosts.reds", "BuyPrices.reds"):
            text = re.sub(r'"[^"]*"', "", code(name))
            self.assertNotIn("continue", text, name)
            self.assertNotIn("AcceptChanges", text, name)


ITEM_BUY = ["Price.BasePrice", "Price.BuyMultiplier", "Price.ItemQualityMultiplier", "Price.BuyPrice_StreetCred_Discount"]
RECIPE_BUY = ["Price.Recipe", "Price.ItemQualityMultiplier", "Price.BuyPrice_StreetCred_Discount"]
PART_TYPES = re.compile(r"ItemType\.Prt_(\w*Mod|\w*Muzzle|\w*Scope)$")


@unittest.skipUnless(GAME and os.path.isdir(os.path.join(GAME or "", "tools", "redmod", "tweaks")),
                     "CP2077_GAME_DIR not set")
class GamePrices(unittest.TestCase):
    """The rules of BuyPrices.reds on the game's records and the mod's own recipes."""

    @classmethod
    def setUpClass(cls):
        import tweak_parser
        cls.db = tweak_parser.TweakDB.load(os.path.join(GAME, "tools", "redmod", "tweaks"))
        cls.own = {}
        for data in TD.load_yaml_files().values():
            cls.own.update({k: v for k, v in data.items() if "craftingResult" in v})
            cls.own.update({k: v for k, v in data.items() if v.get("$type") == "CraftingResult"})

    def buy(self, name):
        """buyPrice with the defaults of the schema types, which the source reader leaves out."""
        chain = []
        while name in self.db.raw:
            chain.append(name)
            name = self.db.raw[name][0]
        out = list(RECIPE_BUY if (name or "").endswith("ItemRecipe") else ITEM_BUY)
        for rec in reversed(chain):
            for field, op, value in self.db.raw[rec][1]:
                if field == "buyPrice":
                    out = list(value) if op == "=" else out + list(value) if op == "+=" else [v for v in out if v not in value]
        return out

    def factor(self, name):
        add, mul, has = 0.0, 1.0, False
        for m in self.buy(name):
            rec = self.db.resolve(m) if isinstance(m, str) else m
            if "refStat" in rec:
                continue
            if rec["modifierType"] == "Additive":
                add, has = add + rec["value"], True
            else:
                mul *= rec["value"]
        return has, C.price_total(has, add, mul, 0.0)

    def tier(self, quality):
        rec = self.db.resolve(quality or "Quality.Common")
        return R.tier_from_record_value(rec["value"])

    def recipes(self):
        """(recipe, price source record, recipe quality, crafted item)"""
        for name in self.db.raw:
            r = self.db.resolve(name)
            cr = r.get("craftingResult")
            if cr:
                item = (cr if isinstance(cr, dict) else self.db.resolve(cr)).get("item")
                yield name, name, r.get("quality"), item
        for name, rec in self.own.items():
            if "craftingResult" in rec:
                yield name, rec["$base"], rec.get("quality") or self.db.resolve(rec["$base"]).get("quality"), \
                    self.own[rec["craftingResult"]]["item"]

    def test_every_part_recipe_costs_its_share_of_the_part(self):
        n = 0
        for name, src, quality, item in self.recipes():
            if not item or not PART_TYPES.search(str(self.db.resolve(item).get("itemType"))):
                continue
            has, own = self.factor(src)
            self.assertFalse(has, f"{name}: has a base price of its own")
            part_tier, recipe_tier = self.tier(self.db.resolve(item).get("quality")), self.tier(quality)
            if part_tier < 0 or recipe_tier < 0:
                continue
            _, part = self.factor(item)
            self.assertGreater(part, 0, item)
            got = C.part_recipe_price(part, part_tier, recipe_tier, own, dict(C.DEFAULT, modRecipePrice=1.0))
            self.assertAlmostEqual(got, 0.7 * part * C.TIER[part_tier], places=3, msg=name)
            n += 1
        self.assertGreater(n, 180)

    def test_every_quickhack_recipe_above_tier_1_has_a_price(self):
        prices = {}
        for name, src, quality, item in self.recipes():
            if item and self.db.resolve(item).get("itemType") == "ItemType.Prt_Program":
                prices.setdefault(self.factor(src)[1], []).append(name)
        self.assertEqual(set(prices), {1.0, 600.0, 1200.0, 1500.0, 5000.0, 10000.0})  # 1.0: Tier 1, no price modifier

    def test_free_cyberware_exists_and_stays_free(self):
        free = [n for n in self.db.raw if self.db.resolve(n).get("itemType") == "ItemType.Cyberware" and not self.buy(n)]
        self.assertTrue(free)  # LACAppendBuyModifier leaves an empty list empty
        tutorial = [n for n in self.db.raw if "Price.PostCyberwareTutorialPrice" in map(str, self.buy(n))]
        self.assertGreater(len(tutorial), 50)  # a multiplier from a player stat: 0 stays 0
        self.assertEqual(self.db.resolve("Price.PostCyberwareTutorialPrice")["modifierType"], "Multiplier")

    def test_tier_levels_match_the_shop(self):
        # the first level at which the game's ripperdoc stock has a tier
        for value, name in ((2, "Uncommon"), (4, "Rare"), (6, "Epic"), (8, "Legendary")):
            nested = self.db.resolve(f"LootPrereqs.{name}CWLevelAvailabilityAtVendor")["nestedPrereqs"]
            start = [p["valueToCheck"] for p in nested
                     if p["statType"] == "Level" and p["comparisonType"] == "GreaterOrEqual"]
            self.assertEqual(start, [C.cyberware_tier_level(value)], name)

    def test_upgrade_base_costs(self):
        costs = self.db.resolve("Items.CyberwareBaseUpgradeCosts")
        names = ["commonPlus", "uncommon", "uncommonPlus", "rare", "rarePlus", "epic", "epicPlus", "legendary",
                 "legendaryPlus", "legendaryPlusPlus"]
        for v, name in enumerate(names, 1):
            self.assertEqual(costs[name], C.vanilla_step_cost(v, 1.0), name)
            if name.endswith("Plus"):
                self.assertEqual(costs[name + "_CoreCW"], C.vanilla_step_cost(v, 1.0, True), name)


if __name__ == "__main__":
    unittest.main()
