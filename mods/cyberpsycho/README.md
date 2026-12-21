<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Cyberpsycho

<p align="center"><img src="images/cyberpsycho-thumb.jpg" alt="Cyberpsycho: a cyborg with chrome arms charging through a rainy neon street" width="640"></p>

Download: [Nexus Mods](https://www.nexusmods.com/cyberpunk2077/mods/41473) · source on GitHub (this folder)

A cyberware and combat-loadout mod for Cyberpunk 2077: configurable cyberware capacity, more slots per body part,
cyberware swaps without a ripperdoc, a cyberdeck together with a Sandevistan and a Berserk, a Projectile Launcher
together with a melee arm, switching between several melee arms, up to six extra quickslots (cells in the inventory's Quick Access panel and on the HUD,
picked like the game's own), healing items that no longer block
each other, Berserk with firearms (optional), automatic Berserk and Overclock triggers, and (optional, 0.3.0) actual
**cyberpsychosis** when you chrome up past your capacity. Everything is configured in the game through **Mod Settings**.

> [!CAUTION]
> Not compatible with other Cyberware-EX customization files or presets, or with Cyberware-AE. With both installed, no script mod loads (redscript "compilation failed"). Keep only one.

> [!IMPORTANT]
> **Requires:** Made for Cyberpunk 2077 2.51. RED4ext 1.32.0+, redscript 0.5.32 (not 1.0.x yet: Codeware and Mod Settings fail there), TweakXL 1.13.0+.
>
> **Optional:** Mod Settings 0.2.39+ with ArchiveXL 1.29.0+ (settings page; without it the defaults apply), Cyberware-EX 1.7.2 (slot sliders; needs Codeware and TweakXL), Input Loader 0.2.7+ (the mod's own keys), Codeware 1.21.6+ (the name of the Immunosuppressant item, Cyberpsychosis only).

## Features

- **Cyberpsychosis** (0.3.0, off by default): you may install cyberware over your capacity, also without the
  Edgerunner perk, by up to 25 % of your capacity (setting). With Edgerunner a free part (50 by default, up to 500)
  carries no risk; beyond it, and without the perk from the first point, the risk of a psychotic episode builds up
  while you play: at 5 % over about one episode in three hours, at 25 % over about one in five minutes (both
  adjustable). Episodes strike mostly at stress moments: combat starts, you take damage, low health, a kill. Never
  during Edgerunner's Fury. An episode: warning signs (screen glitch, HUD flicker, a message, V draws a weapon), then
  the red Berserk look for the whole episode, healing items, grenades, gadgets and vehicles locked, V keeps a weapon
  drawn, one NCPD star and civilians fleeing; afterwards a blackout (fade to black, time passes) and V feels drained
  for a minute. Black Lace raises the risk; Immunosuppressants, sold at every ripperdoc, lower it. Since 0.3.1 the
  chrome takes over during the episode: in rounds until it ends, V sprays bullets from the hip at people nearby and
  into empty space (or attacks with a melee weapon), and screams. See "Cyberpsychosis" below.
- **Cyberware capacity:** capacity at level 1, capacity per level and a flat bonus replace the vanilla formula
  (24 + 3 per level). Shards, perks, the Engineer skill and the capacity booster still add on top. Totals may go past
  the engine's own cap of 450 (the mod raises it); the settings warn about that.
- **Slots per body part** (needs Cyberware-EX): one slider per body part except the face (eyes) and the immune
  system, which stay vanilla. Off by default (0.2.15); when you turn it on, every count starts at vanilla (operating system 1, arms 1). Lowering a count moves the cyberware from the removed slots to your inventory. Changes wait until
  you are out of combat. Buying slots at ripperdocs is switched off while the sliders are on.
- **Slot repair for old saves** (works without Cyberware-EX): removes slots that a slot mod which is no longer
  installed left in the save; the cyberware in them goes to your inventory. See "Old saves" below.
- **Cyberdeck + Sandevistan + Berserk** at the same time (slots on, OS slots 3 or more; one of each type).
- **Projectile Launcher + melee arm** at the same time (slots on, arm slots 2 or more).
- **Arm switching** (0.2.2): with two or more melee arms installed (Mantis Blades, Gorilla Arms, Monowire), the arm
  key (4) draws the arm you used last; pressing it again while an arm is out draws the next one; an own key (Num 5)
  does the same from any weapon. A short notice shows the arm's name. The Projectile Launcher stays on the grenade
  key.
- **Insta-swap:** equip, swap and unequip cyberware for free in the inventory's Cyberware tab, anywhere, but not in
  combat. Requirements (capacity, level, perks) stay.
- **Ability key** (0.1.9, optional): take Overclock and/or Berserk off the ability key (E), so E is the Sandevistan
  only; both then work through their own keys (unassigned by default since 0.2.4: set them in Mod Settings; a removed
  ability's HUD cell shows only while its key is set).
- **Quickslots** (0.1.7, native cells since 0.2.0): up to 6 own slots, each with its own key (5, 6, 7, 8, 9, 0
  by default), its own cell in the inventory's **Quick Access** panel after the game's grenade cell
  (click it and pick the item in the game's own list, like for the game's cells) and its own cell in a row on the HUD
  next to the game's quickslots (the game's item display: icon, count or charges; recharge bar, key, and the game's
  colours for ready / not available / active). See "Quickslots" below for assigning and using.
- **Healing items:**
  - no mutual cancel: a MaxDoc no longer ends a running Bounce Back or Blood Pump regeneration;
  - a running regeneration keeps its strength when you swap the item in the healing hotkey;
  - when two regenerations overlap and one ends, the other continues;
  - **separate charges and recharge times per item** (option, off by default since 0.2.15: the game's shared charges; MaxDoc, Bounce Back, Blood Pump), each configurable. The
    charge display shows the item in the healing hotkey.
- **Automatic Overclock**, each trigger a toggle, all off by default (since 0.2.15; Overclock is paid with health): "quickhack failed for lack of RAM", "RAM at or
  below 20 % with health at or above 60 %", "low RAM with 3 or more enemies" and "auto-cancel below
  25 % health". Never starts during Berserk; one shared minimum interval.
- **Automatic Berserk** at low health (off by default), with a re-arm threshold and a minimum interval.
- Sandevistan is never triggered automatically.
- **Berserk: allow ranged weapons** (off by default): Berserk no longer swaps to a melee weapon and firearms stay
  usable, with the full HUD (crosshair, ammo, loot and quest markers); all other Berserk effects stay.
- **Compact Cyberware screen** (on by default): the body parts are rearranged so that many slots fit: face slots
  beside the head, legs at the bottom behind the body, rows of about 4 to 5 slots beside the body and wider rows at
  the bottom. A body part with more slots than its row holds continues in another row with the same label.
- **Faceplate slot** (off by default): a second face slot for the Behavioral Imprint-synced Faceplate, without the
  quest that normally unlocks it. Slot 1 takes optics only, slot 2 the faceplate only.
- **Screen effects** (0.1.8): the full-screen effects of Overclock and Berserk can be cut to a short flash at the
  start or switched off; the Sandevistan look can be switched off. The abilities themselves stay unchanged. No
  percentage slider: the game's effects have no strength value to scale.

## Requirements

| What | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 and 2.50 | Tested on 2.51 and 2.50 (see Game versions) |
| RED4ext | 1.32.0 | Needed by TweakXL, Mod Settings and Input Loader |
| redscript | 0.5.32 (not 1.0.x yet: Codeware and Mod Settings fail there) | Script compiler; the scripts compile with both |
| TweakXL | 1.13.0 | **Required.** Raises the capacity cap, adds two icon records, gives Black Lace the inhaler model and timings and adds the ripperdocs' booster stock (`r6/tweaks`, 0.2.14) |
| Mod Settings | 0.2.39 | Settings page and key fields. Without it the defaults apply. Needs ArchiveXL |
| Input Loader | 0.2.7 | **Optional.** Only for the mod's own keys (quickslots and the optional backpack shortcut, Overclock / Berserk keys, next-arm key) |
| Codeware | 1.21.6 | **Optional.** Only the name and description of the Immunosuppressant (Cyberpsychosis); without it the item has no name |
| Cyberware-EX | 1.7.2 | **Optional (soft dependency).** Needed for the slot sliders and therefore for deck + Sandevistan + Berserk, launcher + melee arm and several melee arms. Needs Codeware and TweakXL |

Without Cyberware-EX, capacity, insta-swap, quickslots, healing, the automatic triggers and the slot repair work;
the slot sliders do nothing. Cyber Engine Tweaks is not needed.

**What override mode means for Cyberware-EX users:** this mod switches Cyberware-EX to its "override mode" (file
`CyberwareEx.OverrideMode.reds`, an empty marker file). In override mode extra slots are counted per save and changed
by script instead of by the game's data. That is what the slot sliders need. Cyberware-EX's slot prices and maximums
are its own defaults, except the raised maximums above. If you used Cyberware-EX without it, its slots may be handled
differently from before: check the Cyberware screen once after installing, and see "Old saves" below. Details of
Cyberware-EX's normal mode are not verified here. Cyberware-EX's own override add-on is not needed (having both is
harmless, it is the same empty marker).

**Cyberware-EX:** install only Cyberware-EX itself. Its optional override config is not needed (this mod ships the
same switch, `CyberwareEx.OverrideMode.reds`; having both is harmless). Since 0.1.7 this mod also ships Cyberware-EX's
customization module (`CyberwareEx.Customization.reds`: Cyberware-EX's own defaults, only the maxima raised: frontal
cortex 9, skeleton 8, nervous system, integumentary and circulatory 7, hands 5). **Do not install any Cyberware-EX
customization file or preset together with this mod**: two of them do not compile, and then no script mod loads. Do not
install Cyberware-AE (a fork) alongside.

## Game versions

Works on game **2.51** and **2.50** from the same file (tested on both).

For 2.50 use the older framework versions that match that game version (the minimums in the table above are for 2.51):

- Required: RED4ext 1.31.1, redscript 0.5.32, TweakXL 1.12.2, Mod Settings 0.2.38.
- Optional: Input Loader 0.2.6, Codeware 1.21.6, Cyberware-EX 1.7.2.
- No feature differences.

## Install

1. Install RED4ext, redscript, TweakXL, Mod Settings (with ArchiveXL), and if wanted Input Loader and Cyberware-EX
   (with Codeware). **Do not add any other Cyberware-EX customization file or preset** (see the warning at the top).
2. Copy the mod's `r6` and `archive` folders into the game folder, so the files end up in:
   - `<game folder>/r6/scripts/Cyberpsycho/` (scripts)
   - `<game folder>/r6/tweaks/Cyberpsycho/` (TweakXL data)
   - `<game folder>/r6/input/cyberpsycho.xml` (quickslot keys, used by Input Loader)
   - `<game folder>/archive/pc/mod/cyberpsycho-ui.archive` (one icon, 0.3.10; without it only that icon is missing)

   The repository has no archive; use a release zip, or build it (see "For developers").

   With Vortex, use "install from file" on a release zip instead.
3. Start the game and open Mods > Cyberpsycho in the main or pause menu.

## Old saves with extra slots (slot repair)

A save remembers every cyberware slot a slot mod added (for example Cyberware-EX). Vanilla never removes them: after
uninstalling the slot mod they still show in the Cyberware screen, cannot be used properly, and the cyberware in them
can neither be unequipped nor be relied on (a second operating system, for example, is not active).

1. Mods > Cyberpsycho > **Advanced** > switch on **Show advanced settings**, then **Repair cyberware slots (old saves)**
   (same category):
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
3. Delete the four paths above.

What else happens to a save:

- Capacity, the healing changes, quickslots and the triggers end with the mod (nothing of them is stored in the save,
  except the per-item charge counters and the quickslot assignments, which are quest facts `cyberpsycho_heal_*` and
  `cyberpsycho_qs*` that then do nothing).
- The list of sold unique cyberware (0.2.12, "Buy back sold unique cyberware") is a field of the mod's own scriptable
  system in the save (`Cyberpsycho.CPSoldCyberware`); without the mod the game skips it. Nothing is added to the
  shops' own stock.
- Items the quickslots lend to the grenade hotkey (and a Blood Pump to the healing hotkey) are back there a moment
  after use; the heal values a MaxDoc or Bounce Back lends are back a second after the heal. A Projectile Launcher
  that a slot put on the grenade key stays there (as if you had chosen it). The extra Quick Access cells are not
  saved anywhere; without the mod the panel shows the game's two cells again.
- If you lower the capacity below what you have installed, vanilla over-allocation rules apply (you cannot install
  more until you have room).

- **Cyberpsychosis:** turn it off first if you are over the vanilla cyberware limit, and remove cyberware until you
  are within it (the mod keeps exactly the allowance an installed overload needs while the feature is off and tells
  you so). Without the mod, Edgerunner's health cost grows with every point over its 50 (0.5 % max health per point),
  so a large overload would cost a large part of your health. Immunosuppressants you own stay in the inventory as an
  item without effect.

Settings live in Mod Settings' own file.

## Cyberpsychosis (0.3.0)

How it works:

- **Allowance:** your normal capacity stays. On top of it you may install the free part (Edgerunner only) plus the
  maximum overload (25 % of your capacity by default).
  The capacity bar on the Cyberware screen shows the parts to scale (0.3.10): the thick line with the number is your
  real capacity, red above it is Edgerunner's free part, blue is the overload with the risk. Without the perk blue
  starts at the line and the locked red block stays behind it, faded; point at red or its lock and it comes to the
  front. Point at the blue part for its numbers (points, the percentage from "Maximum overload", points in use).
  Edgerunner's health cost (0.5 % max health per point over, 25 % when its allowance is full) scales with the larger
  allowance, so it stays at 25 % at the most. Without the perk there is no health cost and no Fury.
- **Risk:** only points beyond the free part count, in percent of your capacity. The expected time between episodes
  falls evenly on a log scale from 3 hours at 5 % to 5 minutes at 25 % (below 5 % even rarer, above 25 % more often).
  The risk builds up while you play (not in menus, vehicles or scenes, not during Fury or the cooldown) and is
  checked at stress moments, at the latest every 2 minutes, so most episodes start in a fight. Black Lace doubles the
  risk while it works; an Immunosuppressant halves it (both adjustable).
- **Episode:** warning signs for 5 s, then 45 s of cyberpsychosis (both adjustable): the red Berserk look (not
  affected by the Berserk screen-effect setting), no healing items, grenades, gadgets or vehicles, no time skip,
  V draws a weapon again whenever the hands are empty (guns and melee both work), one NCPD star (where the police can
  react and you have none) and civilians around you panic. It ends early if V dies or a scene starts.
- **Takeover (0.3.1 to 0.3.3):** the chrome takes over aim and trigger, in rounds until the episode ends. V draws
  the fastest-firing gun from the three weapon slots (SMG, assault rifle or machine gun first, then pistol or
  revolver, then shotgun, then the rest) and sprays from the hip: the view turns, a little too far and back, between
  nearby people (enemies and police first, otherwise civilians; never companions or friendly NPCs) and empty space,
  with a strong wobble, and V fires whether or not anyone is in the crosshair. A round is 1 to 3 short bursts
  (setting; 1 to 2 s, a few quick shots with semi-automatic guns) with pauses of 2 to 3 s, sometimes 4 to 6 s; then
  you get control back for 4 to 8 s, then the next round, until the episode wears off. Reloads are the game's own.
  With "Free ammo during takeover" (off by default) your ammo reserve is back to what it was afterwards. A gun
  without ammo is skipped. Without a gun V attacks the nearest victim within reach with a melee weapon, melee
  cyberarms or fists, 3 to 6 s per round. During a round your aim and fire input is ignored and the weapon keys are
  locked; you can still move.
- **Screams (0.3.1 to 0.3.3):** V screams when the episode starts and screams, shouts or laughs every 2 to 5 s
  while it lasts, in V's own voice; each sound is played twice at once plus one of V's own pain or attack cries, to
  be louder.
  Since 0.3.4 the start is one long scream chosen by V's voice (male: a quest scream from the game; female: her
  long death scream), played three ways at once and repeated once or twice later in a longer episode.
- **Unstoppable (0.3.5):** during the episode V cannot be knocked down or stunned (the game's own knockdown and stun
  immunity), and can be again afterwards.
- **Tech weapons (0.3.6):** charge guns work in the takeover too: V holds the trigger for 0.4 to 1.2 s, then lets go.
- **Afterwards:** out of combat V blacks out (fade to black, 60 in-game minutes pass, V cannot be hurt meanwhile); in
  combat the episode just ends. Then V moves slower with a blurred view for 60 s, and no new episode comes for 10
  minutes of play.
- **Immunosuppressant:** a consumable, 3 per restock at every ripperdoc's Trade tab (only listed while Cyberpsychosis
  and "Sell immunosuppressants" are on), at a booster's price; it works as long as a booster.
- Testing: the [diagnostics](../diagnostics/) mod has a key that starts an episode at once and a log of every roll.

## Settings

In the main or pause menu: Mods > Cyberpsycho. Defaults that differ from vanilla are in **bold**.

**Show advanced settings** (last category, Advanced; default off) lists the options marked *(advanced)* below: fine-tuning values, timings, rarely needed fixes and the debug log. They appear in their own categories at once. Hidden options keep their values and keep working.

### Cyberpsychosis (0.3.0)

The first category of the page.

| Setting | Default | Meaning |
| --- | --- | --- |
| Cyberpsychosis | off | The master switch. Off: none of the below happens and over-capacity is vanilla (Edgerunner's 50) |
| Free over-capacity (Edgerunner) (advanced) | 50 | 50 to 500, step 10. Risk-free points over capacity with Edgerunner |
| Maximum overload (% of capacity) (advanced) | 25 | 0 to 100, step 5. How far beyond the free part you may go, with or without Edgerunner |
| Minutes between episodes at 5 % (advanced) | 180 | 15 to 600, step 15 |
| Minutes between episodes at 25 % (advanced) | 5 | 1 to 60; never more than the value at 5 % |
| Cooldown after an episode (minutes) (advanced) | 10 | 1 to 60, minutes of play |
| Warning signs (seconds) (advanced) | 5 | 0 to 15 |
| Episode length (seconds) | 45 | 15 to 180 |
| NCPD star | on | One star at the start of an episode |
| Civilians flee | on | Civilians within about 30 m panic |
| Take over aim and trigger | on | 0.3.1: V aims and fires (or attacks in melee) on its own during the episode; your aim and fire input is ignored |
| Takeover: bursts per round (advanced) | 3 | 0.3.3, 1 to 5: each round is 1 to this many bursts (default 1 to 3), then 4 to 8 s of control, until the episode ends; melee 3 to 6 s per round |
| Takeover: aim sway (%) (advanced) | 100 | 0 to 200: how much the aim wobbles |
| Free ammo during takeover | off | 0.3.2: the takeover's shots don't cost your ammo reserve (restored when the episode ends; magazines still empty and reload) |
| Screams | on | 0.3.1: V screams at the start and every 2 to 5 s |
| Blackout | on | Fade to black after an episode (out of combat) |
| Blackout time passed (minutes) (advanced) | 60 | 0 to 240 in-game minutes |
| Drained afterwards (seconds) (advanced) | 60 | 0 to 300: slower, blurred view |
| Black Lace raises the risk (advanced) | 2.0 | 1 to 5 times |
| Sell immunosuppressants | on | 3 per restock at every ripperdoc, only while Cyberpsychosis is on |
| Immunosuppressant risk cut (%) (advanced) | 50 | 0 to 100 |

### Cyberware capacity

| Setting | Default | Meaning |
| --- | --- | --- |
| Enabled | off | Use the values below instead of the vanilla formula |
| Capacity at level 1 (advanced) | 24 | 0 to 2000 |
| Capacity per level (advanced) | 3 | 0 to 20, step 0.5 |
| Extra capacity | 0 | 0 to 2000, step 10 |

Totals above 450 go past the vanilla engine cap. The mod raises the cap to 10000 and widens the ripperdoc bar, but
the game was never made for such values (bars, menus): **untested**.

### Cyberware slots (needs Cyberware-EX)

| Setting | Default | Range |
| --- | --- | --- |
| Enabled | off | Off (default since 0.2.15): the mod does not touch slot counts (and Cyberware-EX's own slot purchase works again) |
| Operating system | 1 | 1 to 4 (default since 0.2.15; before: 3) |
| Arms | 1 | 1 to 4 (default since 0.2.15; before: 2) |
| Frontal cortex | 3 | 3 to **9** (Cyberware-EX alone: 6) |
| Skeleton | 3 | 3 to **8** (0.2.13; Cyberware-EX alone: 6) |
| Integumentary, circulatory | 3 | 3 to **7** (Cyberware-EX alone: 6) |
| Nervous system | 3 | 3 to **7** (0.2.7; Cyberware-EX alone: 6) |
| Hands | 2 | 2 to **5** (0.2.13; Cyberware-EX alone: 4) |
| Legs | 1 | 1 to 4 |

The immune system has no extra slots in Cyberware-EX and has no slider. The face (eyes) has no slider either
(0.1.3): it holds one optics item at a time plus the mask slot that a quest unlocks, so more slots are pointless. It
always stays vanilla; face slots an older version of this mod (or Cyberware-EX) added are removed by the slot pass,
and the optics in them go to your inventory. The faceplate's own slot is the "Faceplate slot" option under Cyberware
screen. With Cyberware-EX in override mode, the
perk-gated vanilla slots (third skeleton slot, second hand slot) are always open.

The sliders count the slots the Cyberware screen draws.

With the compact layout, a skeleton of 8 shows as 4 slots left of the body and 4 right of it in the hand row, and 5
hand slots in one row (0.2.13). Their last slot reaches under the armor meter's value label; the meters are drawn
above the slots, so the numbers stay readable.

Slot changes are made a few seconds after loading or after you close the menu, out of combat. A Cyberware screen
opened before that still shows the old counts; close it and wait a moment. With Debug log on, every pass logs one
line per body part (record count, the saved slot array that this mod, the Cyberware screen and Cyberware-EX all
read, the slots drawn, the setting, the target and the action).

### Cyberware slot repair (old saves, in the Advanced category)

| Setting | Default | Meaning |
| --- | --- | --- |
| Repair cyberware slots (old saves) (advanced) | off | Off, Vanilla counts, Current settings (see "Old saves" above). Works without Cyberware-EX |

### Cyberware screen

| Setting | Default | Meaning |
| --- | --- | --- |
| Compact layout | **on** | Rearranges the Cyberware screen (ripperdoc and inventory) so that many slots fit: face slots beside the head, legs at the bottom behind the body, rows of about 4 to 5 slots beside the body, wider bottom rows; a body part fills its own row outward as far as the meters allow and continues in another row with the same label only when that row is full (a part and the row directly below it are balanced, e.g. 4 + 4). The capacity and armor meters move 100 units outward (0.1.7) and 100 units up (0.1.9); when it saves a row, the left nervous and integumentary rows move down a little so the nervous row lies below the meter and may reach the screen margin. At the maxima: frontal cortex 5 + 4 on the left, skeleton 4 left + 3 right, nervous system 6 in one row, integumentary 7 and circulatory 7 at the bottom. When you open a body part's item list, its slots go back into one row. Off: the game's (or Cyberware-EX's) layout. Takes effect the next time the screen opens |
| Faceplate slot | off | Opens the second face slot (normally unlocked by a Phantom Liberty quest) for the Behavioral Imprint-synced Faceplate. Slot 1 then takes optics only, slot 2 the faceplate only, whatever equips them. The quest's own progress is not changed (the mod keeps its own save fact). Off: a faceplate in slot 2 goes to your inventory, unless the quest has unlocked the slot. Applied a few seconds after closing the menu, out of combat |
| Hide face slot without faceplate (advanced) | **on** | With the faceplate slot on: the Faceplate cell appears on the Cyberware screen only while you own a faceplate (in the inventory or equipped); an equipped one always keeps it. Only the cell is hidden (not drawn, not counted in the compact layout); the slot and the save are unchanged. Checked when the screen opens (0.2.1) |
| Hide tooltips of empty slots (advanced) | **on** | Pointing at an empty slot (inventory and ripperdoc) shows no "No cyberware to install" tooltip with the body part's description (0.2.6). Installed cyberware keeps its tooltip, a slot that needs a perk its perk tooltip, the body part's label its own tooltip. Off: as in the game |
| Keep optics at ripperdocs (advanced) | **on** | Installed optics cannot be removed at a ripperdoc, as in the game; Cyberware-EX would allow it (0.2.11). Replacing optics with others still works, and so does removing the faceplate from its own slot. Off: Cyberware-EX's removal works |
| Ripperdocs sell all lower qualities | **on** | A ripperdoc also sells the lower qualities of its cyberware, not only the quality of your level band (the game: below level 10 Common, 10 to 19 Uncommon, 20 to 29 Rare, 30 to 39 Epic, from 40 Legendary) (0.2.12). Entries a shop offers only after a quest, and the game's "next quality" offers, stay as in the game; cyberware you own is still left out by the game's rule. The lists get long: SSF's filters and its "Ripperdoc: hide owned cyberware" help. Off: as in the game |
| Buy back sold unique cyberware | **on** | Unique cyberware you sold (iconic pieces and quest rewards that ripperdocs do not normally sell) can be bought back at any ripperdoc, also after the shop restocks (0.2.12). Only pieces you sold yourself (at any vendor), kept per save; while you own one of that item it is not offered. Off: only the game's own buyback at the vendor you sold it to |
| Ripperdocs sell boosters | off | Every ripperdoc's Trade tab also sells Stamina Booster, RAM Jolt and Capacity Booster at the game's prices, 3 of each, refilled when the shop restocks (0.2.14). A ripperdoc visited before gets them the first time you open its Trade tab. Off: no longer listed (takes effect when the tab opens again) |
| Upgrade arrow only at a ripperdoc | **on** | The pulsing upgrade arrow on cyberware shows only at a ripperdoc, never in the inventory's Cyberware tab (upgrading works only at a ripperdoc). Tooltips keep their hint |

At the first ripperdoc visit the game's green tutorial frames follow the compact layout: they surround the row with the
body part's first slot and the two bars (0.3.11). A frame that does not fit its slots is hidden. Off: as in the game.

Whether Debug log is on or not, the log gets one `screen layout (ripperdoc)` or `screen layout (inventory)` line
whenever the layout or the screen changes: per body part the row, the inner edge, the label position and the number of
slots, and at the end where the legs anchor went (it swaps places with the widget right before the body, so the body's
animations keep their targets). Send it with a screenshot if something overlaps.

### Insta-swap

| Setting | Default | Meaning |
| --- | --- | --- |
| Equip cyberware anywhere | **on** | Equip, swap and unequip in the inventory's Cyberware tab; not in combat. Click (or the select key) on an owned item equips it, the unequip key removes one; the hints show when it is allowed |

Every equip from the Cyberware screen (inventory and ripperdoc, 0.2.3) is watched for 90 frames (1.5 s at 60 fps): if the item does
not arrive in its slot, the screen is refreshed, the item shows in the list again (it never leaves the inventory) and
a notice plus a log line say so. Skeleton cyberware with License to Chrome at level 3 gets its boost in the extra
slots 4 to 7 too (see Known limits). Since 0.2.6 the watcher also checks that the cell shows the item: if the item
is in its slot but the cell still looks empty, the body parts are redrawn the way the game does after an equip (log
line "... its cell looked empty ...; body parts redrawn").

With insta-swap on, every cell of the inventory's Cyberware tab looks the same whether it was drawn empty or emptied
later (0.2.6): an empty slot like the ripperdoc's empty slot (dark background, circuit lines, a free "+"), an
installed item with the inventory's faint frame. Off: the game's read-only look of that tab.

### Quickslots

| Setting | Default | Meaning |
| --- | --- | --- |
| Enabled | **on** | Needs Input Loader |
| Number of slots | **4** | 1 to 6 slots and keys (0.2.4: at most six) |
| Cells in the inventory | **on** | The slots as extra cells in the inventory's Quick Access panel, after the game's healing and grenade cells. Off: no extra cells (and the game's layout). Read when the inventory opens |
| Cells per row in the inventory (advanced) | **4** | 2 to 9: cells side by side in Quick Access, the game's healing and grenade cells included, before a new row starts below (0.2.1; the 0.2.0 value is not taken over). Lower it if the cells reach the character preview |
| Backpack shortcut | off | The 0.1.9 way as an extra: point at an item in the backpack (or the Cyberware tab) and press a slot's key |
| Healing through the healing key | off | Off: a MaxDoc or Bounce Back in a slot is used like one from a loot container, the game's healing cell keeps its item. On: the 0.1.9 way (the item is put into the healing cell for the use). Blood Pump always uses the second way |
| Optical Camo like Sandevistan | off | Off (as in the game): the camo starts only with a full charge, and ending it early (second press) still locks it (red) until it is full. On (0.2.7): press to turn it on, press again to turn it off; its charge drains while on and refills while off, and it can be turned on whenever charge is left. Only running completely empty locks it (red) until it is fully recharged. Drain and refill speed are the game's (camo duration, recharge time). The game's own gadget key still needs a full charge |
| Black Lace inhaler animation (advanced) | **on** | On (0.2.8): Black Lace from a slot is used like a MaxDoc: V raises the Black Lace inhaler with the MaxDoc's hand animation, and Black Lace takes effect when it is inhaled. Effects, duration and count are the game's; the healing item, its cell and its charges are not touched. Where the game would not allow healing at that moment (Berserk without "Allow healing items", climbing, swimming, another item in use) it is used at once as before. Off: used at once, as from the backpack |
| Hide empty slots (advanced) | **on** | Empty cells are not drawn; with nothing assigned the row is hidden |
| Empty quickslot icon (advanced) | **Plus** | What an empty slot cell shows, inventory and HUD: Plus (the game's generic empty slot, the default since 0.2.7), Food (the game's outline-style consumable icon), Inhaler (the game's empty healing cell), Grenade (the game's empty grenade cell, the look before 0.2.4). 0.2.7 removed Pill and None (None left the game's own empty image of the cell visible) and renamed the setting, so a stored choice starts over at Plus once (pick it again) |
| HUD horizontal offset / vertical offset (advanced) | 0 / 0 | HUD units (screen 3840 x 2160); 0 = right after the game's own quickslots, bottom left |
| HUD scale (advanced) | 100 % | 50 to 200 % |
| Show messages (advanced) | on | Short on-screen messages (missing item, recharge time, grenade type) |
| Slot 1 to 6 key | **5, 6, 7, 8, 9, 0** | Any key. Uses the slot in the world (and assigns with the backpack shortcut on). None of the defaults is bound by the game in the world (5 to 0 only feed UI number actions that no script reads); in menus 8 / 9 also switch sub-tabs, and slot keys pressed in a menu never use a slot. **Old defaults are moved once per save (0.2.4):** a slot 4 / 5 / 6 key still stored as F6 / F10 / F4 (the 0.1.7 to 0.2.0 defaults) becomes 8 / 9 / 0; any other key you set stays. Slots 7 and 8 are gone |
| Assigned (this save) | | Read only: written by the mod after loading and after every change, e.g. `1 [5] MaxDoc Mk.3; 2 [6] empty` |
| Clear a slot | No | Pick a slot (or all slots) and return to the game: that slot is emptied in the current save, the option goes back to No |

**Assigning (in the inventory, 0.2.0, fixed in 0.2.1):** open the inventory. The **Quick Access** panel is one grid
aligned with the Cyberware section above it: the game's healing cell, the game's grenade cell, then one cell per slot
(key icon in the top left corner of the frame), 4 per row by default: `[healing][grenade][5][6]` / `[7][8][9][0]`.
Empty slot cells show only their frame and key (or the icon chosen under "Empty quickslot icon") and are named
"Quickslot n".

- **Click a cell** (or select it with the controller's select button) and pick the item in the list that opens, just
  like for the game's healing and grenade cells. The list shows only what a slot can hold: MaxDoc, Bounce Back,
  grenades, food, drinks, boosters, and the installed Projectile Launcher, Optical Camo and Blood Pump (0.2.4:
  Sandevistan, Berserk and the cyberdeck are no longer slot items; a slot that still holds one is emptied on load).
  Filter buttons above the list (0.2.4, the backpack's own): All items, Consumables (healing items, boosters, Black
  Lace), Food (0.2.8: food and drinks, the mod's own button with the game's burger map icon: the game has no food
  filter), Alcohol (0.3.13: a glass; Food then lists no alcohol), Grenades, Cyberware; only the categories present are shown. The cell and the HUD cell show the pick at
  once; the game's own two cells are not changed.
- An item that is already in another slot moves. The item of the game's healing or grenade cell can be picked too.
- **Empty a slot:** the unequip button in the list, or the unequip key on the cell (as for the game's cells), or
  "Clear a slot" in Mod Settings.
- **Backpack shortcut** (option, off by default): the 0.1.7 to 0.1.9 way: point at an item in the backpack (or at an
  installed ability in the Cyberware tab) and press a slot's key; pressing it again on the same item empties the slot.
  A button hint "Quickslot (5 6 7 8)" shows on assignable items.
- A slot key pressed in a menu never uses the slot, also not right after the menu closes (0.1.9 guard).
- Assignments belong to the save (quest facts), not to Mod Settings.

**Using (in the world):**

| Slot holds | Key press |
| --- | --- |
| Food, drink, booster | Used at once (the backpack's own action); the count drops |
| Grenade | Thrown at once (quick throw). Hold the key (0.4 s) to put the next grenade type you own into this slot |
| MaxDoc, Bounce Back, Blood Pump | Used with the normal animation. Per-item charges as set under Healing items. The game's healing cell keeps its item (Blood Pump: see below) |
| Projectile Launcher | Fired at once (0.2.4; one shot, needs a charge). The grenade key keeps its grenade |
| Optical Camo | Activated (0.2.4), like with the game's gadget key; needs a full charge. Press again while it runs to end it early (0.2.6); the charge then refills from what is left, as after a normal end. A second press within half a second of the start is ignored. With "Optical Camo like Sandevistan" (0.2.7) it also starts with a partial charge and is locked only after running empty |

What the game's own cells show during a use: a MaxDoc or Bounce Back from a slot goes through the game's own "use
from a container" path (0.2.0), so the healing cell keeps its item; only the heal values of the slot's item are lent
for the use (the game reads them from the item in the healing cell) and are back a second after the heal. Two cases
still borrow a game hotkey: a grenade (the game throws only the grenade in the grenade key) and a Blood Pump (it is
cyberware; the container path is made for consumables). For the use the item is put there and the previous one comes
back right after the throw or heal; the game's cell shows the borrowed item for that moment.

### Ability key

| Setting | Default | Meaning |
| --- | --- | --- |
| Overclock off the ability key | off | On: the ability key (E) no longer starts Overclock (with Cyberware-EX it does so alone or on hold). Its HUD cell shows only while the Overclock key is set, with that key under it |
| Remove Berserk from the ability key | off | On: E no longer starts Berserk (with Cyberware-EX: while blocking). Its HUD cell shows only while the Berserk key is set |
| Overclock key | **none** (shown as F24) | Starts or ends Overclock, whatever the options above say |
| Berserk key | **none** (shown as F24) | Starts Berserk when it is charged |

Pick own keys the game does not use: with the game's default keys, T (phone, notifications), Z (pocket radio,
quickhack info) or Y (vehicle paint) would trigger both. The log names an own key that is a default key of the game
(0.2.7; keys rebound in the game's controls menu are not seen). Under the HUD cells the own key is shown on keyboard
and mouse: since 0.2.8 the cell's key label is bound to the own key's action, so the game draws the key set in Mod
Settings itself (0.2.4 to 0.2.7 set the key directly, which a label bound to the ability action ignores, so E stayed).
On a gamepad the cells keep the game's LB + RB hint (the own keys are keyboard keys).

Sandevistan always stays on E. With both options off the game's (or Cyberware-EX's) own key handling runs unchanged.
**Keys unassigned by default (0.2.4):** to clear a key again, point at its row in Mod Settings and press the reset key
(R or the middle mouse button): the default is "none". A stored Num 3 / Num 4 (the 0.1.9 to 0.2.3 defaults) is
cleared once per save; any other key you set stays. On the HUD the cells read: Sandevistan (E), then the Overclock and
Berserk cells that are shown. Not tested in the game yet.

### Arm switching

For two or more arm slots (slot sliders, needs Cyberware-EX) with several **melee arms** installed: Mantis Blades,
Gorilla Arms, Monowire. In the game the arm key (4) always draws the melee arm in the first arm slot and puts it away
when it is already out, so a second melee arm could never be used.

| Setting | Default | Meaning |
| --- | --- | --- |
| Enabled | on | The arm key draws the melee arm you used last (the game itself remembers it in your save) instead of always the first one. Off: the game's behaviour, all options below do nothing |
| Cycle arms with the arm key (advanced) | on | While a melee arm is out, pressing 4 again draws the next installed melee arm instead of putting it away. Put arms away with the holster key (**B**). With only one melee arm, 4 works as in the game |
| Show the arm's name (advanced) | on | A short notice with the arm's name on every switch |
| Next arm key | **Num 5** | Draws the next melee arm: with an arm out the one after it, otherwise (gun or empty hands) the one after the arm you used last. While you attack, block, reload, switch, throw or heal, it waits up to 2 s for a free moment; in a vehicle, a scene, while swimming or carrying a body it does nothing |

Every switch is the game's own weapon draw: the arm key's own request, or for the Num 5 key the request the weapon
wheel sends. The game's animations and rules apply (for example the restriction that allows only Gorilla Arms in
some fights). The mod changes no cyberware slot and saves nothing. The **Projectile Launcher** is not a melee arm: it
stays on the grenade key as before (Cyberware-EX keeps it there) and is never part of the cycle. Num 5 is bound
neither by the game nor by any other mod of this repository. Not tested in the game yet.

### Healing items

| Setting | Default | Meaning |
| --- | --- | --- |
| No mutual cancel | **on** | Using one healing item no longer ends the others' effects |
| Regeneration survives swaps (advanced) | **on** | Regeneration keeps the strength it had when used |
| Overlapping regenerations (advanced) | **on** | When one regeneration ends, another running one continues |
| Charges | Shared (vanilla) | Shared (vanilla, default since 0.2.15) or Per item |
| MaxDoc / Bounce Back / Blood Pump charges (advanced) | 2 | 1 to 6 each (per item mode) |
| MaxDoc / Bounce Back / Blood Pump recharge time (advanced) | 28 s | 5 to 120 s per charge (per item mode) |

### Berserk

| Setting | Default | Meaning |
| --- | --- | --- |
| Allow healing items | off | On (0.2.7): MaxDoc, Bounce Back and Blood Pump work during Berserk, with the healing key and from the quickslots; the game's charges and recharge times stay. Off: as in the game |
| Allow grenades | off | On (0.2.7): grenades can be thrown during Berserk, with the grenade key and from the quickslots; the game's charges and recharge times stay. Only grenades: Optical Camo and the Projectile Launcher stay blocked. Off: as in the game |
| Keep the HUD cells (advanced) | **on** | On (0.2.8): the healing, grenade, car and radio cells stay on the HUD during Berserk (the game hides them). A healing or grenade cell that Berserk blocks is red, the way the game shows any item you cannot use right now (the mod's quickslot cells too); with the two options above on they look and work as usual. Off: hidden as in the game. Applies from the next Berserk |
| Allow ranged weapons | off | On: Berserk keeps the gun in your hands (no swap to melee), firearms can be drawn and switched (number keys, weapon wheel). Everything else of Berserk stays: its stats, no healing items, no grenades. The full HUD stays during the whole Berserk (0.2.3: Berserk's reduced HUD mode is lifted: crosshair, ammo, hit markers, loot and quest markers, quest list, notifications); its screen effect follows the Screen effects settings. Applies at once, also during a running Berserk. From empty hands the game still draws a melee weapon first, and the Projectile Launcher stays blocked during Berserk |
| Automatic Berserk at low health | off | Starts an installed, charged Berserk in combat |
| Health threshold (advanced) | 30 % | Fires at or below |
| Re-arm above health (advanced) | 50 % | At least threshold + 5 |
| Minimum time between starts (advanced) | 10 s | |

### Automatic Overclock

| Setting | Default | Meaning |
| --- | --- | --- |
| Quickhack failed for lack of RAM | off | Overclock starts; upload the hack again |
| Low RAM while healthy | off | In combat, RAM at or below the RAM threshold and health at or above the health threshold |
| RAM threshold (advanced) | 20 % | |
| Health threshold (advanced) | 60 % | For both low-RAM triggers |
| Re-arm above RAM (advanced) | 50 % | |
| Low RAM with many enemies | off | Crowd RAM threshold 40 %, crowd size 3 (both advanced) |
| Auto-cancel at low health | off | Ends Overclock below 25 % health (advanced: Cancel below health) |
| Minimum time between starts (advanced) | 15 s | Shared by all Overclock triggers |

All triggers need the ability installed and ready, and never fire in vehicles, scenes or as Johnny.

### Screen effects

| Setting | Default | Meaning |
| --- | --- | --- |
| Overclock screen effect | Vanilla | Vanilla, **Short flash** (the purple overlay plays once when Overclock starts, about a second, then fades), **Off** (not shown). Overclock itself is unchanged |
| Berserk screen effect | Vanilla | Vanilla, Short flash (one to two seconds at the start), Off. Berserk itself is unchanged |
| Sandevistan screen effect | Vanilla | Vanilla or **Off**: the Sandevistan look that the game draws during its slow motion is switched off; slow motion and everything else stay |
| Black Lace flash (advanced) | **on** | On (0.2.7): using Black Lace shows the game's short MaxDoc flash (the game shows nothing for Black Lace). Every use: quickslot, backpack, radial menu. Off: as in the game |

Why there is no 0-100 % slider: none of these effects has a strength value. Overclock and Berserk play fixed effect
files of the game (no input parameter), and the Sandevistan look is built into the renderer (no script access). Short
flash and Off are what a mod can do without shipping edited game files.

Overclock and Berserk: the choice applies from the next activation; leaving Vanilla also ends an overlay that is
running. Sandevistan: applied a moment after closing the menu, when no slow motion runs. **Not tested in the game
yet**; if switching it shows no change, load a save or restart the game. Other slow-motion moments that use the
Sandevistan look may lose it too. Nothing of this is stored in the save.

### Advanced

| Setting | Default | Meaning |
| --- | --- | --- |
| Show advanced settings | off | Shows the options marked (advanced) on this page |
| Debug log (advanced) | off | Logs capacity values, slot changes, quickslot actions, healing charges and trigger decisions |

## Troubleshooting

- **"Compilation failed" popup at start, no Mod Settings page, all script mods missing:** most likely a second
  Cyberware-EX customization file or preset is installed next to this mod (both define `UserConfig`). Delete the
  other file (or `r6/scripts/Cyberpsycho/CyberwareEx.Customization.reds` if you prefer the other one; then the raised
  slot maximums are gone), start again. The redscript log (`r6/logs/redscript_rCURRENT.log`) names the duplicate
  `UserConfig`.

## Known limits

- **Not yet tested in the game.** Everything is built against the game's 2.51 scripts and TweakDB data and compiles
  with redscript 0.5.32 and 1.0.5. 0.1.0 and 0.1.1 were tried on old saves (see the changelog); 0.1.2 to 0.1.9 are
  not tested yet.
- **Cyberpsychosis takeover (0.3.1):** V is not walked toward a melee victim (only the game's own melee lunge closes
  short gaps); you keep moving yourself. Weapons that only fire on a held charge (tech weapons in charge mode) come
  last and are given up after 5 s without a shot. Your mouse still nudges the view, but the takeover pulls it back
  every frame. Not in vehicles.
- **Per-item charges** replace the vanilla charge rules: perks and cyberware that add charges or speed up recharging
  do not apply in that mode. The HUD shows at most as many charges as the vanilla pool holds (2 plus perk bonuses).
  The vanilla pool still regenerates between the mod's updates (4 per second), so a use can come up to 0.25 s early.
- **Quickslot healing and grenades** go through the game's own consumable and gadget requests; the game's input
  checks are repeated by the mod (scenes, focus mode, dialogue choices, carrying a body, safe zones, quest
  restrictions). Not seen in the game yet: the grenade quick throw from a script request, the container path for
  healing (0.2.0: animation, heal amount of a slot item that differs from the healing cell's item), the HUD row
  (position next to the game's cells, icon size).
- **Quick Access cells:** seen in the game in 0.2.0 (the game opens the item list for our cells itself; assigning
  did not work then, fixed in 0.2.1). Not seen yet: the 0.2.1 pick, the grid with the healing cell moved in, the gap
  between rows (8, like across), the "Quickslot n" names, gamepad navigation in the moved grid. If the cells do not
  work, turn on "Backpack shortcut" and assign as in 0.1.9.
- **Quickslot HUD cells** take their size and gaps from the game's grenade cell at run time; the key icon is the game's
  own (a button hint's key display moved into the cell), and since 0.2.0 the item inside is the game's own HUD item
  display (0.2.0 in the game: the item display did not spawn; 0.2.1 spawns it from the HUD's own library). Not seen in
  the game yet: the 0.2.1 size and key line, the order (row after the grenade cell, Sandevistan cell first among the
  ability cells with Cyberware-EX), the item display.
- **Arm switching:** with Cyberware-EX the arm you put away may look like the first melee arm while holstered
  (Cyberware-EX chooses the holstered look from the first arm slot); drawing shows the right arm. A switch from one
  arm straight to another uses the game's normal weapon change, which the game never does between two melee arms
  itself (inferred to work like any weapon change, not seen yet).
- **Ability key:** the filtered E key repeats Cyberware-EX's choice rules (Berserk while blocking, Sandevistan
  otherwise); not tested in the game. 0.2.4, not seen yet: clearing a key with Mod Settings' reset key, the own key
  shown under a vanilla ability cell, Input Loader binding "none".
- **0.2.4, not seen in the game yet:** the Projectile Launcher shot from a slot (the game's own left-hand cyberware
  request; inferred to fire once because the gadget button is not held), Optical Camo from a slot, the filter
  buttons in the slot chooser, the empty-cell icons (the game might set its own icon after ours), the key label inset
  and the HUD item display layout, the key migration (needs Mod Settings to take a value written from a script).
- **Quickslot keys** are keyboard only (the Quick Access cells work with any input). A slot whose item you have used
  up (the last food, grenade, healing item) looks empty at once on the HUD and in the inventory (0.2.6; it showed the
  item stretched in a red frame before); the slot is kept and fills again when you have the item.
- **0.2.6, not seen in the game yet:** the redraw of a cell that stayed empty after an equip (cause inferred from the
  scripts and the 0.2.5 log), the ripperdoc look of empty cells in the inventory tab, the hidden empty-slot tooltips,
  the "None" empty icon, the used-up quickslot look, ending Optical Camo early (the game itself never does that; the
  mod removes the camo's status effect the way the game removes other camo effects).
- **0.2.7, not seen in the game yet:** the charge fill in the HUD cells (built like the game's; the game clips a
  full-size image with a mask that scripts cannot add, so here the image is scaled to the charge), Optical Camo
  started with a partial charge (the mod applies the camo's own effect, as its action would with a full charge) and
  ended on an empty charge (checked four times a second, so it may run a moment longer), the Black Lace flash (the
  MaxDoc's effect on the player), the own key under the Overclock and Berserk cells (if the game redraws that label
  on its own, for example when switching between gamepad and keyboard, report it), the aligned rows of the compact
  Cyberware screen (a circulatory system of 7 now sits at the integumentary system's height and may reach 40 units
  into the x range of the marks at the right screen edge), healing items and grenades during Berserk.
- **0.2.8, not seen in the game yet:** the own key under the Overclock and Berserk cells through the own key's
  action (if the label stays empty, the game does not resolve an Input Loader action there: report it), the straight
  charge fill (two plain rectangles measured from the frame picture; the game clips its full picture with a mask that
  scripts cannot add), the HUD cells during Berserk, Black Lace with the inhaler animation (when it was the last Black
  Lace, the animation may end early at the moment of use, as the item is gone; a dropped Black Lace may now show the
  inhaler model), the Food button (its icon, its tooltip text "Food and drinks").
- **Berserk with ranged weapons:** an "action blocked" notice may still flash when a firearm is drawn during Berserk
  (the game sends it before the mod lets the weapon through; not verified). The full HUD (0.2.3) comes back up to
  0.25 s after Berserk starts. Berserk's HUD mode hides every HUD element except health bar, quickslot cells,
  minimap and interaction prompts (the game's HUD data); no element is shown only in that mode, so nothing is lost.
  With the option on, also a melee Berserk shows the full HUD. Not seen in the game yet.
- **Raised slot maxima** need Cyberware-EX and conflict with Cyberware-EX customization add-ons (see Requirements).
- **Buying slots at a ripperdoc** (Cyberware-EX's buy/reset hints) is blocked by switching the screen mode for one
  frame; the hints are still shown.
- **Slot lowering and the slot repair** stop at cyberware that cannot be removed (tag `UnequipBlocked`); that slot
  stays until the item can be unequipped.
- **Slots left over from a removed slot mod** are ignored by quickslots and the automatic triggers, and insta-swap
  never fills them; run the slot repair. Cyberware-EX in its expansion mode (slot records changed in TweakDB) is
  treated as vanilla counts by the repair.
- **Insta-swap:** the inventory screen may need a moment to refresh its slot grid after an equip; 0.2.6 redraws it
  when a cell still looks empty (not seen in the game yet).
  **Skeleton slots 4 to 7 (0.2.0 owner report, fixed in 0.2.3, not seen in the game yet):** with License to Chrome
  at level 3 the Cyberware screen waits for the boosted copy of skeleton cyberware, which the slot's power-up puts
  in; for the slots Cyberware-EX adds that power-up did not come, so the screen kept waiting (empty-looking slot,
  item gone from the list). The mod now starts the power-up itself after 20 frames (a third of a second at 60 fps) and refreshes the
  screen if it still waits (inferred from the scripts; why Cyberware-EX's own power-up does not run is not known).
  The log lines start with "equip:"; please send them if it still fails. Unequipping from slots 4 to 7 may leave the
  boosted copy in the inventory next to the original (not verified). **0.2.4:** the 0.2.3 log showed the boost arrives
  at once; the real fault was that the screen ignores the cell you click (the game puts an item into the lowest empty
  slot of the body part, or a slot of the same kind). Now the item goes into the clicked cell, whatever row it is drawn
  in; an item of the same kind already installed is still replaced in its own slot. The "equip:" line names the
  clicked cell.
- **Capacity** above 450 is untested by the game.
- **Compact layout:** positions come from measurements of one 2.51 screenshot (16:9, Cyberware-EX 1.7.2); other
  aspect ratios, languages with much longer body-part names and gamepad navigation between the moved rows are
  untested. With slot counts far above Cyberware-EX's maxima a body part may not fit anywhere; it then stays in one
  long row (the log says "CRAMMED").
- **Faceplate slot:** the face's item list still shows optics and the faceplate together; each goes to its own slot.
  With "Hide face slot without faceplate" (0.2.1) the cell is checked when the Cyberware screen opens: a faceplate
  bought while the ripperdoc screen is open shows its cell the next time the screen opens.
- **Screen effects:** no gradual strength (see Settings > Screen effects). The Sandevistan option changes a TweakDB
  list that the game reads itself; whether it takes effect at once, after loading or only after a restart is not
  verified, nor whether anything besides the look depends on that list.
- **Debug log file:** turn on Debug log in Mod Settings. With the optional native plugin [CPModCore](../cpmodcore/) installed, the mod appends one line per event to `<game folder>/red4ext/logs/CPModCore/cyberpsycho.log` (with date and time; each line is written at once, so the last lines before a crash survive; above about 1 MB the file is moved to `cyberpsycho.old.log`). Without it, the optional frameworks Red File System (RED4ext plugin, MIT, github.com/Cyberpunk2077-Mods/RedFileSystem) and Codeware write `<game folder>/r6/storages/Cyberpsycho/debug.log` (above about 1 MB moved to `debug.old.log` on the next start); without those, the lines only go to the game's `FTLog` native, which is not written to any file on 2.51 (nothing to find in `r6/logs/`). Each line also carries `[t=seconds]`, the engine time since the game started. Attach the file to bug reports.

## Test status

Version 0.3.13 (unreleased).

- **Checked in game** (0.3.13, game 2.50): the Alcohol button in the quickslot list (issue #176).
- **Not seen in game** (0.3.11): the game's tutorial frames around the moved slots and bars at the first ripperdoc visit (issue #170).

- **Tested in game** (0.3.10, first build, owner, 2.50): the capacity bar with the real capacity, the faded red Edgerunner part and the blue overload part (issue #157).
- **Not seen in game** (0.3.10): the lock's size and place, red in front while it is hovered, the new tooltip with its icon, the bar with the Edgerunner perk taken, cyberware installed into the blue part.

- **Not seen in game** (0.3.8): the quickslot bar no longer flashes placeholder slots and "[INVALID INPUT]" after loading a save (issue #125).

- **Not seen in game** (0.3.7): the "Show advanced settings" switch and the options behind it (issue #106).
- **Tested in game** (first 0.3.2 build, owner): V fires on its own; aiming and random shooting work and are not
  too precise. Asked for: slower target changes, rounds until the episode ends, free ammo off, louder sounds; done
  in 0.3.3 (**not seen in game yet**).

- **Tested in game** (0.3.1, owner): the takeover starts with the episode, picks a gun and targets, screams play.
  Found: V fired only with the trigger held or the crosshair on a target, aimed down sights, screams too few and
  quiet; fixed in 0.3.2 (**not seen in game yet**).

- **Not seen in game** (0.3.1): the aim takeover (firing through the state machine hooks, camera look-at and sway,
  forced aiming, automatic reload, weapon choice and fallbacks, melee swings) and the screams (sound events on V).
- **Not seen in game** (0.3.1, issue #102): the quickslot status row and key update are written only while V stands
  still (no sprint cut after loading a save).
- **Not seen in game** (0.3.0): Cyberpsychosis as a whole (compile-checked and unit-tested only): the larger
  over-capacity at ripperdocs, the rolls, warning signs, the red look, the locks, the NCPD star, fleeing civilians,
  the blackout, the drained debuff, the Immunosuppressant (stock, name, effect).

- **Tested in game** (0.1.0, 0.1.1): the first version, on old saves.
- **Tested in game** (0.2.6): quickslots (all item types, icons, places on the HUD and in the inventory), used-up slot look, empty Cyberware cells, empty-slot tooltips.
- **Tested in game** (0.2.7): charge fill inside the frame, "Optical Camo like Sandevistan", Plus empty-cell icon, aligned rows.
- **Tested in game** (0.2.8): own key labels, Black Lace with the inhaler, HUD cells and allowed items during Berserk, Food button.
- **Not yet tested** (0.1.2 to 0.2.14): everything else, including the 0.2.9 to 0.2.14 changes (0.2.12: lower qualities and buy-back of sold unique cyberware at ripperdocs; whether the sold list survives save and load is not verified; 0.2.13: skeleton 8, hands 5, meters above the slots; 0.2.14: boosters at ripperdocs). 0.2.0 to 0.2.7 are partly tested (see Known limits).
- Built and compile-checked against the game's 2.51 scripts and TweakDB.

Full history: [CHANGELOG.md](CHANGELOG.md).

## Credits

- Slots, the OS combination and the arms combination run on **Cyberware-EX** by psiberx (MIT,
  github.com/psiberx/cp2077-cyberware-ex). No code of it is included; this mod calls its public API and ships the
  module switch for its documented override mode.
- Prior art studied for the design only (no code or assets used): see DESIGN.md. Custom Quickslots: not consulted
  (its permissions require the author's consent); the 0.1.7 quickslots were designed from the game's own scripts.
- The raised slot maxima use Cyberware-EX's documented customization module; its default values are read from
  Cyberware-EX at run time, nothing of its code is included.
- redscript by jac3km4; TweakXL by psiberx; Mod Settings and Input Loader by jackhumbert.

## For developers

- `tests/cp_ref.py` mirrors the pure logic in `r6/scripts/Cyberpsycho/Logic.reds` (capacity math, slot lowering
  plan, slot repair plan, trigger hysteresis, quickslot cycling, per-item charges). Run the tests from the repository root:
  `python -I -m unittest discover -s mods/cyberpsycho/tests`.
- The icon archive is build output (git-ignored): `assets/build.ps1 -WolvenKit <WolvenKit.CLI.exe>` packs
  `assets/cyberpsychosis_tile.png` (the author's own picture) into `archive/pc/mod/cyberpsycho-ui.archive`. The deploy
  and package scripts build it when it is missing.
- Design, decisions and implementation notes: [DESIGN.md](DESIGN.md).

## Images

<table>
  <tr>
    <td><img src="images/cyberpsycho-cyberware-slots.jpg" alt="Capacity and slots: a holographic cyborg blueprint with lit implant slots" width="400"></td>
    <td><img src="images/cyberpsycho-quickslots.jpg" alt="Quickslots: a row of six glowing item cells hovering over a night street" width="400"></td>
  </tr>
  <tr>
    <td><img src="images/cyberpsycho-arm-switching.jpg" alt="Arms and combat: a cyborg with blade, fist and launcher arms in three ghosted poses" width="400"></td>
  </tr>
</table>

Illustrations (AI-generated), not in-game screenshots.

## License

AGPL-3.0-or-later (see the repository's `LICENSE`).
