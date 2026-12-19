<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 0.2.7 (unreleased)

### Summary

- Fix (not yet confirmed in the game): the Pet prompt could stay away for good once you had looked at any
  other interactive object (TV, bed, stash, door) in the apartment.
- Fix (from the first in-game test): in the apartment after adopting Nibbles the prompt was always held back, and
  looking at the cat often did not count. It now shows within about 3 m when you look at Nibbles, also when the cat
  lies on the bed or sits higher up, and keeps itself on screen when the game redraws its prompts.
- The Pet prompt now looks like the iguana's: "NIBBLES" with a yellow "Pet" and the hand icon. Next to another
  prompt (for example "Sleep" at the bed where Nibbles sleeps) both are listed: scroll down (mouse wheel or arrow
  keys) to "Pet" and press F; scroll back for the other one.
- "The iguana has hatched." now shows only once per playthrough, not again on every save load.
- With "Debug log" on (Show advanced settings), the log names each petting step and which prompt on screen belongs
  to this mod and which to the game or another mod. Please attach it if the prompt still misbehaves.

### Details

Issue #144 (user report on 0.2.6: the prompt never appeared, whatever the position or settings). Petting had never
been seen working in the game; the cause was found offline from the 2.51 scripts and game files and is **not yet
confirmed in the game**.

- Checked and correct: Nibbles in the flat is community `q003_nibbles`, its single entry spawns record
  `Character.q003_cat` (entity `q003_nibbles.ent`, class `NPCPuppet`); the adoption fact is `nibbles_unlocked`
  (`q003_stout.questphase`, also in `mq000_quest_bugfixes`). Phantom Liberty's `q303_paradise_cat` uses the same
  entity under another record (not V's flat).
- Likely cause: the "other prompt on screen" guard treated an `InteractionChoiceHub` that is `active` but has **no
  choices** as a native prompt. The game leaves the hub like that (`PlayerPuppet.RemoveInteractionChoices` clears only
  the list), and its own tutorial-replay check treats it as "no prompt". After looking at any device the guard could
  therefore block the Pet prompt for the rest of the visit. New `ApcoLogic.OtherPromptActive` counts only an active hub
  with choices; dialog hubs count only with choices too.
- Second risk: the prompt was written once per approach. Other mods that write this blackboard re-write their hub
  every frame because the game's own writes replace it, and the widget shows the key only when `VisualizersInfo`
  arrives after the hub. While shown, the loop now runs every frame and writes hub and `VisualizersInfo` again when
  either is not ours (`PromptIntact`).
- Reach: `PetPromptGate` (3 m to appear, 3.5 m to stay, height up to 2 m; facing cos 0.5 to appear / 0.35 to stay,
  from the camera direction; aiming at the cat counts as facing up to 3.5 m). `PetPromptNext` now wraps it.
- **First in-game test (owner, game 2.50, Nibbles adopted in that session; debug log):** the key does reach the mod
  (`key Choice1 released`), the attach came before the adoption (fine: the reference is kept, adoption is read every
  tick), but no "prompt written" line. Three blockers:
  1. `blocked: scene or swimming (player state 2)` again and again in the flat whenever reach and facing passed: V
     stands in **scene tier 2** there after the pick-up scene (tier 4 during the scene). The game treats tier 2 as
     gameplay (crosshair shown for Default/tier 1/tier 2; weapons blocked only above tier 2), so now only tiers above 2
     block (`SceneBlocksPrompt`). Why V is in tier 2 there is not known.
  2. `not facing the cat (cos 0.59 / 0.62)` while the owner looked at it, `not in reach (3.10 / 3.00 m)`: the cat's
     root stays at its workspot (bed, sofa) while the animation puts the body elsewhere, so root-based angle and
     distance are off by up to about half a metre. Wider cone and reach (above).
  3. The look-at shortcut never fired (`TargetingSystem.GetLookAtObject` does not return the cat). New
     `LooksAtCat` also asks `GetObjectClosestToCrosshair` (all targets within 3.5 m); the cat counts as aimed at
     within 25 degrees yaw / 35 degrees pitch (`AimOnCat`). Its targeting component follows the body
     **[in-game behaviour unverified]**.
  Log lines now carry distance, cos and what the crosshair check saw; the attach line shows the localized name.
- Cat search fallback: besides the look-at check, a `TargetingSystem.GetTargetParts` search (15 m around V, only while
  adopted, V near the flat and the cat unknown).
- Debug log (throttled: a line only when a step's state changes, at most one per second per step): off / not adopted,
  attach with record and name, cat not found (with the NPCs the search saw), in range, not in reach / height / not
  facing / cooldown, blocked (scene, combat, dialog or other prompt with its title and id), prompt written, prompt
  replaced by the game, key events received.
- **Second in-game test (round 3):** the log showed the prompt written (1.89 m, cos 0.996, crosshair on Nibbles),
  "key Choice1 released, prompt shown: true", but the owner saw only the bed's "Sleep" prompt, and pressing the key
  did nothing. After that write the log has no further prompt lines and "prompt shown: false" 27 s later, so the fast
  loop had stopped: it re-armed itself with `DelaySystem.DelayCallbackNextFrame` from inside a delay callback, which
  evidently never ran (the hand-over callbacks that work post it from hooks, outside the delay system). Our hub was
  then replaced by the bed's hub (the cat sleeps on the bed, so the bed has V's focus) and never put back; the key
  press found the hub no longer ours. Fixes:
  - The loop always re-arms with `DelayCallback` (0.05 s while shown, 0.2 s otherwise), and `OnSlowTick` restarts a
    loop that has not run for 3 s (logged).
  - The game's interaction widget (`interactionWidgetGameController`) draws exactly one `InteractionChoiceHub`, and
    the game rewrites it whenever V's focus changes. So when the game shows a hub with choices, the Pet choice
    ("Pet Nibbles") is appended to a copy of that hub on its free key (`PetChoiceKey`: Choice1, else Choice2; both
    taken = no Pet choice), keeping the game's id, title and choices (their `data` stays as is). With no hub on
    screen, the mod's own hub ("Nibbles: Pet", Choice1) is written as before. Only dialog hubs with choices, scenes
    above tier 2 and combat still block (`PetPromptPlan`). Hiding removes only our choice (or switches our own hub
    off). The input listener now also takes `Choice2`/`Choice2_Release` and acts only on the Pet choice's key.
  - The guard question from the test (why "Sleep" did not block): the loop was not running any more, so nothing
    was checked after the first write.
  - Debug: a wrap of `interactionWidgetGameController.OnUpdateInteraction` logs what the widget received (hub id,
    active, title, choices with keys) and whether its root and key are visible. **[unverified: whether the widget
    draws an appended choice; whether Choice2 reaches the listener; the bed hub's key layout]**
- **Hatched message once per playthrough (owner feedback):** the room hint repeat memory lived only in the session,
  so "The iguana has hatched." came back on every load. The final iguana hint is now kept in the quest fact
  `apco_hatched_hint_done` (saved with the game; set by the room hint and by the mod's own hatch message;
  `ApcoLogic.IguanaRoomHintDue`). In-progress hints keep the repeat time. Checked alike: the cat hints stop with the
  adoption (no final hint), the egg rescue and the Heist hints already use facts.
- **Round 4 (third in-game test): dialog choice like the iguana.** The owner saw the round-3 prompt as a plain
  "[F] Pet" (our own `InteractionChoiceHub`, drawn by the device-style interaction widget) that vanished up close in
  favour of "Sleep". The log explains it: up close the bed's "Sleep" is a **dialog choice hub**
  (`UIInteractions.DialogChoiceHubs`, title `LocKey#46418`), not an `InteractionChoiceHub`, so the round-3 merge
  into the interaction hub never applied and the dialog-choice block hid the Pet prompt
  ("blocked: dialog choice on screen", look-at target Nibbles).
  - The iguana's Pet is a scene choice in vanilla `mws_wat_02.scene` (choice node with `displayNameOverride`
    `LocKey#39016` = the caption tag, option type `QuestImportant`, caption icon `ChoiceCaptionParts.GiveTakeIcon`,
    shown at the world position). Scene choices reach the HUD as `ListChoiceHubData` in `DialogChoiceHubs`, drawn by
    `dialogWidgetGameController` / `DialogHubLogicController`: title (upper case) = caption tag, `QuestImportant` =
    the "Quest" (yellow) colour state, caption icon part = the hand.
  - The Pet prompt is now such a hub (`ApcoPetting.PetHub`: title "Nibbles", choice "Pet", `QuestImportant`, icon
    part from `TweakDBInterface.GetChoiceCaptionPartRecord(t"ChoiceCaptionParts.GiveTakeIcon")`), appended after the
    game's dialog hubs, so "Sleep" and "Pet" are both listed. The loop writes the list again when the game replaced it.
    The interaction-hub route and the dialog-choice block are gone.
  - Selection (`PetSelected`, `PetSelectAfterScroll`, `OtherAtLast`): alone, Pet is the active hub
    (`ActiveChoiceHubID`, `SelectedIndex` 0) and F pets (`ChoiceApply` on press, `Choice1` on release). Next to a
    game prompt (dialog hub, or a device prompt on F) the game's prompt keeps the selection; `ChoiceScrollDown` from
    the game's last choice selects Pet, any scroll from Pet goes back, scroll keys are ignored while V walks (W/S
    are scroll keys too; `IsMoving`), walking 0.5 m off deselects. The game handles its own choice input natively,
    so while Pet is selected next to a game prompt the mod pauses the game's interactions with
    `InteractionManager.SetBlockAllInteractions(true)` (the switch behind the quests' `ToggleBlockSceneInteractions`;
    never when the game already paused them) and lists the game's hubs from a copy. The pause ends when the
    selection leaves Pet, the prompt goes, the loop stops, or 1 s after petting once F is released (3 s at most;
    `BlockMayEnd`). Quest fact `apco_pet_block` marks the pause so a save made in that moment is cleaned up on load.
  - Other cat prompts (`OtherCatPrompt`): a dialog hub titled with the cat's name, or a "Fuss"/"Greet"/"Pet" choice
    that is not the iguana's, switches ours off, so another mod's petting scene (e.g. Pet Your Cat) never gets a
    second Pet next to it. The log tags each listed hub "Apartment Companions" or "game or other mod, id N".
  - Debug: the interaction-widget wrap is replaced by a wrap of `dialogWidgetGameController.UpdateDialogsData`
    (hubs received, active hub, selected index); new lines for selection changes and the pause.
    **[unverified in game: the drawn look, scrolling onto our hub, whether `SetBlockAllInteractions` stops the
    bed's "Sleep" from taking F, whether W/S fire the scroll actions]**
- Round 4 hotfix: the first round-4 build did not compile in the game (`sel != this.m_petSelected`: the game's
  redscript has no `==`/`!=` for Bool), so the game dropped every script mod. Now `NotEquals`; a new test rejects
  `==`/`!=` on Bool fields and locals. The earlier "0 errors" check had read the CLI log with the wrong error pattern
  (redscript-cli 0.5.32 prints `ERROR [...]` and exits 0 even when the build fails).
- Compile-checked with the game's own compiler (`engine/tools/scc.exe` on a scratch copy of each install's
  `r6/scripts` plus its RED4ext plugin scripts, 2.50 and 2.51 bundles: 0 errors), with redscript 1.0.5 (only the
  known 96 third-party errors, none in this mod), 70 unit tests pass, and a startup test on 2.50 compiled and ran
  120 s with 0 script errors.

## 0.2.6 (unreleased)

### Summary

- Shorter setting descriptions and names, so they fit on the Mod Settings page and are not cut off.

### Details

Issue #130. Mod Settings shows about two lines of a setting's description in the page header (about 235 characters at 21:9, then "(Confirmation Required)" is added; inferred in game) and wraps labels from about 40 characters. Every description is now 200 characters or less and every label 36 or less (checked by `scripts/tests/test_mod_settings_advanced.py`); longer detail lives in the README.

## 0.2.5 (unreleased)

### Summary

- The settings page is shorter: hatch time, hint repeat times, the petting cooldown and the debug log are now behind a
  new switch "Show advanced settings" (last category, Advanced, off by default). All values stay as they were.
- Still on the page: the iguana and Nibbles switches, Hatch now, the hints, the egg options and both status rows.
- Not yet tested in the game.

### Details

Issue #106. New field `showAdvanced` (Bool, default off) as the first row of a last category "Advanced" (the former
"Debug" category, same `category.order`); every advanced option gets `@runtimeProperty("ModSettings.dependency",
"showAdvanced")`, so Mod Settings hides its row while the switch is off (hidden, not greyed; the page updates at once,
checked in game with diagnostics 0.1.10). No field was renamed or retyped and storage is per class and field, so all
saved values stay. Mod Settings lists a category header even when all its rows are hidden, so categories that would be
empty moved into Advanced. 5 options advanced, 13 visible. The status rows and Hatch now stay visible: the mod rewrites
them through `ModSettings.GetVars`, which leaves out hidden rows. Compile-checked (redscript 0.5.32 and 1.0.5),
unit-tested, not seen in game.

## 0.2.4 (unreleased)

### Summary

- Fixed: right after loading the first save of a game start, V's sprint could stop once. The mod no longer runs in
  the main menu, and it updates its status rows in the settings only while V stands still.

### Details

Issue #102. Compile-checked (redscript 0.5.32 with the full installed set, 1.0.5) and unit-tested; not yet seen in
the game.

- Cause: `OnPlayerReady` skipped only replacers, not the main menu's own player puppet
  (`Character.Player_Puppet_Menu`). At every game start the mod therefore wrote the main menu's status texts into
  the iguana and cat rows; on the first real load the texts differed, and the first tick (2 s after V appeared)
  rewrote them. `ModSettings.AcceptChanges()` rewrites Mod Settings' `user.ini`, re-runs the game's key-binding pass and calls every mod's settings callback; when that happened while V was sprinting, the sprint stopped once (issue #102). A reload in the same game run found the rows current and wrote nothing.
- Now the main-menu puppet and replacers are ignored (`ApcoLogic.IsGameplayPlayer`, debug line "player ready
  ignored").
- The status rows are written only while V stands still on foot outside combat (`ApcoLogic.RowWriteAllowed`: player
  state machine `Locomotion` Default, not `IsMovingHorizontally`, not `MountedToVehicle`, not in combat); otherwise
  the 2 s tick tries again (debug line "status rows waiting until V stands still", once per wait). The rows may
  therefore be a few seconds late in the pause menu.
- New tests (`FirstLoadSprint`). Session start line says `loaded v0.2.4`.

## 0.2.3 (unreleased)

Owner feedback (issue #10): the iguana and Nibbles messages repeated on every visit (log: the cat-food hint four times
in five minutes). Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, not yet tested in the game.

- New settings "Repeat a hint after (in-game hours)" for the iguana and for Nibbles (0-72, default 24 = once a day).
  The same room or cat-spot hint is shown again only after that time. A changed text (a new status, e.g. cat food
  picked up or one day closer to hatching) and another save's clock are shown at once. The hatch message and the Heist
  hints are unchanged.

## 0.2.2 (unreleased)

Thread-safety audit (issue #19, after the better-hacking crash dumps of 2026-12-13: hooks that wrote shared script
state from the game's worker threads corrupted its memory). Compile-checked (redscript 0.5.32 and 1.0.5) and
unit-tested, not yet tested in the game.

- The loot container hooks (attach, filled), Nibbles' attach, the player's spawn event and the egg fact listener may
  run on worker threads. They kept references (egg container, cat, player) and reset the message queue right there.
  Now they only read the setting and the quest fact and hand the object's ID to a callback of their own
  (`Handoff.reds`); the system keeps the reference and does its work there, one frame later.
- New `tests/test_thread_audit.py`: these hooks only hand over; the system's entry points run only from the callback.
- Session start line says `loaded v0.2.2`.

## 0.2.1 (unreleased)

- Fix (found while tracing issue #22): while an egg was incubating, the status row text showed minutes, so it changed
  every in-game minute and the mod rewrote it every ~7.5 s. Each rewrite is a `ModSettings.AcceptChanges()`, which
  rewrites Mod Settings' `user.ini`, re-runs the game's input overrides and calls every mod's settings callback (other
  mods re-applied their settings every 7.5 s). The incubation text now uses whole in-game days ("placed 12 d ago.
  Hatches within 18 d."), so the row is rewritten at most once per in-game day.

## 0.2.0 (unreleased)

Petting Nibbles, without an animation (the game only plays its petting clips inside scenes; see DESIGN.md, "Cat
petting: feasibility"). Compile-checked with redscript 0.5.32 and 1.0.5; not yet tested in the game.

- Once Nibbles is adopted, a "Nibbles: Pet" prompt appears when you stand within about 2 m of the cat and face it,
  in free gameplay, with no other prompt or dialog choice on screen. The interaction key pets the cat.
- Reactions, each switchable in Mod Settings (Nibbles): the game's own purr sound on the cat, a short on-screen
  message, and an optional buff "Purring Companion" (+5% stamina regeneration for 10 minutes, off by default, needs
  TweakXL: `r6/tweaks/ApartmentCompanions/petting.yaml`).
- Cooldown slider 0 to 120 in-game minutes (default 10), at least 3 s in any case.
- Python reference and tests for the prompt range, facing check, cooldown, texts, settings and the buff record.
- Freeze guard (issue #20 lesson): the Mod Settings status rows are no longer written from the pause-menu callback or
  on player ready. They are marked and written by the 2-second gameplay tick, only when their text changed (compare
  before write); the pause-menu hook is gone.

## 0.1.1 (unreleased)

- Debug log: with the optional native plugin BreachSolverNative (breach-solver mod) the log goes to `red4ext/logs/cp2077-modding/apartment-companions.log` with wall-clock timestamps (issue #18); otherwise Red File System, otherwise FTLog, as before. Compiles with and without the plugin.
- Debug log is now a real file: `r6/storages/ApartmentCompanions/debug.log` (moved to `debug.old.log` at about 1 MB) when Red File System and Codeware are installed; without them it falls back to `FTLog`, which lands in no file on 2.51 (issue #18). Compiles with and without Red File System.
- A "loaded v0.1.1" line is logged at session start when Debug log is on.

## 0.1.0 (unreleased)

First version, without cat petting (planned as the next step). Compile-checked against the 2.51 scripts; not yet
tested in the game.

- Iguana hatch duration: slider 0 (instant) to 90 days (vanilla maximum), applied to eggs that are already
  incubating. The mod's own clock lives in quest facts; eggs placed before the install count from the first load
  ("at least …"), plus a one-shot "Hatch now" switch.
- Iguana status as a Mod Settings text row (rewritten when the pause menu opens) and as an on-screen message when
  entering V's room.
- "How to start" hints: egg still in the penthouse, egg carried before or after "Playing for Time", egg missed.
- Heist hint: a message near the egg and a scanner highlight (quest mark and loot glow), each switchable.
- "Restore missed egg" toggle (off by default, once per save).
- Nibbles adoption hint and status row while the cat is not adopted.
- Debug log option. Python reference with unit tests for the pure logic and the texts.
- redscript 0.5.32 compatibility (also compiles with 1.0.5).
