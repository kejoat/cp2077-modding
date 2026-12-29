# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Static "loop audit" of the SSF scripts (issue #20: the game froze, watchdog timeout).

A hung main thread comes from an endless loop, unbounded recursion or a blocking call. These checks scan the
redscript sources for the patterns that can produce one, so a regression fails here instead of in the game:

- every `while` compares against a bound and moves a variable of that comparison in its body;
- the FilterItem / SortItem wraps are leaf code with a re-entrancy guard (no Filter / Sort / refresh / timer /
  Mod Settings call from inside a native filter or sort pass);
- no Mod Settings write inside a settings-changed callback, and the one write path is deferred, guarded and
  reached only from a one-shot delay callback;
- no 0-second or next-frame self-rescheduling;
- safe start: nothing runs in the main menu; adapters attach only after the in-game check.

Run from the repository root:
    python -I -m unittest discover -s mods/ssf/tests
"""

from __future__ import annotations

import os
import re
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.normpath(os.path.join(HERE, "..", "r6", "scripts", "SSF"))


def strip_comments(text: str) -> str:
    return re.sub(r"//[^\n]*", "", text)


def sources() -> dict[str, str]:
    out = {}
    for n in sorted(os.listdir(SCRIPTS)):
        if n.endswith(".reds"):
            with open(os.path.join(SCRIPTS, n), encoding="utf-8") as f:
                out[n] = strip_comments(f.read())
    return out


def block_after(text: str, start: int) -> tuple[int, int]:
    """(open, close) index of the brace block that starts at the first '{' at or after start."""
    open_i = text.index("{", start)
    depth = 0
    in_string = False
    i = open_i
    while i < len(text):
        ch = text[i]
        if in_string:
            if ch == "\\":
                i += 1  # skip the escaped character
            elif ch == '"':
                in_string = False
        elif ch == '"':
            in_string = True  # braces inside string literals (SSFTooltipText.Format) do not count
        elif ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return open_i, i
        i += 1
    raise AssertionError("unbalanced braces")


def functions(text: str) -> list[tuple[str, str, str]]:
    """(decorator line or '', name, body) for every func with a body."""
    out = []
    for m in re.finditer(r"(@\w+\(\w+\)\s*\n\s*)?[^\n;{}]*?\bfunc (\w+)\(", text):
        semi = text.find(";", m.end())
        brace = text.find("{", m.end())
        if brace < 0 or 0 <= semi < brace:
            continue  # expression-bodied (`func X() -> Int32 = 5;`) or a declaration without body
        o, c = block_after(text, m.end())
        out.append(((m.group(1) or "").strip(), m.group(2), text[o + 1:c]))
    return out


def all_functions() -> list[tuple[str, str, str, str]]:
    return [(f, d, n, b) for f, t in sources().items() for d, n, b in functions(t)]


def body_of(file: str, name: str, decorator: str = "") -> str:
    for d, n, b in functions(sources()[file]):
        if n == name and decorator in d:
            return b
    raise AssertionError(f"{file}: func {name} not found")


IDENT = r"[A-Za-z_][\w.]*"


class WhileLoopTests(unittest.TestCase):
    def test_every_while_is_bounded(self):
        found = 0
        for name, text in sources().items():
            for m in re.finditer(r"\bwhile\b(.*?)\{", text, re.S):
                found += 1
                cond = m.group(1).strip()
                where = f"{name}: while {cond}"
                self.assertNotRegex(cond, r"^(true|!?false)$", where)
                compare = re.search(rf"({IDENT})\s*(<=|>=|<|>)\s*", cond)
                self.assertIsNotNone(compare, f"{where}: no bound in the condition")
                o, c = block_after(text, m.start())
                body = text[o + 1:c]
                variables = set(re.findall(rf"({IDENT})\s*(?:<=|>=|<|>)", cond))
                variables |= set(re.findall(rf"(?:<=|>=|<|>)\s*({IDENT})", cond))
                moved = [v for v in variables
                         if re.search(rf"(?<![\w.]){re.escape(v)}\s*(\+=|-=)\s*[1-9]", body)]
                self.assertTrue(moved, f"{where}: no variable of the condition is stepped in the body")
        self.assertGreater(found, 0)

    def test_tokenizer_has_a_hard_step_bound(self):
        body = body_of("Query.reds", "Tokenize")
        self.assertIn("while i < n && steps <= n {", body)
        self.assertIn("steps += 1;", body)

    def test_bit_is_clamped(self):
        body = body_of("Types.reds", "Bit")
        self.assertIn("if index < 0 || index > 30 {", body)

    def test_no_unbounded_constructs(self):
        for name, text in sources().items():
            self.assertNotRegex(text, r"\bwhile\s+true\b", name)
            self.assertNotIn("DelayCallbackNextFrame", text, name)
            if name != "Groups.reds":
                self.assertNotIn("QueueEvent(", text, name)
            self.assertNotIn("RegisterListenerToModifications", text, name)


    def test_group_buttons_run_from_clicks_only(self):
        """0.4.35 (issue #189): the only queued events are the game's two sync events, once per click."""
        text = sources()["Groups.reds"]
        self.assertEqual(re.findall(r"QueueEvent\(([^;]*)\);", text),
                         ["new CodexSyncBackEvent()", "new ShardSyncBackEvent()"])
        self.assertNotIn("@wrapMethod", text)
        calls = {"SSFSetGroups(": ("Pane.reds", "SetAllGroups"), "SetAllGroups(": ("Toolbar.reds", "OnGroupButton"),
                 "SSFSyncGroups(": ("Toolbar.reds", "OnGroupButton"), "OnGroupButton(": ("Groups.reds", "OnRelease")}
        for call, caller in calls.items():
            self.assertEqual({(f, n) for f, d, n, b in all_functions() if "." + call in b}, {caller}, call)
        body = body_of("Pane.reds", "SetAllGroups")
        self.assertLess(body.index("this.IsBusy()"), body.index("this.m_applying = true;"))
        self.assertLess(body.index("this.m_applying = true;"), body.index("list.SSFSetGroups(expand)"))
        self.assertLess(body.index("this.m_applying = false;"), body.index("this.ResetNestedList();"))


class HookReentrancyTests(unittest.TestCase):
    FORBIDDEN_IN_DATA_VIEW_HOOKS = ("Filter(", "Sort(", "SetSortMode(", "ApplyFilter(", "ApplySort(", "Refresh",
                                    "UpdateView", "SetSearch(", "SetFacets(", "ScheduleCount(", "StartTimer(",
                                    "PlayAnimation(", "GetSettings(", "SSFStoreRemembered(", "AcceptChanges(",
                                    "SetValue(", "DelayCallback(")

    # Every wrap that runs inside a native Filter() / Sort() pass (0.2.0: the text lists too).
    DATA_VIEW_HOOKS = (("Pane.reds", "BackpackDataView", "FilterItem"), ("Pane.reds", "BackpackDataView", "SortItem"),
                       ("Crafting.reds", "CraftingDataView", "FilterItem"),
                       # 0.4.9: the crafting / upgrade lists' Type order (issue #64)
                       ("Crafting.reds", "CraftingDataView", "SortItem"),
                       ("Journal.reds", "QuestListVirtualDataView", "FilterItem"),
                       ("Journal.reds", "VirtualNestedListDataView", "FilterItem"),
                       # 0.4.0: the inventory's item chooser
                       ("Chooser.reds", "ItemModeGridView", "FilterItem"),
                       ("Chooser.reds", "ItemModeGridView", "SortItem"))

    def hook(self, name: str) -> str:
        return body_of("Pane.reds", name, "@wrapMethod(BackpackDataView)")

    def test_filter_and_sort_wraps_are_leaf_code(self):
        for file, cls, name in self.DATA_VIEW_HOOKS:
            body = body_of(file, name, f"@wrapMethod({cls})").replace("wrappedMethod(", "")
            for bad in self.FORBIDDEN_IN_DATA_VIEW_HOOKS:
                self.assertNotIn(bad, body, f"{cls}.{name} calls {bad}")

    def test_wraps_are_guarded(self):
        for file, cls, name in self.DATA_VIEW_HOOKS:
            body = body_of(file, name, f"@wrapMethod({cls})")
            self.assertIn("pane.EnterHook()", body, name)
            self.assertEqual(body.count("pane.EnterHook()"), body.count("pane.LeaveHook()"), name)
            # no pane (another screen, SSF off, main menu): vanilla at once
            self.assertRegex(body, r"if !?IsDefined\(pane\)", f"{cls}.{name}")

    # 0.3.0: the cyberware chooser's own data view (overrides, not wraps: SSF swaps the view).
    CYBERWARE_VIEW_HOOKS = ("FilterItem", "SortItem")

    def cyberware_override(self, name: str) -> str:
        return self.view_override("Cyberware.reds", "SSFCyberwareDataView extends ScriptableDataView", name)

    def view_override(self, file: str, decl: str, name: str) -> str:
        text = sources()[file]
        start = text.index(f"public class {decl} {{")
        o, c = block_after(text, start)
        cls = text[o:c]
        for d, n, b in functions(cls):
            if n == name:
                self.assertEqual(d, "", f"{decl}.{name} must be an override, not a wrap")
                return b
        raise AssertionError(f"{decl}.{name} not found")

    # 0.4.0: SSF's own views for the wardrobe and the messages (swapped in like the cyberware one).
    SWAPPED_VIEWS = (("Wardrobe.reds", "SSFWardrobeDataView extends WardrobeItemGridView"),
                     ("Messages.reds", "SSFMessagesDataView extends SimpleMessengerContactDataView"))

    def test_swapped_view_hooks_are_leaf_code_and_guarded(self):
        for file, decl in self.SWAPPED_VIEWS:
            for name in ("FilterItem", "SortItem"):
                body = self.view_override(file, decl, name).replace(f"super.{name}(", "")
                for bad in self.FORBIDDEN_IN_DATA_VIEW_HOOKS:
                    self.assertNotIn(bad, body, f"{decl}.{name} calls {bad}")
                self.assertIn("pane.EnterHook()", body, f"{decl}.{name}")
                self.assertEqual(body.count("pane.EnterHook()"), body.count("pane.LeaveHook()"), f"{decl}.{name}")
                self.assertRegex(body, r"if !?IsDefined\(pane\)", f"{decl}.{name}")
                # the pane's own sort id is never touched from a pass
                self.assertNotIn("SetSortId(", body, f"{decl}.{name}")

    def test_view_swaps_are_idempotent_and_ordered(self):
        for file, cls, source in (("Wardrobe.reds", "WardrobeSetEditorUIController", "this.m_itemGridDataSource"),
                                  ("Messages.reds", "SimpleMessengerContactsVirtualListController",
                                   "this.m_dataSource")):
            swap = body_of(file, "SSFSwapDataView", f"@addMethod({cls})")
            self.assertIn("if IsDefined(current) {", swap, cls)
            self.assertLess(swap.index(f"view.SetSource({source});"), swap.index("old.SetSource(null);"), cls)
            self.assertIn("SetSource(view);", swap, cls)

    def test_message_rows_only_read(self):
        text = sources()["Messages.reds"]
        start = text.index("public abstract class SSFMessageRows {")
        o, c = block_after(text, start)
        rows = text[o:c]
        for bad in ("Filter(", "Sort(", "SetSortMode(", "StartTimer(", "GetSettings(", "AcceptChanges(",
                    "DelayCallback(", "SetEntryVisited", "ChangeEntryState", "Reset("):
            self.assertNotIn(bad, rows, bad)
        self.assertIn("Min(ArraySize(entries), SSFMessageRows.MaxEntries())", rows)
        callers = sorted({(f, n) for f, d, n, b in all_functions() if "SSFMessageRows.Get(" in b})
        self.assertEqual(callers, [("Messages.reds", "SortItem"), ("Pane.reds", "AcceptMessage")])

    def test_data_rows_only_read(self):
        body = body_of("Row.reds", "BuildFromData")
        for bad in ("Filter(", "Sort(", "SetSortMode(", "StartTimer(", "GetSettings(", "Reset(", "SetGameItemData",
                    "SetSortData", "AcceptChanges("):
            self.assertNotIn(bad, body, bad)

    def test_chooser_close_detaches_after_vanilla(self):
        body = body_of("Chooser.reds", "RequestClose", "@wrapMethod(InventoryItemModeLogicController)")
        self.assertLess(body.index("wrappedMethod();"), body.index("svc.DetachOwner(owner, true);"))
        setup = body_of("Chooser.reds", "SetupMode", "@wrapMethod(InventoryItemModeLogicController)")
        self.assertLess(setup.index("wrappedMethod(displayData"), setup.index("svc.IsViewActive("))

    def test_cyberware_view_hooks_are_leaf_code_and_guarded(self):
        for name in self.CYBERWARE_VIEW_HOOKS:
            body = self.cyberware_override(name).replace(f"super.{name}(", "")
            for bad in self.FORBIDDEN_IN_DATA_VIEW_HOOKS:
                self.assertNotIn(bad, body, f"SSFCyberwareDataView.{name} calls {bad}")
            self.assertIn("pane.EnterHook()", body, name)
            self.assertEqual(body.count("pane.EnterHook()"), body.count("pane.LeaveHook()"), name)
            self.assertRegex(body, r"if !?IsDefined\(pane\)", name)

    def test_cyberware_rows_only_read(self):
        text = sources()["Cyberware.reds"]
        start = text.index("public abstract class SSFCyberwareRows {")
        o, c = block_after(text, start)
        rows = text[o:c]
        for bad in ("Filter(", "Sort(", "SetSortMode(", "StartTimer(", "GetSettings(", "AcceptChanges(",
                    "DelayCallback(", "SetIsEquippable", "EquipCyberware", "UnequipCyberware", "Reset("):
            self.assertNotIn(bad, rows, bad)
        callers = sorted({(f, n) for f, d, n, b in all_functions() if "SSFCyberwareRows.Get(" in b})
        self.assertEqual(callers, [("Cyberware.reds", "SortItem"), ("Pane.reds", "AcceptCyberware")])

    def test_cyberware_view_swap_and_sort(self):
        swap = body_of("Cyberware.reds", "SSFSwapDataView", "@addMethod(RipperdocInventoryController)")
        self.assertIn("if IsDefined(current) {", swap)  # idempotent
        self.assertLess(swap.index("view.SetSource(this.m_backpackItemsDataSource);"),
                        swap.index("this.m_virtualGrid.SetSource(view);"))
        sort = body_of("Pane.reds", "ApplyCyberwareSort")
        busy = sort.index("this.IsBusy()")
        for call in ("view.EnableSorting()", "view.Sort()", "source.Reset(items)"):
            self.assertLess(busy, sort.index(call), call)
        self.assertIn("this.m_applying = true;", sort)
        self.assertIn("this.m_applying = false;", sort)
        show = body_of("Cyberware.reds", "ShowArea", "@wrapMethod(RipperdocInventoryController)")
        self.assertLess(show.index("wrappedMethod(playerItems, forSale, area);"), show.index("pane.ApplySort();"))
        # 0.4.19 (issue #89): the owned-cyberware rule runs on vanilla's arrays before the grid gets them
        self.assertLess(show.index("SSFOwnedCyberware.Filter(vendorItems, area)"),
                        show.index("wrappedMethod(playerItems, forSale, area);"))
        self.assertIn("if !IsDefined(pane) {", show)

    def test_nested_level_pass_only_reads(self):
        body = body_of("Journal.reds", "SSFCollectLevels", "@addMethod(VirtualNestedListDataView)")
        for bad in self.FORBIDDEN_IN_DATA_VIEW_HOOKS:
            self.assertNotIn(bad, body, bad)
        self.assertIn("if pane.LevelsValid(size, first) {", body)
        callers = [(f, n) for f, d, n, b in all_functions() if "SSFCollectLevels(" in b and n != "SSFCollectLevels"]
        self.assertEqual(callers, [("Journal.reds", "FilterItem")])

    def test_text_rows_only_read(self):
        text = sources()["TextRows.reds"]
        for bad in ("Filter(", "Sort(", "SetSortMode(", "StartTimer(", "GetSettings(", "AcceptChanges(",
                    "DelayCallback("):
            self.assertNotIn(bad, text, bad)

    def test_sort_list_placement_only_from_click_wraps(self):
        callers = sorted((f, n) for f, d, n, b in all_functions() if "SSFPlaceUnder(" in b and n != "SSFPlaceUnder")
        self.assertEqual(callers, [("Backpack.reds", "OnSortingButtonClicked"),
                                   ("Chooser.reds", "OnSortingButtonClicked"),
                                   ("Crafting.reds", "OnSortingButtonClicked"),
                                   ("Vendor.reds", "SSFPlaceSortList"),
                                   ("Wardrobe.reds", "OnSortingButtonClicked")])
        for file, name in (("Backpack.reds", "OnSortingButtonClicked"), ("Crafting.reds", "OnSortingButtonClicked")):
            body = body_of(file, name)
            self.assertLess(body.index("wrappedMethod(evt)"), body.index("SSFPlaceUnder("), file)
            self.assertIn("ssf_pane", body, file)
        for file in ("Chooser.reds", "Wardrobe.reds"):
            body = body_of(file, "OnSortingButtonClicked")
            self.assertLess(body.index("wrappedMethod(evt)"), body.index("SSFPlaceUnder("), file)
            self.assertRegex(body, r"if IsDefined\(this\.SSF\w*Pane\(\)\)", file)
        for name in ("OnPlayerSortingButtonClicked", "OnVendorSortingButtonClicked"):
            body = body_of("Vendor.reds", name)
            self.assertLess(body.index("wrappedMethod(evt)"), body.index("this.SSFPlaceSortList("), name)
            self.assertIn("ssf_pane", body, name)

    def test_apply_refuses_while_busy(self):
        for name in ("ApplyGridSort", "ApplyOwnSort"):
            body = body_of("Pane.reds", name)
            busy = body.index("this.IsBusy()")
            call = body.index("view.SetSortMode(" if name == "ApplyGridSort" else "view.Sort()")
            self.assertLess(busy, call, name)
            self.assertIn("this.m_applying = true;", body, name)
            self.assertIn("this.m_applying = false;", body, name)
        for name in ("ApplyFilter", "ApplySort"):
            body = body_of("Pane.reds", name)
            busy = body.index("this.IsBusy()")
            call = body.index("view.Filter()" if name == "ApplyFilter" else "view.SetSortMode(")
            self.assertLess(busy, call, name)
            self.assertIn("this.m_applying = true;", body, name)
            self.assertIn("this.m_applying = false;", body, name)

    def test_row_builder_only_reads(self):
        text = sources()["Row.reds"]
        for bad in ("Filter(", "Sort(", "SetSortMode(", "StartTimer(", "GetSettings(", "AcceptChanges("):
            self.assertNotIn(bad, text, bad)

    def test_setup_wraps_are_guarded(self):
        for file, cls, name in (("Backpack.reds", "BackpackMainGameController", "SetupDropdown"),
                                ("Vendor.reds", "FullscreenVendorGameController", "SetupDropdown"),
                                ("Crafting.reds", "CraftingMainLogicController", "Init"),
                                ("Journal.reds", "questLogGameController", "OnInitialize"),
                                ("Journal.reds", "CodexGameController", "OnPlayerAttach"),
                                ("Journal.reds", "ShardsMenuGameController", "OnPlayerAttach"),
                                ("Cyberware.reds", "RipperDocGameController", "Init"),
                                ("Chooser.reds", "InventoryItemModeLogicController", "SetupMode"),
                                ("Chooser.reds", "gameuiInventoryGameController", "UpdateDropdownContext"),
                                ("Wardrobe.reds", "WardrobeSetEditorUIController", "Initialize"),
                                ("Messages.reds", "MessengerGameController", "OnPlayerAttach")):
            body = body_of(file, name, f"@wrapMethod({cls})")
            self.assertIn("svc.BeginSetup()", body, f"{cls}.{name}")
            self.assertIn("svc.EndSetup();", body, f"{cls}.{name}")

    def test_every_screen_detaches_on_close(self):
        for file, cls in (("Backpack.reds", "BackpackMainGameController"),
                          ("Vendor.reds", "FullscreenVendorGameController"),
                          ("Crafting.reds", "CraftingMainGameController"),
                          ("Journal.reds", "questLogGameController"), ("Journal.reds", "CodexGameController"),
                          ("Journal.reds", "ShardsMenuGameController"),
                          ("Cyberware.reds", "RipperDocGameController"),
                          ("Chooser.reds", "gameuiInventoryGameController"),
                          ("Wardrobe.reds", "WardrobeUIGameController"),
                          ("Messages.reds", "MessengerGameController")):
            body = body_of(file, "OnUninitialize", f"@wrapMethod({cls})")
            self.assertLess(body.index("svc.DetachOwner(this, false);"), body.index("return wrappedMethod();"), cls)

    def test_new_input_guards_come_first(self):
        for file, cls, name in (("Crafting.reds", "CraftingMainGameController", "OnSubMenuRelease"),
                                ("Crafting.reds", "CraftingMainLogicController", "OnPressSelectedItem"),
                                ("Crafting.reds", "CraftingMainLogicController", "OnHoldSelectedItem"),
                                ("Journal.reds", "questLogGameController", "OnReleaseInput"),
                                ("Journal.reds", "SimpleQuestListItemController", "OnPress"),
                                ("Journal.reds", "ShardsMenuGameController", "OnButtonRelease"),
                                # 0.3.0: cyberware screen
                                ("Cyberware.reds", "RipperDocGameController", "OnSlotClick"),
                                ("Cyberware.reds", "RipperDocGameController", "OnPreviewCyberwareClick"),
                                ("Cyberware.reds", "RipperDocGameController", "OnEquipmentSlotClick"),
                                ("Cyberware.reds", "RipperDocGameController", "OnReleaseInput"),
                                ("Cyberware.reds", "RipperDocGameController", "OnBack"),
                                ("Cyberware.reds", "RipperdocSelectorController", "OnReleaseInput"),
                                ("Cyberware.reds", "InventoryItemDisplayController", "OnDisplayClicked"),
                                # 0.4.9: the focus key on the tiles' press and hold (issue #42)
                                ("Cyberware.reds", "InventoryItemDisplayController", "OnDisplayPressed"),
                                ("Cyberware.reds", "InventoryItemDisplayController", "OnDisplayHold"),
                                # 0.4.0: item chooser, wardrobe, messages
                                ("Chooser.reds", "InventoryItemModeLogicController", "OnItemDisplayClick"),
                                ("Chooser.reds", "InventoryItemModeLogicController", "OnItemDisplayHold"),
                                ("Chooser.reds", "InventoryItemModeLogicController", "OnItemInventoryHold"),
                                ("Chooser.reds", "InventoryItemModeLogicController", "OnPostOnRelease"),
                                ("Chooser.reds", "InventoryItemModeLogicController", "OnFilterHotkeyPressed"),
                                ("Chooser.reds", "InventoryItemModeLogicController", "OnItemChooserUnequipItem"),
                                ("Chooser.reds", "InventoryItemModeLogicController", "OnItemChooserUnequipMod"),
                                ("Chooser.reds", "InventoryItemModeLogicController", "OnItemChooserUnequipVisuals"),
                                ("Chooser.reds", "gameuiInventoryGameController", "OnBack"),
                                ("Chooser.reds", "gameuiInventoryGameController", "OnItemDisplayHold"),
                                ("Chooser.reds", "gameuiInventoryGameController", "OnInventoryHold"),
                                ("Wardrobe.reds", "WardrobeSetEditorUIController", "OnEquipmentClick"),
                                ("Wardrobe.reds", "WardrobeUIGameController", "OnSetClick"),
                                ("Wardrobe.reds", "WardrobeUIGameController", "OnBack"),
                                ("Messages.reds", "MessengerGameController", "OnBack"),
                                ("Messages.reds", "MessengerDialogViewController", "OnPlayerReplyActivated")):
            body = body_of(file, name, f"@wrapMethod({cls})").strip()
            self.assertRegex(body, r"^if SSFGuard(Pointer|Press|Item|Hotkey|Activate|TileRelease|FocusKey)\(", f"{cls}.{name}")
            # the guard returns at once; otherwise vanilla (and other mods' wraps) run unchanged
            self.assertRegex(body, r"(return )?wrappedMethod\([\w, ]*\);\s*$", f"{cls}.{name}")

    def test_search_is_not_nested(self):
        body = body_of("Toolbar.reds", "ApplySearch")
        self.assertIn("this.m_applyingSearch", body)

    def test_guards_have_a_fast_path(self):
        for name in ("SwallowPointer", "SwallowItemAction", "SwallowHotkey", "SwallowActivation"):
            body = body_of("Service.reds", name).strip()
            self.assertTrue(body.startswith("if this.GuardIdle() {"), name)
        idle = body_of("Service.reds", "GuardIdle")
        self.assertIn("this.m_inGuard", idle)
        self.assertIn("ArraySize(this.m_toolbars) == 0", idle)


class SettingsWriteTests(unittest.TestCase):
    WRITES = ("SetValue(", "AcceptChanges(", "SSFStoreRemembered(", "RestoreDefaults(", "RejectChanges(")

    def test_no_write_in_settings_callbacks(self):
        for file, deco, name, body in all_functions():
            if name.startswith("OnModSettingsChange") or name.startswith("OnModVariableChange"):
                for w in self.WRITES:
                    self.assertNotIn(w, body, f"{file}: {name} writes settings ({w})")

    def test_writes_only_in_the_one_path(self):
        allowed = {("Settings.reds", "SSFStoreRemembered"), ("Service.reds", "PersistMemory")}
        for file, deco, name, body in all_functions():
            for w in self.WRITES:
                if w in body:
                    self.assertIn((file, name), allowed, f"{file}: {name} calls {w}")

    def test_persist_is_deferred_and_guarded(self):
        persist = body_of("Service.reds", "PersistMemory")
        self.assertIn("this.m_persisting", persist)
        self.assertLess(persist.index("this.m_persisting = true;"), persist.index("SSFStoreRemembered("))
        callers = [(f, n) for f, d, n, b in all_functions() if re.search(r"\bPersistMemory\(\)", b)]
        self.assertEqual(callers, [("Service.reds", "PersistFromDelay")])
        delay_callers = [(f, n) for f, d, n, b in all_functions() if "PersistFromDelay()" in b]
        self.assertEqual(delay_callers, [("Service.reds", "Call")])
        request = body_of("Service.reds", "RequestPersist")
        self.assertIn("this.m_persistPending", request)
        self.assertIn("SSFService.PersistDelay()", request)
        detach = body_of("Service.reds", "DetachOwner")
        self.assertNotIn("PersistMemory", detach)

    def test_compare_before_write(self):
        body = body_of("Settings.reds", "SSFStoreRemembered", "")
        self.assertLess(body.index("NotEquals(sv.GetValue(), value)"), body.index("sv.SetValue(value)"))
        self.assertIn("if changed {", body)


class TimerTests(unittest.TestCase):
    CONSTANTS = {"SSFToolbar.CountPoll()": ("Toolbar.reds", "CountPoll"),
                 "SSFService.PersistDelay()": ("Service.reds", "PersistDelay"),
                 # 0.4.6: the focus key window tick (bounded by SSFFocusWindow.MaxTicks, test_ssf.py)
                 "SSFFocusWindow.Tick()": ("Types.reds", "Tick"),
                 # 0.4.9: the focus key window opened by a guard hook (one shot, issue #42)
                 "SSFService.FocusOpenDelay()": ("Service.reds", "FocusOpenDelay"),
                 # 0.4.10: the backpack's pill <-> burger refilter (one shot, issue #71)
                 "SSFToolbar.RefilterDelay()": ("Toolbar.reds", "RefilterDelay"),
                 # 0.4.36: the accordion list's keys after typing (one shot, issue #191)
                 "SSFAccordion.KeysDelay()": ("Accordion.reds", "KeysDelay"),
                 # 0.4.17: the debug log's tooltip geometry line (one shot per hover, debug log only, issue #73)
                 "SSFTipGeomCallback.Delay()": ("Journal.reds", "Delay"),
                 # 0.4.28: the tutorial frame check (one shot per shown frame, issue #170)
                 "SSFTutorialFrameCheck.Delay()": ("Tutorial.reds", "Delay")}

    def constant(self, expr: str) -> float:
        file, name = self.CONSTANTS[expr]
        m = re.search(rf"static func {name}\(\) -> Float = ([0-9.]+);", sources()[file])
        self.assertIsNotNone(m, expr)
        return float(m.group(1))

    @staticmethod
    def call_args(text: str, open_paren: int) -> list[str]:
        """Top-level arguments of the call whose '(' is at open_paren."""
        args, depth, start = [], 0, open_paren + 1
        for i in range(open_paren, len(text)):
            ch = text[i]
            if ch in "(<":
                depth += 1
            elif ch in ")>":
                depth -= 1
                if depth == 0:
                    args.append(text[start:i].strip())
                    return args
            elif ch == "," and depth == 1:
                args.append(text[start:i].strip())
                start = i + 1
        raise AssertionError("unbalanced call")

    def test_no_zero_delay(self):
        seen = 0
        for name, text in sources().items():
            for m in re.finditer(r"\b(?:StartTimer|DelayCallback)\(", text):
                args = self.call_args(text, m.end() - 1)
                if len(args) < 2 or args[0].startswith("target:") or args[0].startswith("delayCallback:"):
                    continue  # a declaration, not a call
                seen += 1
                expr = args[1]
                if expr in self.CONSTANTS:
                    value = self.constant(expr)
                elif re.fullmatch(r"[0-9.]+", expr):
                    value = float(expr)
                elif expr == "Cast<Float>(delay) / 1000.0":
                    value = 0.05  # debounce: only reached in the `delay > 0` branch (step 50 ms)
                    self.assertIn("if delay <= 0 {", text)
                elif expr == "duration":
                    continue  # the helper itself (clamped below)
                else:
                    self.fail(f"{name}: unknown timer duration {expr}")
                self.assertGreaterEqual(value, 0.05, f"{name}: {expr}")
        self.assertGreaterEqual(seen, 4)
        self.assertIn("MaxF(duration, 0.001)", sources()["Toolbar.reds"])

    def test_self_rescheduling_poll_is_slow_and_stops(self):
        body = body_of("Toolbar.reds", "OnCountDone")
        self.assertIn("this.ScheduleCount();", body)
        self.assertLess(body.index("if !this.m_attached {"), body.index("this.ScheduleCount();"))
        self.assertGreaterEqual(self.constant("SSFToolbar.CountPoll()"), 0.1)
        schedule = body_of("Toolbar.reds", "ScheduleCount")
        self.assertIn("this.m_countPending || !this.m_attached", schedule)


class SafeStartTests(unittest.TestCase):
    def test_service_load_does_nothing(self):
        self.assertEqual(body_of("Service.reds", "OnLoad").strip(), "")

    def test_in_game_check(self):
        body = body_of("Service.reds", "InGame")
        self.assertIn("GameInstance.IsValid(game)", body)
        self.assertIn("GetLocalPlayerMainGameObject()", body)
        self.assertIn("SSFSafeStart.InGame()", body_of("Service.reds", "Arm"))
        active = body_of("Service.reds", "IsViewActive").strip()
        self.assertTrue(active.startswith("if !this.Arm() {"))
        settings = body_of("Service.reds", "GetSettings")
        self.assertLess(settings.index("SSFSafeStart.InGame()"), settings.index("SSFSettings.Create()"))

    def test_panes_attach_only_after_the_check(self):
        seen = 0
        for file, deco, name, body in all_functions():
            m = re.search(r"SSFPane\.Create\w*\(", body)
            if m:
                seen += 1
                self.assertIn("IsViewActive(", body, f"{file}: {name}")
                self.assertLess(body.index("IsViewActive("), m.start(), f"{file}: {name}")
        self.assertGreaterEqual(seen, 6)

    def test_global_label_wraps_wait_for_arming(self):
        for cls, name in (("DropdownElementController", "Setup"), ("DropdownButtonController", "SetData")):
            body = body_of("SortMenu.reds", name, f"@wrapMethod({cls})")
            self.assertLess(body.index("svc.IsArmed()"), body.index("SSFSortMenu.IdOf("), cls)
        self.assertIn("PeekSettings()", body_of("SortMenu.reds", "Label"))



class DebugLogRateTests(unittest.TestCase):
    """0.4.5: a held key raised one blocked-input event per frame; the debug log coalesces the repeats."""

    def test_blocked_input_is_coalesced(self):
        self.assertIn("this.DebugBlocked(where)", body_of("Service.reds", "SwallowPointer"))
        self.assertNotIn('SSFDebug("blocked input in " + where)', body_of("Service.reds", "SwallowPointer"))
        body = body_of("Service.reds", "DebugBlocked")
        self.assertIn("this.m_blockedRepeats < 100", body)
        self.assertLess(body.index("this.m_blockedRepeats += 1"), body.index("SSFDebug("))


if __name__ == "__main__":
    unittest.main()
