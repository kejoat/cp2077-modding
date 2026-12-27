<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Choombox

<p align="center"><img src="images/choombox-thumb.jpg" alt="Choombox: three cyberware-eyed punks in a rainy neon alley around a glowing boombox" width="640"></p>

Download: [Nexus Mods](https://www.nexusmods.com/cyberpunk2077/mods/41471) · source on GitHub (this folder)

A radio manager for Cyberpunk 2077: switch tracks on, off or to VIP, shuffle within a station or across all
stations by weight, play a station in your own song order, skip songs with the game's radio key, and mute news, ads and DJ talk. It works with the car radio and the
Radioport, reads every station and track from the game's own data at runtime (so new patches need no track list
update), and has a native-looking in-game menu plus a settings page in **Mod Settings**. Cyber Engine Tweaks is not
needed (only an optional bridge for RadioExt's custom stations uses it, see Compatibility).

> [!CAUTION]
> Not compatible with other radio-song mods (RadioXL, Skip Radio Song, Better Vehicle Radio, Improved Radio (Continued)). Use only one.
> **RadioExt** and its custom stations work alongside (0.3.17); with Cyber Engine Tweaks Choombox controls their songs
> too (0.3.18, see Compatibility).

> [!IMPORTANT]
> **Requires:** Made for Cyberpunk 2077 2.51. RED4ext 1.32.0+, redscript 0.5.32 (not 1.0.x yet: Codeware and Mod Settings fail there), Codeware 1.22.0+.
>
> **Optional:** Mod Settings 0.2.39+ with ArchiveXL 1.29.0+ (settings page; without it the defaults apply), CPModCore 0.3.0+ (track bar on the game's songs, news and DJ talk on NEXT), Cyber Engine Tweaks 1.39.0+ with RadioExt 2.93+ (Choombox controls RadioExt's stations too).

## Features

- **Pure vanilla by default.** Until you pick a shuffle mode, the game chooses every song; Choombox only acts on
  tracks you set to OFF or VIP, and on the radio key and the menu.
- **Four modes** (Mod Settings or the menu):
  - *Vanilla:* the game picks. An OFF track it starts is replaced at once by another track of the station. VIP tracks
    are played more often (the same share as in station shuffle, with the game's own order for the rest).
  - *Station shuffle:* Choombox picks every song of the current station by weight (ON 1, VIP = VIP weight, OFF 0).
  - *Cross-station shuffle:* Choombox picks from all stations, weight = station weight (0 to 10) x track weight, and
    switches the station when the pick is on another one. Station weight 0 keeps a station out of the shuffle.
  - *Order* (0.3.27): the current station's songs play from top to bottom in the order you set in the menu, then
    from the top again. OFF songs are skipped, VIP counts as ON. NEXT goes to the next song in the list; with only
    one playable song it restarts that song, with none it says "nothing to skip to". The other modes ignore the
    order.
- **Live radio** (0.3.33, off by default): stations keep going without you. Tuning in, by hand or by shuffle, joins a
  station in the middle of a song. Cross-station shuffle then picks a *station* by its weight and only tunes to it: at
  the end of each song and on NEXT you land on another station, wherever it is in its programme, with its news, DJ talk
  and jingles (as far as the Between songs switches allow). Song weights and VIP do not apply to these hops. A station
  that plays a song you set to OFF is passed over (up to three times in a row; then the song is replaced instead). In
  the other modes only the tuning in changes. A click on a song in the menu still plays it from its start, and the
  track bar works as before. **Needs CPModCore 0.3.2 for the stations to go on:** the game changes a station's song only
  while it is heard, and starts a new one at 0:00 when you tune in after the old one ran out. With an older CPModCore
  Choombox jumps to a random place in such a song; without CPModCore it plays from its start. RadioExt's stations go on
  by themselves.
- **Your own song order** (0.3.27): in the menu, hold **Ctrl** and press on a song's title, then drag it up or down
  within its station and let go. A copy of the row follows the pointer and the station's other songs move up or down
  to show the order as it will be after you let go (0.3.31; 0.3.27 to 0.3.30 showed a line instead); the song lands
  in the gap shown. The pointer turns into the game's hand while you drag, and the list scrolls when you reach its
  top or bottom edge. Letting go outside the station's songs cancels. Without Ctrl a press works as before. The
  order is saved with the playlist; Mod Settings' **Defaults** brings back the game's order. Mouse only (no keyboard
  or controller equivalent). Jingles are not in the list (0.3.28), unless **Show jingles in the list** is on (0.3.29):
  then they can be moved like songs, to any place in their station.
- **No repeats:** the last N tracks (default 5) are never picked again by Choombox (not used by Order).
- **Per-track ON / VIP / OFF**, edited in the menu, valid for **all saves and new games**.
- **The game's radio key** (0.3.6; the Radioport key on foot, the radio key in vehicles): **tap = radio on or off**,
  **double tap = next song** by the current mode (with the radio off: turns it on; it also cuts a running news or DJ
  segment), **hold = Choombox menu**. The setting "Swap tap and double tap" (off; 0.3.10, before: "Tap turns the radio
  on/off") swaps them. The game's own tap action and its station list no longer fire as well. Double
  tap window and hold time are settings; turn the gestures off for the vanilla key. A vehicle whose radio the game
  blocks (police car, driver combat, quests) keeps the vanilla key.
- **Menu** (hold the radio key), medium-sized and centred, styled like the game's own Settings
  menu (its frames, colours, hover states, sliders, scrollbar and button hints). The game pauses while it is open; the
  radio keeps playing live (0.3.32): when a song ends, the next one starts on time, and the station is not behind
  after you close the menu (on a song you tuned into mid-way this needs CPModCore). At the top: what plays (receiver, station, track, with the game's equaliser bars), **PLAY /
  STOP** (turns the car radio or the Radioport on and off, resuming the last station) and **NEXT TRACK**. Below: the
  **track bar** (elapsed / total time; click or drag to jump within the song; on the game's songs it needs the
  optional native plugin, on RadioExt songs the RadioExt bridge, see Requirements and Compatibility), the **mode**
  selector and a **volume** slider for the game's own radio volume (see Settings). Then one row per station (click to
  open its tracks, the **weight** from 0 to 10 as a level meter, TUNE to switch to it) and one row per track (click the
  title to play it now; one state button per track, click to cycle ON > VIP > OFF). The weight is a station's share in
  cross-station shuffle only (0 = never picked). The meter (0.3.19) has ten bars, rising and going from green through
  yellow to red; the number of lit bars is the weight, also shown as a number in the middle of the box (0.3.20: a box
  like TUNE's, right next to it). Press on the bars to set the weight there and drag left or right to slide it, like
  the volume slider; it stays at the last value when you let go. **Left / Right** change the control under the mouse
  pointer (0.3.20): a station's weight, a track's state, the mode, or the volume when the pointer is on nothing else;
  one step per key press. A line at the bottom explains the control under
  the cursor. Widgets are built once and updated only where something changed, so the open menu costs next to
  nothing. Mouse, mouse wheel, keyboard and controller.
- **Between songs**, three switches, all on by default: *News*, *Ads and jingles*, *DJ talk*. Turning one off mutes
  it in memory; turning it back on restores it without a restart. Nothing is written to game files.
- **What played between songs** (0.3.4): a line at the bottom of the menu counts the jingles, news and DJ talk heard
  in this session, with how long ago the last one was, for example `This session:  Jingles 3 (2 min ago)  |  News 1
  (14 min ago)  |  DJ talk 0`. With the optional native plugin, jingles are seen directly in the sound
  engine; otherwise a short pause between songs on a station with jingles counts as a jingle and a longer one as news
  or DJ talk (by the station's host). The debug log writes one line per segment with its length.
- **Jingles between songs** (0.3.10): with **Jingle every N songs** (default 3), NEXT, the radio key and the
  Choombox modes play a random one of the station's jingles about every N songs before the next song; jingles the
  station plays on its own count too. Since 0.3.28 jingles are not listed in the menu by default and are never
  picked as songs in any mode (0.3.10 to 0.3.27 listed them as tracks; an OFF set there kept them from ever playing).
- **Show jingles in the list** (0.3.29, Advanced, off by default): lists each station's jingles in the menu again,
  once each: click to play, ON / VIP / OFF, Ctrl + drag to any place in the station. In Order mode a jingle that is
  not OFF plays at its place and Jingle every N songs adds none; in the other modes Jingle every N songs picks a random
  jingle that is not OFF. Off: jingles are hidden and play at random as above; their states and places stay saved
  and come back when you turn the option on again.
  News and DJ talk play where the game puts them, at the end of a song that ran to its end; see the next point for
  NEXT.
- **News and DJ talk on NEXT** (0.3.13, needs the native plugin CPModCore): the game queues a news or DJ talk block on a
  station and plays it only when a song ends by itself, so a listener who skips never hears one. With **News and DJ
  talk on NEXT** on (default), NEXT plays a waiting block first: the song stops, the block plays, then the station
  picks its next song (never the song that was cut). The menu's status line says when a block is waiting ("News or
  DJ talk due: NEXT plays it") or on air. While a block plays, the station takes no song requests, and during one of
  its own jingles it drops them; with the plugin Choombox then sends none and says so instead of skipping silently.
  With Live radio in Cross-station shuffle NEXT changes the station; a waiting block then plays at the song's end.
- **Show waiting news and DJ talk** (0.3.34, on by default, needs CPModCore): a short message when a news or DJ talk
  block waits on the station you hear ("... news or DJ talk waiting, NEXT plays it", or "... plays after this song").
  Once per block, about 3 seconds after tuning in at the earliest, so changing stations quickly shows none. During
  scenes (Respect scenes) and while the menu is open it is held back and comes afterwards if the block still waits.
- **How often the game plays segments** (from the 2.51 radio data, see DESIGN.md): news-type blocks about every 12
  minutes of real time on stations with Stanley as host, Maximum Mike (Att Rock) and Ash (Growl FM) about every 12 and
  10 minutes while their station plays, each waiting for the current song to end. How often jingles play is decided
  inside the game's engine and is not in the data; the status line measures it.
- **Runtime catalog:** stations come from the game's radio dial list, tracks from the game's audio metadata. Quest
  songs that a quest unlocks (Kerry's songs on Body Heat Radio) are only used after the game has played them itself.
- Respects **streamer mode** (tracks the game marks as not streaming-friendly are never picked) and, optionally,
  **scenes** (no automatic song changes during scenes and quest locks).
- **RadioExt stations** (0.3.17): custom stations of RadioExt are listed after the game's stations in the menu and
  can be tuned from there. With Cyber Engine Tweaks (0.3.18) their songs work like the game's: NEXT, ON / VIP / OFF,
  the modes, station weights and, since 0.3.19, the track bar (see Compatibility).

## Requirements

| What | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 and 2.50 | Tested on 2.51 and 2.50 (see Game versions) |
| RED4ext | 1.32.0 | Needed by Codeware and Mod Settings |
| redscript | 0.5.32 (not 1.0.x yet: Codeware and Mod Settings fail there) | Script compiler (github.com/jac3km4/redscript, Nexus 1511) |
| Codeware | 1.22.0 | **Required.** Resource access, game callbacks, the menu popup |
| Mod Settings | 0.2.39 | Settings page and the stored playlist (text settings need 0.2.38 or newer). Needs ArchiveXL 1.29.0+ |
| [CPModCore](https://www.nexusmods.com/cyberpunk2077/mods/41468) | 0.3.0 (Live radio: 0.3.2) | **Optional.** This project's native plugin, a separate mod (`red4ext/plugins/CPModCore/`; up to 0.2.7 it was BreachSolverNative, part of breach-solver). Adds the track bar (position, length, seek) for the game's songs, exact jingle detection for the status line, news and DJ talk on NEXT (game 2.51, and 2.50 with CPModCore 0.3.1+), and the log file. Without it the track bar is hidden on the game's songs and NEXT always skips |
| [Cyber Engine Tweaks](https://www.nexusmods.com/cyberpunk2077/mods/107) + [RadioExt](https://www.nexusmods.com/cyberpunk2077/mods/4591) | CET 1.39.0, RadioExt 2.93 | **Optional, both together** (RadioExt needs CET anyway). Choombox's bridge script (`bin/x64/plugins/cyber_engine_tweaks/mods/choombox_bridge/`) then lets Choombox control RadioExt's stations (see Compatibility). Without them the script never runs or does nothing |

TweakXL is not needed, and Cyber Engine Tweaks only for the RadioExt bridge: Choombox shows no CET window. Without Mod
Settings the defaults apply and menu changes last only until the game is closed.

## Compatibility

- **RadioExt** (custom radio stations, [Nexus 4591](https://www.nexusmods.com/cyberpunk2077/mods/4591), needs Cyber
  Engine Tweaks and RED4ext) and the stations made for it work alongside Choombox (0.3.17, built from RadioExt's
  public behaviour, not yet in the game). Choombox does not need it.
  - **With the bridge** (0.3.18; Cyber Engine Tweaks is installed, as RadioExt needs it, and "Control RadioExt
    stations" is on, the default): Choombox ships a small CET script, `choombox_bridge`, with no window and no keys.
    It connects Choombox to RadioExt, and RadioExt's stations then work like the game's:
    - The menu lists each RadioExt station with its songs (marked "RADIOEXT" after the station name), with ON / VIP
      / OFF per song, a station weight and TUNE; clicking a song plays it. The now-playing line shows the song.
    - **Track bar** (0.3.19): shows where the RadioExt song is and its length; click or drag to jump within it.
      RadioExt counts a song's position in whole seconds, so the bar moves in 1 s steps and a jump lands on a full
      second. RadioExt restarts the song at the new position (a short fade-in, as when you tune in mid-song); right
      after a song change or another jump it waits about a second (RadioExt starts at most one song per second). A
      jump into the last 3 s goes to the next song, as on the game's stations. No native plugin needed.
    - NEXT (double tap, NEXT TRACK) skips by the current mode. In Vanilla mode RadioExt picks the songs, OFF songs
      never start and VIP songs come more often; station shuffle picks every song by weight; cross-station shuffle
      picks over the game's and RadioExt's stations (station weight x song weight) and switches station at the end
      of the song; Order (0.3.27) plays the station's songs in your order (Ctrl + drag in the menu works on
      RadioExt songs too; their default order is the one RadioExt reports).
    - TUNE switches directly, in a vehicle too. A song or station switch can take about a second (RadioExt starts
      at most one song per second).
    - **Volume** (0.3.32): a change of the radio volume (Choombox's volume bar, Settings > Audio or anything else)
      reaches the RadioExt song that plays at once. RadioExt alone reads it only when a song starts (or from the
      game's own radio menu, which Choombox replaces).
    - Web-stream stations of RadioExt have no song list: they are tuned only, as without the bridge.
    - Jingles and the news / DJ talk switches stay game-only (RadioExt stations have none). Song states and RadioExt station
      weights are saved in the same playlist code as the rest.
    - **How it works and its limit:** RadioExt has no interface for other mods, so the bridge reads and changes
      RadioExt's internal station state (built against RadioExt 2.93). Every access is checked; if a RadioExt update
      changes those internals, the bridge turns itself off for the game run (one line in the CET console) and
      RadioExt works as without Choombox.
  - **Without the bridge** (no CET, the setting off, or RadioExt changed): its stations appear at the end of the
    menu's station list, marked "OTHER MOD", with TUNE. On foot TUNE switches the Radioport to the station; in a
    vehicle the menu closes and the game's own station list opens, where you pick it. While one of them plays,
    Choombox changes nothing: RadioExt picks the songs, NEXT shows a message instead of skipping, the track bar is
    hidden, and the modes, ON / VIP / OFF, weights, jingles and the news / DJ talk switches apply only to the game's
    stations. Cross-station shuffle never switches to them.
  - Either way, tap (radio on / off) and PLAY / STOP work for them; PLAY resumes the last one. TUNE on a game station
    or a track switches away from them.
- **Other radio-song mods** (RadioXL, Skip Radio Song, Better Vehicle Radio, Improved Radio (Continued)) conflict: use
  only one.
  - **RadioXL** 0.11.0 to 1.1.0 can freeze the game when a station's song list grows, which Choombox's jingles did up to
    0.3.33 (issue #185, found in the source, not reproduced). Update RadioXL to 1.2.0 or newer. Since 0.3.35 Choombox
    leaves the song lists alone when RadioXL is installed: "Jingle every N songs", "Show jingles in the list" and "Hide
    OFF tracks" then do nothing.
- Archive mods that replace the radio news (`radio_content.questphase`) still work; the news switches then act on
  their version.

## Game versions

Works on game **2.51** and **2.50** from the same file (tested on both).

For 2.50 use the older framework versions that match that game version (the minimums in the table above are for 2.51):

- Required: RED4ext 1.31.1, redscript 0.5.32, Codeware 1.21.6, Mod Settings 0.2.38.
- Optional: CPModCore 0.3.1, Cyber Engine Tweaks 1.38.1 + RadioExt 2.92.
- No feature differences, provided CPModCore 0.3.1 or newer is used for the track bar and NEXT news/DJ talk.

## Install

1. Install RED4ext, redscript, Codeware, ArchiveXL and Mod Settings.
2. Copy the mod's `r6` and `bin` folders into the game folder, so the scripts end up in
   `<game folder>/r6/scripts/Choombox/` and the optional RadioExt bridge in
   `<game folder>/bin/x64/plugins/cyber_engine_tweaks/mods/choombox_bridge/` (it does nothing without Cyber Engine
   Tweaks and RadioExt; leaving out `bin` is fine). With Vortex, use "install from file" on a release zip instead.

   **Upgrading from 0.3.5 or older by hand:** delete `<game folder>/r6/input/choombox.xml` (the old F7 / F8 keys;
   Vortex removes it itself).
3. Remove other mods that change radio songs: Skip Radio Song, Better Vehicle Radio, Improved Radio (Continued),
   RadioXL. Archive mods that replace the radio news (`radio_content.questphase`) still work, but Choombox's news
   switches then act on their version.
4. Start the game, open Mods > Choombox in the main or pause menu, then hold the game's radio key in the game (Z on
   foot and R in vehicles by default).

## Uninstall

Delete `r6/scripts/Choombox/` and `bin/x64/plugins/cyber_engine_tweaks/mods/choombox_bridge/` (and
`r6/input/choombox.xml` if an old version left it). Choombox writes nothing into saves and changes no game files: the radio is vanilla on
the next start. Your playlist stays in Mod Settings' own file (`red4ext/plugins/mod_settings/user.ini`, section of
Choombox) until you remove it there.

## Settings

In the main or pause menu: Mods > Choombox.

**Show advanced settings** (last category, Advanced; default off) lists the options marked *(advanced)* below: fine-tuning values, timings, rarely needed fixes and the debug log. They appear in their own categories at once. Hidden options keep their values and keep working.

| Category | Setting | Default | Meaning |
| --- | --- | --- | --- |
| General | Enabled | on | Off: Choombox does nothing; muted segments come back |
| General | Mode | Vanilla | Vanilla / Station shuffle / Cross-station shuffle / Order (see Features) |
| General | Live radio | off | On: stations go on without you and tuning in joins them mid-song (needs CPModCore 0.3.2, see Features), and Cross-station shuffle draws a station by its weight instead of a song: song weights and VIP do not apply, OFF songs are avoided (0.3.33, see Features) |
| General | VIP weight (advanced) | 4 | 2 to 10: how much more often a VIP track is picked |
| General | No-repeat window (advanced) | 5 | 0 to 20: the last N tracks are never picked (capped at candidates - 1) |
| General | Respect scenes (advanced) | on | No automatic song changes during scenes and quest locks (skip and menu still work) |
| General | Show song on skip | on | Short message with station and title after a skip or a menu pick |
| General | Pause the game in the menu | on | On: the game stands still while the Choombox menu is open (the game's stations still move on to the next song on time, 0.3.32). Off: the game and its radio keep running, like the game's own radio menu without slow motion (0.3.32) |
| Between songs | News | on | Stanley's news, weather and time checks, N54, WNS and business news |
| Between songs | Ads and jingles | on | The short spots stations play between songs (idents and jingles) |
| Between songs | DJ talk | on | Host talk: Stanley's chatter, Maximum Mike, Ash (Growl FM) |
| Between songs | Jingle every N songs (advanced) | 3 | 0 to 10. With Ads and jingles on: NEXT, the radio key and the Choombox modes play a random one of the station's jingles about every N songs (one more or less at random); 0 = never, and the game's station lists stay untouched (0.3.10; random since 0.3.28) |
| Between songs | News and DJ talk on NEXT (advanced) | on | When a news or DJ talk block waits for the end of the song, NEXT plays it first (song stops, block plays, the station picks the next song). Only for blocks that would be heard: on Stanley's stations News and DJ talk must both be on, on Att Rock and Growl FM DJ talk. Needs CPModCore (0.3.13) |
| Between songs | Show waiting news and DJ talk | on | Short message, once per block, when a news or DJ talk block that would be heard waits on the station you hear. Not in scenes while Respect scenes is on. Needs CPModCore (0.3.34) |
| Radio key | Radio key gestures | on | Tap and double tap: radio on / off and next song (see the next row). Hold: Choombox menu. Off: the vanilla key |
| Radio key | Swap tap and double tap (advanced) | off | Off: tap = radio on / off, double tap = next song. On: tap = next song, double tap = radio on / off. Next song with the radio off turns it on (0.3.10; 0.3.9 called it "Tap turns the radio on/off", with the opposite sense) |
| Radio key | Double tap window (seconds) (advanced) | 0.3 | 0.15 to 0.6: how soon the second tap must follow; a single tap acts after this time |
| Radio key | Hold time (seconds) (advanced) | 0.5 | 0.3 to 1.5: fallback only; the menu opens with the game's own hold (0.3 s) |
| Radio key | Hold opens Choombox (gestures off) | on | Only with the gestures off: holding the key opens the Choombox menu instead of the game's station list. Both off: fully vanilla key, no way to open the Choombox menu |
| Playlist | Track states 1 to 5 | empty | Written by the menu (see below; 4 and 5 since 0.3.27) |
| Advanced | Show advanced settings | off | Shows the options marked (advanced) on this page |
| Advanced | Debug log (advanced) | off | Verbose log for bug reports and the first in-game tests |
| Advanced | Hide OFF tracks (experimental) (advanced) | off | Also removes OFF tracks from the game's own station lists, so the game should never start them. Untested |
| Advanced | Show jingles in the list (advanced) | off | Lists the jingles in the menu with ON / VIP / OFF and a place in the order (Ctrl + drag); in Order mode they play at their place. Off: hidden, played at random every N songs; their states and places stay saved (0.3.29) |
| Advanced | Control RadioExt stations (advanced) | on | Only with Cyber Engine Tweaks and RadioExt: Choombox's NEXT, ON / VIP / OFF, modes and weights work on RadioExt's stations (0.3.18). Off: RadioExt picks its own songs |

**The playlist code.** Track states, station weights and the song order are edited in the menu and stored in the
five "Track states" text fields, so they are global (all saves, new games). Only changes from the defaults are
stored, for example `52818v,52817o,s3=8`: track 52818 is VIP, 52817 is OFF, station 3 has weight 8. RadioExt songs
(0.3.18) use the same form with a long number made from the song's file path; a RadioExt station's weight is stored
as `r<number>=<weight>`. The song order (0.3.27) is stored as moves: `m52818@52817` puts track 52818 right after
52817 (`m52818@` = at the top); moves in a row share one entry (`m3.2@4`). Only songs that left the game's order are
stored. Copy the fields to back up a playlist; clear all five (or press Defaults on the page) to reset. Entries for
tracks a patch removed are kept, so they come back with the track. Playlists from older versions load unchanged
(no order stored = the game's order).

**Radio volume.** The menu's volume bar is not a Choombox setting: it changes the game's own setting, the same one
as Settings > Audio and the game's radio menu. In a vehicle (also the metro) it is *Car radio volume*
(`/audio/volume` `CarRadioVolume`), on foot *Radioport volume* (`/audio/volume` `RadioportVolume`); 0 to 100 % in
steps of 5. The menu shows which one it changes. Press on the bar and drag: it keeps following the mouse until
you release the button, even outside the bar (far left = 0 %, far right = 100 %). A change is applied at once, also to
the song that plays (a RadioExt song through the RadioExt bridge, 0.3.32; without it from RadioExt's next song); the game's settings file is saved
half a second after you release the bar (not while dragging), unless another game setting is waiting for a
confirmation in the settings menu.

## Radio key and menu

| Key | Where | Action |
| --- | --- | --- |
| Radio key, tap | on foot (Radioport), in vehicles | Radio on / off (on: the last station). With "Swap tap and double tap" on: next track |
| Radio key, double tap | on foot, in vehicles | Next track by the current mode (cuts a running announcement; radio off: turns it on). With "Swap tap and double tap" on: radio on / off |
| Radio key, hold | on foot, in vehicles | Open the menu (also with the radio off: PLAY, TUNE or a track starts it) |
| Radio key, gestures off | on foot, in vehicles | Vanilla tap (radio on/off, or next station with the game's cycling option); hold opens the Choombox menu or, with that setting off, the game's radio menu |
| Click PLAY / STOP | menu | Radio on (last station) / off |
| Click News / Ads & jingles / DJ talk | menu header | Switch that segment type on or off at once (saved to Mod Settings after the menu closes) |
| Click or drag the volume slider, < / > | menu | Radio volume (car radio or Radioport, the game's own setting) |
| Click or drag the track bar | menu | Jump within the playing song (game songs with the native plugin, RadioExt songs with the bridge) |
| Click or drag a station's level meter | menu | Station weight 0-10 (number of lit bars) |
| < / > or click on the mode | menu | Vanilla / station shuffle / cross-station shuffle / order |
| Ctrl + press on a song title, drag, release | menu | Move the song within its station (0.3.27); release outside its station's songs cancels |
| Esc / B | menu | Close (the playlist is saved on close) |
| Up / Down, mouse wheel | menu | Move the selection / scroll |
| Left / Right | menu | The control under the mouse pointer: track state (back / forward), station weight - / +, mode; on nothing else: volume (0.3.20) |
| Press and drag a station's weight bars | menu | Station weight 0-10, like a slider (0.3.20; 0.3.21: follows the mouse pointer on wide screens) |
| Enter / A, click | menu | Station: expand or collapse. Track: play now |

## Known limits

- **0.2.x / 0.3.0 not yet tested in the game.** The radio-key menu, PLAY / STOP, the volume slider, the 0.3.0 menu
  look and the track bar are built against the 2.51 scripts and compile, but have not been seen working in the game
  yet. The debug log names each step ("menu opened (radio key)", "menu: stop / play", "volume: ...", "track bar:
  ...", "seek ...").
- **Radio key replacement and other radio-menu mods:** a mod that adds to the game's radio menu (for example RadioXL's
  tabs) is not shown while the replacement is on; turn the setting off to get the game's menu back.
- **Song forcing** uses the game's `RequestSongOnRadioStation`, which vanilla scripts never call. Its behaviour is
  known only from another mod's author. If a forced song does not start, the debug log says so ("verify: NOT
  playing").
- **Replacements are audible for a moment:** when the game starts a song Choombox replaces (OFF track, shuffle
  modes), up to a quarter of a second of it can be heard. The experimental "Hide OFF tracks" option is meant to avoid
  this for OFF tracks.
- **Ads:** the 2.51 radio data has no separate ad segments (all 672 announcement events are news, host talk or one
  quest bit). The "Ads and jingles" switch therefore mutes the stations' short between-song spots; ad segments a
  later patch adds by name are covered too.
- **Jingles between songs (0.3.10) are untested in the game.** The game plays a requested song only if it is in the
  station's track list, so Choombox adds the jingles to those lists in memory while "Jingle every N songs" is above 0
  (hidden from the menu since 0.3.28 unless "Show jingles in the list" is on).
  The game may then also pick a jingle by itself instead of a song; Choombox replaces it with a song unless a jingle
  is due. What the car radio's song pop-up shows during a jingle is not known yet. News and DJ talk cannot be
  requested (they are scenes run by the game's quest system, not sound events); 0.3.13 starts a block the game has
  already queued instead.
- **News and DJ talk on NEXT (0.3.13) is untested in the game.** It works only when the game has queued a block on
  the station (about every 10 to 12 minutes per host while a station with that host plays); otherwise NEXT skips as
  before. It needs the native plugin CPModCore, whose station hook runs on game 2.51 (exe 3.0.88.65183) and, since
  CPModCore 0.3.1, 2.50 (exe 3.0.88.46235), and turns itself off on any other build.
- **Radio key gestures (0.3.6) are untested in the game.** A single tap waits for the double tap window (0.3 s by
  default) before it acts. While the Choombox menu is open the key may not reach the game (the menu has its own
  NEXT TRACK and PLAY / STOP).
- **Segment counts are inferred.** The receivers report "no track" between songs; which segment played is inferred
  from its length and the station's host, except jingles, which the native plugin sees directly. Whether news and DJ
  talk show up as such a pause at all (or play over a song) is not yet confirmed in the game.
- **Segments and edits in memory:** whether the game picks up muted segments and jingles at once or only for the
  next segment is not known yet. A segment the station already queued before the switch went off may still play.
  Quest scenes on the radio are never muted, and neither is Kurt Hansen (Phantom Liberty): his broadcasts go to a
  station that is not on the dial, and some of them are quest alerts.
- **News and DJ talk up to 0.3.6 muted nothing** (the radio quest data was never picked up). 0.3.7 also asks the
  game's resource cache for it and logs where it came from (`segments: radio questphase captured (...)`).
- **Track bar only with the native plugin.** The game's scripts cannot read or set a song's position; the optional
  plugin CPModCore asks the sound engine (Wwise) directly. Without it, or on a game version its
  addresses do not cover, the bar is hidden. The bar knows a song only if it started after the mod registered the
  radio tracks (a few seconds after loading a save): a song already playing at load shows "0:00" with the knob at the start (not usable) until the
  next song. Seeking only moves the sound; the station keeps its own clock [inferred from the 0.3.0 test log: after a seek
  to the end, the station kept reporting the song for minutes], so a seek far forward may leave a silence until the
  station's next song. The debug log tells (`seek: ...`). 0.3.6: a length the sound engine reported once for a song
  is reused; a grey bar says in its description whether the position or the length is missing. 0.3.11: a seek in the last 3 s of a song, and a seek whose sound ends while the station still reports the song, go to the next song (the station's own clock would jump back). 0.3.10: lengths come
  from the game's sound data when the sound engine reports none (26 songs never report one), so only a missing
  position leaves the bar at 0:00. 0.3.12: the bar is never grey; while the position or length is not known it reads
  0:00 and a press does nothing.
- **Cross-station shuffle** visibly changes the station on the dial.
- **Live radio (0.3.33) is new and only partly tested** (see Test status). With CPModCore 0.3.2 the log line `live radio: CPRadioLive ...
  ready` shows that the stations go on unheard. A song a quest asked for is not ended while nobody hears it. With an
  older CPModCore the first fraction of a second of a new song can be heard before Choombox jumps to its middle, the
  station's own clock does not follow a jump (a world radio on that station can play the rest of the song again after
  you hop away), and an OFF song can be heard for a moment before the next hop.
- **Radios in the world** play the same song at the same place as your radio on the same station: the game has one
  sound per station for all receivers (from the game's code and a log, not checked by ear). RadioExt's stations do the
  same for its world radios, to within about a second.
- **Order (0.3.27) is untested in the game.** At a song's end the game starts its own pick and Choombox replaces it
  with the next song in your order, so a moment of the game's pick can be heard (as in the shuffle modes). Tuning in
  lands mid-song on whatever the station plays; the order goes on from that song. With no song playable on the
  station (all OFF) radio on does nothing in Order, and at a song's end the game's own pick plays on. Whether the
  pointer shows the game's hand while dragging (the world map's "Pan" pointer) is not seen yet; if not, the normal
  pointer stays and dragging still works.
- **The menu** closes with Esc / B (the radio key does not close it).
- **Quest-unlocked songs** (Kerry's songs) are used only after the game has played one of them itself since the game
  was started.
- **Other radio mods** that force songs (RadioXL, Skip Radio Song, Improved Radio, Better Vehicle Radio) conflict.
  Only RadioXL can be detected (a line in the log).
- **RadioExt track bar (0.3.19) is untested in the game.** It reads RadioExt's song clock (`tick`, whole seconds)
  and restarts the song at the new second the way RadioExt itself tunes in mid-song. Whether RadioExt's clock keeps
  running while the Choombox menu is open is not known yet; if not, the bar stands still until the menu closes.
- **The RadioExt bridge (0.3.18) is untested in the game.** It is built from RadioExt 2.93's source and depends on
  its internals (see Compatibility). Without the bridge, RadioExt songs cannot be steered from redscript at all.
  With the debug log on, Choombox logs the bridge's state at session start and every RadioExt song it sees
  ("RadioExt natural: ...", "RadioExt plan ...", "RadioExt play ...").
- **RadioExt (0.3.17) is untested in the game.** Built from RadioExt's public behaviour. Choombox recognises its
  stations by their dial numbers (from the game's station count up) and, in a vehicle, by the station number RadioExt
  reports while the game's own receiver is off. A RadioExt station plays with RadioExt's own sound engine, which reads
  the game's radio volume only when a song starts; with the bridge (0.3.32) a volume change reaches the song that
  plays within a fraction of a second, without the bridge only from RadioExt's next song. The debug log
  names every RadioExt station at session start and says when one plays ("other mod's station: ...").

## Troubleshooting

- Compile errors at startup: see the redscript log in the game folder (`r6/logs/`, file names start with `redscript`).
- The radio key does nothing new: check Mods > Choombox > Radio key gestures and Enabled; the gestures start once
  the radio data is loaded (a few seconds after loading a save). The debug log writes every press (`radio key
  pressed ...`).
- **Debug log file:** turn on Debug log in Mod Settings. With the optional native plugin [CPModCore](../cpmodcore/) installed, the mod appends one line per event to `<game folder>/red4ext/logs/CPModCore/choombox.log` (with date and time; each line is written at once, so the last lines before a crash survive; above about 1 MB the file is moved to `choombox.old.log`). Without it, the optional frameworks Red File System (RED4ext plugin, MIT, github.com/Cyberpunk2077-Mods/RedFileSystem) and Codeware write `<game folder>/r6/storages/Choombox/debug.log` (above about 1 MB moved to `debug.old.log` on the next start); without those, the lines only go to the game's `FTLog` native, which is not written to any file on 2.51 (nothing to find in `r6/logs/`). Each line also carries `[t=seconds]`, the engine time since the game started. Attach the file to bug reports.

## Test status

Version 0.3.35 (unreleased).

- **Not seen in game** (0.3.35): the RadioXL freeze and its fix (issue #185).
- **Not seen in game** (0.3.34): the message for a waiting news or DJ talk block and the `talk:` debug lines (issue
  #181).

- **Tested in game on 2.50** (0.3.33 with CPModCore 0.3.2, owner, 2026-12-20): Live radio: stations go on unheard, tuning
  in lands mid-song, a radio in the world is in sync with the player's radio (issue #156).
- **Not seen in game** (0.3.33): Live radio: hops by station, OFF stations passed over, RadioExt stations in the hop.

- **Tested in game on 2.50** (0.3.32, owner, 2026-12-19): a volume change applies at once to a RadioExt song that plays
  (bridge) (issue #150), and the volume bar works at once on a game station; live radio while the menu is open: a game
  station's song ended during the menu and the next one started on time (issue #151; no catch-up line showed, so the
  station moved on by itself).
- **Not reported as tested** (0.3.32): "Pause the game in the menu" off (game keeps running in the menu); the `audio:`
  debug line; live radio for RadioExt stations while the menu is open.

- **Not seen in game** (0.3.31): live preview while dragging a song (copy under the pointer, the other songs make
  room) (issue #131).

- **Not seen in game** (0.3.29): "Show jingles in the list" (jingle rows, states, Ctrl + drag, jingles at their place
  in Order mode; off: states and places kept but ignored) (issue #129).

- **Not seen in game** (0.3.28): jingles no longer listed in the menu, a random jingle every N songs whatever an
  older version saved for them (issue #128).

- **Not seen in game** (0.3.27): Ctrl + drag to reorder songs, the ORDER mode, the hand cursor while dragging, the
  order in the playlist code and its reset with Defaults (issue #127).

- **Not seen in game** (0.3.26): STOP cancels queued RadioExt requests from the bridge (issue #124).

- **Not seen in game** (0.3.25): NEXT with one playable song restarts it (with the song toast); with none it shows
  "nothing to skip to" (issue #123).

- **Not seen in game** (0.3.24): Cross-station shuffle, nothing playable (all weights 0): radio on does nothing
  (issue #116).

- **Not seen in game** (0.3.23): in Cross-station shuffle, radio on (tap, PLAY) with no remembered station or one of
  weight 0 starts with a weighted draw (issue #122).

- **Not seen in game** (0.3.22): a drag's release clicks nothing; clicks need press and release on the same control
  (issue #120); slider presses mapped without the side-bar guess (issue #121); drawn arrow outlines (issue #114).

- **Not seen in game** (0.3.21): weight drag on a 21:9 screen, WEIGHT header, page range over TUNE, right-aligned
  counts, RADIOEXT on the name's baseline (issue #119).

- **Not seen in game** (0.3.20): weight box like TUNE, dragging the weight bars, Left / Right on the control under the
  mouse pointer with one step, RADIOEXT after the station name (issue #117); the track bar knob on a second seek
  (issue #118).

- **Not seen in game** (0.3.19): the level meter for station weights, the RadioExt row text, the clean arrows, the
  slider line around the knob (issues #111, #113, #114, #115) and the track bar on RadioExt songs (issue #112).

- **Not seen in game** (0.3.18): the RadioExt bridge (CET): song list, NEXT, ON / VIP / OFF, modes, weights and TUNE on
  RadioExt stations (issue #110).

- **Not seen in game** (0.3.17): RadioExt stations in the menu, TUNE (on foot and through the game's station list in
  a vehicle), NEXT / tap / PLAY / STOP while one plays (issue #109).

- **Not seen in game** (0.3.16): the "Show advanced settings" switch and the options behind it (issue #106).
- **Tested in game** (0.1.x, 2.51 + Phantom Liberty): menu, track switching, skip.
- **Tested in game** (main-menu self-test): the native seek.
- **Not yet tested** (0.2.x): radio-key menu, PLAY / STOP, volume with mouse capture.
- **Not yet tested** (0.3.0): menu look and track bar.
- **Not yet tested** (0.3.6 / 0.3.7): radio key gestures, News / DJ talk fix.
- **Not yet tested** (0.3.10 / 0.3.13): jingles as tracks, song-length table, news and DJ talk on NEXT.
- **Not yet tested** (0.3.15): the save after the radio menu waits until V stands still.
- Built and compile-checked against the game's 2.51 scripts and radio data (with Phantom Liberty).

Full history: [CHANGELOG.md](CHANGELOG.md).

## Credits

- Prior art (approach only, no code or assets used; see DESIGN.md): Skip Radio Song, Better Vehicle Radio, Improved
  Radio (Continued), RadioXL (MIT; read for mechanics only), Radio Hosts (DJs) Fix.
- RadioExt by keanuWheeze: read for its mechanics only, to work alongside it and to drive it through the optional
  bridge (no code or assets used).
- redscript by jac3km4; RED4ext by WopsS; Codeware and ArchiveXL by psiberx; Mod Settings by jackhumbert.

## For developers

- `tests/choombox_ref.py` mirrors the pure logic in `r6/scripts/Choombox/` (`Selector.reds`, `Codec.reds`,
  `CBXExtLogic` in `Bridge.reds`, `CBXLiveLogic` in `Live.reds`, `CBXMenuLogic` (row layout, level meter, slider line) in `Menu.reds`, the
  segment classification and the between-songs status in `Segments.reds`, the volume, track bar and radio-key logic in `RadioControl.reds`). Run the tests from the repository root:
  `python -I -m unittest discover -s mods/choombox/tests`.
- Design, decisions and implementation notes: [DESIGN.md](DESIGN.md).

## Images

<table>
  <tr>
    <td><img src="images/choombox-radio-menu.jpg" alt="In-game menu: a floating radio control panel with station list, volume and mode controls over a rainy neon street" width="400"></td>
    <td><img src="images/choombox-shuffle-stations.jpg" alt="Cross-station shuffle: radio towers across a skyline linked to a shuffle symbol" width="400"></td>
  </tr>
  <tr>
    <td><img src="images/choombox-mute-talk.jpg" alt="Mute news and DJ talk: a speaker with a microphone and a crossed-out speech bubble" width="400"></td>
  </tr>
</table>

Illustrations (AI-generated), not in-game screenshots.

## License

AGPL-3.0-or-later (see the repository's `LICENSE`).
