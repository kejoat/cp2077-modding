<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# netwatch-bypass: perk side effects (decision list)

Game 2.51 + Phantom Liberty. Every perk below has a side effect that hurts you, hurts people you did not target,
fires on its own, or annoys many players. **The owner decides per perk.** The "Suggested" column is the setting we
recommend a player to pick. The defaults decided on 2026-12-12 (shipped in v0.1.0) are in DESIGN.md, "Decisions"
item 5: Ticking Time Bomb no side effect, Engineer-60 EMP off, Chain Lightning and Vulnerability Analytics spare
non-hostiles, Focus auto-start off; everything else Keep.

Options per perk (only where the data allows them):

- **Keep**: vanilla.
- **No side effect**: keep the benefit, remove only the harmful or annoying part.
- **Disable perk**: the perk does nothing (it stays bought; respec to get the point back).

Tiers: Novice 4, Adept 9, Expert 15, Master 20 attribute points; Relic perks need Relic points.
Marked **[?]** = not fully verified (needs an in-game check). Technical record names are in the last column for the
implementation; players can ignore them.

Who gets hit, in general: the game never lets your own attacks hurt **friendly** NPCs (companions), and hurts **you**
only if the attack is flagged as self-damaging. **Neutral** people (civilians, idle police) take full damage, which can
start a police response [?].

## Harmful or involuntary

| # | Tree / tier | Perk | Side effect and trigger | Separate? | Suggested | Why | Records |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | Tech / Master | **Ticking Time Bomb** | About 3 s after every Sandevistan, Berserk or Overclock activation an EMP goes off around you: 7-12 m, 90 Electric x cyberware bonus, pushes bodies and cars. It also **hurts you** (30 %, max 25 % of your health, never below 5 %) and **civilians** in range | Yes: self-damage via one attack flag; bystanders via the hit filter | **No side effect** | You choose the trigger but not the blast; hitting yourself and passers-by is the classic complaint. The damage reduction and the enemy EMP stay | `NewPerks.Tech_Master_Perk_2`, `Attacks.CyberwareExplosion` (flag `CanDamageSelf`, used only by this perk), `InitiateCyberwareExplosionEffector` |
| 2 | Tech skill 60 + Edgerunner | **Engineer level-60 EMP** (the example in the issue) | While Edgerunner's **Fury** is active, 5 EMP blasts go off around you over about 8 s (3 m, 500 Electric, electrocutes), in combat and on foot only. Fury itself starts **by chance** on kills when you are over capacity | Yes: the blast is its own status effect; Fury stays | **No side effect** | Involuntary and hits civilians next to you. This is what Nexus 16902 removes | `BaseStatusEffect.TechAbility_60_EMP_Blast` (`packages`), `Attacks.TechAbility_60_EMP_Boom` |
| 3 | Tech / Master | **Edgerunner** (health cost) | -0.5 % max health per point over capacity (up to -25 %); Fury hides the low-health warning | Yes (stat values) | Keep | You choose to go over capacity; it is the perk's trade-off | `NewPerks.Tech_Master_Perk_3` (`EdgerunnerHealthReduction`) |
| 4 | Body / Expert | **Quake** | Every quick-melee press with a blunt weapon becomes a ground slam (4 m strong, 10 m stagger, 10 s cooldown); normal quick melee is gone. Hits everyone in range, civilians included | Partly: "mid-air only" (remove the on-ground slam, keep the superhero landing) | Keep (offer "mid-air only") | Player-triggered, but it replaces a basic move | `NewPerks.Body_Right_Milestone_3`, stat `CanGroundSlamOnGround`, `MeleeGroundSlamAttackDecisions` |
| 5 | Cool / Expert | **Vanishing Act** | Optical camo turns on by itself and drains while you crouch-sprint or slide (needs 10 camo charge and 10 stamina) | No (the auto-camo is the perk) | Keep (toggle = disable perk) | Some players want camo only when they ask for it | `NewPerks.Cool_Inbetween_Left_3` (`OpticalCamoCoolPerkShort`) |
| 6 | Relic | **Vulnerability Analytics** | A destroyed weak spot explodes: 3 m around the enemy, big damage, knocks people down. Civilians next to the enemy are hit [?] | Yes: the same hit filter as #1 (flag `BreachExplosion`) | Keep | Small radius; mostly a benefit | `NewPerks.Espionage_Right_Milestone_1`, `Attacks.BreachEMPExplosion` |
| 7 | Tech / Master | **Chain Lightning** | A charged Bolt hit arcs to up to 3 people within 12 m (9 m at Engineer 55+, then also burning). Crowd civilians are skipped, but idle non-crowd NPCs can be hit [?] | Yes: hostility check in script | Keep (offer "enemies only") | Rare in practice | `NewPerks.Tech_Master_Perk_5`, `TriggerAttackOnNearbyEnemiesEffector.GetClosestEnemies` |
| 8 | Intelligence / Expert | **Overclock** | Quickhacks you can't afford cost 10 health per RAM unit; never lethal. Activating it also sets off Ticking Time Bomb (#1) | Yes (stat) | Keep | Core mechanic you activate yourself | `NewPerks.Intelligence_Central_Milestone_3`, `QuickHackableHelper.CanPayWithHealthInOverclockedState` |
| 9 | Relic | Jailbreak charged attacks, **Limiter Removal** | Gorilla Arms shockwave, Mantis Blades leap, Projectile Launcher burst; knockdown on impact. Can hit civilians nearby [?] | Hit filter possible | Keep | You trigger them on purpose (hold) | `NewPerks.Espionage_Central_Milestone_1`, `Espionage_Central_Perk_1_2` |
| 10 | Body | **Wrecking Ball** body slam, **Savage Sling** throw | Area hits that can catch civilians | Hit filter possible | Keep | Player-triggered; Savage Sling already refuses friendly targets | `Body_Right_Milestone_2`, `Body_Master_Perk_5` |

## Forced slow motion and movement take-overs (annoying, not harmful)

| # | Tree / tier | Perk | What happens | Separate? | Suggested | Why | Records |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 11 | Cool / Adept | **Focus** + **Deep Breath** | Aiming a pistol, revolver, sniper or precision rifle at high stamina (>90) forces Focus mode: full-screen effect, -40 stamina at the end. Deep Breath adds 25 % slow motion for up to 12 s | Yes: slow motion off (value 0) or Focus never auto-starts (threshold 101) | Keep (offer both) | Many like it; some find the forced mode jarring | `Cool_Left_Milestone_2` (`focusedStaminaThreshold`), `Cool_Inbetween_Left_2` (`timeDilationStrength`) |
| 12 | Cool / Expert | **High Noon** | After a Deadeye headshot kill the next reload slows time by 45 % for 3.5 s | Yes (slow motion value 0) | Keep | Opt-out for players who dislike slow-mo | `Cool_Left_Perk_3_2.timeDilationStrength` |
| 13 | Relic | **Sensory Protocol** | Being spotted while crouched triggers slow motion (2 min cooldown) | No (that is the perk) | Keep | Opt-out = disable perk | `Espionage_Left_Perk_1_2` (`CanPlayerDodgeOnDetection`) |
| 14 | Reflexes / Adept | **Dash** + **Mad Dash** | Dash replaces dodge; dashing forward at an enemy under the crosshair snaps you to it (5 m, 10 m with Mad Dash). Enemies only | No (scripted movement) | Keep | Can't be split without rewriting movement | `Reflexes_Central_Milestone_2`, `Reflexes_Central_Perk_2_1` |
| 15 | Reflexes / Adept | **Flash and Thunderclap** | Releasing a strong attack leaps you to the target; a civilian under the crosshair can be the target [?] | Script gate possible (enemies only) | Keep | Rarely hits the wrong person | `Reflexes_Inbetween_Right_2` |
| 16 | Cool / Novice | **Road Warrior** | Allows slow motion in vehicles; with Kerenzikov, aiming during a handbrake drift slows time | Yes [?] | Keep | Only with Kerenzikov | `Cool_Left_Milestone_1` |

## Checked and harmless

No harmful side effect found: Painkiller, Dorph-head, Juggernaut, Rip and Tear, Adrenaline Rush, Bloodlust, Air
Dash, Tailwind, Slippery, Feline Footwork, Ninjutsu, Sharpshooter, Ambidextrous, Driver Update, Queue Mastery,
Machine Learning, Spatial Mapping, Copy-Paste, Data Tunneling, Emergency Cloaking (needs a button press), Spillover
(skips friendly and non-hostile targets), Pyromania (rewards self-damage but does not cause it).

Finisher prompts on the interact key (Bladerunner, Savage Sling, Act of Mercy, Live Wire, Opportunist, Pounce, Going
the Distance) and gory instant kills (Spontaneous Obliteration) can feel intrusive but are optional to use. Tell us if
any of them should get a "disable" option.

## Notes for the implementation

- Perk effects are rebuilt from game data on every save load, so these switches are save-safe; a change applies after
  loading a save.
- Never change how many levels a perk has; replace the contents instead.
- The vanilla safety rules stay: the EMPs don't fire in safe zones or story scenes, and turning Sandevistan off within
  3 s cancels the Ticking Time Bomb blast.
- 2.51 has no perk at "level 60": the level-60 EMP is the Engineer **skill** reward and needs Edgerunner. Older names
  (Assassin, Unrelenting Pursuit, Hijack, Data Mine) are 1.x perks and no longer exist.
