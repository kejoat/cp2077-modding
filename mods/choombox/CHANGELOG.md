<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 0.3.35 (unreleased)

### Summary

- Fixed a likely cause of a game freeze with **RadioXL** installed, for example while a news flash plays: Choombox no
  longer changes the stations' song lists when RadioXL is there.
- With RadioXL, Choombox does not add its own jingles ("Jingle every N songs", "Show jingles in the list") and "Hide
  OFF tracks" does nothing. The stations' normal jingles still play.
- RadioXL 1.2.0 fixes the freeze on its side: please update it. Using both mods together is still not recommended.

### Details

Issue #185 (player report: freeze at startup while a news flash plays, RadioXL installed; no logs or versions). Found by
reading both mods' sources; **not reproduced in the game**.

- **Cause (inferred):** Choombox appends the jingles to the stations' `tracks` at the first game session (default
  settings). RadioXL has built its catalog by then (main menu session). When the radio reports something that is not in
  that catalog (in a vehicle the "no track" name during news; anywhere a jingle), RadioXL re-reads the station's list, finds it longer and
  announces it with an event; its own handler then sends the same event again from inside itself. Codeware up to 1.22.5
  holds a lock on a running handler, so the game thread waits for itself. RadioXL 0.11.0 to 1.1.0 have this; 1.2.0
  fixed it ("The game could freeze while loading a save, or when a quest added songs to a station").
- **Fix:** `CBXTrackListsLocked` (Compat.reds, true with module `RadioXL`) turns off `JinglesActive`, `ShowJingles` and
  the hiding of OFF tracks, so no station's `tracks` ever changes.
- **For every setup:** a track list Choombox has nothing to change in is no longer written (`CBXStationBackup.touched`).
  Before, the copy taken at load was written back to every station at each session start, over a list another mod had
  set since (RadioXL's shard station).
- All loops in the scripts were checked: each one is bounded, also with extra stations.
- The log line about RadioXL says what is off and to update RadioXL.

Session line `loaded v0.3.35`; bridge `init.lua` 0.3.35 (no other change).

## 0.3.34 (unreleased)

### Summary

- New option **Show waiting news and DJ talk** (on by default): a short message tells you when news or DJ talk is
  waiting on the station you hear, and that NEXT plays it. Needs the optional CPModCore.
- It comes once per block, not while you change stations quickly, and not during scenes (with Respect scenes on).
- With Live radio in Cross-station shuffle the menu no longer says that NEXT plays waiting news: NEXT changes the
  station there, and the news plays after the song.

### Details

Issue #181. Not seen in the game yet. Setting `talkMessage` (Between songs, visible, default on). Rules pure in
`CBXTalkLogic` (`Look`, `Event`, `EventText`, `MessageDue`, `Message`), mirrored in `choombox_ref.py`; carried out by
`PollTalk` / `LookAtTalk` in the director. CPModCore is unchanged; without it nothing runs.

- **Message:** for the station heard, when a block waits, would be heard (`Audible`) and the station is in a song. Once
  per block; at the earliest 3 s after tuning in and 3 s after another Choombox message. Held back by a scene or quest
  lock (Respect scenes) and by the open menu, then shown if the block still waits.
- **Debug log:** `talk: block on <station> ...` when a block is queued and when it leaves the queue: released by
  Choombox, plays, or not known how; also a block on air that was never seen waiting. With the debug log on, all dial
  stations are watched. A block the quest replaces with another one cannot be told apart from one that goes on waiting.
- **Cost:** one look per second; without the debug log only at the station heard and at stations with an announced block.
- **Status line:** with Live radio's station hops it says "due after this song" instead of "NEXT plays it".

Session line `loaded v0.3.34`; bridge `init.lua` 0.3.34 (no other change).

## 0.3.33 (unreleased)

### Summary

- New option **Live radio** (off by default): stations go on without you, and tuning in joins them in the middle of a
  song. Needs the optional CPModCore 0.3.2; without it a station you have not heard for a while starts a new song.
- With Live radio on, Cross-station shuffle picks a station by its weight, not a song: NEXT and the end of each song
  take you to another station, wherever it is in its programme. Song weights and VIP do not apply there.
- If the station picked is playing a song you set to OFF, another station is picked.
- Clicking a song in the menu still plays it from its start, and the track bar works as before.
- Fixed: the Radioport could be silent around V's apartment building although a station was playing. The building's
  background music muted it; radio and music now play side by side there.

### Details

Issue #156 (user request: stations that go on without the listener). Setting `liveRadio` (General, visible, default
off; off = the 0.3.32 behaviour). Rules in the new `Live.reds` (`CBXLiveLogic`, pure, mirrored in `choombox_ref.py`),
carried out by the director (section "live radio").

What the game does (2.51 and 2.50 exe, disassembly, plus owner logs; DESIGN.md, implementation notes v0.3.33): an
unheard game station's song clock runs on, but the station changes songs only while it is heard. If its song has run
out, it draws the next one at the moment it is tuned in and starts it at 0:00. So TUNE by hand did not always land
mid-song either.

- **Station clocks** (`CBXClocks`, CPModCore 0.3.2, module `CPRadioLive`): while Live radio is on, unheard stations
  draw their next song when the old one ends, and their first songs do not all start at 0:00. A seek (track bar,
  restart) moves the station's clock too, and after the menu's pause the clock catches up with the sound. So world
  radios, a return to the station and getting into a car find the same place, and a moved song ends like any other: the
  station goes on by itself, with its news and jingles.
- **Without it** (no CPModCore, an older one, another game build), as fallbacks: a song that tuning in has just started
  (position under 3 s) is moved to a random place except its last 30 s (CPRadio seek, any CPModCore; songs under 45 s
  stay), the place is remembered per station, and Choombox asks for the next song when a moved sound ends.
- **Live hop** (Cross-station shuffle; NEXT, a song's end, radio on where Choombox draws): `LiveHop` draws a station by
  station weight without the current one, without stations that have no playable song, and without those known to play
  an OFF song, and only tunes to it. RadioExt stations take part with the bridge (existing request `<dial>|`, protocol
  stays 3); their own song order stays, only OFF songs are taken out of the queue.
- **OFF song on the station drawn:** another draw without the stations already tried, at most 3 more. After that, or
  with no other station left, the radio stays and the song is replaced by one of that station.
- **Hop points:** a hop comes after a song was heard on the station. Tuned in during news, DJ talk or a jingle: that is
  heard, then the station's next song, then the hop. No hop starts while one is under way. NEXT's toast names the song
  once it is known. Scenes and quest locks stay as they are with "Respect scenes".
- In Vanilla, Station shuffle and Order the switch changes only the tuning in.

Session lines `loaded v0.3.33`, `live radio: CPRadioLive ...`; bridge `init.lua` 0.3.33.
Seen in game on 2.50 (owner, 2026-12-20): stations are joined mid-song after a load and later, songs change on stations
nobody hears (CPModCore counted 23 in one session), a radio in the world and the player's radio on the same station are in
sync. Not seen yet: Cross-station hops, a moved song's end, RadioExt stations in the hop.

Issue #153 point 1 (game stations silent on the Radioport at times, everything looks normal in the log). Most likely
cause, from the game's sound data (same on 2.51 and 2.50; DESIGN.md, "silent Radioport"): the megabuilding's ambient
music (`mus_e3_amb_music_play`) writes its loudness to the global sound parameter `rms_loudness_pocket_radio_mb`, and
the Radioport's sound (`radio_pocket`, no other radio) fades to nothing between -48 and -30 dB of it. RadioExt stations
have their own sound engine and are not muted, which made it look like a fault of the switch from RadioExt to a game
station. Fix: a wrap of `PocketRadio.TurnOn` sets that parameter to -48 on the Radioport's own emitter
(`AudioParameter`, the call the game uses there for `veh_radio_tier`) before every station start, so all ways to a
station are covered. World and car radios are not touched. Combat, police and quest music still mute the player's radio,
as the game wants. Choombox off: no change. Debug lines `Radioport: station ...`, and `in combat` in the `audio:` line.
Played with on 2.50 (2026-12-20, in and out of the no-radio zone several times); that the cause is the only one is not
proven.

Issue #153, second report (a jingle and a new song instead of the one that was on, with Live radio): fixed in CPModCore
0.3.2, see its changelog.

## 0.3.32 (unreleased)

### Summary

- Changing the radio volume while a RadioExt custom station plays now changes the song you hear at once, not only
  from the next song (needs Cyber Engine Tweaks and "Control RadioExt stations" on, as before).
- The game's own stations already followed the volume at once; that is unchanged.
- The radio stays live while the Choombox menu is open: when a song ends, the next one starts on time instead of the
  same song playing again, and the station is no longer behind after you close the menu.
- New option **Pause the game in the menu** (on by default, as before): turn it off to keep the game and the radio
  running while the menu is open.

### Details

Issue #150 (user report: "Volume control might take a song advancement to accept the change"). Cause: RadioExt 2.93
reads the game's `CarRadioVolume` / `RadioportVolume` only when it starts a song (`audio.playFile` ->
`getAdjustedVolume`) and re-applies it to the playing channel only from a CET `Observe` on
`RadioVolumeSettingsController.ChangeValue`, the controller of the game's radio popup. Choombox replaces that popup and
sets the value with `ConfigVarInt.SetValue` (exactly what `ChangeValue` does), so the observer never ran and a RadioExt
song kept its volume until the next one. Same for any other way of changing the setting during a song. The game's
stations: the value feeds global Wwise parameters (`volume_music_car_radio` / `volume_music_radioport`, beside
`volume_music` etc.), live like the vanilla popup [inferred from the exe, not seen in game]. Fix: the CET bridge
watches the setting RadioExt uses (car radio while mounted, else Radioport) on every poll (0.2 s) while a RadioExt
station plays on the car radio / Radioport and, when it changed, calls RadioExt's own
`radioManager:updateVRadioVolume()` (what its popup observer calls). Rule `volumeStep` (first value only remembered,
nothing heard = forget; mirrored as `volume_step`). Reads are wrapped in `pcall`, so a failure never stops the bridge.
New Lua -> redscript call `LuaVolume` (debug line `RadioExt bridge: volume <setting> = <value>, applied to the RadioExt
song that plays`), so the bridge protocol is now 3 (an old `init.lua` with these scripts idles, and the other way
round). Debug line `volume: RadioExt station without the CET bridge, RadioExt applies it from its next song` when no
bridge runs. Session line `loaded v0.3.32`, bridge `init.lua` 0.3.32. Tested in game on 2.50 (owner, 2026-12-19): a change of the radio volume reaches the RadioExt
song that plays at once (works). The volume bar on a game station also works at once.

Issue #151 (user report: "Does not allow song progression (live radio) during menu selection"). Cause: the menu pauses
the game with time dilation 0 (`ChoomboxMenu`, decision 4). A game station keeps its own song clock (station +0x14C)
and moves on only when that clock passes the song's length; the clock is advanced by a delta the sound system gets
separately from its other subsystems (exe 2.51 disassembly: the station update `0x1409E6800` adds `*(ctx+0x10)`,
the rest of the sound update uses `ctx+8`; in the no-world path both are the same frame delta), which stands still in
the pause [inferred from the disassembly plus an older owner log where a station kept a song for 3 real minutes with
34 s unpaused]. The song's Wwise sound plays on in real time, so when it ends during the menu the station plays the
song again from its frozen clock (the #68 "jump back"), and after closing it is behind by the time the menu was open.
Choombox's own director was not the cause (its tick ignores the dilation). Fix, the pause stays: the director knows
when a game song's sound ends (start seen + length from the sound data, or tuned in mid-song: CPModCore position),
counts the seconds its station's clock stood still under the menu's pause (`CountPause`), and when the sound is over
(0.25 s early) with the clock at least 1 s behind it asks for the next song as NEXT does (by the mode; reason `auto`,
no toast; scene locks respected): during the pause and once more after it for the song that played across the close
(`CheckLiveEnd`, `CBXRadioLogic.LiveCatchUpDue` / `LiveTickDelay` / `SoundEnd`, mirrored as `live_catch_up_due`,
`live_tick_delay`, `sound_end`). The tick wakes up in time for it. `Skip` became `SkipAs(source, reason)`. Debug line
`live: <song> ends now, the station's clock is N s behind (paused by the menu...): next song`. Limits: a song tuned
into without CPModCore has no known end (the old behaviour for that one song); a jingle or news block that ends
during the pause still waits for the close (the station refuses song requests then); in Vanilla mode the next song is
Choombox's draw, so no jingle or news slots in between at that point. RadioExt stations: RadioExt advances on CET's
frame time and pauses only for `UI_System.IsInMenu`, which the Choombox popup does not set, so they stay live
[inferred, not seen in game]. Tested in game on 2.50 (owner, 2026-12-19): a game station's song ended while the Choombox
menu was open, and the next song started on time (seen). The log had no `live:` line in that run, so the catch-up code
itself did not fire; the station moved on by itself. Not reported as tested: RadioExt stations while the menu is open.

Owner test of 0.3.32 on game 2.50 (2026-12-19): game stations silent, RadioExt stations audible. The log shows every
request taken (`ours`, `verify: playing`), and CPModCore saw each song's Wwise instance start with the game's
callback wrapped and accepted every seek, so the songs played but were not heard. No 0.3.32 change writes to the
game's audio: the bridge's volume code reaches only RadioExt's FMOD channel (`RadioExt.SetVolume`, only while a RadioExt
station is heard), the #151 catch-up never fired in that run (no `live:` line), and the volume bar writes the same
`ConfigVarInt` as before. RadioExt touches no Radioport audio switch (only world radios' `radio_station`). Common to
the whole test: the radio was switched on and every station change was made inside the paused menu (time dilation
0; the exe has a Wwise `RTPC_Time_Dilation_Global`), on a 2.50 install. Cause not confirmed offline. Added: setting
`menuPause` "Pause the game in the menu" (General, default on = 0.3.31; off = no time dilation, and the #151
catch-up stays idle since the clocks run: `MenuPaused` needs the setting); debug line `audio: master, music, car
radio, Radioport volume (in use: ...), Radioport active, time dilation N (menu pause on)` after `radio on`, every
station change (game and other mod), `menu opened` and `menu closed` (`CBXRadioControl.AudioState`, reads only). A later run with the same build and the log lines on had no silent game
stations. The cause is unknown; the order RadioExt station -> game station was not repeated.

## 0.3.31 (unreleased)

### Summary

- Moving a song with Ctrl + drag now shows a copy of the whole row under the pointer, and the station's other songs
  move up or down to make room, so the list always shows the order you get when you let go.
- Letting go puts the song into the gap; letting go outside the station's songs cancels and everything snaps back.

### Details

Issue #131; replaces 0.3.27's drop line (kept self-contained in one commit so a `git revert` brings the line back).
`CBXOrderLogic.ViewIndex(pos, from, to)` maps each visible row to the entry it shows while the entry `from` is dragged
to `to` (the others shift by one); `TargetEntry` = the row under the pointer when it is one of the station's rows
(else -1: unchanged order, the release cancels); `GhostTop` keeps the grabbed point under the pointer within the list.
Mirrored as `view_index`, `target_entry`, `ghost_top`. Menu: `DrawRows` draws `ViewEntry(offset + slot)`; the dragged
song shows faded in the gap; a non-interactive copy of the row (`MakeGhost`: band, brighter hover look, full title,
state box) follows the pointer. The drop index is the gap's index (`to = over`). During the drag hover does not move
the selection and `RedrawEntry` redraws all rows. Auto-scroll as before (`Scroll` then `UpdateMove`). Session line
`loaded v0.3.31`; bridge `init.lua` version 0.3.31 (it still said 0.3.27; no code change). Not seen in the game yet.

## 0.3.30 (unreleased)

### Summary

- Shorter setting descriptions and names, so they fit on the Mod Settings page and are not cut off.

### Details

Issue #130. Mod Settings shows about two lines of a setting's description in the page header (about 235 characters at 21:9, then "(Confirmation Required)" is added; inferred in game) and wraps labels from about 40 characters. Every description is now 200 characters or less and every label 36 or less (checked by `scripts/tests/test_mod_settings_advanced.py`); longer detail lives in the README. Some setting names are shorter too (see the README settings table).

## 0.3.29 (unreleased)

### Summary

- New option **Show jingles in the list** (Advanced, off by default): the jingles appear under their station again,
  can be played with a click, set ON / VIP / OFF and moved with Ctrl + drag like songs.
- With it on, **Order** mode plays a jingle that is not OFF at its place in the list (**Jingle every N songs** adds
  none there); the other modes pick a random jingle that is not OFF.
- With it off (default) jingles work as in 0.3.28; their states and places are kept and come back when you turn the
  option on.

### Details

Issue #129. Setting `showJingles` (Advanced, `dependency showAdvanced`; not rewritten through `GetVars`). A station's
`tracks` is now one order of songs and jingles (`CBXCatalog.OrderStation` over `DefaultTracks` = songs, then jingles by
index; 0.3.27 moves over songs only apply unchanged, jingles then stay at the end). `Listed(st, withJingles)` is what
the menu shows and ORDER plays; `CBXOrderLogic.MoveListed` applies a move among the shown items to the full order
(hidden jingles keep their places among the songs; mirrored as `move_listed`). Jingle states stay in the playlist
(0.3.28's drop at read is gone); they count only while the option is on (`CBXService.JingleOff`, `SetTrackState`,
`ApplyHiddenTracks`). `JinglesActive` = Ads and jingles on and (N > 0 or the option on), so listed jingles are in the
game's station lists. `CBXJingleLogic.Weights(ids, off, last)` leaves OFF jingles out (option on). ORDER with the option
on: `OrderNext` walks songs and jingles (a jingle is playable when not OFF and jingles are active), `DueJingle` adds
none, a jingle the game draws is kept only when it is the next place, `m_lastSong` includes listed jingles. NEXT on a
hidden jingle in ORDER continues after the last song. Session line `loaded v0.3.29`. Not seen in the game yet.

## 0.3.28 (unreleased)

### Summary

- Jingles are no longer listed under their station in the menu, so the track list shows songs only.
- **Jingle every N songs** now always plays a random jingle of the station (0 = never, none with "Ads and jingles"
  off). Jingles you had set to OFF play again.
- Jingles are never picked as songs, in any mode; the ON / VIP / OFF counts count songs only.

### Details

Issue #128. Owner log: `jingle due on 98.7 Body Heat Radio: 0 candidates, none usable` after the station's jingles
were set OFF in the 0.3.10 track list. `DrawJingle` now uses `CBXJingleLogic.Weights` (1 per jingle, 0 for the last
one while another exists; mirrored as `jingle_weights`), no state weights. `NaturalJingle` keeps a jingle the game drew
when one is due (or Choombox's jingles are off), no OFF check. `RebuildEntries` leaves jingle rows out; `SetTrackState`
ignores jingles. `ApplyPlaylistToCatalog` sets every jingle to ON and removes old jingle entries from the playlist
(state 0 = entry removed; the playlist is marked dirty and saved with the next playlist save; debug line `old jingle
states dropped`). Internally jingles stay in the stations' track lists (the game only plays a requested event that is
in the list) and after the songs in `CBXStation.tracks`; `IsUsable` and `OrderedSongs` already kept them out of every
song draw, ORDER and the counts. Session line `loaded v0.3.28`. Not seen in the game yet.

## 0.3.27 (unreleased)

### Summary

- New: put songs in your own order. In the Choombox menu hold Ctrl, press on a song and drag it up or down within
  its station; a line shows where it lands, and the list scrolls at its edges. Works for RadioExt songs too.
- New mode **Order**: the station plays its songs top to bottom in your order, then starts over. OFF songs are
  skipped, VIP counts as ON; NEXT goes to the next song in the list.
- Your order is saved with the rest of the playlist (two more "Track states" fields); **Defaults** on the Choombox
  settings page brings back the game's order. The other modes ignore the order.

### Details

Issue #127. New `Order.reds` (`CBXOrderLogic`, mirrored in `choombox_ref.py`): drop index from the song under the
pointer and the nearer edge (`DropIndex`, `DropAfter`, row slot from the list position), auto-scroll direction,
ORDER's next song (`Next`: next playable after the current one, wrapping; the current one when it is the only
playable song, -1 when none, so #123's restart and "nothing to skip to" apply unchanged through `NextOutcome`).

Menu: Ctrl + press on a song title (`inkPointerEvent.IsControlDown`) starts drag 4 (`BeginMove`), only on game
station songs (not jingles) and RadioExt songs. The pointer position is the press's place in its row plus the
mapped distance from the press (the #119 / #121 rule: only differences of `GlobalToLocal` are trusted). Drop
targets are only song rows of the same station; the line (4 px, ActiveBlue) sits in the gap above or below that
row and is hidden where the song would not move; the dragged row is faded. Auto-scroll one row per 0.12 s while the
pointer is in the outer half row and the station's songs continue beyond the visible rows. The release ends the
drag (`FinishMove` -> `CBXService.MoveSong` / `MoveExtSong`); releasing outside the station's songs cancels, and
`EndDrag` now clears the stored press so a song dropped on its own title does not play. Cursor:
`inkGameController.SetCursorContext(n"Pan")` while dragging (the mouse cursor's `pan_mouse` animation shows the hand
of `cursor_inventory.inkatlas`; the world map uses it for panning), `n"Default"` after; not seen in game.

Storage: the playlist code gets order moves `m<key>@<anchor>` (song after anchor; empty = top), consecutive moves
share an entry `m<k1>.<k2>@<anchor>` (max 200 characters). Only songs outside one longest run that kept the default
order are stored (`CBXOrderLogic.Moves`, `CBXCatalog.MovesFor`), one move per drag. Default order = catalog order;
`CBXCatalog.ApplyOrder` runs on every playlist read (`ApplyPlaylistToCatalog`) and after the bridge's song list
(`SyncExt`), so Mod Settings' Defaults (empty fields) restores the game's order. Old data has no `m` entries (=
default); older versions keep `m` entries as unknown entries. Two more fields (`states4`, `states5`, 5 x 1000
characters) so heavy reordering plus all track states fits; store log `of 5 playlist fields found`.

ORDER (`CBXMode.Order = 3`, Mod Settings "Order", menu "ORDER", mode cycle of four): `Director.OrderNext` /
`ExtOrderNext`. Natural song end: the next after the song that ended (`m_lastSong`, set on tune-in, ours and natural
songs; jingles do not count); NEXT: after the current song (in a gap: after the last song); OFF song found after
tuning in: the next one; natural jingle not due: the next song; radio on with no playable song on the station that
would start: stays off (as #116). RadioExt (bridge): `PlanAction` 4 = the next in order after the current song is
queued first in RadioExt (no Lua change; protocol 2); NEXT and an OFF song found use `ExtOrderNext`. Due jingles and
news / DJ talk on NEXT come first as in the shuffle modes. Session line `loaded v0.3.27`; bridge 0.3.27 (version only).
Not seen in the game yet.

## 0.3.26 (unreleased)

### Summary

- Fixed: after several quick TUNE clicks on a RadioExt station, STOP now really stops: the station no longer starts
  again by itself a moment later.

- Fixed: NEXT with only one playable song now restarts it on game stations too (before, the song just kept playing).

### Details

Issue #123 (again): the game ignores a request for the song that already plays, so the restart is a seek to 0 (the track
bar's seek, needs the CPModCore plugin; without it the plain request as before) plus the song toast.

Issue #124. RadioExt drops a second song start within about 1 s, so the bridge holds a request (Lua `s.pending`, gap
1.15 s, lifetime 5 s) and STOP did not touch it. New request text `cancel` (`CBXExtLogic.CancelRequest`,
`CBXBridge.CancelRequests`): the Lua side drops `s.pending`. Sent by STOP (`ToggleRadio`) and by `LeaveOther` (a switch
to a game station, tuning from the menu or a hop). A request made afterwards replaces it, so newest still wins and several
TUNE clicks still queue only one. Protocol number stays 2 (an old Lua ignores the text; both parts ship together).
Session line `loaded v0.3.26`; bridge 0.3.26.

## 0.3.25 (unreleased)

### Summary

- NEXT with only one playable song in the current mode restarts that song from the beginning and shows the usual song
  info, on game stations and RadioExt stations.
- NEXT with no playable song (everything off or weight 0) shows "nothing to skip to" and the song keeps playing.

### Details

Issue #123. `Skip`: the draw's result goes through `CBXRadioLogic.NextOutcome(pick, current)`. `FinishDraw` drops the
current song only when another candidate with weight > 0 exists, and the no-repeat window (`ExcludeRecent`,
`EffectiveWindow` = candidates - 1) never blocks the last candidate, so pick = current means "only candidate" and
-1 means none, in all three modes (DrawStation, DrawCross, DrawExt). Restart = `Play` of the same song: game stations
re-request it from the station, RadioExt through the bridge's play request (its restart gap applies). Which restart
is clean on a game station is not seen in the game yet. Session line `loaded v0.3.25`; bridge 0.3.25.

## 0.3.24 (unreleased)

### Summary

- Fixed: in Cross-station shuffle, when nothing can be played (all station weights 0, or no song switched on), turning
  the radio on (radio key or PLAY) now does nothing; the radio stays off.

### Details

Issue #116. `ToggleRadio`: when `CrossStartPick` ran the draw and `DrawCross` found nothing (`m_crossNothing`), it
returns before the old resume path. Session start line says `loaded v0.3.24`; bridge script 0.3.24. Song end and NEXT
with all weights 0: not changed (see DESIGN). Not seen in the game yet.

## 0.3.23 (unreleased)

### Summary

- Fixed: in Cross-station shuffle, turning the radio on (radio key or PLAY) no longer starts the first station of the
  dial. With no remembered station, or one whose weight is 0, it starts with a song drawn by the station weights.
- A remembered station with a weight above 0 still resumes as before; the other modes are unchanged.

### Details

Issue #122. `ToggleRadio` (tap and PLAY): in Cross-station shuffle, when the resume station (remembered, else the
receiver's) is missing or has weight 0 (RadioExt stations: weight 0 only with the CET bridge alive), `CrossStartPick`
runs the cross-station draw (`DrawCross`, RadioExt songs included) and `Play` tunes the song's station. A draw that
finds nothing falls back to the old resume. Pure rule: `CBXRadioLogic.NeedsCrossDraw` (mirrored in `choombox_ref.py`).
Session start line says `loaded v0.3.23`; bridge script 0.3.23 (protocol unchanged). Not seen in the game yet.

## 0.3.22 (unreleased)

### Summary

- Fixed: letting go of the mouse after dragging a weight, the volume or the track bar no longer clicks the button
  the pointer happens to be over (for example TUNE).
- A button now reacts only when the mouse button is pressed and released on that same button.
- Fixed: pressing the volume knob again (for example after dragging it to 0) no longer makes it jump; the knob stays
  under the mouse pointer.
- The menu's arrow buttons now have clean corners like the station arrows.

### Details

Issues #120, #121 and #114 (owner test of 0.3.21). Compile-checked (redscript 0.5.32: 0 errors; 1.0.5: 0 errors in
Choombox, only the known Codeware and Mod Settings ones), unit-tested (181 tests); not seen in the game yet.

- **#121 volume knob jump: cause.** The owner's log has every press on both sliders mapped to `screen x - 1807`:
  `WidgetUtils.GlobalToLocal` answered in the sliders' parent space (the menu body), not on the slider itself, so the
  volume slider's reading was its x in the body (962) too large and the track bar's 52 too large. The 0.3.3 "side
  bar" correction (minus 640 on a 21:9 screen) brought the volume reading only roughly close: a press on the knob at
  0 % read as about 85 % and jumped there, and the drag kept that offset. (#118 on the track bar had the same root.)
- **#121 fix.** One mapping for both sliders and the scrollbar: `CBXRadioLogic.PickLocal(mapped, own offset, size)`
  takes the widget's own offset in its parent off when that lands on the widget (else the plain reading, in case a
  game version answers widget-local). The side-bar shift (`UseShiftedMapping`, `SideBar`, the resolution read) is
  gone. Press on the knob: the knob stays and follows the mouse 1:1; beside it: it jumps there. The volume slider and
  the track bar are the same `CBXSlider` code. The scrollbar's page click had the same error in y (fixed). The debug
  line now reads `drag: volume press, screen x ..., mapped ..., slider x ..., local ..., knob at ..., offset ...`.
- **#114 arrows.** From the owner's screenshots: the stepper arrow's sides run past its base line at both base
  corners. That is the atlas part itself: `arrow_rect_fg` (44 x 38) has its sides end about 4 rows below the base
  line. The steppers and the expand arrow are now one drawn outline (`CBXArrow`: base and two sides as 2 px
  rectangles meeting exactly, 28 x 28, pointing right, turned 180 for left and 90 for an open station), with the hover
  / press / disabled looks as before.

- **Cause.** Every menu control reports its mouse release (`CBXButton.OnRelease` -> `CBXMenu.OnButton`) without
  knowing where the press was. A drag captures the mouse through global input hooks, but the release still reaches
  the control under the pointer; when the global hook ended the drag first, that control (e.g. TUNE of the row under
  the pointer) acted on the release as if clicked.
- **Fix.** The menu remembers the control the press was on (`m_pressSlot` / `m_pressAction`, set in
  `OnButtonPress`, which every control calls). `OnButton` uses `CBXMenuLogic.ReleaseIsClick`: a running drag takes the
  release and ends (never a click), and a release counts as a click only on the control pressed (same row slot and
  action). Applies to the weight boxes, the volume slider and the track bar, and to every button. Confirm via
  `select` after a drag was already blocked (0.3.20); the radio key's hold / release path is not part of the menu's
  mouse handling and is unchanged.
- Session start line says `loaded v0.3.22`; bridge script 0.3.22 (protocol unchanged).

## 0.3.21 (unreleased)

### Summary

- Fixed: dragging a station's weight bars now follows the mouse pointer (on wide screens it followed a point next to
  it).
- The station list header now has a WEIGHT column above the weight boxes, and the page numbers sit centred above
  TUNE in the same size as the other header text.
- The ON / VIP / OFF counts now end right before the weight box, which leaves more room for station names.
- "RADIOEXT" after a RadioExt station's name is a little smaller and sits on the name's baseline.

### Details

Issue #119 (owner test of 0.3.20 on a 21:9 screen). Compile-checked (redscript 0.5.32: 0 errors; 1.0.5: 0 errors in
Choombox, only the known Codeware and Mod Settings ones), unit-tested (175 tests); not seen in the game yet.

- **Weight drag.** 0.3.20 mapped the absolute press and drag positions into the box with `WidgetUtils.GlobalToLocal`
  (game mapping when it lands on the box, as for the track bar since #118). On the owner's screen the press already
  read as weight 10 (log: every press set 10), so the mapped position lay several bars right of the pointer. Now the
  box (visuals, Settings button style) carries eleven touching interactive press zones, one per weight
  (`CBXMenuLogic.ZoneLeft` / `ZoneRight`, actions 100-110): the game's own hit test tells which weight was pressed,
  and the drag moves by the mapped distance from the press (`DragWeight`), so a constant mapping error cancels out.
  The box shows TUNE's hover look while the pointer is on a zone or a drag runs. Debug log: `drag: weight press on
  bar N, box x ...`.
- **Other mouse controls.** Volume slider and track bar: a press on the knob moves it by the mapped distance (since
  0.3.20, unaffected by a constant error); a click beside the knob still uses the game's mapping (`drag: ... press`
  lines show it). Buttons, rows and the scrollbar use the game's hit test only.
- **Header.** `WEIGHT` centred over the weight boxes (x 1092, 136 wide) and the page range centred over TUNE (x 1236,
  240 wide), both 34 px Medium White 0.6 like "STATIONS AND TRACKS" (the page range was 28 px, left-aligned at 1290).
- **Counts.** Right-aligned in a 354 px column ending 20 px before the weight box (718-1072; worst case `120 ON  /
  15 VIP  /  300 OFF` fits by the tests' conservative estimate, longer text ends in "..."); kind 2 rows run to
  TUNE - 8. Short counts now start around x 820.
- **RADIOEXT tag.** 22 px (was 26), bottom-aligned in the title line with a 4 px lift so it stands on the name's
  baseline [baseline match inferred from the font sizes].
- Layout is in the menu's ink units (1700 x 1460 popup, centred); the game scales the whole popup with the screen
  (by height at 16:9 and wider, by width when narrower than 16:9, e.g. 16:10), so the column math is the same on
  16:9, 16:10, 21:9 and 32:9; wider screens only add empty space beside the popup.
- Session start line says `loaded v0.3.21`; bridge script 0.3.21 (protocol unchanged).

## 0.3.20 (unreleased)

### Summary

- The station weight now sits in a box like TUNE, with the number in the middle. Press on the bars and drag left or
  right to change it, like the volume slider; it stays where you let go.
- Left / Right now change only the control under the mouse pointer (a station's weight, a track's state, the mode),
  or the volume when the pointer is on nothing else, and only by one step.
- Fixed: on the second seek the track bar knob jumped to 0:00 and stayed away from the mouse pointer (wide screens).
- "RADIOEXT" now follows the station name, easy to read; the song counts sit further right, leaving more room for long
  station names.

### Details

Issues #117 and #118 (owner test of 0.3.19). Compile-checked (redscript 0.5.32: 0 errors; 1.0.5: 0 errors in
Choombox, only the known Codeware and Mod Settings ones), unit-tested (171 tests); not seen in the game yet.

- **#117 keys.** One key raises one event per input action mapped to it, and all of them reach the popup's global
  release callback: the arrow keys and the d-pad are `left_button` + `popup_navigate_left` + `radio_volume_down` at
  once (`r6/config` input mappings and the popup context), up / down `up_button` + `popup_navigate_up`. 0.3.19 acted
  on `radio_volume_*` (volume) and on two of the others (weight twice: steps of 2; the list cursor moved 2 rows too).
  Now only `up_button` / `down_button` / `left_button` / `right_button` count (`CBXMenuLogic.KeyDirection`), and Left /
  Right go to the control under the mouse (`CBXMenuLogic.KeyTarget`, from the hover callbacks; new
  `OnControlHoverOut`): a list row (weight or track state), the mode selector, the volume (slider, its arrows or
  nothing under the mouse); other controls take no left / right. A station row's hit area now covers its counts.
- **#117 drag.** 0.3.19's meter was a bare canvas with thin rectangles: a press between the bars was not on it, and
  the mouse release then counted as a confirm (`select`) and opened or closed the selected station. The weight box is
  now built like TUNE (`cell_bg` + `cell_fg` bound to the Settings button style: same frame, colours, cut corner and
  hover look), so the whole box takes the press; a drag's release is never a confirm (`m_drag` checked,
  `m_lastClick` set at the drag's end), also for the sliders.
- **#117 look.** Box 136 px (80 % of 168), 8 px left of TUNE; ten bars 7 px wide, pitch 11, from x 12 (the tallest bar
  clear of the cut corner), 10 to 28 px tall; the weight number in TUNE's font and size (34, Medium) centred on a
  see-through dark plate. RADIOEXT (26 px, Semi-Bold, Blue) follows the station name in a horizontal panel with the
  title label; counts at the same height on every row, column from x 726 (was 650), equaliser at 680.
- **#118 knob jump.** Owner log (21:9, side bar 640): presses on the 1100 px track bar right of x 640 picked the
  "shifted" screen mapping (0.3.3 preferred it whenever both mappings landed on the bar), so the knob jumped 640 px
  left (to about 0:00) and kept that offset. The game's own mapping is right there: it now wins whenever it lands on
  the bar (`CBXRadioLogic.UseShiftedMapping`), and a press on the knob keeps the knob where it is and follows the
  mouse from there (`DragOffset`). Not caused by #112 / #115; the first seek only worked because the knob was still
  left of x 640. Volume slider (430 px) was not affected.
- Session start line says `loaded v0.3.20`; bridge script 0.3.20 (protocol unchanged).

## 0.3.19 (unreleased)

### Summary

- The station weight in the menu is now a level meter: ten bars from green to red, the lit bars show the weight.
  Click into it or drag to set the weight; Left / Right still steps it.
- With Cyber Engine Tweaks and RadioExt, the track bar now works on RadioExt songs too: it shows the position and
  length, and a click or drag jumps within the song.
- The song counts of a RadioExt station no longer run into the weight; "RADIOEXT" now sits under them.
- The menu's arrows are clean triangles like the station arrows, and slider knobs no longer show the line behind them.

### Details

Issues #111, #112, #113, #114, #115. Compile-checked (redscript 0.5.32: 0 errors; 1.0.5: 0 errors in Choombox, only
the known Codeware and Mod Settings ones), unit-tested (167 tests), Lua syntax-checked; not seen in the game yet.
RadioExt 2.93 was read again for its mechanics only; nothing of it is copied.

- **#111 row text.** The station rows' summary has a fixed column (x 650, 354 wide) that ends before the weight
  number; longer text ends in "..." (`textOverflowPolicy.DotsEnd`) instead of running on. RadioExt stations show the
  counts like game stations, 11 px higher, with a small "RADIOEXT" tag under them; the summary no longer carries the
  marker. Kind 2 rows ("OTHER MOD", no weight) may use the width up to TUNE. Layout constants in `CBXMenuLogic`;
  a test checks the columns and a conservative width estimate of `120 ON  /  15 VIP  /  300 OFF`.
- **#113 level meter.** `CBXLevelBar` replaces "WEIGHT < n >": a 168 x 40 thin frame (MildBlue, Blue on the
  selected row) with ten bars 10 px wide, 10 to 26 px tall, coloured green > yellow > red (`CBXMenuLogic.BarColor`,
  the menu palette's Green, Yellow and Red); lit bars full, the rest at 16 % opacity; the weight number (28 px)
  stays left of it. A press (row action 5) sets `CBXMenuLogic.WeightAt` under the cursor at once and starts a drag
  with mouse capture (drag 3), which keeps setting it until the release (outside the meter: 0 or 10). The same
  wide-screen mapping fix as the sliders (0.3.3). Left / Right on a station row still steps (actions 2 / 3). Works
  for game stations and bridged RadioExt stations.
- **#114 arrows.** The mode and volume arrows are the bare `arrow_rect_fg` triangle like the rows' expand arrow
  (28 x 28, fixed tint). Up to 0.3.18 a filled `arrow_rect_bg` lay under it on hover and the tint was bound to
  `MainColors.PanelBlue`. States (`CBXButton.ArrowLook`): hover ActiveBlue and 115 %, press ActiveBlue and 85 %,
  disabled Grey at 35 %. The weight arrows are gone (#113).
- **#115 slider knob.** The slider line is two parts that end at the knob's left edge and start at its right edge
  (`CBXMenuLogic.KnobX` / `RightLineLength`); the filled part ends at the knob's left edge (was its centre). Nothing
  is drawn under the knob, so its see-through fill (unchanged colour and opacity) and its cut bottom-right corner
  show no line, also at 0 % and 100 %. Volume and track bar.
- **#112 RadioExt track bar.** RadioExt keeps a song's position in whole seconds (`tick`, its 1 s timer) and starts
  a song file at `tick * 1000` ms (`startNewSong`; that is how it tunes in mid-song), so a seek is possible: the Lua
  bridge reports `tick` and `currentSong.length` on every change (`LuaPosition`) and carries out a new request form
  `<dial>|<path>|<seconds>`: only while the car radio or Radioport plays that song, it sets `tick` (at most length -
  1 s), calls `currentSongDone` + `startNewSong`, and waits like every request until 1.15 s after the last song
  change (RadioExt drops a second start on a channel within 1 s). The menu shows the bar for a bridged RadioExt song
  (hidden while not known, no CPModCore needed), shows a seek's target until RadioExt reports it (at most 4 s), and a
  seek into the last 3 s is NEXT. Protocol version 2 (`CBXExtLogic.Api`, Lua `API`): a mismatched pair of files
  idles as before. Without CET or RadioExt nothing changes.
- Session start line says `loaded v0.3.19`.

## 0.3.18 (unreleased)

### Summary

- With Cyber Engine Tweaks and RadioExt installed, Choombox now controls RadioExt's custom stations too: NEXT, ON / VIP
  / OFF per song, the three modes, and the station weight in cross-station shuffle.
- The menu lists the songs of RadioExt stations under each station and shows the song that plays; TUNE switches to
  them directly, also in a vehicle.
- New setting "Control RadioExt stations" (Advanced, on by default). Choombox still does not need Cyber Engine Tweaks:
  without it or without RadioExt nothing changes.

### Details

Issue #110 (follow-up to #109). Compile-checked (redscript 0.5.32: 0 errors; 1.0.5: 0 errors in Choombox, only the known
Codeware and Mod Settings ones), unit-tested (154 tests), Lua syntax-checked; not seen in the game with RadioExt yet.
RadioExt 2.93 was read again for its mechanics only (its source header asks for credit or permission before its code
is used elsewhere); nothing of it is copied.

- **Optional CET bridge.** New file `bin/x64/plugins/cyber_engine_tweaks/mods/choombox_bridge/init.lua`, the only Lua of
  the mod: no window, no hotkeys, no files, no hooks. Every 0.2 s it looks for Choombox's new scriptable system
  `Choombox.CBXBridge` (`Bridge.reds`) and RadioExt's mod table (`GetMod("radioExt")`); with both it pings the system,
  reports RadioExt's stations and songs once per instance, the station and song the car radio or Radioport plays
  through RadioExt (on change, with "RadioExt moved on by itself" or not), asks which song RadioExt should play next
  and puts it first in RadioExt's queue, and runs Choombox's requests (play a song now: set the station's current
  song and restart it; switch station: RadioExt's own vehicle switch plus `QuickSlotsManager.SendRadioEvent`). A
  song switch waits 1.15 s after the last song change because RadioExt's audio wrapper drops a second start on a
  channel within 1 s. Everything runs under `pcall`; after three errors in a row (a successful poll resets the count) the bridge stops for the game run with one
  console line. It reads and changes RadioExt's internal station state (2.93: `radioManager.radios`, `currentSong`,
  `tick`, `shuffelBag`, `channels[-1]`, `currentSongDone`, `startNewSong`, `managerV:switchToRadio`), which RadioExt
  does not offer as an interface; a RadioExt update that changes it turns the bridge off.
- **redscript side.** `CBXBridge` holds the report and one request; it counts as alive for 3 s after a ping with
  protocol 1 and a complete station report, while Choombox and the new setting are on. Without CET nothing calls it
  and every path is the 0.3.17 one. `CBXCatalog.SyncExt` turns the report into `CBXExtSong`s and fills the RadioExt
  stations (`CBXOtherStation.Controlled()`: bridged, not a web stream, has songs). Song states use the normal track
  entries with the decimal name hash of `radioext:<path>` as key; station weights a new entry `r<hash of the
  folder>=<weight>` (0.3.17 and older keep it as an unknown entry). RadioExt songs have ids from 1000000 up
  (`CBXExtLogic.Id`) so they share the draw and no-repeat code with the game's tracks.
- **Director.** `PlanExtNext` (asked by Lua): Vanilla keeps RadioExt's pick unless it is OFF and gives VIP songs their
  share, station shuffle draws every song, cross-station shuffle draws over all stations and, when the pick is on
  another station, switches there when the current song ends. `ObserveExt` replaces an OFF song found playing after
  tuning in, runs that planned switch and feeds the no-repeat list. NEXT on a RadioExt station draws like on a game
  station; cross-station shuffle and NEXT on game stations can now land on RadioExt songs (station weight x song
  weight). Respect scenes applies. The tick runs every 0.25 s while a bridged station plays.
- **Menu.** Bridged RadioExt stations are rows like the game's (expand, weight, TUNE, ON / VIP / OFF counts with
  "RADIOEXT"); their songs are rows with the state button. The now-playing line shows the RadioExt song, NEXT TRACK
  is active on them. TUNE with the bridge switches directly, in a vehicle too (no detour through the game's list).
- **Setting** "Control RadioExt stations" (`radioExtBridge`, Advanced, behind "Show advanced settings", default on).
- Session start line says `loaded v0.3.18`.

## 0.3.17 (unreleased)

### Summary

- Works alongside RadioExt: its custom stations are listed at the end of the station list in the menu and can be
  tuned from there (in a vehicle the game's station list opens to pick them).
- While a RadioExt station plays, Choombox leaves it alone: no song changes, NEXT says the station belongs to another
  mod, and STOP / PLAY and tap turn it off and on.
- Fixed: with RadioExt installed, its stations showed up in the menu as copies of Downtempo.
- Not yet tested in the game.

### Details

Issue #109. Compile-checked (redscript 0.5.32: 0 errors; 1.0.5: 0 errors in Choombox, only the known Codeware and Mod
Settings ones) and unit-tested (145 tests); not seen in the game with RadioExt yet. RadioExt (Nexus 4591,
github justarandomguyintheinternet/CP77_radioExt, CET + RED4ext, plays its stations with its own FMOD engine) was read
for mechanics only: its source header asks for credit or permission before its code is used elsewhere and forbids
competing forks; no AI-tool restriction was found in the repository or the Nexus description (the Nexus permissions
tab is not readable to automated fetches). No code of it is used.

- **What collided.** RadioExt adds its stations to `VehiclesManagerDataHelper.GetRadioStations` (CET `Override`) as
  cloned `RadioStation` records with indices from `RadioStationDataProvider.GetStationsCount()` (15) up. Choombox's
  catalog mapped every dial entry through `GetRadioStationByUIIndex`, which falls back to Downtempo for unknown
  indices: each RadioExt station became a second Downtempo with Downtempo's songs, and cross-station shuffle or TUNE
  on it tuned Downtempo. While a RadioExt station played, Choombox read the Radioport (RadioExt reports
  `PocketRadio.IsActive` true then) and could force or skip songs on a game station nobody heard.
- **Catalog.** Dial entries with an index at or above the game's count go to `CBXCatalog.others`
  (`CBXOtherStation`: dial index, name): no tracks, states or weight. The log lists them, plus whether RadioExt's
  native class is registered (Codeware reflection, nothing called).
- **Receiver.** `CBXReceiverState.other`: in a vehicle a current radio index at or above the count while the game's
  receiver or the vehicle's radio state (`Vehicle.VehRadioState`) is on (RadioExt turns the receiver off and reports
  its index there); on foot a Radioport station at or above the count. Pure logic `CBXRadioLogic.VehicleSource` /
  `PocketSource` / `IsGameStation`, mirrored in the tests. Game stations read exactly as before.
- **Director.** Another mod's station is observed without forcing, counting jingles or segments, measuring lengths
  or seeking. NEXT (radio key, menu) shows a toast instead of skipping. STOP and the tap's "off" use the vehicle's own
  on/off event (`RadioToggleEvent`, which RadioExt handles; the popup's "No station" path left RadioExt playing in a
  vehicle) and the Radioport's off on foot; PLAY resumes it the same way. Tuning a game station from a RadioExt
  station in a vehicle first sends that on/off event.
- **Menu.** RadioExt stations are rows after the game's stations ("OTHER MOD", TUNE, no weight or tracks). On foot TUNE
  tunes them like the game's station list does (`SendRadioEvent` with the dial index, which RadioExt takes over); in
  a vehicle RadioExt starts its stations only from the game's station list, so the menu closes and that list opens
  (Choombox queues the hold event the player state machine sends; the PopupsManager hook lets that one request
  through). The now-playing line names the station; NEXT TRACK and the track bar are off for it.
- Session start line says `loaded v0.3.17`.

## 0.3.16 (unreleased)

### Summary

- The settings page is shorter: VIP weight, no-repeat window, Respect scenes, jingle interval, News and DJ talk on NEXT,
  the tap timings, swap tap, the experimental "Hide OFF tracks" and the debug log are now behind a new switch "Show
  advanced settings" (last category, Advanced, off by default). All values stay as they were.
- Not yet tested in the game.

### Details

Issue #106. New field `showAdvanced` (Bool, default off) as the first row of a last category "Advanced" (the former
"Debug" category, same `category.order`); every advanced option gets `@runtimeProperty("ModSettings.dependency",
"showAdvanced")`, so Mod Settings hides its row while the switch is off (hidden, not greyed; the page updates at once,
checked in game with diagnostics 0.1.10). No field was renamed or retyped and storage is per class and field, so all
saved values stay. Mod Settings lists a category header even when all its rows are hidden, so categories that would be
empty moved into Advanced (Experimental: "Hide OFF tracks from the game (experimental)"). 10 options advanced, 11
visible. Mode, the News/Ads/DJ talk switches and the three playlist rows stay visible: `CBXStoreSettings` writes them
through `ModSettings.GetVars`, which leaves out hidden rows. Compile-checked (redscript 0.5.32 and 1.0.5), unit-tested,
not seen in game.

## 0.3.15 (unreleased)

### Summary

- Fixed: closing the radio menu and sprinting off at once could stop V's sprint when the playlist was saved. The
  save now waits until V stands still.

### Details

Issue #102 (audit of every Mod Settings write during gameplay). Compile-checked (redscript 0.5.32 with the full
installed set, 1.0.5) and unit-tested; not yet seen in the game.

- The playlist / mode / segment switches (Mod Settings) and the volume (the game's `UserSettings.json`) were saved
  0.5 s after the menu closed. `ModSettings.AcceptChanges()` rewrites Mod Settings' `user.ini`, re-runs the game's key-binding pass and calls every mod's settings callback; when that happened while V was sprinting, the sprint stopped once (issue #102).
- `SaveFromDelay` now saves only while V stands still on foot outside combat (`CBXStoreLogic.WriteAllowed`: player
  state machine `Locomotion` Default, not `IsMovingHorizontally`, not `MountedToVehicle`, not in combat). Otherwise
  it retries every 0.5 s, at most `CBXStoreLogic.SaveRetries()` = 20 times (10 s); after that player detach and
  session end save as before.
- New tests (`StandStillSaveTests`). Session start line says `loaded v0.3.15`.

## 0.3.14 (unreleased)

Issue #78. Text only; compile-checked (redscript 0.5.32 and 1.0.5).

- The optional native plugin is now the separate mod **CPModCore** (was BreachSolverNative, part of Breach Solver).
  The modules the mod uses (`CPRadio`, `CPRadioStations`) are unchanged; the settings description and the debug log
  name CPModCore. The debug log file moved with it to `red4ext/logs/CPModCore/choombox.log`.

## 0.3.13 (unreleased)

Issue #70. Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, **not yet seen in the game**. Needs
BreachSolverNative **0.2.7** (breach-solver CHANGELOG) for everything below; without it Choombox behaves as 0.3.12.

- **News and DJ talk on NEXT (#70).** The game queues news, weather and host talk on a station and plays a queued
  block only when a song ends by itself (2.51 exe: a one-slot queue per station, released when none of the station's
  sounds plays). A skip never reaches that point, so a listener who skips heard none. New setting **News and DJ talk
  on NEXT** (Between songs, default on): when a block waits on the current station, NEXT plays it first. The station
  stops the song, plays the block and picks its next song itself; if that is the song that was cut, Choombox replaces
  it. Only blocks that would be heard (Stanley's stations: News and DJ talk on; Att Rock, Growl FM: DJ talk on).
- **Honest NEXT during news and jingles.** While a block starts or plays, the station refuses song requests, and
  during one of its own jingles it drops them when the jingle ends (both from the exe; the 2026-12-15 log shows every
  request during a jingle lost). Choombox now sends none then and shows "... is playing news or DJ talk / a jingle,
  the next song follows it".
- **Status line:** starts with "On air: news or DJ talk", "News or DJ talk due: NEXT plays it" or, with the setting
  off, "News or DJ talk due after this song".
- Found on the way: a song NEXT forced counts as a natural end once it plays out (queued block, jingle, next pick all
  happen as usual), and the game's own jingle comes at a natural song end once the station has drawn 3 songs itself
  since the last one.

## 0.3.12 (unreleased)

Issue #69. Compile-checked and unit-tested, not yet seen in the game.

- **Track bar never grey (#69).** After a song change the knob no longer turns grey while the plugin has not
  reported the position (or the length) yet. The bar keeps its usable look with "0:00", the knob at the start and
  the total time if known (else "0:00"). A press or drag in that moment does nothing (no seek, no toast); the hover
  text still says what is missing. The debug line `track bar: ... -> grey` stays (`CBXRadioLogic.BarTime`).

## 0.3.11 (unreleased)

Issue #68. Compile-checked and unit-tested, not yet seen in the game.

- **Seek to the end no longer jumps back (#68).** The station keeps its own clock: when a sought sound ends, it plays
  the song on from where its clock is. Now a seek within the last 3 s of a song goes to the next song instead, and
  after any seek, when the sought sound is over and the station still reports the song, Choombox skips to the next
  song itself (`CBXRadioLogic.SeekToNext`, `SeekSoundOver`).

## 0.3.10 (unreleased)

Issues #49, #55, #56 and #65. Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, **not yet seen in the
game**. The track bar's position and seek fixes need BreachSolverNative **0.2.6** (breach-solver CHANGELOG).

- **Grey track bar on some songs fixed (#49).** 26 radio events never report a length in the sound engine: their music
  clip is a little longer than its audio file, so the sound engine loops the file to fill it and sends no length
  (among them `mus_radio_05_pop_whos_ready` and `mus_radio_09_downtempo_miami_suicide`, the two seen in the game; the
  full list is in DESIGN.md). Every song's and jingle's length now comes from the game's own sound data
  (`base\sound\event\eventsmetadata.json`, 248 events) as a table generated by `tools/gen_lengths.py`
  (`Lengths.reds`), used whenever the plugin reports none. A grey bar can now only mean "position unknown".
- **Native plugin 0.2.6 (#55):** position from the newest copy of a song whose position can be read, length from any
  copy, a seek moves every copy (the receivers tuned to one station play the same song), and copies that never
  report a position are dropped after 5 s.
- **Jingles as tracks (#56).** The stations' jingles are listed under their station in the menu (after the songs) and
  play like a track. New setting **Jingle every N songs** (Between songs, default **3**, 0 = never): when Choombox
  picks the next song (NEXT, the radio key, the shuffle modes), one of the station's jingles plays first about every
  N songs (one more or less at random); jingles the station plays on its own reset the count. The station plays the
  jingle to its end and then picks the next song itself, which the shuffle modes replace as usual. Why the 0.3.5
  request failed and why this works: DESIGN.md "Implementation notes (v0.3.10)". For this Choombox puts the jingles
  into the game's station lists while the setting is above 0 and "Ads and jingles" is on; a jingle the game draws
  from that list on its own is replaced by a song unless one is due. Jingle states (ON / VIP / OFF) work like song
  states. News and DJ talk cannot be played this way (they are scenes, not sound events).
- **Setting renamed (#65): "Swap tap and double tap"** (Radio key, **off**) replaces "Tap turns the radio on/off".
  Off: tap = radio on or off, double tap = next song; on: the other way round. **A saved value of the old setting is
  not carried over:** everyone starts with the default (tap = radio on or off).

## 0.3.9 (unreleased)

Issue #65 (owner request). Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested.

- **New setting "Tap turns the radio on/off"** (Radio key, **on**): tap = radio on or off, double tap = next song.
  Off gives the 0.3.6 layout (tap = next song, double tap = radio on or off). Next song with the radio off turns it on,
  whichever gesture runs it; hold still opens the menu. **The default changes:** a tap now switches the radio on or off.
- **One jingle counts once (#50).** In a 30-minute test on Pacific Dreams (no skips) the station played 4 jingles
  and one news segment on its own; one jingle was reported "not live" for a moment 3.6 s in and was counted
  twice. The same jingle live again within its length now continues the first one (log line and "between songs"
  count).

## 0.3.8 (unreleased)

Issue #51 follow-up. Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested.

- **Holding the radio key opens the Choombox menu again.** With the 0.3.6 gestures every hold counted as a tap (next
  song, or radio on/off). Cause: the game reports a held radio key after 0.3 s; Choombox ends that hold at once so the
  game's station list stays closed, and the game then reports a release although the key is still down (log: release
  0.34 s after the press, never a second one). The gestures waited for the 0.5 s hold time, saw the release first and
  decided "tap". The game's own hold is now the hold gesture, so the menu opens after 0.3 s; the "Hold time" setting
  only applies where the game does not report a hold.

## 0.3.7 (unreleased)

Issue #54. Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, **not yet seen in the game**. No plugin
rebuild needed.

- **News and DJ talk switches work again (#54).** Cause: Choombox took the radio quest data (the graph that plays news
  and host talk between songs) only from the game's load event, and that event did not reach it in any session up to
  0.3.6's test; the log never showed the capture, so the switches had nothing to mute. In one later test run the
  event did arrive, at a save load (why it was missing before is not known; a framework version change is the likely
  cause). 0.3.7 also asks the game's resource cache for the data at every save load, so the switches work either way;
  a copy from the load event is always preferred.
- **Muting no longer risks a silent station.** A muted segment had only its scene removed; the segment still held the
  station's music until its scene ended, and a removed scene never ends, so the station could have stayed silent
  ("no track") for good once muting took effect. Muted segments now release that hold too; switching back on restores
  both. (Behaviour as described by another radio mod's author; not yet seen in the game.)
- **Kurt Hansen (Phantom Liberty) is no longer muted with DJ talk.** His broadcasts go to a station that is not on
  the dial (the player's radio never plays it), and some are quest alerts. DJ talk = Stanley's chatter, Maximum Mike
  and Ash (99 segments; News 528; left alone 45).
- **Debug log:** `segments: radio questphase captured (at load | at load, in a session | resource depot): ...`,
  `radio questphase requested from the resource depot`, whether the cache returns the same data the load event
  delivered (`radio questphase: the resource depot returns the instance already captured`), and `segments applied:
  ...` says when the quest data is still missing.

## 0.3.6 (unreleased)

Owner test of 0.3.5 (issues #49, #50, #51). Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, **not yet
seen in the game**. No plugin rebuild needed.

- **The game's radio key does it all (#51).** On foot (Radioport) and in vehicles: **tap = next song** (with the radio
  off: turns it on), **double tap = radio on / off**, **hold = Choombox menu**. The game's own tap action (radio on/off
  or next station) and its radio menu no longer fire as well. A vehicle whose radio the game blocks (police car, driver
  combat, quest) keeps the vanilla key. New Mod Settings category *Radio key*: *Radio key gestures* (on), *Double tap
  window* (0.3 s, 0.15-0.6), *Hold time* (0.5 s, 0.3-1.5), and the old menu replacement, now *Hold opens Choombox
  (gestures off)*. Gestures off = the vanilla key.
- **F7 and F8 are gone (#51)**, with their Input Loader file `r6/input/choombox.xml` and the two key rows in Mod
  Settings. Input Loader is no longer needed. Manual installs: delete `r6/input/choombox.xml` from the game folder
  (Vortex and the repository's deploy script remove it themselves).
- **NEXT no longer pauses and restarts the same song (#50).** Cause: 0.3.5's "Keep segments when skipping" asked the
  station for a jingle through the game's song request (`RequestSongOnRadioStation` with a jingle event). The game
  does not play a jingle that way: in the log the jingle never started (8 of 8 requests; the plugin, which watches
  every jingle event, saw none in the 1 to 3 seconds before the next press), and the station paused and restarted its
  song. The option is removed, and with it the "let the song end for due news" path (a song sought to its end did
  not make the station move on in the 0.3.0 test log). NEXT is a plain skip again. Jingles, news and DJ talk play
  where the game puts them: at the end of a song that ran to its end. Playing a jingle on demand needs a native
  extension (#56).
- **No more "Between songs" flash in the menu (#50).** Every song change has about half a second in which the radio
  reports no song; the menu now keeps the title of the song asked for (or the last one) and shows *Between songs*
  only after 2 seconds (a real jingle or announcement).
- **Track bar (#49):** a song's length, once the sound engine reported it for any copy of the song, is remembered for
  the session and used when the copy the plugin follows has none, so the knob is usable. The bar's description says
  what is missing (position or length). Lengths of the stations' songs are collected in the background while a radio
  plays. A missing *position* cannot be fixed from script: the plugin follows the newest copy of a song, which is not
  always the one the player hears (#55).
- **Found:** the News and DJ talk switches mute nothing (the radio quest data is never captured; #54). Ads and jingles
  works.
- **Debug log:** each radio key press / release and the gesture it made (`radio key: tap -> next song`), every skip
  (`next (radio key): ...`), every song change with what came before it (`natural: ... (after 0.5 s of "...": a song
  change, not a segment)` or `(after jingle, 6.2 s)`), each change of the track bar's state with position and length
  (`track bar: ...: position unknown, length 213000 ms -> grey`), and after a seek whether the station moved on when
  the sound ended (`seek: ...`).

## 0.3.5 (unreleased)

Owner correction (issue #14): the 0.3.4 option played a jingle on *every* NEXT. Wanted instead: skipping with NEXT
should still bring jingles, idents, news and DJ talk about as often as letting songs run. Compile-checked (redscript
0.5.32 and 1.0.5, with and without the native plugin) and unit-tested, not yet tested in the game.

- **"Next track: play a station jingle first" is replaced by "Keep segments when skipping"** (Between songs, on by
  default) and the slider **"Jingle about every N songs"** (2-10, default 4). The 0.3.4 jingle request and its
  fallback stay the mechanism.
- **Jingles:** each station counts the songs started since its last segment (songs that ran on their own, skips and
  menu picks; any jingle, news or DJ talk heard on the station resets it). When the count reaches about N (N plus a
  random -1, 0 or +1, redrawn after each segment), NEXT plays one of the station's jingles first, then a song. N is an
  estimate: the game's jingle rate is decided in its engine and is not in the data (DESIGN.md §1.5).
- **News and DJ talk:** the 2.51 radio quest graph's real-time loops (Stanley about every 12 minutes across his
  stations, Maximum Mike 12, Ash 10, each queued for the end of a song). When one is due (time since the host was last
  heard, counted from the session's first radio), NEXT prefers it over a jingle: with the native plugin the current
  song jumps to its last 1.5 s and ends the natural way, so the game plays what it queued; without the plugin a
  station jingle is the song boundary; on stations without jingles and without the plugin NEXT skips as before. A due
  one that does not come is tried again after 3 minutes.
- Respects the News / Ads & jingles / DJ talk switches. Songs that run on their own are not touched.
- **Status line:** adds what the next skips bring on the current station: `Next jingle in ~2 songs`, `Jingle on the
  next skip`, `News due` or `DJ talk due`.
- Debug log: `keep segments: <station> songs 3 of ~4, announcement due false, ... -> action 1`, then
  `requested jingle ...` or `news due on ..., letting <song> end (seek to ... ms)` and what followed.

## 0.3.4 (unreleased)

Owner request (issue #14): make it possible to check that jingles, idents, news and DJ talk really play.
Compile-checked (redscript 0.5.32 and 1.0.5, with and without the native plugin) and unit-tested, not yet tested in
the game. No plugin rebuild needed.

- **Status line** at the bottom of the menu: jingles, news and DJ talk heard in this session, each with how long ago
  the last one was (`This session:  Jingles 3 (2 min ago, 1 on NEXT)  |  News 1 (14 min ago)  |  DJ talk 0`).
  With the optional native plugin the stations' jingle events are watched in the sound engine, so jingles are seen
  directly; otherwise a short pause between songs on a station with jingles counts as a jingle and a longer one as
  news or DJ talk, by the station's host. Debug log: one `between songs:` line per segment with its length.
- **New option "Next track: play a station jingle first"** (Between songs, off by default): NEXT plays one of the
  current station's jingles or idents, then the station's next song. Only while "Ads and jingles" is on and on
  stations that have jingles. Experimental (the game's song request is given the jingle event); if the jingle does
  not start within 2.5 s, the next song plays at once.
- **Finding:** the `segment/none` lines in the earlier log were the half-second "no track" the receiver reports after
  a skip or a station change, not segments. Phases under 2 s are no longer treated as segments.
- **How often the game plays segments** is now documented (DESIGN.md §1.5, from the 2.51 radio quest graph): a news
  block about every 12 minutes on Stanley's stations, Maximum Mike and Ash every 12 / 10 minutes while their station
  plays, each at the end of a song. Jingle frequency is decided in the engine (not in the data).

## 0.3.3 (unreleased)

Owner report (issue #14): dragging the volume works, but only with the mouse well left of the slider (near the
CHOOMBOX title), on a 5120x2160 (21:9) display. Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, not yet
tested in the game.

- Cause (assumed, logged for confirmation): the mapping from the mouse's screen position to the slider ignores the
  side bars of a screen wider than 16:9 (the menus are laid out in a 16:9 area; 640 px on each side at 5120x2160).
- Fix for both sliders (volume and track bar): at the press (the game's hit test is on the slider), the mod tries
  the plain mapping and one shifted by the side-bar width (from the game's resolution setting) and takes the one that
  lands on the bar. If neither does, the offset to the knob is measured, so the knob does not jump and then follows
  the mouse 1:1. The debug log writes both mappings at every press.

## 0.3.2 (unreleased)

Owner feedback on the 0.3.x menu. Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, not yet tested in the
game.

- **News / Ads & jingles / DJ talk toggles** in the menu header (left of PLAY / STOP and NEXT TRACK, three compact
  buttons "News: ON" / "OFF", green / grey). A click flips the Mod Settings value in memory and applies it at once
  through the existing segment path; Mod Settings is written once, 0.5 s after the menu closed, together with the
  playlist (compare before write; never inside the click callback, issue #20). Hover text at the bottom. Mouse only,
  like PLAY / STOP (the keyboard moves the list cursor).
- **Arrow glyphs fixed.** Cause: the atlas part `arrow_rect_fg` / `arrow_rect_bg` points **up**; 0.3.0 only mirrored
  it horizontally for the left arrows, which does nothing to an up arrow, so MODE, VOLUME and WEIGHT showed up-
  pointing triangles on both sides. Now rotated (-90 / +90 degrees). The station expand arrow follows (right when
  collapsed, down when expanded).
- **Volume flash and hitch fixed.** Cause: every - / + step and every drag release scheduled
  `RequestSaveUserSettings()`, which writes and re-applies the whole user settings (graphics included): a screen
  flash and a short stall per step. Now a step only sets the one `ConfigVarInt` live (what the vanilla popup does);
  the settings are saved once after the menu closed, and only if the volume changed.
- **Volume drag.** The drag handler now accepts any relative input event with a screen position (not only
  `mouse_x` / `mouse_y`) and writes a debug log line on the first move event of a drag, so a remaining problem can be
  located from the log. **Unverified in the game**: the 0.2.1 capture code was never confirmed to work; if the bar
  still cannot be dragged, the log shows whether move events arrive.
- Menu text "Pick a station with TUNE or click a track" shortened (it ran into the toggles).
- Tests: toggle wiring, store logic (which values get written), arrow rotation, no per-step settings save.

## 0.3.1 (unreleased)

Thread-safety audit (issue #19, after the better-hacking crash dumps of 2026-12-13: hooks that wrote shared script
state from the game's worker threads corrupted its memory). Compile-checked (redscript 0.5.32 and 1.0.5) and
unit-tested, not yet tested in the game.

- Codeware's `Resource/Load` callbacks may run on loading threads. During a session they now hand the resource to a
  callback on the game thread, which captures it and applies the segment switches as before. Outside a session
  (engine start, main menu, loading screens) they only capture, and the segments and the catalog are applied at
  Session/Ready (the game thread no longer touches them before).
- The vehicle radio event (a component event) posts the instant check as a callback of its own; the Radioport
  restriction log line no longer creates the settings from the player's status effect event.
- New `tests/test_thread_audit.py`. Settings line says `loaded v0.3.1`.

## 0.3.0 (unreleased)

- **Track bar with seek (issue #21):** the menu shows the playing song's elapsed and total time; click or drag the bar
  to jump within the song (the drag captures the mouse like the volume slider; one seek on release). Needs the
  optional native plugin BreachSolverNative 0.2.4 (breach-solver mod), whose new module `CPRadio` asks the game's
  sound engine (Wwise) for the position and length and seeks there. Without the plugin the bar is hidden; the mod
  compiles and runs as before. The catalog registers every radio track with the plugin once it is built (log line
  "track bar: ...").
- **Game-native menu look:** rebuilt like the game's Settings menu. Buttons, rows, sliders and arrows use the game's
  own atlas parts (`cell_bg` / `cell_fg`, `arrow_rect_*`) and the Settings style sheet with its states (red at rest,
  cyan on hover / press, grey when disabled), the list header looks like a Settings category, the scrollbar like the
  Settings scrollbar, and the playing station/track shows the game's equaliser bars. The bottom shows the game's
  button hints (Select, Close) and a line that explains the control under the cursor (replaces the two fixed hint
  lines).
- Layout: now playing (receiver, station, track) with PLAY / STOP and NEXT TRACK at the top, then the track bar, then
  the mode selector (< MODE >) and the volume slider (Settings-style knob with the value) side by side, then the list
  (12 rows) with a scrollbar (the UP / DOWN buttons are gone; mouse wheel and scrollbar clicks scroll).
- The volume bar's 20 cells became a slider (still in the setting's 5 % steps); the volume keeps the 0.2.1 mouse
  capture and the deferred save.
- Station weight uses < > arrows; the track state button keeps its colours (ON green, VIP gold, OFF grey).

## 0.2.1 (unreleased)

- **Volume drag keeps control (mouse capture, issue #14):** once the mouse button is pressed on a volume cell, the bar
  follows the cursor until the button is released, also when the cursor leaves the bar (left of it = 0 %, right of it
  = 100 %, above or below it = the cell at that x). The press registers two global input callbacks on the menu
  (relative mouse moves and release); the release ends the drag and removes them one frame later (never while the ink
  system is dispatching them). Closing the menu mid-drag removes them at once and keeps the value.
- The save is unchanged: applied a frame after each change, the game's settings file is saved 0.5 s after the release.
- The volume bar is the menu's only drag control; the other controls are buttons.

## 0.2.0 (unreleased)

- **Replaces the game's radio menu** (new setting Hotkeys > "Replace the game's radio menu", on by default): holding
  the radio key (vehicle radio or Radioport) opens the Choombox menu instead of the game's station list. Choombox
  takes over the request that would spawn the vanilla popup (`PopupsManager.OnQuickSlotButtonHoldStartEvent`, wrapped),
  so no vanilla popup is opened and closed again. A short tap still does what it does in vanilla (radio on/off or next
  station); the setting off, a blocked vehicle radio, or Choombox not ready leave everything to the game. F7 works as
  before.
- **PLAY / STOP button** at the top of the menu: turns the current radio (car radio or Radioport) off and on through
  the same calls the game's radio menu uses, shows the current state, and resumes the last station.
- **Volume bar** in the menu: the game's own setting (Settings > Audio > Car radio volume while in a vehicle,
  Radioport volume on foot), in its 5 % steps. Click or drag the cells, or use - / +. Applied a frame after each
  change (never inside the menu callback), and the game's settings file is saved 0.5 s after the bar is released.
- The menu list shows 14 rows (was 15) to make room for the volume bar.

## 0.1.2 (unreleased)

- Freeze guard (issue #20 lesson): the playlist is no longer written to Mod Settings inside the menu-close callback.
  Closing the menu schedules a one-shot save 0.5 s later (skipped if the menu was reopened meanwhile); player detach
  and session end still save directly as a fallback, which is a no-op unless something is unsaved.

## 0.1.1 (unreleased)

- Debug log: with the optional native plugin BreachSolverNative (breach-solver mod) the log goes to `red4ext/logs/cp2077-modding/choombox.log` with wall-clock timestamps (issue #18); otherwise Red File System, otherwise FTLog, as before. Compiles with and without the plugin.
- Debug log is now a real file: `r6/storages/Choombox/debug.log` (moved to `debug.old.log` at about 1 MB) when Red File System and Codeware are installed; without them it falls back to `FTLog`, which lands in no file on 2.51 (issue #18). Compiles with and without Red File System.
- A "loaded v0.1.1" line is logged at session start when Debug log is on.
- Menu: the three ON / VIP / OFF buttons per track are now **one button** that shows the state (colour and label) and
  cycles ON > VIP > OFF > ON on each click (Left / Right on the keyboard cycles back and forth). The track title gets
  the freed space.
- Menu performance (the game felt sluggish while the menu was open): the whole list was redrawn on every hover change
  and every 0.25 s director tick, each time re-reading the receiver once per row and re-setting every text, colour and
  visibility. Now widgets are built once and every setter is cached, a hover redraws two rows, the tick (0.5 s while
  the menu is open) only redraws when the playing track changed, and the receiver is read once per redraw. Station
  track lists are only drawn once the station is opened.
- The station weight is labelled "WEIGHT" and a two-line hint at the bottom of the menu explains it (0 to 10, used only
  in cross-station shuffle, 0 = never) together with the cycle button.
- Re-entrancy guards: the observation step cannot be entered again by a radio hook while it runs, and the Mod
  Settings write-back ignores its own change callback.
- Seek by dragging: researched, not feasible (the game's script API has no way to read or set a radio track's playback
  position); no UI added. See DESIGN.md.

## 0.1.0 (unreleased)

First version. Compile-checked against the 2.51 scripts; not yet tested in the game.

- Runtime catalog of all dial stations and their tracks from the game's radio dial list and cooked audio metadata
  (no hard-coded lists); quest-unlocked variant tracks are gated until the game plays them.
- Modes: Vanilla (default, passive), Station shuffle, Cross-station shuffle with station weights 0 to 10 (0 = left
  out).
- Per-track ON / VIP / OFF with a VIP weight (2 to 10, default 4) and a no-repeat window (default 5).
- Skip key (F8) that also cuts a running announcement; works with the car radio and the Radioport.
- Native Codeware menu (F7): station rows with their tracks, click to play, ON / VIP / OFF, station weights, TUNE,
  mode switch. The game pauses while it is open.
- Between-song switches News, Ads and jingles, DJ talk (all on by default) as reversible in-memory edits of the radio
  questphase and the stations' jingle lists.
- Track states and station weights stored globally as a code in three Mod Settings text fields.
- Experimental option to hide OFF tracks from the game's own station lists.
- Debug log with track-change classification, forced-song verification and segment edit counts. Python reference
  with unit tests for the selector, the playlist code and the segment classification.
- redscript 0.5.32 compatibility (also compiles with 1.0.5).
