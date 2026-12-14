# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the vending machine logic (feature set 3) and a static audit of its scripts.

Run from the repository root:
    python -I -m unittest discover -s mods/better-hacking/tests
"""

from __future__ import annotations

import os
import re
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import vend_ref as V  # noqa: E402
from test_loop_audit import body_of, functions, sources  # noqa: E402

HOUR = 3600.0


class Counts(unittest.TestCase):
    def test_vanilla_counts_unchanged(self):
        for vanilla in (5, 10, 25):
            self.assertEqual(V.item_count(vanilla, 0, 1.0), vanilla)

    def test_setting_and_scale(self):
        self.assertEqual(V.item_count(10, 4, 1.0), 4)
        self.assertEqual(V.item_count(10, 4, 1.5), 6)
        self.assertEqual(V.item_count(10, 0, 2.0), 20)
        self.assertEqual(V.item_count(25, 30, 3.0), V.MAX_ITEMS)
        self.assertEqual(V.item_count(0, 0, 2.0), 0)
        self.assertEqual(V.item_count(1, 0, 1.0), 1)

    def test_scale_factor(self):
        self.assertEqual(V.scale_factor(0.0, 2.0), 1.0)
        self.assertEqual(V.scale_factor(1.0, 2.0), 2.0)
        self.assertEqual(V.scale_factor(0.5, 3.0), 2.0)
        self.assertEqual(V.scale_factor(1.0, 9.0), 3.0)
        self.assertEqual(V.scale_factor(1.0, 0.2), 1.0)
        self.assertEqual(V.scale_factor(-1.0, 2.0), 1.0)

    def test_norms(self):
        self.assertEqual(V.norm_intelligence(3.0), 0.0)
        self.assertEqual(V.norm_intelligence(20.0), 1.0)
        self.assertEqual(V.norm_skill(1), 0.0)
        self.assertEqual(V.norm_skill(60), 1.0)
        self.assertEqual(V.norm_skill(0), 0.0)
        self.assertEqual(V.norm_deck(0.0), 0.0)
        self.assertEqual(V.norm_deck(4.0), 1.0)
        self.assertEqual(V.norm_deck(7.0), 1.0)

    def test_vanilla_drop(self):
        self.assertTrue(V.is_vanilla_drop(V.MODE_VANILLA, 0, V.SCALE_OFF))
        self.assertFalse(V.is_vanilla_drop(V.MODE_STOCK, 0, V.SCALE_OFF))
        self.assertFalse(V.is_vanilla_drop(V.MODE_VANILLA, 3, V.SCALE_OFF))
        self.assertFalse(V.is_vanilla_drop(V.MODE_VANILLA, 0, V.SCALE_INT))


class Kinds(unittest.TestCase):
    def test_fixed_modes(self):
        for roll in (0.0, 0.5, 0.99):
            self.assertEqual(V.pick_kind(V.MODE_VANILLA, 1, 1, 1, 1, roll), V.KIND_JUNK)
            self.assertEqual(V.pick_kind(V.MODE_STOCK, 1, 1, 1, 1, roll), V.KIND_STOCK)
            self.assertEqual(V.pick_kind(V.MODE_SHARDS, 1, 1, 1, 1, roll), V.KIND_SHARD)
            self.assertEqual(V.pick_kind(V.MODE_EDDIES, 1, 1, 1, 1, roll), V.KIND_EDDIES)

    def test_weighted(self):
        w = (40, 40, 5, 15)
        self.assertEqual(V.pick_weighted(*w, 0.0), V.KIND_JUNK)
        self.assertEqual(V.pick_weighted(*w, 0.39), V.KIND_JUNK)
        self.assertEqual(V.pick_weighted(*w, 0.40), V.KIND_STOCK)
        self.assertEqual(V.pick_weighted(*w, 0.82), V.KIND_SHARD)
        self.assertEqual(V.pick_weighted(*w, 0.85), V.KIND_EDDIES)
        self.assertEqual(V.pick_weighted(*w, 1.0), V.KIND_EDDIES)
        self.assertEqual(V.pick_weighted(0, 0, 0, 0, 0.7), V.KIND_JUNK)
        self.assertEqual(V.pick_weighted(-5, 0, 0, 10, 0.0), V.KIND_EDDIES)

    def test_weighted_distribution(self):
        counts = [0, 0, 0, 0]
        for i in range(1000):
            counts[V.pick_weighted(40, 40, 5, 15, i / 1000.0)] += 1
        self.assertEqual(counts, [400, 400, 50, 150])

    def test_eddies(self):
        self.assertEqual(V.eddies(25, 0.0), 13)
        self.assertEqual(V.eddies(25, 0.5), 25)
        self.assertEqual(V.eddies(25, 1.0), 38)
        self.assertEqual(V.eddies(0, 0.5), 1)
        self.assertEqual(V.eddies(1, 0.0), 1)


class Records(unittest.TestCase):
    def test_tracking(self):
        self.assertFalse(V.tracking(0, 0, False))
        self.assertTrue(V.tracking(3, 0, False))
        self.assertTrue(V.tracking(0, 6, False))
        self.assertTrue(V.tracking(0, 0, True))

    def test_cap_and_remaining(self):
        self.assertEqual(V.cap(0, 3), 3)
        self.assertEqual(V.cap(5, 3), 5)
        self.assertEqual(V.cap(0, -1), 0)
        self.assertEqual(V.remaining(3, 1), 2)
        self.assertEqual(V.remaining(3, 5), 0)
        self.assertEqual(V.remaining(3, -2), 3)

    def test_restock_due(self):
        self.assertFalse(V.restock_due(-1.0, 99 * HOUR, 6))
        self.assertFalse(V.restock_due(0.0, 99 * HOUR, 0))
        self.assertFalse(V.restock_due(10 * HOUR, 15.9 * HOUR, 6))
        self.assertTrue(V.restock_due(10 * HOUR, 16 * HOUR, 6))
        self.assertAlmostEqual(V.restock_left(10 * HOUR, 12 * HOUR, 6), 4.0)
        self.assertEqual(V.restock_left(10 * HOUR, 30 * HOUR, 6), 0.0)

    def test_oldest(self):
        self.assertEqual(V.oldest_index([]), -1)
        self.assertEqual(V.oldest_index([5.0, 2.0, 2.0, 9.0]), 1)

    def test_limit_then_sold_out_then_restock(self):
        m = V.Machine(machine_count=3)
        limit, restock = 2, 6
        self.assertEqual(m.remaining_for(limit, restock, 0.0), 2)
        m.note_hack(1 * HOUR)
        self.assertEqual(m.remaining_for(limit, restock, 1 * HOUR), 1)
        m.note_hack(2 * HOUR)
        self.assertEqual(m.remaining_for(limit, restock, 3 * HOUR), 0)
        # A load does not refill when a restock time is set (saved state).
        m.new_session()
        self.assertEqual(m.remaining_for(limit, restock, 7.9 * HOUR), 0)
        self.assertTrue(m.touch(limit, restock, 8 * HOUR))
        self.assertEqual(m.remaining_for(limit, restock, 8 * HOUR), 2)

    def test_restock_zero_refills_on_load(self):
        m = V.Machine(machine_count=3)
        self.assertEqual(m.remaining_for(0, 0, 0.0), 3)
        for h in range(3):
            m.note_hack(h * HOUR)
        self.assertEqual(m.remaining_for(0, 0, 5 * HOUR), 0)
        self.assertEqual(m.remaining_for(0, 0, 500 * HOUR), 0)
        m.new_session()
        self.assertEqual(m.remaining_for(0, 0, 501 * HOUR), 3)

    def test_jackpot_empties(self):
        m = V.Machine(machine_count=3)
        m.mark_sold_out(0, 4, 0.0)
        self.assertEqual(m.remaining_for(0, 4, 1 * HOUR), 0)
        self.assertEqual(m.remaining_for(0, 4, 4 * HOUR), 3)
        # A machine with a vanilla count of 0 still counts as emptied.
        z = V.Machine(machine_count=0)
        z.mark_sold_out(0, 4, 0.0)
        self.assertEqual(z.used, 1)


class MirrorTests(unittest.TestCase):
    """Every reference function has its redscript twin, with the same constants."""

    PAIRS = {
        "clamp_items": "BHVendClampItems", "clamp01": "BHVendClamp01", "norm_intelligence": "BHVendNormIntelligence",
        "norm_skill": "BHVendNormSkill", "norm_deck": "BHVendNormDeck", "scale_factor": "BHVendScaleFactor",
        "item_count": "BHVendItemCount", "is_vanilla_drop": "BHVendIsVanillaDrop", "pick_kind": "BHVendPickKind",
        "pick_weighted": "BHVendPickWeighted", "eddies": "BHVendEddies", "cap": "BHVendCap",
        "remaining": "BHVendRemaining", "tracking": "BHVendTracking", "restock_due": "BHVendRestockDue",
        "restock_left": "BHVendRestockLeft", "oldest_index": "BHVendOldestIndex",
    }

    def test_twins_exist(self):
        names = {n for d, n, b in functions(sources()["VendLogic.reds"])}
        for py, reds in self.PAIRS.items():
            self.assertTrue(hasattr(V, py), py)
            self.assertIn(reds, names, reds)

    def test_constants(self):
        text = sources()["VendLogic.reds"]
        self.assertIn(f"return {V.MAX_ITEMS};", body_of("VendLogic.reds", "BHVendMaxItems"))
        self.assertIn("/ 17.0", text)
        self.assertIn("/ 59.0", text)
        self.assertIn("* 3600.0", text)
        enum = re.search(r"enum BHVendDropMode \{([^}]*)\}", text).group(1)
        self.assertEqual(re.findall(r"= (\d+)", enum), ["0", "1", "2", "3", "4"])


def setting_default(name: str) -> str:
    m = re.search(rf"public let {name}: [^=]+= ([^;]+);", sources()["Settings.reds"])
    assert m, name
    return m.group(1).strip()


class DefaultsTests(unittest.TestCase):
    def test_vending_defaults_are_vanilla(self):
        self.assertEqual(setting_default("vendDropMode"), "BHVendDropMode.Vanilla")
        self.assertEqual(setting_default("vendItemsPerHack"), "0")
        self.assertEqual(setting_default("vendHackLimit"), "0")
        self.assertEqual(setting_default("vendRestockHours"), "0")
        self.assertEqual(setting_default("vendScaling"), "BHVendScaling.Off")
        self.assertEqual(setting_default("vendJackpot"), "false")
        self.assertEqual(setting_default("vendWitness"), "BHVendWitness.Off")
        self.assertEqual(setting_default("vendNotify"), "false")
        self.assertEqual(setting_default("vendWeapons"), "false")
        # With these defaults no record is kept and the vanilla HackedEffect runs.
        self.assertFalse(V.tracking(0, 0, False))
        self.assertTrue(V.is_vanilla_drop(V.MODE_VANILLA, 0, V.SCALE_OFF))

    def test_trace_multiplier_for_everyone(self):
        self.assertEqual(setting_default("traceSlowNetrunners"), "true")
        self.assertEqual(setting_default("traceSlowPolice"), "true")


class VendAuditTests(unittest.TestCase):
    FILE = "VendSystem.reds"

    def test_wraps_hand_over(self):
        hooks = [(d, n, b) for d, n, b in functions(sources()["VendHooks.reds"]) if d.startswith("@wrapMethod")]
        self.assertEqual(len(hooks), 5)
        for d, n, b in hooks:
            for bad in ("GiveItem(", "DelayEvent(", "SpawnItemDrop", "SetVariant(", "SetString(", "BHLog(",
                        "RevealPlayerPositionIfNeeded(", "CrimeWitness", "FindEntityByID("):
                self.assertNotIn(bad, b, f"{d} {n} calls {bad}")

    def test_pump_guards(self):
        pump = body_of(self.FILE, "Pump")
        self.assertLess(pump.index("if this.m_inPump"), pump.index("this.m_inPump = true;"))
        self.assertLess(pump.index("this.m_inPump = true;"), pump.index("this.PumpStep()"))
        self.assertLess(pump.index("this.PumpStep()"), pump.index("this.m_inPump = false;"))
        self.assertLess(pump.index("this.m_pumpFrames > this.m_maxPumpFrames"), pump.index("this.EnsurePump();"))
        step = body_of(self.FILE, "PumpStep")
        self.assertLess(step.index("if !IsDefined(player) {"), step.index("this.Jackpot("))
        for call in ("this.ResetSoldOutDisplay(", "this.FinishBreach()", "this.Jackpot(", "this.StartBreach(",
                     "this.CheckWitnesses(", "this.ShowMessage("):
            self.assertIn(call, step)
        ensure = body_of(self.FILE, "EnsurePump")
        self.assertLess(ensure.index("if this.m_detached {"), ensure.index("BHSchedule(game, cb);"))
        self.assertIn("if !BHPumpDue(this.m_pumpPending, this.m_pumpAskedAt, now) {", ensure)

    def test_debug_lines_for_hacks_and_jackpots(self):
        # 0.3.5 (issue #52): the log shows each step of a hack and of a won breach (sources() blanks strings)
        with open(os.path.join(HERE, "..", "r6", "scripts", "BetterHacking", self.FILE), encoding="utf-8") as f:
            raw = f.read()
        note = raw[raw.index("private func NoteHack("):raw.index("public func NoteDrops(")]
        self.assertIn('"nothing dropped, the machine shows sold out"', note)
        self.assertIn("this.m_lastDropId == id", note)
        offer = raw[raw.index("private func OfferJackpot("):raw.index("private func OfferBreach(")]
        self.assertLess(offer.index('"jackpot queued for "'), offer.index("this.EnsurePump();"))
        hacked = body_of("VendHooks.reds", "BHVendHacked", "@addMethod(VendingMachine)")
        sold = hacked.index("VendingMachineDeviceBlackboard.SoldOut")
        self.assertLess(sold, hacked.index("system.NoteDrops(this.GetEntityID(), -1);"))

    def test_lookups_right_before_use(self):
        resolve = body_of(self.FILE, "ResolveMachine")
        self.assertIn("m.IsAttached()", resolve)
        for name in ("Jackpot", "StartBreach", "ResetSoldOutDisplay"):
            self.assertIn("this.ResolveMachine(", body_of(self.FILE, name), name)
        self.assertIn("npc.IsAttached()", body_of(self.FILE, "IsWitness"))
        witnesses = body_of(self.FILE, "CheckWitnesses")
        self.assertIn("Min(ArraySize(npcs), this.m_maxWitnesses)", witnesses)
        self.assertLess(witnesses.index("ArrayClear(npcs);"), witnesses.index("RevealPlayerPositionIfNeeded("))
        self.assertIn("tracer.IsAttached()", witnesses)

    def test_lists_are_capped(self):
        touch = body_of(self.FILE, "Touch")
        self.assertLess(touch.index("this.m_maxRecords"), touch.index("ArrayPush(this.m_ids"))
        self.assertIn("ArraySize(this.m_jackpots) >= this.m_maxJobs", body_of(self.FILE, "OfferJackpot"))
        self.assertIn("this.m_maxUiResets", body_of(self.FILE, "QueueUiReset"))
        self.assertIn("BHVendClampItems(n)", body_of("VendHooks.reds", "BHVendDrop", "@addMethod(VendingMachine)"))
        self.assertIn(f"private let m_maxRecords: Int32 = 128;", sources()[self.FILE])

    def test_persistent_fields_are_plain(self):
        for typ in re.findall(r"persistent let \w+: ([^;=]+)", sources()[self.FILE]):
            self.assertRegex(typ.strip(), r"^array<(EntityID|Int32|Float)>$")

    def test_breach_listener_is_released(self):
        start = body_of(self.FILE, "StartBreach")
        self.assertIn("RegisterDelayedListenerInt(", start)
        self.assertLess(start.index("RegisterDelayedListenerInt("), start.index("NetworkBlackboard.NetworkName, BHVendBreachNetworkName()"))
        end = body_of(self.FILE, "EndBreach")
        self.assertIn("UnregisterDelayedListener(", end)
        self.assertIn("this.EndBreach(", body_of(self.FILE, "OnDetach"))
        watch = body_of(self.FILE, "BreachWatch")
        self.assertIn("this.m_breachStartChecks", watch)
        self.assertIn("this.m_breachMaxChecks", watch)
        # The listener callback only sets flags; the work runs in the pump.
        cb = re.search(r"cb func OnBreachState\(value: Int32\) -> Bool \{(.*?)\n  \}", sources()[self.FILE], re.S).group(1)
        for bad in ("SetString(", "OfferJackpot(", "Unregister", "BHVendDrop("):
            self.assertNotIn(bad, cb)


if __name__ == "__main__":
    unittest.main()
