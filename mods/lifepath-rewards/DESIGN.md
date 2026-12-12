<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# lifepath-rewards: design

Status: v0.1.0 implemented (redscript, compile-checked against 2.51; not tested in the game). See "Implementation
notes" at the end for where the code differs from this design. Research date: 2026-12, against game 2.51 + Phantom
Liberty (PL). Items marked **[unverified]** must be checked in the game or the data before they are built on.

## Goal and owner decisions

A V of any lifepath gets the vehicles and items that vanilla reserves for the other lifepaths. Each reward arrives at
the same story moment (or trigger) at which the owning lifepath gets it. Nothing is unlocked instantly at install.

- Scope: vehicles and items, including variants.
- Out of scope: lifepath dialogue, lifepath side jobs and lifepath scenes stay vanilla. The mod never makes V count as
  another lifepath.
- **Configuration rule (owner, hard):** the mod is configured only through Mod Settings (the native in-game page,
  `@runtimeProperty("ModSettings.*")`). No Cyber Engine Tweaks (CET) ImGui windows, not even for debugging. CET only if
  a feature is impossible without it, and its options would then go through Native Settings UI. This design needs no
  CET: it is redscript only.

## 1. Verified inventory (2.51 + PL)

Method: all quest, questphase and scene files of the base game and PL were extracted from the game archives with
WolvenKit.CLI and converted to JSON. Lifepath gates were then traced through the quest and scene graphs. A scene
grant counts as gated when it is reachable only through a lifepath-gated choice or condition. TweakDB records were
read from the REDmod TweakDB sources in the game folder (`tools\redmod\tweaks\`). Display names come from
`lang_en_text` `onscreens.json`. Lifepath checks come in two kinds: `LifePath_ScriptConditionType`, a script class
that could be wrapped but only globally, and `questCharacterLifePath_ConditionType`, which is native.

| # | Reward | Lifepath | Record ID | Vanilla grant: moment and gate | Evidence |
| --- | --- | --- | --- | --- | --- |
| 1 | Jackie's Tuned ARCH (LocKey#23287; appearance `arch_nemesis_basic_jackie_tuned_up`, the "tuned" bike from the owner's memory) | **Nomad + Tech check** (not Street Kid) | `Vehicle.v_sportbike2_arch_jackie_tuned_player` | Gate: in The Pickup (q003), at the meeting with Jackie at his bike, a Nomad-only choice ("Tailpipe", LocKey#45591) sets fact `q003_jackie_motorcycle`. A blue Tech check that only appears after it (`PlayerBuilds.Techie` CO_GreaterEq MEDIUM, `DeviceContentAssignment.q003`; the threshold scales with level, guides say Technical Ability 6 **[unverified]**) sets `q003_jackie_motorcycle_upgraded`. Delivery: in Heroes (sq018). If the fact is > 0, the tuned bike is enabled, otherwise the normal one. The fact decides on both paths: Jackie to Vik (package with the key at V's door) and Jackie to Mama Welles (key at the funeral) | `q003_01b_meat_factory.scene` nodes 2230 (Nomad option), 1824, 2231 (Tech option), 1832; `sq018_00_holocall.questphase` /47/11-13; `sq018_03_funeral.scene` nodes 1512/1514/1405; `sq018_02_storage` spawns the tuned bike in the garage from the same fact |
| 1b | Jackie's ARCH (LocKey#23286) | all | `Vehicle.v_sportbike2_arch_jackie_player` | Heroes, no lifepath gate. Not exclusive; listed for completeness | same files |
| 2 | Galena "Rattler" (LocKey#22350), V's car from the Nomad prologue | **Nomad** | `Vehicle.v_standard2_thorton_galena_bobas_player` | Side job "These Boots Are Made for Walkin'" (mq042). The whole job is Nomad-only (`LifePath_ScriptConditionType` Nomad). It is armed after fact `q103_rogue_done` > 0 (set after the Rogue scene at the start of Ghost Town), and then needs a distance check and a free content token. The car is enabled in the "car found" scene after the deal with the stranger (Alicia). Guides: if V lets her keep the car, it is lost | `minorquests.questphase` /78 -> /24; `mq042_nomad.questphase` /6, /21; `mq042_nomad_02_car_found.scene` node 564; `q103_01_afterlife_new.questphase` /157. Some web guides give `..._galena_nomad_player`, which is a different Galena (LocKey#22080) |
| 3 | SEMURAI crystaljock bomber (LocKey#15199) | **Street Kid** | `Items.MQ017_Samerai_Jacket` | Side job mq017 with Kirk ("Small Man, Big Mouth" per guides **[name unverified]**). Street Kid only, armed after `sq018_done` (Heroes finished) plus a distance/content check. The jacket is in the container in the delivery van (objective `03c_open_container`) | `mq017_streetkid.questphase` /9, /28; `mq017_streetkid_03_confront_thugs.scene` node 2039; record `[notQueryable]` in `quest_clothing.tweak`, in no vendor or loot list |
| 4 | Lifepath outfit (second copy) | each | Corpo: `Items.Q000_Corpo_FormalJacket2`, `Items.Q000_Corpo_FormalPants`, `Items.Q000_Corpo_FormalShoes`. Nomad: `Items.Q000_Nomad_noPatch_Vest`, `Items.Q000_Nomad_TShirt`, `Items.Q000_Nomad_Pants`, `Items.Q000_Nomad_Boots`. Street Kid: `Items.Q000_StreetKid_TShirt`, `Items.Q000_StreetKid_Pants`, `Items.Q000_StreetKid_Shoes` | V wears the set from character creation (starting builds). After the prologue, when V first enters the apartment room, a second copy goes into the room stash `#v_room_stash` (native lifepath check). The start variants `Q000_Corpo_FormalJacket` and `Q000_Nomad_Vest` (Nomad swaps it for the no-patch vest in the garage scene) are on the wardrobe blacklist | `q001_ride_to_mb.questphase` /168 (behind trigger `q001_tr_enter_v_room`); `progression_builds\base_values.tweak`; `wardrobe_exclude_list.tweak`; no vendor or loot entries |
| 5 | Lifepath photo-mode sticker | each | `PhotoModeRewards.sticker_lifepath_corpo` / `_nomad` / `_streetkid` (`PhotoModeStickers.txt_034/033/032`) | After `q000_done`: Corpo gets corpo, Nomad gets nomad, and "otherwise" also gets **nomad**. The Street Kid sticker is granted nowhere in the 2.51 base or PL quest data (likely a vanilla bug **[unverified in game]**) | `persistent_content.questphase` /158/3/3-7; `photomode_rewards.tweak` |
| 6 | Apparition (Kenshin, LocKey#40540) | Corpo (base game) | `Items.Preset_Kenshin_Frank` | Loot of Frank (`q000_corpo_friend`, content mq041) in the Corpo side job mq041 ("War Pigs" per guides **[unverified]**; probably only if Frank dies **[unverified]**). **With PL it is also sold at the Dogtown black market** (`BlackMarketer_HUB`, only prereq `kenshin_frank_owned` <= 0), so it is not exclusive with PL | `npcs\...\quests\q000.tweak` (`q000_corpo_friend.lootDrop`); `ep1\...\vendors\vendors_hubs.tweak`; `OnLooted` sets `kenshin_frank_owned` |

**Not exclusive or out of scope (checked):** no other lifepath-gated vehicle or item grants were found in the base or PL
quest and scene data. Many lifepath dialogue options give only XP or eddies (e.g. PL q303 Voodoo Boys, q306 duty free,
mq306 bet; base mq005, mq022, mq040, sq023, sq026), and some give quest keycards. The lifepath side jobs give XP (mq041
and mq042: XP only, `minor_quests.tweak`). Lifepath apartment decorations (`var_corpo` / `var_nomad` /
`var_streetkid`, also the q203 penthouse) are world variants, not items. The PL standalone start enables the tuned
Arch for every lifepath (`ep1.questphase` /19/72); that is irrelevant for a normal playthrough. Owner's memory check:
the Nomad car is item 2, and the "enhanced Arch" is item 1. It is Nomad plus Tech check, not Street Kid.

## 2. Prior art and build vs. reuse

| Project | What it does | Fit |
| --- | --- | --- |
| Lifepath Unbound (Nexus 15457, v3.0, 2026-08) | Lets V count as up to three lifepaths: dialogue, quests, gigs, also native quest/scene checks. redscript + TweakXL + Mod Settings | Would deliver items 1-4 through vanilla content, but it changes dialogue and side jobs, which the owner rejected. No public source or licence found. Possible conflict: our mod skips rewards that are already owned |
| New Lifepath Intro - Fresh Start (Nexus 18223) | A fourth lifepath (ex-Corpo + ex-Nomad) | Not reusable; replaces the lifepath |
| Make All Vehicles Unlockable (Nexus 18533), CET garage tools | Instant unlock of any vehicle via CET | Instant (no story moment) and CET-based; breaks the owner's rules |
| Console `EnablePlayerVehicle` | Instant unlock | Same |

**Verdict: build our own.** The mod is small (a reward table plus fact listeners), and there is no licensed code worth
reusing.

## 3. Hooks per reward

Architecture (redscript only):

- `LifepathRewards.System extends ScriptableSystem`. In `OnAttach` it registers fact listeners:
  `GameInstance.GetQuestsSystem(game).RegisterListener(n"<fact>", this, n"<callback>")`, with the callback
  signature `(value: Int32)` as in vanilla (`RegisterListener` exists in 2.51). Listeners do not persist, so they are
  re-registered every session.
- `@wrapMethod(PlayerPuppet) OnGameAttached` notifies the system that the player exists, and the system then runs
  `Reconcile()` (section 4). Only `@wrapMethod` is used; no `@replaceMethod`.
- The lifepath comes from `PlayerDevelopmentSystem.GetLifePath(player)` (`gamedataLifePath`). A reward is never
  granted to its own lifepath, because vanilla handles that.
- Per-save state is kept only in the game's facts DB: mod-owned facts `lpr_<reward>_done`, set with `SetFact`. They
  are saved with the game and are harmless after uninstall. No `persistent` fields and no custom types go into saves.
- Grant calls: vehicles via `GameInstance.GetVehicleSystem(game).EnablePlayerVehicle("Vehicle.<id>", true, false)`
  plus `IsVehiclePlayerUnlocked(t"Vehicle.<id>")`. Items via
  `GameInstance.GetTransactionSystem(game).GiveItem(player, ItemID.FromTDBID(t"Items.<id>"), 1)`. Stickers via
  `RPGManager.GiveReward(game, t"PhotoModeRewards.<id>")`.

| Reward | Trigger (fact listener) | Action | Lightest robust? |
| --- | --- | --- | --- |
| 1 Tuned Arch | `q003_jackie_met_motorcycle` (set in the same q003 scene for every lifepath, before the Nomad choice) | Run the same check in script: `new Build_ScriptConditionType` with `m_buildId = t"PlayerBuilds.Techie"`, `m_questAssignment = t"DeviceContentAssignment.q003"`, `m_difficulty = MEDIUM`, `m_comparisonType = CO_GreaterEq`, `.Evaluate(player)`. If it passes (or mode Always), `SetFact(n"q003_jackie_motorcycle_upgraded", 1)`. **Vanilla Heroes then hands out the tuned bike on both paths by itself**, so no vehicle API is used. `q003_jackie_motorcycle` stays 0, so the Nomad dialogue stays hidden | Yes: one vanilla fact, read only by sq018 (bike choice and the garage spawn) |
| 2 Galena Rattler | `q103_rogue_done` (the moment mq042 is armed for Nomads), optionally `q103_done` (setting) | Enable the vehicle, show the vanilla "Vehicle Acquired" text (LocKey#43690) as an on-screen message **[API unverified]** | Yes; the job itself cannot run (see below) |
| 3 SEMURAI bomber | `sq018_done` (the moment mq017 is armed for Street Kids) | `GiveItem` | Yes |
| 4 Outfits | `q001_checked_stash` (V opens the room stash), fallback `q001_01_go_to_sleep_done` | `GiveItem` for the other two lifepath sets into the player inventory | Yes; writing into the stash entity would need `ResolveNodeRef` on `#v_room_stash` **[unverified]**, so the inventory is used |
| 5 Stickers | `q000_done` | `GiveReward` for the missing lifepath stickers | Yes |
| 6 Apparition | none by default | With PL, buy it at the Dogtown black market (vanilla). An optional grant without PL at `q101_enable_side_content` is left to the owner | n/a |

Rejected alternatives: TweakXL cannot change the gates, because they live in quest and scene graphs, not in TweakDB.
Wrapping `LifePath_ScriptConditionType.Evaluate` has no quest context, so it would unlock all lifepath dialogue (the
Lifepath Unbound approach). Patching quest phases or scenes (WolvenKit/ArchiveXL) is heavy, breaks on patches and
conflicts with other quest mods.

**Not possible without editing scene or quest files:** showing the Nomad "Tailpipe" line and the Tech check in the
scene; running "These Boots Are Made for Walkin'" or the mq017 Kirk job for other lifepaths (GPS message, journal, the
stranger, the van); vanilla phone messages or journal entries for the gifts; putting the outfit into the room stash
through the quest. The owner chose to keep side jobs vanilla, so the Galena and the jacket arrive as gifts at the
moment their job would be armed, not as the result of the job.

## 4. Settings, save compatibility, duplicates, uninstall

Mod Settings (`@runtimeProperty("ModSettings.mod", "Lifepath Rewards")`) on class `LifepathRewards.Settings`. All
access is behind `@if(ModuleExists("ModSettingsModule"))`, as in breach-solver, so the mod runs on defaults without
Mod Settings. The values are global (in Mod Settings' `user.ini`), not per save.

| Field | Type | Default | Meaning |
| --- | --- | --- | --- |
| `enabled` | Bool | true | Master switch. Off: no listeners, no grants |
| `tunedArch` | enum { Off, TechCheck, Always } | TechCheck | Item 1. TechCheck copies the vanilla check |
| `galena` | Bool | true | Item 2 |
| `galenaMoment` | enum { RogueMeeting, GhostTownDone } | RogueMeeting | When the Galena arrives |
| `semuraiJacket` | Bool | true | Item 3 |
| `outfits` | Bool | true | Item 4 |
| `stickers` | Bool | true | Item 5 (also gives Street Kids their own missing sticker? see open questions) |
| `retroactive` | Bool | true | Grant on load if the moment has already passed |
| `replaceNormalArch` | Bool | false | Retroactive tuned Arch only: also disable the normal Jackie's ARCH (a vanilla Nomad owns only one) |
| `debugLog` | Bool | false | Verbose log for bug reports |

**Save compatibility, `Reconcile()` on every load:** per reward, if the trigger fact has already passed, the reward
is not owned, `lpr_<reward>_done` is 0 and `retroactive` is on, grant it now and set the marker:

- Tuned Arch, The Pickup passed but Heroes not yet done (`sq018_jackies_bike_key` = 0 and the normal bike not owned):
  run the check now with the current stats, and set the q003 fact. Heroes then delivers the bike. The current
  attribute is usually higher than at The Pickup, so this is more lenient.
- Tuned Arch, Heroes already done: enable the tuned bike directly, and disable the normal one only if
  `replaceNormalArch` is on.
- Galena, jacket, outfits, stickers: grant directly.

**Duplicates and already owned:** vehicles are skipped when `IsVehiclePlayerUnlocked`. Items are skipped when the
marker fact is set, so a sold or dropped jacket is not given again, or when the player already has the item. The
player's own lifepath is always skipped. If Lifepath Unbound or a vehicle unlocker already granted something, the
ownership checks prevent doubles.

**Uninstall:** granted vehicles and items stay; they are vanilla records saved in the save. The `lpr_*` facts and the
q003 fact remain and are harmless. Nothing custom is stored, so removing the scripts cannot break a save. To undo
grants, use vanilla means (sell or drop the items).

## 5. Layout, dependencies, tests, risks

```text
mods/lifepath-rewards/            (game layout under r6/; deployed with scripts/deploy-mod.ps1)
  DESIGN.md  README.md  CHANGELOG.md
  r6/scripts/LifepathRewards/
    Settings.reds   Mod Settings class (guarded by ModuleExists), defaults
    Rewards.reds    reward table: id, lifepath, record IDs, trigger facts, kind (vehicle/item/sticker/fact)
    System.reds     ScriptableSystem: listeners, OnFact callbacks, Reconcile(), grant helpers, markers
    Hooks.reds      @wrapMethod(PlayerPuppet) OnGameAttached -> System.OnPlayerReady()
    Log.reds        FTLog wrapper behind debugLog
  tests/            offline checks (Python): record IDs exist in the TweakDB sources, fact names exist in quest data
```

| Dependency | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 | PL optional; without PL, item 6 stays Corpo-only |
| redscript | 1.0.5 | Compile-check offline with redscript-cli against `final.redscripts` (+ Mod Settings stub, see dev notes) |
| Mod Settings | 0.2.38 (optional) | Needs RED4ext 1.31.0+, ArchiveXL 1.28.0+ |

Not needed: CET, Codeware, TweakXL, ArchiveXL (directly), RED4ext plugins of our own.

**Test plan.** Offline: compile and lint with redscript-cli. Python tests check that every record ID and fact name in
`Rewards.reds` occurs in the TweakDB sources or the quest JSON dumps. In the game (played by the owner; Claude only
reads logs and screenshots), on Corpo saves:

1. Before The Pickup with Tech >= threshold: after the meeting, debug log shows check passed + q003 fact set; in Heroes
   the tuned bike arrives (test both the Vik and Mama Welles paths if saves allow). Repeat with Tech below threshold
   and expect the normal bike.
2. Save after Heroes (retroactive): the tuned bike is in the garage after load; `replaceNormalArch` on and off.
3. Save before and after the Rogue meeting in Ghost Town: the Galena arrives once, and loading again gives no
   duplicate.
4. Save before and after Heroes: the jacket arrives once at `sq018_done`.
5. Early Act 1 (first visit to the apartment): the Nomad and Street Kid sets arrive. Stickers in photo mode.
6. Master off: nothing happens. Without Mod Settings: defaults apply. A Nomad save: no Galena or Arch side effects.

**Risks.** Fact names and scene logic can change in patches; the Python tests catch removed IDs only in the dumps.
`EnablePlayerVehicle` from script (the record name as a string) is known from CET use but is **[unverified]** from
redscript in 2.51, and so is whether the vanilla "Vehicle Acquired" notification appears. A listener may fire during a
scene or combat: grants are silent inventory/garage changes, so that is acceptable, but messages are queued until the
player is free. `Build_ScriptConditionType` is created outside a scene: `Evaluate` only reads stats and the content
assignment, so this should work **[unverified]**. With Lifepath Unbound active the vanilla paths may also fire; the
ownership checks cover that.

**Open questions for the owner.**

1. Tuned Arch for non-Nomads: copy the Tech check (default) or always grant? After Heroes: keep both bikes or replace?
2. Galena timing: at the Rogue meeting (when the Nomad job is armed, default) or when Ghost Town ends? Is a gift
   without the side job acceptable?
3. Jacket at `sq018_done` (when the Street Kid job is armed): OK?
4. Outfits: inventory (default) vs. trying the room stash; also add the start variants (Corpo `FormalJacket`, Nomad
   patched `Vest`, both blocked from the wardrobe)?
5. Stickers: include them? Should the mod also give Street Kids their own sticker (a vanilla bug fix, outside the scope
   of "other lifepaths")?
6. Apparition: skip it because PL sells it (default), or grant it for non-PL games?

## Decisions (2026-12-12)

1. Tuned ARCH: **copy the Tech check** (same rule as for Nomads). If "Heroes" is already done in a save and the check
   passes, **replace** the normal ARCH with the tuned one (no second bike).
2. Galena "Rattler": delivered **after "Ghost Town"** (not at the Rogue meeting).
3. Street Kid jacket after "Heroes" (default kept).
4. Outfits go into the inventory, **including the starting variants**.
5. **Photo-mode stickers included**, plus the **Street Kid sticker fix** for everyone (vanilla bug).
6. **Apparition included anyway** (toggle; relevant for games without Phantom Liberty).

## Implementation notes (v0.1.0)

Where the code in `r6/scripts/LifepathRewards/` deviates from sections 3 to 5 or fills in details. Checked against the
2.51 script bundle (`final.redscripts`, redscript-cli 1.0.5), the REDmod TweakDB sources and the 2.51 quest data
(questphases extracted with WolvenKit.CLI); nothing here is tested in the game yet.

- **Files.** `Rewards.reds` (reward table and pure decisions, mirrored by `tests/rewards_ref.py`), `System.reds`
  (`LifepathRewards.RewardSystem`: listeners, processing, grants, messages), `Hooks.reds` (the one
  `@wrapMethod(PlayerPuppet) OnGameAttached`), `Settings.reds`, `Log.reds`. No `@replaceMethod`, no TweakXL/ArchiveXL.
- **Moments (decisions 2026-12-12) and verified facts.** Tuned ARCH `q003_jackie_met_motorcycle` (scene node 2513);
  Galena `q103_done` (set in `q103.questphase`, the end of Ghost Town; replaces the Rogue meeting and the
  `galenaMoment` setting); jacket `sq018_done` (set on both Heroes paths, after the bike); outfits
  `q001_checked_stash` or `q001_01_go_to_sleep_done` (both set in `q001_ride_to_mb.questphase`); stickers `q000_done`;
  Apparition `q110_done` (set in `q110b.questphase`; `mq041_corpo.questphase` waits for `q110_done` > 0, then a
  content token and a Pacifica trigger). `tests/test_data.py` fails on any other vanilla fact in the scripts.
- **State per reward** in one mod-owned fact `lpr_<reward>`: 0 none, 1 due (trigger seen live, grant pending),
  2 granted, 3 declined (already owned or Tech check failed). The listener marks "due" at once, the grant runs 2 s
  later (real time) and is retried every 10 s while V is not the controlled character (Johnny, replacers) or, for the
  ARCH replacement, while V sits in a vehicle. "Due" is honoured even with catch-up off, so a save made between the
  trigger and the grant does not lose the reward.
- **Listeners.** `QuestsSystem.RegisterListener` on the six trigger facts, registered on the first player attach of
  the system instance and unregistered in `OnDetach`. They stay registered with the master switch off; the callback
  then does nothing (so turning the mod on works without a reload). The callback does not say which fact changed;
  every reward is re-checked, which is cheap. `Process()` (the catch-up) runs after every `OnGameAttached`.
- **Tuned ARCH.** The check is not a `Build_ScriptConditionType` object: the code calls what its `Evaluate` calls,
  `RPGManager.GetBuildScore(PlayerBuilds.Techie)` >= `RPGManager.GetBluelineBuildCheckValue(DeviceContentAssignment.q003,
  MEDIUM)`, and logs both values. Settings: one switch (decision 1 fixed "copy the check"; no Off/TechCheck/Always enum
  and no `replaceNormalArch` switch, the replacement is always done). Order of cases (`LPRArchDecide`): tuned owned
  -> declined; check failed -> declined; normal ARCH owned -> replace (enable tuned, disable normal with despawn);
  `sq018_done` > 0 without a bike -> enable tuned; otherwise set `q003_jackie_motorcycle_upgraded` and let Heroes
  deliver. Every passing case also sets that vanilla fact (the sq018 garage scene reads it). The PL standalone start
  owns the tuned bike already, so it is declined.
- **Vehicles** go through `VehicleSystem.EnablePlayerVehicle(<record name string>, enable, despawn)`; the record names
  are literals (`TDBID.ToStringDEBUG` may not return names in release builds), and a test checks they match the
  `t"..."` IDs. Ownership: `IsVehiclePlayerUnlocked`.
- **Items** via `TransactionSystem.GiveItem(player, ItemID.FromTDBID(id), 1)`. "Owned" = an inventory entry with the
  same TweakDB ID (`GetItemList`), equipped items included; the apartment stash is not checked. Outfits: the other two
  lifepaths' sets incl. the starting variants (Corpo `FormalJacket`, Nomad `Vest`), 7 to 9 pieces.
- **Apparition** is declined if `kenshin_frank_owned` > 0 or Apparition (or its deprecated `_Legendary` variant) is in
  the inventory. After the grant the mod sets `kenshin_frank_owned` = 1, as looting it would (`OnLooted` effector), so
  the PL black market no longer offers a second copy.
- **Stickers** via `PhotoModeSystem.UnlockPhotoModeItem(PhotoModeStickers.txt_032/033/034)` (what `GiveReward` does
  for `PhotoModeRewards.sticker_lifepath_*`), all three for every lifepath.
- **Messages** are `SimpleScreenMessage`s on `UI_Notifications.OnscreenMessage` (as in better-hacking), queued and
  shown one per 4.5 s while `PlayerPuppet.GetSceneTier(V)` <= 1 and V is controlled; after 80 waits (about 6 min)
  they are shown anyway. Names come from `LocKeyToString(record.DisplayName())`; the rest of the text is English.
- **[unverified in game]**: `EnablePlayerVehicle` from redscript in 2.51 (known from CET use); whether vanilla shows
  its own "vehicle/item added" notifications for script grants; that sticker unlocks persist in saves when called
  directly; listener lifetime across loads (handled defensively); `GetBluelineBuildCheckValue` outside a scene giving
  the same value as in The Pickup; where `FTLog` lands.
