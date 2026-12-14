# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Static audit of the better-hacking scripts (issue #19: crashes and hitches after Ping; lessons of #20).

These checks scan the redscript sources for the patterns that caused or could cause trouble, so a
regression fails here instead of in the game:

- every `while` is bounded (compares against a bound and steps a variable of the comparison);
  no `continue` (redscript 1.0-only) and no `while true`;
- the hooks (`@wrapMethod` bodies) only hand IDs to the systems: no tag, untag, log or blackboard
  call inside a vanilla callback;
- thread safety (0.3.2, crash dumps of 2026-12-13): the hooks run on the game's worker threads, several
  at once, so they never write a system's lists or fields; they post a callback of their own
  (Handoff.reds), and the systems' entry points are called only from that callback;
- tags and untags happen only in the pump (TagSystem.Pump, a next-frame callback), right after the
  object was looked up again, and through the immediate vanilla steps (no queued
  GameObject.TagObject/UntagObject request that outlives the checks);
- no class field or added field keeps an engine object (entity, puppet, device, widget, mappin,
  status effect) across frames; callbacks hold only a weak reference to the system and IDs;
- the pump has a re-entrancy guard, a frame limit and fixed per-frame amounts that match the
  reference model in tagging_ref.py;
- no Mod Settings writes; nothing runs without a player (main menu, loading screens).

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

import tagging_ref as R  # noqa: E402

SCRIPTS = os.path.normpath(os.path.join(HERE, "..", "r6", "scripts", "BetterHacking"))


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
    """(open, close) index of the brace block that starts at the first '{' at or after start."""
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


def callers(pattern: str, exclude: str = "") -> set[str]:
    rx = re.compile(pattern)
    return {n for f, d, n, b in all_functions() if rx.search(b) and n != exclude}


IDENT = r"[A-Za-z_][\w.]*"


class LoopTests(unittest.TestCase):
    def test_every_while_is_bounded(self):
        found = 0
        for name, text in sources().items():
            for m in re.finditer(r"\bwhile\b(.*?)\{", text, re.S):
                found += 1
                cond = m.group(1).strip()
                where = f"{name}: while {cond}"
                self.assertNotRegex(cond, r"^(true|!?false)$", where)
                self.assertIsNotNone(re.search(rf"({IDENT})\s*(<=|>=|<|>)\s*", cond), f"{where}: no bound")
                o, c = block_after(text, m.start())
                body = text[o + 1:c]
                variables = set(re.findall(rf"({IDENT})\s*(?:<=|>=|<|>)", cond))
                variables |= set(re.findall(rf"(?:<=|>=|<|>)\s*({IDENT})", cond))
                moved = [v for v in variables
                         if re.search(rf"(?<![\w.]){re.escape(v)}\s*(\+=|-=)\s*[1-9]", body)]
                self.assertTrue(moved, f"{where}: no variable of the condition is stepped in the body")
        self.assertGreater(found, 10)

    def test_no_unbounded_or_new_syntax(self):
        for name, text in sources().items():
            self.assertNotRegex(text, r"\bwhile\s+true\b", name)
            self.assertNotRegex(text, r"\bcontinue\s*;", name)  # redscript 1.0 only


class HookTests(unittest.TestCase):
    FORBIDDEN = ("TagObject(", "UntagObject(", "BHTagNow(", "BHUntagNow(", "RequestUntagAll(", "TagChecked(",
                 "UntagChecked(", "BHLog(", "BHDebug(", "SetVariant(", ".Pump(", ".Sweep(", "SetValue(",
                 "QueueEvent(", "ApplyStatusEffect(")

    def wraps(self):
        out = [(f, d, n, b) for f, d, n, b in all_functions() if d.startswith("@wrapMethod")]
        self.assertGreaterEqual(len(out), 12)
        return out

    def test_hooks_only_hand_over(self):
        for f, d, n, b in self.wraps():
            body = b.replace("wrappedMethod(", "")
            for bad in self.FORBIDDEN:
                self.assertNotIn(bad, body, f"{f}: {d} {n} calls {bad}")

    def test_hook_helpers_only_hand_over(self):
        for file, name in (("PingHooks.reds", "BHOnNpcPingEffect"), ("PingHooks.reds", "BHWantsAutoTagState"),
                           ("PingHooks.reds", "BHOfferOptics"), ("CleanupHooks.reds", "BHOfferDown")):
            body = body_of(file, name)
            for bad in self.FORBIDDEN:
                self.assertNotIn(bad, body, f"{name} calls {bad}")
        for name in ("Offer", "OnAutoTagEnded", "OnTagReleased"):
            body = body_of("TagSystem.reds", name)
            for bad in self.FORBIDDEN:
                self.assertNotIn(bad, body, f"TagSystem.{name} calls {bad}")

    def test_offer_is_deduped_and_capped(self):
        body = body_of("TagSystem.reds", "Offer")
        self.assertLess(body.index("this.IsRecent("), body.index("ArrayPush(this.m_intake"))
        self.assertLess(body.index("this.m_maxIntake"), body.index("ArrayPush(this.m_intake"))
        enqueue = body_of("TagSystem.reds", "Enqueue")
        self.assertLess(enqueue.index("this.m_maxQueue"), enqueue.index("ArrayPush(this.m_queue"))
        push = body_of("TagSystem.reds", "PushOp")
        self.assertLess(push.index("this.m_maxOps"), push.index("ArrayPush(this.m_ops"))


class ThreadTests(unittest.TestCase):
    """Hooks run on worker threads, several at once (issue #19, dumps of 2026-12-13): no shared writes."""

    # Entry points that write a system's lists: only the hand-over callback may call them.
    ENTRY = {r"\.Offer\(": {"BHRunHandoff"}, r"\.OnAutoTagEnded\(": {"BHRunHandoff"},
             r"\.OfferDown\(": {"BHRunHandoff"}, r"\bvend\.RunHandoff\(": {"BHRunHandoff"},
             r"\.RemainingFor\(": {"RunHandoff", "SyncMachine"}, r"\.TakeRestocked\(": {"SyncMachine"},
             r"\.OfferJackpot\(": {"RunHandoff", "FinishBreach"}, r"\.OfferBreach\(": {"RunHandoff"},
             r"this\.NoteHack\(id": {"RunHandoff"},
             # 0.3.3: the trace hooks hand over too (NPC uploads start from AI code)
             r"\.OnRegenSet\(": {"BHRunHandoff"}, r"\.NoteCategory\(": {"BHRunHandoff"},
             r"\.ApplyBump\(": {"BHRunHandoff"}}
    SHARED_WRITE = re.compile(r"\bArray(Push|Erase|Clear|Resize|Insert|Remove)\((this|system|tags|vend|trace)\.")
    HELPERS = (("PingHooks.reds", "BHOnNpcPingEffect"), ("PingHooks.reds", "BHWantsAutoTagState"),
               ("PingHooks.reds", "BHOfferOptics"), ("CleanupHooks.reds", "BHOfferDown"),
               ("VendHooks.reds", "BHVendSync"), ("VendHooks.reds", "BHVendAddBreach"),
               ("VendHooks.reds", "BHVendApply"), ("TraceHooks.reds", "BHHandTraceRegen"),
               ("TraceHooks.reds", "BHHandTraceNote"))

    def test_entry_points_only_from_the_hand_over(self):
        for pattern, allowed in self.ENTRY.items():
            found = callers(pattern)
            self.assertTrue(found, pattern)
            self.assertLessEqual(found, allowed, pattern)

    def test_hooks_write_nothing_shared(self):
        bodies = [(f"{f}: {d} {n}", b) for f, d, n, b in all_functions() if d.startswith("@wrapMethod")]
        bodies += [(f"{f}: {n}", body_of(f, n)) for f, n in self.HELPERS]
        for where, body in bodies:
            self.assertIsNone(self.SHARED_WRITE.search(body), where)
            for bad in ("system.Offer", "system.OnAutoTagEnded", "trace.OfferDown", "vend.Offer",
                        "system.RemainingFor", "system.TakeRestocked", "GetSettings()", "system.OnRegenSet",
                        "system.NoteHack", "system.HandleBump", "StopTracking", "ScheduleApply"):
                self.assertNotIn(bad, body, f"{where} calls {bad}")

    def test_hook_reads_create_nothing(self):
        for file, prefix in (("TagSystem.reds", "Hook"), ("VendSystem.reds", "Hook"), ("TraceSystem.reds", "Hook")):
            names = [n for d, n, b in functions(sources()[file]) if n.startswith(prefix)]
            self.assertGreaterEqual(len(names), 3, file)
            for n in names:
                body = body_of(file, n)
                self.assertIsNone(re.search(r"this\.m_\w+\s*(=|\+=|-=)[^=]", body), f"{file}: {n} writes a field")
                self.assertIsNone(self.SHARED_WRITE.search(body), f"{file}: {n}")
                for bad in ("Settings.Create(", "new Settings(", "GetSettings()", "DelayCallback"):
                    self.assertNotIn(bad, body, f"{file}: {n} calls {bad}")

    def test_hand_over_is_a_new_callback_per_event(self):
        make = body_of("Handoff.reds", "BHHandoff")
        self.assertIn("new BHHandoffCallback()", make)
        self.assertIn("DelayCallbackNextFrame(hand)", body_of("Handoff.reds", "BHPost"))
        self.assertIn("BHRunHandoff(this)", body_of("Handoff.reds", "Call"))

    def test_trace_hooks_hand_over(self):
        # 0.3.3: SetRegenBehavior (NPC uploads, AI code) and the upload queue only read and hand over
        self.assertIn("BHHandTraceRegen(gameInstance, this)", body_of("TraceHooks.reds", "SetRegenBehavior"))
        self.assertIn("BHHandOp.TraceRegen", body_of("TraceHooks.reds", "BHHandTraceRegen"))
        self.assertIn("BHHandOp.TraceNote", body_of("TraceHooks.reds", "BHHandTraceNote"))
        bump = body_of("TraceHooks.reds", "BumpQuickHackUploadStatPoolValue")
        self.assertIn("system.HookWantsBump(", bump)
        self.assertIn("BHHandOp.TraceBump", bump)
        self.assertIn("system.HookToken()", bump)
        apply = body_of("TraceSystem.reds", "ApplyBump")
        self.assertLess(apply.index("token != this.m_token"), apply.index("this.m_c ="))

    def test_vend_query_is_throttled(self):
        sync = body_of("VendHooks.reds", "BHVendSync")
        self.assertIn("system.HookLeft(", sync)
        self.assertIn("BHVendAskDue(this.bhVendCached, this.bhVendAskedAt, now)", sync)
        self.assertLess(sync.index("BHHandOp.VendSync"), sync.index("this.BHVendApply(left, false)"))
        # 0.3.4: an uncached machine no longer asks on every query (scanner load)
        due = body_of("VendHooks.reds", "BHVendAskDue")
        self.assertIn("(cached ? 2.0 : 0.5)", due)

    def test_optics_offer_is_throttled_per_npc(self):
        # 0.3.4: the Kiroshi effector reveals every enemy in view continuously; one offer per NPC per window
        body = body_of("PingHooks.reds", "BHOfferOptics")
        self.assertLess(body.index("BHOpticsRepeat("), body.index("BHHandTag("))
        self.assertIn("npc.bhOpticsOfferAt = now", body)
        self.assertIn("system.HookRepeatWindow()", body)

    def test_scan_counters_are_plain_increments(self):
        # 0.3.4: hooks only add 1 to plain Int32 counters of one object that is never replaced
        texts = sources()
        for f, d, n, b in all_functions():
            for m in re.finditer(r"\bst\.(\w+)\s*(=|\+=|-=)", b):
                if m.group(1) == "on":
                    self.assertEqual((f, n), ("TagSystem.reds", "OnStatsTick"), f"{f}: {n} sets st.on")
                else:
                    self.assertEqual(m.group(2), "+=", f"{f}: {n} writes st.{m.group(1)}")
        self.assertEqual(texts["TagSystem.reds"].count("this.m_scan = new BHScanStats()"), 1)
        tick = body_of("TagSystem.reds", "OnStatsTick")
        self.assertIn("token != this.m_statsToken", tick)
        self.assertIn("BHStatsShouldLog(", tick)
        self.assertIn("DelayCallback(cb, 1.0, false)", body_of("TagSystem.reds", "ScheduleStats"))
        self.assertIn("this.m_statsToken += 1", body_of("TagSystem.reds", "OnDetach"))


class TagPathTests(unittest.TestCase):
    def test_no_queued_tag_requests(self):
        for name, text in sources().items():
            self.assertNotIn("GameObject.TagObject(", text, name)
            self.assertNotIn("GameObject.UntagObject(", text, name)

    def test_tag_and_untag_only_from_the_pump(self):
        self.assertEqual(callers(r"\.BHTagNow\("), {"TagChecked"})
        self.assertEqual(callers(r"\.BHUntagNow\("), {"UntagChecked"})
        self.assertEqual(callers(r"\bthis\.TagChecked\("), {"ApplyTag"})
        self.assertEqual(callers(r"\bthis\.UntagChecked\("), {"ApplyUntag"})
        self.assertEqual(callers(r"\bthis\.ApplyTag\("), {"OpsChunk"})
        self.assertEqual(callers(r"\bthis\.ApplyUntag\("), {"OpsChunk"})
        self.assertEqual(callers(r"\bthis\.OpsChunk\("), {"PumpStep"})
        self.assertEqual(callers(r"\bthis\.PumpStep\("), {"Pump"})
        self.assertEqual(callers(r"\.Pump\(this\.token\)"), {"Call"})  # 0.3.5: token per pump step
        self.assertEqual(callers(r"\.RequestUntagAll\("), {"OnHoldStage"})

    def test_checks_right_before_the_request(self):
        apply = body_of("TagSystem.reds", "ApplyTag")
        self.assertLess(apply.index("this.Resolve(op.id)"), apply.index("this.TagChecked(obj)"))
        apply = body_of("TagSystem.reds", "ApplyUntag")
        self.assertLess(apply.index("this.Resolve(op.id)"), apply.index("this.UntagChecked(obj)"))
        tag = body_of("TagSystem.reds", "TagChecked")
        self.assertLess(tag.index("this.CheckTagTarget(obj)"), tag.index("BHTagNow(obj)"))
        untag = body_of("TagSystem.reds", "UntagChecked")
        self.assertLess(untag.index("obj.IsAttached()"), untag.index("BHUntagNow(obj)"))
        resolve = body_of("TagSystem.reds", "Resolve")
        self.assertIn("obj.IsAttached()", resolve)
        for name in ("BHTagNow", "BHUntagNow"):
            self.assertIn("target.IsAttached()", body_of("TagSystem.reds", name, "@addMethod(FocusModeTaggingSystem)"))
        self.assertIn("IsAboutToDieOrDefeated()", body_of("Types.reds", "BHIsDown"))

    def test_budget_read_before_each_frame_of_tags(self):
        body = body_of("TagSystem.reds", "OpsChunk")
        self.assertLess(body.index("BHCountTagged(game)"), body.index("this.ApplyTag("))
        self.assertIn("if tagged >= budget {", body)
        self.assertIn("this.m_switchWait = true;", body)
        self.assertIn("let budget: Int32 = this.Budget(s);", body)
        self.assertIn("let budget: Int32 = this.Budget(s);", body_of("TagSystem.reds", "Decide"))
        # The budget in use is clamped and falls back to the slider without the atlas fix (issue #13).
        self.assertIn("BHEffectiveBudget(s.tagBudget, s.budgetFromPool, this.m_poolCap)",
                      body_of("TagSystem.reds", "Budget"))


class LifetimeTests(unittest.TestCase):
    ENGINE = re.compile(r"\b(GameObject|Entity|GameEntity|\w*Puppet|Device|\w*Device\b|ScriptedPuppet|ink\w+|"
                        r"\w*Mappin\w*|StatusEffect\w*|\w*Component\w*|\w*Event\b|ScriptableDeviceAction|"
                        r"\w*Action\b|IBlackboard)\b")

    def class_fields(self):
        """(file, class, field, type) for every field declared at class level and every @addField."""
        out = []
        for name, text in sources().items():
            for m in re.finditer(r"\bclass (\w+)[^{]*\{", text):
                o, c = block_after(text, m.start())
                body = text[o + 1:c]
                depth = 0
                line_start = 0
                for i, ch in enumerate(body):
                    if ch == "{":
                        depth += 1
                    elif ch == "}":
                        depth -= 1
                    elif ch == "\n":
                        line = body[line_start:i]
                        line_start = i + 1
                        fm = re.match(r"\s*(?:public |private |protected |persistent )*let (\w+):\s*([^=;]+)", line)
                        if fm and depth == 0:
                            out.append((name, m.group(1), fm.group(1), fm.group(2).strip()))
            for m in re.finditer(r"@addField\((\w+)\)\s*\n\s*(?:public |private |protected )*let (\w+):\s*([^=;]+)", text):
                out.append((name, "@addField " + m.group(1), m.group(2), m.group(3).strip()))
        return out

    def test_no_engine_objects_in_fields(self):
        fields = self.class_fields()
        self.assertGreater(len(fields), 40)
        for f, cls, name, typ in fields:
            self.assertIsNone(self.ENGINE.search(typ), f"{f}: {cls}.{name}: {typ} keeps an engine object")

    def test_callbacks_hold_weak_system_refs(self):
        for f, cls, name, typ in self.class_fields():
            if cls.endswith("Callback") and name == "system":
                self.assertTrue(typ.startswith("wref<"), f"{cls}.{name}: {typ}")

    def test_settings_listener_not_registered_after_detach(self):
        detach = body_of("TagSystem.reds", "OnDetach")
        self.assertLess(detach.index("this.m_detached = true;"), detach.index("this.m_settings.Release()"))
        self.assertIn("this.m_detached ? new Settings() : Settings.Create()", body_of("TagSystem.reds", "GetSettings"))


class PumpTests(unittest.TestCase):
    def constant(self, name: str) -> int:
        m = re.search(rf"private let {name}: Int32 = (\d+);", sources()["TagSystem.reds"])
        self.assertIsNotNone(m, name)
        return int(m.group(1))

    def test_constants_match_the_model(self):
        pairs = {"m_maxRecent": R.MAX_RECENT, "m_maxIntake": R.MAX_INTAKE, "m_intakePerFrame": R.INTAKE_PER_FRAME,
                 "m_maxQueue": R.MAX_QUEUE, "m_acceptPerFrame": R.ACCEPT_PER_FRAME, "m_maxOps": R.MAX_OPS,
                 "m_opsPerFrame": R.OPS_PER_FRAME, "m_maxRecords": R.MAX_RECORDS,
                 "m_maxPumpFrames": R.MAX_PUMP_FRAMES}
        for name, value in pairs.items():
            self.assertEqual(self.constant(name), value, name)
        self.assertIn(f"private let m_dedupeWindow: Float = {R.DEDUPE_WINDOW};", sources()["TagSystem.reds"])
        self.assertLessEqual(R.OPS_PER_FRAME, 4)

    def test_reentrancy_guard_and_frame_limit(self):
        body = body_of("TagSystem.reds", "Pump")
        self.assertLess(body.index("if this.m_inPump {"), body.index("this.m_inPump = true;"))
        self.assertLess(body.index("this.m_inPump = true;"), body.index("this.PumpStep()"))
        self.assertLess(body.index("this.PumpStep()"), body.index("this.m_inPump = false;"))
        self.assertLess(body.index("this.m_pumpFrames > this.m_maxPumpFrames"), body.index("this.EnsurePump();"))
        ensure = body_of("TagSystem.reds", "EnsurePump")
        self.assertIn("if !BHPumpDue(this.m_pumpPending, this.m_pumpAskedAt, now) {", ensure)

    def test_one_phase_per_frame(self):
        body = body_of("TagSystem.reds", "PumpStep")
        for call in ("this.IntakeChunk()", "this.AcceptChunk()", "this.Decide()", "this.OpsChunk()"):
            self.assertEqual(body.count(call), 1, call)
        for name, per_frame in (("IntakeChunk", "this.m_intakePerFrame"), ("AcceptChunk", "this.m_acceptPerFrame")):
            self.assertIn(f"BHChunk(", body_of("TagSystem.reds", name))
            self.assertIn(per_frame, body_of("TagSystem.reds", name))
        self.assertIn("done < this.m_opsPerFrame", body_of("TagSystem.reds", "OpsChunk"))

    def test_nothing_without_a_player(self):
        step = body_of("TagSystem.reds", "PumpStep")
        self.assertLess(step.index("IsDefined(GetPlayer("), step.index("this.IntakeChunk()"))
        sweep = body_of("TagSystem.reds", "Sweep")
        self.assertLess(sweep.index("if !IsDefined(player) {"), sweep.index("this.Resolve("))

    def test_debug_log_is_per_ping(self):
        text = sources()["TagSystem.reds"]
        for name in ("IntakeChunk", "AcceptChunk", "Accept", "OpsChunk", "ApplyTag", "ApplyUntag", "Resolve",
                     "CheckTagTarget", "TagChecked", "UntagChecked", "PushOp", "Enqueue", "Offer"):
            body = body_of("TagSystem.reds", name)
            self.assertNotIn("BHLog(", body, name)
            self.assertNotIn("this.Debug(", body, name)
        self.assertNotIn("private func Trace(", text)


class PumpSchedulingTests(unittest.TestCase):
    """0.3.5, issue #52: a next-frame callback posted from inside a delay system callback never ran, so the pumps
    (always started from callbacks since 0.3.2) stopped for the session after their first request."""

    PUMPS = ("TagSystem.reds", "VendSystem.reds")

    def test_next_frame_only_for_hook_hand_overs(self):
        users = {(f, n) for f, d, n, b in all_functions() if "DelayCallbackNextFrame(" in b}
        self.assertEqual(users, {("Handoff.reds", "BHPost")})

    def test_schedule_is_a_short_timed_callback(self):
        self.assertIn("DelayCallback(step, BHPumpDelay(), false)", body_of("Handoff.reds", "BHSchedule"))
        self.assertIn(f"return {R.PUMP_DELAY};", body_of("Handoff.reds", "BHPumpDelay"))
        self.assertIn(f"return {R.PUMP_STALE_AFTER};", body_of("Handoff.reds", "BHPumpStaleAfter"))
        self.assertIn("GetEngineTime(game)", body_of("Handoff.reds", "BHEngineNow"))
        due = body_of("Handoff.reds", "BHPumpDue")
        self.assertIn("now < askedAt || now - askedAt >= BHPumpStaleAfter()", due)

    def test_pump_due_model(self):
        self.assertTrue(R.pump_due(False, 0.0, 5.0))
        self.assertTrue(R.pump_due(False, 4.99, 5.0))   # nothing pending: always schedule
        self.assertFalse(R.pump_due(True, 4.5, 5.0))    # pending and fresh: wait for it
        self.assertTrue(R.pump_due(True, 4.0, 5.0))     # pending for 1 s: lost, ask again
        self.assertTrue(R.pump_due(True, 9.0, 5.0))     # clock went back (new session)

    def test_pumps_carry_and_check_a_token(self):
        for file in self.PUMPS:
            ensure = body_of(file, "EnsurePump")
            self.assertIn("if !BHPumpDue(this.m_pumpPending, this.m_pumpAskedAt, now) {", ensure, file)
            self.assertLess(ensure.index("BHPumpDue("), ensure.index("this.m_pumpToken += 1;"), file)
            self.assertIn("cb.token = this.m_pumpToken;", ensure, file)
            self.assertIn("BHSchedule(game, cb);", ensure, file)
            self.assertNotIn("DelayCallbackNextFrame", ensure, file)
            pump = body_of(file, "Pump")
            self.assertLess(pump.index("if token != this.m_pumpToken {"), pump.index("this.m_pumpPending = false;"),
                            file)
            self.assertIn("this.m_pumpToken += 1;", body_of(file, "OnDetach"), file)
            self.assertIn("this.system.Pump(this.token);", sources()[file], file)

    def test_trace_steps_are_timed(self):
        for name in ("OfferDown", "ScheduleApply"):
            body = body_of("TraceSystem.reds", name)
            self.assertIn("BHSchedule(this.GetGameInstance(), cb);", body, name)
        self.assertIn("this.m_downsPending = false;", body_of("TraceSystem.reds", "OnRegenSet"))

    def test_schedule_never_from_a_hook(self):
        hooks = [(f, n, b) for f, d, n, b in all_functions() if d.startswith("@wrapMethod")]
        for f, n, b in hooks:
            self.assertNotIn("BHSchedule(", b, f"{f}: {n}")
            self.assertNotIn("EnsurePump(", b, f"{f}: {n}")


class SettingsWriteTests(unittest.TestCase):
    def test_no_settings_writes(self):
        for name, text in sources().items():
            for w in ("SetValue(", "AcceptChanges(", "RestoreDefaults(", "RejectChanges("):
                self.assertNotIn(w, text, f"{name}: {w}")


if __name__ == "__main__":
    unittest.main()
