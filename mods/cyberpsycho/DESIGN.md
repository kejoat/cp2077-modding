<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# cyberpsycho: design

Status: v0.1.7 implemented (issues #17, #19, #23), compile-checked; v0.1.0 and v0.1.1 had in-game tests on old saves
(later versions are not yet tested). Deviations from this design are listed in "Implementation notes" (v0.1.0 to
v0.1.7) at the end. Research date: 2026-12, against game 2.51 +
Phantom Liberty. **[unverified]** marks what needs a prototype or an in-game test before it is built on.

## Goal

A cyberware and combat-loadout mod, configured only through **Mod Settings** (no CET, no ImGui):

1. Configurable cyberware capacity (moved here from Netwatch Bypass, owner decision 2026-12-12; may exceed 450).
2. More slots per body part; lowering a count unequips the affected cyberware to the inventory.
3. Toggle: equip/swap cyberware anywhere (no ripperdoc).
4. Cyberdeck + Sandevistan + Berserk at the same time.
5. Projectile launcher + melee cyberarm at the same time.
6. At least 8 quickslots: grenade cycling in one slot, one slot per healing item, healing items not blocking each other.
7. Optional emergency auto-activation of Berserk and Overclock; Sandevistan stays manual.

Hooks: `@wrapMethod` only (`@addMethod`/`@addField` where needed). TweakDB edits via TweakXL.

## 1. Verified vanilla mechanics (2.51)

Method: scripts decompiled from the 2.51 `final.redscripts` (redscript-cli 1.0.5); TweakDB from CDPR's REDmod tweak
sources. Details and more facts: the project skill reference `cyberware.md`.

| Topic | Finding | Evidence |
| --- | --- | --- |
| Capacity | `Humanity` = 21 + 3 x Level; Available = Humanity - Allocated; stat max 450; vanilla reachable max about 410 | `player_base_stats.tweak`, `cyberware_stats.tweak` |
| Capacity gate | Equip requirement on `HumanityAvailable`; ripperdoc bar max = `GetMaxCapacityPossible()` (fixed sum + 40) | `RipperDocGameController` |
| Slot counts | OS 1, Frontal 3, Eyes 2 (2nd = mask, quest fact), Skeleton 3 (3rd perk-gated), Nervous 3, Cardio 3, Immune 2, Integumentary 3, Hands 2 (2nd perk-gated), Arms 1, Legs 1 | `cyberware_equipment_areas.tweak` |
| Slot storage | `EquipmentSystemPlayerData.m_equipment` is **saved**; load re-reads the record and fills the first N entries, extra saved entries are never trimmed | `OnRestored`, `InitializeEquipSlotsFromRecords` |
| One per type | `EquipItem` unequips every item of the same `cyberwareType` in the area (Cyberdeck/Sandevistan/Berserk; MantisBlades/NanoWires/ProjectileLauncher/StrongArms) | `EquipmentSystemPlayerData.EquipItem` |
| OS exclusivity | All OS items share placement slot `AttachmentSlots.SystemReplacementCW`; activation uses the single active OS item | OS item records, `PlayerPuppet.ActivateIconicCyberware` |
| Unequip | Item stays in the inventory; slot, attachment, GLPs removed; skipped for tag `UnequipBlocked` unless forced; public `UnequipRequest {areaType, slotIndex, force}` | `UnequipItem`, `UnequipRequest` |
| Ripperdoc gate | UI-only: the hub Cyberware tab is the same `RipperDocGameController` with `m_screen = Inventory`; `OnSlotClick` returns early there **and** later needs `m_isActivePanel`, which only the vendor hub sets (v0.1.1 finding). Equip itself is a plain `EquipRequest` | `RipperDocGameController.OnSlotClick`, `OnVendorHubMenuChanged`, `EquipCyberware` |
| Berserk | Needs `BerserkCharge` pool at 100 %, applies `BerserkPlayerBuff`, drains the pool | `CyberwareAction.UseBerserk` |
| Overclock | Needs cyberdeck, `CanUseOverclock`, perk `Intelligence_Central_Milestone_3` level 3, pool `CyberdeckOverclock` at max; `TryToCycleOverclockedState` **toggles**. While active, missing RAM is paid with HP (`OverclockedStateHealthCost` x missing RAM, never to 0) | `QuickHackableHelper` |
| Healing pool | MaxDoc, Bounce Back and Blood Pump share **one** pool `HealingItemsCharges` (2 charges x 28 points, 28 s per charge base); items are never consumed (quantity 99899) | `player_base_stats.tweak`, `UseHealChargeAction` |
| Healing cancel | Every use runs `RemoveStatusEffectsEffector` for tags `InhalerBuff` + `InjectorBuff`: a MaxDoc cancels a running Bounce Back or Blood Pump regen. `UseBloodPump` inherits it | `item_actions.tweak`, `cyberware_actions.tweak` |
| Heal values | Come from OnEquip stats of the item in the healing hotkey; regen reads `InjectorBaseOverTheTimeHealing` live, so swapping the item changes or zeroes a running regen [inferred] | `inhalers.tweak`, `injectors.tweak`, `stat_buffs.tweak` |
| Blood Pump | Cyberware (`Cyb_HealingAbility`). With no healing item in the hotkey: max charges -1 and it supplies its own heal values | `cardiovascular_system_general.tweak` |
| Regen slot | Health has one Regeneration modifier; any regen effect ending resets it to base regen, cutting a parallel regen short | `ModifyStatPoolModifierEffector.RevertPoolModifier` |
| Hotkeys | DPAD_UP healing (one item), RB grenade/launcher/ability, LBRB OS; grenades share pool `GrenadesCharges`; vanilla cycles grenades only in the radial wheel | `HotkeyManager.GetScope`, `CyclableRadialSlot` |

## 2. Prior art and reuse decision

Licenses from GitHub `LICENSE` files; Nexus permissions are not machine-readable. No checked mod forbids AI use.

| Mod | Covers | 2.5x | Source / license | Settings UI | Decision |
| --- | --- | --- | --- | --- | --- |
| Cyberware-EX (Nexus 9429, psiberx) | 2, 4, 5 | 1.7.2, 2026-12; method names verified in 2.51 | GitHub psiberx/cp2077-cyberware-ex, **MIT** | none: compile-time config modules + console | **Soft dependency** for 2, 4, 5; configure it from our Mod Settings (see 3.2). Forking allowed but rejected: 20+ `@replaceMethod`s and attachment-slot plumbing we would have to maintain |
| Custom Quickslots (3096) | 6 | 5.9.0, 2026-11 | no source; permissions require the author's consent for modification, forks and AI-assisted work | Native Settings UI (CET) | **Not consulted (permissions)** from v0.1.7 on: no files, code, screenshots or detailed descriptions read; the 0.1.7 quickslots are designed from the 2.51 scripts and assets only. **Own design** |
| Switchable Extra Quickslots (28721), Straight Edged Quickslots (34465), Easy Quickslots (39178), Straight Edged Controls (33044) | 6 | 2.5 | no source | config framework / CET / Mod Settings | Study only (UX ideas: scroll-cycling, charge display) |
| Healing Item Instant Heal Fix + Stackable Regeneration (30323), Contextual Heal (34482), Immersive Healing (26281), Healing (30290) | 6 healing | 2026 | no source | none / Mod Settings / CET | Study only; confirms swap breaks regen. None gives separate cooldowns |
| Enhanced Cyberware Capacity (15297/30514), Infinite Cyberware Capacity (36273), Max Cyberware Capacity (35881) | 1 | 2025-26 | no source | CET / Mod Settings / none | Study only; **own** (planned Netwatch design, two runtime modifiers) |
| Cyberarm Switcher (36207), Cyberarm Cycle (5657), SimpleArmSwapper (GitHub oitenk, **MIT**) | 5 | 2.5 / unverified / 2.5 | no source / no source / MIT | Mod Settings / keys / none | Not needed with Cyberware-EX; SimpleArmSwapper is the fork fallback |
| Cyberware-Ex OS Hotkeys (34727), cyberware-ae-dual-os (GitHub, **MIT**), Cyberware-AE (35708) | 4 | 2.5 | no source / MIT / derived from CWEX | CET / none / Mod Settings | Study only; Cyberware-AE competes with Cyberware-EX (install only one) |
| Ripperdeck (GitHub psiberx, **MIT**) | 3 | 2022, outdated | MIT, CET Lua | CET ImGui | Study only; **own** for 3 |
| (none found) | 7 | | | | **Own** |

## 3. Per-feature approach

### 3.1 Capacity (feature 1)
Own, as planned for Netwatch Bypass: no saved data. On player attach and on every settings change, remove and re-add
two **non-saved** `Humanity` modifiers: constant `S - P - 21` and combined `Level x (P - 3)` (S = capacity at level 1,
P = per level; vanilla 24/3 gives zero), plus a constant `bonus`. Static TweakXL YAML raises
`BaseStats.Humanity.max` 450 -> 2000 (vanilla-neutral: vanilla cannot reach 450). `@wrapMethod
RipperDocGameController.GetMaxCapacityPossible` returns max(vanilla, current `Humanity`) so the bar does not overflow.
Shards, perks and the booster keep stacking on top. Lowering capacity below the installed total: vanilla
over-allocation rules apply (new installs blocked) [unverified in game].

### 3.2 Slots (feature 2), OS combo (4), arms combo (5)
With Cyberware-EX installed (`@if(ModuleExists("CyberwareEx"))`), we ship its documented extension modules:
`CyberwareEx.OverrideMode` and `CyberwareEx.Customization` (`UserConfig`: per-area maxima = CWEX defaults: OS 4,
Arms/Hands/Legs 4, Eyes 5, others 6; `CombinedAbilityMode` false). Override mode stores the slot count per save in the
saved `equipSlots` array and handles attachment slots, `placementSlots`, OS activation routing (tap = Sandevistan,
while blocking = Berserk, hold = Overclock) and launcher on the grenade key + melee arm on the weapon wheel.
Cyberpsycho only sets the **target count** per area from Mod Settings:

- Raise: `CyberwareEx.UpgradeSlot(game, area, target - current)` (free).
- Lower: own logic below, not CWEX `ResetSlot` (bug by reading: it skips the first extra slot and indexes one past
  the end).
- Features 4/5 are "OS slots >= 3" and "Arms slots >= 2"; the one-per-`cyberwareType` rule still forbids two decks or
  two launchers.
- Without Cyberware-EX the Slots/Abilities categories show a notice and do nothing.

### 3.3 Slot reduction -> unequip to inventory
Runs on settings change, player attach (after load) and ripperdoc open; never in combat (deferred until combat ends).

1. Per area: `target = clamp(setting, vanillaCount, cwexMax)`; `current = ArraySize(equipSlots)`.
2. For `i` from `current - 1` down to `target`: if `equipSlots[i].itemID` is valid, call an `@addMethod` helper on
   `EquipmentSystemPlayerData` that runs vanilla `UnequipItem(areaIndex, i, false)` (same path as the ripperdoc
   unequip; the item stays in the inventory, stats/GLPs/attachments removed, arms/OS hotkeys refreshed).
3. If the slot is still occupied (tag `UnequipBlocked`, quest lock), **stop shrinking at i + 1** and show a
   notification; never drop an item from the array while it is equipped (no orphans).
4. `ArrayResize(equipSlots, newCount)`; refresh UI blackboards (`UpdateUIBBAreaChanged`).
5. Notify: "Cyberpsycho: N cyberware moved to the inventory (<area>)". Freed capacity follows automatically.

Uninstall: set all counts to vanilla first (extra saved slots are not trimmed by vanilla). Since v0.1.1 the slot
repair (option "Repair cyberware slots") does this, also without Cyberware-EX; see the v0.1.1 notes.

### 3.4 Equip anywhere (feature 3)
`@wrapMethod RipperDocGameController.OnSlotClick`: if the toggle is on, `m_screen == Inventory` and the clicked item is
the player's: set `m_screen = Ripperdoc`, call `wrappedMethod`, restore `m_screen`. Same for the unequip action. Add
the "Equip/Unequip" button hints in `SetButtonHintsHover` (wrap). Vendor/upgrade/disassemble actions stay blocked (no
vendor in that screen). Option "also in combat" (default off; the hub pauses the game anyway). Capacity, level and
perk requirements stay vanilla. [unverified: refresh of the minigrid after equip in inventory mode]

### 3.5 Quickslots (feature 6)
Own. Input Loader XML declares actions `CyberpsychoQS1..12` in the on-foot contexts; each has a Mod Settings
`EInputKey` field (the `overridableUI` mechanism). A `ScriptableSystem` handles them:

- **Healing slot** (MaxDoc / Bounce Back / Blood Pump): find the best owned quality of that type, assign it to the
  vanilla DPAD_UP hotkey (`HotkeyAssignmentRequest`), send `RequestConsumable` (same checks as the PSM: not in focus
  mode, no choice hub, not restricted, charges > 0), then restore the previous item after the action ends.
- **Grenade slot**: tap = next owned grenade type into the RB hotkey, hold = previous; throwing stays on the vanilla
  key (script cannot press it). A toast names the new grenade.
- **Assigned slot**: hover an item in the backpack and press the slot key (`@wrapMethod` on the backpack hover
  handler); stored per save; use = assign to the matching vanilla hotkey and request it.
- HUD: v1 uses toasts only; a slot strip (Codeware ink) is phase 2.

### 3.6 Healing parallelism verdict
Vanilla: **they block each other** in three ways: shared charges, explicit cancel on use, and swap-dependent heal
values. Making them parallel is possible with these switches:

| Fix | How | Feasibility |
| --- | --- | --- |
| No cancel | `ScriptableTweak` strips `RemoveStatusEffectsEffector` from every `UseHealCharge` action record (inline item actions + `CyberwareAction.UseBloodPump*`); needs a restart | High |
| Regen survives swaps | While a regen buff runs and the hotkey item does not supply `InjectorBaseOverTheTimeHealing`, add a runtime modifier with the value snapshotted at use; remove it when the buff ends or the item returns | Medium [prototype] |
| Two regens overlap | `@wrapMethod ModifyStatPoolModifierEffector.RevertPoolModifier`: if another `InjectorBuff` is still active, re-apply its regen record instead of the base regen | Medium |
| No Blood Pump charge loss on swap | While our slot temporarily puts Blood Pump in the hotkey, add +1 `HealingItemMaxCharges` | Medium [pool clamp unverified] |
| Separate cooldowns | Own per-item charge counters (saved) + refund of the shared pool after each use; own HUD needed | Low-medium, phase 2 |

## 4. Auto-activation (feature 7)

A `ScriptableSystem` listens to Health and Memory (`ScriptStatPoolsListener`) and the combat state; it evaluates at
most every 0.25 s. Common guards: alive, `IsInCombat()`, not mounted, no scene/vehicle restriction tags, not in a
menu, no takedown/finisher, ability equipped (any OS slot). Activation uses the vanilla paths:
`ItemActionsHelper.UseItem(player, berserkItem)` and `QuickHackableHelper.TryToCycleOverclockedState` (called only when
`!IsOverclockedStateActive` and the pool is full, because it toggles).

Hysteresis per trigger: **Armed -> Fired -> Cooling** (min interval) **-> Armed** only after the re-arm condition holds
(health back above the re-arm value, or combat ended). One activation per arming; manual use also disarms.

- **Berserk:** fire when health <= X % (default 30) and `BerserkCharge` = 100 % and no Berserk buff; re-arm at >= X + 20 %.
- **Overclock suggestions** (Overclock costs HP, so low health is the wrong trigger):
  1. **RAM-starved:** RAM <= 20 % and health >= 60 %; re-arm at RAM >= 50 %.
  2. **On a denied quickhack:** when an upload fails for lack of RAM, overclock and let the player retry (closest to
     intent) [hook point to find in the quickhack wheel].
  3. **Crowd:** RAM <= 40 % with >= N (default 3) hostiles in combat [hostile count source to verify].
  4. **Safety cancel:** end Overclock when health drops below 25 % (protects against health payments).
  5. **Never during Berserk** (option): Berserk players rarely hack; avoids surprise HP costs.

## 5. Mod Settings (mod "Cyberpsycho")

Defaults are vanilla except where the owner's request implies otherwise (marked *).

| Category | Field | Type | Range | Default |
| --- | --- | --- | --- | --- |
| Capacity | `capacityEnabled` | bool | | false |
| Capacity | `capacityAtLevel1` | int | 0 .. 2000 | 24 |
| Capacity | `capacityPerLevel` | float | 0 .. 20, step 0.5 | 3 |
| Capacity | `capacityBonus` | int | 0 .. 2000; description warns that totals above 450 exceed the vanilla engine cap | 0 |
| Slots | `slotsEnabled` | bool (needs Cyberware-EX) | | false (was true * until 0.2.14, #95) |
| Slots | `slotsOS`, `slotsArms` | int | 1 .. 4 | 1, 1 (were 3 *, 2 * until 0.2.14, #95: now vanilla; turning slots on starts from vanilla counts) |
| Slots | `slotsFrontal`, `slotsCardio`, `slotsNervous`, `slotsIntegumentary`, `slotsSkeleton` | int | 3 .. 6 | 3 |
| Slots | `slotsImmune` / `slotsEyes` | int | 2 .. 6 / 1 .. 4 (v0.1.2: drawn slots, mask slot not counted); both removed: immune never had one, eyes since v0.1.3 | 2 / 1 |
| Slots | `slotsHands` / `slotsLegs` | int | 2 .. 4 / 1 .. 4 | 2 / 1 |
| Ripperdoc | `equipAnywhere` / `equipAnywhereInCombat` | bool | | false / false |
| Quickslots | `quickslotsEnabled` | bool | | true * |
| Quickslots | `quickslotCount` | int | 8 .. 12 | 8 * |
| Quickslots | `slot1..12Content` | enum {Empty, MaxDoc, BounceBack, BloodPump, Grenades, Assigned} | | MaxDoc, BounceBack, BloodPump, Grenades, rest Assigned * |
| Quickslots | `slot1..12Key` | EInputKey | | to decide (see open questions) |
| Quickslots | `grenadeHoldCyclesBack` / `quickslotToasts` | bool | | true / true |
| Healing | `healNoCancel` (restart) | bool | | true * |
| Healing | `healKeepRegenOnSwap` / `healStackRegen` / `healRestorePrevious` | bool | | true * / true * / true |
| Healing | `healChargeModel` | enum {Shared, PerItem} (PerItem phase 2) | | Shared |
| Auto Berserk | `autoBerserk` | bool | | false |
| Auto Berserk | `berserkHealthBelow` / `berserkRearmAbove` | int % | 5 .. 90 / threshold+5 .. 100 | 30 / 50 |
| Auto Berserk | `berserkMinInterval` | float s | 0 .. 120 | 10 |
| Auto Overclock | `autoOverclock` | bool | | false |
| Auto Overclock | `overclockTrigger` | enum {RamLow, DeniedHack, Both} | | Both |
| Auto Overclock | `overclockRamBelow` / `overclockRearmRamAbove` | int % | 0 .. 100 | 20 / 50 |
| Auto Overclock | `overclockMinHealth` / `overclockCancelBelowHealth` | int % | 0 .. 100 | 60 / 25 |
| Auto Overclock | `overclockMinInterval` / `overclockNotDuringBerserk` | float s / bool | 0 .. 120 | 15 / true |
| Screen effects (v0.1.8) | `screenFxOverclock` / `screenFxBerserk` | enum {Vanilla, Short, Off} (no % possible, see v0.1.8 notes) | | Vanilla |
| Screen effects (v0.1.8) | `screenFxSandevistan` | enum {Vanilla, Off} | | Vanilla |
| Debug | `debugLog` | bool | | false |

## 6. Capacity coordination with Netwatch Bypass (#16)

Decided by the owner: **capacity lives in Cyberpsycho**, capacity **shards stay in Netwatch Bypass** (per-type drop
switch). Contract:

- Cyberpsycho owns every runtime `Humanity` modifier and the 450 cap raise. Netwatch drops its capacity settings
  (`capacityEnabled`, `capacityAtLevel1`, `capacityPerLevel`, `raiseCapacityCap`) and its capacity script file
  (already self-contained by design). Its DESIGN.md needs that update (separate change).
- Netwatch's shard switch only edits loot tables; learned shards keep their saved +2..+6 modifiers, which simply add
  to Cyberpsycho's formula. No shared state, no load-order dependency.
- If Netwatch perk toggles remove capacity perks (Edgerunner, `Tech_Central_Perk_2_2`), capacity follows vanilla stats.

## 7. Compatibility with the project's mods

- **SSF:** wraps ripperdoc/backpack data views (`RipperdocInventoryController`, `ScriptableDataView`); we wrap
  `RipperDocGameController.OnSlotClick`/hints and the backpack hover handler. Both `@wrapMethod`, no overlap.
- **loot-and-crafting:** auto-disassembly reacts to items being **added**; unequipping does not add an item, so
  unequipped cyberware is safe [inferred]. Hidden healing recipes do not affect quickslots (best owned quality).
- **better-hacking:** no shared hooks; auto-Overclock only reads RAM. Cost changes there just move our thresholds.
- **Cyberware-EX** replaces `AssignItemToHotkey`, `ActivateIconicCyberware`, `UpdateArmSlot` and others: we only
  call public paths and never replace them.

## 8. Dependencies

| Dependency | Minimum | Why |
| --- | --- | --- |
| RED4ext | 1.31.1 | frameworks |
| redscript | 1.0.5 | scripts |
| Mod Settings | 0.2.38 (needs ArchiveXL 1.28+) | settings + keybind fields |
| ArchiveXL | 1.28.13 | Mod Settings |
| TweakXL | 1.12.2 | cap raise, heal-cancel strip, CWEX |
| Input Loader | 0.2.6 | quickslot actions |
| Codeware | 1.21.6 | CWEX requirement; later the HUD strip |
| Cyberware-EX | 1.7.2 (soft) | features 2, 4, 5 |

## 9. Feasibility

| Feature | Verdict |
| --- | --- |
| 1 Capacity | **High** (modifiers + static cap raise) |
| 2 Slots | **High** with Cyberware-EX; own reduction logic; own implementation without CWEX would be low (attachment slots, UI) |
| 3 Equip anywhere | **High/medium** (one UI gate; refresh in inventory mode to check) |
| 4 Deck + Sandevistan + Berserk | **High** via CWEX (OS slots >= 3) |
| 5 Launcher + melee arm | **High** via CWEX (Arms slots >= 2) |
| 6 Quickslots | **Medium** (programmatic `RequestConsumable` outside the PSM input path to prototype); grenade cycling high |
| 6 Healing parallel | No cancel **high**; regen on swap **medium**; separate cooldowns **low-medium** (phase 2) |
| 7 Auto-activation | **High** logic, **medium** tuning |

## 10. Test plan

1. Defaults on a vanilla save without CWEX: nothing changes except quickslots and healing (diff stats and slots).
2. Capacity: 24/3/0 = vanilla; 100/5 at level 30; 600 total (cap above 450, bar); lower below installed; uninstall.
3. Slots: raise each area to max, fill, lower by 2 with items in the removed slots: items in the inventory, stats
   gone, capacity freed; an `UnequipBlocked` item stops the shrink; save/reload keeps counts; CWEX missing -> notice.
4. OS: deck + Sandevistan + Berserk installed; tap/block/hold routing; quickhacks still work.
5. Arms: launcher on the grenade key + blades on the wheel; unequip either.
6. Equip anywhere: hub Cyberware tab equip/unequip/swap; vendor actions blocked; toggle off restores the warning.
7. Quickslots: 8 keys; each healing item from its key with the others in the hotkey; grenade cycle with 0/1/many
   types; restore the previous healing item.
8. Healing: MaxDoc during Bounce Back (regen continues, HP log), Blood Pump + Bounce Back overlap, charges never
   lost on swap; restart-needed toggle documented.
9. Auto: Berserk at 30 % once per arming; no fire out of combat, in vehicles, in scenes; Overclock RAM trigger,
   denied-hack trigger, safety cancel; no toggling off an active Overclock.
10. Compatibility: with SSF, loot-and-crafting, better-hacking, Netwatch Bypass (capacity removed there).

## 11. Risks

- CWEX is a large `@replaceMethod` mod: other mods replacing the same methods break it; installing CWEX add-on
  configs clashes with our `CyberwareEx.Customization` module (compile error). Document "do not install CWEX
  config add-ons".
- CWEX updates may change `UpgradeSlot`/override internals; pin the tested version and check on each patch.
- Removing the heal cancel is a TweakDB change (restart to toggle).
- Programmatic consumable use bypasses parts of the PSM; animation or restriction edge cases [prototype].
- Values above 450 capacity are untested by the engine (UI, overflow).
- Extra saved slots stay in saves after uninstall unless counts are reset first.

## 12. Open questions for the owner

1. Slots: sliders only, or keep CWEX's ripperdoc slot purchase as well (then sliders set only a floor)?
2. Default OS 3 / Arms 2 when CWEX is present: OK, or start at vanilla 1/1?
3. Quickslot keys: keyboard defaults (F1..F8? numpad?) and gamepad support (modifier + D-pad chords)?
4. Healing: is "no cancel + regen survives swaps" enough, or are fully separate cooldowns per item (phase 2, own HUD)
   wanted?
5. Overclock triggers: which of the five suggestions; is auto-cancel on low health wanted?
6. Should equip-anywhere require something (cost, cooldown, out of combat) for balance?
7. Report the CWEX `ResetSlot` off-by-one upstream (psiberx)?

## Decisions (2026-12-12)

1. **Slots:** sliders in Mod Settings. Defaults **OS 3, Arms 2**, all other body parts vanilla. Reducing a slot unequips
   the item to the inventory. No buying of slots.
2. **Capacity** lives here (moved from Netwatch Bypass #16) and may exceed the engine's 450 cap (with a warning).
3. **Healing, all in v1:** no mutual cancel, a running regen survives swapping items, **and separate charges/cooldowns
   per healing item** (MaxDoc, Bounce Back, Blood Pump). Balance values configurable.
4. **Overclock auto-triggers:** each a separate toggle with thresholds. **On by default:** "quickhack failed for lack
   of RAM", "RAM ≤ 20 % while health ≥ 60 %". **Available, off by default:** "low RAM + ≥ 3 enemies", "auto-cancel
   below 25 % health". Overclock never auto-starts during Berserk. Berserk triggers as designed, each a toggle.
   Sandevistan stays manual.
5. **Insta-swap:** free anywhere, but **blocked in combat**.
6. Quickslots: our own implementation (Custom Quickslots has no source or license and uses a CET overlay). Keyboard
   in v1, with keys in Mod Settings.

## Implementation notes (v0.1.0)

Built 2026-12-12 against the 2.51 script bundle and the REDmod TweakDB sources. Compiles with redscript-cli 0.5.32
(what the game runs) and 1.0.5 (`compile`, `--runtime-compatible`, `lint -L pedantic`: 0 warnings, 0 errors in the
mod) against TweakXL 1.13.0 scripts, with and without Mod Settings (CI build `338315a`, `module.reds` + native class
block). With Cyberware-EX (main branch `b40b531` = 1.7.2, source only) + Codeware 1.22.0: 0.5.32 builds the whole set;
1.0.5 reports only the 25 known standalone errors inside Codeware's own scripts, none in Cyberware-EX or this mod. All
TweakDB records, flats and tags the code names exist in the REDmod sources. Nothing is tested in the game.

Files (`r6/scripts/Cyberpsycho/`): `Settings.reds` (Mod Settings page), `System.reds` (`CyberpsychoSystem`: settings,
player ready, 0.25 s tick), `Logic.reds` (pure logic, mirrored by `tests/cp_ref.py`), `Capacity.reds`, `Slots.reds`,
`Anywhere.reds`, `Abilities.reds`, `Quickslots.reds`, `Healing.reds`, `Auto.reds`, `Log.reds`,
`CyberwareEx.OverrideMode.reds` (empty module switch); `r6/tweaks/Cyberpsycho/capacity.yaml`;
`r6/input/cyberpsycho.xml`. No `@replaceMethod`; no code from Cyberware-EX is included (no third-party notice
needed).

Where the code deviates from the design above, and why:

1. **Capacity:** cap raised to 10000 (the cap of the helper stats `AllocationStat`), not 2000, so the slider maxima
   (2000 + 59 x 20 + 2000 + vanilla extras) fit. Vanilla reads `BaseStats.Humanity.max` only for the shard pickup
   message (`PlayerPuppet`), so the raise has no other script effect.
2. **Slots:** only the override-mode module is shipped (`CyberwareEx.OverrideMode`), not `CyberwareEx.Customization`
   (the default maxima equal Cyberware-EX's; shipping `UserConfig` would clash with user add-ons). No immune-system
   slider (Cyberware-EX has no override for it). Raise = `CyberwareEx.UpgradeSlot` (free); lower =
   `CPLogic.ShrinkSize` + an `@addMethod` on `EquipmentSystemPlayerData` that runs the vanilla private `UnequipItem`
   from the top down (twice per slot: a launcher in the grenade hotkey is only released from the hotkey on the first
   call) and cuts the array only above the last slot still in use. Applied on player ready and settings change,
   deferred by the tick while in combat (not on ripperdoc open). Disabled = no changes (uninstall: sliders to minimum).
3. **No buying of slots (decision 1):** redscript rejects `@wrapMethod` on Cyberware-EX's classes
   (`INVALID_ANN_USE`: "modify a user-defined symbol"), and a compiled game-layout bundle shows Cyberware-EX's wrap of
   `RipperDocGameController.OnPreviewCyberwareClick` outside ours (it calls ours first, then checks the screen mode).
   So for `drop_item` / `disassemble_item` in the default ripperdoc view we set `m_screen = Inventory` and restore it
   one frame later through a queued event; Cyberware-EX's check fails and no money is taken. Its hints still show.
4. **Insta-swap:** default on (decision 5), no "also in combat" option. `OnSlotClick` is wrapped for click/tap/
   `unequip_item` only; `SetButtonHintsHover` adds Equip/Unequip hints.
5. **Quickslots:** eight fixed slots (F1-F4, F6-F8, F10) in context `Combat` (included by Exploration, Aiming,
   Vision). Contents are healing items, grenade cycle, Sandevistan, Berserk, Overclock and Projectile Launcher (the
   OS keys make the three-OS loadout usable). The "assigned item" slot (hover in the backpack) and a HUD strip are
   deferred. Healing slots: assign to DPAD_UP, then the same `EquipmentSystemWeaponManipulationRequest`
   (`RequestConsumable`) the loot "use" path sends, after repeating the PSM's checks (hotkey restriction, scene tier
   3..5, focus mode, carrying, choice hubs) and a charge check (this path bypasses `IsUsingConsumableRestricted`, and
   MaxDoc/Bounce Back actions have no charge prereq). The previous hotkey item is restored 1 s after the use (4 s
   timeout) if the hotkey still holds the used item.
6. **No mutual cancel:** not a TweakDB edit but a wrap of `RemoveStatusEffectsEffector.ProcessAction` that skips the
   effector whose tags are exactly InhalerBuff + InjectorBuff for the player. Switchable at runtime, no restart.
7. **Regeneration survives swaps:** snapshot of `InjectorBaseOverTheTimeHealing` at use (MaxDoc/Bounce Back:
   `UseHealChargeAction.CompleteAction`; Blood Pump: `UseAction.StartAction`, item type `Cyb_HealingAbility`); while
   a status effect with tag InjectorBuff runs, a non-saved additive modifier tops the stat up (tick + on every
   DPAD_UP assignment). Whether the native pool modifier reads the stat live is still unverified; if it reads once,
   the top-up is harmless.
8. **Overlapping regenerations:** wraps `ModifyStatPoolModifierEffector.ActionOn` / `RevertPoolModifier` and keeps a
   list of the player's active Health/Regeneration effectors; on revert, the newest remaining one's `m_recordId` is
   re-applied instead of the base regeneration.
9. **Separate charges (decision 3, in v1):** own counters per item (float charges, recharge per second), saved as
   quest facts `cyberpsycho_heal_charges_0..2` (thousandths; written on use and in 0.05 steps) plus
   `cyberpsycho_heal_init`. The vanilla pool `HealingItemsCharges` is set to the hotkey item's charges every tick and
   on hotkey change (`CPLogic.PoolValue`), so the vanilla gate and HUD follow the item. Default mode is Per item.
10. **Auto triggers:** Overclock RAM triggers and Berserk run only in combat; denied-hack trigger hooks
    `QuickhacksListGameController.ApplyQuickHack(shouldUseUI)` returning false with `m_actionState == OutOfMemory`.
    Crowd size = `UI_Stealth.numberOfCombatants`. Auto-cancel also ends a manual Overclock. Overclock never starts on
    its own during Berserk (decision 4, not an option).
11. **redscript 0.5.32 compatibility:** no `continue`, no field initializers with negative constants
    (`INVALID_CONSTANT` in 1.0.5 too), wraps of mod classes avoided.

Still to verify in the game: see README "Known limits" and the test plan in section 10.

Upstream report for Cyberware-EX `OverrideManager.ResetSlot` (open question 7), repro to confirm in game first:
Cyberware-EX only (override config), upgrade the OS to 3 slots at a ripperdoc, put cyberware into slots 2 and 3
(indices 1 and 2), then "Reset": expected both items in the inventory; by reading, the item in index 1 is skipped
(the loop starts at `defaultSlots + 1`) and index 3 (= `currentSlots`) is read out of bounds before `ArrayResize`, so
the first extra item is cut off the array while still equipped.

## Implementation notes (v0.1.1)

Prompted by the first in-game test (issue #17): saves that had Cyberware-EX in an earlier session, Cyberware-EX not
installed now. Symptoms: extra slots visible but unusable; equipping in the inventory still blocked; equipping through
the mod (quickslot abilities) failing. Verified by reading the 2.51 scripts and the Cyberware-EX source; not yet
tested in the game.

**Causes.**

1. **Orphan slots.** `SEquipSlot` saves only `itemID`; `slotID`, `unlockPrereq` and `visibleWhenLocked` are rebuilt
   from the area record on load (`InitializeEquipSlotsFromRecords`), which touches only the first N entries. Entries
   added by Cyberware-EX's override mode survive as orphans: no slot record, and their items' placement slots are the
   vanilla ones again (Cyberware-EX's extra attachment slots, created at runtime by a `ScriptableTweak`, no longer
   exist). `OnRestored` still applies the equip GLPs of every saved entry and puts every OS entry into the single
   `AttachmentSlots.SystemReplacementCW` (the last one wins). The vanilla `UnequipItem` clears a cyberware slot only
   if the item sits in its placement slot, so an orphan OS item can never be unequipped. The ripperdoc grid shows all
   entries (`GetNumberOfSlots(area, true)`) and may even pick an orphan as the target slot (`GetSlotToEquipe`).
   Cyberware-EX itself trims orphans on load only when it is installed without override mode (a wrap of
   `InitializeEquipSlotsFromRecords`); its separate reset add-on does the same.
2. **Insta-swap.** v0.1.0 switched `m_screen` to Ripperdoc around the vanilla `OnSlotClick`. That skips the first gate,
   but the handler then returns at `!this.m_isActivePanel`: the flag is set only by `OnVendorHubMenuChanged` (ripperdoc
   hub); in the inventory it is always false. So the click did nothing. The "ripperdoc needed" banner itself only
   appears when the wrap did not switch the mode (option off, in combat, settings not ready); v0.1.1 logs that reason
   with Debug log on. Also, vanilla calls `SetButtonHintsHover` only outside the inventory screen, so
   the v0.1.0 hint wrap never showed anything there.
3. **Quickslot abilities** looked for OS items in all saved entries and could pick an inactive orphan.

**Changes.**

1. **Slot pass** (`CPSlots.Run`, replaces `Apply`): `CPLogic.SlotPlan(repair, slidersOn, cwex)` = 0 nothing,
   1 vanilla counts, 2 slider values; "Vanilla counts" wins over the sliders, "Current settings" without
   Cyberware-EX (or with the sliders off) means vanilla. Target per area = `CPLogic.PlanTarget` (record count from
   TweakDB; never 0). Areas: the ten slider areas plus the immune system. Raising only with plan 2 and Cyberware-EX.
2. **Shrink** (`CyberpsychoShrinkArea`): `CPLogic.ShrinkSize` as before; from the top: vanilla `UnequipItem` (twice,
   launcher), then `CyberpsychoDetachSlot` if the entry still holds an item that is not `UnequipBlocked`: remove it from
   its placement slot only if it really sits there, remove slot GLPs (if the entry has a slot record) and equip GLPs,
   clear its hotkey, empty the entry, remove parts of constructed cyberware, UI blackboard update (no second
   `OnItemRemovedFromEquipmentSlot`: the vanilla call already sent it). Then `ArrayResize`. After a shrink
   (`CyberpsychoAfterShrink`): clamp the saved `activeIndex`; OS: re-attach a remaining item whose placement slot is
   empty; if anything was unequipped, re-apply the equip GLPs of the remaining items (removing a package by id also
   removes it for an identical item that stays; same idea as Cyberware-EX's unequip wrap); OS: `TryFillCyberwareHotkey`;
   blackboard update. Locked items stay and are counted (`CPLogic.BlockedAbove`). Results go to `CPLog` (always, one
   line per changed area plus a summary) and a toast with the counts.
3. **Mod Settings UX:** enum `slotRepair` {Off, Vanilla, CurrentSettings}, default Off, own category "Cyberware slot
   repair (old saves)". A persistent, idempotent mode instead of a button: no value is ever written back (issue #20
   lesson), and a clean save makes the pass a no-op (only a debug line). When: on player ready and after every settings
   change, only through the 0.25 s tick when `CPLogic.SlotWorkAllowed` holds (player attached, not in combat,
   `UI_System.IsInMenu` false, 3 s after player ready); guarded against re-entrancy. The Mod Settings callback now
   only sets the pending flag for slots (capacity, quickslots and healing are applied as before) and has its own
   re-entrancy guard.
4. **Insta-swap** (`Anywhere.reds`): in the inventory screen, click/tap (equip) and `unequip_item` no longer run the
   vanilla handler; the wrap calls the controller's private `EquipCyberware` / `UnequipCyberware` (the ripperdoc's own
   request path, requirements and capacity checks included) with `m_hoverArea` set to the item's area. Same guards as
   vanilla: owned item only, `m_hasEquipEventTriggered`, eyes and tutorial unequip notifications. Refused (toast) when
   the target slot is an orphan. Hints are added in an `OnSlotHover` wrap. Refusals are logged with the reason.
   Upgrade arrow (0.3.10, issue #159): `CyberpsychoCellArrow` stops the looping `itemDisplay_upgrade` after each draw
   (`SetUpgradableCyberware(false)`), inventory screen only, option on (insta-swap does not matter); `CanUpgradeCyberware` untouched.
5. **Index safety:** `CPSlots.UsableCount` / `CPLogic.UsableSlots` limit reads to the record count without
   Cyberware-EX (`CPAbilities.FindEquipped`); `CPSlots.IsOrphan` for the insta-swap target; every array access in the
   slot code checks the area index. Without repair, nothing writes to orphan entries.
6. The Cyberware-EX purchase block now applies whenever the slot plan is not 0.

Compile: redscript 0.5.32 0 errors (mod alone; with the other project mods (SSF excluded: unrelated work in progress) + Codeware 1.22.0, ArchiveXL 1.29.0, TweakXL
1.13.0, Mod Settings 0.2.38; and the same plus Cyberware-EX main `b40b531`). redscript 1.0.5: 0 errors in this mod
alone (and `lint -L pedantic`: 0 warnings), with the framework set (Mod Settings via `module.reds` + its native class
block) and with Cyberware-EX; the remaining errors are Codeware's known 25 and files of other mods/Cyberware-EX.

### In-game test checklist (v0.1.1)

1. **Old save, no Cyberware-EX, repair Off:** the Cyberware screen still shows the extra slots; quickslot Sandevistan /
   Berserk use the vanilla OS item; no crash or log spam; insta-swap refuses an orphan target with a message.
2. **Repair = Vanilla counts:** close the menu, wait 3 s out of combat: toast with removed slots and moved cyberware;
   the log file lists each body part. Check: slot counts vanilla; the moved items are in the backpack (not lost);
   capacity bar and stats drop accordingly (compare armor/stats before and after); the remaining OS item works
   (hotkey, ability); arms: melee arm and launcher still work if they stayed.
3. Save, reload: counts stay vanilla; with repair still on, a second pass reports nothing (debug line only).
4. Repair during combat or with the pause menu open: nothing happens until both end.
5. A quest-locked cyberware (if available) in an extra slot: kept, reported in the toast.
6. **Insta-swap:** inventory Cyberware tab, select a body part, click an owned item: it equips (sound, grid update,
   capacity bar); unequip key removes one; swapping into an occupied slot replaces the old item; Eyes unequip shows
   the vanilla block notice; hints Equip/Unequip appear on hover; in combat the click is refused with a message;
   option off restores the vanilla warning.
7. **With Cyberware-EX (override):** repair Off or Current settings applies the sliders (raise and lower); repair
   Vanilla counts shrinks to vanilla and blocks the ripperdoc slot purchase.
8. Debug log on: refusals and slot passes appear in the log file.

## Implementation notes (v0.1.2)

Prompted by the second in-game test (issue #17): Cyberware-EX 1.7.2 now installed, old save that used it before. The
owner reported screen counts Arms 3, Nervous 4, Legs 3, Face 1 against sliders 2 / 3 / 4 / 2, while the log showed
`slots: plan 2, nothing to repair`. And issue #23: the Mod Settings listener redid all apply work on every save of
any mod.

**Findings (Cyberware-EX source + 2.51 scripts + the 0.1.1 log).**

1. **No separate Cyberware-EX state.** In override mode Cyberware-EX stores nothing per save besides the slot array
   itself: `OverrideManager.GetOverrideState` computes `currentSlots = ArraySize(equipSlots)`, `defaultSlots` = the
   area record's slot count, `maxSlots` from `OverrideConfig.SlotOverrides()`; on load its replaced
   `InitializeEquipSlotsFromRecords` keeps `max(records, saved)` entries. The Cyberware screen's grid is
   `GetPlayerAreaItems` -> `GetRawEquippedItems` -> `GetNumberOfSlots(area, true)` = the same array size, minus
   widgets hidden by `UpdateLocked` (locked and not `visibleWhenLocked`). `CyberpsychoSlotCount` reads the same array
   (`m_equipAreaIndexCache` index = Cyberware-EX's linear search). So raise through `CyberwareEx.UpgradeSlot` plus our
   own shrink needs no state sync, and Cyberware-EX's `ResetSlot` (index bug, see v0.1.0 notes) stays unused.
2. **The log shows the pass working.** 17 s after the load: `ArmsCW 3 -> 2`, `NervousSystemCW 4 -> 3`,
   `LegsCW 3 -> 4`; every later pass: nothing to repair. The reported screen counts are exactly the pre-pass values,
   so the screenshot predates the pass (the pass waits for 3 s in the world with no menu open; a Cyberware screen
   opened earlier shows the old counts). `PlanTarget` never returned -1 for these areas (it does so only for a missing
   record); the maximum came from `OverrideConfig` (Arms 4, Legs 4, Nervous 6).
3. **Eyes: a real mismatch.** The eyes record has 2 slots; the second is the mask slot (unlock prereq on a quest fact,
   `visibleWhenLocked = false`). Cyberware-EX's `IsSlotLocked` wrap opens only `visibleWhenLocked` slots, so it stays
   hidden, and the slider (which counted array entries, min 2) showed one slot at "2".
4. **Main menu.** The log shows `OnMakePlayerVisibleAfterSpawn` for the main menu's puppet (level 1, capacity 24) in
   every game start: 0.1.1 applied capacity, registered quickslots and started its tick there.

**Changes.**

1. `CPLogic.PlanTarget(plan, record, setting, max, hidden)`: plan 2 = `ClampSlotTarget(setting + hidden, record,
   max)`; `CPSlots.HiddenCount` counts record slots with an unlock prereq and `visibleWhenLocked = false` (eyes: 1).
   Eyes slider 1 .. 4, default 1 (removed in v0.1.3). Plan 1 (vanilla counts) is unchanged.
2. `CPLogic.SlotAction(plan, target, current, backend)` (0 matches, 1 raise, 2 shrink, -1 left alone) drives the pass.
   One debug line per area: record, hidden, array, Cyberware-EX `current (default, max)` via one `OverrideManager`
   per pass (`CPSlotsBackend.Read`), drawn slots (`CyberpsychoVisibleCount`: unlocked or `visibleWhenLocked`, the
   grid's own test), setting, target, action. A disagreement between Cyberware-EX's count and ours is logged (should
   never happen). Raises are logged with `CPLog`; the toast counts added slots too. The maximum now comes from
   Cyberware-EX's override state (`isOverridable`), not a separate config read.
3. **Issue #23:** `CPSettings.Snapshot()` (all general values) and `SlotSnapshot()` (sliders, enabled, repair mode);
   a Python test checks that every field is in exactly one of them. `OnModSettingsChange` compares both with the last
   seen strings, stores them and sets `m_applyPending` / `m_slotsPending`; no other work, no Mod Settings writes. The
   tick runs `TryApplyGeneral` (capacity, quickslot listener, healing) and `TryApplySlots` (unchanged gate). The load
   path (`OnPlayerReady` -> `ApplyAll`) applies at once and records the snapshots, so the broadcast Mod Settings sends
   right after loading is skipped.
4. `OnPlayerReady` ignores the puppet with record `Character.Player_Puppet_Menu` (vanilla's own test in
   `InitialStateDecisions.ToUiContext`) and replacers (`CPLogic.IsGameplayPlayer`).

Compile: redscript 0.5.32: 0 errors and 0 warnings in this mod, alone and combined with all project mods (committed
copies of loot-and-crafting, ssf, better-hacking), Codeware 1.22.0, TweakXL 1.13.0, ArchiveXL 1.29.0, Mod Settings
0.2.38, Red File System, BreachSolverNative, each with and without Cyberware-EX 1.7.2. redscript 1.0.5: no diagnostic
in any project file in the same four sets; the remaining ones are in Codeware (26), Mod Settings `packed.reds` (23)
and Cyberware-EX (13). Python: 55 tests.

## Implementation notes (v0.1.3): no face slider

Owner decision (2026-12-13, issue #17): the face (eyes) area holds optics only, one optics item at a time
(`EquipItem` swaps items of the same `cyberwareType`), plus the quest-gated mask slot (record slot 2, unlock prereq,
`visibleWhenLocked = false`). Extra face slots are pointless, so there is no slider: the face always stays vanilla.

- `slotsEyes` is removed from `CPSettings` (and from `SlotSnapshot`). A value Mod Settings saved for it is ignored.
- `CPSlots.Setting(EyesCW)` returns 0, like the immune system. `PlanTarget` clamps `0 + hidden` up to the record
  count, so the target is always 2 (optics + mask). The face stays in `CPSlots.Areas()`, so the pass still sees it:
  array 2 = matches (nothing happens); array > 2 (0.1.2's slider or Cyberware-EX added slots) = shrink through
  `CyberpsychoShrinkArea` (vanilla unequip to the inventory, hand detach for orphans, `UnequipBlocked` kept and
  reported, array cut only above empty slots). The mask slot (index 1) is below the target and never touched.
- Runs only when the pass runs (plan 1 or 2: sliders on with Cyberware-EX, or the slot repair); with both off the
  mod does not touch slot counts at all, as before.
- Unverified: whether vanilla ever leaves a face array shorter than the record; then plan 2 would raise it back to
  the record count (the same rule the immune system has had since 0.1.0).

### In-game test checklist (v0.1.2)

1. Debug log on. Load the save, stay in the world about 5 s (no menu, no combat). The log has one
   `slots: <area> record ...` line per body part; for each, `array` equals the Cyberware-EX current count, and `drawn`
   equals the slider (eyes: one more array entry than drawn slots while the mask slot is locked).
2. Open the Cyberware screen: per body part the number of slots equals the slider.
3. Change one slider (e.g. Legs 4 -> 2) in the pause menu, close it: after about 3 s the log shows `shrink` for that
   area only and a toast; cyberware from the removed slots is in the backpack. Raise it again: `raise`, toast "added".
4. Save another mod's settings (any other mod page, Apply): the cyberpsycho log shows `settings saved, none of ours
   changed: skipped` and no `capacity:` or `slots:` lines follow.
5. Change a non-slot value (e.g. MaxDoc charges): `settings changed (general)`, then `applying changed settings` once
   the menu is closed; no slot pass.
6. Start the game to the main menu only: the log has `loaded v0.1.2` and at most `player ready ignored (main menu
   puppet or replacer)`, no `capacity:` or `quickslot listener` lines.

## Implementation notes (v0.1.6): compact Cyberware screen, faceplate slot

Issue #17, owner request 2026-12-13 (screenshot of the Cyberware-EX 1.7.2 screen plus a rough mockup). Compile-checked
(redscript 0.5.32: 0 errors; 1.0.5: only the known 48 errors in Codeware, Mod Settings and Cyberware-EX) and
unit-tested; **not seen in the game**.

### How the screen is built (2.51, `ripperdoc.inkwidget` via WolvenKit + decompiled scripts)

- One controller for both screens: `RipperDocGameController` (ripperdoc and the inventory's Cyberware tab).
  `OnInitialize` -> `PopulateCategories` (10 body parts, each with an anchor `inkCompoundRef` and an alignment) ->
  `SpawnMinigrids` -> per part `AsyncSpawnFromLocal(anchor, CWInventoryMiniGridLeft|Right)` ->
  `OnMinigridSpawned` (`SetTargetMargin` caches the anchor margin as the grid's home) -> `SetupData` ->
  `SpawnCommonSlotAsync` per slot -> `CyberwareInventoryMiniGrid.OnSlotSpawned`. When all 10 grids exist,
  `InitializeEquipmentMinigrids` plays each grid's intro (opacity + translation on its root).
- Anchors are children of the full-screen canvas `wrapper`, placed by margin (frontal cortex 1200,300; arms 1050,600;
  skeleton 900,900; nervous 1200,1200; integumentary 1200,1500; operating system 2250,300; face `OcularNew`
  2370,600; hands `handsAnchorNew` 2520,900; circulatory 2250,1200; legs 2250,1500). `paperDollWrapper` comes before
  the anchors (drawn below them); none of the doll widgets is interactive.
- Grid library items: `CWInventoryMiniGridLeft` (canvas 550x400, label right-aligned, slots grow to the left; used for
  frontal cortex, arms, skeleton, nervous, integumentary) and `CWInventoryMiniGridRight` (vertical panel, label left,
  slots grow right). Each holds one `inkUniformGrid` (`SetWrappingWidgetCount(n)` = one row). Label: Rajdhani
  Medium 50, upper case.
- Item list mode moves the chosen grid's anchor (`SetPosition_Animation`, `SetPosition`, `SetPositionImmediate`) to
  `MinigridTargetAnchor` and back (`ResetPosition` -> reversed animation or immediate).
- **Cyberware-EX does not lay the groups out.** Its extra slots only widen the rows; it moves the two meters outward
  (capacity margin.left 320 -> 240, armor margin.right 490 -> 370) and re-parents them after `paperDollWrapper` when
  their intro ends, and adds its version text. So the compact layout hooks vanilla and needs no ordering with it.
- Measured on the owner's screenshot (3853x2151 image = 0.9958 x ink units): slot pitch 228 (frame 192), row block
  256 high (label 60 + frames), a left grid's frames end 517 right of its origin, a right grid's start 23 right of it.
  Capacity meter incl. its value badge reaches x 609, the armor meter starts at x 3222 (with Cyberware-EX), y range
  about 330..1420. Silhouette: head 1893..2043, shoulders 1765..2178, elbows 1600..2343, hands 1472..2464, hips
  1758..2208, feet 1713..2208.

### Layout (`Layout.reds`, pure; mirrored in `tests/cp_ref.py`)

- Face slot 1 (optics) right of the head, the other drawn face slots (the faceplate) left of it, at y 220. Legs in one
  row at the bottom centre (y 1810), **behind** the body: the legs anchor is moved in front of `paperDollWrapper` in
  `wrapper`, so the doll draws over it (v0.1.9: by swapping with the widget before the doll, see below).
- Left of the body, top-down: frontal cortex, skeleton, nervous system; integumentary in row 4 (below the meter, may
  reach x 100: 7 slots). Right: operating system, hands, arms; circulatory in row 4 (to x 3730: 6 slots).
- Rows 0-3 have the vanilla inner edges (1717/1567/1417/1717 left, 2273/2393/2546/2273 right; row 0 moves out for the
  face blocks) and end at the meters, so they hold 3-5 slots. With 3 parts per side, one row per side is spare; all
  16 spare combinations are tried. An overflow goes to: the spare row right below (cost 1), right above (2), the
  other side's spare at the same height (2), next to that (3), else 4-5; the rows beside the legs (row 5, clear of
  the feet) are the other free places. A part that fits nowhere is crammed into its last row (flagged, 20 per slot).
  Lowest total cost wins; ties prefer the spare row at hand height (row 2), then 3, 1, 0.
- Owner's counts (frontal 5, OS 4, arms 4, face 1, skeleton 4, hands 3, nervous 5, circulatory 4, integumentary 5,
  legs 4): every part in one row, row 2 empty on both sides. Mockup counts (frontal 8, skeleton 7, integumentary 7,
  hands 4, circulatory 6, faceplate on): frontal cortex 4 + 4 (rows 0, 1 left), skeleton 3 left + 3 right at the same
  height + 1 beside the legs, hands 3 + 1 beside the legs (a fourth hands slot in row 1 would touch the armor meter).
- Without Cyberware-EX the meters stay at their vanilla place (limits 692 / 3082) and the counts are vanilla.

### Screen hooks (`Screen.reds`)

- `SpawnMinigrids` (wrap, before vanilla): drawn slot counts per part (`CyberpsychoVisibleCount`, the grid's own
  lock test), `CPLayoutLogic.Compute`, one log line per distinct layout (`screen layout (...)`), legs behind the body.
- `OnMinigridSpawned` (wrap, before vanilla): sets the anchor margin, so vanilla caches it as home.
- `CyberwareInventoryMiniGrid.OnSlotSpawned` (wrap): when the grid has all its slot widgets, the controller adds
  the part's other rows: an own `inkCanvas` (0x0) as first child of the grid's root, and in it one
  `SpawnFromLocal(CWInventoryMiniGridLeft|Right)` per row, margin = row origin - grid origin. These are real grid
  controllers (same label style, hover), but never registered with the controller, so vanilla never iterates them.
  The slot widgets are **reparented** into them (drawn slot n to the row holding n); controllers, callbacks and
  `m_gridData` indices stay. As children of the root they fade, slide and dim with it.
- Arms keep a left-growing vanilla grid but sit on the right: the vanilla grid is "hollow" there (label hidden, all
  slots in own right-growing rows); `CPLayoutLogic.HostOriginX` places it at the row start.
- Away from home (item list, selector) the slots go back into the vanilla grid in index order (`CyberpsychoFold`,
  rows hidden); back home (`SetPositionImmediate(home)`, the reversed animation's `OnFinish`, or `ResetPosition` with
  no animation running) they are split again. `UpdateMinigrids` folds before vanilla's `UpdateData` (which pops and
  pushes only the vanilla grid's widgets) and re-splits after; if a count changed, the layout is recomputed.
- `Compact layout` off: none of this runs; the screen is vanilla or Cyberware-EX's. (Without Mod Settings the
  default, on, applies.)

### Faceplate slot (`Face.reds`)

- Vanilla: `EquipmentArea.EyesCW` = 2 slot records; the second has an inline `FactValuePrereq`
  `cw_mask_slot_unlocked >= 1` and `visibleWhenLocked = false`. No item restriction anywhere: `EquipItem(item, -1)`
  takes the first open empty slot, `EquipItem(item, index)` never checks the lock, the screen picks
  `GetSlotToEquipe` (same `cyberwareType`, else the lowest empty). No script reads the fact; only the slot prereq
  does (one record in all REDmod tweaks). Faceplate: `Items.MaskCW` / `MaskCWPlus` / `MaskCWPlusPlus`, `cyberwareType
  = CWMask`, placement `AttachmentSlots.Eyes`; optics have `cyberwareType = KiroshiOptics` and no placement slot.
- The quest fact is never written. The option sets an own quest fact `cyberpsycho_faceplate_slot` (saved with the
  save). While it is set, `IsSlotLocked` reports the mask slot open and `InitializeEquipSlotsFromRecords` keeps its
  item on load (vanilla drops the item of a slot whose prereq fails; Cyberware-EX's override replacement does the same
  for slots that are not visible while locked). A wrap of `FactValuePrereq.IsFulfilled` would be simpler, but
  redscript 0.5.32 cannot resolve that method (UNRESOLVED_METHOD; 1.0.5 can).
- Enforcement while the own fact is set: `EquipmentSystemPlayerData.EquipItem(item, index)` (every equip: requests,
  quests, screen, insta-swap) and `CyberwareInventoryMiniGrid.GetSlotToEquipe` (the screen's choice) map optics to
  index 0 and the faceplate to index 1. Both item kinds stay in the face's item list; each lands in its own slot.
- Tick (`CPFace.Apply`, with the slot pass: out of combat, no menu): `CPLogic.FacePlan`. On: set the own fact, then
  move items already in the wrong slot (`FaceNormalizeAction`, via the vanilla equip). Off: if the quest fact is set,
  only clear the own fact (the slot stays open the vanilla way); else move the item in slot 2 to the inventory
  (vanilla unequip, hand detach as fallback), then clear the own fact; a quest-locked item keeps the slot (logged).
  The face array keeps its record size (2) throughout, so no orphan slots arise.
- Insta-swap may unequip the faceplate (not the optics) while the option is on.
- Uninstalling with the option on: the slot locks again and vanilla drops the faceplate from it on the next load (it
  stays in the inventory). README tells to turn it off first.

### In-game test checklist (v0.1.6)

1. Compact layout on, open the inventory's Cyberware tab: compare with the `screen layout (inventory)` log line
   (row, inner edge x, label y, width per part). Nothing touches the meters (move the capacity/armor values to their
   extremes) or the body; the legs row is behind the feet; labels are native.
2. Hover and click slots in every row, including overflow rows and the legs row (behind the doll).
3. Click a body part to open its item list: its slots come back into one row at the top; back out: rows split again.
   The selector arrows in the item list cycle parts cleanly.
4. Ripperdoc: same, plus a purchase/equip refresh (slots stay in their rows).
5. Raise sliders to the Cyberware-EX maxima: overflow rows appear with the same label; no overlaps.
6. Compact layout off: the screen looks like Cyberware-EX's again.
7. Faceplate slot on (with the faceplate in the inventory): a second face slot appears (left of the head in the
   compact layout); equipping optics always replaces slot 1, the faceplate always goes to slot 2; the vehicle ability
   works. Save, load: the faceplate stays equipped. Off: the faceplate is back in the inventory, toast + log line;
   load again: still fine, one face slot.

## Implementation notes (v0.1.7): own quickslots, raised slot maxima, Berserk with firearms

Issue #17, owner requests 2026-12-13. Compile-checked (redscript 0.5.32: 0 errors, alone and with all project mods,
the frameworks and Cyberware-EX 1.7.2; 1.0.5: none in this mod, only the 48 known errors in Codeware, Mod Settings and
Cyberware-EX), 111 Python tests; **not seen in the game**. Custom Quickslots (Nexus 3096): **not consulted
(permissions)**; everything below comes from the decompiled 2.51 scripts, the REDmod tweaks and the game's own
`dpad_hint.inkwidget` / `dpad_style.inkstyle` (read with WolvenKit CLI).

### Quickslots (replace the "borrow slot 1" quickslots)

- **Slots and keys.** `quickslotCount` 1..8 (default 4). Input Loader actions `CyberpsychoSlot1..8` in context `Combat`
  (use) and appended to `UIMenu` (assign), one mapping each with `overridableUI = cyberpsychoSlot<n>Key`,
  acceptedEvents pressed + released. Defaults 5, 6, 7, F6, F10, F4, NumPad1, NumPad2: checked against the 2.51
  `inputContexts.xml` / `inputUserMappings.xml` (on-foot contexts Exploration/Aiming/Vision with their includes, and
  UIMenu) and the other mods' input files of this repository. 5-7 are bound only in `UI_Keyboard_Numbers`
  (Keyboard_5..7), which no script reads; 8, 9 and 0 are taken by UI sub-menu / thumb actions, F1-F4 partly by
  vanilla menus and free camera, F7/F8/F11 by other own mods.
- **Store (per save).** Two quest facts per slot, `cyberpsycho_qs<n>_a` / `_b`: `TDBID.ToNumber` gives 64 bits (name
  hash 32 + name length 8 + an offset); fact A = low 16 hash bits + 65536 x length, fact B = high 16 hash bits + 1
  (`CPLogic.IdFactA/B`; B = 0 is "empty"). Nothing turns this back into a TweakDBID: on load (and every 2 s while a
  slot has no owned item) one pass over the inventory finds the item whose record packs to the same pair
  (`CPQuickslotState.Resolve`; installed cyberware preferred). The record stays cached for the icon in the session.
- **Assigning (menus).** Backpack: `BackpackMainGameController.OnPostOnRelease` (vanilla's own global input
  callback) with the hovered item from vanilla's `m_lastItemHoverOverEvent`; hint added/removed in
  `OnItemDisplayHoverOver/Out`. Cyberware screen: `RipperDocGameController.OnReleaseInput` (its global callback) with
  the hovered installed item tracked by the mod (`OnSlotHover` in Anywhere.reds, `OnSlotUnhover`), because vanilla
  never clears its own hover field. `CPLogic.AssignAction` (same item again = empty the slot) and `OtherSlotWith`
  (an item moves). Kinds (`CPQuickslots.KindOf`): `Con_Inhaler`, `Con_Injector`, `Cyb_HealingAbility` = heal;
  `Gad_Grenade`; `Con_Edible` / `Con_LongLasting` with a Consume/Drink/Eat action; `Cyb_Launcher`; OS items by
  `cyberwareType` Sandevistan / Berserk, or the `Cyberdeck` tag (Overclock).
- **Using.**
  - Food, drinks, boosters: `ItemActionsHelper.ProcessItemAction` with the item's Consume / Drink / Eat action (the
    backpack's path). Nothing borrowed.
  - Grenades: vanilla's grenade input (`UpperBodyTransition`) sends `EquipmentSystemWeaponManipulationRequest
    RequestGadget`, which equips `GetActiveGadget()` = the item in the RB hotkey; the `CombatGadget` state machine
    then goes from Inactive to QuickThrow when `UseCombatGadget` is not held (`CombatGadgetInactiveDecisions`). So the
    slot puts its grenade into RB (documented exception: the API reads only that hotkey), sends the same request and
    gives RB back when the PSM blackboard `CombatGadget` was seen non-zero and is 0 again for 0.5 s, or after 6 s
    (`CPLogic.RestoreDue`). Gate: the PSM's own checks as far as readable from outside (`CanThrowNow`: scene tier,
    vehicle, RB restriction, stunned, CombatGadget / Consumable / LeftHandCyberware states, focus mode, carrying, safe
    zone, dialogue choices) plus the grenade's charges (`GetGrenadeCharges(record)`). Hold (0.4 s) = next owned
    grenade type into this slot (the 0.1.x grenade cycling).
  - Healing: `CPHealing.UseItem` (was `UseKind`): heal values are OnEquip stats of the item in DPAD_UP and
    `RequestConsumable` uses `GetActiveConsumable()` = DPAD_UP, so the item goes there for the use and the previous
    one comes back 1 s after the heal (4 s timeout). Always on now (the option is gone).
  - Sandevistan, Berserk, Overclock: `CPAbilities` as before. Projectile Launcher: no script fires it (no script sends
    `RequestLeftHandCyberware`), so the key toggles it on the grenade key.
- **HUD.** `HotkeysWidgetController.OnPlayerAttach/Detach` (the bottom-left quickslot widget, root 930 x 300): one
  `inkHorizontalPanel` appended to its `m_dpadHintsPanel`, so the row continues the vanilla cells and hides/fades with
  them; offset and scale are a render transform. Cell = vanilla gadget cell rebuilt: 100 x 100 frame with
  `itemSlot_bg/fg/dec` (`new_phone_assets.inkatlas`) bound to `DpadDefault.*` of `dpad_style.inkstyle` (states
  Default, Unavailable = red, ActiveInterruptible = active blue), icon via `UIInventoryItemsManager.ResolveItemIconName`
  + `InkImageUtils.RequestSetImage`, count badge `counterLabel` + black Semi-Bold text, a recharge bar, the key label
  below. Views from the 0.25 s tick: heal charges (per-item or the shared pool), grenade charges + `GrenadesCharges`
  pool, quantity, `SandevistanCharge` / `BerserkCharge` / `CyberdeckOverclock` pools, launcher charges; active =
  vanilla's own tests (Sandevistan buffs, Berserk buff, Overclock buff, launcher on RB).
- **Mod Settings.** Read-only row `quickslotStatus` (String) and `quickslotClear` (enum No / Slot 1..8 / All): written
  only by `CPWriteQuickslotRows` from the tick outside menus, compare before write (issue #20 rule; same pattern as
  apartment-companions). The status row is left out of the change snapshot. "Clear a slot" acts only on a real
  change (not on load) and is reset with the next row write.
- **Threads.** All new hooks are ink controllers (UI = game thread), the input listener and the tick run on the game
  thread; no new worker-thread hook (thread-audit test classifies every hook).

### Raised slot maxima (frontal cortex 8, skeleton 7, integumentary 7, circulatory 7)

- Cyberware-EX takes its maxima from `OverrideConfig.SlotOverrides()`, which returns `UserConfig.SlotOverrides()`
  when a module `CyberwareEx.Customization` exists (its documented config path). Its classes cannot be wrapped from
  another mod. `CyberwareEx.Customization.reds` declares that module and `UserConfig` (only with Cyberware-EX): its
  `SlotOverrides` takes `OverrideConfig.DefaultSlotOverrides()` and raises the four maxima (`CPSlots.RaisedMax`); the
  other four functions return Cyberware-EX's `DefaultConfig` values. Equip-slot records are created per index on
  demand by Cyberware-EX (`CreateEquipSlotRecord`), attachment slots are per item type, so indices 6 and 7 work the
  same way [unverified in game].
- The slot pass takes the maximum from Cyberware-EX's override state, so `PlanTarget` / the repair need no change.
  Sliders: frontal 3..8, skeleton / integumentary / circulatory 3..7.
- Conflict: a Cyberware-EX customization add-on defines the same class; both together do not compile.

### Compact layout at the new maxima

- Meters: `RipperdocMetersCapacity/Armor.OnBarSpawned` (async, after Cyberware-EX's `OnInitialize` margins) move the
  meters `MeterShift` = 100 further outward once per screen; limits 512 / 3300 (Cyberware-EX) or 592 / 3182. The
  hand row on the left now holds 4, the right rows 0/1 hold 4.
- Circulatory over 6 slots: the right bottom row starts at 2232 (right of the legs and the hips), may end at 3800 and
  moves up to y 1456 so its frames end above the right-edge marks (y 1712).
- A body part's main row and one overflow row on the same side are balanced (`BalancedMain`: 8 = 4 + 4). Ties between
  arrangements prefer keeping row 0 in use (`Score`), so frontal cortex and the operating system stay at the head.
- Result at the maxima (any face count, hands 2-4): frontal cortex 4 + 4 left (rows 0, 1), skeleton 4 left (row 2) +
  3 right (row 2), nervous row 3, integumentary 7 and circulatory 7 at the bottom.

### Berserk: allow ranged weapons

- How vanilla enforces melee: the 2.x Berserk items use `CyberwareAction.UseAdvancedBerserk`, which applies a
  `BaseStatusEffect.AdvancedBerserk` effect with gameplayTags "Berserk", "GameplayRestriction", "Melee",
  "NoInhalerOrInjector", "NoGrenadeOrGadget", "VehicleNoInteraction", ... (`status_effect\breserk_advanced.tweak`;
  the older `BerserkPlayerBuff` has no Melee tag). The "Melee" tag is read by
  `PlayerGameplayRestrictions.OnGameplayRestrictionAdded` -> `RequestMeleeWeapon` (instant swap),
  `EquipmentSystemPlayerData.CheckWeaponAgainstGameplayRestrictions` (refuses `RangedWeapon` items),
  `QuickSlotsManager.ChooseWeaponsWheel` (melee-only wheel), the upper-body PSM (`AimingStateEvents`,
  `EmptyHandsEvents`, `ForceSafeEvents` draw a melee weapon from empty hands) and `LeftHandCyberwareTransition`
  (launcher blocked). `ObjectHasStatusEffectWithTag` is native.
- The option (default off) wraps the three script gates; each asks `CPBerserkRanged.Allowed`: option on and every
  effect carrying "Melee" (`GetAppliedEffectsWithTag`) is of type Berserk (`CPLogic.BerserkRangedAllowed`). The
  weapon gate re-allows only ranged weapons when vanilla refused, and not with NoWeapons, Fists or a one-handed-only
  rule (`BerserkRangedWeaponOk`). The PSM parts stay vanilla. No TweakDB edit: switching is immediate and leaves
  nothing in the save. The hooks only read (the swap hook may run from the status-effect event on a worker thread).
- Unverified: that the effect is already on the player when `RequestMeleeWeapon` runs (else the first swap still
  happens), and whether vanilla's "action blocked" notice still shows for a let-through firearm.

### In-game test checklist (v0.1.7)

1. HUD: the row sits right of the game's quickslots, 4 empty cells with 5 6 7 F6; offset/scale/hide-empty work.
2. Backpack: hover a grenade, press 5: hint "Quickslot 1: <name>", cell shows icon and charges; press 5 again: empty.
   Same for MaxDoc, food; Cyberware tab: Sandevistan / Berserk / deck / launcher / Blood Pump.
3. World: 5 throws the grenade (quick throw) and the grenade key shows the old grenade again afterwards; hold 5 = next
   grenade type; MaxDoc slot heals with the animation; food is eaten; abilities fire; launcher toggles.
4. Mod Settings: "Assigned (this save)" lists the slots after loading; "Clear a slot" = Slot 2 empties slot 2 after
   returning to the game and goes back to No. Load another save: its own assignments.
5. Sliders at 8 / 7 / 7 / 7 with Cyberware-EX: slots appear and work; Cyberware screen: frontal 4 + 4, skeleton 4 + 3,
   integumentary and circulatory 7 at the bottom, meters moved out, nothing overlapping (`screen layout` log line).
6. Berserk with the option on: the gun stays in hand, number keys switch firearms, healing items and grenades stay
   blocked; option off: vanilla behaviour.

## Implementation notes (v0.1.8): screen effects of Overclock, Berserk, Sandevistan

Issue #25, owner request 2026-12-13: the full-screen effects of the three abilities are too strong; wanted one
0-100 % slider each (100 = vanilla, 0 = overlay off, gameplay unchanged). Researched in the REDmod tweak sources, the
decompiled 2.51 scripts, the player entity (`base\characters\entities\player\player_ma_fpp.ent` / `_wa_`) and the
effect files (WolvenKit CLI unbundle + `convert serialize`), and the strings of the game executable. Compile-checked
(redscript 0.5.32: 0 errors with and without Cyberware-EX; 1.0.5: only the 48 known framework errors), 120 Python
tests; **not seen in the game**.

### How each ability starts its screen effect (2.51)

| Ability | Started by | Effect | What it shows |
| --- | --- | --- | --- |
| Overclock | buff `BaseStatusEffect.Intelligence_Central_Milestone_3_Overclock_Buff` (`status_effect\new_perks_status_effects.tweak`): package effector `PlayVFXEffector` with `vfxName = "perk_overclock"`. Script class `PlayVFXEffector`: `ActionOn` -> `GameObjectEffectHelper.StartEffectEvent(owner, name)`, `ActionOff`/`Uninitialize` -> `BreakEffectLoopEvent` | player entity effect `perk_overclock` = `base\fx\gameplay\perks\overclock\perk_overclock.effect` | length 0.31 s, loop 0.107-0.131 s: vignette (colour 58/0/94), colour grade (LUT weight 1, saturate curve to 0.3), screen particles, exposure scale curve to 1.5 |
| Berserk (2.x items) | item action `CyberwareAction.UseAdvancedBerserk` applies an inline effect derived from `BaseStatusEffect.AdvancedBerserkPlayerBuff`, record `VFX = [perk_edgerunner]` (`status_effect\breserk_advanced.tweak`). Status-effect VFX are started by script: `GameObject.OnStatusEffectApplied` -> `StartStatusEffectVFX` (each name of the record's VFX list, on new application or `ShouldReapply`), stopped by `StopStatusEffectVFX` (`BreakEffectLoopEvent` on final removal) | `perk_edgerunner` = `base\fx\gameplay\perks\edgerunner\edgerunner.effect` | length 1.40 s, loop 0.54-0.70 s: one full-screen particle system (`CParticleDrawerScreen`); its colour-grade track starts at 1.99 s, after the end, so it never plays |
| Berserk (older `BerserkPlayerBuff`) | the same path, `VFX = [berserk]` | `berserk` = `base\fx\player\cyberware\berserk\p_berserk.effect` | colour grade, motion blur x3.5, exposure x1.15, screen particles; loop 0.36-0.56 s |
| Sandevistan | nothing in TweakDB or scripts starts an effect. `SandevistanEvents.OnEnter` (PSM `TimeDilation` state) only sets the time dilation with reason `sandevistan` and the camera curve `Sandevistan`. The look is the renderer's built-in gameplay effect: the exe has `Rendering/Debug/GameplayEffect/ForceSandevistan` (next to `ForceKereznikov`, `ForceFocusMode`) and reads the TweakDB flat `playerStateMachineTimeDilation.timeDilationAcceptedReasons.sandevistanEffectReasons` (vanilla `["sandevistan"]`; `kereznikovEffectReasons` likewise); no script reads it | none (renderer) | the Sandevistan screen look; how much of it (tint, character trails via `character_sandevistan.mt` / `sandevistan_multilayer.mt`) belongs to that effect is not verified |

Other things the abilities do on screen stay: Berserk's 0.5 s time dilation (reason `berserk`, not a Sandevistan
reason), the HUD states (`Overclocked`, `overclock_use` animation, UI context `Berserk`). Not the subject here: the
Edgerunner perk's `perk_edgerunner_player` (Fury), blocked during these abilities by the tag `PreventFuryVFX`.

### Can the strength be scaled?

- **Effect parameters:** an effect track value is an `effectEffectParameterEvaluator*`; it reads a named value of the
  `worldEffectBlackboard` passed to `StartEffectEvent` only when its `inputParameterOverride` names one
  (`inputParameterIsPostMultiplier` multiplies instead of replacing). Vanilla uses this for `fx_health_critical`
  (`health_state`), `zoom` (`zoomValue`), `status_tired` (`alpha`). In `perk_overclock`, `edgerunner` and
  `p_berserk` **every** evaluator has `inputParameterOverride = None` and `inputParameterNames` is empty: a
  blackboard value changes nothing. Gradual strength would need edited copies of these effect files (an override
  name on the colour grade weight / particle alpha / vignette), added to the player entity with ArchiveXL and started
  instead of the vanilla names. That means shipping derived game files; not done (repository rule: no game files).
- **Renderer effect (Sandevistan):** `gameIRenderGameplayEffectsManagerSystem` has native `SetGameplayEffectParameters`
  / `ToggleGameplayEffect`, but neither vanilla scripts nor Codeware 1.22 expose them. No strength from script.
- **TweakDB:** VFX lists are per status-effect record, and the Berserk items use inline copies (one per item), so a
  TweakDB change would have to touch every item's inline record and could only remove, not dim. The script hooks
  below do the same reversibly.

### What the settings do (honest replacement for the slider)

- `screenFxOverclock`, `screenFxBerserk`: enum `CPScreenFx` Vanilla / Short flash / Off (default Vanilla).
  - `@wrapMethod(PlayVFXEffector) ActionOn`: only for the player and `m_vfxName == perk_overclock`.
    `CPLogic.ScreenFxAction(mode, true)`: 0 vanilla; 1 vanilla start + `CPScreenEffects.PostBreak` (a new
    `CPScreenFxBreak` delay callback, 1.0 s real time, that calls `BreakEffectLoopEvent`: the effect leaves its loop
    and plays out, about 0.2 s more); 2 not started (`m_owner` is still set, so the vanilla `ActionOff` breaks a loop
    that does not exist, which does nothing).
  - `@wrapMethod(GameObject) StartStatusEffectVFX`: only for the player and a record of type Berserk, and only when
    the mode is not Vanilla; then the vanilla loop over the VFX list runs in the wrap, with `perk_edgerunner` /
    `berserk` started, flashed or skipped and any other name started as usual.
  - 1.0 s is after both loops have started (0.11 s, 0.54 s; test), so the break cannot reach an effect instance that
    does not exist yet. Short flash therefore = start + about a second + the effect's fade (Overclock about 1.2 s,
    Berserk about 1.8 s).
  - After a settings change of ours (and after loading) the tick breaks a running Overclock / Berserk overlay when its
    mode is no longer Vanilla (`ScreenFxBreakRunning`). Switching back to Vanilla does not restart a running one.
- `screenFxSandevistan`: enum `CPScreenFxSandevistan` Vanilla / Off.
  - Off: the tick writes the flat to `["cyberpsycho_no_screen_effect"]` (a reason no time dilation uses) with
    TweakXL's `TweakDBManager.SetFlat` (`ToVariant(array<CName>)`; the flat is a plain flat, no record update).
    Vanilla: writes the value read before the first change back (fallback `["sandevistan"]`). Nothing is written
    while the list already matches the setting (`CPLogic.SandevistanFlatAction`), so Vanilla on a vanilla list never
    writes, and nothing is written while any time dilation runs (`TimeSystem.IsTimeDilationActive()`): changing the
    list under a running effect might leave the renderer's effect on. The write is logged (`screen effects:` line).
  - The call compiles only with TweakXL (`@if(ModuleExists("TweakXL"))`), so a missing TweakXL cannot break the
    script build of every mod; without it the setting does nothing and the log says so.
  - TweakDB changes live in memory until the game closes; nothing goes into the save.
- **Threads:** both hooks may run on a worker thread (effector, status-effect event). They only read the settings,
  call the vanilla effect event (as vanilla does there) and post a new delay callback; the TweakDB write and the
  break of a running overlay happen only in the tick (`CPScreenEffects.Tick` / `OnSettingsChanged`, game thread). The
  thread audit test classifies both hooks and checks the call sites.

### Unverified (needs the game)

1. Sandevistan Off: whether the exe reads the flat each time a time dilation starts (works at once), per session
   (works after loading) or once at startup (needs a restart); whether anything besides the look follows that list
   (sound, camera, character trails); which other slow-motion moments use the reason `sandevistan` and lose the look
   too (TweakDB `timeSystem.netrunnerBreach` / `leapTakedown` name it; no script uses those profiles).
2. Short flash: that a `BreakEffectLoopEvent` 1 s after the start ends the loop (vanilla breaks loops the same way
   when the effect ends) and the overlay fades as the effect file intends.
3. Berserk: that the player's Berserk VFX really come through `GameObject.StartStatusEffectVFX` (vanilla
   `PlayerPuppet.OnStatusEffectApplied` -> `ScriptedPuppet` -> `GameObject` all call `super`).

### In-game test checklist (v0.1.8)

1. Overclock with Vanilla / Short flash / Off: purple overlay as vanilla / about a second at the start / none;
   Overclock's RAM-to-health payment, HUD state and sounds unchanged in all three.
2. Berserk with Vanilla / Short flash / Off: overlay as vanilla / one to two seconds / none; Berserk's stats, melee
   rule and short slow-down unchanged. Switching to Off during a running Berserk ends its overlay.
3. Sandevistan Off (close the menu, wait a moment): slow motion without the Sandevistan look; back to Vanilla: the
   look returns. If not, load a save; if still not, restart the game (and report which one was needed). Read the
   `screen effects:` log line.

## Implementation notes (v0.1.9): legs at the ripperdoc, own row first, frontal cortex 9, HUD cells, ability key

Issue #17, owner reports on 0.1.8 (two Cyberware screen screenshots, one HUD screenshot). Compile-checked
(redscript 0.5.32: 0 errors with and without Cyberware-EX; 1.0.5: only the 48 known framework errors) and unit-tested
(138 tests); **not seen in the game**.

### Missing legs row at the ripperdoc (root cause)

- Both screens load the same `ripperdoc.inkwidget` (library item `Root`, `menu.inkmenu` entries `ripperdoc` and
  `cyberware_equip`) with the same controller; the widget tree is identical, nothing in the scripts treats the legs
  differently per screen, and the owner's log shows the same anchors and the same reorder (`index 18 -> 7`) for every
  opening.
- `ripperdoc_animations.inkanim` addresses its targets by **child index paths** from the root: `[0, 7, ...]` =
  `wrapper` child 7 = `paperDollWrapper` (`Paperdoll_default_tab_intro` [0,7,1]; every area's zoom `*_intro` /
  `*_outro`: [0,7,1], [0,7,0,k], [0,7,0,k,0|1]; `ripper_choice_intro` [0,14]; `upgrade_resourses_intro` [0,25]).
- v0.1.6 to v0.1.8 used `ReorderChild(legsAnchor, indexOfDoll)`: the legs anchor became child 7, the doll child 8.
  From then on the doll animations animated the legs grid (`CWInventoryMiniGridRight` = vertical panel: child 0 label
  row, child 1 `GridsHolder`): e.g. `frontalCortex_outro` fades [0,7,0,0] (the legs label) to 0, `ocular_outro` fades
  and scales [0,7,0,1] (the legs slots) to 0. Those run when a body part's item list is opened and closed
  (`DollSelect` -> `StartSelect` / `StopSelect`), which the ripperdoc's buy flow does all the time; the inventory tab
  was hit the same way once an item list had been opened there. Side effect: the doll's own zoom never ran.
- Fix: swap the legs anchor with the widget right before the doll (`tooltipAnchors`, a 0x0 canvas whose two virtual
  children are used only as tooltip positions by `ShowCWTooltip`): `ReorderChild(before, own)` then
  `ReorderChild(legs, doll - 1)`. Every other child keeps its index (no animation targets index 6 or 18). The log line
  names the screen and the indices before and after, and flags an unexpected result.
- Not affected, for the record: Cyberware-EX inserts the two meters at `paperDollWrapper + 1` after their intro, which
  shifts the anchors behind the doll (and the [0,14] / [0,25] targets) in every screen; that is Cyberware-EX's own
  behaviour and does not touch index 7.

### Placement rules

- **Own row first:** each part is put into its row with as many slots as the row holds; an overflow row takes only the
  rest. The v0.1.7 balancing (`BalancedMain`) applies only when the overflow row is directly below the main row on the
  same side (frontal cortex 8 = 4 + 4, 9 = 5 + 4); in 0.1.8 it also split the nervous system 6 into 3 beside the body
  + 3 beside the legs.
- **Meter clearance as before:** rows that overlap the meters' y range (badge included) end at the meter limit
  (`MeterLimitLeft/Right`). The capacity meter's value badge sits at the fill line (badge top = fill line, 50 high),
  so at an empty meter it reaches y 1420 (measured on the owner's screenshot: bars end at y 1373). With 6 slots the
  nervous row's frames would start at x 385, inside the badge's x range (to 512), and its frames (y 1260 to 1452)
  overlap the badge's lowest positions.
- **Meter lift:** both meters move up by `MeterLift` = 100 (in `OnBarSpawned`, with the outward shift), so nothing of
  them lies below `MeterBottom` = 1320. Icon and max label of the capacity meter then start at about y 225, still well
  below the header line (y 150).
- **Deep variant:** left row 3 label at y 1260 (frames from 1320 = `MeterBottom`) and left row 4 at 1540 (frames end
  1792, 18 above the legs row label at 1810). A row whose frames start at or below `MeterBottom` may reach x 100 like the
  bottom row, so row 3 holds 7. `Compute` tries both variants; the deep one costs 3 score points (an overflow step
  costs 10), so it only wins when it saves an overflow row. Right side unchanged.
- Owner's counts (frontal 8, OS 4, face 2, hands 4, skeleton 7, nervous 6, arms 4, integumentary 7, circulatory 7,
  legs 4): frontal 4 + 4, skeleton 4 left + 3 right, nervous 6 in row 3 (deep), integumentary 7, nothing beside the
  legs. Frontal cortex 9: 5 in the head row (the fifth slot x 525 to 717, right of the meter limit 512), 4 below.
- Tests: the whole count matrix per side (each side's four parts over their full ranges, the other side at minimum and
  maximum, face 1/2, legs 1/4: 8,640 layouts) plus 3,000 random full combinations; no overlaps, nothing on the meters
  or the body, nothing crammed.

### Frontal cortex 9

`CPSlots.RaisedMax` frontal 9 (Cyberware-EX's maximum through `CyberwareEx.Customization`), slider 3..9. Equip slot
records per index are created by Cyberware-EX on demand, so index 8 needs nothing else [unverified in game].

### Quickslot HUD cells (owner report: cells higher, too close, key labels inside)

- Vanilla cell (`dpad_hint.inkwidget`, library item `gadget`, 2.51): `HotkeyMainFlex` flex 100 x 100 (HAlign / VAlign
  Center) > `wrapper_RB` vertical panel (VAlign Top, childMargin top 17) > `item_wrapper` 100 x 100 and
  `inputDisplayController` (horizontal panel, inkInputDisplayController, `container` 75 x 75 > 64 x 64 key icon). The
  host panel (`inkHorizontalPanelWidget4`, margin 210,48) has childMargin right 10.
- 0.1.7/0.1.8 cells were a vertical panel 100 + 17 + 44 high: the host panel became taller than the vanilla cells,
  which are centred in it, so ours sat about 30 units higher, and the 44-high text box sat where vanilla's 75-high icon
  box starts.
- Now: flex root of the vanilla cell size, the same inner panel, a key box of the vanilla size; size, both gaps and the
  key box are read at run time (`Measure`: host `GetChildMargin`, cell `GetSize`, inner panel `GetChildMargin`, key
  container `GetSize`; 2.51 file values as fallback) and logged once: `quickslot HUD: vanilla cell gadget 100x100, gap
  10, key gap 17, key box 75x75, ...`.
- Key icon: `ButtonHintListItem` from `buttonhints.inkwidget` is spawned into the key box, its input display widget
  (inkInputDisplayController) is kept, the rest removed; `SetInputKey(inkInputKeyData with the bound EInputKey)` shows
  the game's own key icon and follows rebinding. Text in a box only if the spawn fails (logged). [unverified in game:
  the icon's colour in the HUD]

### Ability key (Overclock / Berserk off E)

- Cyberware-EX 1.7.2 always combines the abilities on E: its `PlayerPuppet.OnAction` wrap (IconicCyberware) and its
  `ActivateIconicCyberware` replacement (Overclock alone; Berserk if blocking or no Sandevistan; else Sandevistan),
  its `ExecuteCWMask` replacement (hold: Overclock, or the faceplate in a vehicle), and three HUD cells named
  Cyberdeck / Sandevistan / Berserk (`ChargedHotkeyItemCyberwareController.UpdateCurrentItem` replacement).
  `CombinedAbilityMode()` (forwarded by our `CyberwareEx.Customization`) is defined but read nowhere.
- Options `osKeyRemoveOverclock` / `osKeyRemoveBerserk` (off = vanilla). When one is on, our wrap of
  `ActivateIconicCyberware` runs `CPOsKey.Activate` instead of the wrapped method: the same choice rules without the
  removed ability (focus mode: Overclock only if kept). `ExecuteCWMask` (hold): with Overclock removed only the
  faceplate in a vehicle. Without Cyberware-EX the same code covers vanilla's one OS item.
- HUD: after `UpdateCurrentItem`, `ReevaluateCyberdeckPerkVisibility` and `OnPlayerVehicleStateChanged` a removed
  ability's cell is hidden. When an option changes, the tick sends the vanilla refresh signal
  (`UI_Hotkeys.ModifiedHotkey = LBRB`).
- Own keys: Input Loader actions `CyberpsychoOverclock` (Num 3) / `CyberpsychoBerserk` (Num 4) in the Combat context,
  rebindable (`cyberpsychoOverclockKey` / `cyberpsychoBerserkKey`); the listener uses the quickslot code paths
  (`CPAbilities.ToggleOverclock`, `ActivateBerserk`). Num 3 / Num 4 are in neither the merged
  `r6/cache/inputUserMappings.xml` nor any xml of this repository.

### Quickslot keys in menus (owner report: assigning with 5 in the inventory threw the grenade on leaving it)

- The keys are Input Loader actions in both the Combat context (use) and the UIMenu context (assign). The gameplay
  listener on the player evidently got the key events as well (or late, after the menu closed), and a grenade slot
  throws on release. Exact path not observed in the game.
- Now (`CPQuickslotListener.OnAction`, logic `CPLogic.QsPressAllowed` / `QsReleaseAllowed`, engine time because the
  game clock stops in menus): events while `UI_System.IsInMenu` is set only record the time and clear pending presses;
  a press is accepted only outside menus and at least 0.5 s after the last menu use of these keys (the backpack and
  Cyberware-tab handlers call `CPQuickslotMenu.NoteKey`); a grenade release counts only for an accepted press. Other
  slot kinds still act on the accepted press. Tests simulate the event sequences (`QuickslotMenuGuard`).
- Owner confirmed (0.1.8, in game): healing items work from the quickslots through the brief swap of the healing hotkey.

### In-game test checklist (v0.1.9)

1. Ripperdoc, compact layout on: the legs row is there; open and close several body parts' item lists, buy something:
   it stays. The doll zooms into the chosen part again. Log: `screen layout (ripperdoc) ... | legs anchor: wrapper
   children 26, legs 18, doll 7: swapped with tooltipAnchors -> legs 6, doll 7`.
2. Inventory tab: the same line with `(inventory)`.
3. Nervous system 6: one row left of the hips, below the capacity meter; set the capacity low (meter almost empty) and
   check the value badge does not touch the row. Frontal cortex 9: 5 + 4.
4. HUD: our cells in line with the game's cells (top and bottom edges), the same gap, key icons under the cells like
   X / E. Log line `quickslot HUD: ...`.
5. Inventory: point at a grenade, press 5 (assign), close the inventory: nothing is thrown. Then 5 in the world
   throws it; holding 5 cycles the type.
6. Ability key: both options on: E uses only the Sandevistan (also while blocking), the Overclock and Berserk cells
   are gone; Num 3 toggles Overclock, Num 4 starts Berserk; both options off again: everything as before.

## Implementation notes (v0.2.0): quickslots as native Quick Access cells (issue #26)

Owner goal: the quickslots should feel native, not like an add-on: cells in the inventory's Quick Access panel next
to the game's healing and grenade cells, assigned like those (click, then pick in the game's item chooser), and HUD
cells that look like the game's. Research (game 2.51 scripts, `inventory_screen.inkwidget`, `slots.inkwidget`,
`dpad_hint.inkwidget`) is summarized in the comment on issue #26 and in the cp2077 skill.

### Inventory panel (`InventoryQuickAccess.reds`)

- The grenade column of Quick Access is an `inkUniformGrid` with an `InventoryItemDisplayEquipmentArea` controller
  (area `QuickSlot`, one slot set in the file). `gameuiInventoryGameController.OnEquipmentAreaCategoryCreated` ->
  `PopulateArea` spawns one `itemDisplay` (slots.inkwidget) per slot and binds cell i to (QuickSlot, i).
- The wrap raises the protected slot count to 1 + n (`CPLogic.QaCellCount`) **before** vanilla runs, so vanilla
  spawns, binds and registers our cells exactly like its own (same library item, hover, tooltip, sounds). After it,
  the grid is set to `Horizontal` with `quickslotInventoryColumns` cells per row (the game's cell included), and each
  of our cells gets its key in the top left corner (the game's input icon, like on the HUD). One log line per distinct
  result: `quick access: grenade column has 5 cells (4 quickslots, wanted 4), rows of 3, key icons 4`.
- What a cell shows comes from `InventoryDataManagerV2.GetEquippedItemIdInArea(area, slot)`, which in vanilla
  ignores `slot` for Consumable / QuickSlot (always the hotkey item). The wrap returns the slot's owned item for
  (QuickSlot, 1 .. n) and calls vanilla for everything else (cell 0, other areas, panel off).
- The item chooser (item mode) of a cell is bound to (QuickSlot, i): `OnItemChooserItemChanged` sets the grenade
  hotkey (RB) as its context, so four wraps reroute it when `CPQuickAccess.SlotOfCell` finds one of our cells:
  - `UpdateAvailableHotykeyItems` (private): own list instead of the RB scope: owned MaxDoc, Bounce Back, grenades,
    food, drinks, boosters (`GetPlayerItemsByType`, drop queue respected) and the installed Sandevistan, Berserk,
    cyberdeck, Projectile Launcher and Blood Pump (from the usable equip slots); filtered by `CPQuickslots.KindOf`,
    without the slot's own item (it is the chooser's main item); every entry marked "not equipped" so that the
    chooser's click picks it (else the item of the game's own healing cell could not be picked). The decompiled
    vanilla body of this method is garbled, so the list is built from scratch.
  - `EquipItem` (private): `CPQuickslotState.Assign(..., toggle false)` (a pick never empties the slot; the item
    moves out of another slot), then vanilla's own refresh steps (`RefreshAvailableItems`, `NotifyItemUpdate` ->
    `OnItemModeItemChanged` invalidates cell i, chooser `RefreshItems`). No hotkey or equipment write.
  - `OnItemChooserUnequipItem` and the unequip key on the cell (`OnEquipmentClick`): clear the slot. Vanilla would
    clear the grenade hotkey there.
- **Opening the chooser** for a non-cyberware gear cell is not in the scripts (`OnEquipmentClick` handles select /
  click only for cyberware; `OpenItemMode` has only cyberware callers), so the native controller presumably opens it.
  Defensive: a click on our cell queues an own event (`CPQuickAccessOpenCheck`, handled by an added `cb`); two event
  hops later, if item mode is still closed, `OpenItemMode(cell.GetItemDisplayData())` opens it. The log says which of
  the two happened. **Unverified in game**, as is whether an added `cb` receives a queued event.
- Settings: "Cells in the inventory" (on), "Cells per row in the inventory" (3, 2..9), both read when the inventory
  opens. With the option off nothing in the inventory changes.
- **The backpack shortcut** (0.1.7 "point and press the key", `QuickslotMenu.reds`) stays as the option "Backpack
  shortcut", **off** by default: the panel is the regular way, the shortcut is the fallback if the panel fails in the
  game. The menu key guard of 0.1.9 (`NoteKey`) runs whether the shortcut is on or not.
- Storage is unchanged: two quest facts per slot (`CPQuickslotState`). The game's spare Consumable / QuickSlot equip
  slots were not used: equipping there also writes the vanilla hotkeys, stacks the healing stats, changes the quick
  wheel the launcher reads and marks the stack as equipped; abilities cannot go there at all.

### HUD cells (`QuickslotHud.reds`)

- The frame stays script-built from the file's values (the vanilla cell items are game controllers bound to the
  vanilla hotkeys and cannot be spawned for our slots). Inside it, the vanilla cell's own item display
  (`HotkeyItem` of `dpad_hint.inkwidget`, an `InventoryItemDisplayController`) is spawned into a 100 x 100 `itemSlot`
  canvas and filled like the vanilla cell: `Setup(item data, ItemDisplayContext.DPAD_RADIAL)`. The slot's own count
  (per-item healing charges, grenade charges, quantity) is passed as the item data's quantity, so the display's own
  counter shows it. Setup runs only when item, count or mode change.
- Modes: empty slot -> the display's empty look; owned item -> the display; assigned but not owned -> the 0.1.9 record
  icon and badge, dimmed. If `HotkeyItem` cannot be spawned (or no inventory data), the 0.1.9 icon and badge are used.
  The log line `quickslot HUD: ...` names how many cells got the game's display.
- Key icon: shared helper `CPQsKeyIcon` (also used by the inventory cells).

### Healing from a slot (`Healing.reds`)

- MaxDoc and Bounce Back use the game's container path, the one the loot "Consume" uses (`RPGManager.ConsumeItem`):
  `UI_QuickSlotsData.containerConsumable = item` + `RequestConsumable`. `GetActiveConsumable` prefers it,
  `ConsumableStartupEvents.OnEnter` takes and clears it. The game's healing cell keeps its item (no `ModifiedHotkey`,
  no flicker of the vanilla cell).
- Heal values are still the OnEquip packages of the hotkey item (`IsHealingItemEquipped`, `InhalerBaseHealing`, ...).
  For another record, only the packages are swapped for the use (`CPLogic.HealGlpPlan`: remove the key item's, apply
  the slot item's; through two `@addMethod`s on `EquipmentSystemPlayerData` that call the private
  `Apply/RemoveEquipGLPs`, the same calls `AssignItemToHotkey` makes) and put back once (`RestoreGlp`) 1 s after the
  action completed (`UseHealChargeAction.CompleteAction` hand-over). With "Regeneration survives swaps" off it waits
  for a running regeneration (at most 12 s, `CPLogic.HealRestoreDue`). If the healing key changed meanwhile, the
  current item's packages are removed and applied once more so they are active exactly once (modelled in
  `tests/test_cyberpsycho.py` `simulate_glp`).
- In per-item mode the vanilla charge pool shows the used kind's charges during the use (`m_poolOverride`).
- A container item the game did not take within 2 s (use refused) is cleared, else the next press of the game's
  healing key would use it (`CheckContainer`).
- Not while a consumable is already in use (PSM `Consumable` != 0).
- Blood Pump keeps the 0.1.9 swap of the healing hotkey (it is cyberware without packages; the loot path never uses
  it). The option "Healing through the healing key" (off) brings back the 0.1.9 way for every healing item.
- Grenades keep the swap of the grenade hotkey: no request takes an item (`RequestGadget` and the grenade state
  machine read `GetActiveGadget()` = RB). Food, abilities and the launcher are unchanged.

### Threads (v0.2.0)

All new hooks are ink controllers or the inventory's UI data manager (UI = game thread). The display hook only reads;
slot facts are written only from the chooser's pick / unequip and the cell's unequip key (like the 0.1.7 menu keys);
heal packages and the container item change only in the healing state (input listener and tick). Checked statically
in `tests/test_thread_audit.py`.

### Unverified in v0.2.0 (needs the game)

- Whether clicking one of our cells opens the chooser by itself, or through the mod's fallback (log line), and that it
  never opens twice.
- Grid layout: `Horizontal` + wrapping count = cells per row (the meaning of the two values is assumed), position
  next to the character preview at 16:9 and ultrawide; whether the Quick Access canvas clips a second row.
- The key icon in the cell corner; the "new items" badge vanilla may draw on empty cells.
- HUD: the game's item display inside our frame (icon size, counter position), empty look.
- Container healing: animation, heal amount of a slot item that differs from the healing key item, Bounce Back regen
  length, the vanilla healing cell unchanged; the 2 s container cleanup.

### In-game test checklist (v0.2.0)

1. Inventory, 4 slots: four cells right of the grenade cell (rows of 3), same look, key icon in the corner; log line
   `quick access: grenade column has 5 cells ...`. The game's healing and grenade cells work as before.
2. Click an extra cell: the chooser opens once; its list shows healing items, grenades, food, drinks, boosters and the
   installed abilities, launcher, Blood Pump; not the slot's item. Pick one: the cell and the HUD cell update; the
   game's healing and grenade cells keep their items. Log `quick access: the game opened ... itself` or `... opened by
   the mod`.
3. Unequip in the chooser and with the unequip key on the cell: only that slot empties.
4. The same item in two slots: it moves. The item of the game's healing cell can be picked.
5. Number of slots 1 and 8, cells per row 2 and 5: reopen the inventory each time.
6. HUD: our cells show the item like the game's cells (icon, count), empty cells the empty look.
7. MaxDoc in a slot with a Bounce Back in the healing key: animation plays, heal amount of the MaxDoc, the healing key
   still shows the Bounce Back; then the healing key heals like a Bounce Back again. Blood Pump from a slot: as 0.1.9.
8. Grenade from a slot: quick throw, grenade key restored. Num 3 / Num 4, the menu key guard: as 0.1.9.
9. Save, load, check the cells.

## Implementation notes (v0.2.1): owner test of 0.2.0 (issue #26) and issue #17 items

Sources: the 0.2.0 log, six screenshots (Quick Access, the item list opened from slot 5, the HUD row), decompiled
2.51 scripts, `inventory_screen.inkwidget`, `slots.inkwidget`, `dpad_hint.inkwidget`, REDmod tweaks, Cyberware-EX
1.7.2 sources.

### Picks in our cells went to the game's grenade cell (root cause)

The log said "the game opened the item chooser for a quickslot cell itself", so the chooser was bound to (QuickSlot,
i). Our hooks find "our" chooser through `CPQuickAccess.SlotOfCell(area, index)`. 0.2.0 took the area from
`InventoryGenericItemChooser.GetEquipmentArea()`, which returns `InventoryItemData.GetEquipmentArea(GetModifiedItemData())`:
the area of the **item in the cell**, Invalid for an empty cell (Consumable for a MaxDoc). So no hook recognised its
cell: `UpdateAvailableHotykeyItems` ran vanilla (the RB list: grenades + equipped abilities, title "GADGET"), and
`EquipItem` ran vanilla: `GetHotkeyTypeForItemID` -> `AssignItemToHotkey(item, RB)`, then `RefreshAvailableItems`
skips the RB item (10 -> 9 entries). Reopening skips only the chooser's own (empty) item, so the list is full again.
Fix: an `@addMethod(InventoryGenericItemChooser)` returns the protected field `equipmentArea` (the area the chooser
was bound to); the chooser's slot index is already the bound one. A pick in our chooser never calls the vanilla
`EquipItem` (logged once: "chooser pick for slot n stored in the slot").

### Cell icon and name

The gear cell (`itemDisplay` of `slots.inkwidget`) is an `InventoryWeaponDisplayController`. Its
`IsLeftWeapon()` is `slotIndex >= 3 && slotIndex <= 5` regardless of the area; `UpdateIcon` then sets
`UIIcon.ItemShadow_DualWield` and `GetSlotName` "Secondary weapon". Our cells 3 and 4 (indices 3, 4) hit it. The wrap
returns false for the QuickSlot and Consumable areas. All our empty cells now show the QuickSlot shadow
(`UIIcon.ItemShadow_Grenade`, the same as the game's grenade cell: decision for one consistent icon over a new
neutral asset). `GetSlotName` (hover) and `gameuiInventoryGameController.GetCategoryHeader` (chooser title) return
"Quickslot n" for our cells (plain text, not localised).

### Quick Access grid like the Cyberware section

`cyberware_slots/slots` is an inkHorizontalPanel with childMargin right 8 at x 600; `quickslots/gridWrapper` holds
`consumableGrid` and `quickslotGrid` (inkUniformGrid, childMargin right 8, `affectsLayoutWhenHidden` 0), also at x
600. Cells are 216 x 194 (the empty cell keeps the rarity stripe's space, so filled and empty cells line up). The
owner's arrangement `[X][M][5][6] / [7][8][9][0]` needs X in the same grid: after vanilla populated both areas, the
healing cell's root widget is reparented into the grenade grid at index 0 (`Reparent(grid, 0)`) and the healing grid is
hidden (collapses). Its controller stays in the Consumable `EquipmentAreaDisplays`, so `OnItemModeItemChanged` and
the hotkey refresh still reach it. Grid: horizontal, `quickslotInventoryPerRow` (default 4, renamed from
`quickslotInventoryColumns` so the 0.2.0 default 3 is not kept) cells per row, childMargin (0, 0, 8, 8). Only when our
cells exist; the inventory is rebuilt on every open, so turning the option off restores the vanilla layout.

### HUD cells: size, gap, key line, order

The vanilla cell (`gadget`): HotkeyMainFlex 100 x 100 > wrapper_RB (vertical panel, childMargin top 17) >
item_wrapper (**flex** 100 x 100 whose images are bg 120 x 113, fg 123 x 116, ...) + inputDisplayController (75 x
75). A flex grows to its largest child, so the vanilla frame is 123 x 116 and the cell 123 x 208. Ours used a 100 x
100 **canvas** (fixed): 23 units narrower (pitch 110 instead of 133 in the screenshot), 16 lower in total, so frame and
key sat 8 units off. The frame canvas now has the size of the largest child of the vanilla item_wrapper (measured,
123 x 116 fallback). Gaps: the row has no child margin; each visible cell but the first gets the vanilla gap (10) on its
left, the vanilla panel adds its own after the row. Order: the row is `ReorderChild`ed right after `gadget`. Vanilla
spawns consumable, gadget, cyberware, leeroy, timeBank; Cyberware-EX renames cyberware to Cyberdeck and adds
Sandevistan and Berserk after it. With both present the Sandevistan cell is moved to the Cyberdeck's index; the old
index is kept and restored when the row is hidden (`SetRowVisible(false)`: quickslots off, hide empty) and in
`Destroy`. The leeroy / timeBank cells are not moved. HotkeyItem: 0.2.0 logged "0 game HotkeyItem" with
`SpawnFromExternal`; the host is `dpad_hint.inkwidget`'s own controller, so `SpawnFromLocal` is tried first
[unverified].

### Default keys 5 6 7 8 9 0

Checked in `r6/config/inputUserMappings.xml` / `inputContexts.xml` (2.51): IK_5 .. IK_0 map `Keyboard_5 ..
Keyboard_0` (context UI_Keyboard_Numbers, included by UIExploration; no script reads them). IK_8 / IK_9 also map
`prior_sub_menu` / `next_sub_menu` (UIShared, `SIEJADependent`), IK_9 / IK_0 `thumb_press_left/right` (UIMenu): menu
actions; the 0.1.9 key guard ignores slot keys in menus. No other mod of the repository binds them. Mod Settings keeps
a stored value, so a user who saved the page keeps F6 / F10 / F4 (README).

### Faceplate cell only when owned (issue #17)

The minigrid asks `InventoryDataManagerV2.IsSlotLocked(area, i, out visibleWhenLocked)` (UI data manager) for each
cell; a locked cell with `visibleWhenLocked` false is not shown (Cyberware-EX's `UpdateLocked` wrap hides it, vanilla
does the same for the quest-locked mask slot). That UI method is wrapped: EyesCW index 1, the system flag set, the slot
empty -> locked, not visible. The flag is decided once in `SpawnMinigrids` (option on, faceplate slot on, no item
with `cyberwareType` CWMask in the inventory or equipped) and cleared in `OnUninitialize`. The compact layout's counts
and its "drawn" test apply the same check. `EquipmentSystemPlayerData.IsSlotLocked` (equip choice, slot pass, load) is
not touched, so data and save stay; an equip into slot 1 (our face equip rule) still works.

### Crosshair during Berserk with a gun (issue #17)

The crosshair controllers (`gameuiCrosshairContainerController` and the per-weapon `gameuiCrosshairBaseGameController`
subclasses) never check Berserk in script. The Berserk status effects carry gameplay tag "Berserk", and
`PlayerPuppet`'s status-effect callbacks then set `UIGameData.BerserkActive` and `PushGameContext(UIGameContext.Berserk)`
(pop on removal). HUD entries are shown per game context by native HUD data, so the crosshair hides with that context
[inferred]. From the tick: Berserk active, option allowed (`CPBerserkRanged.Allowed`) and a ranged weapon in the hands
(`GameObject.GetActiveWeapon` + `WeaponObject.IsRanged`) -> `PopGameContext(Berserk)`, flag set; melee again or option
off -> `PushGameContext(Berserk)`, flag cleared. When Berserk ends while lifted, the wrap of `UISystem.PopGameContext`
skips vanilla's pop (reads the flag only) and the next tick clears the flag. Assumption: Berserk cannot restart within
one tick (0.25 s) of its end (charge, cooldown); the model test covers the sequences under that rule. Other HUD parts
that only show in the Berserk context hide while a gun is held.

### Skeleton slots 4 to 7 take no item (issue #17; cause and fix in v0.2.3 below)

Owner: with skeleton raised to 7 through Cyberware-EX, an item picked for slots 4 to 7 does not go in and drops out of
the list until the slot is reopened; frontal 9, integumentary 7, circulatory 7 work at their high indices. Checked:
- The equip path is the same for every area: insta-swap -> `EquipCyberware` -> Cyberware-EX's `GetSlotToEquipe`
  (lowest unlocked empty cell, index 3 here) -> `EquipRequest` -> `EquipItem(item, 3)`. `IsEquippable` /
  `CheckEquipPrereqs` (attribute prereqs) do not depend on the index. The placement slot comes from the item, not the
  index. `UnequipItem(area, 3)` treats index 3 as "left weapon" in every area (no effect for cyberware).
- Skeleton-only: vanilla skeleton slot records carry an `OnInsertion` package with a `PowerUpCyberwareEffector`
  (`targetEquipSlotIndex` 0..2); Cyberware-EX creates `EquipmentArea.MusculoskeletalSystemCW_Slot_<i>` at run time
  with a cloned power-up effector per index (`CreatePowerUpRecord`). `EquipItem` applies it after setting the slot
  (`ApplySlotGLPs`); with `Tech_Central_Milestone_3` level 3 the effector sends a `ReplaceEquipmentRequest` to swap
  in the item's side upgrade, and its `Uninitialize` removes the item in its slot from the inventory when that item has
  no side upgrade. This is the most likely place, not proven.
- Layout: skeleton is the only body part split across the two sides (slots 1-4 left, 5-7 right), but slot 4 is in the
  vanilla grid and fails too, and the pick goes to the lowest empty index anyway.
0.2.1 logs per equip: item name, target slot, array size, the slot's record (present, number of OnInsertion
packages), lock state, and two event hops later whether the item landed (`did NOT land` with the same details). The
0.2.0 lines had no item name because `TDBID.ToStringDEBUG` returns an empty string in the release game. The spacing of
the 7-cell skeleton row ("a bit off") was not reproduced from the scripts (no screenshot); unverified.

### Threads (v0.2.1)

New hooks: `InventoryWeaponDisplayController.IsLeftWeapon` / `GetSlotName`, `gameuiInventoryGameController
.GetCategoryHeader`, `InventoryDataManagerV2.IsSlotLocked`, `RipperDocGameController.OnUninitialize` (UI thread, only
read); `UISystem.PopGameContext` (may run from a status-effect event: only reads the flag). Flags are written only on
the UI thread at screen open / close (faceplate) or from the tick (Berserk context).

### In-game test checklist (v0.2.1)

- Click an empty quickslot cell: list titled "Quickslot n" with healing items, grenades, food, drinks, abilities;
  pick -> the cell and the HUD cell show it, the game's grenade cell is unchanged; reopen: the list skips it.
- Quick Access: `[healing][grenade][5][6] / [7][8][9][0]`, aligned with the Cyberware section; no pistol icons;
  with the option off the vanilla layout.
- HUD: our cells the same size and gap as the game's, keys on one line; order healing, grenade, ours, Sandevistan,
  Overclock, Berserk; with quickslots off the Cyberware-EX order is back. HUD item display inside our cells.
- Keys 8, 9, 0 use slots 4 to 6 in the world; in the inventory they do not use a slot.
- Faceplate option: no faceplate owned -> no Faceplate cell, layout without it; own one -> the cell is back on the next
  open; an equipped faceplate always shows it.
- Berserk with a gun: crosshair visible; switch to melee: Berserk HUD back; Berserk ends: no stuck HUD state.
- Skeleton slots 4-7: send the "insta-swap: ..." lines.

## Implementation notes (v0.2.2): arm switching (issue #17)

Owner report: Arms at 2+ slots with Gorilla Arms plus Mantis Blades (or plus a Projectile Launcher): equipping an arm
while not holstered draws it; after holstering, key 4 drew the Gorilla Arms and there was no way to switch.

### How the game picks the arm (2.51 scripts, Cyberware-EX 1.7.2 source)

- Key 4 = input action `WeaponSlot4` (`IK_4`, `overridableUI="weapon4"`). The upper-body state machine reads it in
  `ProcessWeaponSlotInput` (tap, or hold = `FirstEquip` animation), only in states where weapon switching is allowed,
  and queues `EquipmentSystemWeaponManipulationRequest(RequestWeaponSlot4)`.
- `EquipmentSystemPlayerData.GetItemIDfromEquipmentManipulationAction` -> `GetWeaponSlotItem(WeaponSlot.MeleeSlot)`:
  wanted = `GetMeleewareOrFistsItemID()` = `GetActiveMeleeWare()` or the fists. If wanted is the item in
  `AttachmentSlots.WeaponRight`, `unequip = true` (holster). The request is ignored while the left hand uses a healing
  item or gadget (`ConsumableItem_Record` / `Gadget_Record` in the left active slot).
- `GetActiveMeleeWare()` = the **first** ArmsCW slot whose item has category `Weapon`. Mantis Blades, Gorilla Arms and
  Monowire are category Weapon (records inherit `MeleeWeapon` / `Base_Fists`; tags `MeleeWeapon`, `Meleeware`); the
  Projectile Launcher is category `Cyberware`, type `Cyb_Launcher`, tag `ProjectileLauncher`. So with two melee arms
  the first slot always wins: the owner's report.
- The Projectile Launcher is used from the grenade key: `GetActiveCyberware()` returns the RB hotkey item when it is a
  `Cyb_Launcher` (else the first launcher in ArmsCW); the left-hand cyberware state machine draws it. Cyberware-EX's
  `UpdateQuickWheel` wrap keeps an equipped launcher in the RB hotkey. That is the only way Cyberware-EX exposes it;
  the mod leaves it there and never cycles into it.
- Cyberware-EX does not change the pick: `GetActiveMeleeWare` stays vanilla (its `RadialWheelController
  .GetValidCombatCyberware` replacement uses it), its `UpdateArmSlot` replacement takes the first non-launcher arm in
  slot order for the holstered-arm look (`HolsteredItem` in `AttachmentSlots.RightArm`), and its glam-doc code uses
  `GetActiveItem(ArmsCW)` (the area's `activeIndex`).
- How a melee arm becomes the active weapon: `WeaponManipulation(Right, arm)` -> `SetSlotActiveItem`,
  `UpdateEquipAreaActiveIndex`, `SetLastUsedItem` (for `MeleeWeapon` items: persistent `m_lastUsedStruct
  .lastUsedMelee` and `lastUsedWeapon`) -> `SendPSMWeaponManipulationRequest(Equip)`; the state machine does the
  animation. The weapon wheel instead queues `DrawItemRequest {itemID}` -> `DrawItem`: ArmsCW `activeIndex`,
  `SetSlotActiveItem(Right)` if `CheckWeaponAgainstGameplayRestrictions`, `SetLastUsedItem`, then
  `RequestSlotActiveWeapon` (same `WeaponManipulation`). Before queuing, the wheel refuses on the status tags
  `NoCombat`, `FirearmsNoSwitch`, `ShootingRangeCompetition`, `Fists`, `FirearmsNoUnequipNoSwitch`, and `NoArmsCW` for
  every arm except Gorilla Arms.
- Holster = action `HolsterWeapon` (`IK_B`), independent of key 4.

### What the mod does (`Arms.reds`)

1. **The remembered arm:** a wrap of `GetActiveMeleeWare` returns the game's own `lastUsedMelee` when that item is a
   melee arm still equipped in ArmsCW, else the vanilla first arm. Nothing of the mod's is stored: the game writes
   `lastUsedMelee` on every draw and keeps it in the save. Key 4, Berserk's melee draw
   (`RequestLastUsedOrFirstAvailableMeleeWeapon` already uses `lastUsedMelee`), scrolling and the weapon wheel then
   agree.
2. **Cycle on key 4:** a wrap of `GetWeaponSlotItem(MeleeSlot)`: with the option on, the left hand free, 2+ melee arms
   and one of them in the right hand, it returns the next arm in slot order that passes
   `CheckWeaponAgainstGameplayRestrictions(arm, true)` (skips e.g. Mantis Blades under `NoArmsCW`) with `unequip =
   false`. Otherwise vanilla. The request is still the game's key-4 request from the state machine, so the game's own
   gating and buffering of weapon switches apply. A switch posts a Handoff callback (op `ArmSwitched`) that shows the
   name next frame.
3. **Next-arm key** (`CyberpsychoNextArm`, Combat context only, default Num 5): start = after the arm in the hand, else
   after the remembered arm, else the first (`CPLogic.ArmKeyStart`); the wheel's refusals and the restriction check;
   then the wheel's `DrawItemRequest`. Safe moment (`CPLogic.ArmSwitchState` on the player state machine blackboard):
   draw now when upper body is Default or Aim, no melee attack / block / hold / equip, no grenade, no healing item, no
   launcher action, no takedown; wait (retried from the 0.25 s tick, up to 2 s) while busy; give up in a vehicle,
   scene tier 2+, swimming or while carrying a body. One press = at most one draw.
4. **Notice:** `CPToastPlain` = the HUD's message line (`UI_Notifications.OnscreenMessage`) with the arm's localized
   name only, 1.5 s, no mod prefix.

Decisions: cycling replaces holster-on-4 only while 2+ melee arms are equipped (B still holsters); the own key from
empty hands draws the arm after the last used one (its name is "next arm"); the launcher is not part of it; option
off = every hook returns the vanilla value. Not wrapped: Cyberware-EX's `UpdateArmSlot` (a replaced method; its
holstered look comes from the first arm slot, cosmetic).

### Save safety

No `EquipItem`, `UnequipItem`, hotkey, fact or slot-array change. The only state the game writes is what it writes
whenever the player draws an arm (`lastUsedMelee`, ArmsCW `activeIndex`, the hands' active items), by the game's own
request. Removing the mod: `GetActiveMeleeWare` is vanilla again (first arm); nothing to clean up.

### Threads (v0.2.2)

`GetActiveMeleeWare` and `GetWeaponSlotItem` run wherever the equipment system runs (requests, UI, state machine): they
only read (settings, slots, the right-hand item, restriction checks) and change their own return value; the name
message goes through the Handoff. The own key's waiting draw (`CPArmState.m_pending`) is written only by the input
listener and the tick. Audited in `tests/test_thread_audit.py` (`ArmThreadTests`).

### Unverified (needs the game)

- A direct switch from one melee arm to another (the game never does this itself): expected to play the normal
  unequip + equip like any weapon change.
- The holstered-arm look with Cyberware-EX after using the second arm (likely the first arm's look until drawn).
- Whether `CheckWeaponAgainstGameplayRestrictions` queues its "action blocked" notice during the candidate scan under
  `NoWeapons` (vanilla key 4 does the same once).

### In-game test checklist (v0.2.2)

- Arms 2 with Gorilla Arms (slot 1) and Mantis Blades (slot 2): 4 draws Gorilla, 4 again Mantis (notice "Mantis
  Blades"), 4 again Gorilla; B holsters; 4 draws the last one used.
- Same with a Projectile Launcher instead of a second melee arm: 4 draws/holsters the melee arm as in the game; the
  launcher stays on the grenade key.
- Num 5 with a gun out: draws the arm after the last used; during a melee combo it switches right after the combo;
  in a car nothing happens (fail sound).
- Option off: 4 always draws the first melee arm and holsters on the second press.
- Berserk with two melee arms: Berserk draws the last used arm; 4 cycles during Berserk.

## Implementation notes (v0.2.3): skeleton slots 4 to 7, full HUD in Berserk (issue #17)

### Skeleton slots: what is skeleton-only in an equip (2.51 scripts, Cyberware-EX 1.7.2 source)

Everything index-dependent in the generic path was ruled out: `EquipItem` / `IsEquippable` / `CheckEquipPrereqs`
do not read the index (skeleton items have no `placementSlots`, so the "left weapon" index 3..5 rule does nothing),
Cyberware-EX's `GetSlotToEquipe` picks the lowest unlocked empty cell, and its run-time slot records
(`EquipmentArea.MusculoskeletalSystemCW_Slot_<i>`) have no unlock prereq. Frontal cortex 9, integumentary 7 and
circulatory 7 use the same path and work. Two things are skeleton-only:

1. **Slot power-up (data):** every skeleton slot record has `OnInsertion` = a package with a
   `PowerUpCyberwareEffector` (`targetEquipArea`, `targetEquipSlotIndex`). Cyberware-EX builds one per extra index at
   run time (`CreatePowerUpRecord`: `CloneRecord(Effectors.PowerUpCyberwareEffector)`, new `GameplayLogicPackage`).
   `EquipItem` applies it after setting the slot (`ApplySlotGLPs`). `ActionOn` ->
   `PowerUpCyberwareInSlot(owner, area, index)`: with `Tech_Central_Milestone_3` (License to Chrome) at level 3 and an
   item with `sideUpgradeItem`, it queues a `ReplaceEquipmentRequest` (slot index, the "2" record, add to inventory,
   keep the original, transfer parts). Its `Uninitialize` deletes the item in the slot when that has no side upgrade
   (the "2" copy). Vanilla's perk hook `HandleAddingPerkLevel` powers up indices 0..2 only; Cyberware-EX's wrap
   (`ApplyAreaPowerUps`) all of them.
2. **Screen (UI):** `RipperDocGameController.HandleItemEquipped` returns early when the filter area is the skeleton,
   `m_isMusculoskeletalUpgrade3Unlocked` (perk >= 3, read in `Init`) and the equipped item has a side upgrade: it
   stores the side upgrade record in `m_handleItemEquippedOnItemAdded` and finishes only when
   `OnUIInventoryItemAdded` sees that record (the boosted copy given by the replace request). Until then: no
   `PreparePlayerItems` / `UpdateMinigrids` / `RefreshInventoryNextFrame`, `m_isInEquipPopup` stays true,
   `m_hasEquipEventTriggered` stays false (our insta-swap and vanilla refuse the next equip). `FilterItem` hides an
   original whose boosted copy is equipped (`IsSideUpgradeEquipped`, by record).

So the owner's symptom (slot looks empty, item gone from the list until the screen is rebuilt, every extra slot
fails, the vanilla three work) matches "the screen waits for a boost that never comes" in the extra slots, which
needs the perk at level 3 and Cyberware-EX's cloned power-up not producing the copy. Why the clone does not run
could not be shown offline (record, package and flats look right) [inferred, not proven; the owner's perk level is
not known]. The other candidate (the item really not landing) is covered by the same watcher.

### Fix (`Anywhere.reds`, "equip watcher")

- `@wrapMethod(RipperDocGameController) EquipCyberware`: reads the target (`GetSlotToEquipe`) before vanilla (which
  resets `m_hoverArea`), then for a sent request queues a `CPSwapCheck` event with the item, area, target, the side
  upgrade record and `waitsForBoost` (= the screen's own condition). The insta-swap calls the same method, so ripperdoc
  and inventory are covered.
- One event per frame, `CPLogic.SwapWatchAction(hop, inSlot, waitsForBoost, extraSlot, kicked, uiDone)`:
  `inSlot` 1 = the item in the target (or any) slot, 2 = its boosted copy in the target slot, 0 = neither;
  `uiDone` = `m_hasEquipEventTriggered`. Done when the screen finished; at frame 20 in an extra slot (index >= area
  record count) with the original still there and the boost expected: `PowerUpCyberwareEffector
  .PowerUpCyberwareInSlot(player, area, index)` once (the vanilla call; it only acts on an item with a side upgrade,
  so a slot that already holds the copy is left alone); at frame 90: not landed -> log, notice, screen recovery;
  landed but the screen still waits -> log, screen recovery.
- Recovery = `HandleItemEquipped`'s own end steps: `m_isInEquipPopup` / `m_isPurchaseEquip` false,
  `m_hasEquipEventTriggered` true, `m_handleItemEquippedOnItemAdded` cleared, `PreparePlayerItems`, both bars,
  `UpdateMinigrids`, `RefreshInventoryNextFrame`. The item never leaves the inventory in a failed equip, so the
  refreshed list shows it again.
- 0.2.1's check counted only the item ID, so a boosted copy was reported as "did NOT land"; the copy now counts.

Save safety: the mod changes no slot array, record or item; the only data action is the game's own power-up request
for one slot (what the game does on the perk's level 3). Removing the mod leaves nothing. A double power-up (the
clone running late after ours) replaces the copy by a fresh copy (the old copy is the game's derived item, the
original stays); the 20-frame wait makes it unlikely. Open point [unverified]: if the cloned package really never
runs, its `Uninitialize` does not run on unequip either, so a boosted copy taken out of slots 4 to 7 may stay in the
inventory (vanilla deletes it there); the original is visible again either way. loot-and-crafting's "Clean up stray
boosted copies" turns such a copy back into the base item.

### Berserk: full HUD (`Berserk.reds`)

Source: `base\gameplay\gui\prototype_hud.inkhud` (the main HUD layer, WolvenKit.CLI unbundle + serialize), field
`gameContextVisibility` of each of its 72 `inkHudWidgetSpawnEntry`. Entries visible in context `Berserk`:
`player_health_bar`, `dpad_hint`, `minimap`, `interactions_root`, `fps_counter`. Every other entry with `Default` is
hidden while `UIGameContext.Berserk` is on the stack: `crosshair`, `ammo_counter`, `hit marker`, `damage_digits`,
`damage_indicator`, `mappins` (world markers incl. loot), `mappins_cyberspace`, `quest_list`, `gps`,
`stealth_indicator`, `scanner`, `scanner_details`, `quickhacks`, `wanted_bar`, `boss_healthbar`, `cooldown`,
`items_notification_queue`, `onscreen message`, `activity_log`, `bottom_hints`, `input_hint`, `subtitles`, ...
No entry is Berserk-only. So `want` is now `CPLogic.BerserkHudWanted(active, allowed)` (option on, only Berserk
carries "Melee"), independent of the weapon in hand; the pop/push/forget machine (`BerserkHudAction`, the
`PopGameContext` wrap) is unchanged. Berserk's look is a status-effect VFX (`perk_edgerunner`, Screen effects
settings), not the context. `HotkeysWidgetController.HandleBerserkActive` (blackboard `UIGameData.BerserkActive`)
still hides the healing and grenade cells: both stay blocked by the tags `NoInhalerOrInjector` / `NoGrenadeOrGadget`.

### Threads (v0.2.3)

New hooks: `RipperDocGameController.EquipCyberware` (wrap) and the `CPSwapCheck` callback: ink controller, UI thread.
The only data action is `PowerUpCyberwareInSlot`, which queues a request on the equipment system like the vanilla
effector. The Berserk change is in the tick (game thread).

### In-game test checklist (v0.2.3)

- License to Chrome at 3, skeleton 7 (Cyberware-EX): equip into slots 4 to 7 from the inventory tab and at a
  ripperdoc; each lands (boosted name shown), the list hides the original, the next equip works. Log: "equip: ...
  into skeleton slot n", and maybe "... started the power-up for that slot".
- Same without the perk: lands at once, no power-up line.
- Unequip from slot 4 to 7: the original comes back to the list, the boosted copy is gone.
- Berserk with "Allow ranged weapons" on: crosshair, ammo, loot markers, quest list visible with gun and with melee;
  option off during Berserk: reduced HUD back; Berserk ends: normal HUD, nothing stuck.

## Implementation notes (v0.2.4): owner test of 0.2.3 (issues #26 and #17)

Sources: the owner's screenshots and `cyberpsycho.log` of 0.2.3, the decompiled 2.51 scripts, Cyberware-EX 1.7.2
source (MIT), `slots.inkwidget`, `dpad_hint.inkwidget`, `shadow_icons.inkatlas`, `mappin_icons.inkatlas` (WolvenKit
CLI unbundle, serialize, export to PNG), REDmod tweaks (`ui/icons/*.tweak`, cyberware records), Mod Settings 0.2.38
source (`SettingsSelectorControllerKeyBinding` wraps).

### Cyberware screen: the item goes into the clicked cell (`Anywhere.reds`, `Face.reds`, issue #17)

The 0.2.3 log disproved the "boost never comes" idea: every License to Chrome copy arrived after 1 to 3 frames. The
picks landed in the wrong slot ("Spring Joints into skeleton slot 3 (empty)", "Bionic Joints into slot 4 (empty)",
then two more "into slot 4 (holds an item)"). From the scripts:

- a click on a cell only selects it: `OnPreviewCyberwareClick` -> private `SetMinigridSelection(controller)` ->
  `grid.SelectSlot(grid.GetSlotIndex(controller))`, where `GetSlotIndex(controller)` is the cell's **position** in
  `m_gridData`;
- the equip asks `CyberwareInventoryMiniGrid.GetSlotToEquipe(item)`. Vanilla and Cyberware-EX's replacement both
  return a cell of the same `cyberwareType`, else the **lowest empty unlocked** cell, and only when none is empty the
  selection (a position, `m_selectedSlotIndex`), else 0. Every grid refresh (`UpdateData`) clears the selection.
- So the clicked cell is ignored whenever any slot is empty. The compact layout's rows only reparent widgets;
  `m_gridData` and each cell's own slot index (`InventoryItemDisplayController.GetSlotIndex()`, set in `Setup`) stay
  as the game built them. Why the last two picks hit slot 4 exactly cannot be read from the scripts (a lower empty or
  locked cell, or a selection left from an earlier click); the log line now names the clicked cell.

Fix: `CPLogic.CellEquipTarget(sameType, picked, wrapped)`: the slot of an unlocked cell with the same
`cyberwareType` (not "None") first (the game's replace rule), then the selected cell's **own** slot index if it is
unlocked, else the game's answer. Applied in the existing `GetSlotToEquipe` wrap (before the face rule), so the
ripperdoc, the inventory tab and insta-swap all use it. Every split also checks that position i holds the cell of
slot i and logs a mismatch ("screen: ... position n holds the cell of slot m"). The 0.2.3 equip watcher stays (it
only acts when the screen really waits; harmless otherwise) and its log line gains "clicked cell slot n (position
m)". Tests model all split areas (frontal 5 + 4, skeleton 4 + 3, others) and Cyberware-EX's rule.

### Keys: six slots, Overclock / Berserk unassigned, one-time migration (`Settings.reds`, `Quickslots.reds`)

- `CPLogic.MaxQuickslots()` = 6: slider 1 to 6, keys 5 6 7 8 9 0, actions `CyberpsychoSlot1..6` (7 and 8 removed
  from the input file and the settings; values Mod Settings stored for them are ignored). "Clear a slot" keeps the
  value 9 for "All slots".
- Overclock and Berserk keys default to `IK_F24` (input file too; v0.2.5: `IK_None` in the input file crashed the game at startup, so the
  "unassigned" placeholder is F24, a key code no normal keyboard has; `CPLogic.KeyAssigned` treats None and F24 as unset). Mod Settings has no "unbind" entry,
  but its key row resets to the default on `unequip_item` (R / middle mouse, `SettingsSelectorControllerKeyBinding
  .ResetValue` -> `RestoreDefault`), so with a default of none the reset clears the key. No extra bool was needed.
- Migration: Mod Settings keeps a stored value even when the class default changes, which is why the owner still had
  F6 / F10 / F4 / Num 1 / Num 2 after 0.2.1. `CPMigrateKeys()` walks the mod's `ModConfigVarKeyBinding` vars and
  moves a value only when it equals the exact old default of that field (`CPLogic.MigratedKey`: slot 4 F6 -> 8,
  slot 5 F10 -> 9, slot 6 F4 -> 0, Overclock Num 3 -> none, Berserk Num 4 -> none); any other value is the owner's
  choice and stays. It runs from the quickslot tick outside menus, never in a settings callback, compares before it
  writes, skips while Mod Settings has unsaved changes, and marks the save with the fact `cyberpsycho_keys_v024` once
  Mod Settings took the check, so it runs once per save.

### Slot items: no OS cyberware, Optical Camo, the launcher fires (`Quickslots.reds`)

- `CPLogic.QsKindFor(typeCode, area)`: heal items, grenades, launcher, food / drinks / boosters with a use action,
  and `Cyb_Ability` outside the operating system and the face. That leaves Optical Camo (`OpticalCamo*`,
  integumentary, `objectActions = CyberwareAction.UseOpticalCamo*`). Other `Cyb_Ability` records: KERS (operating
  system) and the faceplate (`MaskCW*`, face; used with the ability key's hold in vehicles), both out. Sandevistan,
  Berserk, cyberdeck are not accepted any more (owner); `Resolve` empties a slot that still holds one (log line).
  Projectile Launcher and Blood Pump stay (single active cyberware, not OS; Blood Pump heals).
- Optical Camo: `ItemActionsHelper.UseItem(player, item)` (the item's own custom action, as the ability key does for
  Sandevistan / Berserk). HUD: pool `OpticalCamoCharges`, active from stat `OpticalCamoIsActive`.
- Projectile Launcher fires at once: `EquipmentSystemWeaponManipulationRequest(RequestLeftHandCyberware)`. The
  equipment system resolves it with `GetActiveCyberware()`, which returns the RB item if it is a launcher, else the
  launcher in any arm slot, so the grenade key is not touched. The left-hand cyberware state machine then decides by
  the gadget button: `LeftHandCyberwareQuickActionDecisions` enters when `UseCombatGadget` is 0 and the item has the
  tag `QuickAction` (the launcher has `QuickAction` and `ChargeAction`), i.e. one quick shot [inferred, not seen].
  Checks before: a charge (`GetProjectileLauncherCharges`) and the grenade-throw checks (`CanThrowNow`: left hand
  free, no scene, gadget key not restricted). No script in 2.51 sends this request itself (the game's own path is
  input-driven, native).

### Chooser filters (`InventoryQuickAccess.reds`)

The item mode's filter row is `ItemCategoryFliterManager` + `BackpackFilterButtonController` (library item
`filterButtonItem`) + `ItemModeGridView.SetFilterTypeAndSortMode`. For the game's own grenade cell
`SetupFiltersToCheck` clears the manager (no categories, so only the "All" fallback). For our cells the list builder
now registers Grenades, Consumables, Cyberware (the game's tag tests: `Grenade`, `Consumable`, `Cyberware`),
lets `UpdateAvailableItemsGrid` find the present ones, sorts, inserts All items in front and spawns the buttons. The
active filter is the data view's (reset to All items by `SetupMode` whenever a chooser opens, so nothing leaks into
the game's choosers) if it is still present (`CPLogic.ChooserFilter`). The game has no separate "healing" or "food"
category: healing items, food, drinks and boosters are all Consumables (decision: keep the game's categories and
icons rather than own buttons).

### Key label in the inventory cell

The cell (`slots.inkwidget` `itemDisplay`) is a 216 x 194 canvas with an hpanel `itemWrapper`: rarity stripe 23,
padding 2, then the frame flex `container`. 0.2.0 to 0.2.3 put a 56 x 56 box at (10, 8) of the canvas (over the
stripe) and centred the key icon in it, so wide icons (F10, Num Pad 1) stuck out and touched the frame. The box is
now a child of `itemWrapper/container` (fallback: the canvas with the frame offset 25), fit to content, at 10 / 10
from the frame's top and left edge, and the icon is pinned to its top left.

### HUD item display (`QuickslotHud.reds`)

`dpad_hint.inkwidget`: `HotkeyItem` root flex 100 x 100 (anchor TopLeft, HAlign / VAlign Center), its `container`
flex has margin left / top 100, `CounterCanvas` margin top 110. The vanilla cell spawns it into `itemSlot` (a 100 x 100
canvas, anchor Centered) inside `item_wrapper` (a flex) and leaves its layout alone. 0.2.3 put the slot into a canvas
frame and called `SetAnchor(Fill)` on the spawned root; the owner's screenshot shows icon and badge shifted by about
half a cell down and right. 0.2.4 copies the vanilla structure: the frame is an `inkFlex` (children centred by
HAlign / VAlign, still sized to the largest vanilla image), `itemSlot` is centred in it, and the spawned root keeps the
file's layout. Badge and icon then come from the vanilla display at the vanilla places [not seen yet].

### Empty-cell icon

The empty icon of every QuickSlot-area cell is `UIItemsHelper.GetSlotShadowIcon` -> `UIIcon.ItemShadow_Grenade`,
requested in `InventoryItemDisplayController.UpdateIcon` / `NewUpdateIcon`. Wraps of both re-request the setting's
icon into the same `m_itemEmptyImage` when it is visible: for our inventory cells (QuickSlot, index >= 1) and for the
HUD displays our row marks (`cyberpsychoEmptyIcon`). Candidates (Mod Settings "Empty quickslot icon"):

| Choice | Record | Atlas, part |
| --- | --- | --- |
| Pill (default up to 0.2.5; 0.2.6: None) | `UIIcon.Filter_Consumables` | `base\gameplay\gui\common\icons\mappin_icons.inkatlas`, `medicine` (the backpack's Consumables filter) |
| Food | `UIIcon.CyberpsychoQuickslotFood` (own TweakXL record, `r6/tweaks/Cyberpsycho/icons.yaml`) | `base\gameplay\gui\fullscreen\inventory\shadow_icons.inkatlas`, `consumable` (outline style, unused by the game) |
| Inhaler | `UIIcon.ItemShadow_Consumable` | `shadow_icons.inkatlas`, `inhaler` (the game's empty healing cell) |
| Plus | `UIIcon.ItemShadow_Default` | `base\gameplay\gui\fullscreen\inventory\inventory4_atlas.inkatlas`, `icon_add` |
| Grenade | `UIIcon.ItemShadow_Grenade` | `shadow_icons.inkatlas`, `granade` (0.2.3 look) |

Not chosen: `LootingShadow_Consumable` (`mappin_icons` `loot_consumable`, a filled burger), `health` (plus in a
hexagon), `johnny_pills`. Both requests are asynchronous; that the mod's (issued second) wins is assumed, not seen.

### Ability cells (`OsKey.reds`, `System.reds`)

`CPLogic.AbilityCellShown(removedFromE, ownKeyAssigned)`: a cell of an ability taken off E shows only while it has
an own key; then the cell's input display (first `inkInputDisplayController` under the cell) is set to that key. The
check runs after every vanilla refresh of the cell (`UpdateCurrentItem`, perk and vehicle callbacks); the system tick
sends the vanilla refresh signal when the options or the keys change (`CPOsKey.CellState`). Order: our row after the
grenade cell, then Sandevistan, then Cyberdeck (Overclock), then Berserk (`SetSandeFirst`, unchanged).

### Threads (v0.2.4)

New hooks: `InventoryItemDisplayController.UpdateIcon` / `NewUpdateIcon` (ink logic controller, UI thread; request
an image only). The cell-target code runs inside the existing `GetSlotToEquipe` wrap (ink controller). Key migration
and the retired-slot clearing run from the system tick (DelaySystem, game thread); the launcher request is queued
from the key listener like the grenade throw.

### In-game test checklist (v0.2.4)

- Skeleton 7: click cell 6 (overflow row), pick an item: it lands in slot 6; the "equip:" line says "clicked cell slot
  6". Same for frontal cortex cells 6 to 9. An item of a kind already installed replaces that one.
- Mod Settings after loading: slot keys 5 6 7 8 9 0, Overclock / Berserk keys empty; log "settings: ... was the old
  default". Set Overclock to a key, reload: it stays. Reset a key with R: it is empty again.
- Inventory: key labels at the same inset in every cell; chooser shows All / Grenades / Consumables / Cyberware and
  filters; no Sandevistan, Berserk, cyberdeck; Optical Camo listed when installed; each empty-icon choice.
- HUD: icons centred in our cells, count badge where the game's cells have it; launcher slot fires once; Optical Camo
  slot cloaks; Overclock / Berserk cells hidden without keys, shown after Sandevistan with their keys.

## Implementation notes (v0.2.6): owner test of 0.2.5 (issues #29 to #34)

Sources: the owner's 0.2.5 log and report, the decompiled 2.51 scripts (redscript 0.5.32 `decompile -m code`, whose
loops are reliable; the 1.0.5 decompile renders some `while` loops as `if`), `slots.inkwidget` (WolvenKit CLI
serialize, controller field `HandleRefId`s resolved to widget names), REDmod tweaks (`status_effect/camos.tweak`,
`object_actions/cyberware_actions.tweak`), Cyberware-EX 1.7.2 source.

### Cell stays empty after an equip (`Anywhere.reds`, issue #34)

0.2.5 log: every pick reached the clicked slot within 1 to 3 frames, and the watcher saw the screen finish the equip
(`m_hasEquipEventTriggered`), yet the cell looked empty until another cell changed. The screen's refresh is
`HandleItemEquipped` -> `UpdateMinigrids` -> every grid's `UpdateData` -> `Setup(GetPlayerAreaItems(area)[i])` per
cell; `GetPlayerAreaItems` looks each slot's item up in `UIInventoryScriptableSystem.m_playerItems`. The screen hears
of the equip through `UI_Equipment.itemEquipped` with `RegisterDelayedListenerVariant`. For skeleton cyberware with
License to Chrome at 3 it should wait for the boosted copy (`m_handleItemEquippedOnItemAdded`, set only when it saw
the original); if the delayed listener reports only the copy, it refreshes at once, before the item list holds the
new copy (the list learns it through a queued add request, then `UIInventoryItemAdded`, which refreshes only the item
list): the slot is drawn empty and nothing draws it again. Inferred; the exact order cannot be seen offline.

Fix: the watcher's "done" needs the cell too. `CPLogic.SwapWatchAction(..., cellOk, uiKnows, redraws)`: the item (or
its copy) in the slot and the screen finished -> done only if the cell whose own `GetSlotIndex()` is that slot shows
that item (`CyberpsychoCellShows`); else, once `m_uiInventorySystem.GetPlayerItem(item)` is defined, redraw
(`CyberpsychoRedraw` = `PreparePlayerItems`, both bars, `UpdateMinigrids`, `RefreshInventoryNextFrame`, i.e. the
game's own end-of-equip steps; also used by the recovery) and check again next frame; at most `SwapMaxRedraws` (3)
redraws; at the deadline a log line (6). A screen that is still waiting is not redrawn early (its own refresh comes,
or the 0.2.3 recovery at the deadline). Ripperdoc and inventory (every `EquipCyberware`).

### Empty cells: one look (`Anywhere.reds`, `Screen.reds`, issue #32)

`CyberwareInventoryMiniGrid.OnSlotSpawned`, inventory tab only: empty cell -> `SetCyberwareEmptyInInventroy` (hides
`m_hideWhenCyberwareInInventory` = background, emptyItemLines (the circuit texture), backgroundEquipped,
backgroundEquippedLines, and `m_itemEmptyImage` (the "+", `inventory4_atlas` `icon_add`); shows
`m_cyberwareEmptyImage` = `cyberwareEmptyIcon`, `fullscreen_elements.inkatlas` part `socket`) + root state
`ReadOnly`; filled cell -> `SetCyberwarePrieviewInInventroy` (faint frame, `m_isCyberwarePreviewInInventory`).
`UpdateData` only calls `Setup` -> `NewRefreshUI`, which shows the "+" and the circuit lines for an empty cell but
never hides the socket nor shows the background again. The game never redraws that tab (it is read-only); insta-swap
does. Result, matching the report: no "+" on open, "+" over the socket ("in a small square") after a redraw, plain
cells where an item was removed. Neither Cyberware-EX (it touches only `UpdateLocked` visibility and the perk icon)
nor the compact layout (reparenting) is involved.

Fix: `CPLogic.InventoryCellLook(inventory, equipAnywhere, perkCell, locked, hasItem)` after every spawn
(`OnSlotSpawned` wrap) and every redraw (`UpdateMinigrids` wrap, layout on and off): empty -> what the ripperdoc's
empty cell shows (the hide list visible, then equipped widgets off, hide-when-equipped on, show-in-empty on,
hide-in-empty off, "+" on, socket off, `ReadOnly` -> `Default`); filled -> socket off, `SetCyberwarePrieviewInInventroy`
again (idempotent), so a cell filled later matches the others. Only with insta-swap on; perk-gated and locked cells
keep the game's look; the ripperdoc is not touched (its cells never get the inventory treatment).

### Empty-cell tooltip (`Anywhere.reds`, `Settings.reds`, issue #33)

`RipperDocGameController.OnSlotHover`: an empty, unlocked cell -> `ShowCategoryTooltip(m_dollHoverArea)` (library
`RipperdocCategoryTooltip`: "No cyberware to install" + the body part's blurb, anchored at the grid's first or last
slot, which the compact layout moves) and return. New setting `hideEmptySlotTooltips` (default on): our `OnSlotHover`
wrap sets `cpSkipCategoryTooltip` around `wrappedMethod` when `CPLogic.SkipEmptySlotTooltip(option, hasItem, locked)`;
a `ShowCategoryTooltip` wrap skips that one request. Nothing is hidden afterwards; hover state, doll, hints and
gamepad navigation run as before. Installed items (`ShowCWTooltip`), perk-locked cells (`ShowCWPerkTooltip`) and the
label (`OnCategoryHoverOverEvent` -> `ShowCategoryTooltip` outside the flag) keep theirs.

### Used-up quickslot (`Quickslots.reds`, `QuickslotHud.reds`, issue #30)

0.2.0 to 0.2.5 drew an assigned slot whose item was gone as "mode 2": the game's item display hidden, the item's icon
requested into the cell's own fallback `inkImage` (a fixed box, so wide item icons were stretched) and the state
Unavailable (red frame). Now `CPLogic.SlotState` returns 0 (empty look) for `!owned`, `View` clears count and item,
and `SetSlot` has two modes only (owned item / empty look); the fallback image and badge are used only without the
game's display and only for an owned item. The slot stays assigned (facts), so the same item fills it again.

### "None" empty icon (`Settings.reds`, `InventoryQuickAccess.reds`, issue #31)

`CPEmptyIcon.None = 5`, the new default; `CPLogic.EmptyIconRecord` returns "None" for it (and for unknown values).
The field is renamed `quickslotEmptyCellIcon` so the default reaches stored settings (Mod Settings keeps a stored
value when a default changes; the old name's value is ignored). `CyberpsychoApplyEmptyIcon` hides `m_itemEmptyImage`
for "None" and remembers it (`cyberpsychoEmptyHidden`); the `UpdateIcon` / `NewUpdateIcon` wraps reset that flag (the
game has just set the image's visibility) before applying again. Frame, key label (an own widget), hover and
selection (states of the frame) are not touched.

### Optical Camo toggle (`Quickslots.reds`, issue #29)

The item's action `CyberwareAction.UseOpticalCamo<quality>` (prereq: `OpticalCamoCharges` at 100 %) applies
`BaseStatusEffect.OpticalCamoPlayerBuff<quality>` (tags `Buff`, `Cloak`, `CamoActiveOnPlayer`, `ActiveCamo`,
`CyberwareBuff`; package stat `OpticalCamoIsActive` +1, regeneration rate x0; SFX effector with a deactivation
sound). `PlayerPuppet.OnStatusEffectApplied` with `CamoActiveOnPlayer` enables the pool's decay and disables its
regeneration; `OnStatusEffectRemoved` does the reverse. The game's gadget key never ends it: with Optical Camo on RB
and the pool not full, the upper-body PSM only plays `ui_grenade_empty`. Ending = removing the effect
(`StatusEffectSystem.RemoveStatusEffect`, as `StatusEffectHelper` and the PSM do for the Cool perk camo); the pool
then regenerates from its current value, the same as after the duration. `CPQuickslots.CamoEffects` lists applied
effects with `CamoActiveOnPlayer` but not `OpticalCamoSlideCoolPerk` / `OpticalCamoGrapple` (the perks' own camo);
`CPLogic.CamoKeyAction(active, sinceStart)`: within 0.5 s of the key's own start -> ignore, active -> end, else the
item's action. The HUD cell already shows ActiveInterruptible while `OpticalCamoIsActive`.

### Threads (v0.2.6)

New hooks: `RipperDocGameController.ShowCategoryTooltip` (wrap), `OnSlotHover` / `OnSlotSpawned` / `UpdateMinigrids`
(existing wraps extended), `InventoryItemDisplayController.UpdateIcon` / `NewUpdateIcon` (existing): ink
controllers, UI thread, widgets only. The redraw runs in the watcher's own controller event. The camo end runs from
the key listener (input dispatch, game thread), like the camo start.

### In-game test checklist (v0.2.6)

- Inventory, skeleton 7 with License to Chrome: fill all seven cells one after another: each shows its item at once
  (log maybe "... its cell looked empty ...; body parts redrawn (1)"); replace a filled cell: the new item shows, the
  old one is back in the list. Same at a ripperdoc.
- Inventory Cyberware tab on open: every empty cell has the dark background, circuit lines and a free "+", no inner
  square; the same after unequipping and equipping. Insta-swap off: the game's read-only look.
- Hover empty cells (mouse and gamepad): no "No cyberware to install" tooltip; installed cyberware shows its tooltip;
  option off: the tooltip is back.
- A slot with one food item: use it: the HUD cell goes empty at once (frame and key only), no red frame; pick up the
  same food: the cell fills again. Same with a grenade and a MaxDoc.
- Empty quickslot icon: None by default (inventory and HUD cells show frame and key only); switch to Pill and back.
- Optical Camo slot: press: camo starts; press again after a second: camo ends with its sound, the HUD cell's charge
  bar refills from where it was; a quick double press does not end it.

## Implementation notes (v0.2.7): owner test of 0.2.6 (issues #35 to #40)

Sources: the owner's 0.2.6 report and log, the 2.51 scripts (redscript 0.5.32 decompile), `dpad_hint.inkwidget` and
`new_phone_assets.inkatlas` (WolvenKit CLI serialize / export), REDmod tweaks (`object_actions/cyberware_actions.tweak`,
`status_effect/camos.tweak`, `stat_buffs.tweak`, `player_cooldowns.tweak`, `breserk_advanced.tweak`,
`player_base_stat_pools.tweak`, `ui/dpad/dpad_ui_data.tweak`), the game's default `r6/config/inputUserMappings.xml`.

### HUD charge bar (`QuickslotHud.reds`, issue #35)

The vanilla cells' charge bar: `item_wrapper` (flex) > `chargebarSize` (canvas, anchor Centered, anchor point
(0.5, 0.5), HAlign Center, VAlign Bottom, render pivot (0.5, 1), an `inkMaskEffect` "Mask_0") > `chargebarOpacity`
(image `itemSlot_bg`, anchor BottomCenter, anchor point (0.5, 1), tint `DpadDefault.hoverBackgroundColor`, opacity 0
in the file). `ChargedHotkeyItemBaseController.SetRechargeProgress` sizes the canvas from `startSize` 119 x 0 to
`endSize` 119 x 116 and sets the image's opacity to `chargebarOpacity` (0.2 consumable cell, 0.12 gadget and cyberware
cells); the mask clips the fixed-size image. 0.2.6 used an own `inkRectangle` (anchor BottomCenter, anchor point
(0.5, 1), 108 wide, margin bottom -4) as a child of the frame flex; the owner saw it up and left of the frame. The flex
lays its children out by its own rules (the exact cause is not visible offline), so 0.2.7 builds the vanilla pair with
the vanilla layout values, drawn after the item display (vanilla order). A script cannot add the mask effect without
Codeware (optional for this mod), so the image gets the canvas size (`CPLogic.ChargeBarWidth / Height / Shown /
Opacity`).

### Optical Camo like Sandevistan (`Quickslots.reds`, issue #36)

Charge model (2.51): the item's `OnEquip` stats set `OpticalCamoRechargeDuration` (e.g. 75) and `OpticalCamoDuration`
(e.g. 3 + Cool attunement); the pool `OpticalCamoCharges` has max = recharge x duration; regeneration (on while no camo
effect) adds `OpticalCamoDuration` points per second (full after the recharge time), decay (on while an effect with
`CamoActiveOnPlayer` runs) removes `OpticalCamoRechargeDuration` points per second (empty after the duration). Only
the action `UseOpticalCamo<quality>` requires a full pool (`StatPoolPrereq >= 100 %`); its `startEffects` apply
`OpticalCamoPlayerBuff<quality>`. Sandevistan: `UseSandevistan` (pool > 0, `SandevistanPlayerBuff`) for the models
that can be turned on and off; `UseCooldownedSandevistan` applies `CooldownedSandevistanPlayerBuff`, which applies
`SandevistanCooldown` (duration `TimeDilationSandevistanCooldownBase`) when it ends; the HUD treats the Apogee / C4MK4
/ C4MK5 models as ready while `SandevistanCooldown` is absent. The PSM leaves Sandevistan when the pool reaches min.

With the option: `CPLogic.CamoSandeAction(active, sinceStart, percent, locked)`: 1 end (no lockout), 2 ignore
(0.5 s after the key's own start), 0 full pool -> the item's action, 3 partial pool -> `CPQuickslots.StartCamoEffect`
(the action's start effects with `CamoActiveOnPlayer`, applied with `StatusEffectHelper.ApplyStatusEffect`; also the
fallback when the action refuses), 4 refuse. The tick (`TickCamo`) ends a camo still running on an empty pool
(`CamoDrainEnd`, <= 0.5 %) and keeps `m_camoLocked` (`CamoLocked`: set at <= 0.5 %, cleared at >= 99.9 %); the HUD
cell is ready while not locked and >= 1 % (`CamoReady`). The lock is per session. The log note of #36 (`Optical Camo
ended early` then `quickslot 3: Ability`) was the key's one-line summary after the end; the end returns before any
start. The summary now carries what the press did (`m_useNote`).

### Black Lace flash (`ScreenFx.reds`, issue #37)

MaxDoc = `FirstAidWhiff*` : `InhalerBuff` (VFX `splinter_buff`, duration 0.1 s); Bounce Back = `BonesMcCoy70*` :
`InjectorBuff` (VFX `reflex_buster`). `GameObject.StartStatusEffectVFX` starts the record's VFX on apply,
`StopStatusEffectVFX` breaks them at the final removal. Black Lace `BlackLaceV0` / `V1` : `ConsumableBuff` has no VFX.
The existing `StartStatusEffectVFX` wrap starts `splinter_buff` for a Black Lace effect (option on, not
`isAppliedOnSpawn`) and posts the loop break after 0.1 s (`CPLogic.BoosterFlash`, `BoosterFlashSeconds`). Other
consumable buffs without VFX: HealthBooster, StaminaBooster, MemoryBooster, CarryCapacityBooster, OxyBooster (and their
Blackmarket_ variants), the food and drink buffs (WellFed, Sated, ...), AlcoholDebuff.

### Own ability keys under the HUD cells (`OsKey.reds`, issue #38)

The vanilla `cyberware` cell has four input displays under `buttonHints`: `LbRbHoldIndicators` (two, action
`IconicCyberware`) and `LbRb` (LB + RB) for the gamepad, and the widget `E` (action `IconicCyberware`) for keyboard
and mouse; two `inkInputActionValidityController`s (action `LeftShoulder`, one inverted) show one group. 0.2.4 to
0.2.6 set the own key on the first display found, the hidden gamepad hold indicator. Now `KeyboardKeyDisplay` (the
widget named `E`); back on the ability key, `SetInputAction(n"IconicCyberware")`. `CPLogic.GameKeyUse` holds the
game's default on-foot / vehicle keyboard bindings (2.51); `CPOsKey.KeyClash` logs an own key found there.

### Aligned rows, nervous system 7 (`Layout.reds`, `Slots.reds`, issue #39)

The right rows 3 and 4 take the left rows' tops in both variants (normal 1200 / 1500, deep 1260 / 1540). The wide right
bottom row (circulatory over 6) can no longer rise to 1456: it starts at `WideInner` 2213 (label just right of the
legs' silhouette at y 1460-1800, x <= 2190) and may end at `WideFar` 3780, up to 40 units into the x range of the
right-edge marks (from y 1712, x 3740+) [verify in game]. Geometry limits that rule out a fully clean layout for
nervous 7 + circulatory 7: the nervous row needs frames below `MeterBottom` (label >= 1260), the next row needs about
280 more, and a 7-wide right bottom row at that height cannot both clear the legs and end at 3730. `RaisedMax`:
nervous system 7; the deep row 3 holds 7 (x 157 to 1717).

### Healing items and grenades during Berserk (`Berserk.reds`, issue #40)

Berserk's tags (2.x `AdvancedBerserk*`): Berserk, GameplayRestriction, Melee, NoInhalerOrInjector, NoGrenadeOrGadget,
VehicleNoInteraction, PreventLowHealthOverlay, PreventFuryVFX. `PlayerGameplayRestrictions.IsHotkeyRestricted(game,
hotkey)` reads `DPadUIData.<hotkey>.restrictionTags` (DPAD_UP NoInhalerOrInjector, RB NoGrenadeOrGadget); callers: the
healing key, `WeaponManipulation` (RequestConsumable / RequestGadget), the vehicle key, our quickslots.
`DefaultTransition.IsUsingLeftHandAllowed` is false while melee is forced (tags Melee / Fists), which blocks the
gadget key and makes the grenade state machine unequip (`ShouldForceUnequipGrenade`). Both are wrapped read-only:
lifted while the option is on and every effect with the hotkey's tags (and Melee for the left hand) is a Berserk;
gadget key only with a grenade on RB. Other Berserk blocks, no options: ranged weapons (own option), the Projectile
Launcher and Optical Camo (gadget key), vehicle interaction, the low-health overlay, the HUD's Berserk context (the
game hides the healing and grenade cells while `UIGameData.BerserkActive`).

### Empty quickslot icon (`Settings.reds`, `Logic.reds`, issue #44)

Owner decision: Plus is the default, Pill and None are removed. None (0.2.6) hid the display's `m_itemEmptyImage`,
but the owner still saw the game's grenade silhouette in the cell, so it is dropped rather than chased further. New
enum `CPEmptySlotIcon` (Plus 0, Food 1, Inhaler 2, Grenade 3) and a new field name `quickslotEmptySlotIcon`: Mod
Settings keeps stored values by field name, so the rename is the reliable way to map every stored choice (including
the removed ones) to the new default; the cost is a one-time reset of Food / Inhaler / Grenade too (CHANGELOG).
`EmptyIconRecord` returns Plus (`UIIcon.ItemShadow_Default`) for unknown values; the "None" branch of
`CyberpsychoApplyEmptyIcon` stays as a harmless guard.

### Threads (v0.2.7)

New hooks: `PlayerGameplayRestrictions.IsHotkeyRestricted`, `DefaultTransition.IsUsingLeftHandAllowed` (state
machine, equipment requests; read-only, own return value). The Black Lace flash runs in the existing status-effect
VFX hook (read, start the vanilla effect event, post a new delay callback). The partial camo start runs from the
input listener, the drain end and the lock from the tick. The key label is set in the ink controller wraps.

### In-game test checklist (v0.2.7)

- Use a grenade / MaxDoc / Optical Camo from a slot: the cyan fill rises from the bottom of the cell's frame, exactly
  over it like the game's grenade and healing cells.
- "Optical Camo like Sandevistan" on: press, wait a second, press: camo ends, cell stays cyan, charge refills; press
  again at half charge: camo runs until empty, then the cell is red until full. Off: as in 0.2.6.
- Black Lace from a slot and from the backpack: short MaxDoc flash; option off: none.
- Overclock key T, Berserk key Z, both removed from E: their cells show T and Z; the log warns that T and Z are game
  keys. Turn the options off: E again.
- Compact layout with nervous 7, circulatory 7: arms beside the nervous row, circulatory beside the integumentary row,
  nothing over the legs or the meters; check the right screen edge at the circulatory row. Inventory and ripperdoc.
- Berserk with the two options on: healing key and grenade key work, quickslot healing and grenades work; Optical
  Camo and the launcher stay blocked. Options off: blocked as in the game.

## Implementation notes (v0.2.8): owner test of 0.2.7 (issues #35, #38, #59, #60, #61)

Sources: the owner's 0.2.7 report, log and screenshot, the 2.51 scripts (redscript 0.5.32 decompile),
`dpad_hint.inkwidget`, `buttonhints.inkwidget`, `dpad_style.inkstyle`, `new_phone_assets.inkatlas` / `.xbm`,
`mappin_icons.inkatlas` / `.xbm`, `base_inhaler_item.ent` / `.app` (WolvenKit CLI unbundle / serialize / export), REDmod
tweaks (`items/consumables/{schema,inhalers,longlasting}.tweak`, `object_actions/item_actions.tweak`,
`new_perks/body_new_perks.tweak`, `prereqs/rpg_prereqs.tweak`, `ui/icons/filters.tweak`).

### Own ability keys: bound to the own action (`OsKey.reds`, issue #38)

0.2.7 wrote the own key into the keyboard label (widget `E`) with `SetInputKey`; the owner still saw E. In the file
that display has `inputActionName` IconicCyberware, while the display of `ButtonHintListItem` (`buttonhints.inkwidget`)
that the mod's quickslot key icons use has `None`, and those icons show their key. So an `inkInputDisplayController`
bound to an action draws that action's key and ignores `SetInputKey`. The label is now bound to the own Input Loader
action (`SetInputAction(n"CyberpsychoOverclock")` / `n"CyberpsychoBerserk"`), like every vanilla HUD label
(`GenericHotkeyController.InitializeButtonHint`: `SetInputAction(n"UseCombatGadget")` etc.). The game then resolves the
key bound to that action (mapping `CyberpsychoOverclock_Button`, `overridableUI` = the Mod Settings field) and keeps it
across its own HUD updates and input-device switches. A changed key unbinds the label first (`CPLogic.OwnKeyRebind`).
Back on the ability key: `SetInputAction(n"IconicCyberware")`. Gamepad: the LB + RB hint stays (the own keys are
keyboard keys). Assumed, not seen: the display resolves an Input Loader action like a vanilla one.

### Straight charge fill (`QuickslotHud.reds`, `Logic.reds`, issue #35)

The frame picture `itemSlot_fg` (123 x 115 px, drawn 123 x 116) measured from the exported texture: a 2 px line;
inside it x 2 .. 120, y 2 .. 112; top-left corner cut at 45 degrees (inner edge x = 17 - y, outer 14 - y), top-right
(inner edge x = 96 + y exclusive, outer 99 + y), bottom-left cut from y 104 plus a small tab under y 108, rounded
bottom-right (rows 110 to 114). `itemSlot_bg` (120 x 112) is a solid silhouette of the same shape. Options weighed:
clipping a full-size picture needs a mask (`inkMaskEffect`, Codeware only from scripts; `inkScrollArea
.SetUseInternalMask` exists but whether it clips in the HUD and how its content is placed cannot be checked offline),
so the fill is two `inkRectangle`s in a canvas laid over the frame like the frame pictures: the body from the charge
line (y = 113 - 111 x charge) down to y 104, from `max(2, 17 - top)` to `min(121, 96 + top)` (as wide as the frame at
the charge line, so its top corners stay inside the cut corners), and the foot y 104 .. 113 from x 16. The tests
check every charge in steps of 0.001 against the measured outline (`frame_outline`). Same tint binding
(`DpadDefault.hoverBackgroundColor`) and opacity (0.2 / 0.12) as the vanilla bar, on the canvas.

**0.2.9 (owner: the fill "changes size suddenly inside"):** with the body as wide as the frame at the line, the whole
fill down to y 104 narrowed (right edge by up to 25, left by up to 15 units) once the line entered the cut corners
(y < 25). Now the body runs from `max(top, 25)` at full width (2 .. 121), and the cut zone y 0 .. 25 is
`ChargeBands` (5) steps of `ChargeStep` (5) rows; step i covers y `25 - 5(i+1)` .. `25 - 5i`, shown when the line is
above its bottom, from `max(top, its top)` down, with a fixed width: the frame's width at its top row (so every row of
the step is inside the frame). Only the top step's height follows the line. Tests: the filled area never decreases
with the charge (the 0.2.8 placement fails this, kept as `charge_fill_rects_028`), each row below the line keeps its
width when the line rises, the body is always full width, no two rectangles overlap, all inside the outline.

### HUD cells during Berserk (`Berserk.reds`, `Settings.reds`, issue #60)

Two vanilla mechanisms hide them: `HotkeysWidgetController.HandleBerserkActive` (UIGameData.BerserkActive; on attach
from the BerserkBuff tag) hides car, radio, healing and grenade cells and, when Berserk ends, shows car and radio and
sends `UI_Hotkeys.ModifiedHotkey` DPAD_UP / RB; `ChargedHotkeyItemConsumableController` /
`ChargedHotkeyItemGadgetController.UpdateCurrentItem` show their root only while `!IsBerserkActive()`. With "Keep the
HUD cells" (default on) both are followed by the opposite step (car and radio visible, hotkey refresh sent, the item
cells shown by the vanilla rule minus Berserk). The cell look: `GenericHotkeyController.ResolveState` -> "Unavailable"
while `IsAllowedByGameplay` finds an effect with the hotkey's restriction tags (it reads the tags directly, not
`IsHotkeyRestricted`), and the charged cells also while below one charge. `dpad_style.inkstyle` Unavailable:
borderColor MainColors.MildRed, hoverBackgroundColor (the charge fill) MainColors.Red; Default: Blue; Active*:
ActiveBlue. The owner's red fill on our cells during Berserk is this state (`CPLogic.SlotState` 2: the item is blocked,
`canAct` false), the same the vanilla cells use; no Berserk colour theme. `IsAllowedByGameplay` is wrapped to also
answer yes while `CPBerserkItems.Lifted` lifts that hotkey, so with the allow options on the vanilla cells look usable.

### Black Lace with the inhaler animation (`BlackLace.reds`, `Healing.reds`, `blacklace.yaml`, issue #59)

Vanilla MaxDoc path: `RequestConsumable` draws `GetActiveConsumable()` (container item, else the healing hotkey's)
into WeaponLeft; a Consumable-category item there adds the `Consumable` state machine; `ConsumableStartupEvents`
takes the container item (sets `consumableBeingUsed`), `ChangeConsumableAnimFeature` sets `consumableType` by item
type (Injector 0, Inhaler 1; scale 1.15, 1.5 in combat with Tech_Left_Perk_2_3), bumps
`PlayerPerkData.StartedUsingHealingItemOrCyberware` (prereq of Body_Central_Perk_1_4, a mitigation buff);
`ConsumableUseEvents` calls `ItemActionsHelper.UseHealCharge` at `castPoint` (only caller) and unequips at
`removePoint`; the use ends after `cycleDuration` or at once (`forceExit`) when the item is gone. Black Lace
(`Items.BlackLaceV0/V1`, Con_LongLasting): placement WeaponLeft and equip area Consumable from the schema,
`appearanceName "drug_1"`, but `entityName ""`, schema timings 0.5 / 0.9 / 0.9, no UseHealCharge action (its use is
`Consume`, removeAfterUse). `base_inhaler_item.ent` lists the appearance `drug_1`. Implementation: TweakXL gives both
records `entityName base_inhaler_item` and the MaxDoc timings (0.30 / 0.75 / 0.75; read only by the consumable state
machine; Consume removes after use, so `removePoint` does not delay the backpack use); the quickslot's Consume path
calls `CPHealing.UseBlackLaceAnimated` (container item + RequestConsumable, no heal packages, no pool override, no
hotkey change) when the option is on and `CanUseHealingNow` (else directly as before); wraps: `UseHealCharge` runs
`ConsumeItem` for a Black Lace without a UseHealCharge action, `ChangeConsumableAnimFeature` sets the inhaler type and
scale after vanilla, `StartedUsingHealingItemOrCyberwarePrereqState.OnStateUpdate` is skipped while
`consumableBeingUsed` is a Black Lace. If the game does not take the container item within 2 s, the tick clears it and
uses the Black Lace directly; 3 s after the start a "being used" mark that a cut-short use left behind is cleared.
Known: the last Black Lace ends the animation at the cast point (`!hasConsumable` -> forceExit); a dropped Black Lace
may show the inhaler model (entityName) [not seen].

### Food button (`InventoryQuickAccess.reds`, `icons.yaml`, issue #61)

2.51 has no food filter: `ItemFilterCategory` (0 .. 15) has none, the backpack lists food, drinks, boosters, Black Lace
and healing items under Consumables (tag Consumable, `UIIcon.Filter_Consumables` = `mappin_icons` "medicine", a pill),
and `ui/icons/filters.tweak` has no food icon. The chooser adds value 40 (`CPLogic.FoodFilter`, outside the enum
range, so no game list produces it) right after Consumables (`FoodFilterIndex`) when food is in the list; Consumables
is removed when only food is. `ItemModeGridView.FilterItem` (while the list's `cyberpsychoFoodSplit` mark is set by
our chooser; the game's chooser clears it) keeps Con_Edible for Food and the other Consumable-tagged items for
Consumables (`ChooserFilterKeeps`). `BackpackFilterButtonController.Setup` requests `UIIcon.CyberpsychoFilterFood`
(`mappin_icons` "loot_consumable", the burger, the same atlas and style as the filter icons) instead of the game's
icon; `GetLabelKey` returns the plain text "Food and drinks" (no vanilla key for food found). Not used:
`food_vendor` (sushi), `drink` / `bar` (a glass).

### Threads (v0.2.8)

New hooks: the HUD cells (`HandleBerserkActive`, two `UpdateCurrentItem`, `IsAllowedByGameplay`) and the chooser
(`FilterItem`, filter button `Setup` / `GetLabelKey`) are ink controllers / the list's data view (UI thread), widgets
and return values only. The Black Lace hooks run in the consumable state machine and a prereq's blackboard listener
(possibly workers): they read and do what vanilla does at that place; the container item is set only by the healing
state (input listener, tick).

### In-game test checklist (v0.2.8)

- Overclock key T, Berserk key U, both removed from E: their cells show T and U on keyboard; switch to a gamepad and
  back: still T and U. Change a key in Mod Settings: the label follows. Options off: E again. Sandevistan: E.
- Use a grenade / MaxDoc / Optical Camo from a slot: the fill rises with a straight top, near the top it narrows
  with the frame's corners and never pokes out of the frame.
- Berserk (options at their defaults): healing, grenade, car and radio cells stay; healing and grenade cells red.
  "Allow healing items" / "Allow grenades" on: those cells normal (cyan) and usable. "Keep the HUD cells" off: hidden.
- Black Lace from a slot: V raises the Black Lace inhaler with the MaxDoc animation, the effect and the flash come at
  the inhale, one Black Lace is used, the MaxDoc cell and its charges do not change. During Berserk (healing not
  allowed): used at once. Option off: at once.
- Quickslot chooser with food, drinks, healing items, boosters: buttons All, Consumables (pill), Food (burger),
  Grenades, Cyberware; Food lists food and drinks only, Consumables no food or drinks; tooltip "Food and drinks".

## Implementation notes (v0.2.12): ripperdoc stock (issue #89)

Owner request: ripperdocs sell every lower quality, and sold quest cyberware can be bought back. The display rules of
the same issue (hide what V owns at the same or a higher quality, keep upgrades visible) are in SSF 0.4.19
(`Ripperdoc.reds`), since they only filter a list; this mod changes what the vendor offers. Both have their own
switches and work without each other.

### Lower qualities (`RipperdocStock.reds`)

- Read from the 2.51 scripts and `vendors\ripperdocs.tweak`: every shop derives from
  `AdvancedCollectiveRipperDocGeneral` / `Victor` (EP1: `Dogtown`), which stock each product in every quality, each
  entry with one generation prereq `LootPrereqs.<Quality>CWLevelAvailabilityAtVendor` (player `Level`: Common < 10,
  Uncommon 10-19, Rare 20-29, Epic 30-39, Legendary 40-60). `Vendor.CreateStacksFromVendorItem` ignores the prereqs,
  so `m_stock` holds them all and `FillVendorInventory` puts them all on the NPC. `PlayerCanBuy` drops the other bands.
- Wrap of `Vendor.GetCyberwareForSale(checkPlayerCanBuy)` (ripperdocs only, `checkPlayerCanBuy` true, i.e. the
  ripperdoc screen): after vanilla, every stock entry tagged `Cyberware` that vanilla's owned rule keeps (record not
  owned, or `UsesVariants`) and whose generation prereqs are all level bands below the player's is added, after the
  vendor's filter tags (`VendorFilterTags` on the NPC's item) and with `isAvailable` from the availability prereq,
  as `PlayerCanBuy` would. Any other prereq (quest facts like `Prereqs.WakakoReward`, the `NextTier*` queries) keeps
  the entry out.
- Not changed: the stock itself, the "new" marks (`m_newItems` holds every stock record, so lower-quality tiles can
  show the game's "new" dot until hovered), the minigrid counters (`DoesEquipAreaContainNewItems` uses `PlayerCanBuy`).

### Buy back sold unique cyberware

- "Unique" = cyberware that is iconic (`IsItemIconic` stat) or has no entry with the same display name and body part
  in the three base ripperdoc stocks. Every quality of a product shares its display name; variants (elements,
  iconic copies, sensor vs. piercing optics) have their own.
- `Vendor.SellItemsToVendor` (every vendor; runs in the market system's request handling) is wrapped: before the
  sale it picks the unique cyberware stacks, after it those V no longer has go to a `CPHandoffCallback`
  (`CPHandOp.SoldUnique`), which adds the ItemID to `CPSoldCyberware` (a `ScriptableSystem` with a `persistent`
  `array<ItemID>`, one per record, newest last, at most 200). Recorded whatever the setting.
- At a ripperdoc each recorded item whose record V does not own and that is not already listed is given to the NPC
  (`GiveItem` with the recorded ItemID, so the same seed and stats) and listed with quantity 1. `m_stock` is not
  touched: the game's buy (`BuyItemsFromVendor` -> `PerformItemTransfer`) only needs the item on the NPC
  (`RemoveItemsFromStock` then finds nothing, which it ignores), and `FillVendorInventory` (which removes and re-gives
  the NPC's items) runs inside `GetCyberwareForSale` before the wrap adds them again.
- The record is kept after a buy-back: while owned it is not offered; sold or lost again, it is offered again.
- **Unverified:** that a `persistent` field of a mod's scriptable system is saved and loaded by the game (redscript
  documents it; not yet seen here).

### Threads (v0.2.12)

`GetCyberwareForSale` is called from the ripperdoc screen (UI, game thread) and changes only its own result and the
NPC's inventory (as vanilla does there). The sale hook only reads and hands over; the record is written only from the
handoff callback (`test_thread_audit.RipperdocStockThreadTests`).

### In-game test checklist (v0.2.12)

- High-level character at a ripperdoc: each body part also lists Common to Epic pieces (with SSF's "hide owned" on,
  minus what you own at that quality or better). The debug log has `ripperdoc stock: N for sale in the game, + M lower
  qualities, + K sold unique pieces`. Setting off, screen reopened: only the level band again.
- Buy a lower-quality piece: the purchase and install work as for any stock item.
- Sell an iconic or quest cyberware (any vendor; debug log: `sold unique cyberware recorded for buy-back`). Go to
  another ripperdoc: it is offered. Buy it back: the same piece (stats) arrives. Sell again, wait for a restock (or
  another day): still offered. Save, load: still offered.
- Sell a standard piece (e.g. a Legendary that ripperdocs stock): not recorded.


## Implementation notes (v0.2.13): skeleton 8, hands 5, meters above the slots (issue #90)

### Slots

`CPSlots.RaisedMax` returns 8 for the skeleton and 5 for the hands; `CyberwareEx.Customization.reds` hands these to
Cyberware-EX as its maxima, and the sliders go up to 8 and 5. Cyberware-EX creates `EquipmentArea.<Area>_Slot_<i>` on
demand (skeleton slots with a per-index License to Chrome power-up package); its extra attachment slots are per
cyberware type (hands: 6 distinct types), so nothing else is needed. Without Cyberware-EX the sliders do nothing, as
before.

### Layout (`Layout.reds`, mirrored in `tests/cp_ref.py`)

The right rows 1 (hands) and 2 (the spare hand row that takes the skeleton's continuation) hold 4 and 3 cells before
the armor meter. Geometry of the meter (`ripperdoc.inkwidget`, `armor_bar`, origin X0 = 3840 minus its right margin:
Cyberware-EX 370, vanilla 490, minus `MeterShift`): value labels X0-250..X0-130 (they ride the fill line), frame and
bars from X0-40, max label X0+170..X0+290 (already near the screen edge at 16:9, so the meter cannot move further
out), hover area X0-200..X0+200 (interactive). With Cyberware-EX X0 = 3570.

`UnderLimitRight` (3500 with Cyberware-EX, 3380 without) lets the right rows 0-3 run under the value-label column, up
to 30 left of the bars. `Compute` runs two extra passes (normal, deep) with that limit after the two clear ones; a
pass only replaces the best layout with a strictly lower score, so every layout that fits without the extra room is
unchanged (test over the 0.2.12 maxima). The owner's maxima (frontal 9, skeleton 8, nervous 7, integumentary 7, OS 4,
hands 5, arms 4, circulatory 7, legs 4) give skeleton 4 left + 4 right in the hand row (x 2546..3422) and hands 5 in
row 1 (x 2393..3497). A penalty per cell under the meter was tried: it made the skeleton 8 with 2-3 hand slots move
the frontal cortex's second row to the right side instead, which looks less consistent. The screen log line now ends
the counts part with `under the armor meter N`.

Ultrawide: the layout is in the 3840 x 2160 canvas units; a wider screen scales by height, and the meters are anchored
to the screen edges (TopLeft / TopRight), so they can only gain distance from the slots there [not seen in game].

### Meters above the slots (`Screen.reds`)

Vanilla draws `capacity_bar` and `armor_bar` as children of the screen root after `wrapper` (above every slot).
Cyberware-EX reparents each into `wrapper` at `paperDollWrapper + 1` in its `OnIntroAnimationFinished_METER` wrap, so
every body part anchor after it draws over the meter. With the compact layout on, `CPMeters.OnTop` moves the meter
inside `wrapper` to right before `Inventory` (the item list): above the doll and all anchors, below the item list,
`attributeRootDefault`, the selectors, `perkAnchor` and `upgradeComponentsAnchor`. Child indices 0-18 are then
vanilla again (the inkanim path `[0,14]` of `ripper_choice_intro` hits `OcularNew` again; Cyberware-EX alone shifted
it to the integumentary anchor). Cyberware-EX's wrap runs after ours (folder order), so the move is queued as a
`CPMeterOnTopEvent` from our wrap of `OnIntroAnimationFinished_METER` and repeated in `OnMeterIntroFinished_LEFT` /
`_RIGHT`; it is idempotent. Without Cyberware-EX the meters stay root children (already on top).

The hover areas (`m_hoverArea`, interactive, meter tooltip) would take the mouse from cells under them once the meter
is on top: `CPMeters.TrimHover` cuts the armor one to start at X0-40 (width 400 -> 240) and the capacity one 20 shorter
at the bottom (it ended 20 below `MeterBottom`, where the deep left row 3 starts). The capacity meter's interactive
`overchargeBox` (X0-77, 280 wide, at the overcharge threshold) is left alone [could touch the leftmost deep row 3 cell
only when the threshold sits at the bottom].

### In-game test checklist (v0.2.13)

- Cyberware-EX installed, sliders skeleton 8 and hands 5 (Mod Settings), close the menu, wait: the debug log's slot
  pass grows both areas. Inventory Cyberware tab and a ripperdoc: skeleton 4 left + 4 right in the hand row, hands 5
  in their row; the screen log line says `under the armor meter 2`.
- The last hands cell and the last skeleton cell: hover, equip and unequip work (inventory and ripperdoc); the armor
  meter's value badge draws over the cell where it crosses it; the meter tooltip still shows over the bars.
- Skeleton slot 8 with License to Chrome level 3: the item gets its boost (Cyberware-EX's per-index power-up).
- Both meters draw above every slot row, also with the item list open and closed again; the item list, selectors and
  the ripperdoc's upgrade panel still draw above the meters. The doll's zoom when opening a body part still works, and
  the face slot reacts as before when the choice panel opens.
- 16:9 and ultrawide: nothing of the meters is covered; the armor meter's max label is not cut at the right edge.
- Compact layout off: the meters stay where Cyberware-EX puts them (below the slots), as before.

## Implementation notes (v0.2.14): boosters at ripperdocs (issue #91)

Records (2.51, `items/consumables/longlasting.tweak`, names from the en-us onscreens): `Items.StaminaBooster` (Stamina
Booster), `Items.MemoryBooster` (RAM Jolt), `Items.CarryCapacityBooster` (Capacity Booster); item type
`Con_LongLasting`, price `Price.LongLastingConsumable`. Medic stores stock them with quantity 2.

- **Stock entries, not a script list:** `r6/tweaks/Cyberpsycho/boosters.yaml` adds three `VendorItem` records
  (`Cyberpsycho.Ripperdoc<Item>`, quantity 3). `CPRipperdocBoosterTweak` (a TweakXL `ScriptableTweak`, compiled only
  with TweakXL) appends them to `itemStock` of every `Vendor_Record` whose `VendorType` is `RipperDoc`, so Dogtown and
  added ripperdocs are covered without a list. From then on the game handles them: `InitializeStock` builds the stacks,
  `RegenerateStock` refills them on restock (its stock limit is 1000, so nothing is left out), prices and the purchase
  are vanilla. A static TweakXL append per vendor record was the alternative; the scriptable tweak needs no vendor list
  and is idempotent.
- **Saves with ripperdocs visited before:** `Vendor.m_stock` is persistent and only rebuilt on restock. The
  `GetItemsForSale` wrap (the Trade tab's list) seeds the stacks once per vendor and save with vanilla's
  `CreateStacksFromVendorItem` and clears `m_inventoryInit`, so vanilla's `FillVendorInventory` (called right after
  inside `GetItemsForSale`) gives the vendor NPC the items. The per-save list `CPBoosterSeed.m_vendors` (vendor record
  ids, bounded 500) keeps a bought-out stack from coming back before the restock; a vendor whose stock already holds
  an entry is only remembered.
- **Option off:** the wrap drops stacks whose `vendorItemID` is one of the three from the Trade tab's list. No
  restart; the stock keeps them, so turning it on shows them again.
- **Loot and Crafting:** its vendor filter (`LACVendorItemClass`) drops only `Con_Inhaler` / `Con_Injector` for "No
  health items for sale"; boosters are `Con_LongLasting` (unit test reads its source).
- Threads: `GetItemsForSale` runs from the vendor UI (game thread), like `GetCyberwareForSale` (#89).

### In-game test checklist (v0.2.14)

- A ripperdoc visited before: open its Trade tab. Stamina Booster, RAM Jolt and Capacity Booster are listed (3 each)
  at their normal price; the debug log has `ripperdoc boosters: 3 entries added to the stock`. Buy one: it arrives;
  close and reopen: 2 left (not refilled).
- With Loot and Crafting's "No health items for sale" on: MaxDoc / Bounce Back still gone, the boosters listed.
- Option off, reopen the Trade tab: the boosters are gone; on again: back (same counts).
- A ripperdoc never visited (or after a restock, about 3 in-game days): the boosters are part of its normal stock.
- Dogtown ripperdocs too.

## Cyberpsychosis (v0.3.0, issue #99)

Design decisions of the owner are in issue #99; the aim takeover (#100) is separate and plugs in later. Research
2026-12-16 against 2.51: decompiled scripts (redscript-cli 0.5.32), REDmod tweak sources, the player entity
`player_ma_fpp.ent` and the `.effect` files (WolvenKit.CLI 9.1.1 `unbundle` + `convert serialize`). **[unverified]**
= read from files or code, not seen in the game.

### How the game handles over-capacity and Edgerunner today (2.51)

- **Stats** (`player_base_stats.tweak`, `cyberware_stats.tweak`): `Humanity` = capacity; `HumanityAvailable` =
  Humanity - HumanityAllocated (+ perk bonuses); helper stats `HumanityOverallocationPossible` = Allocated + Available
  - Humanity (the over-capacity allowance), `HumanityOverallocated` = Allocated - Humanity, `HumanityTotalMaxValue` =
  Allocated + Available. Equipping checks the item's requirement on `HumanityAvailable` (`CheckStatEquipRequirement`).
  Without a perk the allowance is 0: no over-capacity at all.
- **Edgerunner** (`NewPerks.Tech_Master_Perk_3`, `new_perks/tech_new_perks.tweak`): sets helper stat
  `Tech_Master_Perk_3_Humanity` = 50 and adds it to `HumanityAvailable`, so V may install 50 points over capacity
  (the ripperdoc bar's "overcharge" part = `HumanityOverallocationPossible`). Cost: `EdgerunnerHealthReduction` =
  (0.5 / OverallocationPossible) x (0.5 x Overallocated), max health x (1 - that): **0.5 % max health per point over,
  25 % at the full 50** [stat formula read from the record; combined-modifier semantics inferred]. Because the
  divisor is the allowance, a larger allowance keeps the penalty at 25 % when it is used up.
- **Fury** = status effect `BaseStatusEffect.Tech_Master_Perk_3_Buff` (tags `InFury`, `PreventLowHealthOverlay`;
  12 s, +3 s per kill; +30 crit chance, +50 crit damage, +10 % damage; with Engineer 60 an EMP blast). It starts with
  chance `HumanityOverallocated x 0.1 %` on every kill or takedown in combat (`ApplyStatusEffectByChanceEffector`).
  Its look: `Tech_Master_Perk_3_VFX` (applied unless a status effect with tag `PreventFuryVFX` is on V) with VFX
  `perk_edgerunner_player` = `base\fx\gameplay\perks\edgerunner\edgerunner_new.effect`. **Fury is yellow:** its
  full-screen particle material colour is (242, 201, 77), gold. The 2.x Berserk look `perk_edgerunner` =
  `edgerunner.effect` uses (255, 5, 11), **red**; the old Berserk `berserk` = `p_berserk.effect` is a colour grade +
  motion blur x3.5 with violet particles (140, 97, 202) [colours from the effect files, not checked on screen].
- **Retrofix:** `RetrofixOverallocatedCyberwareEvent` unequips over-allocated cyberware only once for saves of
  version <= 261 (fact `RetrofixOverallocatedCyberware`); it does not fire for current saves.

### Pool, allowance and risk (owner decisions on #99, 2026-12-16)

- **Over-capacity also without Edgerunner.** Maximum overload: slider in percent of the capacity, default **25 %**
  (0-100). With Edgerunner it sits on top of the **free pool** (slider 50-500, default 50 = the perk's own value), which
  carries no risk; without the perk the risk starts right at 100 % capacity. Fury and the perk's health cost stay as
  in the game (perk only).
- The mod adds one non-saved `HumanityAvailable` modifier = max(target, installed overload) - the perk's own
  `Tech_Master_Perk_3_Humanity` (read live, 0 without the perk), target = free pool + capacity x max overload %. The
  ripperdoc bar is drawn from the helper stats (see "Capacity bar", v0.3.10); the bar maximum wrap also takes
  `HumanityTotalMaxValue`. Recomputed once a second (level, perk, installs change it).
- **Calibration in play time** (owner): at 5 % risky over-capacity (points beyond the free pool, in percent of the
  capacity) about one episode every **3 hours**, at 25 % about one every **5 minutes**; in between log-linear
  (expected interval T(p) = T5 x (T25 / T5)^((p - 5) / 20), falling exponentially with p); below 5 % rarer still
  (extrapolated: about 7 h at 1 %), 0 inside the pool, above 25 % more often (at least 30 s). Both anchors are
  advanced sliders (180 min, 5 min). Black Lace multiplies the rate by 2.0 (setting 1-5), the immunosuppressant by
  (1 - 50 %) (setting 0-100 %).
- **Hazard rate:** every tick (0.25 s of sim time, i.e. play time: paused in menus) adds rate x dt to a collected
  hazard while an episode could start (feature on, idle, past the cooldown, no Fury, V can act: not in a vehicle,
  scene, menu, not Johnny, no quest restriction). The collected hazard is spent at the next **roll**: at a stress
  moment (combat starts, V takes damage of 1 % or more between two ticks, health falls below 35 %, V kills or takes
  down an enemy via `ScriptedPuppet.OnKillRewardEvent` on the player, handed over like the other entity events), at
  most every 5 s, or, without stress, at the **periodic check** every 2 minutes. A roll spends at most 1 expected
  episode (chance = spent x 100 %; the rest waits), so the expected number of episodes equals the collected hazard and
  the interval holds however often V is stressed; episodes cluster at stress moments (unit test: simulated 40 h at
  25 % gives 480 +- 12 % episodes with stress every 7 s, every 60 s or none). Nothing collects during the cooldown
  (default 10 min of play, setting 1-60), so the cooldown is added to the interval.
- The earlier per-roll chance model (risk per percent, max chance, roll interval, "without Edgerunner" toggle) was
  replaced by this before release.

### Episode

1. **Warning** (default 5 s, setting 0-15): the player effect `hacking_glitch_low` (screen glitch with a HUD
   parameter track = HUD flicker, its own glitch sound), a short HUD message ("Your chrome is whispering..."), and
   V draws the last used weapon (`PlayerGameplayRestrictions.RequestLastUsedWeapon`). **Whispers as audio: left
   out**: no suitable vanilla sound event was found by name (only UI police sounds such as
   `gmp_ui_prevention_player_marked_psycho`); the glitch effect's sound stands in.
2. **Episode** (default 45 s, setting 15-180): status effect `Cyberpsycho.PsychosisEpisode` (type Misc, not saved)
   with VFX `perk_edgerunner` (the red Berserk look, looping until the effect ends, **not** affected by the Berserk
   screen-effect setting, which only handles effects of type Berserk) and the Berserk activation sound effector.
   Tags like vanilla Berserk minus "Melee" (#100 needs guns): `GameplayRestriction`, `NoInhalerOrInjector` (no
   healing items), `NoGrenadeOrGadget`, `VehicleNoInteraction` (no vehicles), `NoTimeSkip`, `PreventFuryVFX` (the
   yellow look stays off), plus `CyberpsychoEpisode` for other code. **Holstering:** the game's tag for it
   (`FirearmsNoUnequip`) also forces firearms (`IsUsingFirearmsForced`), which would lock melee builds out; instead
   the tick draws the last weapon again whenever V's hands are empty (every 3 s). Menus stay usable (a stuck
   `BlockAllHubMenu` would lock the hub). The Berserk options "allow healing items / grenades" do not lift the
   episode's blocks (they only lift blocks whose every source is a Berserk).
   - **NCPD heat 1 star** (option, default on): `PreventionConsoleInstructionRequest` {Active, Heat_1} to the
     `PreventionSystem` (it runs `ChangeHeatStage`, the same as every star change), only when
     `PreventionSystem.CanPreventionReact` (system enabled, not locked by a quest, no vehicle combat) and no stars are
     active. The quest path `SetWantedLevel` was not used: it also sets the quest fact `prevention_quest_disabled`.
     The stars then behave as after any crime (search, de-escalation) [unverified in game].
   - **Civilians flee** (option, default on): a `Terror` stimulus from V, radius 30 m, at the start and every 5 s
     (`StimBroadcasterComponent.BroadcastStim`, as the MaxTac arrival does with 100 m).
   - Ends early when V dies, enters a scene or the save is left (the effect is not saved).
3. **Blackout** (option, default on): only when V is out of combat at the end (in combat the episode ends without
   it). `eyes_closing` (fade to black), V invulnerable (god mode, own reason) for its 2.5 s, game time +60 minutes
   (setting 0-240, `TimeSystem.SetGameTimeByHMS`, like the wait menu but **without** `FastForwardPlayerState`, which
   would end every timed status effect, the immunosuppressant too), then `eyes_opening`.
4. **Aftermath** (default 60 s, setting 0-300): status effect `Cyberpsycho.PsychosisAftermath`: move speed x 0.85
   and the player VFX `status_drunk_level_1` [look unverified]. Then the cooldown starts.

### Immunosuppressant

New consumable `Items.CyberpsychoImmunosuppressant` (TweakXL, based on `Items.HealthBooster`: price, model, icon of
a long-lasting consumable), effect `Cyberpsycho.Immunosuppressed` (based on the Capacity Booster's effect: same
duration `Items.LongLastingConsumableDuration`, no stats, type PassiveBuff so using it never cancels a booster).
Name and description come from a Codeware localization provider (secondary keys `Cyberpsycho-Immuno-*`); without
Codeware the item has no name [unverified in game]. **Stock:** `VendorItem` `Cyberpsycho.RipperdocImmunosuppressant`
(3 per restock), appended to every ripperdoc's stock by the same scriptable tweak as the boosters (#91). The Trade
tab shows it **only while Cyberpsychosis is on** and "Sell immunosuppressants" is on; ripperdocs visited before get it
once per save (own seed list `m_immunoVendors`, the boosters' list is separate). With the feature off the entry
exists in the stock record but is never listed, and no script applies the new status effects: no side effects.

### Feature off

No allowance modifier, no rolls, no hooks act, the immunosuppressant is not listed. **One exception:** a save that is
still over the vanilla limit when the feature is switched off (or loaded with it off) keeps exactly the allowance it
needs (no more, so nothing new can be installed) and gets a message to remove cyberware; otherwise the Edgerunner
health formula would cut max health by more than 25 % (at 200 over a 50 allowance: 100 %). Uninstall: get within
the vanilla limit first.

### For #100 (aim takeover; built in v0.3.1, see "Aim takeover and screams")

`CPPsychosisApi` (static): `IsEpisodeActive(game)`, `Phase(game)` (0 idle, 1 warning, 2 episode, 3 blackout),
`RollCount`, `LastRoll`, `Status` and `DebugTrigger(game)` (used by the diagnostics hotkey). The episode effect also
carries the gameplay tag `CyberpsychoEpisode` (`StatusEffectSystem.ObjectHasStatusEffectWithTag`).

### Not verified / left out

- Everything above is compile-checked only; colours, the glitch's HUD flicker, the fade, the drunk look, the
  heat request and the stimulus are read from files and code.
- Whispers as a sound: left out (no known sound event).
- Holster lock by tag: left out (see above); the weapon is drawn again instead.
- Settings are per field in `user.ini`; new fields start at their defaults.

## Aim takeover and screams (v0.3.1, issue #100)

During an episode the chrome takes over aim and trigger (owner design on #100); V also screams (owner request on
#99). Code: `Takeover.reds` (class `CPTakeover`, its delay callback and the state machine hooks), `Psychosis.reds`
(start, stop, screams, log lines), `Logic.reds` (`Takeover*`, `PsychoScream*`), `psychosis.yaml` (two status
effects). Everything below was found in the 2.51 scripts (decompiled `final.redscripts`) and the game's sound
metadata; compile-checked, **not seen in game**.

### How the player's weapon can be driven from script (2.51)

| Option | Finding | Used |
| --- | --- | --- |
| Input injection | No script API feeds actions into the player's input; the state machine reads `scriptInterface.GetActionValue(n"RangedAttack")` etc. natively | no |
| `AIWeapon.Fire` | Has a player branch (shoots from the camera with `AI_ShootForwards`), but bypasses the player's shoot states (no recoil anim, ammo UI, stimuli as for V's shots); meant for AI | no |
| `WeaponObject.SetTriggerDown` / `StartReload` | Natives the shoot and reload states call themselves; calling them from outside fights the state machine | no |
| Wrap the trigger question | `WeaponTransition.IsSemiAutoAction` / `IsFullAutoAction` decide every frame whether the trigger is pulled (`ToSemiAutoTransitionCondition`, `ToFullAutoTransitionCondition`, used from Ready, Reload, SemiAuto ...). Vanilla returns true there without input during Valentino's Frenzy (`BaseStatusEffect.ValentinosFrenzySE`): the game's own auto-fire | **yes** |
| Reload | An empty magazine goes to NoAmmo, whose `ToReload` returns true after `timeToAutoReload` (0.3 s) without input, except a sniper rifle while aiming | the game's own |
| Lowered weapon | `PublicSafeDecisions.ToPublicSafeToReady` / `EnterCondition` (raised in combat, by input or `ForceReadyState`) | wrapped |
| Camera | `TargetingSystem.LookAt(player, AimRequest)` with `lookAtTarget` = a world position: vanilla turns the player's camera this way (`ForcePlayerLookat_Kurt`, quickhack target change, `LookAtTargetExecutor`). `endOnCameraInputApplied = false`, break magnitudes 1000, `processAsInput`, 0.15 s, re-sent every 0.05 s; `BreakLookAt` at the end | **yes** |
| ADS | `AimingStateDecisions` aims while a status effect with the gameplay tag `ForceAim` is on (`m_aimForced`, updated by its status-effect listener) | 0.3.1 only; removed in 0.3.2 (owner: hip fire) |
| Weapon switch lock | Gameplay tag `FirearmsNoSwitch` blocks the slot keys and the weapon wheel and forces firearms (`IsUsingFirearmsForced`) | only with the gun in hand |
| Melee | `MeleeTransition.WantsToLightAttack` / `WantsToStrongAttack` (static) read the attack input for every melee attack decision | wrapped: light-attack pulses |
| Moving V | No script move command for the player; a per-frame teleport would slide through walls and off ledges | no (melee lunge only) |
| Targets | `TargetingSystem.GetTargetParts(player, query)` with `TSF_NPC()` (vanilla's "NPC" filter, as `GameObject.GetEntitiesAroundObject` uses it), `TargetingSet.Visible` and `Complete`, `maxDistance` + `filterObjectByDistance` | **yes** |

### Behaviour

- **Start:** with the episode (after the warning), if "Take over aim and trigger" is on and V is not in a vehicle.
  Magazines: the setting or one fewer at random (default 3: 2 or 3).
- **Gun choice:** the three `Weapon` equipment slots; rank SMG / assault rifle / LMG / HMG, then handgun / revolver,
  then shotgun, then precision / sniper rifle, guns with a Charge primary trigger mode last. Drawn with the weapon
  wheel's `DrawItemRequest` (`CPArms.Draw`), retried every 1.5 s, four tries.
- **Firing:** target picked every second (hostile or police first, then anyone; visible first; then the nearest; the
  current one keeps a 5 m bonus); valid: active NPC, not a companion, not friendly, not a child. The camera is pulled
  to the chest (1.35 m above the feet) plus sway: `CPLogic.TakeoverSway` (0.6 sin(1.3t) + 0.3 sin(2.9t) + 0.1
  sin(7.3t), random phases, 2.5 degrees at 100 %, pitch 0.7 of it). The trigger is pulled while the camera points
  within 5 degrees plus the sway amplitude, in bursts of 0.5-1.5 s with 0.15-0.5 s pauses.
- **Counting:** the magazine count from the weapon's blackboard; each drop is a shot, each fall to 0 an emptied
  magazine. After the last one the takeover ends (the game then reloads as usual).
- **Fallbacks:** not drawn after four tries, out of reserve ammo, or the trigger held 5 s without a shot (charge mode,
  a blocked state, or the hooks not working): that gun is skipped; without guns: melee.
- **Melee:** a melee weapon from the slots, else a melee arm, else the game's melee pick (`RequestMeleeWeapon`: last
  melee weapon or fists). Light-attack pulses (0.12 s) every 0.45-0.9 s while the target is within 3.5 m and in view;
  8 s per "magazine". Sway a third of the setting.
- **Input:** while the takeover runs, the trigger, melee attacks and the lowered-weapon state answer from it only;
  the camera is pulled every 0.05 s, so mouse input barely moves it; ADS and the weapon keys are forced or locked by
  the two status effects. Movement, jumping, dodging and quick melee stay with the player.
- **End:** magazines done, melee time over, the episode's end (normal or early: death, scene), a load or session end
  (`Reset`/`Shutdown` -> `Cleanup`), the setting switched off, or 120 s. `Stop` clears the flags, bumps the
  generation (the pending callback ends), removes both status effects and breaks the look-at. In menus the callback
  does not run (game time); if it does, it pulls nothing.
- **Threads:** the six hooks run in the player state machine (possibly workers): they only read the takeover's Bool
  flags through `CyberpsychoSystem.Get` and answer, else vanilla. The flags are written only by the takeover's own
  delay callback and by `Start`/`Stop` from the psychosis tick. The takeover object is made once per session
  (`CPPsychosis.Init` in `OnAttach`), never replaced under the hooks.

### Screams

- **Events:** the game's `base\sound\event\eventsmetadata.json` (2.51, read with WolvenKit CLI) lists 33 `ono_v_*`
  events with the tags `v` and `Ono`, e.g. `ono_v_fear_panic_scream` (0.2-2.3 s), `ono_v_attack_long` (to 1.4 s),
  `ono_v_effort_long` (to 5 s), `ono_v_pain_long` (to 4 s), `ono_v_laughs_hard` (to 6.2 s), `ono_v_attack_short`,
  `ono_v_breath_heavy`, plus `ono_v_gender_switch_female` / `_male` (0 s): the Wwise switch for V's voice, so the
  same event plays in the chosen voice [assumed; not heard]. No scripted caller of these events exists; the
  animations and the voice system play them.
- **Use:** `GameObject.PlaySoundEvent(player, name)`: `ono_v_fear_panic_scream` at the episode start, then one of
  seven every 3-8 s (`PsychoScreamGap`), never the same twice in a row (`PsychoScreamPick`); `StopSoundEvent` on the
  last one at the end. Alternative not used: `GameObject.PlayVoiceOver(player, n"meleeAttack" / n"onPlayerHit")`
  (VO contexts the player state machine uses; no control over which line plays).

### Log

Start, gun or melee choice, each emptied magazine and the stop line (shots, magazines, swings, seconds) go to the
mod's log; target changes and scream names with Debug log. All of them also reach the diagnostics mod's "Log
cyberpsychosis rolls": `CPPsychosisApi.RollCount` counts rolls plus these lines, and `LastRoll` returns the lines
waiting since the last poll (at most 12), one per line, else the last roll.

### In-game test checklist (v0.3.1)

1. Cyberpsychosis on, a gun in a weapon slot (an SMG if possible), hostiles or civilians around; diagnostics roll log
   on. Trigger an episode with the diagnostics key.
2. After the warning: V draws the gun, aims down sights, the view wobbles toward a person, V fires in bursts,
   reloads on its own, and after 2-3 magazines the view is free again. Log: `takeover start: gun ...`,
   `magazine 1/3 empty (...)`, `takeover stop (magazines done): N shots ...`.
3. Your mouse and the fire button do nothing useful meanwhile; WASD still moves; number keys do not switch.
4. Only melee weapons: V draws one and swings at people within reach.
5. V screams at the start and every few seconds, in V's voice; the log lists `scream ono_v_...`.
6. Die, load a save, or open the menu during a takeover: control comes back, no forced aiming remains.
7. A sniper rifle as the only gun: no forced ADS; it reloads on its own.

### Not verified / left out

- Everything above is compile-checked only. Most at risk: that `LookAt` re-sent every 0.05 s gives a smooth pull
  (it may stutter or fight the mouse), that the hooks make the shoot states fire without input in every weapon
  state, and that `ForceAim` from a mod's status effect behaves like the quest one.
- Moving V toward melee victims: left out (no player move command; teleport steps would be unsafe).
- Charge weapons in charge mode: not fired (the charge path reads the input directly); skipped after 5 s.

### v0.3.2: owner test of 0.3.1, fixes

Owner test (diagnostics key, SMG Saratoga): the takeover started, picked targets (log), screams played, but V fired
only with the trigger held or, rarely, with the crosshair on a target (28 shots in 45 s, no magazine emptied); V
aimed down sights the whole time; screams too few and too quiet.

- **Why it did not fire:** `SemiAutoDecisions` / `FullAutoDecisions` evaluate their `EnterCondition` only while it
  is enabled (`EnableOnEnterCondition`). They enable it in `RefreshEnterCondition` only on fire input
  (`m_inputValue > 0`, their own RangedAttack listener) or a Valentino's Frenzy shoot state, and in
  `OnQuestForcedShoot` when the PSM blackboard bool `QuestForceShoot` changes (the quests' forced shooting). The
  0.3.1 hooks on `IsSemiAutoAction` / `IsFullAutoAction` only answered when something else asked (Reload's
  `ToSemiAuto`, the rare Ready paths), and the trigger was further gated on the camera pointing at the target.
- **Fix:** the takeover sets `QuestForceShoot` while its gun is in hand (enables both conditions), a wrap of
  `RefreshEnterCondition` keeps them enabled after input or shoot-state changes (the transition's own flag, set as
  vanilla sets it), wraps of both `EnterCondition`s answer `Fires() && ShouldShoot && CanPerformNext...Shot`, and a
  wrap of `FullAutoDecisions.ToReady` keeps full auto running while the trigger is held (vanilla leaves after every
  shot without input). The trigger no longer depends on the aim: bursts of 0.8-2.0 s with 0.1-0.35 s pauses.
  `QuestForceShoot` is reset at stop, on a gun switch and while the gun is not in hand. Each shot is logged (Debug
  log: `takeover shot xN (total, left in the magazine)`). [fires in game: unverified]
- **Hip fire, spray:** no `ForceAim` record any more. The view gets a new focus every 0.5-1.4 s: one of the three
  best targets (65 %) or a random direction (yaw +-70, pitch -8 to +12 degrees around the current view, 15 m out).
  Sway 6 degrees at 100 % (was 2.5). Look-at every 0.1 s with the melee finisher's request (`maxDuration` set); a
  Debug line once a second gives the camera's angle off the focus, to see whether the look-at turns the view.
- **Screams:** `eventsmetadata.json` has no loudness value (only min/max duration and attenuation; V's events are
  2D, attenuation 0). Longest V scream: `ono_v_death_long` (to 6.4 s), now the start scream. Every 2-5 s one of
  `ono_v_fear_panic_scream` (to 2.3 s), `ono_v_attack_long` (1.4 s), `ono_v_pain_long` (4.0 s), `ono_v_knock_down`
  (6.1 s), `ono_v_effort_long` (5.0 s), `ono_v_laughs_hard` (6.2 s), `ono_v_death_short` (1.3 s); the quiet
  `ono_v_breath_heavy` and `ono_v_attack_short` are out. Other screams found but not V's: NPC `ono_<name>_fear_panic_scream`,
  `q304_sc_09a_somi_scream` (scene, 4.7 s), `cs_corp_suicide_live_scream`, `cmn_generic_*_scream`; Berserk activation
  `w_cyb_berserker_activate` (already played by the episode effect's sound effector).
- **Bursts (owner design, after 0.3.1):** short random bursts instead of continuous fire: 1-2 s (half as long for
  semi-auto, burst and charge modes, `WeaponObject.GetCurrentTriggerMode`, so a few quick shots), pauses 2-3 s, one
  pause in five 4-6 s. Internal constants in `CPLogic.TakeoverBurstSeconds` / `TakeoverPauseSeconds`, no setting.
  Reload stays the game's own; the end is still magazines or the episode, whichever comes first.
- **Free ammo (setting, on):** no stat found that stops the player's weapon from using reserve ammo for a while
  (magazine use is native), so the reserve is restored: the inventory quantity of each ammo type the takeover's guns
  use (`WeaponObject.GetAmmoType` = `ItemID.CreateQuery(weapon record Ammo())`, `TransactionSystem.GetItemQuantity`;
  vanilla's own refill in the vehicle combat state uses the same pair plus `GiveItem`) is noted when that gun is first
  in hand, and topped up when the takeover stops (`CPLogic.TakeoverAmmoRefill`: never negative, ammo picked up
  meanwhile stays). Not on load or session end (`Stop(..., false)`): the loaded save has its own ammo. Logged:
  `takeover free ammo: N rounds of Ammo.X restored`. [GiveItem with the query ItemID as vanilla does: unverified in
  game]

### v0.3.3: rounds, smooth turns, louder screams (owner test of the first 0.3.2 build)

Owner: firing works, aiming and random shooting good and not too precise; target changes too fast (like an aimbot);
wanted rounds until the episode ends, free ammo off by default, much louder sounds (start scream missing).

- **Rounds:** `m_active` (the takeover runs for the episode) and `m_controls` (a round is on; the hooks answer) are
  separate now. A round: `TakeoverRoundBursts` = 1 to the setting "bursts per round" (default 3), each burst as in
  0.3.2; after the last burst `Rest`: everything is handed back (flags, `FirearmsNoSwitch` effect, look-at,
  `QuestForceShoot`) for 4-8 s, then `StartRound` (gun chosen again; melee rounds 3-6 s). The episode's own end
  stops it. The magazines setting is replaced: with rounds of bursts and the game's reload, a magazine count is
  neither needed nor clear to players; "bursts per round" says what happens.
- **Smooth turns:** `PickFocus` notes where the view points (`camera + forward * 15 m`) and a turn time of 0.4-0.8
  s; `Eased` moves the look point from there to the focus with `TakeoverEase` (in-out-back: slight pull back, fast
  middle, about 5 % overshoot, settle). The focus moves with the target meanwhile. Holds: person 1.2-2.4 s, empty
  space 1.5-3 s. Sway (6 degrees at 100 %) stays on top.
- **Sounds:** the owner's `cyberpsycho.log` shows all screams sent (`ono_v_death_long` at the start, then knock_down,
  effort_long, laughs_hard, pain_long, fear_panic_scream, death_short), so the events reach the game but are quiet;
  the death ones are likely gated on the death state. No loudness data exists in `eventsmetadata.json` and no louder
  V variants exist. Choice: layering. Each scream plays twice (`GameObject.PlaySoundEvent` and
  `AudioSystem.Play(name, entityID)`; whether Wwise allows two instances on one emitter is unverified), plus for
  screams/pain `PlayVoiceOver(player, n"onPlayerHit")` and for attack/effort `n"meleeAttack"`: V's own barks from
  the player's voiceset, played on the voice-over bus, which is mixed louder than effort sounds [assumed;
  unverified]. Start: `ono_v_fear_panic_scream` + `ono_v_pain_long` + `quickhack_cyberpsychosis` (3.5-4 s, the
  cyberpsychosis quickhack's effect sound, not a voice). Considered and not used: NPC cyberpsycho voice lines (not in
  `eventsmetadata.json` as events; NPC VO is per voiceset, and a male NPC voice on a female V would be wrong),
  `sq012_02a_psycho_laughs` (an NPC psycho laugh from a braindance), `q304_sc_09a_somi_scream` (Songbird, scene).



### v0.3.4: long start scream by voice (#104)

Owner picked two sounds from the exported candidates (WAV review set, local): male V `sq023_sc_10_scream_long`, female
V `ono_v_death_long` (the long take). Facts from the sound data (2.51): both events are in `sfx_container.bnk`, the
general bank every `ono_v_*` event is in, so they play outside their quest; `ono_v_*` events are Switch containers on
`VO_player_gender` and `game_language`; gender also exists as the game parameter `vo_ono_v_gender` and the events
`ono_v_gender_switch_*` (not played by scripts). `AudioSystem` has `Play`, `PlayOnEmitter`, `Switch`, `Parameter`,
`GlobalParameter`; the only volume parameters are the global `VO_Volume`/`SFX_Volume`/`Main_Volume`, so no per-sound volume
setting. Why `ono_v_death_long` was silent in 0.3.2 is unknown (a state gate is a guess); 0.3.4 therefore uses three
playback paths and logs them; if it is still silent, the female scream falls back to another ono event. Gender:
`GetResolvedGenderName()`; a V whose voice differs from the body would get the wrong pick (a setting can be added).
Repeats: `PsychoBigScreamAt` (40 % and 75 % of the duration). The start layer (panic scream + pain cry) is dropped.


### v0.3.5: no knockdown during the episode (#105)

Vanilla mechanism (2.51 scripts): status effect application is refused when one of the effect's `immunityStats`
(`StatusEffect_Record.ImmunityStats`) has a value above 0 on the target (the check ends with `GetStatValue(...) > 0`).
The "Unstoppable" effect (`UnstoppableEffector`) adds `KnockdownImmunity`, `StunImmunity`, `BlindImmunity`, `EMPImmunity`,
`ExhaustionImmunity`, `PoisonImmunity` (additive 1). NPCs read `KnockdownImmunity` in their `HitReactionComponent`; V has
no such component, V's knockdown is the status effect type `Knockdown` (and `Stunned`). The episode effect adds the first
two. Not covered: vehicle knockdown, physics ragdoll. Unverified: that the knockdown/stun effect records list these stats.


### v0.3.6: charge weapons (#107)

Why a Tech gun never fired: the weapon state machine's `ChargeDecisions` registers an input listener on `RangedAttack`
and is enabled (`EnableOnEnterCondition`) only while that input is pressed (or after a trigger-mode change event); the
charge states `ChargeReady`/`ChargeMax` leave to Shoot when `GetActionValue("RangedAttack") <= 0` (or after
`ChargeMaxTimeInChargedState`); `ToShoot` of `ChargeDecisions` also fires at `ChargeReadyPercentage` when the weapon has
`ChargeShouldFireWhenReady`. `QuestForceShoot` sets only the shoot state (`ShouldShoot`), not the input. Fix: the
takeover's trigger (`Fires()`) stands in for the input in seven hooks (see CHANGELOG); the enabling is kicked by
re-publishing the weapon's trigger mode with `forceFire` (vanilla's own `OnTriggerModeChanged` -> `UpdateOnEnterConditionEnabled`).
`ChargeDecisions.EnterCondition` also disables itself without input (vanilla relies on the enable flag alone, so a
check left enabled would start a charge by itself). Hold time `TakeoverChargeSeconds` 0.4-1.2 s, then the normal pause.
Unverified in game: that a forced blackboard publish reaches the listener, partial-charge shots from release before ready.

### v0.3.8: no placeholder flash after loading (#125)

The HUD row and its cells are built hidden and shown by the first `RefreshHud` (after `m_loaded`), in the same call that sets item, count and key.
Owner test: load a save repeatedly (also fast travel, enter and leave a vehicle) and watch the bar: it must appear only in its final state, with no "NO ICON" slots and no "[INVALID INPUT]" labels.

### v0.3.10: capacity bar with the real capacity, Edgerunner and the overload (#157)

Read from the scripts and `ripperdoc.inkwidget` (2.50 and 2.51 are the same here). Number, line, blue and red: **seen in
game** (owner, 2.50). The second round (lock, hover order, tooltip, icon): not yet.

**How the game draws it.** `UpdateCapacityBar` sends Overcharge = `HumanityOverallocationPossible` and Max =
`HumanityTotalMaxValue` - Overcharge, so Max is the real capacity (124 in the report). `RipperdocMetersCapacity` has 50
rows for `MaxCapacityPossible` points: line and red block start at Max. The number on the line is Max + Overcharge
(124 + 31 = **155**): a wrong number at the right height. The red block is always 50 points high (`m_overchargeValue`). With
the perk the thin line marks the capacity, and the thick line with the number sits on top of red. Without the perk every
row in the red block is `Unsafe_Locked`, installed or not.

| State | Number and thick line | Red | Blue |
| --- | --- | --- | --- |
| Cyberpsychosis off | the game's own bar | the game's | none |
| On, no Edgerunner | capacity | locked, faded, from the capacity | from the capacity, in front of red |
| On, Edgerunner | capacity | from the capacity, height = free part setting | on top of red |

- **Hooks:** wraps only, always calling the original once. `SetCapacity`: scale, base and red rows. `SetMaxZone`: with
  the perk the two lines are swapped. `ConfigureBar`: number, blue rows (`Armor_Mid`, the game's blue row state; pulsing
  = preview). It also takes back Cyberware-EX's larger scale for a hovered item that does not fit: the lines would
  no longer match the rows. Such a preview fills the bar to the top.
- **Amounts:** red = free part setting, blue = allowance - red (perk) or the whole allowance (no perk). That is the
  equip gate's real value, so it also covers an installed overload above a lowered slider. Maximum overload 0: no blue.
- **Scale:** at least capacity + all parts, so nothing leaves the bar at 2000. Every part keeps at least one row.
  Positions are rounded to rows (about 9 points each at the normal scale); red without the perk keeps the game's height.
- **Widgets:** the meter's intro and glow animations address its children by index, and its first child is drawn on
  top (`childOrder` Backward). So the blue block and an own lock live inside that first child (`maxCapacityLabel`, the
  line's container). The game fades this container to 0.2 while an installed item is hovered; the fade is moved to its
  own children. The blue block uses the red block's pictures in blue.
- **Lock** (owner, rounds 2 and 3): the same as the game's (`atlas_common`, part `ico_lock`, 35 x 48, `MainColors.Yellow`, opacity 1),
  in the middle of the **whole** red part whatever blue covers, always in front, always hoverable (Edgerunner hint). Like
  the game, no red block and no lock without the perk below 20 % of the whole bar (about 90 points).
- **Red in front on hover** (owner, round 2): while the red box or the lock is pointed at, blue's glow, rows and upper line
  fade where red is, and the game's red gets its full look (box state `Hover`, opacity 1, locked rows). What reaches
  above red stays visible. `CyberpsychoPaintHover` changes opacities and row states only; the three hit areas (the game's
  box, blue block, lock) never move, hide or change order, so enter / leave cannot flicker. Each area has its own flag;
  red wins over blue, and a "leave" that comes after the next "enter" shows that area's tooltip again.
- **Tooltip** (owner, round 2: as the game's Edgerunner tooltip): `CapacityTooltip.reds` spawns a **second copy** of the
  game's widget `RipperdocBarTooltipEdgerunner` and registers it in the screen's `gameuiTooltipsManager` as
  `cyberpsychoOverload`, with the manager's own spawn callback. Frame, width, fonts, lines and wrapping are therefore the
  game's, the manager shows and hides it, and the game's own tooltips need no reset because they are never changed. In the
  copy: own title and text, "stats", the last line and the perk tree part hidden, perk row in state `Bought` (yellow,
  no lock). `m_ripperdocHoverState` = None, so the perk tree key does nothing. If the copy is missing: the game's small
  title + text tooltip (index 0). English for every language, like the mod's other messages. Only added while
  Cyberpsychosis is on.
- **Icon** (owner: version C, own picture; round 3: frame as thick as the game's): `assets/cyberpsychosis_tile.png`, head and
  hands, yellow on dark gold (both measured on a screenshot of a bought perk), cut to the shape of the game's perk tile
  (125 x 116 at 4K), 250 x 232 in a transparent 256 x 256, **without a frame**. The frame is the tooltip copy's own
  perk outline (`fg`, 2 pixels in the texture), kept visible in front, so thickness, colour and corners are the game's. The
  picture ends in the middle of that outline and has a plain strip of 2 inside it. Archive
  `cyberpsycho-ui.archive` with `cyberpsycho\ui\cyberpsycho_ui.{inkatlas,xbm}`, built like breach-solver's (its
  `make_assets.py` supplies the texture setup the game is known to load, and the archive check). Declared in
  `build-outputs.json`, so deploy, package and the release workflow build it. Without it the place closes. Decided **once per
  screen by Codeware's resource depot** (`CPAtlasInDepot`: atlas and .xbm exist; without Codeware "unknown" keeps the
  place), never from `IsTexturePartExist` at fill time: the image holds its atlas only while visible and `SetVisible(false)`
  releases it, so the earlier "three failed checks, then hide" hid the box for good before the first show (icon missing in
  game 2.50). Every fill requests atlas and part again after the box is visible. Debug log: the depot answer once per
  screen, and 0.5 s after each show (`CPIconCheck`, one delayed call) whether the picture is loaded [reload on show
  unverified in game].
- **Text:** "You can install up to 29 points (+25%) beyond your capacity, 12 in use. ..." (with the perk: "beyond
  Edgerunner's free part"). The percentage is the setting "Maximum overload" and appears only when the points are that share
  of the capacity, cut to whole points like the bar's values (`CapBarIsShare`); an installed overload kept above a lowered
  slider has none.
- **Off, but an overload is still installed** (see "Feature off"): no blue; the installed rows above the capacity
  are red and the number does not include the leftover allowance.
- A missing widget: the game's bar stays, one debug line. With the debug log on, a "capacity bar:" line gives all values.

Owner test (Cyberware screen at a ripperdoc and in the inventory's Cyberware tab, compact layout on and off):

1. Cyberpsychosis off: the bar looks as in the game (perk taken and not taken).
2. On, no Edgerunner: the lock looks like the game's and sits in the middle of the red part. Point at the lock and at the
   red part above blue: red comes to the front, Edgerunner hint; leave: blue is in front again. Move slowly between lock,
   red and blue: no flicker, the hint always fits.
   Maximum overload 50 %: blue covers red, the lock still works.
   Point at blue: tooltip like the Edgerunner one, with icon (frame like the perk icons), points, percentage and points in use, without "View in perk tree"; F does nothing.
   Then look at the game's Edgerunner and capacity tooltips again: unchanged.
3. On, with Edgerunner: line and number at the capacity, red, then blue on top.
4. Hover and install cyberware that reaches into blue (and red): preview pulses in blue, installed rows stay blue. Hover
   an installed item: the number fades, blue does not.
5. Maximum overload 100 %, then 0 %; a high Extra capacity (2000): everything stays inside the bar.
6. Install an overload, switch Cyberpsychosis off: number = capacity, the rows above it are red.

### v0.3.11: tutorial frames on the Cyberware screen (#170)

- **How the game draws them:** `RipperDocGameController` calls `UISystem.ShowTutorialBracket(id, WidgetArea)`. The frame is
  native and is drawn 35 units outside of the widget whose `TutorialArea` controller has that id. The widgets are empty
  canvases, the first six children of `wrapper` in `ripperdoc.inkwidget` (same in 2.50 and 2.51): `item_area_extended`
  (list page), `id_armorbar_ripper_panel`, `id_capacity_ripper_panel` (while the meter is hovered),
  `id_eyes_ripper_panel`, `id_hand_ripper_panel`, `id_armor_ripper_panel` (integumentary, after the other two).
- **Fix (`Tutorial.reds`):** move and resize the widget, not the frame. It shares the canvas with the body part anchors, so
  the computed layout gives its place directly; hidden groups, async spawning, resolution and interface size do not
  matter. A body part with an overflow row: the row with its first slot. Set in `ShowMainScreenTutorials` before the
  game's code, i.e. in `OnInitialize` before the first layout pass, when the game's own areas have no geometry yet either.
- **Meters:** area margin + (meter margin - the game's meter margin), so Cyberware-EX's and our shift both count. Set
  again when the bars are ready. The outer side stops 45 units from the screen edge.
- **Check:** `CPFrameCheck` compares the arranged slots and areas 1.5 s after each show, once more 1.5 s later if
  something is missing or off; still off = hidden for this screen opening. [timing unverified in game]
- **SSF** moves the list page's frame (`item_area_extended`) itself; neither mod touches the other's widgets.
- The same controller runs the tutorial for every ripperdoc that starts it, so all of them are covered.

### v0.3.12: hiding quickslots and blocking slots during device / remote-vehicle control (#173)

- **Problem:** vanilla hides its quick-access cells in `ChargedHotkeyItemConsumableController` / `...GadgetController`
  via `IsControllingDevice()` while V controls a hacked camera, turret (`TakeOverControlSystem`), or remote-controlled
  vehicle, whereas Cyberpsycho's quickslot row (`CPQuickslotHud`) stayed visible and slot/OS hotkeys stayed active.
- **Signals (`QuickslotHud.reds`, `Quickslots.reds`):** `PlayerStateMachineDef.IsControllingDevice` (Bool, cameras/turrets),
  `PlayerStateMachineDef.EntityIDVehicleRemoteControlled` (EntityID, remote vehicle), and on `HotkeysWidgetController`
  `m_isRemoteControllingVehicle` plus `UI_ActiveVehicleData.RemoteControlledVehicleData` (Variant `RemoteControlDrivingUIData`).
  `HotkeysWidgetController` registers listeners on all three in `CyberpsychoAttachHud`, initializes from
  `m_isRemoteControllingVehicle`, refreshes the HUD on any change, and unregisters them cleanly in `CyberpsychoDetachHud`.
- **HUD hiding (`Logic.reds`, `Quickslots.reds`):** `CPLogic.IsControllingDevice(psmDevice, remoteVehicleDefined,
  hostRemoteVehicle)` combines the three signals; `CPLogic.RowShown` takes `controllingDevice: Bool` and hides the
  quickslot row when true.
- **Action blocking (`Quickslots.reds`, `Healing.reds`, `Abilities.reds`, `OsKey.reds`, `Takeover.reds`):**
  `CPQuickslots.IsControllingDevice` blocks `CPQuickslotListener.OnAction` (also clearing pending presses),
  `CanUseItemNow`, `CanThrowNow`, `CPQuickslotState.Use`, `CycleGrenade`, `UseAbility`, `CPHealing.CanUseHealingNow`,
  `CPAbilities.ActivateBerserk`, `ActivateSandevistan`, and `CPOsKey.Activate` (Sandevistan/Berserk only; Overclock
  remains available while hacking through a camera). `CPTakeover.Start` skips starting and `CPTakeover.OnFastTick`
  pauses aim/trigger takeover (clearing `QuestForceShoot`) while controlling a device or remote vehicle.
- **Unverified:** in-game check on a camera, turret, and remote-controlled vehicle (entering, using slots/abilities,
  and returning to V).

### v0.3.13: Alcohol button in the quickslot chooser (#176)

- **Split:** alcohol has the item type of food (`Con_Edible`) but the game's item tag `Alcohol`. The chooser's list gets a
  second own filter value, 41 (`CPLogic.AlcoholFilter`), after Food (40). `ChooserFilterKeeps`: 41 = alcohol, 40 = food and
  drinks without it, 3 = the other consumables. Buttons only for what the list holds: All, Consumables, Food, Alcohol,
  Grenades, Cyberware (at most 6).
- **Icon:** `ChoiceIcons.BarIcon`, a record of the game (`mappin_icons`, part `bar`, a tumbler; `drink` is the same
  picture). SSF uses the same record, tag and tooltip texts. SSF's own values (50, 51) belong to the vendor and stash rows.
- **Vanished button:** `CPLogic.ChooserFilter` falls back to All items. Nothing is saved.
- **Unverified in game:** look and position of the button.
