# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Thread-safety audit of the cyberpsycho scripts (issue #19).

The game runs entity events, attaches, effectors, stat pool and blackboard listeners, quest fact listeners and
script tasks on its worker threads, several at once. A hook that grows a script list or replaces a reference field
of a shared object from there can corrupt the game's heap (better-hacking crash dumps of 2026-12-13). Rule: such
hooks only read plain values and post a new DelaySystem callback per event; shared state is written only in those
callbacks. These static checks keep it that way:
- the healing hooks (item action completion, hotkey change), the regeneration effector hooks and the player's
  spawn event only read and post a `CPHandoffCallback` (Handoff.reds);
- the healing state (charges, effector list, regeneration modifier) changes only from that callback; the end of a
  regeneration runs vanilla first and sets the other regeneration again in the callback;
- v0.1.7 quickslots: the new hooks are ink controllers only (UI = game thread); the slot state changes only from
  the input listener, the menu key handlers and the tick; the Mod Settings row is written only from the tick.
- v0.2.0 Quick Access: the inventory hooks are ink controllers or the inventory's UI data manager (UI = game
  thread); the display hook only reads; the slot changes only from the chooser's pick / unequip and the cell's
  unequip key; the heal packages and the container item change only in the healing state (input listener, tick).
- v0.1.8 screen effects: the effector and status-effect VFX hooks only read the settings and post a new delay
  callback; the TweakDB flat and running overlays are changed only from the tick.
- v0.2.2 arm switching: the two equipment-data hooks (GetActiveMeleeWare, GetWeaponSlotItem) only read and change
  their return value; a key-4 switch posts a Handoff callback for the name message. The own key's waiting draw is
  written only by the input listener and the tick.
- v0.2.6: the new Cyberware screen hooks (empty-cell tooltip, cell look, the watcher's redraw) are ink controllers
  (UI = game thread) and change widgets only; the Optical Camo end runs from the input listener like its start.
- v0.2.7: the Black Lace flash runs in the existing status-effect VFX hook (reads the setting, starts the vanilla
  effect event, posts a new delay callback); the Optical Camo start with partial charge runs from the input listener,
  its drain-to-empty end and lock from the tick; the ability cells' key label is set by the ink controller wraps.
- v0.2.8: the HUD cells during Berserk and the chooser's Food button are ink controllers / the item list's data view
  (UI = game thread) and change widgets or their return value only. The Black Lace hooks run in the consumable state
  machine and a perk prereq listener (possibly workers): they read records, the player's state and a blackboard and
  do what vanilla does at that place (the animation feature, the item's own action); the container item is set only
  by the healing state (input listener, tick).

Run from the repository root:
    python -I -m unittest discover -s mods/cyberpsycho/tests
"""

from __future__ import annotations

import os
import re
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.normpath(os.path.join(HERE, "..", "r6", "scripts", "Cyberpsycho"))


def strip_comments(text: str) -> str:
    text = re.sub(r'"(?:[^"\\]|\\.)*"', '""', text)  # string literals may contain "//"
    return re.sub(r"//[^\n]*", "", text)


def sources() -> dict[str, str]:
    out = {}
    for n in sorted(os.listdir(SCRIPTS)):
        if n.endswith(".reds"):
            with open(os.path.join(SCRIPTS, n), encoding="utf-8") as f:
                out[n] = strip_comments(f.read())
    return out


def block_after(text: str, start: int) -> tuple[int, int]:
    open_i = text.index("{", start)
    depth = 0
    for i in range(open_i, len(text)):
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0:
                return open_i, i
    raise AssertionError("unbalanced braces")


def functions(text: str) -> list[tuple[str, str, str]]:
    """(decorator line or '', name, body) for every func with a body."""
    out = []
    for m in re.finditer(r"(@\w+\(\w+\)\s*\n\s*)?[^\n;{}]*?\bfunc (\w+)\(", text):
        semi = text.find(";", m.end())
        brace = text.find("{", m.end())
        if brace < 0 or 0 <= semi < brace:
            continue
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


def wrap_body(file: str, cls: str, name: str) -> str:
    return body_of(file, name, f"@wrapMethod({cls})")


def callers(pattern: str) -> set[str]:
    rx = re.compile(pattern)
    return {n for f, d, n, b in all_functions() if rx.search(b)}


# A write that allocates or frees on a shared object: list changes on a field, or assigning a field of the system.
SHARED_WRITE = re.compile(r"\bArray(Push|Erase|Clear|Resize|Insert|Remove)\((this|sys|system|service)\.")


class HandoffTests(unittest.TestCase):
    def test_hand_over_is_a_new_callback_per_event(self):
        make = body_of("Handoff.reds", "CPHandoff")
        self.assertIn("new CPHandoffCallback()", make)
        self.assertIn("DelayCallbackNextFrame(", make + body_of("Handoff.reds", "CPPost"))

    def test_worker_hooks_only_hand_over(self):
        for file, cls, name, must in WORKER_HOOKS:
            body = wrap_body(file, cls, name) if cls else body_of(file, name)
            where = f"{file}: {cls}.{name}"
            self.assertIn(must, body, where)
            self.assertIsNone(SHARED_WRITE.search(body), where)
            for bad in FORBIDDEN_IN_HOOKS:
                self.assertNotIn(bad, body, f"{where} calls {bad}")

    def test_entry_points_only_from_the_hand_over(self):
        for pattern, allowed in ENTRY.items():
            found = callers(pattern)
            self.assertTrue(found, pattern)
            self.assertLessEqual(found, allowed, pattern)

    def test_no_new_syntax(self):
        for name, text in sources().items():
            self.assertIsNone(re.search(r"\bcontinue\s*;", text), f"{name}: continue is redscript 1.0-only")

WORKER_HOOKS = (
    ("Healing.reds", "UseHealChargeAction", "CompleteAction", "CPHandOp.HealUsed"),
    ("Healing.reds", "UseAction", "StartAction", "CPHandOp.HealUsed"),
    ("Healing.reds", "EquipmentSystemPlayerData", "AssignItemToHotkey", "CPHandOp.HotkeyChanged"),
    ("Healing.reds", "ModifyStatPoolModifierEffector", "ActionOn", "CPHandOp.RegenOn"),
    ("Healing.reds", "ModifyStatPoolModifierEffector", "RevertPoolModifier", "CPHandOp.RegenOff"),
    ("Healing.reds", "RemoveStatusEffectsEffector", "ProcessAction", "healNoCancel"),
    ("System.reds", "PlayerPuppet", "OnMakePlayerVisibleAfterSpawn", "CPHandOp.PlayerReady"),
    # v0.3.0 (issue #99): V's kills are a stress moment for the cyberpsychosis roll
    ("Psychosis.reds", "ScriptedPuppet", "OnKillRewardEvent", "CPHandOp.Kill"),
)
FORBIDDEN_IN_HOOKS = ("GetHealing()", "sys.OnPlayerReady", "RequestSettingModifierWithRecord", "Settings.Create(")
ENTRY = {r"\.OnHealUsed\(": {"CPRunHandoff"}, r"\.OnHealHotkeyChanged\(": {"CPRunHandoff"},
         r"\.PushRegenEffector\(": {"CPRunHandoff"}, r"\.OnRegenReverted\(": {"CPRunHandoff"},
         r"\bsys\.OnPlayerReady\(": {"CPRunHandoff"}, r"\.OnKill\(": {"CPRunHandoff"}}


class FaceAndScreenTests(unittest.TestCase):
    """v0.1.6. The face hooks run wherever the equipment system runs (requests, load, the screen); they only
    read facts and records and change a parameter or the slot array being built. The own fact is written
    only from the tick. The screen hooks run on the UI thread and only touch widgets."""

    def test_face_hooks_only_read(self):
        for cls, name in (("EquipmentSystemPlayerData", "IsSlotLocked"),
                          ("EquipmentSystemPlayerData", "InitializeEquipSlotsFromRecords"),
                          ("EquipmentSystemPlayerData", "EquipItem"),
                          ("CyberwareInventoryMiniGrid", "GetSlotToEquipe")):
            body = wrap_body("Face.reds", cls, name)
            self.assertIsNone(SHARED_WRITE.search(body), name)
            for bad in ("SetFact(", "CPLog(", "CPDebug(", "CPToast(", "CPGetSettings(", "GetSettings()"):
                self.assertNotIn(bad, body, f"{name} calls {bad}")

    def test_own_fact_written_only_from_the_tick(self):
        self.assertEqual(callers(r"SetFact\(CPFace\.OwnFact\(\)"), {"Apply"})
        self.assertEqual(callers(r"CPFace\.Apply\("), {"TryApplySlots"})

    def test_screen_touches_no_game_state(self):
        text = sources()["Screen.reds"]
        for bad in ("SetFact(", "QueueRequest(", "EquipItem(", "UnequipItem(", "AddItemToSlot(", "SetVariant("):
            self.assertNotIn(bad, text)


# Ink game controllers and their logic controllers: hooks there run on the UI (game) thread (dev-notes audit).
UI_HOOK_CLASSES = {"RipperDocGameController", "CyberwareInventoryMiniGrid", "QuickhacksListGameController",
                   "HotkeysWidgetController", "BackpackMainGameController", "RipperdocMetersCapacity",
                   "RipperdocMetersArmor", "ChargedHotkeyItemCyberwareController",
                   # v0.2.0 Quick Access: the inventory screen, its item mode and its UI data manager
                   "gameuiInventoryGameController", "InventoryItemModeLogicController", "InventoryDataManagerV2",
                   # v0.2.1: the inventory's gear cell (icon / name of our cells)
                   "InventoryWeaponDisplayController",
                   # v0.2.4: every item display (ink logic controller): the empty-cell icon of our cells
                   "InventoryItemDisplayController",
                   # v0.2.8: the HUD hotkey cells (Berserk), the chooser's filter buttons and its item list's data view
                   "ChargedHotkeyItemConsumableController", "ChargedHotkeyItemGadgetController", "GenericHotkeyController",
                   "BackpackFilterButtonController", "ItemModeGridView"}
# v0.2.12 (issue #89): the ripperdoc's stock list (built from the ripperdoc screen, UI = game thread; changes only
# its own result and the vendor NPC's inventory) and the sale (market system request: only reads and hands over).
RIPPERDOC_STOCK_HOOKS = {("Vendor", "GetCyberwareForSale"), ("Vendor", "SellItemsToVendor")}
# v0.2.14 (issue #91): the Trade tab's list (vendor UI, game thread); it adds the booster stacks to the stock the way
# vanilla builds it (CreateStacksFromVendorItem) and remembers the vendor in the per-save seed list.
RIPPERDOC_BOOSTER_HOOKS = {("Vendor", "GetItemsForSale")}
# Equipment data hooks that only read and change the slot array being built (FaceAndScreenTests).
FACE_HOOKS = {("EquipmentSystemPlayerData", "IsSlotLocked"), ("EquipmentSystemPlayerData", "InitializeEquipSlotsFromRecords"),
              ("EquipmentSystemPlayerData", "EquipItem")}


# v0.1.7 Berserk with ranged weapons: hooks that may run on a worker (the status-effect event) or in equipment
# requests; they only read (settings, status effects into a local array) and change their own return value.
READ_ONLY_HOOKS = {("PlayerGameplayRestrictions", "RequestMeleeWeapon"),
                   ("EquipmentSystemPlayerData", "CheckWeaponAgainstGameplayRestrictions"),
                   ("QuickSlotsManager", "ChooseWeaponsWheel")}
# v0.2.7 (issue #40) healing items and grenades during Berserk: the hotkey restriction check and the state machine's
# left-hand check run in the state machine, equipment requests and UI (possibly workers); read-only, own return value.
BERSERK_ITEM_HOOKS = {("PlayerGameplayRestrictions", "IsHotkeyRestricted"), ("DefaultTransition", "IsUsingLeftHandAllowed")}
# v0.2.1 crosshair during Berserk: vanilla pops the Berserk HUD context from the status-effect event (possibly a
# worker). The hook only reads the system's flag and skips the pop; the flag is written only from the tick.
BERSERK_HUD_HOOKS = {("UISystem", "PopGameContext")}
# v0.2.8 (issue #60): the HUD cells during Berserk (ink controllers, UI thread): widgets and the cell state only.
BERSERK_CELL_HOOKS = {("HotkeysWidgetController", "HandleBerserkActive"),
                      ("ChargedHotkeyItemConsumableController", "UpdateCurrentItem"),
                      ("ChargedHotkeyItemGadgetController", "UpdateCurrentItem"),
                      ("GenericHotkeyController", "IsAllowedByGameplay")}
# v0.2.8 (issue #59): Black Lace with the inhaler animation. The consumable state machine (possibly a worker) and the
# perk prereq's blackboard listener: read records, the player's state and a blackboard; set the animation feature or
# run the item's own Consume action exactly where vanilla runs UseHealCharge; never touch the mod's state.
BLACK_LACE_HOOKS = {("ItemActionsHelper", "UseHealCharge"), ("ConsumableTransitions", "ChangeConsumableAnimFeature"),
                    ("StartedUsingHealingItemOrCyberwarePrereqState", "OnStateUpdate")}


# v0.1.8 screen effects: the Overclock effector and the status-effect VFX start (effector / status-effect event,
# possibly a worker thread). They only read the settings, start or skip the vanilla effect event and post a new
# delay callback; the TweakDB write and breaking a running overlay happen only from the tick.
SCREEN_FX_HOOKS = {("PlayVFXEffector", "ActionOn"), ("GameObject", "StartStatusEffectVFX")}


# v0.1.9 ability key: called only from PlayerPuppet.OnAction (input dispatch = game thread), like the quickslot
# keys. They read the settings and use items the way vanilla's key does; no settings writes, no facts.
OS_KEY_HOOKS = {("PlayerPuppet", "ActivateIconicCyberware"), ("PlayerPuppet", "ExecuteCWMask")}


# v0.2.2 arm switching: equipment-data hooks that run wherever the equipment system runs (requests, UI, the state
# machine); read-only, the key-4 message goes through the Handoff.
ARM_HOOKS = {("EquipmentSystemPlayerData", "GetActiveMeleeWare"), ("EquipmentSystemPlayerData", "GetWeaponSlotItem")}


# v0.3.1 (issue #100) aim takeover: the player state machine's trigger, public-safe and melee-attack questions
# (possibly workers). They only read the takeover's Bool flags through the system and answer, else vanilla.
TAKEOVER_HOOKS = {("WeaponTransition", "IsSemiAutoAction"), ("WeaponTransition", "IsFullAutoAction"),
                  ("PublicSafeDecisions", "ToPublicSafeToReady"), ("PublicSafeDecisions", "EnterCondition"),
                  ("MeleeTransition", "WantsToLightAttack"), ("MeleeTransition", "WantsToStrongAttack"),
                  # v0.3.2: the shoot states' entry; RefreshEnterCondition sets the transition's own enable flag as
                  # vanilla does
                  ("SemiAutoDecisions", "EnterCondition"), ("FullAutoDecisions", "EnterCondition"),
                  ("FullAutoDecisions", "ToReady"), ("SemiAutoDecisions", "RefreshEnterCondition"),
                  ("FullAutoDecisions", "RefreshEnterCondition"),
                  # v0.3.6 (#107): the charge states (Tech weapons)
                  ("ChargeDecisions", "UpdateOnEnterConditionEnabled"), ("ChargeDecisions", "EnterCondition"),
                  ("ChargeDecisions", "ToShoot"), ("ChargeDecisions", "ToChargeReady"), ("ChargeReadyDecisions", "ToShoot"),
                  ("ChargeMaxDecisions", "ToShoot"), ("DischargeDecisions", "EnterCondition")}


def wraps() -> list[tuple[str, str, str]]:
    out = []
    for f, d, n, b in all_functions():
        m = re.match(r"@wrapMethod\((\w+)\)", d)
        if m:
            out.append((f, m.group(1), n))
    return out


class QuickslotThreadTests(unittest.TestCase):
    def test_every_hook_is_classified(self):
        worker = {(cls, name) for _, cls, name, _ in WORKER_HOOKS}
        for f, cls, name in wraps():
            known = ((cls, name) in worker or (cls, name) in FACE_HOOKS or (cls, name) in READ_ONLY_HOOKS
                     or (cls, name) in BERSERK_HUD_HOOKS or (cls, name) in BERSERK_ITEM_HOOKS
                     or (cls, name) in SCREEN_FX_HOOKS or (cls, name) in OS_KEY_HOOKS or (cls, name) in ARM_HOOKS
                     or (cls, name) in BLACK_LACE_HOOKS or (cls, name) in RIPPERDOC_STOCK_HOOKS
                     or (cls, name) in RIPPERDOC_BOOSTER_HOOKS or (cls, name) in TAKEOVER_HOOKS
                     or cls in UI_HOOK_CLASSES)
            self.assertTrue(known, f"{f}: {cls}.{name} is a new hook: classify its thread (handoff if it may run on a worker)")

    def test_os_key_hooks(self):
        found = {(cls, name) for f, cls, name in wraps() if f == "OsKey.reds" and cls == "PlayerPuppet"}
        self.assertEqual(found, OS_KEY_HOOKS)
        text = sources()["OsKey.reds"]
        for bad in ("SetFact(", "Settings.Create(", "CPWrite", "QueueRequest("):
            self.assertNotIn(bad, text)
        self.assertIsNone(SHARED_WRITE.search(text))
        # the HUD refresh signal is sent only from the tick
        self.assertEqual(callers(r"this\.RefreshAbilityCells\("), {"OnTick"})

    def test_quickslot_hooks_are_ui_controllers(self):
        found = [(f, cls) for f, cls, _ in wraps() if f in ("QuickslotHud.reds", "QuickslotMenu.reds")]
        self.assertEqual(len(found), 7)
        for f, cls in found:
            self.assertIn(cls, {"HotkeysWidgetController", "BackpackMainGameController", "RipperDocGameController"}, f)

    def test_entry_points(self):
        self.assertEqual(callers(r"\.GetQuickslots\(\)\.Assign\("), {"Assign"})
        self.assertEqual(callers(r"CPQuickslotMenu\.Assign\("), {"OnPostOnRelease", "OnReleaseInput"})
        self.assertEqual(callers(r"\bstate\.(Use|CycleGrenade)\("), {"OnAction"})
        self.assertEqual(callers(r"this\.m_quick\.Tick\("), {"OnTick"})
        self.assertEqual(callers(r"\bCPWriteQuickslotRows\("), {"FlushRows"})
        self.assertEqual(callers(r"this\.FlushRows\("), {"Tick"})
        self.assertEqual(callers(r"this\.m_quick\.Load\("), {"OnPlayerReady"})

    def test_quick_access_hooks(self):
        found = {(cls, name) for f, cls, name in wraps() if f == "InventoryQuickAccess.reds"}
        self.assertEqual({cls for cls, _ in found},
                         {"gameuiInventoryGameController", "InventoryItemModeLogicController", "InventoryDataManagerV2",
                          "InventoryWeaponDisplayController", "InventoryItemDisplayController",
                          # v0.2.8 (issue #61): the Food button and the list's filtering
                          "BackpackFilterButtonController", "ItemModeGridView"})
        # the display hook only reads
        body = wrap_body("InventoryQuickAccess.reds", "InventoryDataManagerV2", "GetEquippedItemIdInArea")
        self.assertIsNone(SHARED_WRITE.search(body))
        for bad in ("Assign(", "Clear(", "SetFact(", "CPLog(", "Settings.Create("):
            self.assertNotIn(bad, body, bad)
        for f, cls, name in wraps():
            if f == "InventoryQuickAccess.reds":
                self.assertIsNone(SHARED_WRITE.search(wrap_body(f, cls, name)), f"{cls}.{name}")
        # slot changes from the panel only on a pick, the chooser's unequip and the cell's unequip key
        self.assertEqual(callers(r"CPQuickAccess\.Assign\("), {"EquipItem"})
        self.assertEqual(callers(r"CPQuickAccess\.Clear\("), {"OnEquipmentClick", "OnItemChooserUnequipItem"})
        self.assertEqual(callers(r"\.CellItem\("), {"CellItem", "GetEquippedItemIdInArea", "CyberpsychoUpdateSlotItems"})

    def test_heal_packages_and_container_from_the_healing_state(self):
        self.assertEqual(callers(r"CyberpsychoApplyHealPackages\("), {"UseByContainer", "RestoreGlp"})
        self.assertEqual(callers(r"CyberpsychoRemoveHealPackages\("), {"UseByContainer", "RestoreGlp"})
        self.assertEqual(callers(r"containerConsumable"), {"UseByContainer", "CheckContainer", "UseBlackLaceAnimated"})
        self.assertEqual(callers(r"\.UseBlackLaceAnimated\("), {"Consume"})
        self.assertEqual(callers(r"this\.UseByContainer\("), {"UseItem"})
        self.assertEqual(callers(r"this\.RestoreGlp\("), {"UseByContainer", "CheckContainer", "Tick"})
        self.assertEqual(callers(r"this\.CheckContainer\("), {"Tick"})
        for file, cls, name, _ in WORKER_HOOKS:
            body = wrap_body(file, cls, name) if cls else body_of(file, name)
            for bad in ("HealPackages(", "containerConsumable", "RestoreGlp("):
                self.assertNotIn(bad, body, f"{cls}.{name}")

    def test_black_lace_hooks(self):
        found = {(cls, name) for f, cls, name in wraps() if f == "BlackLace.reds"}
        self.assertEqual(found, BLACK_LACE_HOOKS)
        text = sources()["BlackLace.reds"]
        self.assertIsNone(SHARED_WRITE.search(text))
        for bad in ("SetFact(", "CPLog(", "CPDebug(", "CPToast(", "Settings.Create(", "CPGetSettings(", "GetHealing()",
                    "GetQuickslots()", "QueueRequest(", "SetVariant(", "DelayCallback", "this.m_"):
            self.assertNotIn(bad, text, bad)
        for cls, name in BLACK_LACE_HOOKS:
            self.assertIn("wrappedMethod(", wrap_body("BlackLace.reds", cls, name), name)

    def test_worker_hooks_leave_quickslots_alone(self):
        for file, cls, name, _ in WORKER_HOOKS:
            body = wrap_body(file, cls, name) if cls else body_of(file, name)
            self.assertNotIn("GetQuickslots()", body, f"{cls}.{name}")
            self.assertNotIn("CPQuickslot", body, f"{cls}.{name}")

    def test_berserk_hooks_only_read(self):
        found = {(cls, name) for f, cls, name in wraps() if f == "Berserk.reds"}
        self.assertEqual(found, READ_ONLY_HOOKS | BERSERK_HUD_HOOKS | BERSERK_ITEM_HOOKS | BERSERK_CELL_HOOKS)
        for cls, name in BERSERK_CELL_HOOKS:
            body = wrap_body("Berserk.reds", cls, name)
            self.assertIn("wrappedMethod(", body)
            self.assertIsNone(SHARED_WRITE.search(body), name)
            for bad in ("SetFact(", "Settings.Create(", "QueueRequest(", "GetQuickslots()", "ApplyStatusEffect(",
                        "RemoveStatusEffect(", "SetBerserkContextPopped("):
                self.assertNotIn(bad, body, f"{name}: {bad}")
        helpers = [body_of("Berserk.reds", n) for n in ("Lifted", "OnlyBerserk", "GrenadeOnGadgetKey")]
        for cls, name in BERSERK_ITEM_HOOKS:
            body = wrap_body("Berserk.reds", cls, name)
            self.assertIn("CPBerserkItems.Lifted(", body)
            self.assertIn("wrappedMethod(", body)
            for text in [body] + helpers:
                self.assertIsNone(SHARED_WRITE.search(text), name)
                for bad in ("SetFact(", "CPLog(", "CPDebug(", "CPToast(", "Settings.Create(", "QueueRequest(",
                            "GetQuickslots()", "ApplyStatusEffect(", "RemoveStatusEffect("):
                    self.assertNotIn(bad, text, f"{name}: {bad}")
        for cls, name in BERSERK_HUD_HOOKS:
            body = wrap_body("Berserk.reds", cls, name)
            self.assertIsNone(SHARED_WRITE.search(body), name)
            for bad in ("SetBerserkContextPopped(", "SetFact(", "CPLog(", "CPTrace(", "PushGameContext(", "QueueRequest("):
                self.assertNotIn(bad, body, f"{name}: {bad}")
        # the flag and the context changes only from the tick
        self.assertEqual(callers(r"SetBerserkContextPopped\("), {"Tick"})
        self.assertEqual(callers(r"CPBerserkHud\.Tick\("), {"OnTick"})
        allowed = body_of("Berserk.reds", "Allowed")
        for cls, name in READ_ONLY_HOOKS:
            body = wrap_body("Berserk.reds", cls, name)
            self.assertIn("CPBerserkRanged.Allowed(", body)
            for text in (body, allowed):
                self.assertIsNone(SHARED_WRITE.search(text), name)
                for bad in ("SetFact(", "CPLog(", "CPDebug(", "CPToast(", "Settings.Create(", "QueueRequest(",
                            "GetQuickslots()", "this.m_"):
                    if bad == "this.m_" and text is body:
                        continue  # reading the hooked object's own fields is fine
                    self.assertNotIn(bad, text, f"{name}: {bad}")

    def test_ui_hooks_do_no_shared_list_writes(self):
        for f, cls, name in wraps():
            if f in ("QuickslotHud.reds", "QuickslotMenu.reds"):
                self.assertIsNone(SHARED_WRITE.search(wrap_body(f, cls, name)), f"{cls}.{name}")


class ScreenFxThreadTests(unittest.TestCase):
    def test_hooks_are_the_screen_fx_hooks(self):
        found = {(cls, name) for f, cls, name in wraps() if f == "ScreenFx.reds"}
        self.assertEqual(found, SCREEN_FX_HOOKS)

    def test_hooks_only_read_and_post(self):
        helpers = [body_of("ScreenFx.reds", n) for n in ("OverclockMode", "BerserkMode", "PostBreak",
                                                         "BlackLaceFlashOn", "IsBlackLace", "PostFlashBreak")]
        for cls, name in SCREEN_FX_HOOKS:
            body = wrap_body("ScreenFx.reds", cls, name)
            self.assertIn("CPLogic.ScreenFxAction(", body)
            self.assertIn("wrappedMethod(", body)
            for text in [body] + helpers:
                self.assertIsNone(SHARED_WRITE.search(text), name)
                for bad in ("SetFlat", "CPSetCNameArrayFlat", "CPLog(", "CPDebug(", "CPToast(", "SetFact(",
                            "QueueRequest(", "Settings.Create(", "m_screenFx", "m_sandevistanPending", "m_original",
                            "GetQuickslots()", "GetHealing()"):
                    self.assertNotIn(bad, text, f"{name}: {bad}")

    def test_short_flash_posts_a_new_callback(self):
        post = body_of("ScreenFx.reds", "PostBreak")
        self.assertIn("new CPScreenFxBreak()", post)
        self.assertIn(".DelayCallback(cb, CPLogic.ScreenFxShortSeconds(), false)", post)
        # v0.2.7 (issue #37): the Black Lace flash's loop break, a new callback per use as well
        flash = body_of("ScreenFx.reds", "PostFlashBreak")
        self.assertIn("new CPScreenFxBreak()", flash)
        self.assertIn(".DelayCallback(cb, CPLogic.BoosterFlashSeconds(), false)", flash)

    def test_writes_only_from_the_tick(self):
        self.assertEqual(callers(r"\bCPSetCNameArrayFlat\("), {"Tick"})
        # v0.2.14 (issue #91): plus the booster stock's scriptable tweak (runs when TweakDB loads, before any save)
        self.assertEqual(callers(r"TweakDBManager\.SetFlat\("), {"CPSetCNameArrayFlat", "OnApply"})
        self.assertEqual(callers(r"this\.m_screenFx\.Tick\("), {"OnTick"})
        self.assertEqual(callers(r"this\.m_screenFx\.OnSettingsChanged\("), {"ApplyGeneral"})
        # v0.3.0: plus the cyberpsychosis warning glitch (tick, player ready, session end)
        self.assertEqual(callers(r"BreakEffectLoopEvent\("), {"Call", "OnSettingsChanged", "StartEpisode", "Cleanup", "Finish"})


class RegenTests(unittest.TestCase):
    def test_revert_runs_vanilla_first(self):
        body = wrap_body("Healing.reds", "ModifyStatPoolModifierEffector", "RevertPoolModifier")
        self.assertLess(body.index("wrappedMethod(gameInstance)"), body.index("CPHandRegen("))
        self.assertNotIn("return;", body)


class ArmThreadTests(unittest.TestCase):
    # helpers the hooks call; they must only read
    READ_HELPERS = ("CycleTarget", "NextUsable", "MeleeArms", "IndexOf", "ItemInRightHand", "Settings", "Enabled",
                    "LeftHandBusy", "IsMeleeArmItem", "PostSwitched")

    def test_hooks_are_the_arm_hooks(self):
        found = {(cls, name) for f, cls, name in wraps() if f == "Arms.reds"}
        self.assertEqual(found, ARM_HOOKS)

    def test_hooks_only_read_and_hand_over(self):
        bodies = [wrap_body("Arms.reds", cls, name) for cls, name in ARM_HOOKS]
        bodies += [body_of("Arms.reds", n) for n in self.READ_HELPERS]
        for text in bodies:
            self.assertIsNone(SHARED_WRITE.search(text))
            for bad in ("CPToast", "CPLog(", "CPDebug(", "SetFact(", "QueueRequest(", "GetArms()", "m_pending",
                        "Settings.Create(", "SetVariant(", "EquipItem(", "UnequipItem("):
                self.assertNotIn(bad, text, bad)
        self.assertIn("CPArms.PostSwitched(", wrap_body("Arms.reds", "EquipmentSystemPlayerData", "GetWeaponSlotItem"))
        self.assertIn("CPHandArm(", body_of("Arms.reds", "PostSwitched"))
        self.assertIn("CPHandOp.ArmSwitched", body_of("Handoff.reds", "CPHandArm"))
        self.assertIn("CPPost(hand)", body_of("Handoff.reds", "CPHandArm"))

    def test_writes_only_from_listener_tick_and_handoff(self):
        self.assertEqual(callers(r"\.OnSwitched\("), {"CPRunHandoff"})
        self.assertEqual(callers(r"\.OnNextArmKey\("), {"OnAction"})
        self.assertEqual(callers(r"this\.m_arms\.Tick\("), {"OnTick"})
        self.assertEqual(callers(r"this\.TryDraw\("), {"OnNextArmKey", "Tick"})
        # v0.3.1 (issue #100): plus the aim takeover's own draw (its fast tick, game thread)
        self.assertEqual(callers(r"CPArms\.Draw\("), {"TryDraw", "TickGun", "TickMelee"})
        self.assertEqual(callers(r"CPArms\.Announce\("), {"TryDraw", "OnSwitched"})
        # v0.3.0: plus the cyberpsychosis warning and episode start (tick)
        self.assertEqual(callers(r"\bCPToastPlain\("), {"Announce", "OnNextArmKey", "StartWarning", "StartEpisode"})
        self.assertEqual(callers(r"this\.m_pending = "), {"OnNextArmKey", "TryDraw"})


class RipperdocStockThreadTests(unittest.TestCase):
    """v0.2.12, issue #89: the sale hook only reads and hands over; the record is written only from the handoff."""

    def test_hooks_are_the_stock_hooks(self):
        found = {(cls, name) for f, cls, name in wraps() if f == "RipperdocStock.reds"}
        self.assertEqual(found, RIPPERDOC_STOCK_HOOKS)

    def test_sale_hook_only_reads_and_hands_over(self):
        body = wrap_body("RipperdocStock.reds", "Vendor", "SellItemsToVendor")
        self.assertIn("CPHandSold(", body)
        self.assertIsNone(SHARED_WRITE.search(body))
        for bad in (".Add(", "CPRecordSold(", "CPDebug(", "CPLog(", "GiveItem(", "SetFact("):
            self.assertNotIn(bad, body, bad)
        self.assertIn("CPHandOp.SoldUnique", body_of("Handoff.reds", "CPHandSold"))
        self.assertIn("CPPost(hand)", body_of("Handoff.reds", "CPHandSold"))

    def test_record_written_only_from_the_handoff(self):
        self.assertEqual(callers(r"\bCPRecordSold\("), {"CPRunHandoff"})
        self.assertEqual(callers(r"\bsold\.Add\("), {"CPRecordSold"})

    def test_stock_hook_does_not_write_the_record(self):
        texts = [wrap_body("RipperdocStock.reds", "Vendor", "GetCyberwareForSale")]
        texts += [body_of("RipperdocStock.reds", n, "@addMethod(Vendor)")
                  for n in ("CyberpsychoAddLowerQualities", "CyberpsychoAddSoldUnique", "CyberpsychoPassesFilterTags")]
        for text in texts:
            self.assertNotIn(".Add(", text)
            self.assertNotIn("AddItemsToStock(", text)  # the vendor's own stock stays as the game keeps it
            self.assertNotIn("m_stock =", text)


class RipperdocBoosterThreadTests(unittest.TestCase):
    """v0.2.14, issue #91: only the Trade tab's list is hooked; the seed list is written only from there."""

    def test_hooks(self):
        found = {(cls, name) for f, cls, name in wraps() if f == "RipperdocBoosters.reds"}
        self.assertEqual(found, RIPPERDOC_BOOSTER_HOOKS)

    def test_seed_written_only_from_the_trade_tab(self):
        self.assertEqual(callers(r"\bseed\.Add\("), {"CyberpsychoSeedBoosters"})
        self.assertEqual(callers(r"CyberpsychoSeedBoosters\("), {"GetItemsForSale"})
        seed = body_of("RipperdocBoosters.reds", "CyberpsychoSeedBoosters", "@addMethod(Vendor)")
        # the stock grows only through vanilla's own stack builder
        self.assertIn("this.CreateStacksFromVendorItem(this.m_stock, pool[i], player);", seed)
        self.assertNotIn("AddItemsToStock(", seed)
        self.assertNotIn("GiveItem(", seed)


class TakeoverThreadTests(unittest.TestCase):
    """v0.3.1, issue #100: the state machine hooks only read flags; the takeover changes only from its own tick."""

    def test_hooks(self):
        found = {(cls, name) for f, cls, name in wraps() if f == "Takeover.reds"}
        self.assertEqual(found, TAKEOVER_HOOKS)
        helpers = [body_of("Takeover.reds", n) for n in ("Of", "Controls", "Fires", "Swings", "IsMelee", "GunControls", "ChargeControls")]
        for cls, name in TAKEOVER_HOOKS:
            body = wrap_body("Takeover.reds", cls, name)
            for text in [body] + helpers:
                self.assertIsNone(SHARED_WRITE.search(text), name)
                for bad in ("CPLog(", "CPDebug(", "Note(", "Settings.Create(", "QueueRequest(", "ApplyStatusEffect(",
                            "RemoveStatusEffect(", "LookAt(", "Draw(", "DelayCallback", " = true", " = false"):
                    self.assertNotIn(bad, text, f"{name}: {bad}")

    def test_flags_written_only_by_the_takeover(self):
        for flag in ("m_controls", "m_fire", "m_swing", "m_melee"):
            self.assertLessEqual(callers(r"this\." + flag + r" = "),
                                 {"Start", "Stop", "OnFastTick", "TickGun", "TickMelee", "ChooseWeapon",
                                  "StartRound", "Rest"}, flag)
        self.assertEqual(callers(r"\.OnFastTick\("), {"Call"})
        self.assertEqual(callers(r"m_takeover\.Start\("), {"StartEpisode"})
        self.assertEqual(callers(r"this\.TickGun\(|this\.TickMelee\("), {"OnFastTick"})
        # the takeover object is made once per session, never replaced under the hooks
        self.assertEqual(callers(r"new CPTakeover\(\)"), {"Init"})
