<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 0.1.3 (unreleased)

### Summary

- New category Loot icons with Always show loot icons (default on) and Show through walls & cover (default off): world loot icons stay visible outside scanning and pulse too, while cutscenes, menus, braindance and photo mode still hide them as in vanilla.
- Three range sliders (0 to 100 m in 2.5 m steps, defaulting to the vanilla values; 0 hides that tier): Common loot range (5 m), Uncommon/Rare loot range (15 m), and Epic+ / Quest loot range (25 m).
- The range sliders and wall toggle apply both outside and during scanning, and changes apply at once.
- All Loot icons options require any optics cyberware installed, so they stay inactive at the start of the game before you get your first Kiroshi optics and turn on automatically once installed.

### Details

Issue #179. New category "Loot icons" (`category.order = 1`, moving "Advanced" to `2`) in `Settings.reds` with `alwaysShowLootIcons` (Bool, default true), `lootIconsThroughWalls` (Bool, default false), `lootRangeCommon` (Float 0.0..100.0 step 2.5, default 5.0), `lootRangeMedium` (Float 0.0..100.0 step 2.5, default 15.0), and `lootRangeHigh` (Float 0.0..100.0 step 2.5, default 25.0) defaulting to the vanilla `QualityRange_Short` (5 m), `QualityRange_Medium` (15 m), and `QualityRange_Max` (25 m) interaction spheres in the game's `.interaction` assets.

New file `LootIcons.reds`: gates all loot-icon hooks on having any optics cyberware equipped in `gamedataEquipmentArea.EyesCW` (excluding Phantom Liberty's `CWMask`/`MaskCW` faceplate; `BaseStats.HasCybereye` is not used because `player_base_stats.tweak` sets it to 1 before Vik installs V's first Kiroshi optics), cached on `BKHSystem` and refreshed live when wrapping `EquipmentSystemPlayerData.EquipItem`/`UnequipItem` on `EyesCW` and after `PlayerAttachedCallback`. Wraps `IconsModule.Process(out task, mode)` (using `GetGameInstance()` directly so actors registering before `GetPlayer()` attaches are handled, plus a 0.5 s post-attach `HUDManager` refresh) so that when `alwaysShowLootIcons` is on, lootable entities (`IsContainer() && !IsAnyClueEnabled()` for `GAME_OBJECT`, `ITEM`, and inactive `PUPPET` actors) receive `InstanceState.ON` on `iconsInstruction` outside scanning/pulse without touching `HighlightModule`. Wraps `GameplayMappinController.UpdateVisibility` and `UpdateVisibilityThroughWalls` to enforce the per-tier meter range (via `GetDistanceToPlayer()` against `BKHGetLootMaxRange`, skipping explicitly tagged mappins) and optional through-cover visibility both outside and during scanning, caching `BKHSystem` on the controller. Wraps `EvaluateLootQualityTask` on `gameLootContainerBase`, `gameLootBag`, `gameItemDropObject`, `ScriptedPuppet`, and `ItemObject` (plus `ItemObject.OnEvaluateLootQuality`) to request a HUD refresh whenever `alwaysShowLootIcons` is on and `IsContainer()` is true (avoiding missed refreshes on default-Common containers). `BKHSystem.OnModSettingsChange` refreshes `HUDManager` (`BKHRefreshHUD`) when `alwaysShowLootIcons` toggles and logs loot settings, activations, and visibility transitions (capped at 60 per change cycle) when `debugLog` is on. Loot icons and range sliders confirmed in the game on 2.50; optics-gating and 2.51 compile-checked only.

## 0.1.2 (unreleased)

### Summary

- Fixed: Stamina bar > Lower the bar had no effect. It now moves the bar down at once. This option needs Codeware.
- 0 still puts the bar back to the game's position.
- New value Stamina bar > Always visible: the bar stays on screen also at full stamina and outside combat, faint while full. Cinematic scenes, menus and the other places where the game hides HUD elements still hide it. Works with Lower the bar.
- Advanced > Debug log now writes to a log file if the optional CPModCore is installed.

### Details

Issue #160 (Always visible). New enum value `AlwaysVisible = 3` at the end of `BKHStaminaBar` (saved 0 to 2 keep their meaning). In the game's `StaminabarWidgetGameController` (identical on 2.50 and 2.51) `ShouldHide` hides the bar for: the holster flag `m_forceHidden`; full stamina while not in combat, not in a Restricted/Dangerous zone and not in multiplayer; cinematic tiers 4 and 5. Only the full-stamina term is overridden: for the vanilla call `m_currentBarValue` is lowered to 0.999 and restored afterwards, so vanilla shows the bar exactly as at 99 % and the other two reasons (and Ignore holster key toggle) behave as before. Vanilla then sets the opacity to 1.05 minus the value, which is 5 % at full stamina; in this mode the opacity is at least 0.5. The controller never calls the HUD fold/unfold requests, and menus, photo mode, braindance and the HUD settings act on the HUD outside this controller. Not seen in the game yet. Debug log: one line per state change with mode, value, scene tier, holster flag, visibility, opacity and what the game decided (hide or show) and why it was overridden. The settings text and README list the new value.

Issue #158. 0.1.1 wrote the render translation of the bar's root widget, which had no effect in the game. Cause, from the game's native HUD code (2.50; the same code exists in 2.51): the entry `staminabar` of `prototype_hud.inkhud` uses a separate window, and such a window is only drawn into a texture. What is on screen is an `inkImage` with the entry's name in the main HUD window. On every HUD update the game sets that picture's size, texture, visibility and (without the centre option) margin, and resets the translation of the bar's root. The game option for a centred stamina bar (`CenterStamina`) selects the place when the HUD is built: slot `BottomCenter` with bottom margin 715, or top left with margins 70/250.

New file `Position.reds`: finds the picture through Codeware's ink system and sets its vertical translation to the setting. The value is absolute, so nothing adds up and 0 is the game's place. The picture stays where it is in the HUD, so the game's own hiding still applies. Set on attach, on a settings change, about 1 s later and, only if it differs, on every visibility evaluation. If the picture is not found or Codeware is missing, nothing is changed. Confirmed in the game on 2.50 with the centre option on; 2.51 and the top left place are compile-checked only.

Debug log: new `Log.reds` (CPModLog of CPModCore, else RedFileSystem with Codeware, else FTLog). One line per position change and one about 1 s of game time later, with setting, shift and the picture's place on screen; one line with the reason if the bar cannot be moved.

## 0.1.1 (unreleased)

### Summary

- New setting Stamina bar > Lower the bar: moves the stamina bar down the screen, still centred.
- 0 is the game's position (default), up to 300 in steps of 10. Changes apply at once, so you can try it in the pause menu.

### Details

Issue #158. `StaminabarWidgetGameController.BKHApplyPosition` (added method) sets the root widget's render translation to the original Y plus the setting (virtual 3840x2160 pixels, `+Y` is down). The original translation is read once per controller, so repeated changes never add up and 0 restores it. Vanilla never writes the root's translation (the controller has no `SetTranslation`/`SetMargin`, and the bar's animations only target child widgets), so it is not overwritten. Called at the end of the `RegisterPSMListeners` wrap and from `OnModSettingsChange`. Maximum 300 (about 14 % of the screen height) keeps the bar clear of the interaction prompts and dialogue list below the crosshair; this limit is inferred from the HUD layout, not measured in the game.

## 0.1.0 (unreleased)

### Summary

- New mod. The stamina bar near the crosshair is now shown only while your stamina is below 100 % (setting Stamina bar > Only when used, the default). Vanilla keeps the full bar on screen in combat and in dangerous areas.
- The Stamina bar setting also offers Vanilla and Always hidden, and changes apply at once.
- Advanced: "Ignore holster key toggle" (on by default) stops the holster key from hiding the bar for good.

### Details

Issue #143. Wraps `StaminabarWidgetGameController.EvaluateStaminaBarVisibility` (public final, 2.51): the vanilla evaluation runs first and the wrap only ever hides further, so the cinematic tiers 4/5 keep hiding the bar. Only when used hides it when `m_currentBarValue >= 1.0` (vanilla uses the same test, but only out of combat and outside Restricted/Dangerous zones). Ignore holster key toggle clears `m_forceHidden` before the vanilla evaluation. `RegisterPSMListeners` (called from `OnPlayerAttach` after `m_playerPuppet` is set) is wrapped to hand the controller to `BKHSystem` (live re-evaluation from `OnModSettingsChange`) and to read the real stamina value once, because vanilla starts with 0 until the first pool change. Bar parameters are `ref<GameObject>` (redscript 0.5.32 rejects the bare class type in a wrap). Compiles with 0 errors on redscript 0.5.32 and 1.0.5 against the 2.51 bundle. Not tested in the game.
