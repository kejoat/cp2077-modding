<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# apartment-companions: design

Status: v0.2.7 (petting fix, see "Petting fix (v0.2.7, issue #144)" at the end); v0.2.0 implemented: v0.1.0 (see "Implementation notes (v0.1.0)") plus petting without an animation (see
"Cat petting: feasibility" and "Implementation notes (v0.2.0)" at the end); not yet tested in the game. Research date: 2026-12, game 2.51 + Phantom Liberty.
Items marked **[unverified]** must be checked in the game or in the game files before they are built on.

Goal: small quality-of-life features for V's pets in the Megabuilding H10 apartment, all configured through
**Mod Settings**. Project rule: no CET overlay; redscript first.

## 1. Verified vanilla mechanics

Method: quest files extracted from the game archives with WolvenKit.CLI 9.1.1 (`unbundle`, `convert serialize`) and
the game scripts decompiled from `r6\cache\final.redscripts` with redscript-cli 1.0.5. **The game scripts contain no
iguana, egg or cat logic.** Everything lives in quest graphs (`.questphase`, `.scene`).

### 1.1 Iguana egg

| What | Value | Evidence |
| --- | --- | --- |
| Egg item | `Items.q005_iguana_egg` ("Iguana Egg") | item conditions in `mws_wat_02.questphase` and `mws_wat_02.scene`; en-us onscreens |
| Egg in the world | `base\quest\main_quests\prologue\q005\entities\q005_iquana_egg.ent` (sic), entity class `gameLootSlotSingleItem` holding the egg | entity JSON |
| Where | Yorinobu's penthouse in Konpeki Plaza, quest **q005 "The Heist"**. No q005 phase references the egg, so it is a static loot slot, available while the penthouse is loaded. Exact spot and "missable after The Heist": guides only **[unverified]** | q005 phases; guides |
| "Mentioned" | Jackie at the terrarium: "Look, V, another fuckin' iguana!" (`q005_07_vip_apartment.scene`). The egg itself is never mentioned in dialogue | en-us subtitles |
| Hatching quest | `base\open_world\mini_world_stories\watson\mws_wat_02\mws_wat_02.questphase` + `scenes\mws_wat_02.scene` | quest JSON |

The `mws_wat_02` phase runs these nodes in order:

1. Pause until the player holds ≥1 `Items.q005_iguana_egg`.
2. Pause until `q101_done` > 0, the end of **q101 "Playing for Time"**. The wiki quest-ID list maps
   `q101_resurrection` to Playing for Time.
3. Pause until the player is inside trigger `#mws_wat_02_tr_interior_v_room` (V's room).
4. The scene offers **"[Place iguana egg]"** at a **bowl** (`#mws_wat_02_bowl`). It removes the item, sets
   **`mws_wat_02_egg_placed` = 1** and shows the egg through prefab variant `#mws_wat_02_deco`. Vanilla has no
   incubator device: the "incubator" in this design means that bowl.
5. **`questGameTimeDelay_ConditionType` days = 90** (hours/minutes/seconds 0). This is game time, so sleeping and
   skipping time count.
6. Set **`mws_wat_02_iguana_hatched` = 1**. A scene node waiting on this fact spawns community `#mws_wat_02_iguana`
   and offers "[Pet]" (`mws_wat_02_iguana_petted`).
7. Pause until `q203_active` (Path of Glory), then the iguana moves to the penthouse planter.

The delay is armed when the egg is placed, so the hatch timer starts at placement. Its start time is internal
quest-node state in the save, and **no script API reads it**. This matches Nexus 5112's note that a changed `days`
value only affects eggs placed later. Setting `mws_wat_02_iguana_hatched` = 1 from script skips the wait: the
scene's pause node reacts to the fact live. When the vanilla delay later runs out, it sets the fact to 1 again, which
changes nothing.

**Where elapsed time can be read:** nowhere in vanilla. The mod must record its own timestamp (see 3.1).

### 1.2 Nibbles

| What | Value | Evidence |
| --- | --- | --- |
| Logic | `q003\phases\q003_stout.questphase` (journal `q003_stout` "Venus in Furs"; starts after The Pickup), subphase gated by **`q101_done` > 0** | phase JSON |
| Adoption | `q003_08_stout.scene`: "[Leave food]" removes **`Items.LowQualityFood11`** (cat food). Then pause until V leaves trigger `#q003_tr_cat_spot` (the bowl spot just outside V's door). Then **4 game hours**. Then V is back in the trigger, and "[Pick up]" sets **`nibbles_unlocked` = 1** | scene JSON |
| "Food left" | no fact: scene-internal state | scene JSON |
| In the flat | community `#q003_nibbles`; a randomizer picks sleep, lie, scratch, eat and idle spots; shower reaction `nibbles_in_shower` | phase JSON, quest sector |
| Animations | vanilla already has synced pet-cat animations in `q003_08_stout.scene` (`synced__pet_cat__forward__01__player/___cat`, `synced__pet_cat__01_man_player_1`) | scene JSON |
| Apartments | only H10. The 2.0 apartments have no cat | communities, sectors |

Guides say the cat food comes from a food vendor and that there is no story gate. **Correction:** the phase waits for
`q101_done`, so cat food left before Playing for Time does nothing. The cat food vendor's location is **[unverified]**.

Anchor positions from the quest sector (trigger-node origins, not centres **[unverified as anchors]**): V's room
(-1381.8, 1270.8, 123.1); cat spot (-1395.7, 1252.4, 123.0).

### 1.3 Script APIs (present in the 2.51 dump)

- `QuestsSystem.GetFact/SetFact`.
- `RegisterListener(fact, obj, n"Cb")`. The callback takes `(value: Int32)`.
- `TimeSystem.GetGameTime()`. `GameTime.GetSeconds(t)` returns total game seconds: inferred from vendor timers
  **[verify]**.
- `TransactionSystem.HasItem/GiveItem`.
- `SimpleScreenMessage` through `UI_Notifications.WarningMessage`.
- `gameLootContainerBase.OnGameAttached` and `MarkAsQuest`. Whether `gameLootSlotSingleItem` inherits these is
  **[unverified]**: the class is not script-declared.
- `ResolveNodeRef` and `Cast(GlobalNodeRef) -> EntityID`.

## 2. Prior art and permissions

| Mod | How it works | Requirements | Permissions |
| --- | --- | --- | --- |
| Nexus 5112 "Faster Iguana Hatch" 2.0.3 (DJ_Kovrik) | `.archive` variants (10/30/45 days) that change the `days` value in the hatch questphase. Separate "Cheat" `forceIguanaHatchCheat.reds` forces the hatch (presumably sets the fact; not inspected). Works only if installed **before** placing the egg | none (+ redscript for Cheat) | could not be read **[owner: check tab]** |
| Nexus 6198 "Pet Your Cat" 3.1.1 (Deceptious, 2026-09) | archive only (`#PetTheCat.archive`). Replaces `q003_stout.questphase`, `q003_08_stout.scene` and q003_08 localization. Its description also lists `mq000_01_apartment.scene` and a quest streaming sector, but its 3.0.0 changelog says it no longer edits apartment files. "Fuss/Greet", then the cat moves 50/50 to the holo-ad sit spot or the laundry basket, then "Pet". Uses existing synced animations | no CET, AMM or redscript | Checked by the owner 2026-12-13: **upload elsewhere not allowed under any circumstances**; modification, asset use, forks and **modification with generative AI** need the author's permission. So: never bundled, never opened; soft dependency only |

The Nexus web pages refuse automated fetches, and API v1 has no permission fields. **Verdict: own clean
implementation, no reuse.** Neither mod is needed as a source: every fact, item and animation above comes from vanilla
data. We copy no code or assets from either mod. For petting, v1 relies on a **soft dependency** (Pet Your Cat is
recommended, not required), and the mod does not touch the vanilla files that Pet Your Cat replaces. Both mods stay
compatible:

- 5112: whichever trigger fires first wins.
- 6198: no file overlap.

## 3. Feature design

One `ScriptableSystem` (`ApartmentCompanions.System`) holds the state machine.

**Ticks:**

- on save load (`OnRestored`, plus `PlayerPuppet.OnGameAttached` for new games);
- on fact listeners: `mws_wat_02_egg_placed`, `mws_wat_02_iguana_hatched`, `nibbles_unlocked`;
- a light poll every 2 s real time through `DelaySystem`: a few `GetFact` calls, one inventory check and one distance
  check.

**Mod state** is stored in **quest facts**, which the save keeps and which stay harmless after an uninstall:

| Fact | Meaning |
| --- | --- |
| `apco_egg_start_min` | game minutes (`GetSeconds/60`) when tracking began; 0 = not tracked |
| `apco_egg_start_exact` | 1 = observed at placement; 0 = egg placed before install (start is a lower bound) |
| `apco_hatched_by_mod` | 1 when the mod forced the hatch |
| `apco_heist_hint_done` | the Heist hint was shown |

### 3.1 a) Configurable hatch duration

- Effective duration `D` = `hatchValue` × (1 or 7), clamped to 1..90 days.
- When `egg_placed` = 1, `hatched` = 0 and elapsed ≥ `D`: `SetFact(n"mws_wat_02_iguana_hatched", 1)`. If V is in the
  room, the iguana appears live **[verify]**; otherwise it appears on the next room entry.
- **Longer than 90 days is not possible** without editing the questphase, because the vanilla timer always fires at
  90. That edit would conflict with 5112 and only work for eggs placed later. The vanilla timer therefore remains an
  upper bound: the mod can only speed hatching up.
- **Duration changed mid-hatch:** elapsed is measured from the stored start, so the new duration applies at once. A
  shorter duration that is already exceeded hatches on the next tick. A longer one (up to 90) keeps waiting.
- **Ongoing save, egg placed before install:** the start is unknown. Tracking begins at the first load
  (`exact` = 0), elapsed is shown as "at least …", and the vanilla 90 days (counted from the real placement) still
  cap it. Option `hatchNow` (one-shot) hatches at once.
- **Already hatched:** no action; the status shows "Hatched".

### 3.2 b) Elapsed time

The status text is built from facts and the stored start:

- "Iguana egg placed 12 d ago. Hatches within 18 d." (whole in-game days since 0.2.1, so the row is rewritten at most once per in-game day).
- "Iguana egg placed before the mod was installed (tracked for 3 d). Hatches within 87 d." (when `exact` = 0).
- "Hatched".

Two outputs:

1. A **status line in Mod Settings**. Mod Settings 0.2.38 has no read-only field type. The mod writes the text into
   a `String` setting through `ModSettings.GetVars(...)` and `ModConfigVarString.SetValue` when the pause menu opens.
   Typed edits are overwritten. Caveats: the text is per save but `user.ini` is global, and it is stale in the main
   menu **[verify that SetValue refreshes the row]**.
2. A **hint on entering V's room**, at most once per visit. V's room is detected by distance to the room anchor
   (< 8 m **[tune]**), and the hint is an on-screen `SimpleScreenMessage`. Being near the bowl (< 2.5 m) re-shows it
   after a cooldown. Precise look-at detection on the bowl is not used: the bowl is a scene interaction, not an
   entity.

### 3.3 c) Hint when hatching has not started

Shown in the same two outputs. The state comes from `q005_active`, `q005_done`, `q101_done`, `HasItem(player, egg)`
and `egg_placed`:

| State | Hint |
| --- | --- |
| before or during The Heist, no egg | "An iguana egg waits in Yorinobu's penthouse (Konpeki Plaza) during The Heist. Take it." |
| egg held, `q101_done` = 0 | "Keep the egg. After Playing for Time, place it in the bowl in V's apartment (H10)." |
| egg held, `q101_done` = 1 | "Place the egg in the bowl in V's apartment." |
| `q005_done`, no egg, not placed | "Egg missed: it can only be taken during The Heist." Optional one-shot `restoreEgg` (default off) does `GiveItem(egg, 1)`, as vanilla's own debug quest does |

The egg could also sit in the stash, where `HasItem` on the player misses it **[verify whether quest items can be
stashed]**.

### 3.4 d) Heist hint "Get the egg"

The **lightest approach is pure redscript**:

1. `@wrapMethod(gameLootContainerBase) OnGameAttached`: if the container holds `Items.q005_iguana_egg`, keep a weak
   ref to it ("obtainable").
2. While `q005_active` = 1 and the player lacks the egg, the poll measures the distance to that container. Within
   12 m **[tune]**, it shows once: "There's an iguana egg here. Take it, it can hatch in V's apartment later."
3. Optional `MarkAsQuest(true)` gives the egg the quest highlight in scanner and focus.
4. Picking up the egg shows "Egg taken".

"Mentioned" is approximated by "the penthouse is loaded and V is near the egg". Hooking Jackie's scene line is not
worth it.

The **alternative** is a real journal objective. An ArchiveXL quest phase (`quest: phases: path/parent
base\quest\cyberpunk2077.quest`) plus a custom `.journal` (`journal:` key) is authored in WolvenKit. Its nodes pause
on `q005_active` and an area trigger, add the objective, succeed on the inventory condition and fail on `q005_done`.
The objective would appear as a separate entry, not inside The Heist **[unverified: whether an objective can be
injected into the vanilla q005 entry]**. More effort and binary assets: phase 2 at the earliest.

### 3.5 Cat

| Item | Design |
| --- | --- |
| Hint "how to get Nibbles" (owner idea) | while `nibbles_unlocked` = 0. Before `q101_done`: "A stray cat shows up outside V's door after Playing for Time." After it: "Leave cat food in the bowl outside V's door, go away, come back after about 4 hours, then pick the cat up." Shown near the cat spot or on entering V's room, once per visit, and in the cat status line. Optional: say whether V carries cat food (`LowQualityFood11`) |
| Status line | "Adopted" / "Not adopted" (+ hint) |
| Petting | Superseded on 2026-12-13 (see "Cat petting: feasibility"): a reaction-only petting is feasible in redscript and ships in v0.2.0; the animated version still needs the asset route. Original text: **not feasible in redscript only.** Script cannot add an interaction to a community NPC and play a synced player+cat animation (that needs a scene or workspot). v1: recommend Pet Your Cat (soft dependency) and touch none of its files. Phase 2 option: own ArchiveXL-injected quest phase + small `.scene` that shows "[Pet]" near Nibbles when `nibbles_unlocked` = 1 and plays the vanilla synced pet animations. No vanilla files are replaced, but it must not take the cat while a vanilla scene drives it **[risk]**, and it duplicates Pet Your Cat if both are installed |
| Petting options (phase 2) | `pettingEnabled` Bool; `petCooldownMin` Int 0..120; `purr` Bool (vanilla events `anm_cat_purring_start/stop`); `petBuff` Bool, off by default (a short TweakXL status effect, if the owner wants gameplay) |
| Other apartments (idea, out of scope) | Nibbles exists only in H10. Other apartments would need an own community/spawner, a streaming-sector addition and quest logic (third-party "Apartment Cats" mods add separate cats). Open question, own issue if wanted |

### 3.6 Mod Settings (`@runtimeProperty("ModSettings.mod", "Apartment Companions")`)

| Category | Field | Type | Default | Notes |
| --- | --- | --- | --- | --- |
| Iguana | `iguanaEnabled` | Bool | true | master switch; off = vanilla |
| Iguana | `hatchUnit` | enum { Days, Weeks } | Days | |
| Iguana | `hatchValue` | Int 1..90 | 90 | clamped to 90 days total (weeks 1..12) |
| Iguana | `hatchNow` | Bool | false | one-shot; the mod resets it after hatching |
| Iguana | `iguanaHints` | Bool | true | on-screen hints (b, c) |
| Iguana | `iguanaStatus` | String (max 120) | "" | status line, written by the mod; edits are overwritten |
| Heist | `heistHint` | enum { Off, Message, MessageAndHighlight } | Message | d) |
| Heist | `restoreEgg` | Bool | false | one-shot rescue if the egg was missed |
| Cat | `catHints` | Bool | true | adoption hints |
| Cat | `catStatus` | String (max 120) | "" | status line |
| Debug | `debugLog` | Bool | false | `FTLog` lines for bug reports |

## 4. Feasibility

| Feature | Verdict | Lightest approach |
| --- | --- | --- |
| a) duration | doable with caveats (≤ 90 days only) | redscript: own start fact + `SetFact(hatched)` |
| b) elapsed | doable with caveats (pre-install saves give a lower bound; status line is pseudo read-only) | redscript: fact timestamp, String status, room message |
| c) not-started hint | doable | redscript: facts + inventory |
| d) Heist hint | doable with caveats (loot-class hook unverified) | redscript: loot hook + proximity message + optional highlight. Journal objective: doable, heavy (ArchiveXL + WolvenKit) |
| Cat hint | doable | redscript: `nibbles_unlocked`, `q101_done`, distance |
| Cat petting | not feasible in redscript only; doable with caveats as ArchiveXL quest phase + scene | v1: soft dependency on Pet Your Cat |

## 5. Layout, dependencies, tests, risks

Files in game layout (v1 is redscript only):

```
mods/apartment-companions/
  README.md  DESIGN.md  CHANGELOG.md
  r6/scripts/ApartmentCompanions/
    Settings.reds   (Mod Settings class)
    System.reds     (ScriptableSystem, ticks, fact listeners, state)
    Iguana.reds     (hatch timing, status text, hints)
    Heist.reds      (@wrapMethod gameLootContainerBase, proximity hint)
    Cat.reds        (adoption state, hints)
    Ui.reds         (SimpleScreenMessage, status strings)
  tests/            (offline compile check, status-text unit cases)
  # phase 2 only: archive/pc/mod/ApartmentCompanions.archive + .archive.xl, WolvenKit project sources
```

**Dependencies:** redscript 1.0.5, RED4ext 1.31.1 and Mod Settings 0.2.38. Mod Settings itself needs ArchiveXL
1.28.x, so ArchiveXL 1.28.13 is present anyway. No CET, Codeware or TweakXL in v1. Phase 2 adds content for ArchiveXL
1.28.13. All versions have been tested offline only so far.

**Test plan:**

- **Offline:** `redscript-cli compile` and `lint` against the 2.51 bundle plus the Mod Settings stubs (as in
  breach-solver), and Python unit tests of the duration and elapsed-time formatter.
- **In game (owner).** Each scenario needs a save:
  1. New placement with 1 day set: sleep 24 h, leave and re-enter, the iguana appears.
  2. Egg placed before install: the status shows "≥", and `hatchNow` works.
  3. Already hatched: no changes.
  4. Duration changed mid-hatch, shorter and longer.
  5. Heist save before the penthouse: the hint appears and disappears after pickup; check the highlight.
  6. Missed-egg save with `restoreEgg`.
  7. Cat not adopted, before and after Playing for Time: hints. Adopted: silent.
  8. With 5112 and Pet Your Cat installed.
  9. Uninstall: the save loads and the iguana stays.

**Risks:**

- The `GameTime` seconds semantics.
- Mod Settings String rows as status: refresh behaviour, `user.ini` write, stale text.
- The loot-slot class hook (fallback: check every loot container's inventory only while `q005_active`).
- Room anchors taken from trigger origins.
- Setting `hatched` while the vanilla scene is mid-interaction.
- Hint spam (rate-limit per visit).
- English-only texts.

**Open questions for the owner:**

1. Is a cap of 90 days (vanilla maximum) acceptable for a)?
2. Status in Mod Settings as an overwritten text row, or on-screen messages only?
3. Pre-install eggs: count from install (default) plus the `hatchNow` button. OK?
4. d): message only, or also the scanner highlight? Is a journal objective (phase 2, ArchiveXL) wanted?
5. Is the `restoreEgg` rescue acceptable (cheat-like, off by default)?
6. Cat petting: v1 recommends Pet Your Cat, and own scene-based petting comes in phase 2. Which petting options
   matter (cooldown, purr, buff)?
7. Hint language: English only, or English + German via localization?
8. Nibbles in other apartments: separate issue?
9. Please check the Nexus "Permissions" tabs of 5112 and 6198 (they could not be read automatically).
10. Which test saves exist (mid-Heist, egg placed, cat not adopted)?

## Decisions (2026-12-12)

1. Hatch duration: a slider from instant to **at most 90 days** (vanilla). The mod can only shorten the quest delay.
2. Iguana status: **both** a status row in Mod Settings (rewritten text row) **and** a short on-screen message at the
   incubator.
3. Eggs placed before the install: the mod's own clock starts at the install (status "at least X days"), plus a
   one-shot **"Hatch now"** switch.
4. Heist hint: an on-screen **message plus a scanner highlight** of the egg, both switchable. No journal objective.
5. "Restore missed egg": a toggle, default off. Texts in English for v1.
6. **Petting: our own implementation in v1** (owner decision): an ArchiveXL scene/workspot that reuses the game's
   existing petting animations, no assets from other mods. This makes v1 depend on ArchiveXL (and possibly Codeware)
   and needs WolvenKit work. Highest-risk part of v1; keep it separable so the iguana features can ship first if
   petting stalls. Stays compatible with "Pet Your Cat".

## Implementation notes (v0.1.0)

Built 2026-12-12 against the 2.51 script bundle. Compiles with redscript-cli 1.0.5 (`compile`, also
`--runtime-compatible`, and `lint -L pedantic`: 0 warnings, 0 errors), both against Mod Settings 0.2.38
(`module.reds` + native class block from `packed.reds`) and without it. 38 Python unit tests (`tests/`) cover the
pure logic and check the texts, enums, slider range and fact names against the `.reds` sources. Nothing is tested in
the game. Cat petting (decision 6) is not part of this version; `Petting.reds` is a documented placeholder.

Files (`r6/scripts/ApartmentCompanions/`): `Settings.reds` (Mod Settings page), `System.reds` (`ApcoSystem`: state
snapshot, egg clock, hatching, restore, Heist hint, visits, message queue, player-ready and pause-menu hooks),
`Heist.reds` (loot container hooks, highlight), `Logic.reds` and `Texts.reds` (pure, mirrored by
`tests/apco_ref.py`), `Ui.reds` (on-screen message, status-row writer, log), `Petting.reds` (placeholder).

Verified offline for this version:

| What | Finding | Evidence |
| --- | --- | --- |
| Loot slot class | `gameLootSlotSingleItem` → `gameLootSlot` → `gameLootContainerBase`, so the script hooks on `gameLootContainerBase` (`OnGameAttached`, `OnInventoryFilledEvent`) see the egg slot. The slot's own `itemTDBID` is not script-visible; the egg is found through the container's inventory | WolvenKit 9.1.1 RTTI types (`WolvenKit.RED4.dll` reflection) |
| Egg record | `Items.q005_iguana_egg : Junk`, tag `Quest`, quality Epic. Containers with `Quest`-tagged items already get `m_hasQuestItems` and the quest outline in vanilla (`EvaluateLootQuality`) | REDmod `quest_items.tweak`; `gameLootContainerBase` |
| Cat food | `Items.LowQualityFood11` (appearance `LowQualityFood11_Cat_Food`), sold by many food vendors | REDmod `foodshops.tweak` |
| Stash | the vendor default `customerFilterTags` contains `Quest`, so quest items are filtered from vendor transfers (the stash's own record was not identified) | REDmod `vendors\schema.tweak` |
| Heist facts | `q005_active` appears in `q005_01_plan` and `q005_09_no_tell_motel`, `q005_done` in `q005_09_no_tell_motel` | raw strings in the extracted q005 `.questphase` files |
| Game time | `GameTime.GetSeconds(t)` is the total in seconds (`MakeGameTime(0, 0, n, 0)` gives `n * 60` in the N-cart timer; absolute times go to ink `AddTime`). `Hours`/`Minutes`/`Seconds` are clock fields | decompiled scripts |
| V's room | trigger `#mws_wat_02_tr_interior_v_room`: origin (-1381.8, 1270.8, 123.1), outline of 13 points rotated 175°, centroid **(-1383.3, 1270.9)**, max radius 5.8 m, height 2.9 m | sector `quest_5ddff41379e367b4.streamingsector` |
| Egg bowl | `#mws_wat_02_bowl`, `_bowl_flipped`, `_egg` and `#mws_wat_02_iguana` are in sector `quest_b705140105a75f58`, which WolvenKit.CLI 9.1.1 cannot convert (unknown node type) and whose node data is not readable raw. **Position unknown** | |
| APIs | `QuestsSystem.RegisterListener` callback `(value: Int32)`; `SimpleMessageType.Neutral`; `TransactionSystem.GetItemListByTag`; `Vector4.Distance2D`; `PauseMenuGameController.OnInitialize`; `ModConfigVarString`/`ModConfigVarBool.SetValue`, `ModSettings.GetCategories/GetVars/AcceptChanges`, `ModSettings.changesRequested` | decompiled scripts, Mod Settings 0.2.38 `packed.reds` |

Where the code deviates from the design above, and why:

1. **Hatch duration (3.1), decision 1.** One slider `hatchDays` 0..90 instead of `hatchUnit` + `hatchValue`. 0 means
   "instant", which still waits 5 game minutes so the vanilla placement scene can finish before the hatch fact is
   set. "Hatch now" skips that wait. Default 90 = vanilla.
2. **Egg clock facts.** `apco_egg_start` stores game minute + 1 (0 = not tracked). `apco_egg_exact` is 1 when the mod
   had seen the bowl empty before (`apco_seen_unplaced`), so the placement was observed. The poll plus a fact
   listener on `mws_wat_02_egg_placed` record the start. Further facts: `apco_hatched_by_mod`, `apco_egg_restored`,
   `apco_heist_hint_done`, `apco_egg_taken_hint_done`. The clock runs even while the iguana features are off, so
   switching them on later still knows the placement time.
3. **Status rows (3.2), decision 2.** (0.2.0: written by the gameplay tick only, see "Fixed in 0.2.0" below.)
   Originally rewritten on player ready, when the pause menu opens
   (`PauseMenuGameController.OnInitialize`) and after "Hatch now": `SetValue` on the `ModConfigVarString` rows plus
   `ModSettings.AcceptChanges()`, skipped while `changesRequested` is set. The same call switches "Hatch now" off.
   The settings-change listener ignores the changes the mod accepts itself.
4. **"At the incubator" (3.2).** The bowl position is unknown (see table), so the on-screen status is shown once per
   visit of V's room: enter within 6 m (2D) of the room centroid and within 2.5 m height, leave beyond 8.5 m. The
   design's bowl-distance re-show is dropped. The cat spot uses (-1397.0, 1252.8), enter 3.5 m, leave 6 m.
5. **Heist hint (3.4), decision 4.** Two Bool settings instead of the enum. The container is kept as a weak ref when
   it attaches or gets its items while `q005_active` = 1 and it holds the egg. Highlight: `MarkAsQuest(true)` +
   `ToggleLootHighlight` + HUD refresh (an `@addMethod`); switched off again only while the egg is still there. The
   "near" message fires once per save within 12 m (3D); "Egg taken" fires once when the egg moves to the player
   while the Heist runs.
6. **Inventory checks.** The egg is looked up in the player's `Quest`-tagged items by record (seed-independent);
   cat food through `GetItemQuantity(CreateQuery(...))`.
7. **Messages.** One on-screen slot (`UI_Notifications.WarningMessage`, type Neutral, 7 s), so messages are queued
   and shown about 6 s apart.
8. **Hooks.** `@wrapMethod` on `PlayerPuppet.OnMakePlayerVisibleAfterSpawn`, `PauseMenuGameController.OnInitialize`,
   `gameLootContainerBase.OnGameAttached` and `.OnInventoryFilledEvent`; one `@addMethod`. No `@replaceMethod`.
9. **Cat (3.5).** Hints only; whether V carries cat food is part of the text. Petting is a separate step.

Unverified, to check in the game: that setting `mws_wat_02_iguana_hatched` spawns the iguana live; that `SetValue` +
`AcceptChanges` refreshes the String rows (and is safe while the pause menu initialises); that the egg slot reports
its item through `GetItemList` from `OnGameAttached`/`OnInventoryFilledEvent`; that the delay system pauses in menus
(the poll assumes it); where `FTLog` output lands; the room and cat-spot radii.

In-game test plan: the nine scenarios in section 5, plus "Hatch now" with no egg placed (message, switch resets),
the status rows after hatching, and the Heist highlight switched off and on while near the egg.

## Cat petting: feasibility (2026-12-13)

Research for decision 6, done offline against the 2.51 game files (WolvenKit.CLI 9.1.1 `unbundle` + `convert
serialize`, the decompiled `final.redscripts`, the REDmod tweak sources). Nothing from "Pet Your Cat" was used.

### What vanilla has

| What | Finding | Evidence |
| --- | --- | --- |
| Cat entity | `Character.q003_cat : Quest_NPC_Base` (`q003.tweak`), class `NPCPuppet`, template `base\quest\main_quests\prologue\q003\characters\q003_nibbles.ent`; spawned by community `q003_nibbles.community` (entry "Nibbles", phases sleep_1..5, lie_0/1, scratch_1/2, eat_1/2/5, idle_1..5, `synced_iguana`, `q003_cat_spot_eat`, `q003_cat_flat_clean`). Phantom Liberty's q303 reuses the same `.ent` under its own record | tweak, community JSON |
| Components | meshes, `moveComponent`, `entAnimatedComponent`, `entAnimationControllerComponent`, `gameaudioSoundComponent`, `gameScanningComponent`, `gameTargetingComponent`, `AIHumanComponent`, a collider. **No `gameinteractionsComponent` and no workspot component**, so the cat offers no interaction layer and cannot act as a workspot "device" | entity JSON |
| Photo-mode Nibbles | `Character.Nibbles_Puppet_Photomode` → `base\quest\minor_quests\mq000\characters\nibbles.ent` (full NPC template with an interaction component; photo mode only) | tweak, entity JSON |
| Cat workspots | `base\workspots\animals\cat\cat__{lie__01, sit__01, sleep__01, sleep__02, scratching__01, sit_ground__clean_self__01, sit_ground_food__eat__01}.workspot`: one clip each, no reactions or extra entries, so `SendReactionSignal`/`SendJumpToAnimEnt` have nothing to switch to | workspot JSON |
| Cat clips | `base\animations\items\environment\animal\cybercat.anims`: `cat__sit__01`, `cat__lie__01`, `cat__sleeping__01/02`, `cat__scratching__01`, `cat_clearing_his_body`, `cat__jump_down__01`, `drinking` | anims JSON |
| Petting clips | `synced__pet_cat__forward__01__player` + `synced__pet_cat__01_man_player_1` in `base\animations\quest\main_quests\part1\q115\q115_02a_ripperdoc_death\synced\synced__q115_02a_ripperdoc_death__man_player_1.anims`; cat side `synced__pet_cat__forward__01___cat` + `synced__pet_cat__01_cat__sit__01` in `..._death__cat.anims`. Used only by scenes (`q003_08_stout.scene` "[Pick up]" / `catch_cat`, and q115) | anims + scene JSON |
| Sounds | anim sound events `amb_g_city_el_animals_01_cat_purr_01` and `amb_g_city_el_animals_01_cat_meow_01` (in `cybercat.anims` and the synced pet clips) | anims JSON |
| Vanilla petting | only inside scenes: the adoption pick-up (q003) and the iguana's "[Pet]" (`mws_wat_02.scene`, `synced__pet_iguana__forward__01_*`). After adoption vanilla has no "pet the cat" choice | scene JSON |
| Scene choices | dialog-style choices go through the `UIInteractions.DialogChoiceHubs` blackboard; world interactions through `UIInteractions.InteractionChoiceHub` + `VisualizersInfo`, drawn by `interactionWidgetGameController`, which only reads the blackboard. No vanilla script builds these structs; the native interaction system writes them | decompiled scripts |
| Buff precedent | `HousingStatusEffect.Rested/Refreshed/Energized` (`player_housing.tweak`): `StatusEffect` records with plain `uiData` strings; the buff bar shows `DisplayName()`/`Description()` with `SetText`, so plain English strings work | tweak, `BuffListItemLogicController` |

### Routes

| Route | What it needs | Verdict |
| --- | --- | --- |
| A. Native interaction layer on the cat | an ArchiveXL `.ent` patch that adds a `gameinteractionsComponent` with a layer and an `Interactions.*` record (TweakXL) to `q003_nibbles.ent`, then `InteractionChoiceEvent` handling in script | possible, but a hand-built binary component patch that can't be checked offline; it also changes the cat in Phantom Liberty's q303. Not now |
| B. Synced player + cat animation | either an ArchiveXL-injected quest phase + new `.scene` (scene graph, performer setup, the two synced clips), or a new `.workspot` + a helper entity with a workspot component for `WorkspotGameSystem.PlayInDevice` | possible only with new WolvenKit-authored assets (no script API plays a synced clip on the player). Scene graphs can't be authored or tested reliably from the CLI. **Not built**: needs the WolvenKit GUI and in-game iteration |
| C. Script prompt + reaction | redscript only: find Nibbles (`NPCPuppet.OnGameAttached`, record `Character.q003_cat`), show a "Pet" prompt through the `InteractionChoiceHub` blackboard when V looks at the cat up close and no other prompt or dialog is active, catch the interaction key (`Choice1`, context `InteractionActions` inside `UIExploration`), then purr sound on the cat + on-screen message + optional TweakXL buff | **feasible, built in v0.2.0** (below). No animation: V's hands don't move and the cat keeps its current workspot clip |

**Verdict:** a reaction-only petting (route C) is feasible in redscript (+ optional TweakXL for the buff). Real
petting animations need new assets (route B) and stay a later option. **[unverified until tested in game]:** that
the hand-written hub shows in the interaction widget, that `Choice1` reaches a player input listener while no native
interaction is active, and that the purr event plays on the cat's sound component.

What route B would need, for a later step: a WolvenKit project with (1) a quest phase injected through ArchiveXL
(`quest: phases:` under `base\quest\cyberpunk2077.quest`) that pauses on `nibbles_unlocked` and V near the cat, (2) a
small `.scene` with V and `#q003_nibbles` as performers, an interaction choice "[Pet]" and a section that plays the
synced pair `synced__pet_cat__forward__01__player` / `___cat` from the q115 anims files, (3) a way to release the
cat back to its community workspot afterwards. Risks: the scene takes the cat away from its community phase, can
clash with the vanilla iguana/cat scene (`synced_iguana`) and with "Pet Your Cat", and only an in-game loop can tune
the alignment.

## Implementation notes (v0.2.0)

Built 2026-12-13 (route C above). Compiles with **0 errors in this mod** on redscript-cli **0.5.32** (all repo mods +
ArchiveXL 1.29, Codeware 1.22, TweakXL 1.13, Mod Settings 0.2.38, BreachSolverNative: output saved) and **1.0.5**
(same set: only Codeware's 48 known baseline errors; this mod alone: 0 warnings, 0 errors; `lint -L pedantic`
clean). 46 Python unit tests pass. Nothing is tested in the game.

Files: `Petting.reds` (class `ApcoPetting`, the `NPCPuppet.OnGameAttached` wrap), additions in `Logic.reds`
(`PetCooldownLeft`, `FacingCos`, `PetPromptNext`, `PetLoopRange`, `PetCooldownMax`), `Texts.reds` (prompt and
message), `Settings.reds` (five rows in "Nibbles"), `System.reds` (owns `ApcoPetting`, keeps the cat reference,
forwards player-ready, tick and shutdown), `r6/tweaks/ApartmentCompanions/petting.yaml` (buff).

How it works:

1. **Finding Nibbles.** `@wrapMethod(NPCPuppet) OnGameAttached` compares the record with `Character.q003_cat` and
   hands the puppet to `ApcoSystem` (weak ref; this also happens before a player exists, and nothing else happens
   there). Fallback, every 2 s while adopted and still unknown: `TargetingSystem.GetLookAtObject`, if it is that
   record.
2. **Loop.** `ApcoSystem`'s 2 s tick starts a 0.2 s `DelaySystem` loop only while petting is on and the cat is adopted
   (`nibbles_unlocked`), attached and within 8 m (2D). The loop ends itself outside that; a generation counter drops
   stale callbacks. No `while` loops.
3. **Prompt.** Shown when `PetPromptNext` holds (2 m / cos 0.75 to appear, 2.6 m / cos 0.6 to stay, height difference
   at most 1.5 m), the cooldown has passed, `PlayerStateMachine.HighLevel` is at most 1 (free gameplay), V is not in
   combat, and there are no `DialogChoiceHubs` and no active native `InteractionChoiceHub`. It writes
   `InteractionChoiceHubData` (id 1095779121, title "Nibbles", one choice "Pet" with input action `Choice1`) and
   `VisualizersInfo` (that id active) to the `UIInteractions` blackboard. Hiding writes an inactive hub and
   `activeVisId = -1`, each only while the blackboard still holds our id. Each loop pass re-reads the blackboard, so
   a native prompt that replaced ours is noticed.
4. **Input.** `PlayerPuppet.RegisterInputListener` for `Choice1` and `Choice1_Release` (re-registered on every
   player-ready, removed at shutdown). It acts on `BUTTON_RELEASED`, and only while our hub is on the blackboard; the
   event is not consumed. A 3 s engine-time minimum between pets dedupes the two actions.
5. **Reactions.** `GameObject.PlaySoundEvent(cat, n"amb_g_city_el_animals_01_cat_purr_01")`; `ApcoShowMessage`
   (5 s, direct, not queued); `StatusEffectHelper.ApplyStatusEffect(player, t"ApartmentCompanions.NibblesPurr")`,
   only if `TweakDBInterface.GetStatusEffectRecord` finds it (TweakXL). The buff clones
   `HousingStatusEffect.Energized` (type Housing, package `IncreasedStaminaRegen` = +5%) with a 600 s `MaxDuration`
   and plain-text `uiData`.
6. **Safety (issue #20).** No Mod Settings writes in the petting code (a test checks it), nothing runs before a player
   exists, a re-entrancy flag guards the loop and the input callback, and the shutdown path makes no blackboard
   writes.

Not done, and why: no animation (route B); no visible cat reaction (its workspots have one clip and no reaction
entries); no own keybind (the prompt uses the game's interaction key; a Mod Settings keybind + Input Loader would be
the fallback if `Choice1` turns out not to reach the listener).

Fixed in 0.2.0 (issue #20 lesson): v0.1.0 rewrote the status rows with `ModSettings.AcceptChanges()` from
`PauseMenuGameController.OnInitialize`, a settings write inside a menu callback. The hook is gone; `RefreshStatusRows`
only marks the rows and `FlushStatusRows` writes them at the end of the 2-second gameplay tick, only when marked or
when the text changed (compare before write). The rows are therefore at most ~2 s old when the pause menu opens.

### In-game test checklist (v0.2.0)

1. Adopted Nibbles, H10 apartment: walk up to the cat and face it. A "Nibbles / Pet" prompt with the interaction key
   appears. Walk away or turn: it disappears.
2. Press the key: purr sound from the cat, message "You pet Nibbles. Nibbles purrs."; the prompt is gone for about
   75 s (cooldown 10), then returns.
3. Cooldown 0: the prompt returns after about 3 s. Cooldown 120: after about 15 min.
4. Buff on (TweakXL installed): "Purring Companion" in the buff list for 10 minutes, and the message mentions it.
   Without TweakXL (or without `petting.yaml`): no buff, debug log line "buff record missing".
5. Purr off / message off: that reaction is missing. Petting off: no prompt.
6. Next to the bed, stash or other interactive objects: only the native prompt shows, and the key does only the
   native action. The "Pet" prompt comes back when the other prompt is gone.
7. During the iguana's "[Pet]" choice, Johnny scenes or other dialog choices: no "Pet" prompt.
8. Cat not adopted (the stray at the door): no prompt.
9. Load another save while standing next to the cat, and load from the main menu: no stuck prompt, petting works.
10. With "Pet Your Cat" installed: our prompt stays hidden while its scene choices show.
11. Debug log on: "petting: near Nibbles, prompt check on/off" and "Nibbles petted" lines; no repeated lines while
    idle.

## Petting fix (v0.2.7, issue #144)

A user of 0.2.6 never saw the prompt. Checked offline against 2.51 (WolvenKit.CLI 9.1.1 extraction, decompiled
scripts); **not yet confirmed in the game**.

| Link in the chain | Finding |
|---|---|
| Cat entity | Community `q003_nibbles` has one entry, record `Character.q003_cat`, entity `q003_nibbles.ent` (class `NPCPuppet`): matches the hook. PL's `q303_paradise_cat` reuses the entity under another record (not V's flat) |
| Adoption | `nibbles_unlocked` in `q003_stout.questphase` (+ `mq000_quest_bugfixes`): matches |
| Attach | `NPCPuppet.OnGameAttached` is a script callback calling `super`; the wrap fires per stream-in. Fallbacks now also search around V (`TargetingSystem.GetTargetParts`, `TargetingSet.Complete`, 15 m) **[in-game result unverified]** |
| Widget | `interactions_root.inkwidget` (HUD entry of `prototype_hud.inkhud`, controller `gameuiInteractionsHubGameController`) spawns both `interaction.inkwidget` (`interactionWidgetGameController`, reads `InteractionChoiceHub` + `VisualizersInfo`) and `dialog.inkwidget`. The root is visible while the hub is `active`; the key shows only if `VisualizersInfo.activeVisId` equals the hub id **when it arrives** (delayed listeners) |
| Other-prompt guard | **Likely cause.** 0.2.6 blocked on `hub.active && hub.id != ours`. The game leaves the hub `active` with an empty list (`PlayerPuppet.RemoveInteractionChoices`), and its own tutorial-replay check counts that as "no hub shown". Now `OtherPromptActive` = active AND choices > 0 AND not ours; dialog hubs count only with choices |
| Write once | Other mods writing this blackboard re-write it every frame ("so it does not get interrupted"). While shown, the loop now runs every frame and re-writes hub and `VisualizersInfo` when either is not ours (`PromptIntact`); the debug log counts these rewrites |
| Reach | 3 m / 3.5 m (was 2 / 2.6), height 2 m (was 1.5), facing cos 0.5 / 0.35 (was 0.75 / 0.6) from the camera forward; aiming at the cat counts as facing up to 3.5 m (`PetPromptGate`). The cat's root stays at its workspot while the animation moves the body, so root-based angle and distance are off by up to about half a metre |
| Scene tier | First in-game test: V is in **scene tier 2** in the flat after adopting (unknown why). The game treats tier 2 as gameplay (crosshair for Default/1/2, weapons blocked only above 2), so only tiers above 2 block (`SceneBlocksPrompt`); 0.2.6 blocked everything above 1 |
| Aim | `GetLookAtObject` never returned the cat in the test. `LooksAtCat` also uses `GetObjectClosestToCrosshair` (`TSQ_ALL`, Complete, 3.5 m) and accepts the cat within 25 degrees yaw / 35 degrees pitch (`AimOnCat`) **[unverified in game]** |

Debug log (setting "Debug log"): one line when a step's state changes, at most one per second per step: off / not
adopted; attach (record, display name); cat not found (with up to six NPCs the search saw); in range; not in reach /
height / not facing / cooldown; blocked (scene tier, combat, dialog or other prompt with title and id); prompt written;
prompt replaced by the game; key events (`Choice1`, `Choice1_Release`, pressed/released, prompt shown).

What the owner checks in game (adopted Nibbles, debug log on): the prompt appears next to the cat after looking at the
TV or stash first; the key pets; the log shows "prompt written" and, if the game fights it, the rewrite count (a
flickering prompt would show up there); with a prompt but no reaction, whether "key Choice1 ..." lines appear.

### Round 3 (second in-game test)

- Prompt written once (1.89 m, cos 0.996, crosshair on Nibbles), then no further loop lines: the fast loop had
  stopped. It re-armed with `DelayCallbackNextFrame` from inside a delay callback (inferred: never ran). Now always
  `DelayCallback` (0.05 s shown / 0.2 s) plus a 3 s watchdog in `OnSlowTick`.
- The owner saw only the bed's "Sleep": the cat sleeps on the bed, the bed has V's focus and the game rewrote the
  one `InteractionChoiceHub` the widget draws. `PetPromptPlan` / `PetChoiceKey`: with a game hub on screen, "Pet
  Nibbles" is appended to a copy of it on the free key (Choice1, else Choice2); otherwise our own hub. Hiding
  removes only our choice. Input listens to Choice1/2 (+ `_Release`) and acts on the Pet choice's key.
- Debug wrap of `interactionWidgetGameController.OnUpdateInteraction` logs what the widget received and whether
  root and key are visible. **[unverified in game: appended choice drawn, Choice2 delivered]**
- Iguana hatched hint once per playthrough: quest fact `apco_hatched_hint_done` (`IguanaRoomHintDue`).

### Round 4 (third in-game test): a dialog choice like the iguana's

- Seen: a plain "[F] Pet" that vanished up close for the bed's "Sleep". Log: "blocked: dialog choice on screen
  (\"LocKey#46418\")" with Nibbles as the look-at target, and the interaction widget receiving our own hub. So the bed's
  "Sleep" is a **dialog choice hub** (`DialogChoiceHubs`), the round-3 merge into `InteractionChoiceHub` never
  applied, and our own hub was drawn by the device-style widget (hence the plain look).
- The iguana's Pet (vanilla `mws_wat_02.scene`): choice node, `displayNameOverride` `LocKey#39016` (caption tag),
  `attachToWorld`, mappin `SceneDialogObjectSettings`; option type properties 1 (`QuestImportant`), `iconTagIds`
  `ChoiceCaptionParts.GiveTakeIcon`. The egg's "place" choice uses the same type and icon.
- Rendering (`DialogHubLogicController.UpdateDialogHubData`, `DialogChoiceLogicController`): title in upper case,
  tag from caption parts or a "[Tag]" prefix, `QuestImportant` gives the "Quest" colour state (yellow), icon caption
  parts via `CaptionImageIconsLogicController.SetGenericIcon`; `inputActionName` other than None shows a dedicated
  button instead. The widget marks choice `SelectedIndex` of the hub whose id is `ActiveChoiceHubID`.
- Now: `PetHub` (title "Nibbles", choice "Pet", `QuestImportant`, GiveTake icon part) appended after the game's
  dialog hubs. Input: `ChoiceApply` (F, press) / `Choice1` (F, release) pet while Pet is selected;
  `ChoiceScrollUp/Down` (wheel, arrow keys, also W/S, ignored while walking) move between the game's prompt and Pet.
- Conflict: the game handles its own choice input natively (not via the blackboard), so with "Sleep" listed F
  would also start "Sleep". While Pet is selected next to a game prompt the mod calls
  `InteractionManager.SetBlockAllInteractions(true)` (what the quests' `ToggleBlockSceneInteractions` uses; skipped
  if `AreSceneInteractionsBlocked()` already) and shows the game's hubs from a copy; any end of the selection, the
  loop or the prompt releases it (after petting: 1 s and F released, at most 3 s). Quest fact `apco_pet_block`
  marks the pause for a save made meanwhile. **[unverified: whether the block keeps "Sleep" from taking F]**
- Another cat prompt (hub titled like the cat, "Fuss"/"Greet", or a non-iguana "Pet") switches ours off: Pet Your
  Cat is installed in one test setup and was treated as a black box (only its described choice names are used).
- Owner checks (debug log on): "NIBBLES" / yellow "Pet" / hand; near the bed both listed; wheel down selects Pet
  ("selected Pet", "prompts are paused"), F pets without sleeping; wheel up gives "Sleep" back; the
  "dialog widget got ... hubs" lines name each hub's owner.

## Hand marker and petting animation (v0.2.8, issue #147)

Owner request after #144: the hand marker over the cat, like the iguana's, and a real petting animation (decision 6:
own implementation that reuses the vanilla synced pet-cat clips, no assets from other mods). Researched offline on
2.51 (WolvenKit.CLI 9.1.1, decompiled scripts, REDmod tweak sources). "Pet Your Cat" was not opened.

### What draws the iguana's hand

- The iguana's "Pet" choice node in `mws_wat_02.scene` has `mode` `attachToWorld` (a world position next to the
  iguana) and `mappinParams` = `scnChoiceNodeNsMappinParams` { `locationType` Interaction, `mappinSettings`
  `MappinUISettings.SceneDialogObjectSettings` }. The scene system registers a **world mappin of class
  `gamemappinsInteractionMappin`** for the choice (native, not in scripts).
- `WorldMappinsContainerController.CreateMappinUIProfile` gives every `gamemappinsInteractionMappin` the widget
  `base\gameplay\gui\widgets\mappins\quest\default_mappin.inkwidget`, spawn profile `MappinUISpawnProfile.ShortRange`
  (50/100 m) and runtime profile `WorldMappinUIProfile.Interaction` (priority 4, tiers 1-3, no distance text).
- The widget's `QuestMappinController.UpdateIcon` draws `InteractionMappin.GetIconRecordID()` (the choice's icon,
  `ChoiceIcons.GiveTakeIcon` = `mappin_icons.inkatlas` part `GiveTake`, the hand); `ComputeRootState` gives a
  quest-important interaction mappin the state "Quest" (yellow), otherwise "InteractionDefault".
- `Mappins.InteractionMappinDefinition`: world only, not on the minimap or map, visibility range 7 m.
  `SceneDialogObjectSettings` fades the icon by distance and angle (`SceneDialogCloseDistanceLowOpacity` 1.9-3.1 m,
  `SceneDialogAngleOpacity`); the mod does not copy that fade.

### Hand marker (built, `Marker.reds`)

- A script cannot set the icon record of an interaction mappin, so the mod registers its own mappin:
  `MappinSystem.RegisterMappinWithObject` with `Mappins.InteractionMappinDefinition`, variant
  `DefaultInteractionVariant`, not through walls, on the cat's UI slot `UI_Interaction` (head bone, `q003_nibbles.ent`
  UI_Slots) plus 0.25 m, marked by an own `MappinScriptData` subclass (`ApcoPetMarkerData`).
- Three wraps draw only that mappin like the iguana's: `WorldMappinsContainerController.CreateMappinUIProfile` (same
  widget and profiles), `QuestMappinController.UpdateIcon` (the GiveTake icon, set once per widget, field added with
  `@addField`), `QuestMappinController.ComputeRootState` ("Quest" = yellow). Every other mappin passes through.
- Shown from the fast petting loop exactly while the Pet prompt can show (setting "Petting: hand marker", cooled
  down, no scene above tier 2, no combat, no petting animation pending, the scene answered the ping, no other cat
  prompt such as Pet Your Cat's on screen, and `ApcoPetScene.Fit` passes: see "Fifth in-game test and sixth build").
  Builds 1-5 showed it within 6 m (`ApcoLogic.PetMarkerWanted`, removed). Removed when the loop stops, on a new
  session, and moved when the cat entity changes.
- Compile-checked (game scc 2.50 + 2.51, redscript 0.5.32 + 1.0.5). **[unverified in game]:** which mappin class
  the system creates for a script registration with this definition, that the widget shows our icon and colour, the
  height over the head, and whether the hand should fade up close like the iguana's.

### Petting animation (route B): built, partly seen in the game; since the sixth build petting is the animation

How vanilla plays it (`q003_08_stout.scene`, pick-up `catch_cat`, sections 2318 and 2323; read from the unmodified
game archive only):

- Actors: Nibbles = `scnActorDef` with `acquisitionPlan` **community**, `communityParams.reference` `#q003_nibbles`,
  entry `Nibbles` (the flat's cat is taken from its community directly). V = player actor
  (`Character.Player_Puppet_Base`).
- Section 2323 (7.96 s): two `scnPlaySkAnimEvent` at 0 ms, 7000 ms: cat `synced__pet_cat__forward__01___cat`
  (performer 257, root motion `placementMode` Blend, mounted to its current spot) and V
  `synced__pet_cat__forward__01__player` (performer 769, `FPPControlActive`, `playerData.tierData`
  `gameSceneTier4Data` / `Tier4_FPPCinematic`, empty hands, root motion `TeleportToStart` with `originMarker` = the
  entity `#q003_nibbles` "Nibbles" and an origin offset, `genderSpecificParams` with FPP camera blend curves for
  both body genders, cooked `trajectoryLOD` samples). Then `scnChangeIdleAnimEvent` on the cat and a socket.
  Section 2318 (3.0 s) is the short variant with `synced__pet_cat__01_man_player_1` / `..._01_cat__sit__01`.
- The clips live in `base\animations\quest\main_quests\part1\q115\q115_02a_ripperdoc_death\synced\` (`..._man_player_1.anims`,
  `..._cat.anims`).

Built in 0.2.8 (script side, `PetScene.reds`; builds 1-5 behind the advanced setting "Petting: animation
(experimental)", off, with plain petting as the fallback; the sixth build removed both):

- Ping (sixth build): from the prompt loop, while V is near the adopted cat, the mod sets `apco_pet_scene_request` =
  2; the phase answers with `apco_pet_scene_ready` = 1 and resets the request without playing. Until it answers
  there is no Pet prompt; after 10 s without an answer one log line names the likely cause (ArchiveXL or the
  archive missing) and the mod pings again every 10 s. Not from the 2 s tick: the main menu has no quests.
- On Pet the mod sets `apco_pet_scene_version` and then `apco_pet_scene_request` = 1, and only then purrs, shows the
  message and gives the buff. It waits up to 1.5 s for `apco_pet_scene_started` > 0. No answer: the request is set
  back to 0, a debug line says so, and the scene counts as not ready (ping again). While a request is open or the
  scene runs, the prompt and the marker stay off. A request left in a save is cleared on load, and so is the ready
  fact. The mod never writes `apco_pet_scene_started`.
- A scene that keeps "started" above 0 for more than 20 s after the mod first saw it (`ApcoLogic.PetSceneBusy`; the
  scene lasts 6 s) no longer blocks the prompt; the mod logs it once and pings again.

Owner decision (2026-12-19, "variant 2"): build the scene with **own values only** and ship it. "Pet Your Cat" is
recommended as an optional companion for its full scene (README, Nexus page); its files are never opened.

Assets (built from source, `assets/make_scene.py` + `assets/build.ps1`; the `.archive` is build output listed in
`build-outputs.json`, not committed; deploy and release build it with WolvenKit.CLI):

```
archive/pc/mod/ApartmentCompanions.archive            (packed by WolvenKit.CLI)
  mod\apartment_companions\quest\apco_pet.questphase
  mod\apartment_companions\scenes\apco_pet_cat.scene
archive/pc/mod/ApartmentCompanions.archive.xl          (committed)
  quest:
    phases:
      - path: mod\apartment_companions\quest\apco_pet.questphase
        parent: base\quest\cyberpunk2077.quest
```

- **ArchiveXL** (source, `QuestPhase/Extension.cpp`): for each entry it adds a `questPhaseNodeDefinition` to the
  parent quest, connects the parent's start node to the phase's input socket `In1`, and force-starts that socket when a
  game is restored. So the phase starts with a `questInputNodeDefinition` named `In1`. Only the main quest is the
  parent: with the Phantom Liberty standalone quest as a second parent, two copies could wait on the same fact.
- **Quest phase:** In1 → pause until `apco_pet_scene_request` >= 1 → (sixth build) a `questConditionNodeDefinition`
  "request >= 2": True (a ping) → set `apco_pet_scene_ready` = 1 → request 0 → back to the pause; False → set
  `apco_pet_scene_stage` = 0 → set
  `apco_pet_scene_started` = 1 → the scene node (`apco_pet_cat.scene`, entry `apco_pet_in`; location: world marker
  `#q003_08_sm_stout`, the game's scene marker in V's flat, referenced by name) **and** a 15 s real-time pause. The
  scene's exit `apco_pet_out` and its `Default INT` / `Default RET` outputs go to a cut control node that cuts the
  timer; the timer goes to a cut control node that cuts the scene (a cut scene ends and gives its actors back) and
  adds 10 to the stage. Both then set request 0 → started 0 → back to the first pause. Cut control is the game's
  own pattern (a `questCutControlNodeDefinition` whose `CutSource` socket connects to the target's
  `CutDestination`; q003 uses it with a real-time delay to stop a scene).
- **Scene** (`scnSceneResource`, version 5, category otherOpenWorld): actor 0 = Nibbles (`community`, `#q003_nibbles`
  / `Nibbles`; after the scene the community takes the cat back), player actor 1 = V (`findInContext`, `Player`).
  Performer id = actor id × 256 + 1 (cat 1, V 257). Graph (sixth build): start (1) → quest node (4, stage = 1) →
  a binary tree of 47 fact conditions (ids from 100 in pre-order, `apco_pet_scene_version` >= n: True → the upper
  half, False → the lower half; at most 6 levels) → one of 48 sections (200-247, 5633 ms) → quest node (5, stage =
  2) → end (3, Terminating). The fifth build had a chain of 11 conditions on `apco_pet_scene_dir` == k for 12
  sections. A quest node inside a scene (`scnQuestNode`) lists its inputs in `isockMappings` (CutDestination,
  In), so links into it use input ordinal 1; section and end use 0; a condition's outputs are stamp (0, 0) True and
  (0, 1) False (as in the game's iguana scene). Each section has two `scnPlaySkAnimEvent`s at 0 ms, 5633 ms each
  (the whole clips): the cat's like the game's own animals (root motion off, mounted Global marker, blends 0.5 s)
  and V's like the game's q115 pet clip (root motion on, Blend from the cat entity, first-person camera setup; see
  "Fourth in-game test and fifth build" for the per-section origin and the camera parameters).
  - Anim sets by path: the q115 synced player set (priority 128), the q115 female body set (override, priority 100,
    has the same clip name for a female body) and the q115 synced cat set (override on the cat). The short "01" pair is used because it exists for both body genders.
  - Left out on purpose: cooked `trajectoryLOD` samples, camera events, the cat's idle change after the clip.
    Defaults of the engine types are used for every field not set (WolvenKit fills them on deserialize); builds 1 to
    4 also left the first-person camera fields at those defaults, which was one cause of "no arms" (see below).
- **Build:** `make_scene.py --build` writes WolvenKit JSON (handles `HandleId`/`HandleRefId`, graph sockets and
  connections), `WolvenKit.CLI convert deserialize` turns it into CR2W, `pack` builds the archive, `convert
  serialize` + `make_scene.py --check` compare the result with the generated JSON (handle numbers ignored). Tests check
  the facts against `PetScene.reds`, sockets, performers, the ArchiveXL file and that no camera, trajectory or
  gender-specific data is in the generated scene.

### First in-game test (2026-12-19, game 2.50) and second build

Owner's report with the first build: the request was answered at once (phase merged by ArchiveXL, "started" set),
"the cat magically moves back a few inches", then nothing: V did not move, no camera change, and "started" stayed at
1, so the prompt stayed away. The log ended before the 20 s limit, so it is open whether the scene hung or only
played nothing.

Structural comparison with the game's own scenes (`q003_08_stout.scene` short pet section and `mws_wat_02.scene`, read
locally from the unmodified archives; nothing copied): node and socket layout, input/output stamps, actor
definitions, section fields and the play-anim events match apart from these, all changed in the second build:

- V's origin offset (0.55 m / 180°, an own guess) where a synced pair needs none (the game's short section uses the
  cat entity with an identity offset);
- the cat's anim set was not an override set (the cat has its own animation setup; an override set is how scenes
  add clips to it), and the female body set had the same priority as the male one;
- V's entity marker was "mounted" (WolvenKit's default);
- event ids 1 and 2 instead of unique 64-bit ids; the section lacked its second (unused) output.

### Second in-game test (2026-12-19, game 2.50) and third build

The second build played: stage 1 -> 2 ("the petting section played to the end"), about 6 s. But V was put onto the
cat's root (debug log: distance 0.0 m right after the start), and with the cat in the corner between bed and window
the clip's pose put V "behind the cat, almost out of the building". In a synced pair V's root starts on the shared
origin and the cat's body is drawn in front of it, so an origin on the cat entity always moves V onto the cat.

Third build (owner/coordinator: never move V into geometry, move the small cat instead):

- The scene's origin for both actors is the cat entity with offset (0, -`CAT_DISTANCE`), `CAT_DISTANCE` = 0.5 m (own
  estimate of how far in front of V the clip draws the cat; to be tuned from the debug log's "clip check" line,
  which logs the cat's root and head and V relative to V's start, 2 s into the scene).
- Before the request, `PetScene.Place` checks: V 0.35-1.3 m from the cat (2D) and the cat within 0.25 m of V's height
  (`ApcoLogic.PetAnimFit`; on the bed or a ledge: no animation); no static geometry on a ray 0.3 m above the floor
  from V to 0.15 m beyond the cat's new spot; human navmesh at the new spot within 0.25 m of V's height. Then it
  teleports the cat to 0.5 m in front of V, turned to point away from V, so the origin 0.5 m behind the cat is V's
  own spot. Any failed check: petting without animation and a log line naming it. The script never moves V.
- The cat moves along the line V -> cat: by up to 0.8 m towards V (over floor V can see), or at most 0.15 m away
  (minimum distance 0.35 m).
- The scene waits 0.5 s (`scnQuestNode` with a real-time pause) after stage 1; the script places the cat again when
  it sees stage 1, because the cat's own AI may have moved it before the scene took it.
- After the scene (stage 2, or "started" back to 0) the cat's root is on V's spot (root motion placed it at the
  origin): the script teleports it back to its spot in front of V, facing V. The community takes over from there.

Remaining unknowns (only the game can tell): whether the cat can be taken while another scene holds it (the flat's
iguana scene `mws_wat_02.scene` also lists Nibbles as a community actor, "NibblesPuff"), and whether a scene that
starts without a choice node needs more set-up for V. The second build therefore also reports how far it got
(`apco_pet_scene_stage`), logs whether V and the cat are in a scene (`SceneSystemInterface.IsEntityInScene`) and V's
player state, and stops itself after 15 s, giving the cat back.

### Third in-game test (2026-12-19, game 2.50) and fourth build

The third build was worse: V was still teleported (behind the cat, "almost fell out of the building"), the cat ended
up on the rim of its laundry basket, and only the first pet animated. Debug log: the placement teleport of the cat
did not stick (its community workspot held it: at stage 1 the cat was back at 1.07 m), and the "clip check" put V
and the cat's root at 1.57 m in front of V's start, the origin 0.5 m behind the cat in the cat's frame. So the scene,
not the script, moves V: with root motion on and an origin marker, the play-anim event places the actor on that
origin. Afterwards the script teleported the cat to its planned spot 0.57 m towards V (out of the basket), and V,
now 2.4-3.2 m away, was out of range for the next pets.

How vanilla keeps actors in place (unbundled open-world scenes, read locally, nothing copied):

- `scnRootMotionAnimPlacementMode` has `Blend`, `TeleportToStart` and `PlayAtActorPosition`; in about 4,900 scenes
  `PlayAtActorPosition` occurs in 437, `TeleportToStart` in 83. A synced pair of two NPCs (`la_execution_01`) uses
  `PlayAtActorPosition` on both performers: the game pre-places them, the scene does not.
- V's first-person clips in vendor scenes use `TeleportToStart` with global markers (V is walked to a fixed spot),
  except an in-place payment clip with root motion off (`enabled` 0, no marker).
- `gameEntityReferenceType.SceneActorContextName` only names community paths; no verified way to use the player as
  a marker entity exists. A player-relative origin therefore comes from the placement mode, not from a marker.

Fourth build:

- V's event: root motion off, `PlayAtActorPosition`, global marker without a node, zero offset. V plays where V
  stands and keeps V's facing; the hand reaches about 0.5 m straight ahead.
- The cat's event unchanged: root motion on, origin 0.5 m behind the cat entity in its own frame, so the body is drawn
  where it sits (its root moves 0.5 m back while the clip plays).
- No teleport before the scene. Checks: 0.35-1.1 m, same floor (0.25 m), V facing the cat (cos 0.7). The raycast and
  navmesh checks are gone (nothing moves into geometry any more).
- The script stores the cat's position and rotation and V's start and rotation. After the scene (started back to 0,
  also after the 15 s cut) it teleports the cat to exactly its stored transform and V back if V ended more than
  0.2 m from the start; a second later it logs both distances and puts the cat back once more if it is more than
  0.2 m off. The "clip check" line logs V's displacement during the clip (limit 0.1 m, else WARNING).

If the fourth build still moves V (clip check above 0.1 m), the scene cannot be anchored to V with these clips. The
fallback (needs the owner's OK, not built): a few hand-picked spots in the flat with own position values where the
animation is allowed, plain petting everywhere else.

### Fourth in-game test (2026-12-19, game 2.50) and fifth build

Owner's report with the fourth build: V stayed put, but no arms were visible, the cat was pushed back about 0.5 m and
the script's restore teleport did not stick, and the animation played only once in about five tries. Debug log:
before the request "V in a scene: true, Nibbles in a scene: true" (another scene held the cat); the one played try
was at 1.01 m (stage 1 → 2); the clip check found V unmoved and the cat's root 0.5 m farther from V than its spot;
after the scene the cat was still 0.5 m off (WARNING), and the next tries were at 1.5-2.2 m, "too far".

Second, deeper pass (everything read locally from the unmodified game archives, nothing copied):

- **The game's synced pet setups** (`q003_08_stout` short section, `q115_02d_misty` section 2488 with the same "01"
  clip pair, `mws_wat_02` iguana): the animal's event has root motion **off**, placement Blend, a Global marker
  without a node, `isMounted` 1, zero offset: it plays exactly where it is. V's event has root motion **on**,
  placement Blend (q115: blend 0.5 s; iguana: 1 s), origin = the animal entity (iguana: a scene marker), zero
  offset, `FPPControlActive`, tier 4 FPP cinematic with empty hands, `useZSnapping`, `blendOverride`
  `CopyPitch_CopyYaw`, camera blends 1 s, parallax `Camera`, and `genderSpecificParams` for both body genders.
  q115 plays the whole 5633 ms clip; q003 cuts it at 3 s only because more clips follow.
- **The clips, decoded** (WolvenKit.CLI 10 nightly exports .anims to glTF correctly; 9.1.1 garbles the SIMD
  buffers; own reader, axes game = (x, −z, y)). Origin = the cat's root, the cat faces +Y: the cat's sit clip is
  centred on its root, no motion extraction. V's root starts **on the origin**; V's body is drawn beside it: eyes
  (camera joint) at (−0.63, −0.30, 1.57), on the cat's left, looking down at the cat (pitch −62°, yaw −54°). V bends
  over, the right hand strokes the cat's back at about (−0.04, −0.25, 0.35-0.41) from 1.5 to 3 s. From 3.83 s the
  root moves to (−0.61, −0.27) and turns −29°: at the clip's end V stands where V's eyes started (within 3 cm),
  looking ahead. The female body clip has the same geometry.
- **`genderSpecificParams`** (verified by matching our decode against the game's values): 20
  `transitionBlendInTrajectorySpaceAngles` = where the clip's camera looks during the camera blend-in (first
  second), 20 `transitionBlendInCameraSpace` weights 0 → 1, 21 `transitionEndInputAngles` = where it looks during
  the last second (ending at 0, 0, 0). All 600+ first-person cinematic player events of the game have them.

Root causes:

1. **No arms:** V's event had WolvenKit's defaults for the camera fields (`blendOverride` Centering, camera blends
   0.5 s, parallax `Trajectory`) and no `genderSpecificParams`, so the camera never followed the clip. With root
   motion off and `PlayAtActorPosition` the clip also drew V's body 0.7 m to the left of where the camera stayed.
2. **Cat pushed:** the cat's event had root motion on with an origin 0.5 m behind it, so the scene moved its root
   there. Script teleports cannot move an actor that a scene or workspot holds, so the restore failed.
3. **V moved in builds 2 and 3:** the clip keeps V's root on the shared origin (next to the cat) until 3.83 s. Cutting
   the clip at 3.7 s (builds 3 and 4) or ending up with V's spot in a wall (build 2, cat in the corner between bed
   and window, V's spot on its left) is what put V "behind the cat, almost out of the building".
4. **Range and repeat:** followed from the push (the cat drifted out of range) and the tight 0.35-1.1 m window.

Fifth build:

- The cat's event is the game's setup: root motion off, mounted Global marker, blends 0.5 s. The mod never moves
  the cat.
- V's event is the game's q115 setup: root motion on, Blend from the cat entity, the whole clip, blend-in 1 s (V
  glides onto the clip's start meanwhile), blend-out 0.5 s, FPP control, tier 4, `CopyPitch_CopyYaw`, camera
  blends 1 s, parallax `Camera`, and own `genderSpecificParams` for masks 1 and 2: three keyframes each, measured
  from the referenced clip's camera joints and rounded to whole degrees (blend-in (−62, −54, 0) → (−65, −65, −8) →
  (−71, −86, −24); end (−18, −18, 0) → (−1, −4, 1) → (0, 0, 0) as pitch, yaw, roll), interpolated linearly to the
  20 + 21 samples. They are approximations, not the game's curves.
- **Versions:** the clip pair fits only a V on the cat's left. So there are 12 sections, one per 30°. Section k turns
  V's origin by k × 30° (counter-clockwise from above, quaternion about Z) around the pet point P = (−0.04, −0.25)
  in the cat's frame: offset = P − R(k × 30°)·P. The hand stays on the cat's back, and V's spot moves around the cat
  at 0.59 m from P: spot = P + R(k × 30°)·(S − P), S = (−0.63, −0.30).
- **Script (`PetScene.Place`):** V's position from P in the cat's frame (`GetWorldForward` of the cat, right = (f.y,
  −f.x)) gives the version k = round((angle − 184.8°) / 30°) mod 12 (`ApcoLogic.PetAnimVariant`; at most 15° off).
  Conditions: 0.3-1.5 m from P, |height| ≤ 0.25 m, facing cos ≥ 0.5. Checks against static collision
  (`SpatialQueriesSystem`, group `Static`, as the game's `SpatialQueriesHelper` does): rays V → spot at 0.35 m and
  1.2 m above V's feet; a ray down at the spot finding floor within 0.3 m of V's feet; an `Overlap` box 0.3 × 0.3 m
  from 0.5 to 1.5 m above the feet. Navmesh at the spot is logged only. Any failure: plain petting plus a log line
  with the reason and the measurements. Then fact `apco_pet_scene_dir` = k and the request.
- **After the scene:** no cat teleports. V is put back where V stood only if V is more than 0.5 m from the spot and
  more than 0.2 m from the start (e.g. the 15 s timer cut the clip while V's root was still on the origin). The
  clip check (2 s in) logs V's root against the version's origin and the cat against its spot; a second after the
  scene both are logged again.

Unverified until the next in-game test: that the camera now follows the clip (arms visible); the glide with Blend
from up to about 0.9 m; the rotation sense of the origin offset (if it were mirrored, the clip check shows V's root
far from the version's origin, and V is put back afterwards); the condition chain inside the scene (the game's
iguana scene uses the same node type); that the own camera parameters look right; what happens while another scene
holds the cat.

### Fifth in-game test (2026-12-19, game 2.50) and sixth build

Owner's report: V's arms are visible, the animation plays and V stays put, but (a) the gloved hand strokes a bit
behind and above the cat, which lies curled in the laundry basket, and (b) a bit too far away the prompt shows but
nothing plays. Owner decision: show the prompt only where the animation can play, and remove petting without the
animation and its setting.

Causes (debug log of the test, the game's cat clips measured offline):

1. **Hand point:** builds 1-5 aimed the hand at P = (−0.04, −0.25) in the cat's frame, about where a *sitting* cat's
   back is. Spine joint `spine_03` of the cat clips, sampled from WolvenKit's glTF export of `cybercat.anims` with an
   own sampler (x right, y forward, z up from the root): sit (0, −0.20, 0.21), stand (0.01, −0.04, 0.22), lie (0.08,
   −0.05, 0.12), sleep (0.18, −0.04, 0.06). The sleeping cat lies on its right side, belly towards −x, so the top
   of its flank is at about (0.12, −0.04, 0.07). In the basket that put the hand about 0.3 m beside the cat.
2. **Height:** V's event had Z snapping on, so the clip was placed on the ground under V's spot: the basket rim, 0.24
   m above V's feet and the cat's floor. With the sit clip's hand height on top, the hand passed about 0.4 m above
   the sleeping cat.
3. **Prompt range:** the prompt reached 3 m, the animation 1.5 m; outside it petting fell back to no animation.

The 30-degree direction steps add no hand error: every version turns V's origin around the hand point, so only V's
spot moves (by at most 15 degrees on the 0.64 m circle).

Sixth build:

- **Poses and versions:** 4 poses j (sit, stand, lie, sleep) × 12 directions k = 48 sections, version v = 4k + j.
  The sit clip's back is B = (0, −0.20, 0.21) (V's hand meets it); the version's origin is
  O = H_j − R(30°·k)·B in x/y and H_j.z − 0.21 in z, with H_j the pose's hand point (= its `spine_03`, sleep: the
  flank top). V's start S = (−0.63, −0.30) of the clip gives the spot O + R(30°·k)·S, 0.64 m from the hand point.
- **Height:** V's event has `useZSnapping` off, so the clip plays at the origin's height, the cat's root height plus
  H_j.z − 0.21 (sleep: 0.14 m below the cat's root). The basket's floor is the room's floor, so V's root ends near
  the floor beside the basket instead of on its rim.
- **Pose from the game:** `IsActorInWorkspot(cat)` (WorkspotGameSystem). In a workspot the cat keeps its pose during
  the scene (fifth test: it stayed curled in the basket): the pose whose `spine_03` is nearest to the measured back,
  within 0.1 m, else no prompt. Not in a workspot: the scene's sit clip should play (unverified), so pose 0. The back is
  measured from the cat's UI slot `roleMappin` (on `spine_03_JNT`, `GetUISlotComponent().GetSlotTransform`); a
  missing slot means no prompt while the cat is in a workspot.
- **Direction:** the version whose spot lies in V's direction from the hand point; if its spot fails a check, the
  neighbours within 45 degrees.
- **Checks (`ApcoPetScene.Fit`, side-effect free, on every prompt-loop pass):** 0.3-1.5 m from the hand point (once
  shown +0.15 m), V's feet within 0.25 m of the origin's height, facing cos ≥ 0.5 (once shown 0.35) or aiming at the
  cat, then at the spot: rays at 0.35 and 1.2 m, floor within 0.2 m of the cat's root, an `Overlap` box from 0.5 to
  1.5 m above it. Spot results are cached for 0.25 s while V moves less than 5 cm and the cat less than 2 cm. The
  prompt and the marker show only while it passes; the debug trace names the failing check.
- **After the scene:** V put back where V stood (as before), else V's feet up to 0.4 m below the floor at the spot
  are lifted onto it. One teleport call site.
- **Debug log:** at the request the measured back, the pose, the hand's miss (sideways and in height; for a free cat
  until it sits up), the version; in the 2 s clip check V's root vs. the origin, V's height vs. the planned one
  (WARNING above 0.05 m: Z snapping off did not apply) and the cat's spine vs. the pose.

Unverified until the next in-game test: that `useZSnapping` off keeps V's root at the origin's height; that a cat in
a workspot keeps its pose and a free cat sits up; the `roleMappin` slot's offset from `spine_03`; the ping branch
of the phase in the game; the lift guard.

### Open questions (owner) and risks

1. **Seen in the game:** the phase is merged and answers; the scene plays (builds 2 to 5); the fifth build's
   first-person arms and V staying put. **Not yet seen:** the sixth build's hand on the cat in each pose, V's
   height, the ping. A cat high on the bed or furniture is excluded by the height and floor checks.
2. **Cat held by another scene:** the flat's own cat scenes, the iguana scene and Pet Your Cat's acquire the same
   community cat. If one holds it, our scene may wait; the phase's 15 s timer then cuts it (the cat goes back) and
   the 20 s script limit frees the prompt. Untested.
3. **Save/uninstall:** quest state is saved. Removing the archive with a request pending is untested; remove it
   only from a save made while no petting scene ran.
4. **Mappin fade:** the iguana's hand fades when V is very close; ours stays fully visible. Tune after the owner's
   test if wanted.
