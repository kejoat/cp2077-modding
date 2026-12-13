<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Cyberpsycho

A cyberware and combat-loadout mod for Cyberpunk 2077: configurable cyberware capacity, more slots per body part,
cyberware swaps without a ripperdoc, a cyberdeck together with a Sandevistan and a Berserk, a Projectile Launcher
together with a melee arm, eight extra quickslot keys, healing items that no longer block each other, and automatic
Berserk and Overclock triggers. Everything is configured in the game through **Mod Settings**.

Status: **0.1.6, unreleased.** Built and compile-checked against the game's 2.51 scripts and TweakDB. 0.1.0 and 0.1.1
were tested in the game on old saves; 0.1.2 makes the slot sliders match what the Cyberware screen shows, logs every
body part's slot state, and no longer redoes its work when another mod saves its settings; 0.1.3 removes the eyes
slider (the face always stays vanilla); 0.1.4 moves the hooks' work off the game's worker threads (issue #19); 0.1.5
narrows the capacity slider ranges; 0.1.6 adds the compact Cyberware screen layout and the faceplate slot.
0.1.2 to 0.1.6 are **not yet tested in the game**.

## Features

- **Cyberware capacity:** capacity at level 1, capacity per level and a flat bonus replace the vanilla formula
  (24 + 3 per level). Shards, perks, the Engineer skill and the capacity booster still add on top. Totals may go past
  the engine's own cap of 450 (the mod raises it); the settings warn about that.
- **Slots per body part** (needs Cyberware-EX): one slider per body part except the face (eyes) and the immune
  system, which stay vanilla. Defaults: operating system 3, arms 2, all others vanilla. Lowering a count moves the cyberware from the removed slots to your inventory. Changes wait until
  you are out of combat. Buying slots at ripperdocs is switched off while the sliders are on.
- **Slot repair for old saves** (works without Cyberware-EX): removes slots that a slot mod which is no longer
  installed left in the save; the cyberware in them goes to your inventory. See "Old saves" below.
- **Cyberdeck + Sandevistan + Berserk** at the same time (OS slots 3 or more; one of each type).
- **Projectile Launcher + melee arm** at the same time (arm slots 2 or more).
- **Insta-swap:** equip, swap and unequip cyberware for free in the inventory's Cyberware tab, anywhere, but not in
  combat. Requirements (capacity, level, perks) stay.
- **Quickslots:** eight keys (F1, F2, F3, F4, F6, F7, F8, F10 by default; rebind in Mod Settings). Each slot holds one
  of: MaxDoc, Bounce Back, Blood Pump, grenades (tap = next grenade type for the grenade key, hold = previous),
  Sandevistan, Berserk, Overclock, Projectile Launcher (puts it on the grenade key). A healing slot uses that item
  directly and then puts the previous item back into the healing hotkey.
- **Healing items:**
  - no mutual cancel: a MaxDoc no longer ends a running Bounce Back or Blood Pump regeneration;
  - a running regeneration keeps its strength when you swap the item in the healing hotkey;
  - when two regenerations overlap and one ends, the other continues;
  - **separate charges and recharge times per item** (MaxDoc, Bounce Back, Blood Pump), each configurable. The
    charge display shows the item in the healing hotkey.
- **Automatic Overclock**, each trigger a toggle: on by default "quickhack failed for lack of RAM" and "RAM at or
  below 20 % with health at or above 60 %"; off by default "low RAM with 3 or more enemies" and "auto-cancel below
  25 % health". Never starts during Berserk; one shared minimum interval.
- **Automatic Berserk** at low health (off by default), with a re-arm threshold and a minimum interval.
- Sandevistan is never triggered automatically.
- **Compact Cyberware screen** (on by default): the body parts are rearranged so that many slots fit: face slots
  beside the head, legs at the bottom behind the body, rows of about 4 to 5 slots beside the body and wider rows at
  the bottom. A body part with more slots than its row holds continues in another row with the same label.
- **Faceplate slot** (off by default): a second face slot for the Behavioral Imprint-synced Faceplate, without the
  quest that normally unlocks it. Slot 1 takes optics only, slot 2 the faceplate only.

## Requirements

| What | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 | Built for the 2.5x patch line, with or without Phantom Liberty |
| RED4ext | 1.31.1 (on 2.51: a build with the 2.51 fix) | Needed by TweakXL, Mod Settings and Input Loader |
| redscript | 0.5.32 or 1.0.5 | Script compiler; the scripts compile with both |
| TweakXL | 1.12.2 (2.51: 1.13.0) | **Required.** Raises the capacity cap (`r6/tweaks`) |
| Mod Settings | 0.2.38 (2.51: a build with the key-binding fix) | Settings page and key fields. Without it the defaults apply. Needs ArchiveXL |
| Input Loader | 0.2.6 | **Optional.** Only for the quickslot keys |
| Cyberware-EX | 1.7.2 | **Optional (soft dependency).** Needed for the slot sliders and therefore for deck + Sandevistan + Berserk and launcher + melee arm. Needs Codeware and TweakXL |

Without Cyberware-EX, capacity, insta-swap, quickslots, healing, the automatic triggers and the slot repair work;
the slot sliders do nothing. Cyber Engine Tweaks is not needed.

**Cyberware-EX:** install only Cyberware-EX itself. Its optional override config is not needed (this mod ships the
same switch, `CyberwareEx.OverrideMode.reds`; having both is harmless). Do not install Cyberware-EX customization
add-ons that change the slot maximums together with this mod unless you want those maximums; do not install
Cyberware-AE (a fork) alongside.

## Install

1. Install RED4ext, redscript, TweakXL, Mod Settings (with ArchiveXL), and if wanted Input Loader and Cyberware-EX
   (with Codeware).
2. Copy the mod's `r6` folder into the game folder, so the files end up in:
   - `<game folder>/r6/scripts/Cyberpsycho/` (scripts)
   - `<game folder>/r6/tweaks/Cyberpsycho/` (TweakXL data)
   - `<game folder>/r6/input/cyberpsycho.xml` (quickslot keys, used by Input Loader)

   With Vortex, use "install from file" on a release zip instead.
3. Start the game and open Mods > Cyberpsycho in the main or pause menu.

## Old saves with extra slots (slot repair)

A save remembers every cyberware slot a slot mod added (for example Cyberware-EX). Vanilla never removes them: after
uninstalling the slot mod they still show in the Cyberware screen, cannot be used properly, and the cyberware in them
can neither be unequipped nor be relied on (a second operating system, for example, is not active).

1. Mods > Cyberpsycho > **Cyberware slot repair (old saves)** > **Repair cyberware slots**:
   - **Vanilla counts:** every body part goes back to its vanilla number of slots;
   - **Current settings:** with Cyberware-EX the slot sliders; without it the same as Vanilla counts.
2. Close the menu and wait a few seconds out of combat (or load the save). A message reports how many slots were
   removed and how many cyberware moved to the inventory; the debug log file lists each body part.
3. Re-equip what you want in the Cyberware tab (insta-swap) or at a ripperdoc, then save.

The option can stay on: a save without extra slots is left alone. Cyberware that a quest locks (tag `UnequipBlocked`)
keeps its slot; the message reports it. The repair never runs in combat, in a menu or while loading. While it is on,
"Vanilla counts" wins over the slot sliders.

## Uninstall

1. **Extra slots stay in the save.** Before removing this mod or Cyberware-EX, set **Repair cyberware slots** to
   **Vanilla counts**, close the menu, wait a few seconds out of combat (cyberware from the removed slots goes to your
   inventory), and save. Vanilla never trims extra slots from a save.
2. **Faceplate slot:** turn it off first, close the menu and wait a few seconds (the faceplate goes to the inventory).
   Left on, the slot locks again when the mod is gone and the game drops the faceplate from it on the next load (it
   stays in the inventory).
3. Delete the three paths above.

What else happens to a save:

- Capacity, the healing changes, quickslots and the triggers end with the mod (nothing of them is stored in the save,
  except the per-item charge counters, which are quest facts `cyberpsycho_heal_*` that then do nothing).
- If you lower the capacity below what you have installed, vanilla over-allocation rules apply (you cannot install
  more until you have room).

Settings live in Mod Settings' own file.

## Settings

In the main or pause menu: Mods > Cyberpsycho. Defaults that differ from vanilla are in **bold**.

### Cyberware capacity

| Setting | Default | Meaning |
| --- | --- | --- |
| Enabled | off | Use the values below instead of the vanilla formula |
| Capacity at level 1 | 24 | 0 to 2000 |
| Capacity per level | 3 | 0 to 20, step 0.5 |
| Extra capacity | 0 | 0 to 2000, step 10 |

Totals above 450 go past the vanilla engine cap. The mod raises the cap to 10000 and widens the ripperdoc bar, but
the game was never made for such values (bars, menus): **untested**.

### Cyberware slots (needs Cyberware-EX)

| Setting | Default | Range |
| --- | --- | --- |
| Enabled | **on** | Off: the mod does not touch slot counts (and Cyberware-EX's own slot purchase works again) |
| Operating system | **3** | 1 to 4 |
| Arms | **2** | 1 to 4 |
| Frontal cortex, circulatory, nervous, integumentary, skeleton | 3 | 3 to 6 |
| Hands | 2 | 2 to 4 |
| Legs | 1 | 1 to 4 |

The immune system has no extra slots in Cyberware-EX and has no slider. The face (eyes) has no slider either
(0.1.3): it holds one optics item at a time plus the mask slot that a quest unlocks, so more slots are pointless. It
always stays vanilla; face slots an older version of this mod (or Cyberware-EX) added are removed by the slot pass,
and the optics in them go to your inventory. The faceplate's own slot is the "Faceplate slot" option under Cyberware
screen. With Cyberware-EX in override mode, the
perk-gated vanilla slots (third skeleton slot, second hand slot) are always open.

The sliders count the slots the Cyberware screen draws.

Slot changes are made a few seconds after loading or after you close the menu, out of combat. A Cyberware screen
opened before that still shows the old counts; close it and wait a moment. With Debug log on, every pass logs one
line per body part (record count, the saved slot array that this mod, the Cyberware screen and Cyberware-EX all
read, the slots drawn, the setting, the target and the action).

### Cyberware slot repair (old saves)

| Setting | Default | Meaning |
| --- | --- | --- |
| Repair cyberware slots | off | Off, Vanilla counts, Current settings (see "Old saves" above). Works without Cyberware-EX |

### Cyberware screen

| Setting | Default | Meaning |
| --- | --- | --- |
| Compact layout | **on** | Rearranges the Cyberware screen (ripperdoc and inventory) so that many slots fit: face slots beside the head, legs at the bottom behind the body, rows of about 4 to 5 slots beside the body, wider bottom rows; a body part that does not fit its row continues in another row with the same label. When you open a body part's item list, its slots go back into one row. Off: the game's (or Cyberware-EX's) layout. Takes effect the next time the screen opens |
| Faceplate slot | off | Opens the second face slot (normally unlocked by a Phantom Liberty quest) for the Behavioral Imprint-synced Faceplate. Slot 1 then takes optics only, slot 2 the faceplate only, whatever equips them. The quest's own progress is not changed (the mod keeps its own save fact). Off: a faceplate in slot 2 goes to your inventory, unless the quest has unlocked the slot. Applied a few seconds after closing the menu, out of combat |

Whether Debug log is on or not, the log gets one `screen layout` line whenever the layout changes: per body part the row,
the inner edge, the label position and the number of slots. Send it with a screenshot if something overlaps.

### Insta-swap

| Setting | Default | Meaning |
| --- | --- | --- |
| Equip cyberware anywhere | **on** | Equip, swap and unequip in the inventory's Cyberware tab; not in combat. Click (or the select key) on an owned item equips it, the unequip key removes one; the hints show when it is allowed |

### Quickslots

| Setting | Default | Meaning |
| --- | --- | --- |
| Enabled | **on** | Needs Input Loader |
| Show messages | on | Short on-screen messages (grenade type, recharge time, missing item) |
| Slot 1 to 8 | **MaxDoc, Bounce Back, Blood Pump, Grenades, Sandevistan, Berserk, Overclock, Projectile Launcher** | Empty or one of these |
| Slot 1 to 8 key | **F1, F2, F3, F4, F6, F7, F8, F10** | Any key |
| Healing slot puts the old item back | on | Restores the previous healing hotkey item after use |

### Healing items

| Setting | Default | Meaning |
| --- | --- | --- |
| No mutual cancel | **on** | Using one healing item no longer ends the others' effects |
| Regeneration survives swaps | **on** | Regeneration keeps the strength it had when used |
| Overlapping regenerations | **on** | When one regeneration ends, another running one continues |
| Charges | **Per item** | Shared (vanilla) or Per item |
| MaxDoc / Bounce Back / Blood Pump charges | 2 | 1 to 6 each (per item mode) |
| MaxDoc / Bounce Back / Blood Pump recharge time | 28 s | 5 to 120 s per charge (per item mode) |

### Automatic Berserk

| Setting | Default | Meaning |
| --- | --- | --- |
| Low health trigger | off | Starts an installed, charged Berserk in combat |
| Health threshold | 30 % | Fires at or below |
| Re-arm above health | 50 % | At least threshold + 5 |
| Minimum time between starts | 10 s | |

### Automatic Overclock

| Setting | Default | Meaning |
| --- | --- | --- |
| Quickhack failed for lack of RAM | **on** | Overclock starts; upload the hack again |
| Low RAM while healthy | **on** | In combat, RAM at or below the RAM threshold and health at or above the health threshold |
| RAM threshold | 20 % | |
| Health threshold | 60 % | For both low-RAM triggers |
| Re-arm above RAM | 50 % | |
| Low RAM with many enemies | off | Crowd RAM threshold 40 %, crowd size 3 |
| Auto-cancel at low health | off | Ends Overclock below 25 % health |
| Minimum time between starts | 15 s | Shared by all Overclock triggers |

All triggers need the ability installed and ready, and never fire in vehicles, scenes or as Johnny.

### Debug

| Setting | Default | Meaning |
| --- | --- | --- |
| Debug log | off | Logs capacity values, slot changes, quickslot actions, healing charges and trigger decisions |

## Known limits

- **Not yet tested in the game.** Everything is built against the game's 2.51 scripts and TweakDB data and compiles
  with redscript 0.5.32 and 1.0.5. 0.1.0 and 0.1.1 were tried on old saves (see the changelog); 0.1.2 to 0.1.6 are
  not tested yet.
- **Per-item charges** replace the vanilla charge rules: perks and cyberware that add charges or speed up recharging
  do not apply in that mode. The HUD shows at most as many charges as the vanilla pool holds (2 plus perk bonuses).
  The vanilla pool still regenerates between the mod's updates (4 per second), so a use can come up to 0.25 s early.
- **Quickslot healing** starts the normal use animation through the game's own consumable request; the game's input
  checks are repeated by the mod (scenes, focus mode, dialogue choices, carrying a body, quest restrictions).
- **Quickslots** are keyboard only; there is no on-screen slot strip (messages only). Assigning arbitrary inventory
  items to a slot is not in this version.
- **Grenade cycling** sets the grenade hotkey; throwing stays on the vanilla key. Cycling replaces a Projectile
  Launcher on that key (the launcher slot puts it back).
- **Buying slots at a ripperdoc** (Cyberware-EX's buy/reset hints) is blocked by switching the screen mode for one
  frame; the hints are still shown.
- **Slot lowering and the slot repair** stop at cyberware that cannot be removed (tag `UnequipBlocked`); that slot
  stays until the item can be unequipped.
- **Slots left over from a removed slot mod** are ignored by quickslots and the automatic triggers, and insta-swap
  never fills them; run the slot repair. Cyberware-EX in its expansion mode (slot records changed in TweakDB) is
  treated as vanilla counts by the repair.
- **Insta-swap:** the inventory screen may need a moment to refresh its slot grid after an equip (not verified).
- **Capacity** above 450 is untested by the game.
- **Compact layout:** positions come from measurements of one 2.51 screenshot (16:9, Cyberware-EX 1.7.2); other
  aspect ratios, languages with much longer body-part names and gamepad navigation between the moved rows are
  untested. With slot counts far above Cyberware-EX's maxima a body part may not fit anywhere; it then stays in one
  long row (the log says "CRAMMED").
- **Faceplate slot:** the face's item list still shows optics and the faceplate together; each goes to its own slot.
- **Debug log file:** turn on Debug log in Mod Settings. With the native plugin of the Breach Solver mod (BreachSolverNative, optional) installed, the mod appends one line per event to `<game folder>/red4ext/logs/cp2077-modding/cyberpsycho.log` (with date and time; each line is written at once, so the last lines before a crash survive; above about 1 MB the file is moved to `cyberpsycho.old.log`). Without it, the optional frameworks Red File System (RED4ext plugin, MIT, github.com/Cyberpunk2077-Mods/RedFileSystem) and Codeware write `<game folder>/r6/storages/Cyberpsycho/debug.log` (above about 1 MB moved to `debug.old.log` on the next start); without those, the lines only go to the game's `FTLog` native, which is not written to any file on 2.51 (nothing to find in `r6/logs/`). Each line also carries `[t=seconds]`, the engine time since the game started. Attach the file to bug reports.

## Credits

- Slots, the OS combination and the arms combination run on **Cyberware-EX** by psiberx (MIT,
  github.com/psiberx/cp2077-cyberware-ex). No code of it is included; this mod calls its public API and ships the
  module switch for its documented override mode.
- Prior art studied for the design only (no code or assets used): see DESIGN.md. Custom Quickslots has no license and
  was not used.
- redscript by jac3km4; TweakXL by psiberx; Mod Settings and Input Loader by jackhumbert.

## For developers

- `tests/cp_ref.py` mirrors the pure logic in `r6/scripts/Cyberpsycho/Logic.reds` (capacity math, slot lowering
  plan, slot repair plan, trigger hysteresis, quickslot cycling, per-item charges). Run the tests from the repository root:
  `python -I -m unittest discover -s mods/cyberpsycho/tests`.
- Design, decisions and implementation notes: [DESIGN.md](DESIGN.md).

## License

AGPL-3.0-or-later (see the repository's `LICENSE`).
