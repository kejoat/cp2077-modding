<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Patch 2.51 Backport: design

Issue #135. Goal: the 2.51 fixes that can be written as own code, on game 2.50. No game data in the mod (hard rule):
quest, scene, UI, world and audio changes are a separate, local-only task (#136).

## Decisions

- **Detection, not configuration.** One check (`PB251Game.Has251Fixes()`: record `BaseStatusEffect.BoarCarver_Hemorrhage`
  exists) decides at session start. If true, no settings object, no TweakDB changes, and every hook finds no settings and
  passes through. The TweakXL `PB251Tweak` also calls `Apply`, which returns at once on 2.51.
- **Own record names.** All new records are `PB251.*`, `Items.PB251_*` or `BaseStatusEffect.PB251_*` (condition checks
  of status effects compare the short record name, so those must live in `BaseStatusEffect`). On 2.51 the file would
  therefore add records next to the game's, and replace none.
- **Switches restore.** Each TweakDB switch copies flats from a read-only snapshot record (`PB251.Vanilla_*`, cloned by
  TweakXL at load) when turned off. Values are copied as `Variant`s, so no array element type has to be known.
- **Boar Carver from existing parts.** The leg wounds and the bleeding are clones of the 2.50 Kurtz knife wounds and the
  Saburo hemorrhage; the heal-over-time and the stat groups are new but small. So the behaviour is close to, not
  identical with, the patch. The iconic ability has no description text (new text keys are game data).
- **Defaults:** bug fixes on, the two nerfs off.

## Left out (and why)

See README "Not included". Technical reasons: `gamedataStatType` is a native enum (`TripleTequilaStacks` shifts all later
values), `NewPerkLevel_Record.onBuyDataPackage` is a new native field, `OnRegister` changed signature, weapon-equip stat
fix and `CanPerformNextShotInSequence` need long method replacements.

## In-game test list (owner)

Not tested in game yet (agent run: startup to main menu, 0 script errors, TweakXL records load without errors).
Turn on "Debug log" (Advanced) for log lines. Needs game 2.50, a save, Phantom Liberty for the Kurtz parts.

1. **Start-up:** Mod Settings shows "Patch 2.51 Backport" with Fixes, Balance changes, Advanced. Defaults as in the README.
2. **Stat flags:** with a cyberware item or mod that gives headshot damage / ricochet / stealth hit damage, the value
   shows in the character stats (compare with the switch off and a restart of the session).
3. **Camera:** take control of a security camera (quickhack "Take control"), shoot or hack-destroy it: control returns
   to V at once, no stuck camera view.
4. **Boar Carver:** console/`Game.AddToInventory("Items.Preset_Knife_Boar_Carver")` (or the quest `mq000`): the knife
   shows as iconic (orange), has a mod slot with the ability. Melee hits on a leg wound it (limp), a hit on a wounded
   target causes bleeding, a bleeding target heals V (about 10 HP/s for 5 s). Throwing it wounds a leg.
5. **Sihil:** against a leg-wounded enemy about +33% melee damage; against a hacked enemy no bonus any more.
6. **Prison NPCs (Clampdown, mq062):** riot inmates in the finale and the yard exoskeleton boss: faction behaviour as in
   2.51 (inmates no longer count as plain civilians). Hard to verify; mainly check no errors.
7. **Valentinos Frenzy cooldown (switch on):** end a frenzy and try to start it again at once: blocked for about 0.6 s.
8. **Dual wield cap (switch on):** two semi-auto pistols fire at most about 3 shots per second each.
9. **Switches off:** turn each switch off and re-load the save: vanilla 2.50 behaviour again (Boar Carver not iconic, etc.).
10. **On 2.51 (optional):** the log has "game already has the 2.51 fixes, mod does nothing" and nothing changes.

Known unverified points: whether TweakXL's `SetFlat` on `Stat.flags` and on the preset arrays is picked up by the
native item and stat systems after load (the values are set before any save loads, so it should be); whether the Boar
Carver ability's `KurtKnifeThrowPrereq` base works for a non-Kurtz knife.
