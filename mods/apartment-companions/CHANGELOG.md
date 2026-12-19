<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 0.2.8 (unreleased)

### Summary

- Petting Nibbles now plays the game's own petting animation: V bends down and strokes the cat in first person,
  from any side, wherever it sits or lies (floor, basket, bed). The cat stays where it is. Petting now needs ArchiveXL.
- The "Pet" prompt and a new small yellow hand over Nibbles (like the iguana's; "Petting: hand marker") only show
  where the animation can play: within about 1.5 m on the same floor, looking at the cat, with room to stand beside it.
- The advanced switch "Petting: animation (experimental)" was removed, together with petting without the animation.
- "Petting: cooldown" now defaults to 0: you can pet Nibbles again after 3 seconds, like the iguana.
- Recommended: the "Pet Your Cat" mod for its longer petting scene. While its choices are on screen, this mod's
  prompt and hand stay out of the way.

### Details

Issue #147 (follow-up of #144). Built and compile-checked offline (game scc on 2.50 and 2.51, redscript 0.5.32 and
1.0.5). In the game (owner, 2.50): the hand marker and the prompt next to "Sleep" work; the first animation build
answered the request (phase merged, "started" set) but nothing played and the scene did not end, so the prompt
stayed away. The second build played the animation but placed V wrongly; the third build moved V even farther and
left the cat outside its basket; the fourth build moved the cat 0.5 m, showed no arms and played once in about five
tries; the fifth build showed V's arms and kept V and the cat in place, but the hand stroked behind and above the
cat. The sixth build (last items below) is **not yet tested in the game**.

- What draws the iguana's hand (vanilla `mws_wat_02.scene`): the Pet choice node is attached to the world with
  mappin parameters (`Interaction`, `MappinUISettings.SceneDialogObjectSettings`); the scene system registers a
  `gamemappinsInteractionMappin`, which `WorldMappinsContainerController` draws with `default_mappin.inkwidget`,
  `MappinUISpawnProfile.ShortRange` and `WorldMappinUIProfile.Interaction`; `QuestMappinController` shows its icon
  record (`ChoiceIcons.GiveTakeIcon`) in the "Quest" state (yellow).
- New `Marker.reds`: the mod registers its own mappin (`Mappins.InteractionMappinDefinition`, on the cat's
  `UI_Interaction` head slot + 0.25 m, own `MappinScriptData` subclass) and three wraps draw only that mappin like the
  iguana's (`CreateMappinUIProfile`, `QuestMappinController.UpdateIcon` with an `@addField` flag,
  `QuestMappinController.ComputeRootState`). Other mappins pass through unchanged.
- The petting loop shows the marker exactly while the Pet prompt shows (sixth build; before: within 6 m,
  `ApcoLogic.PetMarkerWanted`, removed). It is removed when the loop stops and on a new session. New setting
  `petMarker` (on).
- Petting animation (`PetScene.reds`): the mod sets quest fact `apco_pet_scene_request` and waits 1.5 s for
  `apco_pet_scene_started`. Without an answer it withdraws the request and treats the scene as not ready. A scene
  that reports "started" for more than 20 s (`ApcoLogic.PetSceneBusy`) no longer blocks the prompt. Builds 1-5 had
  it behind the advanced setting `petAnimation` (off) and fell back to petting without animation; the sixth build
  removed both.
- New `ApartmentCompanions.archive`, built from source by `assets/build.ps1` (`assets/make_scene.py` writes WolvenKit
  JSON, WolvenKit.CLI deserializes and packs it, a round-trip check compares the result). It holds an own quest
  phase (`mod\apartment_companions\quest\apco_pet.questphase`: wait for the request, set "started", play the
  scene, reset both facts, loop) and an own scene (`mod\apartment_companions\scenes\apco_pet_cat.scene`: Nibbles
  from its community `#q003_nibbles`, V, one 6 s section with the game's synced pet-cat clip pair, V placed relative
  to the cat, first-person cinematic tier with empty hands, no camera events). Only resource paths,
  node references and clip names of the game are referenced; all values are the mod's own.
  `ApartmentCompanions.archive.xl` makes ArchiveXL add the phase to the root quest. Build output: listed in
  `build-outputs.json`, not committed.
- Second build after the first in-game test: compared structurally with the game's own pet-cat and iguana scenes
  (read locally, nothing copied). Fixes: V's clip now sits on the cat entity with no offset (a synced pair shares
  one origin; the first build added 0.55 m and 180 degrees on top), the cat's anim set is an override set, the
  female body set has a lower priority than the male one, V's entity marker is not "mounted", event ids are unique
  64-bit values, and the section has the usual second output. The phase now also runs a 15 s real-time timer next to
  the scene: whichever ends first cuts the other (`questCutControlNodeDefinition`), so a hanging scene is stopped
  and the cat goes back to its community. The scene sets `apco_pet_scene_stage` (1 entered, 2 section finished; the
  timer adds 10), and the debug log names the stage, whether V and the cat are in a scene and V's player state.
- Third build after the second in-game test (the animation played, stage 1 -> 2, but V was snapped onto the cat's
  root in a corner and the clip's pose put V next to the wall). The synced clips share one origin: V's root starts
  on it, the cat's body is drawn in front of it. Now both actors use root motion from the cat entity with an origin
  offset of (0, -0.5 m), and before the request the script turns the cat away from V and moves it to 0.5 m in front
  of V (`TeleportationFacility.Teleport`), so the origin is V's own spot: V does not move, only turns to the cat.
  Checks first, else petting without animation and a log line: 0.35-1.3 m from V, cat within 0.25 m of V's height
  (`ApcoLogic.PetAnimFit`), no static geometry between V and the cat's new spot (`SyncRaycastByCollisionGroup`,
  "Static"), human navmesh there (`FindPointInSphereOnlyHumanNavmesh`). The scene waits 0.5 s before the section and
  the script places the cat again once the scene holds it; after the scene the cat is put back facing V. The clips
  are cut at 3.7 s, before V's own root motion (a step back from 3.83 s, measured from the clip's motion
  extraction), so V never walks. The 0.5 m is an own estimate: a "clip check" debug line logs where the clip draws
  the cat relative to V for tuning.
- Fourth build after the third in-game test. The log showed the cause of all placement bugs: the scene placed both
  actors on its own origin at the cat ("clip check": V and the cat's root 1.57 m in front of V's start), so V was
  teleported there (once almost out of the window); the cat could not be moved beforehand (its workspot held it),
  and afterwards the script left it 0.57 m off its spot; later pets were then out of range. Vanilla scenes keep an
  actor in place with placement mode `PlayAtActorPosition` (in hundreds of open-world scenes) or with root motion
  off (e.g. V's first-person payment clip at a vendor); no player-relative marker exists. Now V's event has root
  motion off and `PlayAtActorPosition`, no marker and no offset: V plays where V stands and keeps V's facing. The
  cat keeps root motion with the origin 0.5 m behind it in its own frame, so its body is drawn where it sits.
  Nothing is moved before the scene (no turning, no teleport, no raycast or navmesh check). The script stores the
  cat's position and rotation and puts it back exactly after the scene (also after the 15 s cut), puts V back if V
  ended more than 0.2 m from the start, and checks both again a second later (cat more than 0.2 m off: put back once
  more). The "clip check" debug line logs how far V moved (limit 0.1 m, otherwise a WARNING). Conditions: 0.35-1.1 m
  from the cat, same floor (0.25 m), V facing the cat (cos 0.7, about 45 degrees); else petting without animation
  and a log line with the reason. V's hand reaches about 0.5 m straight ahead, so at other distances it may pet the
  air a little in front of or above the cat.
- Fifth build after the fourth in-game test (V stayed put, but no arms were visible, the cat was pushed 0.5 m and
  the restore teleport did not stick, and the animation played once in about five tries, only at 0.35-1.1 m).
  Root causes, from the game's own pet-cat (q003, q115) and iguana scenes and the clips decoded offline (own glTF
  reader on WolvenKit's export; nothing copied):
  - No arms: V's event left the first-person camera fields at WolvenKit's defaults (`blendOverride` Centering,
    camera blends 0.5 s, parallax in trajectory space) and had no `genderSpecificParams`. Every one of the game's
    600+ first-person cinematic player events has these parameters (camera direction over the blend-in and the last
    second, per body gender) with `CopyPitch_CopyYaw`, 1 s blends and camera-space parallax. In addition, with root
    motion off the clip drew V's body 0.7 m to the left of the camera.
  - Cat pushed: the cat's event had root motion on with an origin 0.5 m behind it. The game's animals use root
    motion off with a mounted Global marker and play where they sit. The script's teleports cannot move a cat that a
    scene or workspot holds.
  - V moved in builds 2 and 3: the clip keeps V's root on the shared origin (next to the cat) until 3.83 s and only
    then moves it under V's body. Cutting the clip at 3.7 s left V's root on the cat.
  - Range and repeat: followed from the push (the cat drifted out of range) and the tight 0.35-1.1 m window.
- The fix:
  - The cat's event matches the game's: root motion off, mounted Global marker, blends 0.5 s.
  - V's event matches the game's q115 pet clip: root motion on, placement Blend from the cat entity, the whole
    5.63 s clip, FPP control, tier 4 FPP cinematic with empty hands, `CopyPitch_CopyYaw`, 1 s camera blends,
    camera-space parallax. It also has own per-gender camera parameters: 20 + 21 samples interpolated from three
    keyframes each, measured from the referenced clip's camera joints and rounded to whole degrees.
  - V glides onto the clip's start within a 1 s blend-in and ends on that spot when the clip is over.
  - The clip pair only fits a V on the cat's left. So the scene now has 12 sections, one per 30 degrees: each turns
    V's origin around the point where the hand meets the cat's back, which stays put. A chain of fact conditions
    (`questConditionNodeDefinition` in `scnQuestNode`s, `apco_pet_scene_dir` == k) picks the section (replaced by
    `apco_pet_scene_version` in the sixth build). The settle pause is gone.
- Script (`PetScene.reds`):
  - `ApcoLogic.PetAnimVariant` picks the section whose spot lies in V's direction (at most 15 degrees off) and sets
    `apco_pet_scene_dir` before the request.
  - Conditions: 0.3-1.5 m from the cat's back, the same floor (0.25 m), V roughly facing the cat (cos 0.5).
  - Checks against the game's static collision: a clear way to the spot (rays at 0.35 and 1.2 m), floor within
    0.3 m of V's feet there (ray down), and room to stand (box from 0.5 to 1.5 m). The navmesh is logged only.
  - Any failure means petting without the animation, plus a log line with the reason and all measurements.
  - No teleports of the cat any more. After the scene V is put back where V stood only if V ended neither within
    0.5 m of the spot nor within 0.2 m of the start (e.g. the timer cut the clip).
  - Debug lines: the version and its angle error, the spot, each check, a clip check 2 s in (V's root vs. the
    version's origin, the cat vs. its spot), and V and the cat after the scene and a second later.
- Sixth build after the fifth in-game test (arms visible, V and the cat stayed put, but the hand stroked behind and
  above the cat curled in its basket; a bit too far away the prompt showed but nothing played). Root causes, from the
  debug log and the game's cat clips measured offline (own sampler on WolvenKit's glTF export; nothing copied):
  - The hand aimed at a fixed point 0.25 m behind the cat's root: the back of a sitting cat. A cat lying or
    sleeping in its basket has its back much lower and farther forward; the sleeping cat lies on its side, its flank
    0.18 m to the side and only 0.06 m above its root.
  - V's clip was snapped to the ground under V's spot, here the basket rim about 0.25 m above the cat's floor, so
    the hand passed above the cat.
  - The prompt reached 3 m, the animation only 1.5 m, and failed checks fell back to petting without animation.
- The fix:
  - 48 scene versions: 12 directions times 4 cat poses (sit, stand, lie, sleep). Each moves V's clip so that the
    hand meets that pose's back (sleep: the top of the flank). A binary tree of fact conditions
    (`apco_pet_scene_version` >= n, at most 6 levels deep) picks the version.
  - V's height comes from the cat: Z snapping off, the version's origin at the cat's root height plus the pose's
    offset. The 30-degree direction steps move only V's spot, never the hand point.
  - The script reads the cat's back from its UI slot on the spine (`roleMappin`) and whether a workspot holds the
    cat (`IsActorInWorkspot`), and picks the nearest pose (within 0.1 m; otherwise no prompt). A free cat counts as
    sitting (the scene's sit clip). Directions: the nearest version and its neighbours within 45 degrees, the first
    whose spot passes the checks.
  - Spot checks as before, but the floor at the spot must lie within 0.2 m of the cat's root. After the scene,
    V's feet up to 0.4 m below the floor there are lifted onto it.
  - Debug lines: the measured back, the pose, how far V's hand misses it (sideways and in height), the version, and
    in the clip check V's height vs. the planned one and the cat's spine vs. the pose.
- Prompt range = animation range: `ApcoPetScene.Fit` runs every check (0.3-1.5 m from the hand point, facing, same
  floor, known pose, way, floor and room at the spot) on each prompt-loop pass (spot checks cached while V and the
  cat stand still), and the prompt and the hand show only when all pass (once shown: 0.15 m and cos 0.35 of
  slack). `PetPromptGate` and the 3 m range are gone.
- Setting `petAnimation` ("Petting: animation (experimental)") removed, and with it petting without the animation.
  Pressing Pet sends the scene request first; the purr, message and buff follow only when it went out. Whether the
  scene can run is asked once per session: the script sets `apco_pet_scene_request` to 2, the phase answers with
  `apco_pet_scene_ready` = 1 without playing. Without an answer (no ArchiveXL or no archive) there is no Pet prompt,
  one log line says why, and the script asks again every 10 s. An unanswered request or a hanging scene marks the
  scene as not ready again.
- "Petting: cooldown" default 10 -> 0 in-game minutes (owner: like the iguana; the 3 s minimum stays). The session
  log line said "loaded v0.2.7"; it now says 0.2.8, and a test keeps it equal to the newest CHANGELOG version.
- "Pet Your Cat" (Nexus 6198) is recommended as an optional companion; this mod never touches its files or the vanilla
  cat scene it replaces.
- Tests: the prompt range (= the animation range), the marker's widget/profile/icon/state, its lifecycle, the scene
  handshake and the ping, the hanging-scene limit, the scene stages, the generated phase and scene (facts, sockets
  and input ordinals, the version tree walked for every version, the ping answer, timer and cuts, performers, event
  ids, anim set flags, the cat in place, V's Blend origin and height per version, the first-person camera fields,
  the whole clip, own values only, ArchiveXL file), the pose and direction choice and spot geometry (script vs.
  scene), the spot checks and the after-scene rule, the removed setting, the cooldown default, the log version and
  the new settings.

## 0.2.7 (unreleased)

### Summary

- Fix: the Pet prompt could stay away for good once you had looked at any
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
been seen working in the game; the causes were found offline and over four in-game test rounds. **Confirmed in the
game (owner, 2026-12-19):** the prompt shows like the iguana's and petting works.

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
