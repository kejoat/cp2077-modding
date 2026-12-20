<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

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
