# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the pure logic of Netwatch Bypass (reference: nwb_ref.py).

Run from the repository root:
    python -I -m unittest discover -s mods/netwatch-bypass/tests
"""

from __future__ import annotations

import math
import os
import random
import re
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import nwb_ref as R  # noqa: E402

SCRIPTS = os.path.join(HERE, "..", "r6", "scripts", "NetwatchBypass")


def read_script(name: str) -> str:
    with open(os.path.join(SCRIPTS, name), encoding="utf-8") as f:
        return f.read()


def switch_table(func_name: str) -> dict[int, float]:
    """Reads `case N: return X;` pairs of one NWBMath function from Math.reds."""
    text = read_script("Math.reds")
    start = text.index(f"public static func {func_name}(")
    end = text.index("default:", start)
    pairs = re.findall(r"case (\d+):\s*return ([0-9.]+);", text[start:end])
    return {int(k): float(v) for k, v in pairs}


class XPScale(unittest.TestCase):
    def test_reds_table_matches_reference(self):
        table = switch_table("XPMultiplier")
        for step, value in enumerate(R.XP_STEPS):
            if step == R.XP_VANILLA_STEP:
                self.assertNotIn(step, table)  # default branch returns 1.0
            else:
                self.assertEqual(table[step], value, step)
        self.assertEqual(len(table), len(R.XP_STEPS) - 1)

    def test_log_scale_shape(self):
        steps = R.XP_STEPS
        self.assertEqual(len(steps), 13)
        self.assertEqual(steps[R.XP_VANILLA_STEP], 1.0)
        self.assertEqual(steps[0], 0.01)
        self.assertEqual(steps[-1], 100.0)
        # strictly increasing, and step i is the reciprocal of step 12 - i
        for a, b in zip(steps, steps[1:]):
            self.assertLess(a, b)
        for i, v in enumerate(steps):
            self.assertAlmostEqual(v * steps[12 - i], 1.0, places=9)
        # log10 positions are symmetric around 0
        logs = [math.log10(v) for v in steps]
        for i in range(13):
            self.assertAlmostEqual(logs[i], -logs[12 - i], places=9)

    def test_enum_matches_steps(self):
        text = read_script("Settings.reds")
        body = text[text.index("enum NWBXPStep {"):]
        body = body[: body.index("}")]
        values = [int(v) for v in re.findall(r"= (\d+),", body)]
        self.assertEqual(values, list(range(13)))
        self.assertIn("X1 = 6", body)

    def test_out_of_range_is_vanilla(self):
        self.assertEqual(R.xp_multiplier(-1), 1.0)
        self.assertEqual(R.xp_multiplier(13), 1.0)

    def test_vanilla_passthrough(self):
        self.assertEqual(R.scale_xp(137, 1.0, 0.3), (137, 0.3))
        self.assertEqual(R.scale_xp(0, 100.0, 0.0), (0, 0.0))
        self.assertEqual(R.scale_xp(-5, 2.0, 0.0), (-5, 0.0))

    def test_small_grants_accumulate(self):
        # 1 XP at 1/100: nothing for 99 grants, then exactly 1 XP.
        rem = 0.0
        total = 0
        for _ in range(100):
            got, rem = R.scale_xp(1, 0.01, rem)
            total += got
        self.assertEqual(total, 1)

    def test_total_is_preserved(self):
        rng = random.Random(16)
        for mult in R.XP_STEPS:
            rem = 0.0
            total = 0
            raw = 0
            for _ in range(500):
                amount = rng.randint(1, 400)
                raw += amount
                got, rem = R.scale_xp(amount, mult, rem)
                self.assertGreaterEqual(got, 0)
                self.assertGreaterEqual(rem, 0.0)
                self.assertLess(rem, 1.0)
                total += got
            # nothing is lost except the final fraction
            self.assertAlmostEqual(total + rem, raw * mult, places=6)

    def test_scale_up(self):
        self.assertEqual(R.scale_xp(500, 100.0, 0.0), (50000, 0.0))
        self.assertEqual(R.scale_xp(3, 0.5, 0.0), (1, 0.5))
        self.assertEqual(R.scale_xp(3, 0.5, 0.5), (2, 0.0))


class DamageScale(unittest.TestCase):
    def test_reds_table_matches_reference(self):
        table = switch_table("DamageMultiplier")
        for step, value in enumerate(R.DAMAGE_STEPS):
            if step == R.DAMAGE_VANILLA_STEP:
                self.assertNotIn(step, table)
            else:
                self.assertEqual(table[step], value, step)

    def test_steps(self):
        self.assertEqual(R.DAMAGE_STEPS, [0.1, 0.25, 0.5, 0.75, 1.0, 1.5, 2.0, 3.0, 5.0, 10.0])
        for a, b in zip(R.DAMAGE_STEPS, R.DAMAGE_STEPS[1:]):
            self.assertLess(a, b)
        self.assertEqual(R.damage_multiplier(R.DAMAGE_VANILLA_STEP), 1.0)

    def test_boss_same_as_normal(self):
        self.assertEqual(R.boss_damage_multiplier(0, 3.0), 3.0)
        for step, value in enumerate(R.DAMAGE_STEPS):
            self.assertEqual(R.boss_damage_multiplier(step + 1, 7.0), value)

    def factor(self, **kw):
        args = dict(
            enabled=True,
            instigator_is_player=False,
            target_is_player=False,
            target_is_npc=False,
            boss_involved=False,
            dealt_step=8,  # 5x
            taken_step=1,  # 0.25x
            dealt_boss_step=0,
            taken_boss_step=0,
        )
        args.update(kw)
        return R.damage_factor(**args)

    def test_disabled_is_vanilla(self):
        self.assertEqual(self.factor(enabled=False, instigator_is_player=True, target_is_npc=True), 1.0)

    def test_dealt_and_taken(self):
        self.assertEqual(self.factor(instigator_is_player=True, target_is_npc=True), 5.0)
        self.assertEqual(self.factor(target_is_player=True), 0.25)

    def test_self_damage_counts_as_taken(self):
        self.assertEqual(self.factor(instigator_is_player=True, target_is_player=True), 0.25)
        # a boss value never applies to self-damage
        self.assertEqual(
            self.factor(instigator_is_player=True, target_is_player=True, boss_involved=True, taken_boss_step=10),
            0.25,
        )

    def test_npc_vs_npc_and_non_npc_targets_untouched(self):
        self.assertEqual(self.factor(target_is_npc=True), 1.0)
        self.assertEqual(self.factor(instigator_is_player=True, target_is_npc=False), 1.0)

    def test_boss_values(self):
        # same as normal
        self.assertEqual(self.factor(instigator_is_player=True, target_is_npc=True, boss_involved=True), 5.0)
        # separate: boss step 1 = 0.1x
        self.assertEqual(
            self.factor(instigator_is_player=True, target_is_npc=True, boss_involved=True, dealt_boss_step=1), 0.1
        )
        self.assertEqual(self.factor(target_is_player=True, boss_involved=True, taken_boss_step=10), 10.0)

    def test_applied_once(self):
        # The factor is a single multiplication; applying the vanilla step is the identity.
        for dealt in range(10):
            f = self.factor(instigator_is_player=True, target_is_npc=True, dealt_step=dealt)
            self.assertEqual(f, R.DAMAGE_STEPS[dealt])


class Points(unittest.TestCase):
    def test_target(self):
        self.assertEqual(R.points_target(False, 10, 5, 50), 0)
        self.assertEqual(R.points_target(True, 0, 1, 50), 0)  # vanilla
        self.assertEqual(R.points_target(True, 3, 1, 1), 3)
        self.assertEqual(R.points_target(True, 0, 2, 30), 29)
        self.assertEqual(R.points_target(True, 0, 0, 30), -29)
        self.assertEqual(R.points_target(True, 5, 3, 1), 5)
        self.assertEqual(R.points_target(True, -4, 2, 0), 0)  # defensive

    def test_grant_then_lower(self):
        # Level 30 save, perk/level raised to 2: +29, then back to 1: -29.
        led = R.Ledger(unspent=4)
        self.assertEqual(led.sync(R.points_target(True, 0, 2, 30)), 29)
        self.assertEqual((led.unspent, led.applied), (33, 29))
        self.assertEqual(led.sync(R.points_target(True, 0, 1, 30)), -29)
        self.assertEqual((led.unspent, led.applied), (4, 0))

    def test_spent_points_are_never_taken(self):
        led = R.Ledger(unspent=0)
        led.sync(20)
        led.spend(18)  # 2 left
        self.assertEqual(led.sync(0), -2)
        self.assertEqual(led.unspent, 0)
        self.assertEqual(led.spent, 18)
        self.assertEqual(led.applied, 18)  # 18 still owed
        # more syncs change nothing while nothing is unspent
        self.assertEqual(led.sync(0), 0)
        # respec returns the spent points; the debt is collected
        led.respec()
        self.assertEqual(led.sync(0), -18)
        self.assertEqual((led.unspent, led.applied), (0, 0))

    def test_idempotent(self):
        led = R.Ledger(unspent=7)
        led.sync(12)
        for _ in range(5):
            self.assertEqual(led.sync(12), 0)
        self.assertEqual(led.applied, 12)

    def test_level_ups(self):
        # 2 perk points per level from level 1 to 60, synced after every level-up.
        led = R.Ledger()
        for level in range(1, 61):
            led.unspent += 0 if level == 1 else 1  # vanilla grant
            led.sync(R.points_target(True, 0, 2, level))
        self.assertEqual(led.applied, 59)
        self.assertEqual(led.unspent, 59 + 59)

    def test_fewer_than_vanilla(self):
        # 0 per level: the vanilla point is taken right after each level-up.
        led = R.Ledger()
        for level in range(2, 11):
            led.unspent += 1
            led.sync(R.points_target(True, 0, 0, level))
        self.assertEqual(led.unspent, 0)
        self.assertEqual(led.applied, -9)

    def test_random_never_negative(self):
        rng = random.Random(1612)
        for _ in range(300):
            led = R.Ledger(unspent=rng.randint(0, 20))
            for _ in range(40):
                op = rng.random()
                if op < 0.4:
                    led.sync(R.points_target(rng.random() < 0.8, rng.randint(0, 30), rng.randint(0, 5), rng.randint(1, 60)))
                elif op < 0.7 and led.unspent:
                    led.spend(rng.randint(1, led.unspent))
                elif op < 0.8:
                    led.respec()
                else:
                    led.unspent += 1
                self.assertGreaterEqual(led.unspent, 0)
                self.assertGreaterEqual(led.spent, 0)
            # after a respec and a sync to 0, the mod's share is fully gone
            led.respec()
            led.sync(0)
            self.assertEqual(led.applied, 0)


class Arcade(unittest.TestCase):
    ROACH = [3354.0, 3019.0, 2529.0, 2110.0, 1780.0, 1433.0, 965.0, 798.0, 565.0, 128.0]
    SHOOTER = [401210.0, 389800.0, 361900.0, 324200.0, 287900.0, 242500.0, 203400.0, 164700.0, 129100.0, 82500.0]

    def test_vanilla_at_100(self):
        for v in self.ROACH + self.SHOOTER:
            self.assertEqual(R.scale_score(v, 100), v)

    def test_order_kept(self):
        for board in (self.ROACH, self.SHOOTER):
            for pct in range(10, 101, 5):
                scaled = [R.scale_score(v, pct) for v in board]
                for a, b in zip(scaled, scaled[1:]):
                    self.assertGreaterEqual(a, b, (pct, scaled))
                self.assertTrue(all(s >= 1.0 for s in scaled))

    def test_percent_values(self):
        self.assertEqual(R.scale_score(3354.0, 50), 1677.0)
        self.assertEqual(R.scale_score(128.0, 10), 13.0)
        self.assertEqual(R.scale_percent(600.0, 25, 0.5), 150.0)
        self.assertEqual(R.scale_percent(2.0, 25, 0.5), 0.5)


class Carry(unittest.TestCase):
    def test_vanilla_is_identity(self):
        for v in (0.0, 200.0, 612.5):
            self.assertEqual(R.carry_total(v, 0, 1.0), v)

    def test_bonus_then_multiplier(self):
        self.assertEqual(R.carry_total(200.0, 100, 1.0), 300.0)
        self.assertEqual(R.carry_total(200.0, 0, 2.0), 400.0)
        self.assertEqual(R.carry_total(200.0, 100, 2.0), 600.0)

    def test_clamps(self):
        self.assertEqual(R.carry_bonus(-50), 0.0)
        self.assertEqual(R.carry_bonus(9999), 5000.0)
        self.assertEqual(R.carry_multiplier(0.2), 1.0)
        self.assertEqual(R.carry_multiplier(50.0), 20.0)


class HealthProtection(unittest.TestCase):
    def survives(self, mode, health, damage, ignores=False):
        cap = R.health_damage_cap(mode, health, ignores)
        applied = damage * R.health_damage_factor(damage, cap)
        # The game raises any damage between 0 and 1 to 1 (StatPoolsManager.ApplyDamage).
        if 0.0 < applied < 1.0:
            applied = 1.0
        return health - applied

    def test_off_never_limits(self):
        self.assertEqual(R.health_damage_cap(0, 100.0, False), -1.0)
        self.assertEqual(R.health_damage_factor(500.0, -1.0), 1.0)

    def test_immortal_keeps_at_least_one_point(self):
        for health in (1.0, 1.5, 2.0, 2.4, 50.0, 1000.0):
            for damage in (0.3, 1.0, 49.0, 5000.0):
                self.assertGreaterEqual(self.survives(1, health, damage), 1.0, (health, damage))

    def test_immortal_survives_four_hits_in_one_frame(self):
        # owner death 2026-12-13: hits of 91.3 and 30.4 at health 10.24 read the same health
        for health in (1.0, 2.4, 5.0, 10.237869, 22.0, 100.0, 1000.0):
            for hits in ((91.26, 30.42), (5000.0,) * 4, (2.0, 3.0, 4.0, 5.0), (0.5,) * 4, (60.0,) * 4):
                left = health
                for damage in hits:
                    applied = R.clamp_hit(1, health, damage)  # every hit read the same health
                    if 0.0 < applied < 1.0:
                        applied = 1.0  # the game raises damage between 0 and 1 to 1
                    left -= applied
                self.assertGreaterEqual(left, 1.0 - 1e-9, (health, hits))

    def test_immortal_quarter_rule(self):
        self.assertAlmostEqual(R.clamp_hit(1, 101.0, 87.4), 25.0)
        self.assertEqual(R.clamp_hit(1, 1000.0, 87.4), 87.4)
        self.assertEqual(R.clamp_hit(1, 3.0, 50.0), 0.0)
        self.assertEqual(R.clamp_hit(0, 10.0, 91.0), 91.0)
        self.assertEqual(R.clamp_hit(2, 100.0, 30.0), 0.0)

    def test_lethal_share_matches_the_script(self):
        def read(name):
            with open(os.path.join(SCRIPTS, name), encoding="utf-8") as f:
                return f.read()
        self.assertIn("public static func ImmortalLethalShare() -> Float = 0.25;", read("Math.reds"))
        self.assertEqual(R.IMMORTAL_LETHAL_SHARE, 0.25)
        self.assertIn("cap = NWBMath.LethalHitCap(EnumInt(s.healthMode), cap);", read("Damage.reds"))
        cheats = read("Cheats.reds")
        self.assertIn("gms.EnableOverride(id, NWBCheats.GodModeType(mode), NWBCheats.GodModeSource());", cheats)
        self.assertEqual(cheats.count("DisableOverride("), 2)

    def test_immortal_small_hits_pass(self):
        self.assertEqual(R.health_damage_factor(10.0, R.health_damage_cap(1, 100.0, False)), 1.0)

    def test_immortal_cap_below_one_becomes_zero(self):
        self.assertEqual(R.health_damage_cap(1, 1.0, False), 0.0)
        self.assertEqual(R.health_damage_cap(1, 1.9, False), 0.0)
        self.assertEqual(R.health_damage_cap(1, 0.0, False), 0.0)
        self.assertEqual(R.health_damage_cap(1, 2.0, False), 1.0)

    def test_immortal_ignores_the_ignore_flag(self):
        self.assertEqual(R.health_damage_cap(1, 10.0, True), 9.0)

    def test_invulnerable(self):
        self.assertEqual(R.health_damage_cap(2, 100.0, False), 0.0)
        self.assertEqual(R.health_damage_factor(30.0, 0.0), 0.0)
        self.assertEqual(R.health_damage_cap(2, 100.0, True), -1.0)

    def test_factor(self):
        self.assertEqual(R.health_damage_factor(200.0, 99.0), 0.495)
        self.assertEqual(R.health_damage_factor(0.0, 5.0), 1.0)

    def test_recheck_threshold(self):
        self.assertFalse(R.needs_god_mode_check(0, 1.0))
        self.assertFalse(R.needs_god_mode_check(1, 40.0))
        self.assertTrue(R.needs_god_mode_check(1, 39.9))
        self.assertTrue(R.needs_god_mode_check(2, 0.0))

    def test_god_mode_action_is_idempotent(self):
        f = R.god_mode_action
        # Already as wanted: nothing to do (no remove-and-re-add).
        self.assertEqual(f(1, True, False), R.GM_NOTHING)
        self.assertEqual(f(2, False, True), R.GM_NOTHING)
        self.assertEqual(f(0, False, False), R.GM_NOTHING)
        # Missing or wrong type: set.
        self.assertEqual(f(1, False, False), R.GM_SET)
        self.assertEqual(f(1, False, True), R.GM_SET)
        self.assertEqual(f(1, True, True), R.GM_SET)
        self.assertEqual(f(2, True, False), R.GM_SET)
        # Off with something left: clear.
        self.assertEqual(f(0, True, False), R.GM_CLEAR)
        self.assertEqual(f(0, False, True), R.GM_CLEAR)
        # Applying the result of an action reaches a fixed point in one step.
        for mode in (0, 1, 2):
            for imm in (False, True):
                for inv in (False, True):
                    act = f(mode, imm, inv)
                    if act == R.GM_SET:
                        imm2, inv2 = mode == 1, mode == 2
                    elif act == R.GM_CLEAR:
                        imm2, inv2 = False, False
                    else:
                        imm2, inv2 = imm, inv
                    self.assertEqual(f(mode, imm2, inv2), R.GM_NOTHING, (mode, imm, inv))

    def test_stale_exhaustion(self):
        self.assertFalse(R.is_stale_exhaustion(False, 0))
        self.assertFalse(R.is_stale_exhaustion(True, 2))   # really exhausted: vanilla handles it
        self.assertTrue(R.is_stale_exhaustion(True, 0))    # rested, effect left behind
        self.assertTrue(R.is_stale_exhaustion(True, 1))

    def test_apply_paths_are_idempotent(self):
        """0.2.2: a Mod Settings broadcast without a change for this mod touches nothing."""
        text = read_script("System.reds")
        self.assertIn("GodModeAction(", text)
        self.assertIn("ModifierKey(", text)
        self.assertIn("m_inSettingsChange", text)
        # The stamina pool is refilled only when infinite stamina is switched on, not on every apply.
        self.assertEqual(text.count("RequestSettingStatPoolValue("), 1)

    def test_reds_mirrors_reference(self):
        text = read_script("Math.reds")
        for name in ("HealthDamageCap", "HealthDamageFactor", "NeedsGodModeCheck", "GodModeAction",
                     "ModifierKey", "IsStaleExhaustion"):
            self.assertIn("static func " + name + "(", text)
        self.assertIn("40.0", text)


if __name__ == "__main__":
    unittest.main()
