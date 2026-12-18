<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# better-hacking: design

Status: feature set 1 (tagging) is implemented as v0.1.0 (compile-checked); the first game test crashed after some
Pings (issue #19), and v0.1.1 is hardened against it (see "Crash analysis (v0.1.1)"), not yet confirmed in the game. See
"Implementation notes (v0.1.0)" for where the code differs from this design. Feature set 2 (trace) is implemented as
v0.2.0 (compile-checked, unit-tested, not tested in the game; see "Implementation notes (v0.2.0)"). Feature set 3
(vending machines) is implemented as v0.3.0 (compile-checked, unit-tested, not tested in the game; see
"Implementation notes (v0.3.0, feature set 3)" at the end).
Research date: 2026-12. Scripts were checked against the
2.51 script bundle (`final.redscripts` decompiled with redscript-cli 1.0.5). TweakDB facts come from the REDmod tweak
sources that ship with the game. Their patch level is not stated, but they match the 2.51 scripts wherever both were
checked. **[unverified]** marks anything that has not been confirmed in the game or the dump.

Goal: replace "Ping Tags Enemies - CET" (Nexus 14256) with a redscript-only mod with its settings in Mod Settings:
(1) the Ping quickhack auto-tags what it reveals, with each type switchable; (2) a tag budget so tags are never
overloaded or left as ghosts; (3) **holding** the tag key un-tags every tagged object of the same type as the target.

## 1. Verified vanilla mechanics

### 1.1 Ping

- Quickhack `QuickHack.PingHack` (and `PingLvl2..4Hack`) applies `BaseStatusEffect.Ping` / `PingLevel2..4PlusPlus` to
  the target. Gameplay tags: `Ping`, `Stealth` (plus `Ping2`...). Its effector is `PingSquadEffector`.
- `PingSquadEffector.ActionOn` → `MarkSquad(true)`: it applies `BaseStatusEffect.PingMarkStatusEffect` (or
  `PingLvl2/Lvl4/Lvl4PlusPlusMarkStatusEffect`, tags `Ping`, `PingMark`, `Stealth`) to every **squadmate** except the
  target, with the player as instigator. A squad that is already marked (`NetworkSystem.IsSquadMarkedWithPing`) is
  skipped. While the effect runs, Ping on the same squad does not fire again. This explains the original's "short
  delay before ping can tag again".
- `ScriptedPuppet.OnStatusEffectApplied`: for a status effect tagged `Ping` it sends
  `SendForceRevealObjectEvent(this, true, n"PingQuickhack")`, **except for NPCs that can quickhack (netrunners)**,
  which get only an `ENEMY_NETRUNNER` forced highlight. `OnStatusEffectRemoved` reverts it.
- Devices: the `PingSquad` action → `ScriptedPuppetPS.OnPingSquad` → `DeviceLink.PingDevicesNetwork()` queues a
  `PingDevice` action on each access point → `Device.OnActionPing` → `PulseNetwork(true)` → NetworkSystem space ping.
  Network links (`SNetworkLinkData`, with `isPing`, `linkType`, `revealMaster/Slave`) then reach each device as a
  `RevealDeviceRequest`. `Device.OnRevealDeviceRequest` turns that into a `RevealObjectEvent` with reason `network`.
  A Ping on a device (`DeviceAction.PingDevice`, `ShouldForward()` true) runs the same chain.
  **[the middle steps are inferred: links are registered natively]**
- The network reveal of focus-mode scanning also uses the reason `network`, and `StartPingingNetwork` runs when a
  device is scanned. The reveal reason alone therefore cannot tell Ping from scanning.
- Limits in the active preset `Network.NetworkKnown_NoBreach`: `pingRange` 35 m, `maxFreePingLinks` 33,
  `networkRevealDuration` 1.6 s, and at most 10 active pings (`NetworkSystem.IsActivePingsLimitReached`, `> 10`).
  Past these limits some enemies or devices are never revealed. This is the original's "in crowded areas some are not
  revealed" **[inferred]**.
- `Intelligence_60_Ping` (a perk aura that pings within 10 m) inherits from `PingMarkStatusEffect`, so it also carries
  `Ping`. It is not the quickhack. Its extra tag `Int60_Ping` tells it apart.

### 1.2 Tagging

- `GameObject.TagObject(obj)` / `UntagObject(obj)` (static) queue `TagObjectRequest` / `UnTagObjectRequest` on the
  scriptable system `FocusModeTaggingSystem`. `TagObject` returns early unless `obj.CanBeTagged()` is true.
- `FocusModeTaggingSystem.TagObject` (private) does: `CanTag()` (player has `HasCybereye` and no `NoScanning`) →
  native `ScanningController.TagObject` → `RevealObjectEvent` (reason `tag`, the outline through walls) →
  `UI_Scanner.LastTaggedTarget` → `HUDManager` `TagStatusNotification` (`HUDActor.SetTagged` plus a HUD job for the
  actor) → `RegisterObjectToBlackboard`.
- `TaggedObjectsList.taggedObjectsList` is a blackboard `Variant` that holds `[wref<GameObject>]`. Each tag or untag
  copies the whole array out, cleans out null refs, inserts or removes one entry and writes it back (`SetVariant` signals
  the listeners), so the cost grows linearly with the number of tags. The listeners are player-controlled
  cameras and turrets in **tag-kill mode** (`SensorDevice.OnKillTaggedTarget` attacks the first live tagged object).
- `UntagObject` also queues an `UpdateNetworkVisualisationRequest` while in focus mode. `UntagAll` (`RequestUntagAll`)
  calls native `UntagAll` and then sends that request **once per object**.
- `IsTaggedinFocusMode()` = native `ScanningController.IsTagged`. Tags survive streaming: `GameObject.OnPostInitialize`
  re-tags an object the controller still knows. Whether tags of despawned entities are ever freed is
  **[unverified]**. They cannot be untagged by script, because the API takes a `GameObject`.
- Other vanilla tag sources: status effects tagged `AutoTag` (EMP, some weapon mods) tag on apply. When the last one
  ends, `UntagObject` runs, **even if the player or Ping tagged the NPC**. Cameras and turrets with
  `CanTagEnemies` tag what they see. Linked clues and loot tag too. Vanilla untags devices on `DeactivateDevice`,
  turrets on death, and loot when it is emptied. Dead NPCs stay tagged **[unverified in game]**.

### 1.3 Rendering and the real limit

- A tagged NPC or device shows a `gamemappinsStealthMappin` (`StealthMappinController.OnUpdate`:
  `EnableVisibilityThroughWalls(... || isTagged)`, tagged container visible) plus the outline through walls.
- **Stealth marker pool** (native, found by the author of the original mod, MIT repo "TagMarkerAtlasFix"): 32 slots,
  a 1024×1024 atlas, 256 px logical tiles in a 3840×2160 space. At 4K only 4×4 = **16 markers** fit. The 17th tag
  becomes a "ghost tag": the outline shows but the arrow does not, the marker stays in `WorldMappins_QueueHolder`, and
  untag/retag stops working. By the same arithmetic, all 32 fit at ≤1440p (6×6) **[derived]**. Their RED4ext fix
  enlarges the atlas but accepts only the 2.50 exe, so it does not load on 2.51. Since 0.3.1 the project's own
  BreachSolverNative plugin (0.2.5) does the same on 2.51 (see "Implementation notes (v0.3.1)").
- No vanilla script constant limits the number of tags. The limit is the marker atlas, and the cost per tag is the
  blackboard copy, a HUD job and one marker widget that is updated every frame.

### 1.4 Tag key input

- `FocusModeTaggingSystem.Register` → `RegisterInputListenerWithOwner(this, n"TagButton")`.
  `OnActionWithOwner` acts only when `Vision == 1` (focus mode) **and on `IsButtonJustPressed`**. Target lookup:
  `UI_Scanner.ScannedObject`, then `TargetingSystem.GetLookAtObject` (a non-revealed object found by the second lookup
  cannot be tagged, but it can be untagged). The key toggles at once on press.
- `TagButton` = `Tag_Button` (middle mouse, right stick on a pad). It has **no** `<hold>` entry in
  `inputContexts.xml`, so no `BUTTON_HOLD_COMPLETE` is sent for it. `ListenerAction` gives
  `IsButtonJustPressed/Released`, `GetType` (`gameinputActionType`). `DelaySystem.DelayCallback(cb, t,
  isAffectedByTimeDilation)` returns a `DelayID` that `CancelCallback` cancels. A script timer can therefore detect a
  hold of any length without Input Loader.

## 2. The original mod (Nexus 14256, CET Lua, by Shaydera, v1.4.0 2026-10-30)

How it works (source v1.2.0 read from a public script dump; v1.3/1.4 only from the changelog):
`ObserveAfter("ScanningComponent", "OnRevealStateChanged")` tags the owner on `ERevealState.STARTED` when the reason
is `PingQuickhack` **or `network`** and the type is enabled (NPC, access point, camera via `IsSensor()`, turret, or a
computer as an active backdoor). It untags cameras on `SensorDevice.TurnOffDevice`/`OnDeath` and access points after a
successful breach. A CET hotkey runs `RequestUntagAll()`. Settings are kept in a CET overlay or Native Settings UI
(`config.json`). It is a port of CactusPi3's redscript "Ping Tags Enemies" (9950, 2023, `@wrapMethod` on the same
callback, NPCs and access points only).

| Problem | Cause (from source or dump) | Our answer |
| --- | --- | --- |
| Cameras and computers tagged by hovering in the scanner | Reason `network` is also used for focus-mode network reveals | Tag devices only inside a Ping window opened by a player Ping (3.2) |
| Turret switch has no effect | `IsSensor()` is true for every `SensorDevice`, turrets included, and is tested before `IsTurret()` | Classify by class: `SecurityTurret` before `SurveillanceCamera` |
| Enemy netrunners not tagged | Netrunners get no `PingQuickhack` reveal (1.1) | Detect Ping through the status effect tag, not the reveal |
| Optics cyberware reveals were tagged (fixed in 1.3 with options) | Reveal events from any source | We never listen to reveal events for NPCs |
| Ghost tags and markers without arrows when many are tagged (4K) | Stealth marker atlas full (1.3) | Tag budget, default 16 (3.3) |
| Tags pile up: corpses, every pinged squad, forever | No cap, no expiry, death untag optional | Budget, oldest out, untag on death or defeat, optional lifetime, distance sweep |
| Delay before re-ping tags again | Squad stays marked while Ping is active (1.1) | Vanilla behaviour, unchanged. Re-pinging an already tagged NPC needs nothing |
| A tag disappears when an Oracle optics timer runs out (user report, cause **[unverified]**) | Probably an `AutoTag` status effect whose removal untags | Optional: re-tag our own auto-tags after an `AutoTag` removal (open question) |
| Needs CET, overlay settings, a CET keybind | Design choice | redscript, Mod Settings, the vanilla tag key |

**Permissions:** the Nexus API does not return the permissions block, and the mod page refused automated access. No
licence file is known for 14256 or 9950. We therefore copy **no code**. This design is an independent implementation
from the vanilla scripts. The owner should check the permissions tab by hand before any credit text is written. Prior
art worth noting: Clairvoyance (Nexus 13112, redscript) tags by type in Mod Settings and spreads tagging over frames
with an FPS target, which confirms that tagging in bulk has a cost.

## 3. Feature design

All hooks are `@wrapMethod` and call `wrappedMethod` first. Module `BetterHacking`. State lives in
`BetterHacking.TagSystem extends ScriptableSystem`: the auto-tag records (`EntityID`, `wref`, type, time), the pending
candidates, the Ping window end time and the sweep `DelayID`.

### 3.1 Entity type classification (`BTType`)

`NPCPuppet` → **Enemy** (drones and mechs included; skip `IsCrowd()`/`IsCharacterCivilian()`, dead, incapacitated).
`SecurityTurret` → **Turret**. `SurveillanceCamera` → **Camera**. `AccessPoint` → **AccessPoint**. Any other `Device`
→ **Device** (computers, sniper nests and so on). Anything else (loot, clues) → **Other**: never auto-tagged and never
bulk-untagged. For the long press, **AccessPoint and Device form one group, "devices"** (the owner's four groups).

### 3.2 Ping auto-tag (feature 1)

- NPCs: `@wrapMethod(ScriptedPuppet) OnStatusEffectApplied`. Act if `this` is an `NPCPuppet` and the status effect
  tags contain `Ping` but not `Int60_Ping` (unless that setting is on), the instigator is the local player, and
  `isNewApplication`. This covers the quickhack target and every `PingMark` squadmate, netrunners included. The same
  hook opens the **Ping window** (now + 3 s, an internal constant tuned in testing).
- Ping on a device: `@wrapMethod(Device) OnActionPing` when `evt.ShouldForward()` and the executor is the player →
  open the window and add the device itself.
- Devices: `@wrapMethod(Device) OnRevealDeviceRequest`. Act if `shouldReveal`, `linkData.isPing`,
  `linkType == NETWORK`, the window is open, the type is enabled, and the device is on and powered when
  "Skip inactive devices" is set.
- Candidates go to `TagSystem.Enqueue`. Nothing is tagged inside the event. **Batching:** a `DelayCallback` flushes
  the queue 0.25 s after the first candidate. The flush removes duplicates and objects that are already tagged, applies
  the distance cap, sorts by priority (Enemy, Turret, Camera, AccessPoint, Device), then by distance, and calls
  `GameObject.TagObject` until the budget is full. One flush per burst, not one decision per event.

### 3.3 Tag budget and performance (feature 2)

- **Budget** = the size of `taggedObjectsList`, a single blackboard read. Every tag counts, manual tags too. The
  default is 16, because 16 markers is the measured 4K limit. Players at ≤1440p can raise it to 32.
- When the budget is full: `ReplaceOldest` (default) untags our own oldest or farthest auto-tags to make room for the
  new Ping. `SkipNew` keeps the old ones. **Manual tags are never evicted, and the vanilla key is never blocked.**
- Distance cap for auto-tagging (default 50 m, 0 = off). Optional lifetime (default 0 = until death or untag).
- Cleanup: `@wrapMethod(NPCPuppet) OnIncapacitated` (death and defeat) → untag, if "Untag dead or defeated" is on (it
  applies to every NPC tag). `@wrapMethod(SensorDevice) TurnOffDevice` → untag the camera or turret.
  `@wrapMethod(Device) OnAccessPointMiniGameStatus` (success) → untag the access point. Vanilla already untags
  destroyed devices. A sweep timer (every 5 s, running only while we hold auto-tags) drops records whose
  object is gone or was untagged by hand, untags auto-tags beyond `2 × maxDistance` **before** they stream out, and
  expires the lifetime.
- Bulk untag goes through the vanilla `GameObject.UntagObject` for each object. The cost grows with the square of the
  count, but there are at most 32 objects, and the path keeps the HUD, network and blackboard in sync for other mods. A
  batched `@addMethod(FocusModeTaggingSystem)` is a fallback only if profiling ever demands it.

### 3.4 Long press: bulk untag by type (feature 3)

`@wrapMethod(FocusModeTaggingSystem) OnActionWithOwner`, plus `@addField` for the hold state (`DelayID`, target
`wref`, group):
1. When `TagButton` is just pressed in focus mode: resolve the target **before** `wrappedMethod`, with the same order as
   vanilla (scanner target, then the look-at objects). Store its group and start
   `DelayCallback(holdCb, holdThreshold, false)`, a real-time timer that time dilation does not slow.
   Then call `wrappedMethod`: **a short press keeps the vanilla tag/untag on press exactly.**
2. When `TagButton` is released, or focus mode or the target is lost: `CancelCallback`.
3. When the timer fires: read `taggedObjectsList`, untag every object of the target's group (the target too, which
   undoes the tag that the press may just have added), forget our records for them, and optionally play the vanilla
   untag sound or UI feedback **[to choose]**. With the scope `AllTypes`, `RequestUntagAll()` is used instead.
   The quirk: a hold on an untagged target briefly tags it before the bulk untag. A clean fix would need deferring
   vanilla until release, which delays every short press and needs `@replaceMethod`. That is rejected.

### 3.5 Mod Settings (`@runtimeProperty("ModSettings.mod", "Better Hacking")`, class `BetterHacking.Settings`)

| Category | Field | Type | Default | Meaning |
| --- | --- | --- | --- | --- |
| General | `enabled` | Bool | true | Master switch |
| General | `debugLog` | Bool | false | Verbose log |
| Ping | `tagEnemies` | Bool | true | NPCs revealed by Ping, squadmates included |
| Ping | `tagCameras` | Bool | true | Surveillance cameras |
| Ping | `tagTurrets` | Bool | true | Security turrets |
| Ping | `tagAccessPoints` | Bool | false | Access points |
| Ping | `tagOtherDevices` | Bool | false | Computers and other network devices |
| Ping | `skipCivilians` | Bool | true | Never tag crowd or civilian NPCs |
| Ping | `skipInactiveDevices` | Bool | true | Skip devices that are off or unpowered |
| Ping | `includePerkPing` | Bool | false | Also the Intelligence 60 ping aura |
| Limits | `tagBudget` | Int 4..32 | 16 | Most tags in total (4K safe at 16) |
| Limits | `budgetFromPool` | Bool | true | (0.3.1) With the native atlas fix active, the budget is the pool size (32) |
| Limits | `whenFull` | enum ReplaceOldest/SkipNew | ReplaceOldest | Budget policy for auto-tags |
| Limits | `maxDistance` | Float 0..100, step 5 | 50 | Auto-tag radius in m, 0 = no limit |
| Limits | `autoTagLifetime` | Float 0..300, step 10 | 0 | Seconds, 0 = keep |
| Limits | `untagDead` | Bool | true | Untag NPCs on death or defeat |
| Limits | `untagDisabledDevices` | Bool | true | Untag on camera or turret off, or a breached access point |
| Tag key | `holdUntag` | Bool | true | Long press un-tags the group |
| Tag key | `holdThreshold` | Float 0.3..2.0, step 0.1 | 0.6 | Hold time in seconds |
| Tag key | `holdScope` | enum SameType/AllTypes | SameType | Group, or everything |

The page reads settings live through a listener, so changes apply at once. Without Mod Settings the defaults apply.

### 3.6 Compatibility

The vanilla tag key is never blocked or delayed. All hooks wrap, so other wraps compose. **Do not run** together with
14256 or 9950: they would tag twice, ignore the budget and tag again what we evict. Clairvoyance tags everything by
type and would exceed the budget, so the two are incompatible by design. Turrets in tag-kill mode still attack the
first tagged object, so auto-tagging changes their pick slightly (vanilla mechanic). `AutoTag` status effects can still
untag our tags (1.2). The atlas fix for 2.51 (BreachSolverNative 0.2.5, issue #13) makes a budget of 32 safe up to 5K.

## 4. Feasibility

| Feature | Verdict |
| --- | --- |
| 1 Ping auto-tag by type | **Feasible, redscript only.** Better detection than the original. The device window timing needs tuning in game |
| 2 Performance, limits, bugs | **Feasible** for the budget, cleanup and batching. The atlas limit itself cannot be fixed by script (it needs RED4ext, out of scope). Freeing tags of despawned entities is **[unverified]** |
| 3 Hold to untag by type | **Feasible, redscript only** (timer plus wrap, no Input Loader). One cosmetic quirk on untagged targets |

## 5. Files, dependencies, tests, risks, questions

```
mods/better-hacking/
  DESIGN.md  README.md  CHANGELOG.md
  r6/scripts/BetterHacking/
    Settings.reds   Types.reds (BTType, classify)   TagSystem.reds (budget, queue, sweep)
    PingHooks.reds  CleanupHooks.reds   HoldUntag.reds   Log.reds
```

Dependencies: Cyberpunk 2077 2.51, redscript 1.0.5. Mod Settings 0.2.38 is optional (it needs RED4ext 1.31.1 and
ArchiveXL 1.28.13). No CET, Codeware, Input Loader or TweakXL.

Tests:
- Offline: `redscript-cli compile` and `lint` against the 2.51 bundle plus the Mod Settings stubs.
- In game, by the owner:
  - Ping a squad with a netrunner: all tagged.
  - Ping a camera: its network is tagged per switch.
  - Scanner hover with no Ping: nothing is tagged.
  - A turret is tagged only when the turret switch is on.
  - Three squads at 4K with a budget of 16: no ghost tags, oldest out.
  - A kill untags. Turning a camera off untags it.
  - Short press tags and untags as in vanilla. A hold of 0.6 s on an enemy clears all enemies but keeps cameras.
    A hold on an untagged camera clears the cameras.
  - Controller R3.
  - Save and load with tags. Streaming out and back in.

Risks:
- Ping window false positives from scanning during the window.
- Reveal timing past 3 s on large networks.
- Wraps on hot callbacks (`OnStatusEffectApplied` for every status effect): keep the early-out cheap (tag check first).
- `@wrapMethod` access to private `FocusModeTaggingSystem` members has to compile.
- The REDmod tweak sources may differ from 2.51.

Open questions for the owner:
1. What output resolution do you play at? It sets the default budget: 16 is 4K-safe, 32 fits ≤1440p.
2. Default types: enemies, cameras and turrets on; access points and other devices off. Is that right?
3. Should auto-tags expire (lifetime), or stay until death or untag?
4. Should "Untag dead or defeated" cover manual tags too (currently yes) or only auto-tags?
5. Hold groups: are access points and computers one "devices" group, or separate? Do you also want the `AllTypes` scope?
6. Should we re-tag our auto-tags that an `AutoTag` effect (EMP, Oracle optics?) removes?
7. Should optics-revealed enemies also be tagged (the original 1.3 option)? Not planned.

## Decisions (2026-12-12)

The mod is renamed from better-tagging to **better-hacking**, so more hacking features can join it later. Tagging is its
first feature set.

1. **Auto-tag by the pinged target's type:** pinging an enemy tags all enemies in range, but **not netrunners**.
   **Netrunners are their own type:** pinging one tags all netrunners. Pinging a camera tags all cameras, and the same
   for turrets and devices. Each type stays switchable.
2. **Auto-tag lifetime:** a slider from "until gone" to N minutes in 0.5-minute steps. **Default 2 minutes.** Manual
   tags never expire.
3. **On death/defeat:** a choice of remove all tags / remove only auto-tags / keep all. **Default: remove all.**
4. **Hold on the tag key** (a short press stays vanilla):
   - hold past threshold 1 (**default 1.0 s**): un-tag all of the target's type
   - hold past threshold 2 (**default 2.0 s**): un-tag everything

   Both thresholds are configurable from 0.5 to 5 s in 0.5 s steps, and threshold 2 must be above threshold 1. On-screen
   feedback shows which stage is reached.
5. **Optics auto-tag** (enemies revealed by optics cyberware): a toggle, **default off** (it uses the scarce tag slots). **Re-tag after EMP:** a toggle, **default off**.
6. Tag budget: default 16, from the native marker pool (≈16 at 4K and above, ≈32 at 1440p and below). The oldest
   auto-tags drop first; manual tags are never dropped. Raising the pool needs a RED4ext plugin (separate idea issue).

## Implementation notes (v0.1.0)

Where the code in `r6/scripts/BetterHacking/` deviates from sections 3 to 5, or fills in details. All checked against
the 2.51 script bundle with redscript-cli 1.0.5; nothing here is tested in the game yet.

- **Device Ping detection.** `ScriptableDeviceComponentPS.ActionPing()` never calls `SetShouldForward`, so the
  player's device Ping has `ShouldForward() == false`; the gate in 3.2 would never fire. The code instead accepts a
  `PingDevice` whose `GetExecutor()` is the player. NPC Pings send `PingDevice` to the access points without an
  executor, so they are ignored. The PS may hand the action to the backdoor access point (`GetAttachedSlaveForPing`),
  so `Device.OnActionPing` can run on the access point: the pinged device is resolved from the action's own
  `GetPersistentID()` (`PersistentID.ExtractEntityID`), falling back to `this`.
- **Type-based matching (decision 1).** The Ping window keeps a bit mask of the pinged targets' groups (enemies,
  netrunners, cameras, turrets, devices = access points + other devices). A candidate is tagged only if its group is in
  the mask and its type switch is on. A device Ping also forwards a Ping to the squad near it (`QuickHack.FreePingHack`);
  inside a window opened by a device Ping, NPC Ping targets are candidates only, not new sources, so pinging a camera
  does not tag the guards. A further Ping in an open window adds its group and extends the window.
- **Window timing.** PingMark candidates are queued without a window check (the effect proves the Ping) but the flush
  requires the window, so the order of the target's and the squadmates' events does not matter. Device reveals are
  dropped outside the window. Constants: window 3 s, flush 0.25 s after the first candidate, sweep every 5 s, all in
  `TagSystem.reds`. The window uses sim time, the timers real time.
- **Settings vs. the 3.5 table.** Removed: `skipCivilians` (vanilla `ScriptedPuppet.CanBeTagged` already refuses
  crowd, civilians and friendlies), `includePerkPing` (the perk aura has no target type; it is always ignored),
  `whenFull` (decision 6: always oldest first), `untagDisabledDevices` (folded into "On death or defeat"),
  `holdThreshold`/`holdScope` (replaced by the two stages). Added: `tagNetrunners`, `opticsAutoTag`, `retagAfterEmp`,
  `onDeath` (enum), `holdStage1`/`holdStage2`, `holdFeedback`. The lifetime is in minutes (0 to 10, step 0.5,
  default 2). If stage 2 is not above stage 1, stage 1 + 0.5 s is used.
- **Budget.** Counts the non-null entries of `taggedObjectsList`. Eviction (`BHEvictCount`) removes nothing unless that
  makes room for at least one new tag, so manual tags filling the budget, or a lowered budget, never cost auto-tags in
  vain. Records refreshed by the same flush are not evicted. A new Ping on an auto-tagged object restarts its
  lifetime. Priority when not everything fits: netrunners, enemies, turrets, cameras, access points, devices, then
  distance.
- **Hold.** Each stage acts when its threshold passes while the key is still held (stage 1 untags the group, stage 2
  calls `RequestUntagAll`), rather than on release; release, leaving focus mode or the master switch cancel. Feedback
  is a `SimpleScreenMessage` on `UI_Notifications.OnscreenMessage`. A target of type "other" (loot, clues) or a press
  without a target skips stage 1. The wrap calls the private `GetScannerTargetID`, `IsPlayerInFocusMode` and
  `IsTagged` of `FocusModeTaggingSystem`; this compiles with redscript 1.0.5.
- **Optics (decision 5).** Two sources: `HighlightEffector.RevealObject` when the effector is a
  `KiroshiHighlightEffector` (continuous Kiroshi highlights), and `PlayerPuppet.SendOnBeingNoticed` when the player has
  `HasAutomaticTagging` (an optics fragment). Only enemies and netrunners, only into free budget slots (optics never
  evicts, which would cycle tags every flush); after the budget turned optics away, optics offers pause for 5 s.
- **Re-tag after EMP (decision 5).** `ScriptedPuppet.m_currentTagsStack` is private, so `NPCPuppet` gets its own
  mirror (`bhAutoTagStack`) and remembers whether the NPC was tagged before the first `AutoTag` effect. When the last
  one ends, the tag is put back 0.3 s later (after the vanilla untag) if it was tagged before (manual or auto) or is
  one of our records, the NPC is not down, and the budget has room.
- **Death and defeat (decision 3).** `NPCPuppet.OnIncapacitated` (called from `OnDied` and `HandleDefeated`),
  `SensorDevice.TurnOffDevice` (cameras and turrets) and a successful `Device.OnAccessPointMiniGameStatus` on an access
  point apply the policy. The master switch off disables it.
- **Not persisted.** The auto-tag records live in the `BetterHacking.TagSystem` scriptable system and are not saved.
  After loading, existing tags count as manual. Records whose object is gone are dropped by the sweep.
- **Extra hooks** beyond 3.x: `NPCPuppet.OnStatusEffectRemoved` (EMP), `HighlightEffector.RevealObject` and the static
  `PlayerPuppet.SendOnBeingNoticed` (optics). All hooks are `@wrapMethod` that call the original; the only other
  annotations are two `@addField` on `NPCPuppet`.

In-game test list (owner), in addition to section 5:

- Ping an enemy in a squad with a netrunner: the enemies are tagged, the netrunner is not. Ping the netrunner: only
  netrunners. Ping a camera: its cameras, not the guards.
- Budget 16 with several squads: oldest auto-tags go first, manual tags stay; no ghost tags at 4K.
- Lifetime 0.5 min: auto-tags vanish after about 30 s (sweep granularity 5 s); manual tags stay.
- Hold 1 s on an enemy: all enemies untagged, cameras stay, message shown. Hold 2 s: everything. Short press: vanilla.
  Release before 1 s: nothing. Controller R3.
- Optics on with Kiroshi highlights: enemies tagged up to the budget, no flicker when full.
- EMP an enemy tagged by hand, with "Re-tag after EMP" on: the tag comes back when the EMP ends.
- Where `FTLog` output lands (debug log).

## Crash analysis (v0.1.1, issue #19)

**Report.** Game 2.51, redscript 0.5.32, Codeware 1.22.0 beta, RED4ext CI build. After Ping, intermittently (about
every second or third Ping; once on a satellite dish, then on normal Pings) the game crashed; with the master switch
off it did not. Two dumps, identical: `EXCEPTION_ACCESS_VIOLATION`, read of address 0x0 at `Cyberpunk2077.exe+0x288E36`.
No mod log existed for these runs.

**The faulting code** (disassembled from the 2.51 exe; `.pdata` gives the function bounds). The instruction is in a
tiny function at RVA `0x288DE0` with about 71,000 direct call sites: the release of a strong handle. It decrements the
strong count in the handle's ref-count block (`[handle+8]`); when that reaches zero it decrements the weak count and
then loads the object pointer from `[handle+0]` to call a virtual method on it. The crash is that object pointer being
null while the ref-count block is still alive, i.e. a handle in a broken or already freed state (an object lifetime
problem), released somewhere in the engine. The function is generic, so the dump alone cannot name the caller; the
script-side trace has to find it. Nothing in the mod's own scripts holds strong references across frames, so the
suspicion is on what the mod makes the engine do with objects that are in transition.

**Vanilla preconditions** (2.51 dump), compared with what v0.1.0 did:

| Call | Vanilla | v0.1.0 |
| --- | --- | --- |
| `GameObject.TagObject` | The tag key only tags the scanner target or a look-at object (the second look-at only if `IsObjectRevealed()`); `GameObject.OnPostInitialize` re-tags only if `ShouldRegisterToHUD()`; cameras tag only `IsActive()` aggressive targets they see. The request holds a `wref`, `FocusModeTaggingSystem.TagObject` checks only `CanTag()` and `CanBeTagged()`, then calls native `ScanningController.TagObject` | Tagged objects collected during a Ping burst 0.25 s later, through walls, up to 50 m, including squadmates and network devices the player never scanned, with only `CanBeTagged` and a dead check |
| `GameObject.UntagObject` | Untags `this` in its own callbacks (death of turrets, device deactivation, teleport, emptied loot). `FocusModeTaggingSystem.UntagObject` has **no** null or state check: native `ScanningController.UntagObject`, then `QueueEvent` on the target | Untagged objects from timers: budget eviction (from the 2nd or 3rd Ping on, when the budget of 16 fills), lifetime, distance (up to 100 m, i.e. near the streaming edge), death, without checking that the object is still attached |
| Device Ping | `ScriptableDeviceComponentPS.OnActionPing` hands the action to the backdoor access point's attached slave, or to an attached slave **when the pinged device's PS is not attached to the game** | Took the entity of the action's persistent ID by `FindEntityByID` and used it as a Ping source and candidate without checking that it is attached; network reveals queued any device, also ones without a scanning component or gameplay role (`Device.ShouldRegisterToHUD` false), which the tag key can never reach |
| Callbacks | `NPCPuppet.OnStatusEffectApplied` runs while the status effect system applies Ping and PingMark to a whole squad; vanilla only queues requests and events there (AutoTag: `GameObject.TagObject` is a queued request). Some effects (bleeding, burning, EMP, poison; not Ping) are processed 0.1 to 0.4 s later through `DelayedStatusEffectApplicationEvent` | Classified objects (stat query), read the tag state (`ScanningController.IsTagged`) and, since the logging change, built log text with `GetClassName` inside these callbacks even with the log off |
| `DelaySystem.CancelCallback` | Cancels pending callbacks by their stored ID | The hold timer cancelled its own ID while that callback was running (focus mode left during a hold) |

**Ranked culprits** (none proven; the next debug log decides):

1. **Timed tag and untag requests on objects in transition** (flush, budget eviction, sweep, death). They are the
   main thing vanilla never does: act on objects the player is not looking at, long after the event, near the
   streaming edge. The crash rhythm (every second or third Ping) matches the point where the budget fills and the
   flush starts untagging old auto-tags in the same frame as it tags new ones.
2. **Device Ping resolution and network reveals** (the satellite dish case): an entity looked up by a persistent ID
   whose PS the game itself treats as "not attached", and devices that are not HUD tag targets.
3. **Game calls inside vanilla callbacks** (Ping status effects on every squadmate, device Ping, network reveal,
   death). Vanilla makes comparable calls there, so this is the least likely of the three, but it is free to avoid.
4. **Hold timer self-cancel.** Not tied to Ping; fixed anyway.

**Hardening in v0.1.1** (behaviour otherwise unchanged):

- Hooks only record entity IDs (`TagSystem.Offer`, kinds in `BHIntakeKind`) and schedule
  `DelayCallbackNextFrame`; the intake runs next frame, outside the vanilla callback.
- `Resolve(id)`: `FindEntityByID` and `IsAttached()` right before each use. Records, candidates and the re-tag timer
  store IDs; a record's object is only cached for one flush.
- Before each tag (`TagChecked`): attached, `BHIsHudTagTarget` (scanning and vision component plus
  `ShouldRegisterToHUD`, the vanilla re-tag precondition), not dead/defeated/incapacitated (puppets), device PS present
  and `IsAttachedToGame()` (devices), `CanBeTagged()`, not tagged yet. Before each untag (`UntagChecked`): attached and
  tagged. Detached objects are never untagged; their records are dropped (`BHSweepDecision`).
- Device Ping: the persistent-ID entity only if it is an attached device with an attached PS, else the receiving
  device, else nothing (`BHPickPingTarget`).
- The flush untags (budget) in its own frame and requests the new tags next frame, re-checking each object.
- The hold timer cancels only a callback that has not fired.
- With the debug log off the hooks build no text and make no extra calls; the AutoTag mirror reads the tag state only
  when "Re-tag after EMP" is on.
- Debug log: a line before every game call (`  > why: call object`), so the last line before a crash names it.
- **Safe mode** (setting, default off): only NPC Ping intake (`BHKindAllowed`) and death cleanup; no device Ping, network
  reveal, optics or re-tag; no budget eviction (`BHEvictCountMode`), no lifetime or distance untag. For bisecting in
  the game: if the crash goes away with safe mode, culprit 2 or the background untags (part of 1) are left; if not, NPC
  tagging itself.

Not done: the exact engine caller of the broken handle is unknown without a stack with symbols or the new debug log.

## Ping path audit (v0.2.1, issue #19)

**Report (2026-12-13, 0.2.0).** The game crashed again after Pings, now at other places: a null **write** in a tiny
fill helper (`exe+0x3AC8FF8`, `mov [rax],rdx`) and, in the next session (without any native plugin loaded), a DEP
violation with RIP = 0x3 (a call through a garbage function or vtable pointer). Together with the 0.1.0 null read in
the strong-handle release (`exe+0x288E36`), three different sites point to an object used after the engine freed it,
not to one bad call. Same sessions: short hitches (holding W stopped moving until pressed again; shadows vanished
for a moment). Settings: safe mode off, debug log on, budget 16, 50 m, lifetime 2 min, all four NPC/camera/turret
types on, trace options on.

**What one Ping did in 0.2.0** (2.51 scripts; numbers for a squad of 8 next to a network of 10 devices):

| Step | Vanilla fan-out | 0.2.0 work |
| --- | --- | --- |
| Ping on an NPC | `Ping` on the target; `PingSquadEffector.MarkSquad` applies `PingMark` to every squadmate in one loop (synchronous `ApplyStatusEffect`, the player as instigator); `ScriptedPuppetPS.OnPingSquad` → `PingDevicesNetwork` → a `PingDevice` for every access point → `PulseNetwork` → `RevealDeviceRequest` (`isPing`) for every device of the network; a device Ping also forwards `QuickHack.FreePingHack` to the squads near each access point | Each `OnStatusEffectApplied` wrap: a debug line before vanilla (`BHTrace`) and an intake entry; each device reveal: a debug line and an intake entry. No repeat filter, no cap |
| Next frame (intake) | | Every entry in one frame: `FindEntityByID` + `IsAttached`, classify (stat query), queue; with the debug log 2 to 4 lines per entry |
| 0.25 s later (flush) | | Every candidate in one frame: lookup, classify, HUD/vision/dead/device-PS checks, `CanBeTagged`, distance, `IsTagged`, about 10 game calls and (debug) 8 to 12 log lines each; one blackboard copy of the tag list; budget eviction resolved every record and **untagged** the oldest auto-tags in the same frame |
| Next frame (tag batch) | | Up to the whole budget (16) `GameObject.TagObject` requests in one frame |
| Later | `FocusModeTaggingSystem` handles each queued request: native `ScanningController.TagObject`, `RevealObjectEvent`, `UI_Scanner.LastTaggedTarget` (a variant holding the object), HUD `TagStatusNotification`, blackboard list copy + listeners | |

With the debug log on, one Ping wrote several hundred log lines in two frames, each a synchronous file append (Red
File System) or, in the 0.2.0 sessions, a call into the breach-solver plugin's native that was found never to be
entered. That alone explains hitches of that size.

**Lifetime findings.**

- `GameObject.TagObject/UntagObject` (static) do not tag: they queue a `TagObjectRequest`/`UnTagObjectRequest` whose
  `object` is a **`wref`**, handled later by `FocusModeTaggingSystem`. The mod's checks (attached, not dead, device PS
  attached) were therefore not the state at the time of the native call. Vanilla `UntagObject(target)` has no null or
  state check (`ScanningController.UntagObject`, `QueueEvent`, HUD, blackboard). Only the tag key (`OnActionWithOwner`)
  calls the private `TagObject`/`UntagObject` synchronously, right after its own lookup. Vanilla queues requests only
  for the object itself in its own callbacks (AutoTag, `OnTagObjectEvent`, turret death).
- No field of the mod kept an engine object: records, candidates, intake and timers stored `EntityID`s (0.1.1),
  callbacks a `wref` to the system, `@addField`s only numbers. `BHRecord.obj` (a `wref` cache) is removed in 0.2.1.
  The audit test (`tests/test_loop_audit.py`) now fails on any field typed with an entity, puppet, device, component,
  widget, mappin, status effect, event or action.
- The settings object is registered with Mod Settings (native listener). After `OnDetach` (session end) a late
  `GetSettings()` (the trace system's own detach logs through it) used to register a new one on the dying system.
- The tag list variant is read with the same type vanilla writes (`[wref<GameObject>]`), and every wrapped method
  signature matches the 2.51 declaration (`ref`/`wref` kinds included).
- The mod creates no widgets, mappins or markers; the tag markers come from the vanilla tag steps. Their pool is the
  native Stealth marker pool (16 usable at 4K); the budget caps the total tag count.

**Changes in 0.2.1.**

- **Immediate, checked tag requests.** `@addMethod(FocusModeTaggingSystem) BHTagNow/BHUntagNow` run the private
  vanilla `TagObject`/`UntagObject` (same steps as the tag key: native tag, reveal event, UI, HUD, blackboard) in the
  same call as the checks, and check `IsAttached()` once more. `GameObject.TagObject/UntagObject` are no longer used.
  The blackboard list is up to date right after each tag, so the budget re-check sees it.
- **One pump.** Hooks only call `Offer(kind, id)`; everything else runs in `TagSystem.Pump`, a
  `DelayCallbackNextFrame` chain that does one phase per frame: up to 8 intake entries, or up to 6 candidate checks,
  or the decision (no object lookups: a blackboard read and list work), or up to 2 tag or untag requests of the same
  kind. After untags, one empty frame before tags. The chain stops when idle, when tagging is switched off or no
  player exists, or after 600 frames in a row (safety stop). `m_inPump` guards re-entry.
- **Repeat filter.** The same kind of event for the same ID within 2 s (sim time; a restarted clock never matches)
  is dropped in `Offer`, before anything is queued. A Ping reaches a squadmate through `PingMark` and through
  device-forwarded `FreePingHack`; network reveals pulse. 64 entries, oldest dropped.
- **Caps.** Intake 48, candidates per burst 24 (per-Ping cap), requests 64 (a newer request for the same ID replaces
  the older one, so an untag cancels a queued tag), records 48, hold stage 1 looks at 64 tagged objects at most.
- **Budget.** Decided once per burst with the queued tags counted as placed; read again before every frame of tags,
  and tagging stops (the remaining tag requests are dropped) at the budget, also when tags were added in between.
  `BHClampBudget` keeps it in 4..32 whatever Mod Settings stored.
- **Replace oldest auto-tags** (new setting, default **off**): budget eviction was the riskiest part (it untagged
  objects the player was not looking at, in the middle of a burst) and matched the crash rhythm (from the 2nd or 3rd
  Ping on, when 16 tags are reached). Off: new tags only into free slots; old auto-tags leave by lifetime, distance,
  death or the tag key. Evictions no longer look objects up in the decision; the untag request does.
- **Dead and despawning.** `BHIsDown` also refuses NPCs that are about to die or be defeated
  (`NPCPuppet.IsAboutToDieOrDefeated`). Every request looks the object up by ID and checks it right before the call.
- Death, defeat, sweep, re-tag after EMP and hold stage 1 queue requests through the same path; hold stage 2 drops all
  queued work before `RequestUntagAll`. The sweep does nothing without a player.
- **Logging.** No per-object or per-call lines. Per Ping: `ping source ...`, the decision line, and
  `ping: requests done: events E (+R repeated, C over the caps), tagged, untagged, skipped, stopped at budget, frames,
  auto-tags`. The hooks write nothing.

**Safe mode, exactly.** `BHKindAllowed` admits only `NpcPing`, `PingMark` and `Down` intake, so device Pings,
network reveals and optics are ignored at the hook boundary. `WantsAutoTagState` is false, so the AutoTag mirror asks
no tag state and re-tag after EMP is off. `BHEvictCountFull` returns 0 (no replacement), `BHSweepDecision` never
untags (records of expired or far tags are only forgotten). The trace system's `SuspicionOn` is false (no tick, no
bump skip, no down checks). Not affected: hold to untag (both stages), death/defeat/device-off untags, the trace time
multiplier, the per-frame limits and caps.

**Still unknown.** The engine caller of the three crash sites is not identified (no symbols, and the script log of
those sessions went into a native that was never entered). The hitch symptom "W stops while held" is **[unverified]**
as a hitch effect. If 0.2.1 still crashes with safe mode off, the next step is safe mode on; if it still crashes in
safe mode, NPC tagging itself (the vanilla tag steps on pinged squadmates) remains.

**In-game test checklist (owner, 0.2.1; Debug log on, Red File System installed):**

1. Ping a lone enemy: it and nothing else of another type is tagged; the log shows one `ping source`, one decision
   and one `requests done` line.
2. Ping an enemy in a squad of 5 or more: the squad is tagged within a fraction of a second (2 per frame); no hitch,
   no lost W, no shadow flicker.
3. **Ping a large group repeatedly:** a crowded area (two or three squads, cameras), Ping a different enemy every few
   seconds, 10 times or more, also while moving with W held. No crash, no hitch; the tag count never exceeds 16;
   `requests done` shows `repeated` > 0 and `stopped at budget` when full.
4. Same as 3 with **Replace oldest auto-tags** on: old auto-tags make room for the new squad; still never above 16.
5. Ping a camera and a turret (and a satellite dish or another device with a network): their network's cameras or
   turrets are tagged, the guards are not.
6. Tag 10 objects by hand, then Ping a squad of 8: only 6 auto-tags; manual tags stay.
7. Kill pinged enemies (one by one and with an area quickhack): their tags go; no crash.
8. Ping, then walk away more than 100 m quickly, or reload a save right after a Ping: no crash; auto-tags farther than
   twice the distance are removed before they stream out.
9. Hold the tag key 1 s and 2 s right after a Ping (while requests may still be queued): stage 1 removes the type,
   stage 2 everything, nothing is re-tagged afterwards.
10. If it crashes: note the time, attach the debug log and the crash report, then repeat 3 with Safe mode on.

## Feature set 2: trace and detection while hacking (design 2026-12-12, implemented in v0.2.0)

Owner request: (a) a slider for a **slower trace**; (b) a **capped, decaying suspicion**: each hack raises the trace
bar for a while, but it stops growing and decays while V stays low, so subtle hacks can be chained; loud hacks (kills
in plain sight, obvious effects) still raise it strongly or reveal. Defaults close to vanilla, all in Mod Settings.

### F2.1 Verified vanilla mechanics (2.51 dump + REDmod tweak sources)

- **Start.** `NPCPuppet.OnStatusEffectApplied`: a status effect from the player (not on spawn) **without** the tag
  `Stealth`, if `QuickHackableQueueHelper.IsAwarenessBumpingAllowed(victim)`, queues `NonStealthQuickHackVictimEvent`
  after 0.1 s. Its handler calls `NPCPuppet.RevealPlayerPositionIfNeeded(victim)`; if that returns false the victim is
  only alerted (`NPCStatesComponent.AlertPuppet`). Either way the victim turns hostile (`TryChangingAttitudeToHostile`).
  `RevealPlayerPositionIfNeeded` refuses when V is in combat, a replacer, **already being traced**, or the victim is a
  boss outside combat. Otherwise the victim itself runs `AIQuickHack.HackRevealPosition` on V (`HackTargetEvent`,
  `isRevealPositionAction`) and stores V's position in `HackingMinigame.LastPlayerHackPosition`. Any NPC victim can
  trace, not only netrunners. Police in vehicles use `PreventionHackRevealPosition` (40 s, stops on de-escalation).
- **Not traced:** effects tagged `Stealth`: Ping, Sonic Shock (`CommsNoise`), Memory Wipe, `AutoJam`, and System
  Reset (`SystemCollapse`). Device hacks have no NPC victim. Other covert effects (Whistle, call-in) were not checked.
- **Fill.** The trace is V's own `QuickHackUpload` stat pool. `AIQuickHackAction.SetRegenBehavior` sets the regen to
  `100 / activationTime` per second (`m_scaleUploadTime` is false, so no distance or `NPCUploadTime` scaling).
  `activationTime` is 60 s × `HackRevealPositionModifier` (V's stat: base 1; deck abilities `ExtendRevealTimeAbility*`
  +0.4/+0.6/+1.0) with +`EnemyQuickHackUploadDurationBonus`% (fabric enhancer) from the `AIQuickHack` base. The exact
  combination is **[inferred]** from the modifier types. Only one trace runs at a time (`PlayerPuppet.IsBeingRevealed`).
- **Bumps (stacking).** `QuickHackableQueueHelper.PutActionInQuickhackQueue` (at the start of every player upload),
  while V is traced: `BumpQuickHackUploadStatPoolValue` adds the hack's `GetAwarenessCost()` (record field
  `awarenessCost`, stat `OnRevealHackProgressIncrement`) to the pool at once. Values: Control +15, Damage +30,
  Ultimate +50, Covert 0, Memory Wipe −25 (Lvl3+ −35). Each is × V's `PlayerOnRevealHackProgressMultiplier` (base 1,
  perk `Intelligence_Central_Perk_1_1` −0.30, deck `HackDecreasedAwarenessGainAbility` −0.20) × the target's
  `EnemyHackUploadProgressBumpMultiplier`. A bump that would pass 99.9 sets the pool to max: **instant reveal**. No
  bump with `IgnoreAwarenessCostWhenOverclocked` (deck ability, during Overclock), on a target with `CommsNoiseJam`,
  or when the target's hacks carry `DisallowsAwarenessBumpInQueue` (Memory Wipe Lvl3); negative costs always apply.
  Spread copies (`*HackSpread`) have an empty cost. Programs with `EquipmentGLP.UntraceableHack` (Militech Paraline
  fragments) count as untraceable in `WillHackRevealPlayer`. The quickhack menu previews the bump on
  `UI_HUDProgressBar.ProgressBump`.
- **No decay.** The pool only fills. `UploadFromNPCToPlayerListener.OnStatPoolValueChanged` stops the trace when V
  dies or enters combat, moves more than `RevealPositionMaxDistance` (50 m) from `LastPlayerHackPosition`, the scene
  tier is ≥ 2 (unless `AllowTracingInTierN`), the tracer **and its whole squad** are down, or V has
  `BaseStatusEffect.RevealInterrupted`. It then removes the pool, clears `IsBeingRevealed` and
  `ForcedQHUploadAwarenessBumps`, and shows the failed text. `SystemCollapseModifyRevealBarEffector` (System Reset
  perk) lowers the pool, or applies `RevealInterrupted` when the target is a netrunner.
- **Completion** (`OnStatPoolMaxValueReached`): the tracer and every squadmate get `TryStartCombat`: hostile,
  `AddThreat` at V's **current** position, and `TriggerSecuritySystemNotification(COMBAT)` (alerts the security area).
- **HUD:** blackboard `UI_HUDProgressBar` (`Active`, `Header` = `Interactions.RevealPositionHack` caption,
  `Progress`, texts `LocKey#92249`/`#92985`/`#15353`), drawn by `HUDProgressBarController`. The bar follows the pool.
- **Enemy netrunners** also trace on their own: AI action `HackRevealPosition` (`netrunneractions.tweak`; alerted,
  V within 30 m, restricted or dangerous zone, cooldown 40 s) uploads `AIQuickHack.HackReveal` (60 s, not scaled by
  `HackRevealPositionModifier`, applies `StatusEffect.HackReveal`). It stops when V enters combat.
- **Noticing otherwise:** dead bodies broadcast `DeadBody` stims (`ReactionManagerComponent`, `IsAlertedByDeadBody`,
  security `ALARM`). NPC state changes run `NPCStatesComponent.ChangeHighLevelState`, which queues
  `gameHighLevelStateDataEvent` to the NPC and to V. "Ally killed in sight" goes through the same stim and reaction
  path **[details unverified]**. The trace itself does not react to alerts: only combat ends it.

### F2.2 Prior art (Nexus summaries only; no files or pages read, permissions not checked, nothing copied)

Reveal Position Quickly or Slowly (12982, speed), Trace Position Overhaul (12445, only expert netrunners trace),
Heat And Trace Toggles (27543), No Reveal Position (36277), Block netrunner Hacks and Reveals (38701), Untraceable
Quickhack (40034), Memory Wipe - No Trace on Spread (35499), several "Disable Reveal Position Hack". **None offers a
capped or decaying trace.** Running any of them together with this feature is unsupported.

### F2.3 Subtle vs. loud (proposed defaults)

| Category (record `hackCategory`) | Vanilla | Proposed weight | Class |
| --- | --- | --- | --- |
| Covert: Ping, Sonic Shock, Memory Wipe, Whistle | no trace, bump 0 (Memory Wipe −25/−35) | unchanged | silent |
| Control: Reboot Optics, Weapon Glitch, Cripple Movement, Cyberware Malfunction | trace, +15 | 25 | subtle |
| Damage: Short Circuit, Overheat, Contagion, Synapse Burnout | trace, +30 | 40 | subtle |
| Ultimate: Cyberpsychosis, Suicide, Detonate Grenade (System Reset: no trace, +50) | trace, +50 | 100 | loud |

"Seen" is left to vanilla perception: an NPC that turns **Alerted** while a trace runs (a body, an ally killed, a
visible effect) makes the trace **loud**. Combat ends the trace as in vanilla, since V is already fought.

### F2.4 Suspicion model (mapped onto the vanilla bar)

- **S** = the vanilla pool (0..100), so the vanilla HUD, perks, escape rules and completion all stay in place.
- **C** = the ceiling. The trace's regen gets `rangeEnd = C`, so S fills at the (slider-scaled) vanilla rate up to C
  and holds there. Trace start: C = weight of the starting hack's category. Each later bump that vanilla allows
  (F2.1 gates): subtle → C += weight, capped at `suspicionCap`, and the vanilla instant bump is skipped; negative
  (Memory Wipe) → vanilla bump, and C drops by the same amount; loud → C = 100 and the vanilla bump. Weights are
  × V's `PlayerOnRevealHackProgressMultiplier`, so the bump perks keep their effect.
- **Loud** (a loud hack, or an Alerted NPC with `alertLiftsCap`): C = 100 for the rest of this trace, so the vanilla
  fill reaches the reveal. `loudRevealsInstantly` sets the pool to max instead.
- **Decay:** after `holdSeconds` without a new bump, while V is **low** (not in combat, no member of the tracing squad
  has V in sight via `SenseComponent.IsAgentVisible`, optionally crouched), C and S fall by `decayPerSecond`
  (regen off, a `Decay` pool modifier on). Under 1 %: apply `RevealInterrupted`, which makes vanilla end the trace
  cleanly with its "failed" text. A new trace then starts from 0 on the next traceable hack.
- **Vanilla equivalence:** cap 100, all weights 100 and decay 0 give exactly vanilla. With the mode off, only the
  speed slider applies.

### F2.5 Hooks (all `@wrapMethod`; this set compiles with redscript 1.0.5 and 0.5.32 in a probe)

`AIQuickHackAction.SetRegenBehavior`: rate × 1/`traceTimeMultiplier`, `rangeEnd` = C (requester V; records
`HackRevealPosition`, `PreventionHackRevealPosition`, `HackReveal`). `QuickHackableQueueHelper.BumpQuickHackUploadStatPoolValue`
(private static): C bookkeeping, skip subtle bumps. `NPCPuppet.OnStatusEffectApplied` (already wrapped for Ping): the
category of the last traceable hack. `UploadFromNPCToPlayerListener.OnStatPoolValueChanged` and
`OnStatPoolMaxValueReached`: trace start/end. `ReactionManagerComponent.OnHighLevelStateDataEvent`: Alerted → loud.
A `BetterHacking.TraceSystem` (`ScriptableSystem`) holds S, C and the hold timer, and ticks every 0.5 s only while a
trace runs. Category: `action.GetObjectActionRecord().HackCategory()`.

### F2.6 Mod Settings (new categories on the same page; suspicion fields use `ModSettings.dependency`)

| Category | Field | Type | Default | Meaning |
| --- | --- | --- | --- | --- |
| Trace | `traceEnabled` | Bool | true | Master switch for feature set 2 (off = vanilla) |
| Trace | `traceTimeMultiplier` | Float 0.5..4.0, step 0.25 | 1.0 | Trace duration × (vanilla 60 s, police 40 s; perks still apply) |
| Trace | `traceNetrunnerScan` | Bool | true | Also slow the alerted netrunners' own trace (`HackReveal`) |
| Suspicion | `suspicionMode` | Bool | false | Capped, decaying trace (F2.4) |
| Suspicion | `suspicionCap` | Int 50..95, step 5 | 85 | Highest level subtle hacks can raise the bar to |
| Suspicion | `weightControl` / `weightDamage` / `weightUltimate` | Int 0..100, step 5 | 25 / 40 / 100 | Per category; 100 = loud |
| Suspicion | `loudRevealsInstantly` | Bool | false | Loud = reveal now instead of an uncapped fill |
| Suspicion | `alertLiftsCap` | Bool | true | An NPC turning Alerted makes the trace loud |
| Suspicion | `holdSeconds` | Float 0..30, step 1 | 8 | Delay before decay starts |
| Suspicion | `decayPerSecond` | Float 0..10, step 0.5 | 2.0 | % per second while V is low; 0 = no decay |
| Suspicion | `decayOnlyCrouched` | Bool | false | "Low" also requires crouching |

### F2.7 Interaction with feature set 1 and perks

Ping is `Stealth`: it never traces, and auto-tagging is unaffected. The `NPCPuppet.OnStatusEffectApplied` wrap is
shared: one cheap tag check serves both features. The tagging master switch does not cover feature set 2
(`traceEnabled`). All vanilla trace perks keep working, because the model drives the vanilla pool: trace time
(`ExtendRevealTime*`), bump reduction (the Intelligence perk and the deck ability, also applied to the weights),
Overclock ignore, Sonic Shock, Memory Wipe (negative bump), Untraceable programs, System Reset, the 50 m escape.

### F2.8 Feasibility, risks, tests

**Feasible, redscript only** (no TweakXL or CET). Risks:

- the `rangeEnd`/`Decay` behaviour of a stat pool that a listener watches is native **[unverified in game]**;
  fallback: set S from the tick with `RequestSettingStatPoolValue`.
- the menu preview still shows the vanilla bump: wrapping `GetAwarenessCost` would fix it, but its `== 0` also means
  "untraceable".
- an Alerted NPC far away making the trace loud (limit it to the tracing squad plus a radius).
- squads in mixed states; save/load during a trace (the save lock `PlayerBeingHacked` blocks saving anyway).

Tests (owner, in game): slider 2.0 doubles the time; Control hack with suspicion on: the bar stops at 25, decays after
8 s, ends with the failed text; chaining 4 Control hacks stops at 85; Cyberpsychosis reveals; killing a guard in view
of a squadmate lifts the cap; perks reduce the weights; 50 m escape and Memory Wipe still work; mode off = vanilla.

### F2.9 Open questions for the owner

1. Should suspicion mode be **on** by default (with the values above), or off (pure vanilla plus the slider)?
2. Does "V stays low" mean unseen by the tracing squad (proposal), crouched, or both?
3. When it is loud: an uncapped vanilla fill (proposal) or an instant reveal?
4. Are the weights right (Control 25, Damage 40, Ultimate loud)? Should a kill by a Damage hack be loud by itself, or
   only when someone sees it (proposal)?
5. Should the slider also slow the enemy netrunners' own trace and the police trace (proposal: yes)?
6. Should System Reset during a running trace count as Ultimate (loud) or as subtle?

## Feature set 3: vending machine hacking (owner request 2026-12-12; decided 2026-12-13, implemented in v0.3.0)

Replaces the old "Better Vending Machine Hacking" (Nexus 6258; a single redscript file from 2022, no archive or
TweakDB changes) with our own implementation. Use `@wrapMethod`, never replace the function, so it coexists with
"No Paper Bags" (8387) and the 4x Vending Machine Framework.

Verified vanilla 2.51 (decompiled): a quickhack distraction/malfunction on `VendingMachine` calls `HackedEffect()`.
It gives `GetHackedItemCount()` random items from the machine's junk pool (`m_vendorID.GetJunkItemIDs()`) and spawns
them as drops with a delay. `VendingMachineControllerPS.m_hackCount` counts down to "sold out". `IceMachine` extends
`VendingMachine`.

Candidate features for the owner to pick (all in Mod Settings, default vanilla):
1. Drop mode: vanilla junk / the machine's real stock / a weighted mix / money shards / eddies.
2. Items per hack; hacks until sold out; restock after X in-game hours.
3. Scaling with Intelligence/netrunning skill or the quickhack tier.
4. Option: items go straight into the inventory (no physical drop, no paper bag).
5. "Jackpot" bonus via breach protocol on the machine (empties it).
6. Optional witness/suspicion reaction when hacked in sight of people or police (ties into feature set 2, trace).
7. Covers all machine types (drink/snack, ice machines) + a short notification.

**Owner decisions (2026-12-13):** implement every candidate except 4 (items straight into the inventory): the loot
must **drop out of the machine** physically, as in vanilla. All options in Mod Settings, **defaults vanilla**.

### Feature set 2 decisions (owner, 2026-12-12)

1. Suspicion mode **on by default** (a toggle restores vanilla).
2. "Staying low" = **unseen by the tracing squad** (posture doesn't matter).
3. A loud hack **removes the cap**; the bar then fills to 100 % at the normal (slider) speed. No instant reveal.
4. Loud on their own: **Ultimate hacks** and **kills seen by another squad member**. A quickhack kill nobody sees stays
   subtle. **System Reset stays subtle** (vanilla stealth). Control +25 / Damage +40 as the default ceiling steps.
5. Open question 5 (slider also for netrunner/police traces): v0.2.0 shipped two switches, "Multiplier: netrunner
   traces" and "Multiplier: police traces", both off. **Final answer (owner, 2026-12-13): the multiplier applies to
   everyone; both switches default to on** (v0.3.0). They stay as switches; with the multiplier at its default of 1
   they change nothing.

## Implementation notes (v0.2.0, feature set 2)

Files: `TraceLogic.reds` (pure logic, mirrored by `tests/trace_ref.py`), `TraceSystem.reds` (state, tick),
`TraceHooks.reds` (wraps), one call in `CleanupHooks.reds` (downs), settings in `Settings.reds`. Checked against the
2.51 dump; nothing tested in the game.

- **Hooks.** `AIQuickHackAction.SetRegenBehavior(gameInstance)`, after the vanilla body: for an upload whose
  requester is V, the source comes from the action ID (`HackRevealPosition` = player trace,
  `PreventionHackRevealPosition` = police, `HackReveal` = netrunner). `QuickHackableQueueHelper.PutActionInQuickhackQueue`
  (public static) records the hack category of V's last quickhack on an NPC.
  `QuickHackableQueueHelper.BumpQuickHackUploadStatPoolValue` (private static) is the only wrap that may skip the
  original: a positive bump during a tracked trace. `NPCPuppet.OnIncapacitated` (existing wrap) passes the ID of a down
  during a tracked trace. Not used from F2.5: `UploadFromNPCToPlayerListener.*` and
  `ReactionManagerComponent.OnHighLevelStateDataEvent` (polling in the tick is simpler and touches no vanilla callback).
- **Speed.** All three trace sources are created with `m_scaleUploadTime == false` (`isRevealPositionAction` is true
  for them; for the netrunner's `HackReveal` it is set in the AI action that sends the `HackTargetEvent`), so the
  vanilla rate is `100 / GetActivationTime()`. The wrap recomputes it rather than reading back the modifier vanilla just
  requested (that request may still be queued), divides it by the clamped multiplier and requests the regeneration
  modifier again the way vanilla does (`GetModifier`, change `enabled`/`valuePerSec`/`rangeEnd`, `RequestSettingModifier`).
  Actions with `m_scaleUploadTime` are left alone. Netrunner and police traces follow the multiplier only with their
  switch on (decision 5).
- **Start ceiling.** A trace starts from a status effect, not from an action, so the category comes from V's last
  `PutActionInQuickhackQueue` on an NPC within 60 s (fallback: Control). Ultimate, or any weight of 100, is loud from
  the start (no tracking). The weights are multiplied by V's `PlayerOnRevealHackProgressMultiplier`; values of 0 or
  less count as 1, so a missing stat cannot silence every trace.
- **Bumps (decision 3).** Positive vanilla cost: the vanilla bump is skipped and C rises by the weight (capped). Loud:
  C = 100, also without the vanilla bump (no instant jump); the system then hands the trace back to vanilla
  (regeneration to 100, tracking stops, later bumps are vanilla). Zero or negative cost: vanilla. The vanilla gates
  (Overclock ignore, Sonic Shock jam, `DisallowsAwarenessBumpInQueue`) run before the bump function, so they block the
  ceiling step too.
- **Tick** (every 0.5 s sim time, only while a player trace is tracked; a token per trace makes stale callbacks do
  nothing). `BHTraceTick` decides from the bar S, the previous S, C, the time since the last hack, and "low":
  - A drop of S by more than 0.5 that the mod did not make (Memory Wipe, System Reset, other mods) lowers C by the
    same amount, so the relief is kept instead of refilled.
  - Fill: the native regeneration runs up to `rangeEnd = C`. An overshoot of more than 0.5 is clamped (fallback in case
    the native range end is not honoured).
  - Hold: the vanilla listener checks combat, distance, scene tier, squad and `RevealInterrupted` only in
    `OnStatPoolValueChanged`, which does not fire while the bar stands still. The tick therefore nudges the value
    (C − 0.04 and C − 0.02 alternately) so those checks keep running.
  - Decay (after `holdSeconds` since the last hack, decay > 0, and nobody of the tracing squad sees V by
    `SenseComponent.IsAgentVisible`): regeneration off; S and C fall together from min(S, C). Below 1 % the tick applies
    `BaseStatusEffect.RevealInterrupted` and writes 0.5 and 0 alternately until vanilla ends the trace with its "failed"
    text (as the System Reset effector does for netrunners). After 10 ticks without success it removes the effect and
    holds an empty bar (C = 0) instead; the trace then ends by vanilla rules.
  - Seen while decaying: regeneration back on, up to the current (lowered) C.

  Tracking ends when the pool is gone or `IsBeingRevealed()` is false (after a 1.5 s start grace), when another upload
  on V sets the regeneration (it owns the shared pool now), when suspicion mode is switched off (the trace is handed
  back uncapped), or at session end.
- **Loud by a down (decision 4).** A death or defeat during a tracked trace is checked next frame: loud if an active
  member of the tracing squad (tracer and squadmates, read once per trace) or of the victim's squad, other than the
  victim, sees the victim or V. Whether `IsAgentVisible` works on a dead body is **[unverified]**; seeing V is the
  fallback. Downs before the trace start are not checked.
- **Settings vs. F2.6.** Renamed `traceNetrunnerScan` to `traceSlowNetrunners`; added `traceSlowPolice` (decision 5:
  both default off in v0.2.0, on since v0.3.0) and `seenKillsLoud` (decision 4). Removed `loudRevealsInstantly` (decision 3), `decayOnlyCrouched`
  (decision 2) and `alertLiftsCap`: a hacked NPC and its squad turn alerted in vanilla anyway, which would make nearly
  every trace loud; decision 4 names the loud cases instead. `suspicionMode` defaults to on (decision 1).
  `ModSettings.dependency` is used only for the "Show advanced settings" switch (0.3.7, issue #106: one condition per
  row); for feature dependencies the descriptions say what depends on what.
- **Safe mode** turns suspicion mode off (no tick, no bump skip, no down checks). The multiplier stays: it is one
  regeneration request right after the vanilla one.
- **Crash hardening** as in 0.1.1: hooks store numbers and entity IDs only; the tick and the down check look up every
  puppet by ID and check `IsAttached()` and `ScriptedPuppet.IsActive` before use; no strong references across frames
  (callbacks hold a `wref` to the system); arrays are bounded (squad 32, witnesses 48, downs 16); every loop runs over
  such an array; nothing runs in the main menu or on loading screens (the tick only starts from a trace in the game);
  no Mod Settings writes.
- **Not persisted.** Saving is locked during a trace (`PlayerBeingHacked`), so there is nothing to save.

In-game test checklist (owner; turn on Debug log, the `trace:` lines show each step):

1. Multiplier 2, suspicion off: a Control hack's trace takes about 2 minutes instead of 1. Multiplier 1: vanilla. An
   enemy netrunner's own trace and the police trace are slower only with their switch on.
2. Suspicion on (defaults), one Control hack, stay hidden: the bar stops at 25, about 8 s after the hack it goes down,
   and the trace ends with the "failed" text. Log: `start`, `decay starts`, `bar empty`, `tracking stops`.
3. Four Control hacks in a row: the bar stops at 85 and never reaches 100.
4. While the bar is held or decaying, step into a guard's view: the decay stops (`decay stops (seen)`).
5. Cyberpsychosis or Suicide during a trace: the cap goes and the bar fills to 100 at the normal speed, without a jump.
6. Kill a guard with a quickhack in view of a squadmate during a trace: loud (`down ... was seen`). A kill nobody sees
   stays subtle.
7. Memory Wipe and System Reset during a trace: the bar drops and stays lower (`ceiling follows a drop`).
8. Entering combat and moving 50 m away still end the trace, also while the bar is held at the cap.
9. Bump perks (Intelligence perk, deck ability): smaller ceiling steps. Trace time perks: slower fill.
10. Safe mode on: no suspicion (vanilla bar), the multiplier still applies. "Trace options" off: fully vanilla.
11. Ping and the tagging features are unaffected; quickhacking during a netrunner's own trace works as in vanilla;
    quitting to the main menu during a trace leaves nothing running.

## Implementation notes (v0.3.0, feature set 3)

Files: `VendLogic.reds` (pure logic, mirrored by `tests/vend_ref.py`), `VendSystem.reds` (records, pump, breach,
witnesses), `VendHooks.reds` (wraps and added methods), one addition to the `Device.OnAccessPointMiniGameStatus` wrap
in `CleanupHooks.reds`, settings in `Settings.reds` (category "Vending machines"), and `r6/tweaks/BetterHacking/
vending_breach.yaml` (TweakXL, optional). Checked against the 2.51 dump and the REDmod tweak sources; nothing tested
in the game.

### Vanilla facts used (2.51)

- Classes: `VendingMachine extends InteractiveDevice` (drink and snack machines), `IceMachine` and
  `WeaponVendingMachine` extend it; PS classes `VendingMachineControllerPS`, `IceMachineControllerPS`,
  `WeaponVendingMachineControllerPS`. `GetHackedItemCount()`: 10 / 25 / 5.
- Hack path: the PS gets `QuickHackDistraction` (`OnQuickHackDistraction`: `m_hackCount -= 1`, sold out at 0), then
  the entity's `Device.OnQuickHackDistraction` → `StartGlitching` → `HackedEffect()`. `StartGlitching` also runs for
  quest glitches and EMP, so those drop items too (no count-down). Only the Malfunction hack
  (`DeviceAction.MalfunctionClassHack`, no tiers) is a `QuickHackDistraction`; the three GlitchScreen hacks drop
  nothing. The distraction hack is greyed out (`LocKey#7003`) when `m_hackCount < 1`.
- `m_hackCount`, `m_isSoldOut` are plain (not persistent) PS fields, set from the entity template, so vanilla machines
  are full again after loading a save. `m_vendingMachineSetup` is the only persistent one.
- `VendingMachine.HackedEffect`: returns if the entity blackboard `VendingMachineDeviceBlackboard.SoldOut` is set;
  for each item a random `VendorComponent.GetJunkItemIDs()` entry is given to the machine (`TransactionSystem.
  GiveItem`) and spawned 0.2 s × i later (`DelayHackedEvent` → `LootManager.SpawnItemDrop(this, item,
  RandomizePosition())`, slot `itemSpawn`). `IceMachine.HackedEffect` instead queues `DelayVendingMachineEvent(t,
  isFree true, isReady false)` → `OnVendingMachineFinishedEvent` → `DispenseRequest` (no item ID, no payment) →
  `MarketSystem` → `Vendor.DispenseItemFromVendor`: a random stock item (weighted by quantity), removed from the
  stock, given to the machine and spawned as a drop. That is the "real stock" path for every machine type.
- Stock: `Vendors.*` records (`vendingmachines.tweak`, e.g. NicolaVendor: drinks × 50/50/25); vending machine
  vendors are never saved (`MarketSystem.OnDetach`/`OnRestored` drop them). `DispenseStackRequest` /
  `SpawnItemDropOfManyItems` with `DropInstruction.Create(item, amount)` drop a stack.
- Money: `Items.money` (`MarketSystem.Money()`, `dropObject` smallItemDrop). Money shards `Items.MoneyShardUncommon/
  Rare/Epic/Legendary` (sell prices 500/2500/4000/9000, tags `MoneyShard`, `HideInUI`); `PlayerPuppet` turns a
  `Gen_MoneyShard` into eddies on pickup (`RPGManager.CalculateSellPrice` × quantity).
- Breach: a device with `IsConnectedToBackdoorDevice()` offers `RemoteBreach` (`DeviceAction.RemoteBreach`, target
  prereqs `NetworkNotBreachedActive`, `ConnectedToBackdoorActive`; cooldown effect). Its PS handler sets
  `NetworkBlackboard.RemoteBreach` and runs `ToggleNetrunnerDive(remote)` → entity `Device.PerformDive` →
  `DisplayConnectionWindowOnPlayerHUD`: network blackboard `DevicesCount`, `OfficerBreach`, `NetworkName`,
  `MinigameDef`, `Attempt`, `DeviceID`. The breach screen opens on a change of `NetworkName` to a non-empty string
  (`OnBreachingNetwork` in the menu and HUD). A device without access points has `GetNetworkName() == ""`, so
  nothing opens. Item breaches (`TriggerHackingMinigameEffector`) open the screen from script the same way and read
  the result from `HackingMinigame.State` (`HackingMinigameState`: InProgress 1, Succeeded 2, Failed 3), then clear
  `NetworkName`. The minigame controller already special-cases `VendingMachine` (it removes the datamine program).
  On a device the controller scales the timer, board and buffer from `GetBackdoorAccessPoint()...GetDifficulty()`,
  which is a null chain without an access point (vanilla runs the same null chain on every item breach).
- Witness APIs: `GameObject.GetNPCsAroundObject(range)` (targeting query, NPCs), `SenseComponent.IsAgentVisible`,
  static `NPCPuppet.RevealPlayerPositionIfNeeded(npc, playerID)` (starts the vanilla trace with that NPC as the
  tracer; refuses in combat or while already traced), static `PreventionSystem.CrimeWitnessRequestToPreventionSystem
  (game, position)` (heat pipeline "CrimeWitness").

### What the code does per candidate

1. **Drop mode** (`vendDropMode`): Vanilla junk / Real stock / Weighted mix / Money shards / Eddies, mix weights
   40/40/5/15, eddies 25 per drop (50-150 %), shard tier Uncommon. Each item is one of: junk (vanilla path; on ice
   machines and machines without a junk pool it falls back to stock), stock (vanilla free dispense), money shard
   (given + `DelayHackedEvent`), eddies (given + `BHVendStackDropEvent` → `SpawnItemDropOfManyItems`). Drops are 0.2 s
   apart as in vanilla, at most 40 per hack or jackpot.
2. **Items per hack** (`vendItemsPerHack`, 0 = vanilla), **hacks until sold out** (`vendHackLimit`, 0 = the
   machine's own count), **restock** (`vendRestockHours`, 0 = vanilla: full again after loading). Records (machine
   ID, cap, used, last hack, last touched; game-time seconds) are `persistent` arrays of `BetterHacking.VendSystem`,
   kept only while the limit, restock or jackpot option is set, at most 128 (least recently touched out). Before
   vanilla reads the count (`GetQuickHackActions`, `OnQuickHackDistraction`), `BHVendSync` writes the remaining
   hacks into the PS's `m_hackCount` (and `m_isSoldOut` at 0); a restock clears the sold-out flag and, next frame, the
   entity's sold-out display. With restock 0, a record used before is reset on its first use in a session.
3. **Scaling** (`vendScaling`: Intelligence 3..20 / Netrunner skill `IntelligenceSkill` 1..60 / cyberdeck quality
   stat 0..4 of the `SystemReplacementCW` item if it is a cyberdeck; `vendScaleMax` 1..3, default 2): items × (1 +
   (max − 1) × position on the scale). The device hack has no tiers, so "quickhack tier" became the deck tier.
4. Not built (owner decision).
5. **Jackpot** (`vendJackpot`, `vendJackpotItems` 20): a Succeeded `AccessPointMiniGameStatus` on a vending machine
   (vanilla Remote Breach on a networked machine), or the end of this mod's standalone breach, offers the machine ID;
   next frame the machine is looked up, and if it is not sold out it drops the jackpot items and is marked sold out
   (record used = cap, PS count 0, display). Repeats within 10 s are dropped. **Standalone breach**
   (`vendStandaloneBreach`, needs TweakXL): `GetQuickHackActions` adds a vanilla `RemoteBreach` action with the record
   `DeviceAction.BHVendingRemoteBreach` (a `$base` copy of the vanilla record without target prereqs) to machines
   without a backdoor connection, with the vanilla RPG check, executor and quickhack flags, greyed out when sold out,
   glitching or off. When its dive reaches `Device.PerformDive` without a network name, the system opens the breach
   next frame: network blackboard as the vanilla dive does, `MinigameDef = minigame_v2.DefaultItemMinigame` (one
   "gain access" sequence), `RemoteBreach` true, `NetworkName = "LOCAL NETWORK"` last, and a delayed listener on
   `HackingMinigame.State`. InProgress then Succeeded/Failed ends it (listener removed and our `NetworkName`
   cleared next frame, as the item breach does); a watch timer gives up after 10 s without the screen or 600 s
   without an end. Not offered in safe mode.
6. **Witnesses** (`vendWitness` Off / Trace / Trace and police, range 20 m): next frame after a hack by V, up to 16
   NPCs from `GetNPCsAroundObject` that are attached, active, alive, not friendly and see V count. The first one that
   is not a civilian or crowd NPC starts the vanilla trace (`RevealPlayerPositionIfNeeded`, unless V is in combat or
   already traced); the trace system then treats it like any player trace (Control step, cap, decay). With "Trace and
   police" a police officer among them reports a crime. Not active in safe mode.
7. **Machine types** (`vendDrinks`, `vendIce` on, `vendWeapons` off; off = vanilla for that type) and
   **notification** (`vendNotify`, off): one on-screen message next frame: items dropped (when this mod dropped
   them), hacks left, or sold out with the restock time; a jackpot has its own message.

With every option at its default nothing changes: no records, the vanilla `HackedEffect` runs, no breach action, no
witness check, no message.

### Hardening (lessons of issues #19 and #20)

- Wraps call the original first or, for `HackedEffect`, either the original or this mod's drop in its place. The PS
  wraps only write the PS's own two fields; everything else is handed over as an entity ID.
- `HackedEffect` replacement does what vanilla does at that point (give items to the machine, queue delayed events
  to the machine itself), bounded to 40 items.
- The pump (`DelayCallbackNextFrame`) does one job per frame (display reset, breach end, jackpot, breach start,
  witnesses, message), has a re-entrancy flag, stops after 120 frames in a row and drops its work without a player.
  Jobs are capped (8 jackpots, 16 display resets, 8 witness checks, 2 messages).
- Machines are resolved with `FindEntityByID` + `IsAttached()` right before use; the witness NPC list is a local array
  dropped before the trace call, and the tracer is resolved again by ID. Fields hold IDs, numbers, strings and the
  blackboard listener handle only.
- No Mod Settings writes; persistent state lives in the system (save), never in settings.

### Unverified

- That `persistent` fields of a mod-defined `ScriptableSystem` are written to and read from the save (vanilla script
  systems such as `UIScriptableSystem` use them; arrays of `EntityID`, `Int32`, `Float` only).
- That money shard and money stack drops show in the loot window (`HideInUI` on shards).
- The whole standalone breach: that the quickhack menu runs the `RemoteBreach` handler for a machine without a
  network, that the breach screen opens from our blackboard writes, and that the null chain in the timer/board
  scaling is harmless with a vending machine as the device.
- `SpawnItemDropOfManyItems` with `n"None"` as the drop name (vanilla omits it).

### In-game test checklist (owner, 0.3.0; Debug log on, the `vend:` lines show each step)

1. All vending options at their defaults: hack a drink machine three times: 10 junk items each time, sold out as in
   vanilla; no `vend:` log lines. Ice machine: 25 ice cubes.
2. Drops = Real stock: the machine drops what it sells (drinks/snacks). Ice machine: ice. Weapon machines unchanged
   while "Weapon machines" is off.
3. Drops = Weighted mix with weights 0/0/0/100: only cash drops, each 13 to 38 eddies; picking them up adds eddies.
   Money shards: shards drop and turn into eddies on pickup (check the loot window shows them).
4. Items per hack 3, Hacks until sold out 2: two hacks with 3 items each, then the hack is greyed out (sold out).
5. Restock after 1 h with the limit 2: sell out, wait an in-game hour (or skip time), the machine can be hacked again
   and its screen no longer says sold out. Save while sold out, load: still sold out until the hour has passed.
   Restock 0: sold out until a save is loaded, as vanilla.
6. Scaling Intelligence, top factor 2, items per hack 10: at Intelligence 20 a hack drops 20; at 3 it drops 10.
7. Breach jackpot on, a machine without a network: the quickhack menu lists Remote Breach; it opens a breach with one
   sequence; success drops 20 items and the machine is sold out; failure drops nothing. Escape from the breach
   screen: nothing breaks, the menu closes, quickhacks work again. A machine on a network: vanilla Remote Breach,
   success = jackpot.
8. Witnesses = Trace and police: hack a machine in view of a gang member: a trace starts (and with Suspicion mode it
   stops at the cap and decays); in view of an officer: wanted level. Nobody looking: nothing.
9. Notification on: message after each hack (items, hacks left / sold out, restock time) and after a jackpot.
10. Quit to the main menu right after a hack or during the breach: nothing runs on; the next load works.
11. Trace: the netrunner and police traces follow the trace time multiplier by default now.

## Implementation notes (v0.3.1, issue #13): the tag marker pool

- **Where the limit is (2.51, checked in the exe):** not in scripts or TweakDB. The HUD creates the Stealth marker pool
  natively with 32 slots, a 1024 x 1024 px atlas and 256 px tiles (two float immediates and one int immediate in one
  function); details in the breach-solver DESIGN.md, "CPTagMarkers". The slot count (32) is a hard cap at every
  resolution; the atlas cuts it to 16 at 4K.
- **Fix:** BreachSolverNative 0.2.5 enlarges the atlas to 2048 px at load (game 2.51 only, fail closed), so all 32 slots
  fit up to 5K. The slot count is not raised (untested anywhere, other HUD code may assume 32), so the budget range
  stays 4..32.
- **Wiring:** `MarkerPool.reds` reads `CPTagMarkerNative.Capacity()` behind `@if(ModuleExists("CPTagMarkers"))` (0 in
  the `!ModuleExists` twin, and 0 from the plugin when the fix is off). The tag system reads it once in `OnAttach`
  (`m_poolCap`) and uses `BHEffectiveBudget(tagBudget, budgetFromPool, poolCap)` everywhere the budget was
  `BHClampBudget(tagBudget)`: pool size if the switch is on and the cap is known, else the slider (the old
  workaround). Mod Settings cannot change a slider range at runtime, so the switch is the way to "raise" the budget;
  the real cap is in the debug log (`marker pool: BreachSolverNative 0.2.5 tag markers active: ...; tag budget 32`).
- Compile-checked (0.5.32 and 1.0.5), unit test `effective_budget`, plugin self-tested in the main menu only. Not
  tested with tags in game.

### In-game test (owner, 0.3.1)

1. Deploy BreachSolverNative 0.2.5 (with `CPTagMarkers.reds`) and better-hacking 0.3.1. The RED4ext log
   (`red4ext/logs/breachsolvernative-*.log`) shows `tag markers: active: Stealth marker atlas 1024 -> 2048 px, 32 slots`.
2. Debug log on, load a save: `marker pool: ... active ...; tag budget 32`.
3. At 4K tag more than 16 enemies (several Pings, or by hand): every tag has its arrow, untag and retag work; the 33rd
   tag is refused by the mod (auto-tags) or becomes a ghost (by hand: the pool has 32 slots).
4. "Use the full marker pool" off: the slider applies again (default 16).

## Implementation notes (v0.3.2, issue #19): thread safety

### What the crash dumps showed (2026-12-13)

The minidumps were unwound with the exe's `.pdata` (cdb), and the running script functions were read from the
script VM's frames on the stack (CBaseFunction short names, CName = FNV-1a 64 of the name):

- 08:00 and 08:21 (0.2.0, no native plugin loaded): `Device.OnRevealDeviceRequest` (this mod's wrap) ->
  `TagSystem.Offer` -> `ArrayPush`, on a job worker thread. One crashed writing to address 0 while growing the list,
  the other jumped to address 3 from the array's reallocation: the list's memory was already broken.
- 13:00 (0.3.1, scanner on, vending machine options on, a market with many machines): the role-mappin task of a
  device (`GameplayRoleComponent.ShowRoleMappinsTask`, queued with `DelaySystem.QueueTask(..., Any)`) ->
  `InitializeQuickHackVulnerabilities` -> `GetQuickHackActions` (this mod's wrap) -> `BHVendSync` wrote the vend
  records; then vanilla quickhack setup allocated a string and the allocator handed out a pointer into the exe's
  read-only data: the address of the `gameinteractionsChoiceCaptionIconPart` vtable. A free-list entry had been
  overwritten by a constructor of that class, i.e. a memory block was handed out twice: heap corruption from earlier
  writes.

Conclusion: entity events, effectors and script tasks run on worker threads, several at once. Two hooks that grow
the same script list at the same time free and reuse the same block, and the game crashes later somewhere else.

### Rule (all hooks of this mod)

- A hook (`@wrapMethod` body or a helper it calls) never writes a system's list or reference field and never
  creates settings. It may read plain values (`Hook*` functions of the systems) and write the plain fields of its
  own object (PS fields, `@addField` counters).
- It hands the IDs to a new `BHHandoffCallback` (`Handoff.reds`, `DelayCallbackNextFrame`). The callback looks the
  system up again and calls its entry point (`TagSystem.Offer`, `OnAutoTagEnded`, `TraceSystem.OfferDown`,
  `VendSystem.RunHandoff`). Delay system callbacks and the pumps run one after the other.
- Vending machines: `BHVendSync` sets `m_hackCount` from `bhVendLeft`, the value the vend system last stored in the
  machine's PS (`BHVendStore`, from `SyncMachine`), and asks for a refresh at most every 2 s. Without a stored value
  the machine counts as full (the cap of the setting, or the vanilla count), as a new record did before. After a
  hack the PS keeps vanilla's new count until the record is updated next frame.
- Trace hooks (0.3.3): `AIQuickHackAction.SetRegenBehavior` runs when an NPC starts an upload (AI code), and the
  upload queue (`PutActionInQuickhackQueue`, `BumpQuickHackUploadStatPoolValue`) can be reached from stat pool
  listeners, so they are treated as worker-thread hooks as well. They read plain values (`TraceSystem.Hook*`) and
  hand over `TraceRegen` / `TraceNote` / `TraceBump`; `OnRegenSet`, `NoteCategory` and `ApplyBump` run in the
  callback. The bump decision (skip vanilla) stays synchronous and reads only `m_active`, `m_interrupting`, the
  settings and the action; the ceiling step carries the trace token and is dropped if that trace ended meanwhile.
- Unchanged and why: the `HackedEffect` replacement does what vanilla does there and only writes two plain fields of
  the vend system; `FocusModeTaggingSystem.OnActionWithOwner` is an input listener (game thread).

### Unverified

- That `DelaySystem.DelayCallbackNextFrame` may be called from worker threads (vanilla queues delay events and tasks
  from such callbacks, so the native side is assumed to be thread-safe).
- That delay callbacks never run in parallel with each other (the pumps have relied on this since 0.2.1).

## Implementation notes (v0.3.5, issue #52): pumps that never ran

### Evidence (owner logs, 2026-12-14, game 2.51)

- Three won breaches (breach-solver log `state 2`) on the networked drink machine of the owner's test save, with
  vending options on (Mix drops, jackpot on, witnesses Trace, Debug log on): not one `vend:` line. 0.3.1 logged
  `vend: jackpot on ...: 20 drops` for the same machine in the same frame as the breach result (2026-12-13); every
  version from 0.3.2 on logged nothing.
- The 0.3.4 scan lines show the tag system's intake growing (`tag pump intake 1`, 8, 9, 34, 42, 48 = its cap) and
  never shrinking, with `queue 0, ops 0, auto-tags 0` all session, while `hand-overs posted N, run N` balanced. So the
  hand-over callbacks ran, but the tag pump never did; the vend pump never ran either (no witness line although every
  hack by V queues one).
- What the two have in common: since 0.3.2 every `EnsurePump` runs inside a delay system callback (hand-overs, the
  pump itself, the breach listener) and used `DelayCallbackNextFrame`. Its first request of the session never ran, so
  `m_pumpPending` stayed true and every later request returned early. In 0.3.1 the jackpot's request came straight
  from the `OnAccessPointMiniGameStatus` hook, outside the delay system, and ran.
- A timed `DelayCallback` posted from inside a callback does run: the 1 s stats tick and the breach watch reschedule
  themselves that way, and loot-and-crafting's session scan is a timed callback posted from its attach hand-over (its
  `session scan:` lines appear in the same sessions).
- Conclusion (inferred, the engine side was not inspected): a next-frame callback posted while the delay system runs
  its callbacks is dropped. Hooks keep `DelayCallbackNextFrame` for their hand-overs (they are called from outside the
  delay system, and the counters show those run).

### Change

- `Handoff.reds`: `BHSchedule(game, cb)` = `DelayCallback(cb, 0.01, false)` (real time, not affected by time
  dilation, so the jackpot also runs while the breach screen holds the game time); `BHEngineNow`; `BHPumpDue(pending,
  askedAt, now)`: schedule when nothing is pending, or when the pending request is at least 1 s (engine time) old or
  the clock went back.
- `TagSystem`, `VendSystem`: `EnsurePump` uses `BHPumpDue`, stores the request time, bumps a token and schedules a
  callback that carries it; `Pump(token)` ignores callbacks of older requests, so a re-asked request never makes two
  pump chains. `OnDetach` bumps the token. A re-ask logs `pump: the last step did not run, asked again`.
- `TraceSystem`: the down check (`OfferDown`, from the `TraceDown` hand-over) and the ceiling apply (`ScheduleApply`,
  from `ApplyBump` and the tick) use `BHSchedule`; `m_downsPending` is reset when a trace starts.
- Debug lines: `vend: hack on <id>: N drops` / `nothing dropped, the machine shows sold out` (from `NoteHack`, with the
  count that `HackedEffect` left via `NoteDrops`; -1 = shown sold out), `vend: jackpot queued for <id>` and the reason
  when a jackpot offer is dropped (queued already or given in the last 10 s).
- loot-and-crafting checked: its loot gates are prereqs on loot-table elements, its vendor filter takes grenades,
  health items, components and quickhacks out of `Vendor.m_stock` (vending machines sell drinks, snacks, ice; weapon
  machines are off by default here), its tier cap lowers Legendary weapons in drop objects, and its pickup handling
  runs after the player picked an item up. None of it touches the junk, money shard or eddies drops or the drink/ice
  stock of a machine.

### Unverified

- The native cause (next-frame callbacks posted during the delay system's update are dropped) is inferred from the
  logs. A hook that runs synchronously inside one of this mod's callbacks (for example the trace hook when a witness
  starts a trace) still posts with `DelayCallbackNextFrame` and may be lost the same way.
- That 0.01 s is one or two frames at the owner's frame rate (the pumps only need "soon", not an exact frame).

### In-game test (owner, 0.3.5; Debug log on)

1. Load the test save, Remote Breach the networked drink machine, win: `vend: jackpot queued for ...`, then
   `vend: jackpot on ...: 20 drops`; 20 items drop, the machine shows sold out.
2. A standalone machine (no network): its quickhack menu lists Remote Breach; the breach opens (`vend: standalone
   breach opened on ...`), a win drops the jackpot (`... ends: succeeded`).
3. Distraction hack on a full machine: `vend: hack on ...: 10 drops` and 10 items by the Mix rule; with Witnesses on
   and someone looking, a `vend: witnesses: ...` line. The `vend: hack on` line also proves that the hack's hand-over
   (posted from the machine's PS while the hack executes) runs; if items drop but the line is missing, that hand-over
   is lost the same way and must move to the timed callback too.
4. Ping a group of enemies: the scan line's `tag pump intake` goes back to 0 and `auto-tags` counts the new tags.
5. No `pump: the last step did not run` line in normal play (one now and then after a pause menu is harmless).

## Game 2.50: Tag markers (32 up to 5K) through CPModCore 0.3.1 (issue #137)

CPModCore 0.3.1 carries a second set of exe signatures for game 2.50 (exe 3.0.88.46235) and picks the set by the exe
version at startup; this mod is unchanged. Details and the full list: CPModCore DESIGN.md, "Game 2.50".

| # | Version | Check | Expected |
| --- | --- | --- | --- |
| 1 | 2.51 | RED4ext log `tag markers: active: Stealth marker atlas 1024 -> 2048 px, 32 slots`; at 4K Ping a group of more than 16 targets (budget 32) | up to 32 tag markers with arrows, no ghost tags, as before |
| 2 | 2.50 | Same log line on the 2.50 install; same Ping test | same as 2.51 (before 0.3.1 the budget stayed at the 4K limit on 2.50) |
