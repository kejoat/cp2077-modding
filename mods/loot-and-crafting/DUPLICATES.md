<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# loot-and-crafting: duplicate items (decision list)

Status: research for issue #12 (feature 6). Game 2.51 + Phantom Liberty. These are proposals; the owner decides each
row (**keep** / **swap to original** / **remove**). Rows marked **[uncertain]** need an in-game check first.

## Method

- **Source data:** all item records were read from CDPR's REDmod tweak sources in the game folder (about 9000
  `Items.*` records, inheritance resolved). Display names come from the English `onscreens.json`.
- **Candidates:**
  - A record derived from another item record with the same display name.
  - A group with the same display name and item type that contains a quest-, tutorial- or prologue-prefixed record
    (`q###_`, `sq###_`, `mq###_`, `sts_`, `_Q001`, `_Tutorial_`, ...).
  - For cyberware and quickhacks: every same-name, same-quality group with different stats.
- **Columns:**
  - "Differences" lists only gameplay-relevant fields: quality, tags, stat modifiers, OnEquip/OnAttach, actions and
    price arrays. Appearance is ignored.
  - "Source" names where the duplicate comes from: TweakDB references (vendor, loot table, reward set, starting
    build). Grants made by quest scripts are inside quest files and are only inferred from the record prefix.
- **Excluded:**
  - Readables, keycards and pure quest props (shards, data carriers, encrypted/decrypted pairs).
  - Weapon visual variants (`Preset_<Gun>_Pimp/Neon/Military`).
  - NPC-only records (`*_Left_Hand`, `*_Unbreakable`, `CPO_*`, enemy builds).

Mechanisms for "swap" and "remove" are in DESIGN.md section 3, F6. In short: the vanilla retrofix pattern, run only
after the quest is done, never on equipped or installed items, and skipped if the original is already owned.

## 1. Quickhacks

| # | Duplicate | Original | Display name | Source of duplicate | Differences | Proposal |
| --- | --- | --- | --- | --- | --- | --- |
| Q1 | `Items.q001_netrunner_software_shard` | `Items.PingProgram` | Ping (Common) | Prologue T-Bug netrunner tutorial (q001, inferred). **Also stocked by the Kabuki netrunner vendor** `Vendors.wat_kab_netrunner_01` once fact `q001_tbug_netrunner_tut` >= 1 | `tags = ["Quest"]` **replaces** `SoftwareShard`, `Tier0Shard`, `itemPart`. `buyPrice = []` (free at the vendor). `notQueryable`. Same quality, same OnAttach (`UntraceableHack`, `PingLvl1Program`) and the same quickhack actions | **Swap to original** after the prologue (done fact **[to find in the quest files; scripts only show `q001_ripperdoc_done`]**). If V already owns `PingProgram` or a higher Ping: **remove**. Why: the Quest tag makes it unsellable and impossible to disassemble, and it is a second "Ping" with no gameplay value. Missing `SoftwareShard` also keeps it out of vanilla's quickhack retrofix. **[uncertain]**: whether it sits installed in the deck (then skip) and whether any later quest checks for it |
| Q2 | `Items.PingLvl3Program`, `Items.WhistleProgram`, `Items.CommsCallInProgram` | `PingLvl2Program`, `WhistleLvl0Program`, `CommsCallInLvl1Program` | Ping / Bait / Request Backup | Pre-2.0 records (`deprecated = true`, `counterpart`) | Deprecated, `DeprecatedQuickhack` tag | **Keep (no action).** Vanilla `RetrofixQuickhacksEvent` already converts them |
| Q3 | `*Lvl4PlusPlusProgram` (17 hacks) | `*Lvl4Program` | e.g. Overheat | Vendors (`VeryRarely_Present`), crafting | Both Legendary. ++ has `Tier6Shard`, `Quality.IconicItem` and its own `*Lvl4PlusPlusHack` action | **Keep.** This is the intended Tier 5++ step, not a duplicate. The recipe filter (F5) treats ++ as its own family |
| Q4 | `QuickHack.FreePingHack` | `QuickHack.PingHack` | (no item) | NPC netrunner squad ping (`PingSquadNetwork`) | Zero cost | **No action.** It is an NPC action, not a player item |

## 2. Cyberware

| # | Duplicates | Original(s) | Display name | Source | Differences | Proposal |
| --- | --- | --- | --- | --- | --- | --- |
| C1 | `AdvancedPowerGrip_q001_1/2/3` | `AdvancedPowerGripCommon` | Ballistic Coprocessor | Prologue starting builds (`ProgressionBuilds.Story_5`, `Weak_10`, ...) and Vik (q001) | `+MustBeWearableToPurchase` tag only | **Keep.** Identical stats, and the item is equipped cyberware. A swap risks the equipment slot for no gain |
| C2 | `AdvancedKiroshiOptics_q001_1` / `_q001_2` / `_q001_3` | `AdvancedKiroshiOpticsBareCommon` / `AdvancedKiroshiOptics` | Basic Kiroshi Optics / Kiroshi Optics Mk.1 | Starting builds / Vik (q001) | Tag only | **Keep** (same reason) |
| C3 | `AdvancedBoringPlating_Q001`, `AdvancedChargeSystem_Q001`, `AdvancedProximityReducer_Q001` | `...Common` | Subdermal Armor, RangeGuard, ProxiShield | Prologue (q001, inferred; no TweakDB reference) | None | **Keep** |
| C4 | `Advanced{BoringPlating, KiroshiOptics(Sensor), PowerGrip, SmartLink}_Tutorial_<Quality>` (41 records) | `Advanced...<Quality>` | Subdermal Armor, Kiroshi "Sentry" Optics, Ballistic Coprocessor, Smart Link | Ripperdoc tutorial stock **[uncertain: not referenced in TweakDB]** | `+MustBeWearableToPurchase` only | **Keep** |
| C5 | `<Name><Quality>2`, `2Plus` and `2PlusPlus` for 13 skeleton cyberware (Spring Joints, Bionic Joints, Kinetic Frame, RAM Recoup, Dense Marrow, Feen-X, Scar Coalescer, Scarab, Titanium Bones, Universal Booster, Para Bellum, Rara Avis, Epimorphic Skeleton; 131 records) | `<Name><Quality>` | same names | Vanilla `sideUpgradeItem`: the stat boost of the perk **License to Chrome** (Technical Ability, level 3). While the perk is at level 3, skeleton cyberware put into a slot is replaced *in the slot* by its "2" record; the original stays in the inventory, hidden in the ripperdoc lists, and unequipping deletes the "2" copy again (`PowerUpCyberwareEffector`, `EquipmentSystem`) | **Different stats under the same name**: the "2" record is the boosted version (table below). Also `SkipActivityLog` | **Resolved (2026-12-12):** not a duplicate but the perk bonus. Optional normalization of *loose* "2" copies back to the base record, off by default; see "C5 normalization targets" |
| C6 | `CapacityBooster<Quality>_Regina`, `IconicAdvancedSubdermalCoProcessor<Quality>_Regina` | same without `_Regina` | Chrome Compressor, Axolotl | Cyberpsycho reward (`LootTables.cyberpsychos_reward`) | No `IllegalItem` tag (Axolotl adds a `_Regina` tag) | **Keep.** It is a reward copy and slightly better (legal) |
| C7 | `HauntedCyberdeck_Rare` | `HauntedCyberdeck` | Militech Canto Mk.6 | PL; recipes reference `_Rare` | `_Rare` adds the Blackwall program and Memory | **Keep [uncertain]**: likely the obtainable one, with the base being an abstract parent |
| C8 | `EP1_Stanalone_StartingBuild_Cyberdeck` | `AdvancedBiotechSigmaMKIUncommon` | Biotech Σ Mk.1 | PL standalone start only | None | **Keep** (irrelevant for a normal playthrough) |
| C9 | Pre-2.0 records in `*_general.tweak` and `cyberdeck_instances.tweak` | `Advanced*` | many | Old saves only | Old stats, `counterpart` set | **Keep (no action).** Vanilla `RetrofixCyberwaresEvent` converts them |
| C10 | `Q306_orbital_cyberware` | `MantisBlades` | Mantis Blades | PL quest prop | None | **Keep** (quest) |

## 3. Weapons: quest copies of iconics and specials

The quest copy is usually **what V actually receives**: the `Preset_*` is its parent and often has no source of its
own. "Swap" therefore only makes sense where the copy is worse.

| # | Duplicate | Original | Display name | Source | Differences | Proposal |
| --- | --- | --- | --- | --- | --- | --- |
| W1 | `Preset_Q001_Lexington` | `Preset_Lexington_Wilson` | Dying Night | Prologue loot `LootTables.q001_wilson_gun`. Also sold by gunsmith `Vendors.wat_lch_gunsmith_01` (Always_Present until acquired) | `+Quest` | **Keep.** It is iconic, so it is already protected; Quest only blocks selling, which iconics allow. Alternative: swap after the prologue to drop the Quest tag **[owner]** |
| W2 | `mq011_wilson_gun` | `Preset_Lexington_Wilson` | Dying Night | Quest mq011 (inferred) | None | **Keep** |
| W3 | `mq062_King_Gun` | `Preset_Burya_King` | Coronation | Quest mq062 (inferred; no TweakDB reference) | `tags = ["Quest"]` **replaces** all tags, including `IconicWeapon`, `Weapon`, `Revolver` | **Swap to original** if it is ever found in the inventory after mq062. **[uncertain]**: it may be a scene prop that V never holds (`mq062_King_Gun_PropItem` exists separately) |
| W4 | `mq007_skippy`, `mq007_skippy_post_quest` | `Preset_Yukimura_Skippy(_PostQuest)` | Skippy | `LootTables.mq007_skippy(_post_quest)` | Weight x0 | **Keep** (the copy is the real reward and better) |
| W5 | `mq008_golden_knuckledusters` | `Preset_Sidewinder_Divided` | Divided We Stand | `LootTables.mq008_golden_knuckledusters` | `+AutoScalingItem`, `RescalePL`, scales to player level | **Keep** (the copy is the reward; the original is the crafting base) |
| W6 | `mq001_scorpions_knife`, `mq025_buck_gun`, `q114_cassidy_revolver`, `sq021_peter_pan_baton`, `sq029_rivers_gun` | `Preset_Knife_Stinger`, `Preset_Grad_Buck`, `Preset_Overture_Cassidy`, `Preset_Baton_Tinker_Bell`, `Preset_Overture_River` | Stinger, O'Five, Amnesty, Tinker Bell, Crash | Quest rewards (`Items.SmasherReward_Q114_Revolver` for Amnesty) | None | **Keep** |
| W7 | `q115_katana`, `q115_pistol`, `q115_revolver`, `q115_rifle`, `q115_shotgun` | `Preset_Katana_Arasaka_2020`, `Preset_Lexington_Default`, `Preset_Overture_Default`, `Preset_Sidewinder_Default`, `Preset_Tactician_Default` | Katana, Lexington, Overture, Sidewinder, Tactician | Raid loadout in q115 (inferred) | `+Quest`, `+Q115_*` tag, Level x0 | **Keep** (quest-scoped; the quest takes them back **[uncertain]**) |
| W8 | `q101_takemura_chase_kenshin` | `Preset_Kenshin_Takemura` | JKE-X2 Kenshin | q101 (inferred) | Level x0 | **Keep** (quest) |
| W9 | `Preset_Nova_Q000_Nomad`, `Preset_MQ008_Nova`, `Preset_Kenshin_MQ041` | `Preset_Nova_Default`, `Base_Kenshin` | DR5 Nova, JKE-X2 Kenshin | Nomad prologue / mq008 / mq041 (inferred) | Nomad: Common, `+Quest`, Level x0. MQ008: `QuestPreventDualWield`. MQ041: none | **Keep.** The Nomad prologue Nova could be swapped to a normal Nova after the prologue **[owner, low value]** |
| W10 | 78 `DeprecatedIconic` records, `Preset_<Iconic>_Epic` / `_Legendary` (e.g. Archangel, Black Unicorn, Amnesty), with recipes `Recipe_Preset_*_Legendary` | The single 2.x iconic record | many iconics | Pre-2.0 tier copies; old saves and old recipes | Tag `DeprecatedIconic`, otherwise the same | **Keep the items** (iconic, protected). The F5 recipe filter hides their recipes, and vanilla already hides them on migrated saves (fact `DeprecatedRecipesHidden`) |
| W11 | `Preset_Psycho_*` (e.g. `Preset_Psycho_mq030*`, `Preset_Psycho_sts_wat_nid_01*`) | `Preset_Machete_Default`, `Preset_Copperhead_*` | Machete, D5 Copperhead | Cyberpsycho loot (`cyberpsycho_weapon_loot.tweak`) | `CyberpsychoWeapon` (never broken), iconic quality randomisation, no Plus randomiser | **Keep** (intended unique drops) |

## 4. Clothing

| # | Duplicates | Original | Display name | Source | Differences | Proposal |
| --- | --- | --- | --- | --- | --- | --- |
| K1 | `Q301_{Corpo,Nomad,Street}_{MA,WA}_{Boots,Face,InnerTorso,OuterTorso,Pants}` (30 records) | e.g. `Boots_02_basic_02`, `Vest_13_basic_01`, `Jacket_12_rich_01` | various | PL standalone starting builds only (`ProgressionBuilds.EP1_Standalone_*`) | Fixed `Quality.Uncommon` instead of Random | **Keep** (only seen with a PL standalone start) |
| K2 | `Q005_Johnny_{Glasses,Pants,Shirt,Shoes}_Epic/_Legendary`, `SQ031_Samurai_Jacket_Epic/_Legendary` | `Q005_Johnny_*`, `SQ031_Samurai_Jacket` | Johnny's set, Replica of Johnny's Samurai jacket | Pre-2.0 tier copies (`deprecated_iconics.tweak`), recipes `Recipe_SQ031_Samurai_Jacket_Legendary` | None | **Keep the items.** The F5 filter hides the duplicate recipes |
| K3 | `GOG_DLC_Jacket`, `GOG_DLC_TShirt`, `GOG_Galaxy_TShirt` | `*_Crafted`, `*_Epic`, `*_Legendary` | Wolf School Jacket / T-shirt, Galaxy T-shirt | GOG rewards in the stash; craftable tiers | None | **Keep** |
| K4 | `Twitch_Drop_{Boots,Pants,Specs,Vest}` | `Infiltrator_Set_*` (clothing vendors) | NUS infiltrator set | Twitch drop (PL) | None | **Keep** |
| K5 | `SQ030_MaxTac_Pants`, `SQ004_RaffenShiv_Mask`, `q115_thrusters*` | `VHard_50_*` (NPC build items) | Heavy-duty MaxTac cargo pants, Wraiths gas mask, Retrothrusters | Quest rewards / q115 | Quest copies have Random or empty quality; thrusters add `HasAirThrusters`, `Quest`, `UnequipBlocked` | **Keep** (the originals are NPC loadouts, not player items) |

## 5. Consumables and misc

| # | Duplicate | Original | Display name | Source | Differences | Proposal |
| --- | --- | --- | --- | --- | --- | --- |
| M1 | `TTReanimatorTutorial` | `FirstAidWhiffV0` | MaxDoc Mk.1 | Tutorial (inferred) | `ForceRevealConsumable`, no `OnlyBaseQuality` | **Keep** (vanilla merges healing items into charges) |
| M2 | `mws_cc_01_fake_money` | `Items.money` | Eurodollars | Side activity prop | Not `Currency` | **Keep** (quest prop) |

## Summary of proposed actions

- **Swap to original:** Q1 (quest Ping, or remove it if Ping is already owned), and W3 (Coronation copy, only if
  it is ever found in the inventory).
- **Owner choice, low value:** W1 (drop Dying Night's Quest tag after the prologue) and W9 (the Nomad prologue
  Nova).
- **Keep everything else.** Duplicate *recipes* (W10, K2, same-tier `Proficiency_Craftable_*`) are handled by F5.

## Open points

- Quest grants live in quest files, which were not traced. The "inferred" sources and the q001 done-fact name need
  a check (quest graph extraction as done for lifepath-rewards).
- C7 obtainable record and the W3/W7 in-inventory behaviour need in-game confirmation. The C5 trigger is resolved
  (License to Chrome level 3, see below).

## C5 normalization targets

Added 2026-12-12 (scope addition 7). Source: the REDmod tweak sources of game 2.51 (inheritance resolved) and the
decompiled 2.51 scripts. Values are the numbers the item tooltip shows (`UIData` of the item's `OnEquip`), plus the flat
Armor the record adds. "Plus" records have the same values as their base tier and "2Plus" the same as "2" (exception:
Rara Avis, see its row); Legendary++ follows the Legendary pattern. Tiers: C Common, U Uncommon, R Rare, E Epic,
L Legendary.

**What the "2" records are.** `PowerUpCyberwareEffector` (on each skeleton slot) and
`PlayerDevelopmentData.HandleAddingPerkLevel` swap an installed skeleton cyberware for its `sideUpgradeItem` when the
perk License to Chrome (`Tech_Central_Milestone_3`, "Unlocks a new cyberware slot for the Skeleton. All Skeleton
cyberware have boosted stats.") reaches level 3. The original stays in the inventory and is hidden in the ripperdoc
(`IsSideUpgradeEquipped`). When the slot is emptied, the effector deletes the "2" copy; respeccing the perk puts the
originals back. The ripperdoc's upgrade preview also shows the "2" record when the perk is active, but the upgrade
itself gives the next base record. So a "2" record is the perk bonus, not a second item.

| Item (record stem) | Value shown | Base C / U / R / E / L | "2" C / U / R / E / L | Notes |
| --- | --- | --- | --- | --- |
| Spring Joints (`AdvancedAgileJoints`) | Mitigation Strength % (cap 90 %) | 8 / 10 / 12 / 14 / 16 | 11 / 13 / 15 / 17 / 19 | |
| Bionic Joints (`AdvancedBionicJoints`) | flat Armor (plus the quality-scaled Armor all tiers share) | 25 at every tier | 60 at every tier | "2" adds +35 Armor |
| Kinetic Frame (`AdvancedBoneMarrowCells`) | Mitigation Chance % while Stamina > 85 % | 8 / 10 / 12 / 14 / 16 | 10 / 12 / **12** / 16 / 18 | Rare "2" has no boost; Legendary "2" also +40 Armor (vanilla data slips) |
| RAM Recoup (`AdvancedCompilingSkeleton`) | % of damage restored as RAM / Max RAM | 2.0 / 2.2 / 2.4 / 2.6 / 2.8 (+1 / 1 / 2 / 2 / 2 RAM) | 2.2 / 2.4 / 2.6 / 2.8 / 3.0 (same RAM) | |
| Dense Marrow (`AdvancedDenseMarrow`) | melee damage bonus % | 12 / 15 / 18 / 21 / 24 | 15 / 18 / 21 / 24 / 27 | Legendary "2" carries its effect inline (same values) |
| Epimorphic Skeleton (`AdvancedEndoskeleton`, Epic and Legendary only) | main value | - / - / - / 10 / 13 | - / - / - / 12 / 15 | Legendary side record is spelled `AdvancedEndoSkeletonLegendary2` |
| Feen-X (`AdvancedNeuroMatrix`) | RAM regen % while RAM is low | 3 / 4 / 5 / 6 / 7 | 3 / 4 / 5 / 6 / 7 | **No difference at any tier** (the perk boost is missing) |
| Scar Coalescer (`AdvancedNoPainNoGain`) | Armor % below 50 % Health | 10 / 12.5 / 15 / 17.5 / 20 | 12 / 14.5 / 17 / 19.5 / 22 | Legendary base is `AdvancedNoPainNoGain_Legendary` |
| Universal Booster (`AdvancedPainDistributor`) | Armor % / duration after a health item (Rare+) | - / - / 5 / 7 / 9 % | +15 Armor / **same** / 6 / 8 / 10 % | Common and Uncommon have no effect values; Uncommon "2" has no boost; Plus tiers only from Rare |
| Scarab (`AdvancedRapidMuscleNurish`) | Armor while crouched | 30 / 50 / 70 / 90 / 110 | 50 / 70 / 90 / 110 / 130 | |
| Para Bellum (`AdvancedT1000`) | Armor % | 10 / 10 / 8 / 10 / 12 | 12 / 12 / 9 / 11 / 13 | Plus tiers only from Rare |
| Titanium Bones (`AdvancedTitaniumInfusedBones`) | main value (carry capacity, label not checked) | 30 / 38 / 46 / 54 / 62 | 34 / 42 / 50 / 58 / 66 | |
| Rara Avis (`IconicAdvancedT1000`) | Armor % | 10 / 17 / 26 / 31 / 35 | 12 / **12** / 28 / 33 / 37 | Uncommon "2": tooltip says 12, the stat is +19 % (text slip). Plus: 28 / 32 / 37 (R / E / L), 2Plus: 30 / 34 / 39; ++: 40 vs 42 |

**Proposed target: the base record, for all 13 items** (owner to confirm; the data lives in one place,
`LACC5Table()` in `r6/scripts/LootAndCrafting/Cyberware.reds`).

- The "2" record is only correct while it sits in a slot with the perk at level 3; vanilla creates and deletes it
  there. A loose "2" copy (left over after an interrupted swap, a respec or another mod) is a stray: converting it back
  to the base record loses nothing, because vanilla boosts it again when it is installed.
- The other direction ("2" as the target) is unsafe: an installed "2" record without its original is deleted by
  vanilla when it is unequipped (`PowerUpCyberwareEffector.Uninitialize`), and it would grant the perk bonus without
  the perk. The mechanism therefore offers only "Base" or "Keep" per item.
- Installed cyberware is never touched, and the ripperdoc side-upgrade path is left as it is: hiding it would remove
  the perk's effect. This differs from the original scope item 7 ("hide or redirect the side-upgrade path") because of
  the finding above.
- Vanilla data slips found on the way, **fixed since 0.2.0** (each a Mod Settings switch, default on, runtime TweakXL
  writes in `Boosts.reds`; the table above shows the vanilla values): Feen-X (all tiers; RAM threshold +1 step),
  Kinetic Frame Rare (12 to 14 %) and Universal Booster Uncommon (+15 Armor) get the perk boost; Kinetic Frame
  Legendary "2" loses its extra +40 Armor; Rara Avis Uncommon "2" shows 19 % like its stat. The proposed target for the
  stray-copy cleanup (the base record for all 13 items) is implemented as switch "Clean up stray boosted copies",
  default on.
