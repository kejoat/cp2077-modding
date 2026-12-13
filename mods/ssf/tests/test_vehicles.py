# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the vehicle call list search (SSF 0.4.3, issue #24): the pure model in ssf_ref.py, its consistency with
r6/scripts/SSF/Vehicles.reds, a static audit of the popup hooks (leaf code, input swallowing, detach) and the
Input Loader key.

Run from mods/ssf:
    python -m unittest discover -s tests
"""

from __future__ import annotations

import functools
import glob
import os
import re
import sys
import unittest
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import ssf_ref as R  # noqa: E402
from test_loop_audit import block_after, functions, strip_comments  # noqa: E402

MOD = os.path.normpath(os.path.join(HERE, ".."))
SCRIPTS = os.path.join(MOD, "r6", "scripts", "SSF")
INPUT_XML = os.path.join(MOD, "r6", "input", "ssf.xml")
MODS = os.path.normpath(os.path.join(MOD, ".."))


def read(name: str) -> str:
    with open(os.path.join(SCRIPTS, name), encoding="utf-8") as f:
        return f.read()


def code(name: str) -> str:
    return strip_comments(read(name))


def body(file: str, name: str, decorator: str = "") -> str:
    for d, n, b in functions(code(file)):
        if n == name and decorator in d:
            return b
    raise AssertionError(f"{file}: func {name} not found")


def class_body(file: str, decl: str) -> str:
    text = code(file)
    start = text.index(decl)
    o, c = block_after(text, start)
    return text[o:c]


def sort_rows(rows, mode):
    return sorted(rows, key=functools.cmp_to_key(lambda a, b: R.vehicle_compare(a, b, mode)))


ROWS = [
    R.VehicleRow("quadra type-66 avenger", "quadra", uid=5),
    R.VehicleRow("yaiba kusanagi ct-3x", "yaiba", is_bike=True, uid=2),
    R.VehicleRow("archer hella ec-d i360", "archer", uid=9),
    R.VehicleRow("quadra turbo-r v-tech", "quadra", is_armed=True, uid=1),
    R.VehicleRow("arch nazare", "arch", is_bike=True, uid=7),
]


# ---------------------------------------------------------------- pure model

class VehicleSortTests(unittest.TestCase):
    def names(self, mode):
        return [r.name.split()[0] + " " + r.name.split()[1] for r in sort_rows(ROWS, mode)]

    def test_name_both_ways(self):
        self.assertEqual(self.names(1), ["arch nazare", "archer hella", "quadra turbo-r", "quadra type-66",
                                         "yaiba kusanagi"])
        self.assertEqual(self.names(2), list(reversed(self.names(1))))

    def test_manufacturer_then_name(self):
        self.assertEqual([r.maker for r in sort_rows(ROWS, 3)], ["arch", "archer", "quadra", "quadra", "yaiba"])
        quadras = [r.name for r in sort_rows(ROWS, 3) if r.maker == "quadra"]
        self.assertEqual(quadras, sorted(quadras))

    def test_type_cars_armed_bikes(self):
        order = [R.vehicle_type_order(r.is_bike, r.is_armed) for r in sort_rows(ROWS, 4)]
        self.assertEqual(order, sorted(order))
        self.assertEqual([r.maker for r in sort_rows(ROWS, 4)], ["archer", "quadra", "quadra", "arch", "yaiba"])

    def test_total_order_with_ties(self):
        a = R.VehicleRow("same", "x", uid=1)
        b = R.VehicleRow("same", "x", uid=2)
        for mode in range(R.VEHICLE_SORT_COUNT):
            self.assertLess(R.vehicle_compare(a, b, mode), 0)
            self.assertGreater(R.vehicle_compare(b, a, mode), 0)
            self.assertEqual(R.vehicle_compare(a, a, mode), 0)

    def test_cycle(self):
        seen, m = [], 0
        for _ in range(R.VEHICLE_SORT_COUNT):
            seen.append(m)
            m = R.vehicle_sort_next(m, False)
        self.assertEqual(seen, list(range(R.VEHICLE_SORT_COUNT)))
        self.assertEqual(m, 0)
        self.assertEqual(R.vehicle_sort_next(0, True), R.VEHICLE_SORT_COUNT - 1)
        self.assertEqual(R.vehicle_sort_next(99, False), 1)  # out of range counts as default
        self.assertEqual(R.vehicle_sort_label(-1), "Default order")


class VehicleTypeTests(unittest.TestCase):
    def shown(self, f):
        return sorted(r.uid for r in ROWS if R.vehicle_type_pass(f, r.is_bike, r.is_armed))

    def test_filters(self):
        self.assertEqual(self.shown(0), [1, 2, 5, 7, 9])
        self.assertEqual(self.shown(1), [1, 5, 9])  # cars: everything that is not a bike
        self.assertEqual(self.shown(2), [2, 7])
        self.assertEqual(self.shown(3), [1])
        self.assertEqual(R.vehicle_type_next(3, False), 0)
        self.assertEqual(R.vehicle_type_next(0, True), 3)
        self.assertEqual(R.vehicle_type_next(-5, False), 1)

    def test_search_and_type_combine(self):
        q = R.Query()
        q.set_text("quadra")
        self.assertEqual([r.uid for r in ROWS if R.vehicle_accept(q, 0, r)], [5, 1])
        self.assertEqual([r.uid for r in ROWS if R.vehicle_accept(q, 3, r)], [1])
        q.set_text("kusan")  # part of the name
        self.assertEqual([r.uid for r in ROWS if R.vehicle_accept(q, 0, r)], [2])
        q.set_text("arch")  # manufacturer "arch" and "archer" both contain it
        self.assertEqual([r.uid for r in ROWS if R.vehicle_accept(q, 0, r)], [9, 7])
        q.set_text("arch -archer")
        self.assertEqual([r.uid for r in ROWS if R.vehicle_accept(q, 0, r)], [7])


class VehicleKeyTests(unittest.TestCase):
    def test_chars(self):
        self.assertEqual("".join(R.vehicle_char(k) for k in range(65, 91)), "abcdefghijklmnopqrstuvwxyz")
        self.assertEqual("".join(R.vehicle_char(k) for k in range(48, 58)), "0123456789")
        self.assertEqual("".join(R.vehicle_char(k) for k in range(96, 106)), "0123456789")
        self.assertEqual(R.vehicle_char(32), " ")
        self.assertEqual(R.vehicle_char(189), "-")
        self.assertEqual(R.vehicle_char(109), "-")
        for k in (8, 9, 13, 27, 37, 38, 39, 40, 45, 46, 112, 113, 186, 191):
            self.assertEqual(R.vehicle_char(k), "", k)

    def test_edit(self):
        t = ""
        for k in (84, 89, 80, 69, 189, 54, 54):
            t = R.vehicle_edit(t, k)
        self.assertEqual(t, "type-66")
        self.assertEqual(R.vehicle_edit(t, R.KEY_BACKSPACE), "type-6")
        self.assertEqual(R.vehicle_edit("", R.KEY_BACKSPACE), "")
        self.assertEqual(R.vehicle_edit(t, R.KEY_DELETE), "")
        self.assertEqual(R.vehicle_edit(t, 113), t)  # F2 types nothing
        full = "a" * R.VEHICLE_MAX_TEXT
        self.assertEqual(R.vehicle_edit(full, 66), full)

    def test_key_label(self):
        self.assertEqual(R.vehicle_key_label("IK_Insert"), "INSERT")
        self.assertEqual(R.vehicle_key_label("IK_NumPad3"), "NUM3")
        self.assertEqual(R.vehicle_key_label(""), "?")


class VehicleLineTests(unittest.TestCase):
    def test_idle(self):
        self.assertEqual(R.vehicle_line(False, "", 0, 0, 25, 25, "INSERT"), "[INSERT] Search")
        self.assertEqual(R.vehicle_line(False, "kus", 1, 0, 1, 25, "INSERT"),
                         "[INSERT] Search: kus  |  Name A-Z  |  1 / 25")
        self.assertEqual(R.vehicle_line(False, "", 0, 2, 4, 25, "INSERT"),
                         "[INSERT] Search  |  Bikes  |  4 / 25")

    def test_typing(self):
        self.assertEqual(R.vehicle_line(True, "kus", 0, 0, 1, 25, "INSERT"),
                         "Search: kus_  |  Default order [Tab]  |  All types [Left/Right]  |  1 / 25")

    def test_typing_line_fits_above_the_list(self):
        # list 980 wide; Rajdhani at 34 is about 17 px a glyph on average
        longest = R.vehicle_line(True, "x" * 20, 3, 0, 999, 999, "INSERT")
        self.assertLessEqual(len(longest) * 15, 1640)


class VehicleStateMachineTests(unittest.TestCase):
    KEY = 45  # Insert

    def test_typing_swallows_every_popup_action(self):
        m = R.VehicleSearchModel(self.KEY)
        self.assertFalse(m.popup("proceed", True))
        m.key(self.KEY, True)
        self.assertEqual(m.state, 1)
        for name in ("proceed", "cancel", "popup_moveUp", "popup_moveDown", "secondaryAction", "OpenPauseMenu"):
            self.assertTrue(m.popup(name, True), name)
        for k in (67, 65, 82):  # c (cancel), a, r (favourite)
            m.key(k, True)
        self.assertEqual(m.text, "car")

    def test_action_and_raw_key_open_once(self):
        m = R.VehicleSearchModel(self.KEY)
        self.assertTrue(m.popup("SSFVehicleSearch", True))
        m.key(self.KEY, True)  # the same press seen by the raw event: no toggle, no char
        self.assertEqual((m.state, m.text), (1, ""))

    def test_enter_release_is_still_swallowed(self):
        m = R.VehicleSearchModel(self.KEY)
        m.key(self.KEY, True)
        m.key(75, True)
        m.key(R.KEY_ENTER, True)
        self.assertEqual(m.state, 2)
        m.tick()
        self.assertTrue(m.popup("proceed", False))  # Enter still down: no vehicle is called
        m.key(R.KEY_ENTER, False)
        self.assertTrue(m.popup("proceed", False))  # the release action itself
        m.tick()
        self.assertEqual(m.state, 2)  # one more tick of grace
        m.tick()
        self.assertEqual(m.state, 0)
        self.assertEqual(m.text, "k")  # Enter keeps the search
        self.assertFalse(m.popup("proceed", True))

    def test_escape_clears(self):
        m = R.VehicleSearchModel(self.KEY)
        m.key(self.KEY, True)
        m.key(75, True)
        m.key(R.KEY_ESCAPE, True)
        self.assertEqual(m.text, "")
        self.assertTrue(m.popup("cancel", True))  # the popup does not close
        m.key(R.KEY_ESCAPE, False)
        m.tick()
        m.tick()
        self.assertEqual(m.state, 0)

    def test_missing_release_ends_after_the_bound(self):
        m = R.VehicleSearchModel(self.KEY)
        m.key(self.KEY, True)
        m.key(R.KEY_ENTER, True)
        for _ in range(R.VehicleSearchModel.END_MAX_TICKS - 1):
            m.tick()
        self.assertEqual(m.state, 2)
        m.tick()
        self.assertEqual(m.state, 0)

    def test_empty_list_cannot_call_or_favourite(self):
        m = R.VehicleSearchModel(self.KEY, empty=lambda: True)
        for name in ("proceed", "touch_popup", "secondaryAction"):
            self.assertTrue(m.popup(name, True), name)
        for name in ("cancel", "popup_moveUp", "OpenPauseMenu"):
            self.assertFalse(m.popup(name, True), name)


# ---------------------------------------------------------------- script consistency

class VehicleScriptTests(unittest.TestCase):
    def test_labels_and_counts(self):
        v = read("Vehicles.reds")
        self.assertIn(f"public static func Count() -> Int32 = {R.VEHICLE_SORT_COUNT};", v)
        self.assertIn(f"public static func Count() -> Int32 = {R.VEHICLE_TYPE_COUNT};", v)
        self.assertIn(f"public static func MaxText() -> Int32 = {R.VEHICLE_MAX_TEXT};", v)
        self.assertIn(f"public static func EndMaxTicks() -> Int32 = {R.VehicleSearchModel.END_MAX_TICKS};", v)
        for i, label in enumerate(R.VEHICLE_SORT_LABELS):
            self.assertIn(f'return "{label}";', v, label)
        for label in R.VEHICLE_TYPE_LABELS:
            self.assertIn(f'return "{label}";', v, label)
        for name, value in (("Backspace", R.KEY_BACKSPACE), ("Tab", R.KEY_TAB), ("Enter", R.KEY_ENTER),
                            ("Escape", R.KEY_ESCAPE), ("Left", R.KEY_LEFT), ("Up", R.KEY_UP),
                            ("Right", R.KEY_RIGHT), ("Down", R.KEY_DOWN), ("Delete", R.KEY_DELETE)):
            self.assertIn(f"public static func {name}() -> Int32 = {value};", v, name)
        self.assertIn('return StrMid("abcdefghijklmnopqrstuvwxyz", key - 65, 1);', v)
        self.assertIn("if key == 189 || key == 109 {", v)

    def test_settings_enum_matches_the_modes(self):
        t = read("Types.reds")
        enum = t[t.index("public enum SSFVehicleSortMode {"):]
        enum = enum[:enum.index("}")]
        values = [int(x) for x in re.findall(r"= (\d+)", enum)]
        self.assertEqual(values, list(range(R.VEHICLE_SORT_COUNT)))
        self.assertIn("Vehicles = 11", t)
        s = read("Settings.reds")
        self.assertIn("case SSFViewKind.Vehicles:\n        return this.vehiclesEnabled;", s)
        self.assertIn("public let vehiclesEnabled: Bool = true;", s)
        self.assertIn("public let vehicleSort: SSFVehicleSortMode = SSFVehicleSortMode.Default;", s)
        self.assertEqual(len(re.findall(r'displayValues\.(Default|NameAZ|NameZA|Manufacturer|Type)"', s)), 5)
        compat = read("Compat.reds")
        self.assertIn("case SSFViewKind.Vehicles:\n      return SSFFindMyRideDetected() ? 3 : 0;", compat)
        self.assertIn('@if(ModuleExists("FindMyRide"))', compat)
        self.assertIn("conflict == 3", read("Service.reds"))

    def test_rows_search_name_and_manufacturer(self):
        build = body("Vehicles.reds", "Build")
        self.assertIn("GetLocalizedTextByKey(d.m_displayName)", build)
        self.assertIn("maker.EnumName()", build)
        self.assertIn('row.search = row.name + "\\n" + row.maker;', build)
        self.assertIn("Equals(d.m_data.vehicleType, gamedataVehicleType.Bike)", build)
        self.assertIn("gamedataDriverCombatType.MountedWeapons", body("Vehicles.reds", "IsArmed"))


# ---------------------------------------------------------------- static audit (issue #20 rules)

class VehicleHookAuditTests(unittest.TestCase):
    FORBIDDEN = ("Filter(", "Sort(", "ApplyFilter(", "SetSort(", "SetType(", "StartTimer(", "PlayAnimation(",
                 "GetSettings(", "AcceptChanges(", "SetValue(", "DelayCallback(", "SelectItem(", "Reset(",
                 "UpdateLine(")

    def view_override(self, name: str) -> str:
        cls = class_body("Vehicles.reds", "public class SSFVehicleDataView extends VehiclesManagerDataView {")
        for d, n, b in functions(cls):
            if n == name:
                self.assertEqual(d, "", name)
                return b
        raise AssertionError(name)

    def test_view_overrides_are_leaf_code_and_guarded(self):
        for name in ("FilterItem", "SortItem"):
            b = self.view_override(name).replace(f"super.{name}(", "")
            for bad in self.FORBIDDEN:
                self.assertNotIn(bad, b, f"{name} calls {bad}")
            self.assertIn("q.EnterHook()", b, name)
            self.assertEqual(b.count("q.EnterHook()"), b.count("q.LeaveHook()"), name)
            self.assertRegex(b, r"!?IsDefined\(q\)", name)

    def test_rows_only_read(self):
        rows = class_body("Vehicles.reds", "public abstract class SSFVehicleRows {")
        for bad in self.FORBIDDEN + ("TogglePlayerFavoriteVehicle", "SetActiveVehicle", "Summon"):
            self.assertNotIn(bad, rows, bad)

    def test_swap_is_idempotent_and_ordered(self):
        swap = body("Vehicles.reds", "SSFSwapVehicleView", "@addMethod(VehiclesManagerPopupGameController)")
        self.assertIn("if IsDefined(current) {", swap)
        self.assertLess(swap.index("view.SetSource(this.m_dataSource);"), swap.index("old.SetSource(null);"))
        self.assertLess(swap.index("this.m_listController.SetSource(view);"), swap.index("old.SetSource(null);"))
        self.assertIn("this.m_dataView = view;", swap)

    def test_setup_is_safe_started_and_guarded(self):
        setup = body("Vehicles.reds", "SetupVirtualList", "@wrapMethod(VehiclesManagerPopupGameController)")
        self.assertLess(setup.index("wrappedMethod();"), setup.index("svc.IsViewActive(SSFViewKind.Vehicles)"))
        self.assertLess(setup.index("svc.IsViewActive("), setup.index("this.SSFSwapVehicleView("))
        self.assertIn("svc.BeginSetup()", setup)
        self.assertIn("svc.EndSetup();", setup)

    def test_on_action_guard_comes_first(self):
        b = body("Vehicles.reds", "OnAction", "@wrapMethod(VehiclesManagerPopupGameController)").strip()
        self.assertTrue(b.startswith("let search: ref<SSFVehicleSearch> = this.ssf_vsearch;"), b)
        self.assertLess(b.index("search.OnPopupAction(action, consumer)"), b.index("wrappedMethod(action, consumer)"))
        self.assertRegex(b, r"return wrappedMethod\(action, consumer\);\s*$")

    def test_typing_swallows_with_consume_and_no_release(self):
        b = body("Vehicles.reds", "OnPopupAction")
        typing = b[b.index("if this.m_state != 0 {"):]
        typing = typing[:typing.index("return true;")]
        self.assertIn("ListenerActionConsumer.DontSendReleaseEvent(consumer);", typing)
        self.assertIn("ListenerActionConsumer.Consume(consumer);", typing)
        self.assertLess(b.index('Equals(name, n"SSFVehicleSearch")'), b.index("if this.m_state != 0 {"))
        for name in ("proceed", "touch_popup", "secondaryAction"):
            self.assertIn(f'Equals(name, n"{name}")', b)

    def test_detach_before_vanilla_cleanup(self):
        b = body("Vehicles.reds", "CleanVirtualList", "@wrapMethod(VehiclesManagerPopupGameController)")
        self.assertLess(b.index("search.Detach();"), b.index("wrappedMethod();"))
        self.assertIn("this.ssf_vsearch = null;", b)

    def test_raw_key_event_is_registered_and_released(self):
        attach = body("Vehicles.reds", "Attach")
        detach = body("Vehicles.reds", "Detach")
        self.assertIn('cs.RegisterCallback(n"Input/Key", this, n"OnKeyInput");', attach)
        self.assertIn('cs.UnregisterCallback(n"Input/Key", this, n"OnKeyInput");', detach)
        self.assertIn("this.StopTimer();", detach)
        self.assertIn("this.m_attached = false;", detach)
        key = body("Vehicles.reds", "OnKeyInput").strip()
        self.assertTrue(key.startswith("if !this.m_attached || !IsDefined(evt) {"), key)

    def test_end_timer_is_bounded(self):
        tick = body("Vehicles.reds", "OnEndTick")
        self.assertIn("this.m_endTicks += 1;", tick)
        self.assertLess(tick.index("SSFVehicleSearch.EndMaxTicks()"), tick.rindex("this.StartTimer("))
        self.assertLess(tick.index("if !this.m_attached || this.m_state != 2 {"), tick.index("this.StartTimer("))
        v = read("Vehicles.reds")
        m = re.search(r"static func EndTick\(\) -> Float = ([0-9.]+);", v)
        self.assertGreaterEqual(float(m.group(1)), 0.05)
        self.assertIn("MaxF(duration, 0.05)", v)

    def test_apply_refuses_while_busy(self):
        for name in ("ApplyFilter", "SetSort"):
            b = body("Vehicles.reds", name)
            self.assertLess(b.index("this.m_query.IsBusy()"), b.index("view.Filter()" if name == "ApplyFilter"
                                                                      else "view.Sort()"))
            self.assertIn("this.m_applying = true;", b)
            self.assertIn("this.m_applying = false;", b)

    def test_no_settings_writes_and_no_cet(self):
        v = code("Vehicles.reds")
        for bad in ("SetValue(", "AcceptChanges(", "SSFStoreRemembered(", "RememberSort(", "RememberMask(",
                    "ImGui", "@replaceMethod", "QueueEvent(", "DelayCallbackNextFrame", "continue;"):
            self.assertNotIn(bad, v, bad)
        # session memory of the sort only (never written to Mod Settings)
        remember = body("Service.reds", "RememberVehicleSort")
        self.assertNotIn("Persist", remember)
        self.assertNotIn("m_memoryDirty", remember)

    def test_no_negative_field_initializers(self):
        v = code("Vehicles.reds")
        self.assertIsNone(re.search(r"(?m)^\s*(public |private |protected )?let \w+: \w+ = -", v))


# ---------------------------------------------------------------- input key

class VehicleInputTests(unittest.TestCase):
    def test_action_in_ui_notifications(self):
        root = ET.parse(INPUT_XML).getroot()
        ctx = [c for c in root.findall("context") if c.get("name") == "UINotifications"]
        self.assertEqual(len(ctx), 1)
        self.assertEqual(ctx[0].get("append"), "true")
        actions = {a.get("name"): a.get("map") for a in ctx[0].findall("action")}
        self.assertEqual(actions, {"SSFVehicleSearch": "SSFVehicleSearch_Button"})
        mapping = [m for m in root.findall("mapping") if m.get("name") == "SSFVehicleSearch_Button"][0]
        self.assertEqual([(b.get("id"), b.get("overridableUI")) for b in mapping.findall("button")],
                         [("IK_Insert", "ssfVehicleSearchKey")])
        self.assertIn("public let ssfVehicleSearchKey: EInputKey = EInputKey.IK_Insert;", read("Settings.reds"))
        self.assertIn('n"SSFVehicleSearch"', read("Vehicles.reds"))

    def test_key_not_used_by_other_mods(self):
        seen = 0
        for path in sorted(glob.glob(os.path.join(MODS, "*", "r6", "input", "*.xml"))):
            if os.path.normpath(path) == os.path.normpath(INPUT_XML):
                continue
            seen += 1
            ids = {b.get("id") for b in ET.parse(path).getroot().iter("button")}
            self.assertNotIn("IK_Insert", ids, path)
        self.assertGreater(seen, 0)

    def test_key_is_not_a_typing_or_popup_key(self):
        insert = 45
        self.assertEqual(R.vehicle_char(insert), "")
        self.assertNotIn(insert, (R.KEY_ENTER, R.KEY_ESCAPE, R.KEY_TAB, R.KEY_UP, R.KEY_DOWN, R.KEY_LEFT,
                                  R.KEY_RIGHT, R.KEY_BACKSPACE, R.KEY_DELETE))


if __name__ == "__main__":
    unittest.main()
