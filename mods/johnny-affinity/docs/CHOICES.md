<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Choices that count for Johnny

**Spoilers for the whole game.** Traced in the quest graphs and scene files of game version 2.51 with Phantom Liberty.
Nothing here is game text: ids are the game's own numbers, descriptions are ours.

## The two things that are easily mixed up

**Relationship value** (the percentage in the pause menu). It is a counter of finished steps
(`bg_metaquest2_tracking` in `cyberpunk2077_metajournal.questphase`), not a sum of answers. Every step adds one, and
nothing in the game lowers it.

| Steps | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Percent | 1 | 10 | 15 | 20 | 25 | 30 | 40 | 50 | 60 | 70 | 75 | 80 | 85 |

| Step | Fact | Decided by |
| --- | --- | --- |
| Tapeworm, 4 steps | `sq032_tapeworm_stage` 3, 4, 5, 6 | story progress (Automatic Love, Transmission, Life During Wartime, Search and Destroy) |
| A Cool Metal Fire | `sq031_cool_metal_fire_done` | playing it |
| Johnny's second chance | `sq032_johnny_friend` | **dialogue** in Chippin' In |
| Blistering Love | `sq031_rogue_date_done` | playing it to the end; **dialogue** in Chippin' In can close it off |
| Holdin' On | `sq031_kerry_reunion_done` | playing it |
| A Like Supreme | `sq031_samurai_concert_done` | playing it |
| Phantom Liberty: no oath | `q302_oath_pledged` = 0 | **dialogue** in Lucretia My Reflection |
| Phantom Liberty: talk by the memorial tree | `q303_johnny_tree_talk_done` | listening to the end (walking off ends it; the answers do not matter) |
| Phantom Liberty: Songbird dead, or Reed dead | `q305_fact_songbird_dead` / `q306_reed_killed` | **dialogue**; only one of the two can happen |

So the base game ends at 70 % and Phantom Liberty at 85 %.

**Secret ending.** The rooftop scene checks one fact: `sq032_johnny_friend` above 0. If it is set, a timer of 4:45
minutes starts. If no other way is confirmed until then, Johnny makes his offer and the option is added to the list. The
percentage, Blistering Love, the concert and the epitaph are not checked.

`sq032_johnny_friend` has exactly one writer in the game (besides test scenes): the last answer of the talk in Chippin'
In. To get there, V has to answer node 595 with the second option (this sets `sq031_05_refused`), then 605 with the
second and 624 with the first. The friendlier-sounding answers in 595 skip the question altogether: the quest goes on,
Blistering Love still comes, but the secret ending is gone.

## Marked choices

*good*: raises the relationship value or is a step towards it. *bad*: gives up a raise. *needed* / *blocks*: secret
ending. "Option" is the position in the scene file; the game hides options whose condition is not met. Every row is
traced from the option to the fact, except where noted below the tables.

### Chippin' In (sq031), Johnny's grave in the oil fields

Scene `sq031_05_grave.scene`.

| Node | Option | Text id | Effect | What V does |
| --- | --- | --- | --- | --- |
| 595 | 1 of 3 | `1898364526532513796` | bad + blocks | V says it was rough but it worked out |
| 595 | 2 of 3 | `1898366872775839744` | good + needed | V says he ruined that as well |
| 595 | 3 of 3 | `1898367531214458880` | bad + blocks | V does not want a confession |
| 605 | 1 of 2 | `1898377951392321540` | bad + blocks | V says it is too late |
| 605 | 2 of 2 | `1898378367081402368` | good + needed | V asks what he wants |
| 624 | 1 of 2 | `1898402574339166208` | good + needed | V grants one last chance |
| 624 | 2 of 2 | `1898404193206292480` | bad + blocks | V has had enough of him |

### Nocturne Op55N1 (q115), the rooftop above Misty's shop

Scene `q115_02b_ripperdoc_roof.scene`.

| Node | Option | Text id | Effect | What V does |
| --- | --- | --- | --- | --- |
| 718 | 6 of 6 | `2015382991627362304` | needed | attack the tower together with Johnny |
| 1231 | 2 of 2 | `2012683066133192704` | needed | ask about the plan |
| 1256 | 2 of 2 | `2012728567754924036` | needed | start the attack |
| 739 | 1 of 6 | `1856292760141357056` | blocks | take the blockers, accept Arasaka's help |
| 739 | 2 of 6 | `1856292412584550412` | blocks | take the blockers, ask Panam's clan |
| 739 | 4 of 6 | `1856292412584550428` | blocks | give Johnny the body, go with Rogue |
| 385 | 1 of 1 | `1756191108524679168` | blocks | give up |
| 4250 | 1 of 2 | `3549164218905436160` | blocks | call Reed |

### Lucretia My Reflection (q302, Phantom Liberty), the morning in the safehouse with Myers

Scene `q302_04_squot.scene`.

| Node | Option | Text id | Effect | What V does |
| --- | --- | --- | --- | --- |
| 398 | 1 of 3 | `3042219394303631364` | bad | agree to the oath (can still be broken off) |
| 398 | 2 of 3 | `3296881265021919232` | good | take the token, refuse the oath |
| 5126 | 1 of 2 | `3344900665771401216` | bad | speak the line |
| 5126 | 2 of 2 | `3344900665788178444` | good | break off |
| 6748 | 1 of 2 | `3613068144719273996` | bad | speak the line |
| 6748 | 2 of 2 | `3613068144736051212` | good | break off |
| 10271 | 1 of 2 | `3729092649270222860` | bad | speak the line |
| 10271 | 2 of 2 | `3729092649287000072` | good | break off |
| 6754 | 1 of 2 | `3613070665244319756` | bad | speak the line |
| 6754 | 2 of 2 | `3613070672223641600` | good | break off |

### Somewhat Damaged (q305, Phantom Liberty, path with Reed), the end in the bunker

Scene `q305_10_songbird_finale.scene`.

| Node | Option | Text id | Effect | What V does |
| --- | --- | --- | --- | --- |
| 7 | 1 of 4 | `3047646843195232256` | good | kill Songbird as she asks |
| 328 | 1 of 3 | `3256241591098208256` | good | kill Songbird as she asks |
| 931 | 1 of 2 | `3256241591098208256` | good | kill Songbird as she asks |
| 604 | 1 of 3 | `3360490234864398340` | good | kill Songbird as she asks |
| 604 | 2 of 3 | `3360490495532003328` | bad | spare her |
| 604 | 3 of 3 | `3541830823634464768` | bad | spare her, V needs the FIA |
| 737 | 1 of 3 | `3592448319812231172` | good | kill Songbird as she asks |
| 737 | 2 of 3 | `3592451657907789824` | bad | spare her |
| 737 | 3 of 3 | `3592466640179781632` | bad | spare her, V needs the FIA |

### The Killing Moon (q306, Phantom Liberty, path with Songbird), the call to Reed on the monorail

Scene `q306_09_monorail.scene`.

| Node | Option | Text id | Effect | What V does |
| --- | --- | --- | --- | --- |
| 2010 | 1 of 5 | `3730243413033672716` | bad | accept the deal |
| 2010 | 2 of 5 | `3730243426941984776` | bad | hand Songbird over for nothing |

### The Killing Moon (q306, Phantom Liberty, path with Songbird), Reed at the launch pad

Scene `q306_10_finale.scene`.

| Node | Option | Text id | Effect | What V does |
| --- | --- | --- | --- | --- |
| 284 | 3 of 3 | `3277137562274459648` | bad | holster, hand Songbird over |
| 2347 | 2 of 2 | `3334353666702393344` | good | draw the weapon (then Reed has to be shot) |
| 2349 | 4 of 4 | `3334354433354055680` | good | draw the weapon (then Reed has to be shot) |
| 2387 | 2 of 4 | `3334364740302487584` | bad | holster, demand help for V |
| 2387 | 3 of 4 | `3334364740185047040` | bad | holster, hand Songbird over for nothing |
| 2387 | 4 of 4 | `3334364740168269824` | good | draw the weapon (then Reed has to be shot) |
| 2389 | 2 of 4 | `3334364740302487584` | bad | holster, demand help for V |
| 2389 | 3 of 4 | `3334364740185047040` | bad | holster, hand Songbird over for nothing |
| 2389 | 4 of 4 | `3334364740302487552` | good | draw the weapon (then Reed has to be shot) |
| 3724 | 1 of 3 | `3334364740302487584` | bad | holster, demand help for V |
| 3724 | 2 of 3 | `3507314744397045760` | bad | holster, hand Songbird over for nothing |
| 3724 | 3 of 3 | `3334364740302487552` | good | draw the weapon (then Reed has to be shot) |
| 2438 | 6 of 6 | `3334386975079743512` | good | draw the weapon (then Reed has to be shot) |
| 2448 | 3 of 3 | `3334386981773852672` | good | draw the weapon (then Reed has to be shot) |
| 2462 | 3 of 3 | `3334535571284508672` | good | draw the weapon (then Reed has to be shot) |
| 2502 | 3 of 3 | `3334416647867940864` | good | draw the weapon (then Reed has to be shot) |
| 2510 | 3 of 3 | `3334428109592150016` | good | draw the weapon (then Reed has to be shot) |
| 3663 | 2 of 6 | `3483953492715282436` | bad | holster, accept the deal |
| 3663 | 3 of 6 | `3483954687739600896` | bad | holster, hand Songbird over for nothing |
| 3663 | 6 of 6 | `3734630111351988224` | good | draw the weapon (then Reed has to be shot) |

Notes:

- Rows with *blocks* on the rooftop are marked only while `sq032_johnny_friend` is above 0. Without it the ending is out
  of reach anyway.
- Drawing the weapon on Reed: the scene then waits for V to hit him, and sets the fact after that. The last part
  (a shot that does not kill) is inferred.
- Node 10271 and 6748 are two lines of the same oath.

## Looks important, is not

- The epitaph and the initials at the grave: they change later lines only.
- Calling Rogue at the end of the talk: both answers lead to the same place.
- Sparing or killing Grayson.
- All answers in the Tapeworm talks and at the Pistis Sophia hotel, including refusing Johnny's deal. One of them
  (`sq032_v_wants_the_body`) is remembered for lines near the end of the game.
- Refusing the visit to Kerry: Johnny asks again.
- The grave scene also has a branch for a V who treated Johnny badly (`sq032_v_antagonized`). Nothing in the game sets
  that fact.

## Counts, but is not a dialogue option

- The raid on the Ebunike and the talk with Grayson have failure exits that end Chippin' In early; no dialogue option
  leads there. The graph starts Holdin' On only after the normal end, so it would be lost as well (inferred).
- Standing Rogue up in Blistering Love.
- The job for Nancy (Second Conflict) has a failure exit that ends the line before the concert. No dialogue option of
  the scenes checked leads there; what triggers it was not traced.
- Walking away from Johnny at the memorial tree in Dogtown.
- Waiting on the rooftop.

## Compared with guides

The game files decide; these are the differences found (December 2026).

| Claim | Game files |
| --- | --- |
| The secret ending needs 60 or 70 % | not checked |
| The epitaph about saving V's life is required | no effect |
| Calling Rogue and finishing Blistering Love is required | not checked |
| Taking Johnny's side in the Hellman interrogation raises the value | no; only reaching that point of the story counts |
| Killing Grayson matters | no effect on either |
| The percentage goes up to 100 % | 85 % is the most before the ending; the epilogues have texts of their own |

One guide (wotpack.ru) reaches the same result as the files on the percentage and the epitaph.

## Where to see a marker first

In story order, taken from the quest conditions:

1. **Lucretia My Reflection** (Phantom Liberty): the earliest marked choice. Dogtown, the abandoned flat where V and
   Myers hide. On the morning after the first night she hands over a token for Reed and offers an oath to the NUSA.
   Refusing is *good*, agreeing is *bad*; each line of the oath can still be broken off (*good*). Johnny comments on it
   right afterwards. Phantom Liberty starts during the Voodoo Boys quests in Pacifica (its requirements list asks for
   Playing for Time, the Evelyn quests and the visit to the butcher's shop). Relationship only.
2. **Somewhat Damaged** or **The Killing Moon** (Phantom Liberty, after the decision in Firestarter). With Reed:
   Songbird's last request in the bunker, *good* or *bad*. With Songbird: Reed at the launch pad, drawing is *good*,
   holstering and handing her over is *bad*; the deal on the monorail just before is *bad* as well. Relationship only.
3. **Chippin' In**: the earliest choice that counts for the **secret ending**, and the earliest marked one without
   Phantom Liberty. The oil fields, sitting with Johnny at the spot where his body was dumped, after Grayson. Three
   marked lists in a row; the other lists of that talk stay unmarked. Needs Tapeworm, which follows the main quests:
   Evelyn (Automatic Love), the Voodoo Boys (Transmission), Hellman (Life During Wartime) and Search and Destroy.
4. **Nocturne Op55N1**, the rooftop above Misty's shop: the confirmations of the other endings are *blocks*, but only
   if Johnny got his second chance. After 4:45 minutes without a decision he makes his own offer; those options are
   *needed*.

None of these can be repeated in free roam. With a late save, Chippin' In and Phantom Liberty can still be open; if both
are done, the rooftop is the only place left (load the save from before Nocturne Op55N1 afterwards).
