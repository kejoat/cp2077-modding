<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 0.3.13 (unreleased)

### Summary

- Quickslot list in the inventory: new Alcohol button (a glass) next to Food. Food now lists food and drinks without
  alcohol.
- The button shows only while you carry alcohol. It is the same split as in the backpack with SSF; neither mod needs the
  other.

### Details

Issue #176. Checked in game (2.50). `CPLogic.AlcoholFilter` (41) next to `FoodFilter` (40), both outside the game's
`ItemFilterCategory`. Alcohol = item tag `Alcohol` (its item type is `Con_Edible`, like food). `ChooserFilterKeeps` takes the
new flag, `CyberpsychoFoodButtons` (was `CyberpsychoFoodButton`) adds both buttons after Consumables. Icon: the game's record
`ChoiceIcons.BarIcon` (map-pin atlas, part `bar`), no new TweakXL record. When the last alcohol leaves the list, it goes back
to All items, as for every vanished button. Compile-checked against game 2.50 and 2.51 (scc) and with redscript 1.0.5.

## 0.3.12 (unreleased)

### Summary

- Quickslot cells on the HUD now hide while controlling a camera, turret, or remote-controlled vehicle, matching the
  game's own quick-access HUD, and reappear when returning to V.
- Using quickslots, cycling grenades, and activating Sandevistan or Berserk are blocked while controlling a device or
  remote-controlled vehicle; Overclock stays available while hacking through a camera.
- During a cyberpsychosis episode, aim and trigger takeover pauses while controlling a device or remote-controlled
  vehicle.

### Details

Issue #173. Vanilla hides its quick-access cells in `ChargedHotkeyItemConsumableController` / `...GadgetController`
via `IsControllingDevice()` (`PlayerStateMachineDef.IsControllingDevice` and remote-controlled vehicle signals).
- `Logic.reds`: added `CPLogic.IsControllingDevice` and a 5th parameter `controllingDevice: Bool` to `CPLogic.RowShown`.
- `QuickslotHud.reds`: `HotkeysWidgetController` listens to `PlayerStateMachine.IsControllingDevice`,
  `PlayerStateMachine.EntityIDVehicleRemoteControlled`, and `UI_ActiveVehicleData.RemoteControlledVehicleData`
  (initializing from `m_isRemoteControllingVehicle`) to refresh the HUD immediately on entry/exit, and unregisters
  those listeners in `CyberpsychoDetachHud`; `CPQuickslotHud.HostRemoteControlling()` exposes the host state.
- `Quickslots.reds`, `Healing.reds`, `Abilities.reds`, `OsKey.reds`, `Takeover.reds`: `CPQuickslots.IsControllingDevice`
  blocks quickslot input, `Use`, `CycleGrenade`, `UseAbility`, `CanUseItemNow`, `CanUseHealingNow`, Berserk/Sandevistan
  activation (leaving Overclock available), and skips/pauses cyberpsychosis takeover.
- `System.reds`: startup log updated to `v0.3.12`. Compile-checked on redscript 0.5.32 and 1.0.5; Python unit tests
  updated in `cp_ref.py` and `test_cyberpsycho.py`. Verified in game.

## 0.3.11 (unreleased)

### Summary

- First ripperdoc visit with "Compact layout" on: the game's green tutorial frames now surround the right body part, with
  all its slots, however many there are.
- The tutorial frames around the capacity and armor bars follow the bars, which the compact layout moves outward.
- With "Compact layout" off, the tutorial looks exactly as in the game.

### Details

Issue #170. The game shows these frames with `UISystem.ShowTutorialBracket` (type `WidgetArea`); each frame is drawn 35
units outside of an empty canvas with a `TutorialArea` controller, at a fixed margin in `wrapper` of
`ripperdoc.inkwidget`. New file `Tutorial.reds`: before the game shows them (`ShowMainScreenTutorials`), the areas of
eyes, hands and the integumentary system are put around the first row of that body part, computed from the same layout
as the slots (`CPLayoutLogic.Frame*`), so it needs no drawn slots and works at any resolution. The meter areas move as
far as the meters did, narrowed at the screen edge. Only while the tutorial runs and the compact layout is on. 1.5 s
after each show the drawn slots and frames are compared (once more if needed); a frame that does not hold its slots is
hidden. The game's calls always run, quest facts are only read. Debug log: "tutorial frame ..." lines.

## 0.3.10 (unreleased)

### Summary

- With Cyberpsychosis on, the capacity bar on the Cyberware screen now shows your real capacity: the thick line and its
  number sit at 100 %, no longer at a number with the overload added.
- Above it you see Edgerunner's free part in red and the overload that can trigger an episode in blue.
- Without the Edgerunner perk, its locked red block stays in place but fades behind the blue part. Point at the red part
  or its lock and it comes to the front while its hint is shown.
- Point at the blue part to read how many points it allows (with your "Maximum overload" percentage), how many you use
  and what they do. The hint looks like the game's own and has its own icon.
- New setting "Upgrade arrow only at a ripperdoc" (on by default): the pulsing yellow upgrade arrow on cyberware no longer
  blinks in the inventory, where upgrading is not possible. It stays at ripperdocs. Off: as in the game.

### Details

Issue #159. The arrow is the looping animation `itemDisplay_upgrade`, started by
`InventoryItemDisplayController.SetUpgradableCyberware(RPGManager.CanUpgradeCyberware(..))` from
`CyberwareInventoryMiniGrid.SetupData` / `OnSlotSpawned` (first draw) and `UpdateData` (every redraw, cells reused); no
other screen calls it. Hook (`Anywhere.reds`, `CyberpsychoCellArrow`): after each draw the existing cell-look steps (our
`OnSlotSpawned` wrap, the `UpdateMinigrids` wrap) call `SetUpgradableCyberware(false)` on the cell, which stops the
running animation, only when the grid's screen is `Inventory` and the setting is on (`CPLogic.HideUpgradeArrow`). `RPGManager.CanUpgradeCyberware` and the tooltip are untouched. Upgrading from the
inventory is not possible even with "Equip cyberware anywhere" (the game offers the upgrade hint and key only on the
`Ripperdoc` screen), so there is no exception for it (owner decision). The setting sits in "Cyberware screen". The setting is read when the screen draws.

Issue #157. The game draws the line and the red block at the right height, but writes "capacity + whole allowance" on
the line (124 + 31 = 155 in the report), always makes the red block 50 points high, puts line and number on top of red
once Edgerunner is bought, and draws every row in a locked red block as locked, also installed ones. New file
`CapacityBar.reds`: wraps of `RipperdocMetersCapacity.SetCapacity` (scale and red height), `SetMaxZone` (line at the
capacity) and `ConfigureBar` (number, blue rows for installed cyberware and the preview), own widgets for the blue block
and the lock in front of it. The lock is the game's own picture in its size, colour and opacity and sits in the middle of the whole red part; while red or the
lock is hovered, blue steps back and the game's red gets its full look (only opacities and row colours change, so the
hit areas cannot make it flicker). New file `CapacityTooltip.reds`: the hover text is a second copy of the game's
Edgerunner tooltip widget under an own name in the screen's tooltip manager, without the perk tree part; the game's
tooltips are not touched. New file `archive/pc/mod/cyberpsycho-ui.archive` with the icon (own picture, built by
`assets/build.ps1`); its outline is the game's perk frame, drawn over the picture. Without the archive the tooltip has no
icon. The icon place closes only when Codeware's resource depot says the archive is missing (never from a check of the
image itself: it holds its atlas only while visible, and hiding releases it; the first version closed it before the
tooltip was ever shown); the picture is requested again on every show. The debug log tells the depot answer once per
screen and, 0.5 s after each show, whether the picture is loaded. The text names the percentage only when the points are that share (not for an overload kept above a lowered
slider). Red follows "Free over-capacity (Edgerunner)",
blue is what else may be installed ("Maximum overload", or more while more is installed). The scale grows so that all
parts fit at high capacities. With Cyberpsychosis off the bar is the game's own; only an overload that is still
installed is shown as installed (red rows) and no longer added to the number. Display only: allowance, risk and the
equip check are unchanged. Pure rules in `Logic.reds` (`CapBar*`), unit-tested; compile-checked against 2.50 and 2.51
(redscript 0.5.32 and 1.0.5). Seen in game (2.50): number, line, blue and red; not the second round (lock, hover order,
new tooltip and icon).

## 0.3.9 (unreleased)

### Summary

- Shorter setting descriptions and names, so they fit on the Mod Settings page and are not cut off.

### Details

Issue #130. Mod Settings shows about two lines of a setting's description in the page header (about 235 characters at 21:9, then "(Confirmation Required)" is added; inferred in game) and wraps labels from about 40 characters. Every description is now 200 characters or less and every label 36 or less (checked by `scripts/tests/test_mod_settings_advanced.py`); longer detail lives in the README. Some setting names are shorter too (see the README settings table).

## 0.3.8 (unreleased)

### Summary

- Right after loading a save the quickslot bar no longer flashes placeholder slots with "NO ICON" pictures and
  "[INVALID INPUT]" key labels. It now appears once, in its final state.

### Details

Issue #125. `CPQuickslotHud.Build` created the row and all cells visible with the game's default `HotkeyItem` (placeholder
icon, count 1) and key displays without a key (INVALID INPUT) when the player attached, but the first
`RefreshHud` only runs after the quickslot data is loaded (`m_loaded`), so those defaults showed for a few frames. The
row and every cell root now start hidden; `SetRowVisible` and `SetSlot` show them in the same refresh that sets their
item, count and key, so there is no added delay once data is ready. Fast travel, vehicles and settings changes reuse
the same paths (rebuild on attach, refresh as before). Unit test added; compile-checked (redscript 0.5.32; 1.0.5 shows
no errors in QuickslotHud.reds), not seen in game.

## 0.3.7 (unreleased)

### Summary

- The settings page is shorter: the fine-tuning numbers (cyberpsychosis timings and risk values, capacity per level,
  quickslot HUD position and layout, healing charges and recharge times, Berserk and Overclock thresholds and
  intervals), a few rarely changed switches, slot repair for old saves and the debug log are now behind a new switch
  "Show advanced settings" (last category, Advanced, off by default). All values stay as they were.
- Still on the page: Cyberpsychosis and its main switches, capacity and slots, the cyberware screen and ripperdoc
  options, quickslots with their keys, the Berserk and Overclock triggers, the ability and arm keys, the screen effects.

### Details

Issue #106. New field `showAdvanced` (Bool, default off) as the first row of a last category "Advanced" (the former
"Debug" category, same `category.order`); every advanced option gets `@runtimeProperty("ModSettings.dependency",
"showAdvanced")`, so Mod Settings hides its row while the switch is off (hidden, not greyed; the page updates at once,
checked in game with diagnostics 0.1.10). No field was renamed or retyped and storage is per class and field, so all
saved values stay. Mod Settings lists a category header even when all its rows are hidden, so categories that would be
empty moved into Advanced ("Cyberware slot repair (old saves)": "Repair cyberware slots (old saves)"). 49 options
advanced, 60 visible. The quickslot status row, Clear a slot and every key stay visible: `CPWriteQuickslotRows` and
`CPMigrateKeys` go through `ModSettings.GetVars`, which leaves out hidden rows. `showAdvanced` is not part of
`Snapshot()` (it only shows or hides rows). The two interval rows lost their "Advanced:" name prefix. No master-switch
dependencies were added: Mod Settings takes one condition per row, so the Cyberpsychosis sub-options depend on the
advanced switch only where they are advanced. Compile-checked (redscript 0.5.32 and 1.0.5), unit-tested, not seen in
game.

## 0.3.6 (unreleased)

### Summary

- Tech (charge) weapons fire during the takeover: V holds the trigger for 0.4 to 1.2 s and releases it, again and
  again in the usual bursts and pauses. Before, a Tech gun never fired.
- Other weapon types are unchanged.

### Details

Issue #107 (owner: a Tech shotgun never fired). Cause (2.51 scripts): `ChargeDecisions` is only enabled by the fire
input (its own listener) or a trigger-mode change, and the charge states leave to Shoot when
`GetActionValue("RangedAttack")` is 0 again. The takeover has no input, so nothing started or released a charge.
Now, for a gun whose current trigger mode is Charge (`CPTakeover.IsChargeMode`): the burst is a hold of
`TakeoverChargeSeconds` (0.4-1.2 s), then the pause as before; at each hold the current trigger mode is published
again on the weapon's blackboard (forced) so `UpdateOnEnterConditionEnabled` runs; seven hooks answer for the input
(`ChargeDecisions` UpdateOnEnterConditionEnabled / EnterCondition / ToShoot / ToChargeReady, `ChargeReadyDecisions`
ToShoot, `ChargeMaxDecisions` ToShoot, `DischargeDecisions` EnterCondition): held = the takeover's trigger, released =
not held. Vanilla's other checks stay (shoot state, magazine, charge pool). After the takeover the enter check
disables itself unless the real fire input is held. The debug log has `takeover charge start` / `charge release`.
All charge guns use these states (Tech pistols, rifles, shotguns, sniper rifles); Power guns, Smart guns and the
rest do not. No bows or thrown weapons are used by the takeover. Compile-checked (0.5.32 and 1.0.5: no errors in the
mod), 280 tests pass, not seen in game.

## 0.3.5 (unreleased)

### Summary

- During a cyberpsychosis episode V can no longer be knocked down or stunned. It ends with the episode.

### Details

Issue #105. The episode's status effect (`Cyberpsycho.PsychosisEpisode`, psychosis.yaml) gets two stat modifiers,
`BaseStats.KnockdownImmunity` and `BaseStats.StunImmunity` (additive 1), the same stats the game's own "Unstoppable"
effect (`UnstoppableEffector`) sets. The game refuses to apply a status effect whose `immunityStats` include a stat
that is above 0 on the target, so knockdown and stun effects never start. The effect is already removed on every end
path, so the immunity ends with it. Assumed, not verified: that the knockdown and stun effects list these two stats
(TweakDB was not readable offline); vehicle knockdown and ragdoll from physics are not covered. Compile-checked (0.5.32
and 1.0.5: no errors in the mod), tests pass.

## 0.3.4

### Summary

- A long, loud scream when the episode starts, chosen by V's voice: a male V gets a long quest scream from the game
  (`sq023_sc_10_scream_long`), a female V the long death scream of her own voice (`ono_v_death_long`). The scream is
  played three ways at once to be louder than before, and it is repeated once or twice later in a long episode.
- The old start (panic scream plus pain cry) is gone, so it does not cover the new scream.

### Details

Issue #104: the owner listened to exported candidates and picked these two. Compile-checked (redscript 0.5.32
and 1.0.5: no errors in the mod) and unit-tested, not heard in game. DESIGN.md "v0.3.4".

- `CPPsychosis.BigScream(female)`: female -> `ono_v_death_long`, male -> `sq023_sc_10_scream_long`; the gender is
  `PlayerPuppet.GetResolvedGenderName()` (body gender; assumed to match V's voice, not verifiable from script). Each
  event plays one of several recordings at random; the owner's pick is one of them.
- Playback: `GameObject.PlaySoundEvent` on V, `AudioSystem.Play(name, V)` and `AudioSystem.PlayOnEmitter(name, V,
  "Head")` (three instances, about +3 to +5 dB over one). The debug log line `long scream (start|repeat n) ... paths:`
  names them. The start sting `quickhack_cyberpsychosis` stays (an effect, not a voice); the ordinary screams every 2
  to 5 s wait 4.5 s after a long scream.
- Repeats: at 40 % of the episode (episodes of 20 s or more) and at 75 % (60 s or more): `CPLogic.PsychoBigScreamAt`.
- No volume setting: the audio parameters found (`VO_Volume`, `SFX_Volume`, `Main_Volume`) are the player's global
  sliders and would change everything; layering is the only per-sound boost.
- Version string in the session log: 0.3.4.

## 0.3.3 (unreleased)

### Summary

- Cyberpsychosis takeover in waves: a round of 1 to 3 short bursts, then you get control back for a few seconds,
  then the chrome takes over again, until the episode wears off.
- The view no longer snaps from target to target: it turns over about half a second, a bit past the target and back,
  and sometimes lingers on empty space.
- "Free ammo during takeover" is now off by default.
- Louder screams: each one plays twice at once plus one of V's own pain or attack cries; a new start scream (the old
  one did not play).
- Setting "Takeover: magazines" is replaced by "Takeover: bursts per round".

### Details

Owner test of the first 0.3.2 build (#100): firing works, "aiming and random shooting pretty good (not too
precise)". Compile-checked (redscript 0.5.32 with the full installed set, with and without Cyberware-EX; 1.0.5: no
errors in the mod) and unit-tested, not seen in game. DESIGN.md "v0.3.3".

- Rounds: `CPLogic.TakeoverRoundBursts` (1 to the new setting `psychosisTakeoverBursts`, default 3, 1-5), then
  `Rest` for 4-8 s (`TakeoverRestSeconds`: flags off, status effect off, look-at broken, `QuestForceShoot` off), then
  `StartRound` (weapon chosen again) until the episode ends; melee rounds 3-6 s. The magazine count no longer ends
  anything (still logged); `psychosisTakeoverMags` is gone (a new field, so it starts at its default). Safety cap
  200 s.
- Smooth turns: each new focus starts from the current view and is reached over 0.4-0.8 s with an in-out-back ease
  (`TakeoverEase`, small pull back, about 5 % overshoot); a person holds 1.2-2.4 s, empty space 1.5-3 s (was 0.5-1.4
  s for both).
- Free ammo default: off (owner).
- Sounds: the owner's log shows every scream was sent, including the 0.3.2 start scream `ono_v_death_long`, which
  was not heard (likely tied to the death state). Now: start = `ono_v_fear_panic_scream` + `ono_v_pain_long` +
  `quickhack_cyberpsychosis` (the cyberpsychosis quickhack's effect sound); each scream plays twice (on V's entity
  and through `AudioSystem.Play`) plus a voice-over bark on the dialogue bus (`PlayVoiceOver`, `onPlayerHit` for
  screams and pain, `meleeAttack` for attack and effort shouts). Death events dropped. The game's sound metadata has
  no loudness value; louder variants of V's events do not exist. NPC cyberpsycho voices are not used on V.

## 0.3.2 (unreleased)

### Summary

- Cyberpsychosis takeover: V now really fires on its own, in short random bursts (1 to 2 seconds, a few quick shots
  with semi-automatic guns) with pauses of 2 to 3 seconds, sometimes longer, magazine after magazine, whether or not
  anyone is in the crosshair (in 0.3.1 it only fired when you pulled the trigger).
- New setting "Free ammo during takeover" (on): the takeover's shots don't cost your ammo reserve; magazines still
  empty and reload.
- No more aiming down sights: V sprays from the hip, the view jerks between people nearby and random directions with
  a wild wobble.
- Louder screams: a long scream when the episode starts, then a scream, shout or laugh every 2 to 5 seconds.

### Details

Owner test of 0.3.1 (#100). Compile-checked (redscript 0.5.32 with the full installed set, with and without
Cyberware-EX; 1.0.5: no errors in the mod) and unit-tested, not seen in game. DESIGN.md "v0.3.2: owner test of 0.3.1,
fixes".

- Firing: `SemiAutoDecisions` / `FullAutoDecisions` evaluate their enter condition only while it is enabled, which
  vanilla does only on fire input or the PSM blackboard bool `QuestForceShoot`. The takeover now sets
  `QuestForceShoot`, keeps the condition enabled (`RefreshEnterCondition` wraps), answers both `EnterCondition`s
  itself and keeps full auto running (`FullAutoDecisions.ToReady`). The trigger is no longer tied to the aim.
  Each shot is logged with Debug log.
- Bursts (owner design): 1-2 s (half for semi-auto, burst and charge trigger modes), pauses 2-3 s, one pause in five
  4-6 s (`CPLogic.TakeoverBurstSeconds` / `TakeoverPauseSeconds`, internal constants); each burst is logged with
  Debug log. The takeover still ends after its magazines or with the episode.
- Free ammo (new setting, on): the inventory count of each ammo type (`WeaponObject.GetAmmoType`,
  `TransactionSystem.GetItemQuantity`) is noted when its gun is first in hand and topped up with `GiveItem` when the
  takeover ends (magazines done, episode end, death, setting off, time limit), never below what V has then; not on
  load or session end (the loaded save keeps its own ammo). The restored rounds are logged.
- Aim: status effect `Cyberpsycho.PsychosisTakeoverAim` (`ForceAim`) removed. Spray focus every 0.5-1.4 s: one of
  the three best targets (65 %) or a random direction; sway 6 degrees at 100 % (was 2.5); look-at every 0.1 s with
  `maxDuration`; a Debug line once a second with the view's angle off the focus.
- Screams: start `ono_v_death_long` (the longest V scream, to 6.4 s); every 2-5 s (was 3-8) one of
  `ono_v_fear_panic_scream`, `ono_v_attack_long`, `ono_v_pain_long`, `ono_v_knock_down`, `ono_v_effort_long`,
  `ono_v_laughs_hard`, `ono_v_death_short` (from the game's `eventsmetadata.json`; `ono_v_breath_heavy` and
  `ono_v_attack_short` dropped as too quiet).

## 0.3.1 (unreleased)

### Summary

- During a cyberpsychosis episode your chrome takes over: V draws the fastest-firing gun from the weapon slots, aims
  at people nearby with a shaking hand (enemies and police first, otherwise anyone), fires, reloads and fires again
  for two or three magazines. Without a gun V goes at the nearest victim with a blade, cyberarms or fists. You cannot
  aim or fire yourself meanwhile, but you can still move. New settings: on/off, magazines, aim sway.
- V screams when an episode starts and shouts, groans and laughs every few seconds while it lasts (setting
  "Screams").
- Fix: a sprint started right after loading a save could stop by itself. The quickslot status row and the one-time key
  update are now saved only while V stands still.

### Details

Issue #100 (plus the screams, an owner request on #99). Compile-checked (redscript 0.5.32 with the full installed
set, with and without Cyberware-EX; 1.0.5: no errors in the mod) and unit-tested, not seen in game. Research and
decisions: DESIGN.md "Aim takeover and screams".

- New settings in "Cyberpsychosis": Take over aim and trigger (on), Takeover: magazines (3 = 2 or 3 at random, 1-5),
  Takeover: aim sway (100 %, 0-200), Screams (on).
- Firing: wraps of `WeaponTransition.IsSemiAutoAction` / `IsFullAutoAction` answer from the takeover instead of the
  RangedAttack input (the path vanilla uses for Valentino's Frenzy auto-fire), so the game's own shoot and reload
  states run; `PublicSafeDecisions` raises the lowered weapon. Bursts of 0.5-1.5 s with short pauses, only while the
  camera points at the target. Reload is the game's automatic one on an empty magazine.
- Aim: `TargetingSystem.LookAt` with an `AimRequest` at the target's chest plus a sway offset (three sines),
  re-sent every 0.05 s from the takeover's own delay callback; status effects `Cyberpsycho.PsychosisTakeover`
  (`FirearmsNoSwitch`, only with the gun in hand) and `Cyberpsycho.PsychosisTakeoverAim` (`ForceAim`, not for
  sniper rifles).
- Targets: `TargetingSystem.GetTargetParts` with `TSF_NPC()` within 35 m (melee 15 m), active NPCs only, no
  companions, friendly NPCs or children; hostiles and police first, visible first, then the nearest.
- Melee: `MeleeTransition.WantsToLightAttack` / `WantsToStrongAttack` answer with light-attack pulses within 3.5 m;
  about 8 s per "magazine". V is not moved.
- Fallbacks: a gun that cannot be drawn, has no ammo left or does not fire for 5 s is skipped (next gun, then melee).
  The takeover ends after its magazines, with the episode, on death, a scene, a load or when switched off.
- Screams: `ono_v_*` sound events (`ono_v_fear_panic_scream` at the start, then one of seven every 3-8 s, never the
  same twice in a row), stopped at the end.
- Log: takeover start, gun or melee choice, each emptied magazine, stop with shots fired; scream names with Debug
  log. The same lines reach the diagnostics mod's "Log cyberpsychosis rolls" (through `CPPsychosisApi.RollCount` /
  `LastRoll`, no diagnostics change).
- Issue #102: every Mod Settings write calls `ModSettings.AcceptChanges`, which re-runs the game's key-binding pass and
  can drop a held sprint (found for Apartment Companions). The quickslot "Assigned" row (`FlushRows`) and the
  one-time key migration (`MigrateKeys`) ran from the 0.25 s tick whenever no menu was open; the row is rewritten
  right after spawn when a save with other quickslots loads. Both now run only while V stands still:
  `CPQuickslots.PlayerStill` (player state machine `Locomotion` Default, not `IsMovingHorizontally`, not
  `MountedToVehicle`, out of combat; `CPLogic.WriteAllowed`). The tick retries every 0.25 s, so nothing is lost;
  without the blackboard nothing is written. Same gate as Apartment Companions 0.2.4, SSF 0.4.23, Loot and Crafting
  0.4.14, Choombox 0.3.15.

## 0.3.0 (unreleased)

### Summary

- New, off by default: **Cyberpsychosis** (its own category at the top of the settings page). Install cyberware past
  your capacity, also without Edgerunner (up to 25 % of your capacity), and risk psychotic episodes: rare at a little
  over (about one in three hours at 5 %), frequent when heavily chromed (about one in five minutes at 25 %), mostly
  when a fight starts, you get hurt or you kill. Edgerunner's free over-capacity (50 to 500) stays safe; never during
  Fury.
- An episode: warning signs, then a red screen, no healing items, grenades, gadgets or vehicles, a weapon in your
  hands, one NCPD star and fleeing civilians; afterwards a blackout and a short "drained" debuff.
- Black Lace raises the risk; Immunosuppressants, sold at every ripperdoc, lower it.

### Details

Issue #99. Compile-checked (redscript 0.5.32 with the full installed set, with and without Cyberware-EX; 1.0.5: no
errors in the mod) and unit-tested, not seen in game. Design, research and decisions: DESIGN.md "Cyberpsychosis".

- New settings category "Cyberpsychosis" (category order 1; every other category moved down by one): master switch
  (off), free over-capacity with Edgerunner (50, 50-500), maximum overload in % of capacity (25, 0-100), the two
  calibration points "minutes between episodes at 5 % / 25 % over" (180 / 5), cooldown (10 min of play), warning (5
  s), episode length (45 s), NCPD star, civilians flee, blackout (60 in-game minutes), drained debuff (60 s), Black
  Lace factor (2.0), sell immunosuppressants, immunosuppressant reduction (50 %). New fields start at their defaults.
- Over-capacity: one non-saved `HumanityAvailable` modifier on top of Edgerunner's own `Tech_Master_Perk_3_Humanity`;
  the ripperdoc capacity bar also takes `HumanityTotalMaxValue` while the feature is on. With the feature off, a save
  that is still over the vanilla limit keeps exactly the allowance it needs, with a message (else Edgerunner's health
  formula would cut max health by more than 25 %).
- Risk as a hazard rate in play time (expected interval log-linear between the two anchors), collected every tick
  and spent at stress rolls (combat start, damage, health below 35 %, kills via `ScriptedPuppet.OnKillRewardEvent`,
  handed over) or the 2-minute check; at most one expected episode per roll, so the mean interval is exact.
- Episode: player effect `hacking_glitch_low` + message + `RequestLastUsedWeapon` (warning); status effect
  `Cyberpsycho.PsychosisEpisode` (type Misc, not saved; VFX `perk_edgerunner`, the red Berserk look; tags
  NoInhalerOrInjector, NoGrenadeOrGadget, VehicleNoInteraction, NoTimeSkip, PreventFuryVFX, CyberpsychoEpisode);
  `PreventionConsoleInstructionRequest` Heat_1 when the police can react and no stars are active; `Terror` stimulus
  30 m every 5 s; weapon drawn again on empty hands. Blackout: `eyes_closing`, god mode, `SetGameTimeByHMS`,
  `eyes_opening` (out of combat only). Aftermath `Cyberpsycho.PsychosisAftermath` (move speed x 0.85, drunk level 1
  look).
- Immunosuppressant: `Items.CyberpsychoImmunosuppressant` + effect `Cyberpsycho.Immunosuppressed` (`psychosis.yaml`),
  names through a Codeware localization provider (`Localization.reds`); vendor entry added to every ripperdoc by the
  boosters' scriptable tweak, seeded once per save (`m_immunoVendors`), listed only while the feature is on.
- `CPPsychosisApi` (episode state, rolls, status, test trigger) for the aim takeover (#100) and the diagnostics mod.
- Left out: whispers as sound (no suitable game sound found), a holster lock by tag (the game's tag forces firearms
  and would lock melee builds out; the weapon is drawn again instead).

## 0.2.15 (unreleased)

### Summary

- Defaults changed for new users (vanilla-first). If you changed a setting yourself, your value stays; only settings still at their default move.
- Cyberware slots > Enabled is now off by default; operating system and arms slots start at 1 (vanilla).
- Healing items > Charges: Shared (vanilla). Automatic Overclock's two RAM triggers are off. Quickslots > Hide empty slots is on.
- Cyberware screen > Ripperdocs sell boosters is now off by default.

### Details

Docs (issue #96): prominent warning in the README (top, Requirements, Install, new Troubleshooting) that the mod is not
compatible with other Cyberware-EX customization files or presets, and a note on what override mode means for
Cyberware-EX users.

Issue #95: **defaults changed for new users** (vanilla-first). Users who changed a setting keep their stored value;
only settings still at their default move. Old -> new:

- Cyberware slots > Enabled: on -> **off** (no slot changes unless you opt in).
- Operating system slots: 3 -> **1**, Arms slots: 2 -> **1** (vanilla; turning Enabled on starts from vanilla counts).
- Healing items > Charges: Per item -> **Shared (vanilla)**.
- Automatic Overclock > "Quickhack failed for lack of RAM" and "Low RAM while healthy": on -> **off**.
- Quickslots > Hide empty slots: off -> **on**.
- Cyberware screen > Ripperdocs sell boosters: on -> **off**.

The setting descriptions now state the default.

## 0.2.14 (unreleased)

### Summary

- Fix: "Ripperdocs sell all lower qualities" no longer leaves out most optics, and no piece is listed twice.
- New setting Cyberware screen > Ripperdocs sell boosters: every ripperdoc also sells Stamina Booster, RAM Jolt and Capacity Booster (3 of each, refilled when the shop restocks).

### Details

Issue #91. Compile-checked (redscript 0.5.32 with the full installed mod set, with and without Cyberware-EX: 0
errors; 1.0.5: only the known errors in other frameworks and mods) and unit-tested (247 tests); **not yet seen in the
game**.

- **Fix: "Ripperdocs sell all lower qualities" left out most optics and listed some pieces twice** (issue #89, owner
  test of 0.2.12). Most optics (and many other entries) need "after the first visit at Victor's" besides their level
  band; 0.2.12 refused every entry with a second condition. Now an entry is added when its level bands are all below
  yours and its other conditions are met. The shops list many products twice (with and without that condition); each
  record is now added once. An entry whose item is missing on the vendor gets it. The debug line also counts the
  entries per body part.
- **New setting Cyberware screen > Ripperdocs sell boosters** (on by default): every ripperdoc's Trade tab also sells
  Stamina Booster, RAM Jolt and Capacity Booster, 3 of each at the game's prices, refilled when the shop restocks.
  A ripperdoc visited before gets them the first time its Trade tab opens (once per save, so a bought-out stack waits
  for the restock). Off: they are no longer listed, without a restart. Loot and Crafting's "No health items for sale"
  leaves them alone (it removes only MaxDoc and Bounce Back).

## 0.2.13 (unreleased)

### Summary

- With the Cyberware slots settings on and Cyberware-EX installed: skeleton up to 8 slots and hands up to 5.
- Compact layout: the extra slots go left and right of the body and in the hand row; the meters stay on top and the slots under them stay clickable.
- The capacity and armor meters are drawn above the slot rows again, so long rows no longer cover their numbers.

### Details

Issue #90. Compile-checked (redscript 0.5.32 with the full installed mod set, with and without Cyberware-EX: 0
errors; 1.0.5: only the known errors in other frameworks and mods) and unit-tested (241 tests); **not yet seen in the
game**.

- **Skeleton up to 8 slots, hands up to 5** (Cyberware slots settings; Cyberware-EX alone allows 6 and 4). The mod
  raises Cyberware-EX's maxima through its customization module, as for the other raised body parts; Cyberware-EX
  creates the extra slot records (a skeleton slot with its own License to Chrome boost) by itself. Without
  Cyberware-EX nothing changes.
- **Compact layout:** a skeleton of 8 is 4 slots left of the body plus 4 right of it in the hand row; 5 hand slots
  stay in one row. Their last slot reaches under the armor meter's value label (the meter's bars cannot move further
  out at 16:9). This extra room is only used when it gives a better layout; every layout that fit before stays
  exactly the same.
- **Meters above the slots:** Cyberware-EX moves the capacity and armor meters below the slot rows, so long rows
  covered their numbers and bars. With the compact layout on, both meters are drawn above every slot row again (and
  still below the item list and its panels). Their invisible hover areas are trimmed to the bars, so the slots under
  the value labels can still be clicked.

## 0.2.12 (unreleased)

### Summary

- New setting Cyberware screen > Ripperdocs sell all lower qualities (on by default): ripperdocs also offer the lower qualities of cyberware, not only your level band.
- New setting Cyberware screen > Buy back sold unique cyberware (on by default): unique cyberware you sell can be bought back at any ripperdoc for the normal price while you do not own one.

### Details

Issue #89. Compile-checked (redscript 0.5.32 with the full installed mod set: 0 errors; 1.0.5: only the known errors
in other frameworks and mods) and unit-tested (238 tests); **not yet seen in the game**.

- **New setting Cyberware screen > Ripperdocs sell all lower qualities** (on by default): a ripperdoc's stock holds
  every quality of its cyberware, but the game offers only the entries of your level band (from level 40 only
  Legendary). The mod also lists the entries whose only condition is a lower level band. Entries behind a quest and
  the game's "next quality" offers stay as in the game, as do its other rules (owned items left out, the shop's
  hidden tags).
- **New setting Cyberware screen > Buy back sold unique cyberware** (on by default): unique cyberware you sell
  (iconic pieces, and pieces no standard ripperdoc stocks, such as quest rewards) is remembered per save. Every
  ripperdoc then offers it for the normal price while you do not own one of it, also after a restock. The shops' own
  stock is not changed.
- Use SSF 0.4.19's "Ripperdoc: hide owned cyberware" with it, so the longer lists leave out what you already have.

## 0.2.11 (unreleased)

### Summary

- New setting Cyberware screen > Keep optics at ripperdocs (on by default): installed optics can no longer be removed at a ripperdoc, as in the base game, even with Cyberware-EX. Off: Cyberware-EX's removal works again.

### Details

Issue #86. Compile-checked (redscript 0.5.32 with and without Cyberware-EX; 1.0.5) and unit-tested; **not yet seen in
the game**.

- **New setting Cyberware screen > Keep optics at ripperdocs** (on by default, owner decision): installed optics can no
  longer be removed at a ripperdoc, as in the game. Cyberware-EX adds that removal (its own click handler, which runs
  before this mod's), so the mod now blocks a plain removal of an Eyes item in the screen's shared unequip step
  (`RipperDocGameController.UnequipCyberware`) with the game's "can't remove" notice. Replacing optics with other optics
  and removing the faceplate from its own slot still work. Off: Cyberware-EX's removal works again.

## 0.2.10 (unreleased)

- **Shorter setting name** (owner request): "Show the faceplate slot only when you own a faceplate" is now
  "Hide face slot without faceplate", so it fits in one Mod Settings row. Same setting, saved value kept.

## 0.2.9 (unreleased)

Owner test of 0.2.8 (2026-12-15): own key labels, Black Lace with the inhaler animation, the HUD cells and the allowed
healing items and grenades during Berserk, and the Food button are confirmed in the game (issues #38, #40, #59, #60,
#61 closed). Compile-checked and unit-tested (230 tests); **not yet seen in the game**.

- **Fix: the charge fill changed size inside the cell while it rose or fell** (issue #35). 0.2.8 drew the fill as one
  rectangle as wide as the frame at the fill line, so once the line reached the cut top corners (the top quarter) the
  whole fill, down to the bottom, narrowed with it. Now the fill is full width from below the cut corners, and the
  cut zone is five steps of 5 frame rows, each with a fixed width (the frame's width at the step's top row); only the
  top step follows the line. The fill so only grows or shrinks at its top, still inside the frame and its corners.

## 0.2.8 (unreleased)

Owner test of 0.2.7 (issues #35, #38, #59, #60, #61). The owner confirmed in the game that the charge fill now sits
inside the cell frame, "Optical Camo like Sandevistan", the Plus empty-cell icon and the aligned rows of the compact
Cyberware screen. Compile-checked (redscript 0.5.32: 0 errors; 1.0.5: only the 48 known errors in other frameworks)
and unit-tested (229 tests); **not yet seen in the game**.

- **Fix: the Overclock and Berserk HUD cells still showed E** (issue #38). The keyboard key label of the game's
  ability cell is bound to the game's ability action, and a label bound to an action shows that action's key and
  ignores a key set directly (0.2.7 set the key directly, so E stayed). The label is now bound to the mod's own
  Overclock / Berserk key action instead, the same way the game binds all its HUD key labels: the game itself draws
  the key set in Mod Settings, in its own style, and keeps it after its own HUD updates and after switching between
  keyboard and gamepad. Turning the option off binds it to the ability key again. Sandevistan keeps E.
- **Charge fill with a straight top edge** (issue #35). 0.2.7 stretched the frame's background picture to the
  charge, which squashed its cut corners. The fill is now plain colour with a straight top edge that rises from the
  bottom of the frame; near the top it narrows with the frame's cut corners, so it never reaches past the frame's
  edges or corners at any charge. Same colour and opacity as before (the game's).
- **New setting "Keep the HUD cells"** (Berserk, on by default, issue #60). The game hides the healing, grenade, car
  and radio cells during Berserk (also with the full HUD of "Allow ranged weapons"). On: they stay. A healing or
  grenade cell that Berserk blocks is shown red, the way the game shows any item that cannot be used right now; with
  "Allow healing items" / "Allow grenades" on, the game's healing and grenade cells now also look usable during
  Berserk (they stayed red although they worked). The red charge fill of the mod's own quickslot cells during
  Berserk is the same "cannot be used now" look of a blocked item (the game's cells use it too), not a colour theme
  of Berserk; it stays.
- **New setting "Black Lace with the inhaler animation"** (Quickslots, on by default, issue #59). Black Lace from a
  quickslot is used like a MaxDoc: V raises the Black Lace inhaler (the game's inhaler model with its Black Lace
  look) with the MaxDoc's hand animation, and Black Lace takes effect when it is inhaled. Its effects, duration and
  count are the game's; the healing item, its HUD cell and its charges are not touched, and the Body perk that reacts
  to healing items does not fire (as with Black Lace from the backpack). Where the game would not allow healing at
  that moment (Berserk without "Allow healing items", climbing, swimming, another item in use) Black Lace is used at
  once as before. The Black Lace records get the MaxDoc's inhaler model and timings through TweakXL
  (`blacklace.yaml`); only this quickslot use reads them.
- **Food button in the quickslot chooser** (issue #61). The chooser's filter buttons now have a Food button (food
  and drinks, the game's burger map icon) next to Consumables, which keeps the other consumables the way the
  backpack sorts them: healing items, boosters and Black Lace. The game has no food filter of its own (its backpack
  lists everything under Consumables), so the button and its icon record are the mod's. Without food in the list
  there is no Food button, without other consumables no Consumables button.

## 0.2.7 (unreleased)

Owner test of 0.2.6 (issues #35 to #40, #44). The owner confirmed in the game that all quickslots, item types and item
icons of 0.2.6 work, that their places on the HUD and in the inventory look right, that the 0.2.6 fixes for issues
#30, #32 and #33 work, and the short Overclock and Berserk flashes. Compile-checked (redscript 0.5.32: 0 errors;
1.0.5: only the 48 known errors in other frameworks) and unit-tested (221 tests); **not yet seen in
the game**.

- **Fix: the charge fill of the HUD quickslot cells sat up and left of the cell** (issue #35). The fill was an own
  rectangle with its own anchor and margins inside the cell's frame, which lays its children out differently. It is
  now built like the charge bar of the game's own cells (grenade, healing, cyberware): the same widgets, anchors,
  size (119 x 116 at full charge, rising from the bottom) and colour, drawn on top of the cell like the game's. Its
  opacity is the game's too (healing cells a little stronger than the others). All slot types with a charge use it
  (healing items, grenades, Projectile Launcher, Optical Camo). Difference left: the game clips a full-size image
  with a mask that a script cannot add, so the fill here is the same image scaled to the charge.
- **New setting "Optical Camo like Sandevistan"** (Quickslots, off by default, issue #36). On: the Optical Camo
  key turns the camo on and off. While it is on its charge drains, while it is off it refills, and it can be turned
  on again whenever charge is left. Only running completely empty locks it (red cell) until it is fully recharged;
  turning it off early never does. Drain and refill speed stay the game's (the camo's duration and recharge time:
  the game's camo charge already drains and refills at those rates; only its start needs a full charge). With charge
  left the mod applies the camo's own effect directly; a camo still running on an empty charge is ended. The HUD
  cell shows the charge left. The game's own gadget key still needs a full charge.
- **Clearer log for the Optical Camo key** (issue #36 note): the line after "Optical Camo ended early" was the
  key's usual one-line summary, not a second activation; the summary now says what the press did ("Optical Camo
  ended early, ... nothing started").
- **New setting "Black Lace flash"** (Screen effects, on by default, issue #37): using Black Lace shows the game's
  short MaxDoc flash (the game has no visible effect for Black Lace). Every use counts: quickslot, backpack, radial
  menu; not when a running Black Lace is restored on loading a save.
- **Fix: the Overclock and Berserk HUD cells showed E instead of their own keys** (issue #38). The game's ability
  cell has separate key labels for gamepad and for keyboard and mouse; the own key went to the first one found, the
  gamepad label, which is hidden on keyboard. The keyboard label now shows the own key, and goes back to the ability
  key when the option is turned off. An own key that the game's default keys also use (for example T: phone, Z:
  pocket radio) gets a warning line in the log; the settings text says so too.
- **Compact Cyberware screen: left and right rows line up** (issue #39). The arms now sit at the nervous system's
  height and the circulatory system at the integumentary system's (both 1260 / 1540 when the left rows move down to
  fit a long nervous system row, else 1200 / 1500). The upper rows and the legs row stay. A circulatory system of 7
  no longer rises above the others: it starts right of the legs and may reach about 40 units into the x range of
  the marks at the right screen edge. Inventory and ripperdoc.
- **Nervous system up to 7 slots** (issue #39, with Cyberware-EX): the maximum is raised through Cyberware-EX's
  slot settings like the other raised maxima, and the slider goes to 7. Seven cells fit one row. Nothing installed
  moves; a 7th slot appears only when the setting asks for it.
- **New settings "Allow healing items" and "Allow grenades" during Berserk** (Berserk, both off, issue #40).
  Berserk blocks them through the restriction tags NoInhalerOrInjector (healing key) and NoGrenadeOrGadget
  (grenade key), and grenades a second time through its melee-only rule (the left hand). With an option on, that
  block is lifted while it comes only from Berserk (for the grenade key only with a grenade on it); the game's own
  keys and the quickslots both follow it. Charges, costs and recharge times stay the game's.
- **"Empty quickslot icon": Plus is the default, Pill and None are gone** (issue #44, owner decision). None did not
  work: the game's own empty image of the copied grenade cell stayed visible. Choices now: Plus, Food, Inhaler,
  Grenade. **One-time reset:** the setting has a new internal name again, so every stored choice starts over at Plus
  once (pick Food, Inhaler or Grenade again if you had them).

## 0.2.6 (unreleased)

Owner test of 0.2.5 (issues #29 to #34). Compile-checked (redscript 0.5.32: 0 errors; 1.0.5: only the 48 known
errors in other frameworks) and unit-tested (209 tests); **not yet seen in the game**.

- **Fix: a Cyberware cell stayed empty after an equip** (issue #34). The log showed every pick in the clicked slot
  within 1 to 3 frames, but the cell was drawn empty and only showed the item after another cell changed, so the next
  pick into that "empty" cell replaced the item. Cause, from the game's scripts: the screen's refresh after an equip
  sets each cell up from its own item list; for License to Chrome skeleton cyberware the boosted copy is a new item
  that list learns about a little later, and the screen hears of the equip through a delayed signal that can skip
  the wait for the copy, so the refresh drew the slot empty and nothing drew it again (inferred). The equip watcher
  now also checks the cell: if the item is in its slot and the screen has finished but the cell does not show it,
  the body parts are redrawn the way the game does after an equip (cells, capacity and armor bars, item list), at
  most three times. Inventory and ripperdoc. Log: "... its cell looked empty ...; body parts redrawn".
- **Fix: empty Cyberware cells looked different** (issue #32): no "+" when the screen opened, later a "+" in a small
  square on most cells. The inventory's Cyberware tab is drawn as a read-only screen (empty cells get a "socket"
  picture instead of the "+" and the circuit background), and a redraw after an insta-swap never undid that, so the
  socket stayed under the new "+". Not Cyberware-EX's style and not the compact layout. With insta-swap on, every
  empty cell now looks like the ripperdoc's empty cell from the first draw (dark background, circuit lines, a free
  "+"), and every installed item keeps the inventory's look after a redraw too.
- **New setting "Hide tooltips of empty slots"** (Cyberware screen, on by default, issue #33): no "No cyberware to
  install" tooltip on empty slots, inventory and ripperdoc. The game's request for that tooltip is skipped; the hover
  itself (highlight, hints, gamepad navigation) is unchanged. Installed cyberware, perk-locked slots and the body-part
  labels keep their tooltips.
- **Fix: a used-up quickslot kept the item's picture, stretched, in a red frame** (issue #30). When the last item of a
  slot is used (food, grenade, healing item), the HUD cell now looks empty at once: no picture, no count, no red frame
  (the slot stays assigned and fills again when you get the item). The stretched picture was the cell's own fallback
  image showing the item's icon.
- **"Empty quickslot icon": new choice None, the new default** (issue #31, owner decision): an empty cell shows only
  its frame and key, in the inventory and on the HUD. The other choices stay. The setting has a new internal name, so
  a choice saved by 0.2.4 / 0.2.5 is not taken over.
- **Optical Camo key toggles** (issue #29): pressing the slot's key again while the camo runs ends it early. The mod
  removes the camo's status effect the way the game removes camo effects; the charge then refills from what is left,
  as after a normal end. The game's own gadget key cannot do that. A second press within half a second of the start
  is ignored. The Cool perks' own camo is not touched.

## 0.2.5 (unreleased)

- **Fix: the game crashed at the main menu with 0.2.4.** The input file used `IK_None` for the unassigned Overclock and
  Berserk keys, which the game's input system does not take. "Unassigned" is now F24, a key code no normal keyboard
  has; Mod Settings shows it as F24, and both None and F24 count as no key (the HUD cell stays hidden). The reset key
  on the row still sets it back to unassigned. The log line names the right version again.

## 0.2.4 (unreleased)

Owner test of 0.2.3 (issues #26 and #17) with screenshots and the log. Compile-checked (redscript 0.5.32: 0 errors,
with and without Cyberware-EX; 1.0.5: only the 48 known errors in other frameworks) and unit-tested (200 tests); **not
yet seen in the game**.

- **Fix: cyberware goes into the cell you click** (issue #17). The log showed that the skeleton boost arrives at once;
  the picks for cells 5 to 7 landed in slot 3 or 4 because the Cyberware screen never uses the clicked cell: the game
  (and Cyberware-EX) puts an item into the lowest empty slot of the body part, and only uses the selection when no
  slot is empty (then as a list position). Now an item goes into the clicked cell's own slot, whatever row the compact
  layout draws it in; an item of the same kind already installed is still replaced in its own slot. Works for every
  body part, at a ripperdoc and in the inventory. The "equip:" log line names the clicked cell; a mismatch between a
  cell's place and its slot would be logged. The 0.2.3 watcher stays (it only acts if the screen really waits).
- **Quickslots: at most six, keys 5 6 7 8 9 0.** Stored old default keys (slot 4 to 6 on F6 / F10 / F4) are moved to
  8 / 9 / 0 once per save; keys you chose yourself stay. Slots 7 and 8 are gone.
- **Overclock and Berserk keys unassigned by default** (were Num 3 / Num 4; a stored Num 3 / Num 4 is cleared once
  per save). Clear a key with Mod Settings' reset key (R or middle mouse). A cell of an ability taken off the ability
  key shows on the HUD only while its key is set, with that key, after the Sandevistan cell.
- **Slot items:** Sandevistan, Berserk and the cyberdeck are no longer quickslot items (a slot that holds one is
  emptied on load); **Optical Camo** is new (activated like with the gadget key). The **Projectile Launcher fires at
  once** from its slot (one shot; the grenade key keeps its grenade) instead of being put on the grenade key.
  Blood Pump stays.
- **Item chooser:** the backpack's filter buttons (All items, Grenades, Consumables, Cyberware; only those present).
- **Inventory cells:** the key label sits at the same inset inside the top left of every cell's frame.
- **HUD cells:** the item icon and count badge are drawn inside our cells like in the game's cells (they were shifted
  half a cell down and right).
- **New setting "Empty quickslot icon"** (Quickslots): Pill (default, the backpack's consumables icon), Food, Inhaler,
  Plus, Grenade (the old look). One new icon record via TweakXL (`r6/tweaks/Cyberpsycho/icons.yaml`).

## 0.2.3 (unreleased)

Owner reports (issue #17): skeleton slots 4 to 7 took no item; Berserk with ranged weapons allowed hid much more of
the HUD than the crosshair (for example the loot markers). Compile-checked (redscript 0.5.32: 0 errors, with and
without Cyberware-EX; 1.0.5: only the 48 known errors in other frameworks) and unit-tested (187 tests); **not yet seen
in the game**.

- **Fix: skeleton slots 4 to 7** (raised through Cyberware-EX). Cause, from the game's scripts: skeleton slots carry a
  "power-up" that, with the perk License to Chrome at level 3, swaps the installed item for its boosted copy, and the
  Cyberware screen waits for that copy before it finishes the equip (refreshes the slots and the list, allows the next
  equip). For the slots Cyberware-EX adds, that power-up evidently did not run, so the screen waited for ever: the
  slot looked empty and the item was gone from the list until the screen was rebuilt. Why Cyberware-EX's power-up
  does not run could not be found by reading (its records look right); the fix does not depend on it:
  - every equip from the Cyberware screen (inventory and ripperdoc) is watched for up to 90 frames;
  - in an extra skeleton slot, if the boost has not come after 20 frames, the mod starts the game's own power-up for
    that slot once (the same call the game and Cyberware-EX use when the perk reaches level 3);
  - if the screen still waits at the end it is refreshed the way the game does it after an equip; if the item did not
    land at all, a notice and a log line say so, and the item shows in the list again (it never left the inventory).
  No slot, record or save data is changed by the mod. The 0.2.1 check called a boosted copy "did NOT land"; it now
  counts as landed. Log lines start with "equip:".
- **Berserk keeps the full HUD** with "Allow ranged weapons" on. The game's HUD data shows that Berserk's HUD mode hides
  every HUD element except the health bar, the quickslot cells, the minimap and interaction prompts: crosshair, ammo
  counter, hit markers, damage numbers, world markers (loot, quests), quest list, notifications and more. No element
  is shown only in that mode. 0.2.1 lifted the mode only while a gun was in the hands; it is now lifted for the whole
  Berserk while ranged weapons are allowed, and put back when the option goes off or Berserk ends. Berserk's screen
  effect is separate (Screen effects settings); the healing and grenade cells stay hidden (both stay blocked).

## 0.2.2 (unreleased)

Owner report (issue #17): with two or more arm slots and several arm cyberwares (Gorilla Arms plus Mantis Blades, or
plus a Projectile Launcher) there was no way to switch: after holstering, the arm key 4 always drew the Gorilla Arms.
Compile-checked (redscript 0.5.32: 0 errors, with and without Cyberware-EX; 1.0.5: only the 48 known errors in other
frameworks) and unit-tested (175 tests); **not yet seen in the game**.

- **Cause:** the game's arm key asks for "the active melee arm", which is always the first arm slot holding a melee
  arm, and puts it away when it is already out. Cyberware-EX adds arm slots but keeps that rule. So a second melee arm
  could never be drawn. (The Projectile Launcher is not affected: it is used from the grenade key.)
- **New: Arm switching** (Mod Settings category "Arm switching", on by default):
  - the arm key draws the melee arm you **used last** (the game keeps that record in the save itself) instead of
    always the first;
  - **Cycle arms with the arm key** (on): while a melee arm is out, pressing 4 again draws the next installed melee
    arm instead of putting it away; put arms away with the holster key (B). With one melee arm, 4 works as before;
  - **Next arm key** (default **Num 5**, Mod Settings keybind + Input Loader): draws the next melee arm from any
    weapon or empty hands; while you attack, block, reload, switch, throw or heal it waits up to 2 s for a free moment;
  - **Show the arm's name** (on): a short notice with the arm's name.
- Every switch is the game's own weapon draw (the arm key's own request, or the request the weapon wheel sends), so
  the game's animations and restrictions apply. No cyberware slot is changed and the mod saves nothing; turning the
  option off gives the game's behaviour back at once.
- The Projectile Launcher stays on the grenade key and is never part of the cycle (that is also how Cyberware-EX
  exposes it).
- Mod Settings: "Screen effects" and "Debug" moved one place down (category order 12 and 13).

## 0.2.1 (unreleased)

Owner test of 0.2.0 (issue #26) plus two requests and a bug report (issue #17). Compile-checked (redscript 0.5.32: 0
errors, with and without Cyberware-EX; 1.0.5: only the 48 known errors in other frameworks) and unit-tested (161
tests); **not yet seen in the game**.

- **Fix: picking an item for a quickslot cell did nothing** (the item left the list, the cell stayed empty). Cause:
  the mod asked the item list which area it belongs to, but the list answers with the area of the item already in the
  cell, which is "none" for an empty cell. So the mod did not recognise its own cell: the game's grenade list was
  shown and the pick went into the **game's grenade cell**. The mod now uses the area the list was opened for: our
  cells show their own list (healing items, grenades, food, drinks, boosters, installed abilities) and a pick goes
  only into the slot. The game's hotkeys are never touched from our cells. If a grenade landed in your grenade cell
  with 0.2.0, put back the one you want there.
- **Fix: secondary-weapon icon on the 3rd and 4th cell.** The game's inventory cell treats cell numbers 4 to 6 as the
  left-hand weapon slots in every area. The mod limits that to the weapon area; all quickslot cells now show the same
  empty icon (the game's grenade outline). Empty cells are named "Quickslot n" on hover, and the item list of a cell
  is titled "Quickslot n" instead of "Gadget".
- **Quick Access layout like the Cyberware section above it:** one grid, same cell size and gap (8), same left edge,
  4 cells per row: healing, grenade, slot 1, slot 2 in the first row, slots 3 to 6 in the second. The game's healing
  cell is moved into that grid (only while the inventory cells are on; the inventory is rebuilt every time it opens).
  The setting "Cells per row in the inventory" now counts the healing and grenade cells too (default 4; the 0.2.0 value
  is not taken over).
- **HUD cells exactly like the game's cells:** the game's frame grows to its largest image (123 x 116), ours had the
  smaller layout size (100 x 100), so our cells were smaller, closer together, lower and their keys higher. Now the
  same size, gap and key line (sizes read from the game's grenade cell, logged once).
- **HUD order:** healing, grenade, our slots, then the ability cells. With Cyberware-EX the Sandevistan cell is moved
  in front of the Cyberdeck (Overclock) and Berserk cells; it goes back to its place when the quickslot row is hidden
  or removed.
- **Default keys 5 6 7 8 9 0** for slots 1 to 6 (were 5 6 7 F6 F10 F4), so the keys match the labels; slots 7 and 8
  keep Num 1 / Num 2. 8, 9 and 0 are not bound by the game in the world (in menus 8 / 9 switch sub-tabs; slot keys are
  ignored in menus). **A key you changed in Mod Settings stays as you set it**; to get the new defaults, set them in
  Mod Settings or reset the Cyberpsycho page.
- **New option "Show the faceplate slot only when you own a faceplate"** (on, under "Faceplate slot", issue #17): the
  Faceplate cell is shown on the Cyberware screen only while you own a faceplate (or one is equipped). Hidden means
  not drawn and not counted by the compact layout; the slot and the save are unchanged. Checked when the screen opens.
- **Berserk with ranged weapons keeps the crosshair** (issue #17): while Berserk runs, the option is on and a gun is in
  your hands, the mod lifts Berserk's HUD mode, which hid the crosshair; with a melee weapon or fists it comes back.
  Inferred from the scripts (the crosshair code has no Berserk check; Berserk switches the HUD to its own mode);
  unverified in the game.
- **Insta-swap diagnostics** (issue #17, owner report: skeleton slots 4 to 7 take no item, the other raised body
  parts work): the log now names the item, the target slot, the slot's record and lock state, and two event hops later
  whether the item landed. The cause is **not found yet** (see DESIGN); this version does not change the equip path.
- HUD: the game's item display inside our cells is now spawned from the HUD's own library first (0.2.0 logged
  "0 game HotkeyItem", so the cells showed only the fallback).

## 0.2.0 (unreleased)

Quickslots as native Quick Access cells (issue #26, owner goal: they should feel like the game's own, not like an
add-on). Compile-checked (redscript 0.5.32: 0 errors, with and without Cyberware-EX; 1.0.5: only the 48 known errors
in other frameworks) and unit-tested (150 tests); **not yet seen in the game**.

- **Quickslots in the inventory's Quick Access panel:** one extra cell per slot right of the game's grenade cell
  (rows of 3 by default, the slot's key in the corner). The game spawns them itself (the panel's cell count is raised
  before the game fills it), so they look and behave like its own cells: hover, tooltip, sounds.
- **Assigning like the game's cells:** click a cell and pick the item in the game's item list, which shows only what
  a slot can hold (healing items, grenades, food, drinks, boosters, installed Sandevistan, Berserk, cyberdeck,
  Projectile Launcher, Blood Pump). The unequip button in the list or the unequip key on the cell empties it. The
  game's own healing and grenade cells are not touched. If the game does not open the list for an extra cell by
  itself, the mod opens it (logged; which of the two happens is unverified).
- **The backpack shortcut** of 0.1.7 to 0.1.9 (point at an item and press the slot key) is now an option, **off** by
  default ("Backpack shortcut"). The menu key guard of 0.1.9 stays.
- **HUD cells:** the item inside is now the game's own HUD item display (the one inside the game's quickslot cells),
  with the slot's count; the 0.1.9 icon and badge remain as the fallback.
- **Healing from a slot without the healing key:** MaxDoc and Bounce Back now go through the game's "use from a
  container" path; the game's healing cell keeps its item. Only the heal values of the slot's item are lent for the
  use (they come from the item in the healing cell) and go back once, a second after the heal. Blood Pump and
  grenades still borrow their game hotkey for the use. The option "Healing through the healing key" (off) brings the
  0.1.9 way back for all healing items. A slot heal is refused while another consumable is in use.
- New settings under Quickslots: "Cells in the inventory" (on), "Cells per row in the inventory" (3), "Backpack
  shortcut" (off), "Healing through the healing key" (off).
- Storage unchanged: assignments stay in the save's quest facts. The game's spare equip slots were not used (they
  would overwrite the game's hotkeys and stack the healing stats).

## 0.1.9 (unreleased)

Owner reports on 0.1.8 (issue #17): the Cyberware screen at a ripperdoc, the nervous system split into two rows, the
quickslot HUD cells, the ability key. Compile-checked (redscript 0.5.32: 0 errors, with and without Cyberware-EX;
1.0.5: only the 48 known errors in other frameworks) and unit-tested (138 tests); **not yet seen in the game**.

- **Fix: assigning a quickslot in the inventory also used it** (owner report: 5 on a grenade in the inventory, then
  leaving the inventory, threw the grenade). A quickslot key now acts in the world only on a press accepted in
  gameplay: events while a menu is open are dropped (and cancel a pending grenade press), a press within 0.5 s of a
  menu use of these keys is ignored, and a grenade's release counts only for a press seen in gameplay. Confirmed by the
  owner in 0.1.8: healing items (MaxDoc etc.) work from the quickslots.
- **Fix: legs row missing at the ripperdoc.** The legs row is drawn behind the body by moving its anchor in front of
  the doll. 0.1.6 to 0.1.8 inserted it at the doll's position, which shifted the doll one place back. The doll's zoom
  and fade animations find their widgets by position (child 7 of the screen's canvas), so they then animated the legs
  row: opening a body part's item list (which buying does) faded the legs label and slots out for good, and the doll
  no longer zoomed. Now the legs anchor swaps places with the empty widget right before the doll (the tooltip
  anchors), so every other widget keeps its position. The same in the ripperdoc and the inventory tab.
- **Compact layout: own row first.** A body part fills its own row outward as far as the meters allow; an overflow row
  is used only when the row truly cannot hold more, and it takes only the rest (no more 3 + 3 splits into a row beside
  the legs). A part and the row directly below it are still balanced (frontal cortex 8 = 4 + 4).
- **Nervous system 6 in one row:** both meters move up by 100 units, and when it saves an overflow row the left rows 3
  and 4 move down a little (nervous system label y 1260, integumentary 1540), so the nervous row lies completely below
  the capacity meter and may reach out to the screen margin like the integumentary row. Meter clearance unchanged:
  nothing is placed where the meter or its moving value badge can be.
- **Frontal cortex maximum 9** (slider and Cyberware-EX maximum): 5 in the head row (one more outward), 4 below.
- **Quickslot HUD cells line up with the game's cells:** the same structure as the game's cell (cell size, gap between
  cells, gap between frame and key, key box), with the sizes read at run time from the game's grenade cell and logged
  once (`quickslot HUD: ...`). Before, the cells sat about 30 units higher and the key label right under the frame.
  The key is now the game's own key icon (as under X and E), text only as a fallback.
- **Ability key options** (new category "Ability key"): "Remove Overclock from the ability key" and "Remove Berserk
  from the ability key", off by default (= vanilla). On: E no longer starts that ability and its HUD cell is hidden;
  Sandevistan stays on E. New keys **Overclock key (Num 3)** and **Berserk key (Num 4)**, rebindable; quickslots can
  hold both abilities as before.
- The `screen layout` log line now names the screen (ripperdoc / inventory) each time and ends with what was done with
  the legs anchor (child indices before and after).

## 0.1.8 (unreleased)

Settings for the full-screen effects of Overclock, Berserk and Sandevistan (issue #25, owner request: "too strong").
Compile-checked (redscript 0.5.32: 0 errors, with and without Cyberware-EX; 1.0.5: only the 48 known errors in other
frameworks) and unit-tested (120 tests); **not yet seen in the game**.

- **New category "Screen effects"** with one setting per ability. The owner asked for a 0-100 % slider each; the game
  does not allow that: none of the three effects has a strength value that a script (or anything short of edited
  game files) can set. See DESIGN.md "Implementation notes (v0.1.8)". What the settings do instead:
  - **Overclock screen effect:** Vanilla / **Short flash** (plays once when Overclock starts, about a second, then
    fades) / **Off**. Overclock itself is unchanged.
  - **Berserk screen effect:** the same three choices. Berserk itself is unchanged (also its short slow-down).
  - **Sandevistan screen effect:** Vanilla / **Off**. The look is drawn by the game's renderer while the Sandevistan
    slow motion runs; Off takes the Sandevistan's slow-motion reason off the TweakDB list that switches the look on.
    Slow motion and all other Sandevistan effects stay. **Unverified:** whether the game reads that list each time
    (then it works at once) or only at start (then only after a restart).
- Defaults are Vanilla everywhere; with Vanilla nothing is changed and nothing is written.
- Leaving Vanilla while Overclock or Berserk runs also ends the running overlay. Nothing is stored in the save; the
  Sandevistan change lives in TweakDB only until the game is closed.

## 0.1.7 (unreleased)

Real extra quickslots with a HUD row, higher slot maxima with a layout for them, and Berserk with firearms (issue
#17, owner requests). Compile-checked (redscript 0.5.32: 0 errors; 1.0.5: only the 48 known errors in other
frameworks) and unit-tested; **not yet seen in the game**.

- **Quickslots rebuilt.** Up to 8 own slots (Mod Settings > Quickslots > Number of slots, default 4), each with its
  own key and its own cell in a row on the HUD, right next to the game's own quickslots (bottom left). A cell shows
  the item's icon, its count or charges, a recharge bar, the key, and the game's own colours for ready, not
  available (red) and active. Offset and scale are settings; "Hide empty slots" hides empty cells (and the row when
  nothing is assigned).
- **Assigning:** in the inventory, point at an item and press a slot's key. Backpack: grenades, MaxDoc, Bounce Back,
  food, drinks, boosters. Cyberware tab (or a ripperdoc): an installed Sandevistan, Berserk, cyberdeck (Overclock),
  Projectile Launcher or Blood Pump. The same key on the same item empties the slot; an item moves out of a slot that
  held it before. A button hint lists the keys. Assignments are saved in the save game (quest facts
  `cyberpsycho_qs<n>_a` / `_b`). Mod Settings shows them in the read-only row "Assigned (this save)"; "Clear a slot"
  empties one slot or all.
- **Using:** the key uses the item directly. Food, drinks and boosters: the backpack's own use action. Grenades:
  thrown at once (quick throw); hold the key to put the next grenade type you own into that slot (the old grenade
  cycling). Healing items: the item goes into the healing hotkey for the use and the previous one comes back right
  after (the game reads heal values and the use animation from that hotkey). Grenades borrow the grenade key the same
  way and give it back after the throw. Sandevistan, Berserk, Overclock: as before. Projectile Launcher: put on the
  grenade key (the next press puts the previous item back), because the game has no script path that fires it.
- **Default keys** 5, 6, 7, F6, F10, F4, Num 1, Num 2: none is bound by the game on foot or in menus, none by the
  other mods of this repository. Rebind in Mod Settings.
- **Removed:** the old eight fixed slot contents (`slot1Content` ..), their keys (`cyberpsychoQS1Key` ..), the Input
  Loader actions `CyberpsychoQS1` .. 8 and "Healing slot puts the old item back" (now always). Values Mod Settings
  saved for them are ignored. Slots start empty.
- **Higher slot maxima:** frontal cortex 8, skeleton 7, integumentary 7, circulatory 7 (were 6). Needs Cyberware-EX:
  the mod now ships Cyberware-EX's documented customization module (`CyberwareEx.Customization`, class
  `UserConfig`) that keeps all of Cyberware-EX's defaults and raises only these four maxima. **Do not install a
  Cyberware-EX customization add-on together with this mod** (the scripts would not compile).
- **Compact layout for the new maxima:** the capacity and armor meters move 100 further outward, so the rows beside
  them hold one more slot. Frontal cortex 8 = two rows of 4 on the left, skeleton 7 = 4 on the left plus 3 on the
  right at the same height, integumentary 7 and circulatory 7 as the wide bottom rows (a circulatory row of 7 starts
  right of the legs and sits a little higher), hands 4 in one row. Rows of one body part on the same side are
  balanced (4 + 4, not 5 + 3).
- **Berserk: allow ranged weapons** (Mod Settings > Berserk, off by default). Vanilla Berserk is melee only (its
  status effect carries the "Melee" restriction). On: no swap to melee when Berserk starts, firearms can be drawn and
  switched; everything else of Berserk stays (no healing items or grenades, its stats). Reversible at any time, no
  TweakDB change. The category "Automatic Berserk" is now "Berserk".
- Session start line says `loaded v0.1.7`.

## 0.1.6 (unreleased)

Cyberware screen layout and a faceplate slot (issue #17, owner request with a mockup). Compile-checked (redscript
0.5.32 and 1.0.5) and unit-tested; not yet seen in the game.

- **Compact layout** (Mod Settings > Cyberware screen, on by default): the Cyberware screen (ripperdoc and inventory)
  is rearranged so that many slots fit. The face slots sit beside the head, the legs in one row at the bottom behind
  the body, rows beside the body hold about 4 to 5 slots, the bottom rows (integumentary, circulatory) are wider. A
  body part with more slots than its row holds continues in another row with the same label (below it, on the other
  side at the same height, or beside the legs). Nothing overlaps the meters, the body or another group. The game's
  own slot widgets are moved, not replaced; when a body part's item list opens, its slots return to one row. Off:
  the layout of the game or of Cyberware-EX. The log has one `screen layout` line per distinct layout (rows, edges,
  slot counts) for checking.
- **Faceplate slot** (off by default): opens the second face slot that a Phantom Liberty quest normally unlocks.
  Face slot 1 then takes optics only and slot 2 the Behavioral Imprint-synced Faceplate only, both for equips from
  the screen and from any other source. The quest's own fact is never changed: the mod keeps its own save fact
  (`cyberpsycho_faceplate_slot`). Turning it off moves a faceplate in slot 2 to the inventory (unless the quest has
  unlocked the slot) and leaves no extra slots. Insta-swap can unequip the faceplate while the option is on.
- Session start line says `loaded v0.1.6`.

## 0.1.5 (unreleased)

- Capacity sliders with sensible ranges: capacity at level 1 0-450 (was 0-2000), per level 0-10 (was 0-20), extra
  capacity 0-500 (was 0-2000). Values set before stay valid if inside the new range.

## 0.1.4 (unreleased)

Thread-safety audit (issue #19, after the better-hacking crash dumps of 2026-12-13: hooks that wrote shared script
state from the game's worker threads corrupted its memory). Compile-checked (redscript 0.5.32 and 1.0.5) and
unit-tested, not yet tested in the game.

- The healing hooks (MaxDoc / Bounce Back completion, Blood Pump start, healing hotkey change), the Health
  regeneration effector hooks and the player's spawn event may run on worker threads (effectors, item action
  listeners, entity events). They changed the charges, the list of running regenerations and the regeneration stat
  modifier right there. Now they hand the item, the time or the effector to a callback of their own
  (`Handoff.reds`), which does the same work one frame later.
- Overlapping regenerations: when one ends, vanilla now sets the base regeneration first and the mod sets the other
  regeneration again one frame later (before: vanilla was skipped). "Keep the other healing effects" is unchanged
  (that hook only reads the setting).
- New `tests/test_thread_audit.py`. Session start line says `loaded v0.1.4`.

## 0.1.3 (unreleased)

No eyes/face slot slider (owner decision 2026-12-13, issue #17). Compile-checked; not yet tested in the game.

- The face area holds one optics item at a time plus the quest-gated mask slot, so extra face slots are pointless.
  The **Eyes** slider is gone from Mod Settings; the face always stays vanilla (one optics slot plus the mask slot)
  and the slot pass never raises it. A value saved for the old slider is ignored.
- Saves where an older version (0.1.2's eyes slider) or Cyberware-EX added face slots: the slot pass cuts them back
  to vanilla through the same safe shrink as every other body part (optics in the removed slots go to the
  inventory, quest-locked items keep their slot and are reported). Runs whenever the pass runs (sliders on with
  Cyberware-EX, or the slot repair).
- Session start line says `loaded v0.1.3`.

## 0.1.2 (unreleased)

Slot counts with Cyberware-EX installed (issue #17) and settings saves of other mods (issue #23). Compile-checked; not
yet tested in the game.

- **Finding (slot counts vs. sliders):** in its override mode Cyberware-EX keeps no slot state of its own. Its
  `OverrideManager`, the Cyberware screen and this mod all read the size of the saved slot array, so there is nothing
  to sync. The 0.1.1 log shows the pass setting arms 3 -> 2, nervous system 4 -> 3 and legs 3 -> 4 a few seconds
  after the save loaded; the counts reported from the screen (3 / 4 / 3) were the state before that pass. Later
  passes found everything matching ("nothing to repair").
- **Eyes slider counts what the screen shows:** the eyes' second vanilla slot is the mask slot, hidden until a quest
  unlocks it. The slider used to count it (vanilla 2, so "2" showed one slot). It now counts drawn slots only:
  range 1 to 4, default 1 (vanilla); record slots that stay hidden while locked are added on top. If you had set
  the eyes slider to 2 to keep vanilla, set it to 1.
- **Per-area slot log:** with Debug log on, every slot pass logs one line per body part: record count, hidden slots,
  the saved array, Cyberware-EX's own view (current / default / max), drawn slots, setting, target and the action
  (matches, raise through Cyberware-EX, shrink, left alone). Raises are now always logged, and the toast reports
  added slots too ("slots set: N added, M removed, K cyberware moved to the inventory").
- **Settings saves of other mods are ignored (issue #23):** Mod Settings calls every mod's listener whenever any mod
  saves. The listener now only compares snapshots of this mod's own values (slots separately) and sets flags; the
  tick applies capacity, quickslots and healing once the game runs again, and the slot pass only when a slot value
  or the repair option changed. No work in the listener itself.
- **Nothing runs for the main menu's player puppet** (record `Character.Player_Puppet_Menu`): 0.1.1 applied capacity,
  registered the quickslot listener and started its tick in the main menu.
- Session start line now says `loaded v0.1.2`.

## 0.1.1 (unreleased)

Fixes from the first in-game test (issue #17, old saves that used Cyberware-EX before, Cyberware-EX not installed).
Compile-checked; not yet tested in the game.

- **Insta-swap fixed:** equipping in the inventory's Cyberware tab did nothing. The vanilla click handler also needs a
  "vendor panel active" flag that only the ripperdoc hub sets, so switching the screen mode was not enough. Insta-swap
  now sends the ripperdoc's own equip/unequip requests itself; Equip/Unequip hints now show in that screen; the debug
  log says why a swap was refused (option off, in combat, system not ready).
- **Slot repair** (new option "Repair cyberware slots": Off / Vanilla counts / Current settings), works without
  Cyberware-EX: shrinks every body part to its vanilla count (or, with Cyberware-EX, to the slider values), moves the
  cyberware from removed slots to the inventory with the vanilla unequip, detaches by hand what the vanilla unequip
  cannot clear (items that lost their attachment slot), keeps quest-locked cyberware and reports it, fixes the
  operating system's attachment and hotkey, and logs each body part. A persistent, idempotent mode: a clean save is
  left alone. Runs only from the mod's tick: in the world, out of combat, no menu open, 3 s after loading.
- Slot changes (sliders or repair) no longer run from the Mod Settings callback; settings changes are guarded against
  re-entrancy.
- Slots left over from a removed slot mod are ignored by quickslots and the automatic triggers (an old second OS item
  is no longer picked), and insta-swap does not fill them.
- Immune system included in the slot pass (vanilla count only).
- Debug log: with the optional native plugin BreachSolverNative (breach-solver mod) the log goes to `red4ext/logs/cp2077-modding/cyberpsycho.log` with wall-clock timestamps (issue #18); otherwise Red File System, otherwise FTLog, as before. Compiles with and without the plugin.
- Debug log is now a real file: `r6/storages/Cyberpsycho/debug.log` (moved to `debug.old.log` at about 1 MB) when Red File System and Codeware are installed; without them it falls back to `FTLog`, which lands in no file on 2.51 (issue #18). Compiles with and without Red File System.
- A "loaded v0.1.1" line is logged at session start when Debug log is on.
- Debug lines at the entry of every quickhack and Overclock hook (target class and entity id), written before the vanilla method runs, so the last line before a crash shows the last action.

## 0.1.0 (unreleased)

First version. Compile-checked against the 2.51 scripts with redscript 0.5.32 and 1.0.5; not yet tested in the game.

- Cyberware capacity: capacity at level 1, per level and a bonus (two non-saved Humanity modifiers); the stat cap is
  raised from 450 to 10000 (TweakXL) and the ripperdoc bar widened. Moved here from Netwatch Bypass.
- Cyberware slots per body part through Cyberware-EX (soft dependency, override mode): defaults OS 3 and arms 2, the
  rest vanilla. Lowering unequips to the inventory first (own plan, not Cyberware-EX's `ResetSlot`), never in combat.
  Ripperdoc slot purchase is blocked while the sliders are on.
- Cyberdeck + Sandevistan + Berserk and Projectile Launcher + melee arm at the same time (via the slot counts).
- Insta-swap: equip, swap and unequip cyberware in the inventory's Cyberware tab, free, blocked in combat.
- Eight quickslot keys (Input Loader + Mod Settings key fields): MaxDoc, Bounce Back, Blood Pump, grenade cycling,
  Sandevistan, Berserk, Overclock, Projectile Launcher.
- Healing items: no mutual cancel, regeneration survives swaps, overlapping regenerations continue, separate charges
  and recharge times per item (configurable).
- Automatic Overclock triggers (denied quickhack and low RAM on by default; crowd and auto-cancel off) with hysteresis
  and an anti-spam interval, never during Berserk. Automatic Berserk at low health (off by default).
- All options in Mod Settings, debug log option. Python reference with unit tests for the pure logic.
