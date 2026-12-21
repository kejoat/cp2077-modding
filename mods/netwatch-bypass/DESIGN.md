<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# netwatch-bypass: design

Status: v0.2.0 (features 7 to 9 added) implemented; v0.1.0 implemented (issue #16), compile-checked, not yet tested in the game. Where the code deviates from
this design is listed in "Implementation notes (v0.1.0)" at the end. Research date: 2026-12, against game 2.51 +
Phantom Liberty (PL). Items marked **[unverified]** must be checked in the game or a prototype before they are built
on. The perk decision list is in [PERKS.md](PERKS.md).

## Goal

A progression cheat/tuning mod. Every feature has an enable toggle in **Mod Settings**; values are sliders or enums.
**Defaults are vanilla**, so installing the mod changes nothing until it is configured.

1. Perk points, attribute points and cyberware capacity at the start (level 1) and per level-up.
2. Stop cyberware capacity shards from dropping (and attribute/perk/skill shards, if they drop).
3. Skill XP multiplier on a log scale 1/100 .. 1 .. 100, global and per skill.
4. Disable perks, or only their harmful/annoying parts (decision list in PERKS.md).
5. Lower the difficulty of the arcade games Roach Race and Trauma Drama (scope extension by the owner).

**Coordination with #17 (Cyberpsycho), pending the owner's decision:** cyberware capacity settings may move to the
Cyberpsycho mod. The capacity part is therefore self-contained here: its own Mod Settings category, its own script
file (two runtime `Humanity` modifiers, optional cap raise), no shared state with the points ledger. Moving it means
deleting that file and category; nothing else depends on it. The capacity-shard switch (F2) only edits loot tables and
can stay or move with it.

No CET and no ImGui. Code is redscript with `@wrapMethod` only; TweakDB changes go through TweakXL (its runtime
`TweakDBManager` API where a setting must be switchable, static YAML otherwise).

## 1. Verified vanilla mechanics (2.51)

Method: scripts decompiled from `r6\cache\final.redscripts` (redscript-cli 1.0.5), TweakDB from CDPR's REDmod tweak
sources in the game folder (`tools\redmod\tweaks\`), curves extracted with WolvenKit.CLI 9.1.1.

| Topic | Finding | Evidence |
| --- | --- | --- |
| Point storage | `PlayerDevelopmentData.m_devPoints` (persistent): `type`, `spent`, `unspent`. Types: Attribute 0, Espionage (Relic) 1, Primary (perk) 2, Secondary 3 | `PlayerDevelopmentData`, enum `gamedataDevelopmentPointType` |
| Level-up points | `ModifyProficiencyLevel` -> `ModifyDevPoints(type, level)` -> `GetDevPointsForLevel`. For `Level`: attribute 1 on even levels, otherwise curve `perk_point_award_from_level` (constant 1); perk from the same curve. Result: **1 perk + 1 attribute point per level**, levels 2..60 | `PlayerDevelopmentData`; curve set `player_leveltoxp.curveset`; level-up popup shows value and value-1; prior art 28760 says the same |
| Decompiler caveat | The decompiled `ModifyDevPoints` loop reads as a single `if` (the same happens in `SetProficiencies`, which must loop). So the design **measures** the vanilla grant (unspent before/after) and never re-implements it | dump |
| Skill points | Each of the 5 skills gives +1 perk point at skill level 15 and 35 (`Proficiencies.AddOnePerkPoint`), 10 in total. On load, passive effectors are re-applied except `AddDevelopmentPointEffector` (no double grant) | `proficiencies\base_values.tweak`, `RestoreProficiencyPassiveBonuses` |
| Start | New game: `RefreshDevelopmentSystemOnNewGameStarted` applies the starting build (Level 1, all attributes 3), adds the unspent character-creation points as attribute points and applies the CC attributes. CC budget 7 is hard-coded (`SetAttributePointsAvailable(7u)`), CC range 3..6 per attribute. Unspent perk points at level 1: **[unverified, presumably 0]** | `PlayerDevelopmentData`, `CharacterCreationGenderSelectionMenu`, `UICharacterCreationGeneral.BaseValues`, `progression_builds\base_values.tweak` |
| Caps | Attribute max 20 (`Attribute : Stat`.max); level 60; skills 60; Relic (Espionage) 16 | `stats\schema.tweak`, `proficiencies\base_values.tweak` |
| Capacity | Stat `Humanity`: 21 + 3 x Level (24 at level 1, 201 at 60). Plus Engineer skill passive (15 total), perk `Tech_Central_Perk_2_2` (20), Edgerunner (50), capacity booster cyberware (70), shards (54 total). Stat max 450 | `player_base_stats.tweak`, `amountOfCapacityGivenForRipperdocUI` values, `cyberware_stats.tweak` |
| Capacity shards | Learning a shard applies `CWCapacity_TierN_PermaBonus`; `PlayerPuppet`'s status-effect handler then adds a **saved** stat modifier Humanity +2/+3/+4/+6 | `skillbooks.tweak`, `status_effect\custom.tweak`, `PlayerPuppet` |
| XP flow | All XP ends in `PlayerDevelopmentData.AddExperience(amount, type, reason, isDebug)`: from `PlayerDevelopmentSystem.OnExperienceAdded` (request `AddExperience`, sent by scripts and by native `PlayerPuppet.OnExperienceGained`) and `ProcessQueuedCombatExperience`. `SetLevel`/`AddLevels` call it with exactly the XP needed for the next level, and `SetLevel` passes the caller's reason on its last step | `PlayerDevelopmentData`, `PlayerDevelopmentSystem`, `RPGManager` |
| XP curve | Skills: 500 XP for level 2 up to 21357 for level 60 (`proficiency_level_to_xp_new`) | `player_level_up_curve.curveset` |
| Perk activation | `ActivateNewPerk` applies the perk level's GameplayLogicPackage; packages are rebuilt from TweakDB on every load (`OnRestored`), not saved | `PlayerDevelopmentData` |
| Arcade | Roach Race and Trauma Drama run in **native** ink controllers; tuning and leaderboards are TweakDB; the leaderboard facts are set natively from TweakDB entries | see section 6 |

Shard types in 2.51 (all "skillbooks", learned automatically on pickup):

| Shard | Effect | Where it comes from |
| --- | --- | --- |
| Cyberware capacity `CWCapacityPermaReward_<Quality>` | +2/+3/+4/+6 capacity | **Random** non-boss NPC drops only: 14 sets in `ControlledLoot.MainTable` (tiers unlock at level 2/9/17/25; 5 % +1 %/attempt, 1 / 0.5 / 0.5 / 0.33 per level; at level 60 0.6..2 %) |
| Same, `CWCapacityPermaReward_2_<Quality>` | same | **Fixed**: cyberpsycho reward (`cyberpsychos_reward`), PL cyberjunkies, PL quest q301 |
| Perk point `PerkPointSkillbook` | +1 perk point | Fixed: 10 minor activities (`Loot_ma_*`), main quest q112, PL open world and q301 |
| Perk point `IKPerkPointSkillbook` | +1 perk point | PL junk vendor at the stadium |
| Attribute point `AttributePointSkillbook` | +1 attribute point | Not in any loot table or vendor (quest-given, [unverified]) |
| Relic point `Espionage_Skillbook` | +1 Relic point | PL quests/devices [unverified] |
| Skill shards (`*Skill_Skillbook*`, `*Skillbook_Strong`) | skill XP | loot and PL vendor |

So only capacity shards drop randomly. Perk and attribute shards are hand-placed, finite rewards.

## 2. Features and hooks

All hooks live in one `ScriptableSystem` (`NetwatchBypassSystem`, module `NetwatchBypass`, like `BreachSolver`) plus `@wrapMethod`s.
Every wrap calls `wrappedMethod()` exactly once and only adjusts before/after.

### F1 Points and capacity

- **Per level:** `@wrapMethod(PlayerDevelopmentData) ModifyDevPoints(type, level)`. If `type == Level` and the
  feature is on: read unspent Primary/Attribute, call `wrappedMethod`, measure the vanilla grant, then
  `AddDevelopmentPoints(configured - vanillaGrant, type)` (negative allowed only down to 0 unspent). The popup reads
  totals afterwards, so it shows the right numbers; its "previous" value is hard-coded value-1 (cosmetic).
- **Start:** `@wrapMethod(PlayerDevelopmentData) RefreshDevelopmentSystemOnNewGameStarted()`: after vanilla, add the
  configured start bonus. Existing saves get it only through the retroactive mode below.
- **Capacity:** no saved data. On player attach and on every settings change, remove and re-add two **non-saved**
  modifiers on `Humanity`: constant `(S - P - 21)` and combined `Level x (P - 3)` (S = capacity at level 1, P = per
  level; vanilla S = 24, P = 3 gives zero). Uninstalling removes them automatically. Optional: raise
  `BaseStats.Humanity.max` (450) via TweakXL when the configured total could exceed it.
- **Ledger:** what the mod has added or removed is kept in quest facts (`nwb_perk_added`, `nwb_perk_removed`,
  `nwb_attr_added`, `nwb_attr_removed`, `nwb_start_done`). Facts are saved with the game and harmless after uninstall.

### F2 Shards

- **Capacity, random drops (default when on):** remove the 14 capacity sets from
  `ControlledLoot.MainTable.controlledLootSets` with `TweakDBManager.SetFlat` + `UpdateRecord` at game start (before a
  save loads). Fallback if the native loot system caches the table: set `chanceBase`/`chanceIncreasePerAttempt` of the
  sets to 0, or ship a static YAML variant. Quest, cyberpsycho and cyberjunkie shards use the `_2_` records and other
  tables, so they are untouched.
- **Optional "also fixed capacity shards":** remove the `_2_` entries from those tables. Default off (they are quest
  and open-world rewards).
- **Perk/attribute/Relic shards:** they never drop randomly, so "stop dropping" does not apply. An option to remove
  the fixed perk shards (minor activities, q112, PL) is possible by editing those loot tables, but not recommended.
  Owner decides (open question).
- A pickup hook (`OnItemAddedToInventory`) is the worse route: the shard is already in the world, and vanilla learns
  it in the same callback.

### F3 Skill XP multiplier

- `@wrapMethod(PlayerDevelopmentData) AddExperience(amount, type, reason, isDebug)`: when on, `reason == Gameplay`,
  `!isDebug`, not inside `SetLevel`/`AddLevels`, and `type` is one of the 5 skills, scale `amount` by the setting.
  A per-skill float remainder keeps small grants from rounding to 0 at 1/100 (in memory; losing it on load is fine).
- `@wrapMethod` on `SetLevel` and `AddLevels` sets a guard flag (`@addField`, not persistent) so forced levels
  (builds, quests, respec tools) are never scaled.
- Optional (open question): the same for character level XP (`Level`) and Street Cred.

### F4 Perk side effects

Per perk (see PERKS.md) an enum `Keep / No side effect / Disable perk`, where the data allows it:

- **TweakDB route:** at game start, before the save loads, `TweakDBManager` edits the specific flats (remove
  `CanDamageSelf` from `Attacks.CyberwareExplosion.hitFlags`; empty `BaseStatusEffect.TechAbility_60_EMP_Blast.packages`;
  set `timeDilationStrength` to 0; ...). Because perk packages are rebuilt from TweakDB on every load, this is
  save-safe. A change in Mod Settings applies on the next save load (shown in the setting description).
- **Bystander filter:** `@wrapMethod(DamageSystem) CheckForQuickExit(hitEvent, cache)`: after vanilla, if the attack
  has `hitFlag.CWExplosion` or `BreachExplosion` (or is one of the listed attack records), the instigator is the
  player and the target is not hostile to the player, add `DealNoDamage` + `DontShowDamageFloater`.
- **Script gates** for behaviour that is not data: `MeleeGroundSlamAttackDecisions.EnterCondition` (Quake),
  `TriggerAttackOnNearbyEnemiesEffector.GetClosestEnemies` (Chain Lightning hostility check).
- "Disable perk" = empty the perk level packages via TweakDB (the perk stays bought, points are not refunded; the
  player can respec). Never change the number of `levels` entries (`currLevel` indexes into it).

### F5 Arcade difficulty (section 6)

## 3. Mod Settings fields

Mod Settings supports bool, int/float sliders (`min`, `max`, `step`) and enums (`displayValues.<Value>`). Fields
default to vanilla. Category names are shown in this order.

| Category | Field | Type | Range / values | Default |
| --- | --- | --- | --- | --- |
| Points | `pointsEnabled` | bool | | false |
| Points | `perkPerLevel` | int | 0 .. 5 | 1 |
| Points | `attrPerLevel` | int | 0 .. 5 | 1 |
| Points | `startPerkBonus` | int | 0 .. 30 | 0 |
| Points | `startAttrBonus` | int | 0 .. 30 | 0 |
| Points | `retroactive` | enum | `ForwardOnly`, `SyncWithLevel` | ForwardOnly |
| Capacity | `capacityEnabled` | bool | | false |
| Capacity | `capacityAtLevel1` | int | 0 .. 200, step 1 | 24 |
| Capacity | `capacityPerLevel` | float | 0 .. 10, step 0.5 | 3 |
| Capacity | `raiseCapacityCap` | bool | (450 -> 1000, applies on next load) | false |
| Shards | `stopRandomCapacityShards` | bool | | false |
| Shards | `stopFixedCapacityShards` | bool | quest-free sources only | false |
| Skill XP | `xpEnabled` | bool | | false |
| Skill XP | `xpGlobal` | enum `XPStep` | 13 steps below | x1 |
| Skill XP | `xpSolo`, `xpShinobi`, `xpEngineer`, `xpNetrunner`, `xpHeadhunter` | enum `XPStepOrGlobal` | `Global` + 13 steps | Global |
| Perks | one field per PERKS.md row | enum | `Keep`, `NoSideEffect`, `DisablePerk` (only the values that exist for that perk) | Keep |
| Arcade | see section 6 | | | |

Log-scale XP steps (enum, display values): **1/100, 1/50, 1/25, 1/10, 1/4, 1/2, 1, 2, 4, 10, 25, 50, 100**
(multipliers 0.01, 0.02, 0.04, 0.1, 0.25, 0.5, 1, 2, 4, 10, 25, 50, 100). This reads "-100 .. 1 .. +100" as
"100x slower .. vanilla .. 100x faster" (to be confirmed by the owner).

## 4. Existing saves

| Change | Effect on an existing save |
| --- | --- |
| Points per level, ForwardOnly | Only future level-ups. Past levels keep vanilla points |
| Points, SyncWithLevel | On load and on every settings change: target = start bonus + (configured per level - 1) x (level - 1), per point type, compared with the ledger; the difference is added to (or removed from) **unspent** points. Spent points are never taken away: a shortfall stays in the ledger and is applied after a respec. Turning the feature off in this mode refunds nothing and removes what is still unspent (the owner may prefer "keep") |
| Start bonus | New games only, unless SyncWithLevel is on (then once, recorded in `nwb_start_done`) |
| Capacity | Immediate and fully retroactive (recomputed modifiers). Lowering it below the installed cyberware: vanilla behaviour for over-capacity applies [unverified: probably blocks new installs only] |
| Shards | Forward-only: shards already learned keep their saved +capacity |
| XP multiplier | Forward-only: past XP and levels are unchanged |
| Perks | Next load: packages are rebuilt from TweakDB; effects active at save time (Fury, Ticking Time Bomb buff) run out |
| Uninstall | Points granted stay (plain unspent/spent points); capacity modifiers vanish; facts remain unused |

No separate "recalculate" button: Mod Settings has no buttons, and `SyncWithLevel` does the same on every change.

## 5. Interactions

- **Respec** (perk reset, TABULA E-RASA, attribute reset): mod points are ordinary points, so they are returned like
  vanilla ones. SyncWithLevel re-checks the ledger after a respec.
- **Other mods:** conflicts with mods that also change per-level points or XP (Custom Points Per Level 28760, Simple
  XP Multiplier 3136, Level Cap Plus 36281, Progression Rewired 40297), capacity (Enhanced Cyberware Capacity 15297,
  More Cyberware Capacity per level 10276), shard drops (Cyberware Capacity Shards RNG Removed 11399), and the EMP perk
  (16902). All of our hooks are wraps, so they stack; the numbers then multiply or add. Document, don't detect.
- Level cap mods: the per-level formula keeps working above 60; the capacity modifier uses the `Level` stat.

## 6. Feature 5: arcade difficulty

Facts (subagent research, spot-checked in TweakDB):

- Only **Roach Race** and **Trauma Drama** (`Shooter`) are playable (`ArcadeMachineControllerPS.IsPlayable`). Panzer
  has data but is blocked; Quadracer and Retros are video only. "Arasaka Tower 3D" is the quest `mws_se5_03`, not a
  cabinet.
- Game logic is native (`gameuiarcade*` controllers), nothing to wrap. Tuning is TweakDB: Roach Race
  `RoachRace.<Level>.duration` 60, obstacle velocities (`Gryphon`, `Raven`), power-ups (`Apple`, `Carrot`); Trauma
  Drama `Shooter.DefaultPlayerControllerData.maxHealth` 4, `invincibleTime` 3, enemy `health`, bullet `speed`/`damage`.
  Roach Race world speed and spawn timing are inkwidget properties of the native controller (out of reach).
- Leaderboards: `RoachRace.RoachRaceScoreboard` (3354 .. 128), `Shooter.ShooterScoreboard` (401210 .. 82500). The
  native scoreboard sets `roach_race_position_1..10` / `shooter_position_1..10` from these entries; quests pay out from
  the facts (Roach Race places 5..1: eddies, Street Cred, outfit; Trauma Drama 1st: `mws_wat_08` Trauma Team AV toy).
  No achievements. **Lowering the targets keeps every reward reachable.** Keep entries in order (scale all).
- Hook: on game start and on settings change, `TweakDBManager.SetFlat` on the scoreboard entry `score` flats (ids
  read at runtime from the scoreboard record) and the tuning flats, then `UpdateRecord`. Whether the native game
  re-reads TweakDB per session is [unverified]; if not, changes apply after a reload.

| Field | Type | Range | Default |
| --- | --- | --- | --- |
| `roachEnabled` | bool | | false |
| `roachTargetPercent` | int | 10 .. 100 | 100 |
| `roachLevelDuration` | int (s) | 60 .. 180 (slows the speed ramp) [unverified effect] | 60 |
| `roachEnemySpeedPercent` | int | 50 .. 100 | 100 |
| `roachPowerupChancePercent` | int | 100 .. 200 | 100 |
| `traumaEnabled` | bool | | false |
| `traumaTargetPercent` | int | 10 .. 100 | 100 |
| `traumaPlayerHealth` | int | 4 .. 16 | 4 |
| `traumaInvincibleTime` | float (s) | 3 .. 10 | 3 |
| `traumaEnemyHealthPercent` | int | 25 .. 100 (bosses included) | 100 |
| `traumaEnemyBulletSpeedPercent` | int | 50 .. 100 | 100 |

Prior art (approach only): Roach Race Difficulty Tweaks 5823 (CET, 2022: targets -30 %, more power-ups), Trauma Drama
highscore tweak 9816 / 9829 (CET, targets only), several YAML health tweaks (20889, 27737). None offers runtime
sliders in Mod Settings or lowering-only limits.

## 7. Prior art (progression)

The Nexus API has no permission fields, so all permissions are unknown. No code is reused.

| Mod | What / how | Gap for us |
| --- | --- | --- |
| Engineer (Tech) Level 60 EMP Blast Removed 16902 (2024) | Replaces the Engineer-60 EMP with survival bonuses (TweakXL, presumably the status effect) | Static, changes the balance; ours disables the blast only, toggleable |
| Enhanced Cyberware Capacity 15297 (2025) | Flat + per-level capacity, removes the 450 cap; Native Settings UI (CET) or redscript; reload needed | CET UI; we use Mod Settings and live modifiers |
| Custom Points Per Level 28760 (2026) | Mod Settings: points per level, every N levels; forward-only | No capacity, no retroactive mode, no start bonus |
| Simple XP Multiplier 3136, Set XP Multiplier 4612/38095 | XP multipliers (redscript) | Linear values; no log scale; ours guards `SetLevel` |
| Cyberware Capacity Shards RNG Removed 11399 (2024) | Drop rate 0 and removes set-location shards (static) | Not toggleable; also removes fixed rewards |
| Give Attribute or Perk Points 9357, Infinite Points 35944, Neu-ReSpec 2881 | CET widgets / respec tools | Out of scope |

## 8. Feasibility

| Feature | Verdict |
| --- | --- |
| F1 points per level | **High.** One wrap, measured delta. Retroactive sync: medium (ledger logic, spent-point edge cases) |
| F1 start bonus | High for new games; existing saves via sync only |
| F1 capacity | **High.** Two runtime modifiers; cap raise via TweakXL |
| F2 capacity shards | **High** (TweakDB list edit). Runtime toggle depends on the native loot system reading TweakDB live [unverified] |
| F2 perk/attribute shards | Not applicable (no random drops); fixed removal possible but discouraged |
| F3 XP multiplier | **High.** One wrap plus guards |
| F4 perks | High for data-only side effects (Ticking Time Bomb self-damage, Engineer-60 EMP, slow-motion values); medium for the bystander filter; low for movement behaviour (Dash, auto-leap) |
| F5 arcade | Medium: targets and Trauma Drama values are TweakDB (easy); Roach Race speed is native |

## 9. Dependencies

redscript 1.0.5, RED4ext 1.31.1, Mod Settings 0.2.38 (all present); **TweakXL** (needed for `TweakDBManager`; already
planned for another mod). ArchiveXL, Codeware and CET are not needed. No RED4ext plugin of our own.

## 10. Test plan

Offline: `redscript-cli compile` and `lint` against the 2.51 bundle plus Mod Settings' `module.reds` (see dev notes).
In game (by the owner; nothing is tested by Claude):

1. Defaults: new game and old save, compare points, capacity, XP gain and a level-up with the mod off and on.
2. Per level 2/0: level up (debug XP or a gig), check popup and perk screen totals; level 60 stops grants.
3. SyncWithLevel: load a level-30 save, raise perk/level to 2 (+29 unspent), lower back (removes unspent only), spend
   points then lower (shortfall kept), respec (shortfall applied).
4. Start bonus on a new game (all three lifepaths and the PL standalone start).
5. Capacity: 24/3 = vanilla; 100/5 at level 30; lower below installed cyberware; uninstall.
6. Shards: kill many NPCs at level 2+ with the option on (no capacity shards), cyberpsycho reward still drops.
7. XP: each step 1/100 .. 100 on one skill; quest skill rewards and skill-book shards; `SetLevel` paths untouched.
8. Perks: each PERKS.md option; save/load with the side effect active; companions and civilians near the blasts.
9. Arcade: lowered targets give the place facts and rewards (phone messages, eddies, Trauma Team toy).

## 11. Risks

- Native code (loot rolls, arcade) may cache TweakDB at load; runtime toggles then need a reload.
- Inline TweakDB record ids (`..._inline<N>`) change between patches: resolve ids at runtime from parent records.
- `CheckForQuickExit` is private and its decompiled branch order looks odd; verify the filter in game.
- Negative point adjustments must never go below 0 unspent (corrupt-looking perk screen).
- Interplay with other progression mods (stacking).

## 12. Open questions for the owner

1. XP scale: is "1/100 .. 1 .. 100" the intended reading of "-100 to 1 to +100"? Also character level XP and Street
   Cred, or skills only?
2. Points: ForwardOnly as default for the retroactive switch? When SyncWithLevel is turned off, keep or remove the
   unspent extra points?
3. Shards: capacity random drops only, or also cyberpsycho/cyberjunkie/quest capacity shards? Remove the fixed perk
   shards at all?
4. Capacity: keep it here or move it to Cyberpsycho (#17)? If it stays, allow values above the 450 cap (TweakXL edit
   of the stat max)?
5. Perks: the per-perk defaults in PERKS.md (all "Keep" until decided).
6. Arcade: are lower targets plus Trauma Drama health enough, or is Roach Race speed (native) required?

## Decisions (2026-12-12)

1. **XP:** three separate multipliers (skill XP, character level XP, Street Cred). Log scale 1/100 … 1 … 100, each
   default 1×.
2. **Points per level in existing saves: always sync automatically.** When the settings change, the points for the
   current level are recalculated. Already spent points are never removed.
3. **Shards: one switch per shard type** (capacity, perk/attribute, Relic, skill, carry-capacity). By default, drops are
   disabled for **capacity** and **carry-capacity** shards; the others default to vanilla. **Changed in 0.2.7 (#95): all shard defaults are vanilla.**
4. **Cyberware capacity moves to Cyberpsycho (#17)** and may exceed the engine's 450 cap there. Netwatch Bypass keeps
   the capacity **shards** (point 3) and no capacity sliders.
5. **Perks:** every perk in `PERKS.md` gets its own switch. Defaults:
   - on by default: Ticking Time Bomb "no side effect"; Engineer-60 EMP blasts off (vanilla since 0.2.7, #95); Chain Lightning "enemies only";
     Vulnerability Analytics "non-hostiles knocked down but not hurt"; **Focus auto-start off** (vanilla since 0.2.7, #95)
   - available, default off: the area-attack fixes (Quake mid-air only, Jailbreak/Limiter Removal, Wrecking Ball/
     Savage Sling, Flash and Thunderclap), the auto-action perks (Vanishing Act, Sensory Protocol, Dash snap, Road
     Warrior), Deep Breath and High Noon slow motion
   - **"Spared" (all "enemies only" fixes) means:** non-hostiles take **no damage**, but can still be knocked down,
     staggered or panic (immersion)
   - **New:** with Focus auto-start off, Focus can be **started manually with a hotkey** (to research; Input Loader
     keybind)
6. **Arcade:** Roach Race speed is native and out of scope; its score targets (the quest-relevant part) can be
   lowered. Trauma Drama is fully adjustable.

### Addendum (2026-12-12): feature 6, damage scaling

Scope extension by the owner for v0.1.0:

- Two sliders, **damage V deals** (to NPCs) and **damage V receives**, each on a log-like step scale 0.1, 0.25, 0.5,
  0.75, 1, 1.5, 2, 3, 5, 10 (default 1 = vanilla), plus a master toggle (default off).
- Optional separate factors for **bosses and elite enemies** (default "same as normal").
- Applied once per hit through the damage pipeline (`@wrapMethod`), including damage over time and quickhack damage.
  Self-damage from V's own effects counts as received. Fall damage stays vanilla.
- Prior art named by the owner: Damage Scaling and Balance (Nexus 1712), study only.

### Addendum (2026-12-12): features 7 to 9, cheats (v0.2.0)

Scope extension by the owner (issue #16), all in Mod Settings, defaults = vanilla/off:

7. **Infinite health:** Off / Immortal (takes damage, never dies, health >= 1) / Invulnerable (no damage).
8. **Infinite stamina:** toggle.
9. **Carry capacity:** extra kg (0..5000, step 50, default 0) and a multiplier (1..20, default 1) on the total
   (base + perks, shards, cyberware).

## Implementation notes (v0.1.0)

Built 2026-12-12 against the 2.51 script bundle and the REDmod TweakDB sources. Compiles with redscript-cli 1.0.5
(`compile`, `--runtime-compatible`, `lint -L pedantic`: 0 warnings, 0 errors) against Mod Settings 0.2.38
(`module.reds` + native class block) and TweakXL 1.12.2 scripts, with and without Mod Settings. All 92 TweakDB
records/flats the code names exist in the REDmod sources. Nothing is tested in the game.

Files (`r6/scripts/NetwatchBypass/`): `Settings.reds` (Mod Settings page), `System.reds` (`NetwatchBypassSystem`:
session state, settings-change listener, player-ready hook), `Math.reds` (pure logic, mirrored by
`tests/nwb_ref.py`), `Points.reds`, `Experience.reds`, `Shards.reds`, `Perks.reds`, `Damage.reds`, `Focus.reds`,
`Tweaks.reds`, `Log.reds`; `r6/tweaks/NetwatchBypass/snapshots.yaml`; `r6/input/netwatch-bypass.xml`.

Where the code deviates from the design above, and why:

1. **Points (F1), decision 2.** No `ForwardOnly`/`SyncWithLevel` switch: the ledger always syncs, on player ready
   (`PlayerPuppet.OnMakePlayerVisibleAfterSpawn`), after every settings change, inside `ModifyDevPoints` (level-up,
   so the popup shows the totals), after `RefreshDevelopmentSystemOnNewGameStarted`, `ResetDevelopmentPoints` and
   `ResetAttributes` (respec). The design's "measure the vanilla grant" step is not needed: the target is computed
   against the verified vanilla grant (1 perk + 1 attribute point per level) for any level, which also covers old
   saves. Ledger facts are `nwb_perk_given`, `nwb_perk_taken`, `nwb_attr_given`, `nwb_attr_taken` (two non-negative
   facts per type instead of a signed one); `nwb_start_done` is not needed because the start bonus is part of the
   target. The ledger is reset when the game overwrites or clears the points (`SetDevelopmentsPoint`,
   `ClearAllDevPoints`). Turning the feature off syncs to 0 (removes the unspent extra points), which answers open
   question 2.
2. **Capacity (F1) removed** (decision 4, moved to #17): no capacity sliders, no `Humanity` modifiers, no cap raise.
3. **XP (F3), decision 1.** Three multipliers (skill, level, Street Cred), no per-skill fields. The guard counter and
   the per-type remainders live in the session system instead of `@addField` on `PlayerDevelopmentData`, so the
   const vanilla methods are not written to.
4. **Shards (F2), decision 3.** One switch per type. Random capacity shards: the 14 sets are removed from
   `ControlledLoot.MainTable.controlledLootSets` at TweakDB load (TweakXL `ScriptableTweak`), at session start and on
   change (the design's primary route). Because native caching is unverified, a second layer removes blocked shard
   items wherever loot shows up in script: `gameLootContainerBase` (item added, container filled), `gameLootBag`
   (NPC drops), and dead or defeated NPCs (`NPCPuppet.OnDeath`, `ScriptedPuppet.OnDefeated`, item added while
   dead). Living NPCs are never touched, so vendor stock is safe. A pickup hook on the player is still not used.
   Capacity has three values (Vanilla / No random drops / No drops), which covers the design's "also fixed capacity
   shards" option.
5. **Perks (F4), decision 5.** Runtime mechanisms instead of TweakDB package edits where possible, so most switches
   are live and save-safe:
   - "Disable perk" (Ticking Time Bomb, Vanishing Act): an `ActivateNewPerk` wrap removes the level's gameplay
     package right after vanilla applies it (also on load); a live switch removes or re-applies the packages of
     every bought level. No empty-package record, no change to `levels`.
   - Ticking Time Bomb "no side effect": the `CheckForQuickExit` filter instead of removing `CanDamageSelf` from
     `Attacks.CyberwareExplosion`. The filter matches the record id, so `CWMalfunctionEMPExplosion` (which inherits
     `CWExplosion`) is not affected.
   - Spare filter: `DealNoDamage` + `DontShowDamageFloater` after vanilla `CheckForQuickExit` for puppets whose
     attitude to the player is not `AIA_Hostile`; the pipeline continues, so hit reactions (knockdown, stagger,
     panic) stay. Attacks: `Attacks.CyberwareExplosion` (Ticking Time Bomb), `hitFlag.BreachExplosion` and
     `Attacks.BreachEMPExplosion` (Vulnerability Analytics), `Attacks.ChainLightning` and `ChainLightningTech55`,
     the five Projectile Launcher `GigaChadRelicCharged` attacks (Jailbreak; Gorilla Arms and Mantis Blades
     variants not identified), melee subtype `BodySlamAttack` and `Attacks.ThrownNPCImpact` (Wrecking Ball / Savage
     Sling). Note: the vanilla Tranquilizer fragment names `Attacks.TranquilizerProjectileRelicCharged`, which does
     not exist in the 2.51 sources; the existing `TranquilizerProjectileGigaChadRelicCharged` is used.
   - Engineer-60 EMP: `BaseStatusEffect.TechAbility_60_EMP_Blast.packages` is emptied through `TweakDBManager`; the
     vanilla list is read back from a YAML snapshot clone (`$base`) when switched on again.
   - Gates: Quake `MeleeGroundSlamAttackDecisions.EnterCondition` (false on the ground), Chain Lightning
     `TriggerAttackOnNearbyEnemiesEffector.GetClosestEnemies` (non-hostiles dropped from the candidates before the
     closest are picked), Sensory Protocol `PlayerPuppet.CanAvoidCombatWithDodge`, Road Warrior
     `TimeDilationHelper.CanUseTimeDilation` (false in a vehicle), Flash and Thunderclap
     `MeleeLeapDecisions.EnterCondition` (refuses a leap at a non-hostile target; also affects Mantis Blades leaps).
   - Values: Focus `focusedStaminaThreshold` 90 to 1000 (the pool value is a percentage), Deep Breath and High Noon
     `timeDilationStrength` to 0, Dash `playerStateMachineLocomotion.dodge` `maxDistToTarget`/`minDistToTarget` to
     0. Each is restored only when it still holds the mod's value.
   - Edgerunner and Overclock "no health cost": a non-saved `Multiplier 0` stat modifier on
     `EdgerunnerHealthReduction` / `OverclockedStateHealthCost`.
   - Defaults follow decision 5; everything else is Keep.
6. **Focus hotkey** (decision 5, "to research"): implemented. Input Loader action `NWBFocusManual` appended to the
   `Aiming` context with a mapping `overridableUI="nwbFocusKey"`, rebound through the Mod Settings `EInputKey` field
   of the same name, received with `RegisterInputListener`. The start repeats the 2.51 `AimingStateEvents.OnEnter`
   block (status effect, UI event, full-screen effect, sound, Deep Breath dilation) with the vanilla rules (perk
   level 2, weapon types, stamina above 90 %); vanilla ends it on aim exit. Keyboard and mouse only.
7. **Arcade (F5), decision 6.** Roach Race: score targets only (the duration, obstacle speed and power-up fields of
   section 6 are dropped with the speed). Trauma Drama: targets, player health, invincibility, enemy health (the 9
   enemy records, props excluded, floor 0.5) and enemy bullet speed (the 10 `E` bullet records). Scoreboard entry
   ids are read from the scoreboard at runtime; the vanilla scores are constants. No separate enable toggles: 100 %
   and the vanilla values are vanilla.
8. **Damage (feature 6).** Hook: `DamageSystem.ProcessQuickHackModifiers` (wrapped, multiply after vanilla). It runs
   exactly once per hit in `Process`, after every other modifier and before `ProcessOneShotProtection` and
   `DealDamages`; hits marked `DealNoDamage` never reach it. Dealt = player instigator on an `NPCPuppet` target;
   received = player target (self-damage included). Boss/elite = `gamedataNPCRarity` Boss, MaxTac or Elite (target
   for dealt, instigator for received). Fall damage is a pressure-wave hit (`Attacks.HardLanding`,
   `VeryHardLanding`, `DeathLanding`); all pressure-wave hits on the player are excluded. Vehicles and devices as
   targets are not scaled.
9. **TweakDB application** (the design's prototype/unverified runtime switch): values are written at TweakDB load
   (`ScriptableTweak.OnApply`, before any save loads), at session start and after every change. This is the
   design's fallback: if a native system caches the data, the change still applies on the next load. Whether Mod
   Settings has loaded the user's values when `OnApply` runs is unverified; the session-start pass corrects it.
10. **No YAML for switchable data** (a static YAML variant cannot follow Mod Settings); the only YAML is the EMP
    snapshot.
11. **Dependencies:** TweakXL required (`Tweaks.reds`); Mod Settings optional as in breach-solver (defaults apply
    without it); Input Loader optional (hotkey only).

In-game checks still open (owner): the test plan in section 10 without capacity, plus the hotkey (Input Loader merge
into `Aiming`, Mod Settings rebinding), the Engineer EMP snapshot restore, the Dash values, the loot-bag filter, and
the damage factor on DoT ticks and quickhacks.

## Implementation notes (v0.2.0)

Compiles with redscript-cli 1.0.5 (`--runtime-compatible`, `lint -L pedantic`: 0 warnings, 0 errors), with Mod
Settings 0.2.38 and TweakXL 1.12.2, and without Mod Settings. 30 unit tests (carry capacity math added). Not tested
in the game. New file `Cheats.reds`; hooks in `System.reds` (`ApplyAll`), settings in `Settings.reds`.

- **Health (7):** `GodModeSystem` (`GameInstance.GetGodModeSystem`), `AddGodMode(id, Immortal|Invulnerable, source)`
  with the source `n"NetwatchBypass"`. Every apply starts with `ClearGodMode(id, source)`, which only drops this
  mod's entries, so quest scripts (`JohnnyReplacerSequence`, `GracePeriodAfterSpawn`, `Default`) keep their own.
  Applied on player ready and on every settings change, cleared on system detach. The damage pipeline reads
  `HasGodMode(Invulnerable / Immortal)` (`GetImmortality`), so no damage hook is needed. Whether the god mode state is
  saved with the game is unverified; the mod re-applies it on every load either way.
- **Stamina (8):** a `ScriptStatPoolsListener` subclass registered on `gamedataStatPoolType.Stamina`. When the pool
  (a percentage, as in the vanilla `StaminaListener`) drops below 100 it requests 100 % again
  (`RequestSettingStatPoolValue(..., 100.0, player, true)`). Event driven, no polling and no change to costs, so
  regeneration and the vanilla stamina state machine keep working. Costs from any source (sprint, dodge, jump, melee,
  blocking) are covered. Unverified: whether a one-tick dip shows in the bar or triggers the exhausted state.
- **Carry capacity (9):** `StatsSystem.AddModifier` (not saved; re-applied on load and on change, removed first) with
  `RPGManager.CreateStatModifier(CarryCapacity, Additive, kg)` and `(CarryCapacity, Multiplier, mult)`, followed by
  `PlayerPuppet.EvaluateEncumbrance()` to refresh the overweight state. Vanilla uses `Additive` (base 200, skill
  passive) and `AdditiveMultiplier` (cyberware). The engine order is assumed to be additive sum, then additive
  multipliers, then multipliers, so the multiplier covers the total; the additive percentage bonuses also scale the
  extra kg (small difference). Pure math: `NWBMath.CarryBonus/CarryMultiplier/CarryTotal`, mirrored in
  `tests/nwb_ref.py`.

### Addendum (2026-12-13): idempotent apply, stamina restore (v0.2.2, issues #16 / #22)

Owner log: `infinite health Immortal: god mode NOT reported by the game, Immortal sources [NetwatchBypass]` every
7 to 50 s. Every mod's log showed "settings changed" at the same moments, except Apartment Companions, which hides
its own: its 2-second tick wrote the iguana status row whenever the text changed, and the text showed minutes, so
`ModSettings.AcceptChanges()` ran once per in-game minute (7.5 s). Mod Settings then calls every registered
`OnModSettingsChange` synchronously (and rewrites `user.ini` and re-runs the input overrides, a suspect for #22).
Fixed at the source (Apartment Companions 0.2.1: day steps) and here:

- `OnModSettingsChange` has a re-entrancy guard; `ApplyAll` returns whether anything changed.
- God mode: `NWBMath.GodModeAction(mode, ownImmortal, ownInvulnerable)` from `GetGodModeSources` (0 nothing, 1 set,
  2 clear). Only 1 and 2 touch the `GodModeSystem`; tested to reach a fixed point in one step. `HasGodMode` is false
  right after `AddGodMode` (presumably evaluated a frame later; it lists the source at once), so it no longer drives
  any decision; with Debug log on one `DelayCallback` 1 s later logs what the game reports **[result unverified]**.
  The same applies to the Health listener's re-check (`RecheckHealth`).
- Stat modifiers: `NWBMath.ModifierKey`; rebuilt (and `EvaluateEncumbrance()`) only when the key changes.
- Health listener: registered once; `OnPlayerReady` drops it first (the pool may not exist at attach time).
- Stamina: the pool is set to 100 % only when the option goes on. Off: unregister, then `RestoreVanillaStamina`:
  reads `PlayerStateMachine.Stamina` (0 rested, 2 exhausted), `BaseStatusEffect.PlayerExhausted` and the pool, and
  removes the effect if it is present without the Exhausted state (`NWBMath.IsStaleExhaustion`). Also on player ready
  with the option off (a save made with it on). The mod adds no stamina modifier, effect or HUD flag.
- HUD bar (`StaminabarWidgetGameController`, vanilla 2.51): visible only when not full or in combat / a restricted or
  dangerous zone; opacity `1.05 - value`; `m_forceHidden` toggles on every `HolsterWeapon` press
  (`OnAction`, `IsButtonJustPressed`). Nothing of this depends on the mod. A hidden bar while V pants means the HUD's
  last value was 100 % (no pool update reached it) or the holster toggle; the diagnostics trace logs both the pool
  crossings and the holster presses.
- The vanilla `StaminaListener` adds the Stamina state machine on demand below 100 % and removes it at 100 %; the old
  "refill on every drop" made that add/remove happen on every drain tick while sprinting. Whether that can strand the
  Exhausted state is **unverified**; the restore above covers the leftover effect.

### Addendum (2026-12-12): infinite health hardening (v0.2.1, issue #16)

Report: Immortal set, player still flatlined; damage scaling worked. Reading the 2.51 scripts: Immortal is honoured in
script only by `StatPoolsManager.DrainStatPool` (health floor of 1 %, via `HasGodMode(Immortal)`) and by vehicle code;
the `ImmortalTarget` hit flag is consumed natively. The mod added the god mode from one event only
(`EndGracePeriodAfterSpawn`, which is scheduled only when the TweakDB grace duration is > 0) and never checked the
result, so a missing or later removed entry went unnoticed. The native side of `GodModeSystem` cannot be inspected.

- Apply on `PlayerPuppet.OnGameAttached` (every spawn/load), on player ready and on every settings change; each apply
  starts with `ClearGodMode(id, source)`, then `AddGodMode`, then `HasGodMode` is checked and logged with the sources.
- `NWBHealthListener` (Health pool): when health (percent) drops below 40 and the god mode is missing, it is re-applied.
  Event driven; registered anew on every apply, so a pool that did not exist at attach time is not missed.
- Second layer, independent of the god mode: wrap `DamageSystem.ProcessOneShotProtection` (the last stage before
  `DealDamages`, after damage scaling) and clamp the player's health damage. Immortal: at most `health - 1` points
  (below 1 point becomes 0, because `ApplyDamage` raises damage in (0, 1) to 1). Invulnerable: 0, except for hits with
  `IgnoreImmortalityModes`. Pure logic: `NWBMath.HealthDamageCap/HealthDamageFactor/NeedsGodModeCheck`, tested.
- Not covered: health removed outside the damage pipeline (direct pool changes, scripted kills).

### Addendum (2026-12-21): food and drinks (v0.2.13, issue #175)

Read from the 2.50 and 2.51 scripts (the hooked classes are identical), the REDmod tweaks and the owner's logs of
0.2.11 and 0.2.12 on 2.50. 0.2.13 works in the game (2.50).

Seen in game (2.50):

- **The effect is applied later.** After `ConsumeAction.ProcessStatusEffects` the game still reports the old time; the
  new one is there about 0.1 s later. 0.2.11 set the time in that gap, and the buff stayed at 450 s.
- **The duration comes from the start of the game.** 0.2.12 wrote 2056 s at the use (value, group and effect record
  updated), the buff got the 7200 s written when TweakDB loaded.
- **A save keeps a buff's time and total** ("255.6 of 450 s" while TweakDB held 7200 s).
- **A nested next-frame callback never runs** (`DelayCallbackNextFrame` from inside a delay callback; known from
  better-hacking, issue #52). 0.2.12 lost its checks that way.
- Mod Settings values are already loaded when `ScriptableTweak.OnApply` runs.

Design:

- **Hook for a use:** `ItemActionsHelper.SetupItemAction` creates a `ConsumeAction` for `Eat`, `Drink` and `Consume`.
  The wanted time is computed before the vanilla code and kept in the system until the checks are done, so several
  items eaten in the backpack all count although the game still reports the old time.
- **Raised duration, fixed at 4 hours.** `duration` is a foreign key; it is pointed to an own group instead of changing
  the game's, because `Items.WellFedDuration` is also the stat behind the item tooltip. The original key is kept in a
  clone of the effect record.
- **Trim in the player's applied event.** `ApplyStatusEffectEvent` has `isNewApplication`, so it also comes for a
  refresh; `isAppliedOnSpawn` marks restored effects. Three guards protect a restored buff: that flag, "player ready"
  not reached yet, and a fresh buff has (nearly) all of its duration left.
- **Timed checks** (`DelayCallback`, not dilated). If the delay stands still in a paused menu, the buff does too, and
  the wanted time stays remembered. The first check only waits if the event has not come yet; the second acts without it.
- **Options off:** the key goes back. If the game keeps 4 hours until it restarts, a fresh buff is cut to 450 s. The
  icon divides by min(total, one item's time), which is the vanilla value at the defaults.
- **Option turned on in a running game:** by the log the game keeps 450 s. The setter is still tried (whether it can go
  above the total after the apply is unknown); if it fails, the log asks for a restart, and the setting's text says so.
- **[unverified]** the setter lowers the time for these effects (vanilla lowers cyberware cooldowns with it); the event
  reaches the player for both effects; `isAppliedOnSpawn` on a load; whether a story scene applies the effects directly
  (no script does).
