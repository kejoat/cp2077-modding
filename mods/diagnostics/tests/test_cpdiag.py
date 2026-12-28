# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the input trace (diagnostics mod): the pure logic in
cpdiag_ref.py, plus consistency checks against the redscript sources, the
Input Loader XML and the repository rules.

Run from the mod folder:
    python -I -m unittest discover -s tests
"""

from __future__ import annotations

import os
import re
import sys
import unittest
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import cpdiag_ref as R  # noqa: E402

MOD = os.path.normpath(os.path.join(HERE, ".."))
SCRIPTS = os.path.join(MOD, "r6", "scripts", "CPDiag")
INPUT_XML = os.path.join(MOD, "r6", "input", "diagnostics.xml")


def read_script(name: str) -> str:
    with open(os.path.join(SCRIPTS, name), encoding="utf-8") as fh:
        return fh.read()


class AxisCoalescing(unittest.TestCase):
    def test_keyboard_press_release(self):
        self.assertEqual(R.axis_event(0.0, 1.0), R.START)
        self.assertEqual(R.axis_event(1.0, 1.0), R.NONE)
        self.assertEqual(R.axis_event(1.0, 0.0), R.STOP)
        self.assertEqual(R.axis_event(0.0, 0.0), R.NONE)

    def test_reverse(self):
        self.assertEqual(R.axis_event(1.0, -1.0), R.REVERSE)
        self.assertEqual(R.axis_event(-0.5, 0.7), R.REVERSE)

    def test_stick_noise_is_dropped(self):
        # A stick pushed forward sends many slightly different values: only start and stop are logged.
        values = [0.0, 0.05, 0.3, 0.6, 0.9, 1.0, 0.98, 1.0, 0.7, 0.4, 0.08, 0.0, 0.02]
        events = [R.axis_event(a, b) for a, b in zip(values, values[1:])]
        self.assertEqual([e for e in events if e != R.NONE], [R.START, R.STOP])

    def test_deadzone_edges(self):
        self.assertEqual(R.axis_event(0.0, 0.1), R.NONE)
        self.assertEqual(R.axis_event(0.0, 0.1001), R.START)
        self.assertEqual(R.axis_event(0.2, 0.1), R.STOP)

    def test_held_axis_produces_bounded_lines(self):
        # 10 s of a held key at 60 frames/s: one start line, one stop line.
        values = [0.0] + [1.0] * 600 + [0.0]
        lines = sum(1 for a, b in zip(values, values[1:]) if R.axis_event(a, b) != R.NONE)
        self.assertEqual(lines, 2)


class Stamina(unittest.TestCase):
    def test_bands(self):
        self.assertEqual(R.stamina_band(-1.0), 0)
        self.assertEqual(R.stamina_band(0.0), 0)
        self.assertEqual(R.stamina_band(0.01), 1)
        self.assertEqual(R.stamina_band(9.99), 1)
        self.assertEqual(R.stamina_band(10.0), 2)
        self.assertEqual(R.stamina_band(99.9), 2)
        self.assertEqual(R.stamina_band(100.0), 3)

    def test_crossings_only(self):
        # Draining from 100 to 0 and refilling: one line per crossing of 100 %, 10 % and 0 %.
        values = [100.0 - i * 0.5 for i in range(201)] + [i * 0.5 for i in range(201)]
        bands = [R.stamina_band(v) for v in values]
        changes = sum(1 for a, b in zip(bands, bands[1:]) if a != b)
        self.assertEqual(changes, 6)


class RateLimit(unittest.TestCase):
    def test_window(self):
        r = R.Rate()
        self.assertEqual(r.roll(10.0), 0)
        allowed = [r.allow(3) for _ in range(5)]
        self.assertEqual(allowed, [True, True, True, False, False])
        self.assertEqual(r.roll(10.5), 0)          # same window
        self.assertFalse(r.allow(3))
        self.assertEqual(r.roll(11.0), 3)          # new window reports the dropped lines once
        self.assertEqual(r.roll(11.1), 0)
        self.assertTrue(r.allow(3))

    def test_time_going_backwards_starts_a_window(self):
        r = R.Rate()
        r.roll(50.0)
        for _ in range(5):
            r.allow(2)
        self.assertEqual(r.roll(1.0), 3)           # new session: engine time restarted


class RingBuffer(unittest.TestCase):
    def test_since_in_order(self):
        ring = R.Ring(4)
        for i in range(3):
            ring.push(float(i), f"e{i}")
        self.assertEqual(ring.since(1.0), [(1.0, "e1"), (2.0, "e2")])

    def test_overwrites_oldest(self):
        ring = R.Ring(4)
        for i in range(10):
            ring.push(float(i), f"e{i}")
        self.assertEqual(ring.count, 4)
        self.assertEqual([t for t, _ in ring.since(-1.0)], [6.0, 7.0, 8.0, 9.0])

    def test_clear_and_capacity_floor(self):
        ring = R.Ring(0)
        self.assertEqual(ring.capacity, 1)
        ring.push(1.0, "a")
        ring.push(2.0, "b")
        self.assertEqual(ring.since(0.0), [(2.0, "b")])
        ring.clear()
        self.assertEqual(ring.since(0.0), [])

    def test_mark_window(self):
        ring = R.Ring(R.RING_CAPACITY)
        for i in range(1000):
            ring.push(i * 0.1, f"e{i}")
        now = 99.9
        last5 = ring.since(now - 5.0)
        self.assertEqual(len(last5), 51)
        self.assertLessEqual(len(ring.since(-1.0)), R.RING_CAPACITY)


class ReferenceMatchesRedscript(unittest.TestCase):
    def test_constants(self):
        text = read_script("Logic.reds")
        self.assertRegex(text, r"func AxisDeadzone\(\) -> Float \{\s*return 0\.1;")
        self.assertRegex(text, r"func MaxLinesPerSecond\(\) -> Int32 \{\s*return 40;")
        self.assertRegex(text, r"func RingCapacity\(\) -> Int32 \{\s*return 256;")
        self.assertRegex(text, r"func MarkCooldown\(\) -> Float \{\s*return 1\.0;")
        self.assertRegex(text, r"func PollInterval\(\) -> Float \{\s*return 0\.25;")
        self.assertIn("percent < 10.0", text)
        self.assertIn("percent < 100.0", text)
        self.assertIn("AbsF(prev - value) > 0.01", text)
        self.assertEqual(R.AXIS_DEADZONE, 0.1)
        self.assertEqual(R.MAX_LINES_PER_SECOND, 40)
        self.assertEqual(R.RING_CAPACITY, 256)


class FrameMeter(unittest.TestCase):
    """0.1.2: scanner perf lines (owner report: moving gets slower while scanning)."""

    def test_one_line_per_second_while_scanning(self):
        lines = 0
        polls = 0
        for _ in range(40):  # 10 s of polls at 4 Hz
            polls += 1
            if R.meter_line_due(polls, True):
                lines += 1
                polls = 0
        self.assertEqual(lines, 10)

    def test_last_partial_line_when_scanner_goes_off(self):
        self.assertTrue(R.meter_line_due(1, False))
        self.assertFalse(R.meter_line_due(0, False))
        self.assertFalse(R.meter_line_due(3, True))

    def test_fps(self):
        self.assertAlmostEqual(R.per_second(60, 1.0), 60.0)
        self.assertEqual(R.per_second(5, 0.0), 0.0)

    def test_script_matches_reference(self):
        text = read_script("Logic.reds")
        self.assertRegex(text, r"func MeterPolls\(\) -> Int32 \{\s*return %d;" % R.METER_POLLS)
        self.assertIn("polls >= CPDiagLogic.MeterPolls() || (!scanning && polls > 0)", text)
        for reason in ("focusMode", "quickHackScreen", "sandevistan", "focusedStatePerkDilation", "ChoomboxMenu"):
            self.assertIn('n"%s"' % reason, text)

    def test_meter_chain_is_single_and_ends(self):
        text = read_script("System.reds")
        stop = text[text.index("private func Stop("):text.index("// ------------------------------------------------------------ events")]
        self.assertIn("this.m_frameGeneration += 1;", stop)
        on_frame = text[text.index("public func OnFrame("):]
        self.assertIn("generation != this.m_frameGeneration", on_frame[:400])
        # the frame chain only runs while the scanner meter is on
        self.assertIn("!this.m_meterOn", on_frame[:400])
        self.assertIn('RegisterListenerInt(d.Vision', text)


class SafetyRules(unittest.TestCase):
    """Issue #20 / #22 lessons: no settings writes, bounded work, everything unregistered."""

    def test_no_settings_writes(self):
        for name in os.listdir(SCRIPTS):
            text = read_script(name)
            for banned in ("AcceptChanges(", ".SetValue(", "RestoreDefaults(", "RejectChanges(", "RequestSaveUserSettings("):
                self.assertFalse(banned in text, (name, banned))

    def test_never_consumes_input(self):
        text = read_script("System.reds")
        for banned in ("ListenerActionConsumer.Consume", "ConsumeSingleAction", "AxisWaitForZero", "DontSendReleaseEvent"):
            self.assertNotIn(banned, text)

    def test_every_registration_is_undone(self):
        text = read_script("System.reds")
        start = text[text.index("private func Start()"):text.index("private func Stop(")]
        stop = text[text.index("private func Stop("):text.index("// ------------------------------------------------------------ events")]
        reg_int = re.findall(r"RegisterListenerInt\(([\w.]+)", start)
        reg_bool = re.findall(r"RegisterListenerBool\(([\w.]+)", start)
        unreg_int = re.findall(r"UnregisterListenerInt\(([\w.]+)", stop)
        unreg_bool = re.findall(r"UnregisterListenerBool\(([\w.]+)", stop)
        self.assertEqual(sorted(reg_int), sorted(unreg_int))
        self.assertEqual(sorted(reg_bool), sorted(unreg_bool))
        self.assertIn("RegisterInputListener(", start)
        self.assertIn("UnregisterInputListener(this.m_input)", stop)
        self.assertIn("RequestRegisteringListener(", start)
        self.assertIn("RequestUnregisteringListener(", stop)
        # The poll chain ends with the generation bump in Stop.
        self.assertIn("this.m_pollGeneration += 1;", stop)

    def test_only_in_world(self):
        hooks = read_script("Hooks.reds")
        self.assertIn("OnMakePlayerVisibleAfterSpawn", hooks)
        self.assertIn("OnDetach", hooks)
        system = read_script("System.reds")
        # Start needs the player from the player-ready hook; the system never starts in OnAttach.
        attach = system[system.index("public func OnAttach()"):system.index("public func OnDetach()")]
        self.assertNotIn("Start()", attach)

    def test_loops_are_bounded(self):
        for name in os.listdir(SCRIPTS):
            text = read_script(name)
            for m in re.finditer(r"^\s*while ([^{]+)\{", text, re.MULTILINE):
                cond = m.group(1)
                if name == "BackpackTest.reds" and cond.strip() == "i < extra":
                    self.assertIn("let extra: Int32 = Clamp(sys.ExtraBackpackFilters(), 0, 6);", text)
                    continue
                self.assertRegex(cond, r"<\s*this\.m_count|<\s*ArraySize", (name, cond))


class Cheats(unittest.TestCase):
    """0.1.4 (issue #66): test cheats live here; they work without the input trace."""

    def test_settings(self):
        s = read_script("Settings.reds")
        self.assertIn("public let learnAllHealingGrenadeRecipes: Bool = false;", s)
        self.assertIn("public let ownFaceplate: Bool = false;", s)
        self.assertEqual(s.count('"ModSettings.category", "Cheats (for testing)"'), 2)
        self.assertIn('"ModSettings.category.order", "2"', s)

    def test_wiring(self):
        sys_ = read_script("System.reds")
        self.assertIn("CPDiagTeachCheatRecipes(this.GetGameInstance())", sys_)
        self.assertIn("CPDiagGiveFaceplate(this.GetGameInstance()", sys_)
        self.assertIn("diagnostics 0.1.4", sys_)
        self.assertIn("this.ScheduleCheats(1.0);", sys_)
        self.assertIn("this.ScheduleCheats(0.2);", sys_)
        # a timed callback, never the next-frame one, one pending (generation), independent of the trace
        sched = sys_[sys_.index("private func ScheduleCheats"):sys_.index("public func OnCheatPass")]
        self.assertIn("DelayCallback(cb, delay, false)", sched)
        self.assertNotIn("DelayCallbackNextFrame", sched)
        self.assertIn("m_cheatGeneration += 1", sched)
        self.assertNotIn("m_active", sched)
        run = sys_[sys_.index("public func OnCheatPass"):sys_.index("public func RunHandoff")]
        self.assertIn("generation != this.m_cheatGeneration", run)
        self.assertNotIn("m_active", run)
        self.assertIn('"cheat: " + IntToString(taught) + " recipes learned"', run)
        self.assertIn('"cheat: faceplate added"', run)

    def test_faceplate(self):
        c = read_script("Cheats.reds")
        self.assertIn('n"CWMask"', c)
        self.assertIn('t".cyberwareType"', c)
        self.assertIn("gamedataEquipmentArea.EyesCW, 0", c)
        self.assertIn("gamedataEquipmentArea.EyesCW, 1", c)
        self.assertIn('GetItemRecord(t"Items.MaskCW")', c)
        self.assertIn('.GiveItemByTDBID(player, t"Items.MaskCW", 1)', c)
        self.assertNotIn("RemoveItem", c)

    def test_recipe_targets(self):
        c = read_script("Cheats.reds")
        names = re.findall(r'ArrayPush\(out, t"([^"]+)"\);', c)
        self.assertEqual(len(names), 66)
        self.assertEqual(len(set(names)), 66)
        self.assertIn("CPDiagCheatRecipeTargets()", c)
        self.assertIn("IsDefined(rec.CraftingData())", c)


class InputXml(unittest.TestCase):
    def test_mark_action(self):
        root = ET.parse(INPUT_XML).getroot()
        ctx = root.find("context")
        self.assertEqual(ctx.get("name"), "UIExploration")
        self.assertEqual(ctx.get("append"), "true")
        action = ctx.find("action")
        self.assertEqual(action.get("name"), "CPDiagMark")
        mapping = root.find("mapping")
        self.assertEqual(mapping.get("name"), action.get("map"))
        button = mapping.find("button")
        self.assertEqual(button.get("overridableUI"), "cpDiagMarkKey")
        # F9 is the game's quick load: never the default.
        self.assertNotEqual(button.get("id"), "IK_F9")
        settings = read_script("Settings.reds")
        self.assertIn("public let cpDiagMarkKey: EInputKey = EInputKey." + button.get("id") + ";", settings)
        self.assertIn('n"CPDiagMark"', read_script("System.reds"))

    def test_trace_defaults_off(self):
        self.assertIn("public let inputTrace: Bool = false;", read_script("Settings.reds"))


class Psychosis(unittest.TestCase):
    """0.1.9 (Cyberpsycho issue #99): the cyberpsychosis test key and roll log; test helpers live here."""

    def test_settings_unbound_and_off(self):
        s = read_script("Settings.reds")
        self.assertIn("public let cpDiagPsychosisKey: EInputKey = EInputKey.IK_F24;", s)
        self.assertIn("public let psychosisRollLog: Bool = false;", s)
        self.assertEqual(s.count('"ModSettings.category", "Cyberpsychosis test"'), 2)
        self.assertIn('"ModSettings.category.order", "4"', s)
        self.assertEqual(len(set(re.findall(r'category\.order", "(\d+)"', s))),
                         len(re.findall(r'category\.order", "(\d+)"', s)))

    def test_input_xml(self):
        root = ET.parse(INPUT_XML).getroot()
        actions = {a.get("name"): a.get("map") for a in root.find("context").findall("action")}
        self.assertIn("CPDiagPsychosis", actions)
        mapping = [m for m in root.findall("mapping") if m.get("name") == actions["CPDiagPsychosis"]][0]
        button = mapping.find("button")
        self.assertEqual(button.get("overridableUI"), "cpDiagPsychosisKey")
        self.assertEqual(button.get("id"), "IK_F24")  # unbound; IK_None crashes Input Loader
        self.assertIn('n"CPDiagPsychosis"', read_script("Psychosis.reds"))

    def test_optional_cyberpsycho(self):
        text = read_script("Psychosis.reds")
        self.assertIn('@if(ModuleExists("Cyberpsycho"))\nimport Cyberpsycho.*', text)
        for fn in ("CPDiagPsychoAvailable", "CPDiagPsychoTrigger", "CPDiagPsychoRolls", "CPDiagPsychoLastRoll"):
            self.assertEqual(text.count("public func " + fn + "("), 2, fn)  # with and without Cyberpsycho
        self.assertIn("CPPsychosisApi.DebugTrigger(game)", text)
        self.assertNotIn("ListenerActionConsumer.Consume", text)
        # the key listener is undone when the player changes or leaves
        self.assertIn('old.UnregisterInputListener(this.m_listener, n"CPDiagPsychosis");', text)
        sys_ = read_script("System.reds")
        self.assertIn("this.m_psycho.Update(null, null);", sys_)
        self.assertIn("this.m_psycho.Update(player, this.m_settings);", sys_)
        # one pending poll, timed, ended by the generation
        self.assertIn("DelayCallback(cb, 1.0, false)", text)
        self.assertIn("generation != this.m_generation", text)


class BackpackTest(unittest.TestCase):
    """0.1.13 (issue #187): dummy backpack filter buttons."""

    def test_setting(self):
        s = read_script("Settings.reds")
        self.assertIn("public let extraBackpackFilters: Int32 = 0;", s)
        self.assertIn('"ModSettings.category", "Backpack test"', s)
        self.assertIn('"ModSettings.category.order", "5"', s)

    def test_wrap(self):
        t = read_script("BackpackTest.reds")
        self.assertIn("wrappedMethod(filters);", t)
        self.assertIn("if extra <= 0 {", t)
        self.assertIn("ArrayPush(this.m_filterSpawnRequests, this.AsyncSpawnFromLocal(", t)
        self.assertIn("callbackData.category = ItemFilterCategory.AllItems;", t)
        self.assertIn("callbackData.savedFilter = -2;", t)


class RepositoryRules(unittest.TestCase):
    def test_headers(self):
        for name in os.listdir(SCRIPTS):
            text = read_script(name)
            self.assertTrue(text.startswith("// SPDX-License-Identifier: AGPL-3.0-or-later\n"
                                            "// Copyright (C) 2026 Johannes Skalla\n"), name)
        with open(INPUT_XML, encoding="utf-8") as fh:
            self.assertIn("SPDX-License-Identifier: AGPL-3.0-or-later", fh.read())

    def test_no_continue(self):
        for name in os.listdir(SCRIPTS):
            self.assertNotRegex(read_script(name), r"\bcontinue;", name)


if __name__ == "__main__":
    unittest.main()
