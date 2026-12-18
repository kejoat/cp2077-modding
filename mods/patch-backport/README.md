<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Patch 2.51 Backport

Brings the Cyberpunk 2077 patch 2.51 fixes that can be rebuilt as plain mod code to game **2.50**. It contains no game
data: only small script hooks and TweakXL records written for this mod. Everything is configured in the game through
**Mod Settings**, one switch per fix group.

> [!IMPORTANT]
> **For game version 2.50 only.** On 2.51 and later the game already has these fixes. The mod detects that at start
> (a record that only exists since 2.51), logs one line and does nothing. You can leave it installed, but you don't need it.
>
> **Requires:** Cyberpunk 2077 2.50, RED4ext 1.32.0+, redscript 0.5.32 (not 1.0.x yet: Codeware and Mod Settings fail
> there), TweakXL 1.12.2+. **Optional:** Mod Settings 0.2.39+ with ArchiveXL 1.29.0+ (settings page; without it the
> defaults below apply). Codeware and Cyber Engine Tweaks are not needed.
>
> **Tested on:** game 2.50, startup test only (scripts and TweakXL records load without errors). The effects in the game
> are not tested yet, see the test list in [DESIGN.md](DESIGN.md).

## Fixes

| Switch (Mod Settings) | Default | What it does |
| --- | --- | --- |
| Cyberware stat bonuses | on | Ricochet damage, headshot damage multiplier, stealth hit damage multiplier and stealth hit damage bonus count on the player when cyberware carries them (2.51 gives these four stats the "equip on player" flag). |
| Camera control on destruction | on | Destroying a security camera while you control it gives control back to you. |
| Boar Carver iconic and Sihil | on | The Boar Carver (Witcher 3 crossover knife) becomes an iconic knife: its hits wound the target's leg, wounded targets bleed, and a bleeding target heals you for a few seconds. Sihil gets +33% damage against enemies crippled by it (replaces the old +25% against hacked enemies). |
| Clampdown prison NPCs | on | The four riot inmates of the prison finale and the yard exoskeleton boss get the factions the patch gave them. |
| Dual wield fire rate cap | **off** | Semi-auto weapons fire at most once per 0.30 s (a nerf from the patch). |
| Valentinos Frenzy cooldown | **off** | 0.6 s pause before Valentinos Frenzy can start again (a nerf from the patch). |
| Show advanced settings, Debug log | off | Debug log for bug reports. |

Boar Carver notes: the iconic upgrade is a change of the item's definition, so Boar Carvers you already own change with
it (they stay in your inventory). Turning the switch off restores the 2.50 definition. The text of the new iconic
ability has no description line (the patch's text is game data and is not included).

## Not included, and why

- **Quest, scene, journal, UI, world and audio fixes** (Where Eagles Dare, Freedom/Caliburn, tarot map pin, Glamdoc, the
  menus and many more): they are game resources. They cannot be rebuilt as script or TweakXL code, and this mod ships no
  game data.
- **Triple Tequila rework:** the patch adds a new stat to a native enum. A 2.50 mod cannot add enum values.
- **Double Trouble first-equip animation, Akimbo spread and recoil numbers, Glamdoc hint, inventory left-slot event:**
  need long method replacements or a new native field; too brittle next to other mods. Not attempted.
- **Equip-time stat application for weapons** (the other half of the cyberware stat fix): needs a replacement of a long
  game method.
- **New texts** (the patch's changed descriptions and names): game text data.
- **Mods menu, HDR, GOG and other platform changes:** native 2.51 features.

## Install

1. Install RED4ext, redscript, TweakXL and (optional) Mod Settings with ArchiveXL.
2. Copy the mod's `r6` folder into the game folder:
   - `<game folder>/r6/scripts/PatchBackport/` (scripts)
   - `<game folder>/r6/tweaks/PatchBackport/records.yaml` (TweakXL records)
3. Start the game. Settings: Mod Settings > Patch 2.51 Backport.

## Uninstall

Delete `r6/scripts/PatchBackport` and `r6/tweaks/PatchBackport`. The mod keeps no save data. A Boar Carver changes back
to its 2.50 definition (the knife stays in your inventory).

## Compatibility

Other mods that change the same records (the Boar Carver preset, Sihil ability, the four stats, the Valentinos Frenzy
status effect) or wrap the same methods (`SurveillanceCamera.OnDeath`, `ValentinosFrenzyEvents.OnExit`,
`DefaultTransition.CanStartValentinosFrenzy`, `ShootTransition.Get*WeaponCycleTime`) can interact. The hooks are
wraps that call the original method.

## License

AGPL-3.0-or-later.
