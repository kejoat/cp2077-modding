<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# choombox: design

Status: v0.3.13 implemented (compile-checked against 2.51; 0.1.x and parts of 0.3.x tested in the game, see the
CHANGELOG); see "Implementation notes" at the end. Research date: 2026-12. Scripts were checked against the
2.51 bundle (`final.redscripts` decompiled with redscript-cli 1.0.5). Audio data comes from the 2.51 archives
(`cooked_metadata.audio_metadata`, `radio_content.questphase`, serialized with WolvenKit.CLI 9.1.1). TweakDB facts come
from the REDmod tweak sources shipped with the game. **[unverified]** = not confirmed in game or data;
**[RadioXL]** = measured by the RadioXL author (MIT, github spuddeh/cp2077-radio-xl), not by us.

Goal (issue #14): one radio manager that replaces Better Vehicle Radio, Skip Radio Song and similar mods. It works in
vehicles and on foot (Radioport), has settings in Mod Settings, a native-looking in-game menu (on / VIP / off per
track), weighted shuffle modes and a skip key, and reads every station and track from game data at runtime.

## 1. Verified vanilla mechanics

### 1.1 Stations

- The dial (15 stations + "No station") is the `RadioStation` TweakDB package: `index` (UI order 0-14), `displayName`
  (LocKey), `icon`. Script: `RadioStation_Record.DisplayName()/Icon()/Index()`. No track data in TweakDB.
- The vanilla popup builds its list with `VehiclesManagerDataHelper.GetRadioStations(player)` (a list CDPR maintains
  per patch; 2.51 includes `RadioStation.HKGN`). UI index ↔ engine enum: `RadioStationDataProvider`
  (`GetRadioStationByUIIndex`, `GetStationNameByIndex(i, isUI)`, `GetStationName(ERadioStationList)`).
- `ERadioStationList` has 15 values (0 AGGRO_INDUSTRIAL ... 14 EDGE_RUNNERS). In 2.51 UI index 10 is HKGN and maps
  to enum 14, audio station `radio_station_15_edgerunners`.
- The audio identity of a station is a CName such as `radio_station_01_att_rock`; every receiver and `AudioSystem`
  uses it.

### 1.2 Tracks (audio metadata, not TweakDB)

- `base\sound\metadata\cooked_metadata.audio_metadata` (`audioCookedMetadataResource.entries`) holds:
  - 18 `audioRadioStationMetadata` (`name`, `tracks: [CName]` = track events, `blips` = station idents,
    `speaker` = Stanley / MaximumMike / Ash / Kurtz / PoliceDispatch);
  - one `audioRadioTracksMetadata` with 201 `audioRadioTrack` (`trackEventName`, `localizationKey`,
    `primaryLocKey: Uint64`, `isStreamingFriendly`; 52 tracks are flagged not streaming-friendly);
  - one `audioRadioStationMetadataMap` (the station roster incl. `radio_station_police`, `radio_station_kurtz`).
- `ep1\...\cooked_metadata.audio_metadata` (Phantom Liberty) adds no stations or tracks: PL-era songs live in the base
  file since 2.0. It only adds 8 venue playlists (`audioPlaylistMetadata`, e.g. stadium, clubs).
- The engine reports the playing track as a CName built from `primaryLocKey`: `GetLocalizedTextByKey(name)` gives the
  title (`VehicleSummonWidgetGameController.TryShowVehicleRadioNotification`). Matching back to a track uses that key.
- Quest variant: `radio_station_05_pop_completed_sq017` = Body Heat + 2 Kerry/Us Cracks songs
  (`mus_radio_05_pop_user_friendly`, `..._off_the_leash`). The unlock fact `sq017_enable_kerry_usc_radio_songs` comes
  from RadioXL **[unverified]**.

### 1.3 Playback and receivers

- **Vehicle radio:** `VehicleObject.ToggleRadioReceiver`, `SetRadioReceiverStation(enumIndex)`,
  `NextRadioReceiverStation`, `IsRadioReceiverActive`, `GetCurrentRadioIndex`, `GetRadioReceiverStationName`,
  `GetRadioReceiverTrackName`. `VehicleComponent.OnVehicleRadioEvent` handles toggle/station events. A native
  `VehicleRadioSongChanged` UI event drives the song notification.
- **Radioport** (`PocketRadio`, owned by `PlayerPuppet`; it came with patch 2.1 per prior-art changelogs, not 2.0): it
  plays through the audio switch `radio_port_station` = station name on `pocket_radio_emitter`.
  `GetTrackName()` = `GetRadioStationCurrentTrackName(stationName)`. Restrictions (clubs, phone calls, fast travel
  blocks, quest content lock, metro, `VehicleScene`) turn it off. Settings `/gameplay/radioport`: `sync_to_car`,
  `enable_cycling`, `save_station`. In a vehicle it ignores events unless synced. On the metro the train's vehicle
  receiver plays.
- **Station switch** for either receiver: `QuickSlotsManager.SendRadioEvent(toggle, setStation, uiIndex)`, the path
  the vanilla popup uses.
- **Forcing a track:** `AudioSystem.RequestSongOnRadioStation(stationName, trackEvent)` (native, unused by vanilla
  scripts). It switches immediately **[RadioXL]**. Quests do the same via `questRadioSongNodeType`: 7 nodes in
  `radio_content.questphase` force Att Rock songs, one of them `mus_radio_01_attrock_whos_ready`, which is in no
  station's list.
- **How the next track is chosen:** natively. No script hook exists. The engine keeps a remaining list per station,
  draws from it at random and refills it when it is empty (shuffle bag, no repeats until all played) **[RadioXL]**. So
  vanilla already shuffles within a station (issue item d). Stations run on a clock: tuning in lands mid-song, but only
  while the station's song is still on; after that a new song starts at 0:00 (corrected in 0.3.33, see below).
- **Streamer mode:** setting `StreamerMode` (`/audio/misc`). Choombox filters the 52 flagged tracks the same way.

### 1.4 Ads, news, DJ talk, idents

- **Idents/jingles** ("blips"): per station `audioRadioStationMetadata.blips` (0-5 per station), each one Wwise event
  (`audioRadioBlip.blipEventName`, e.g. `mus_radio_09_downtempo_blips_01`, `mus_radio_08_jazz_blips_01_JP`). Att Rock,
  Growl FM, Impulse and HKGN have none. Played natively between songs. How often is decided in the engine: the
  metadata has only the names (no chance, interval or timer field), and the executable has no blip-related config
  strings (2.51, string scan). See §1.5.
- **News, ads, DJ talk** are a quest graph, `base\media\radio\radio_content.questphase`: 672
  `questRadioAnnouncementNodeType` nodes, each with `radioStationEvents` (`announcementScene`, `sceneInput`,
  `speaker`, `queueAnnouncement`, `blockSignal`). Targets: `stanleys_radio_station_closest_to_the_player` (539),
  Max Mike (54), Kurtz (44), `radio_station_12_growl_fm` (35). Scenes: `radio_00_news` (474), `radio_01_conspiracy`,
  `radio_growl`, PL `ep1_radio_03_kurt`/`05_news`/`06_n54`/`07_wns`, N54/WNS/YBIMB fluff. Gated by game time, facts and
  `questRadio_ConditionType` (speaker active). 611 of 672 queue the segment for the next song boundary **[inferred]**.
- Consequence: segments are **not tracks**. A mod that only forces songs at song boundaries leaves them alone. A mod
  that replaces this questphase or the scenes in an archive (BVR "Disable news", Radio Hosts Fix) changes them for
  everyone. Codeware also exposes `questRadioTrack_ConditionType`: quests can test the current track.

### 1.5 How often segments play (2.51 questphase graph, 0.3.4)

Read from the serialized `radio_content.questphase` (node graph with its connections). Real-time pauses are
`questRealtimeDelay_ConditionType`, "station on" is `questRadio_ConditionType` (speaker, limited to that speaker's
stations). **[inferred]** = from the graph, not measured in the game.

- **Master switch:** the whole radio content runs while the fact `radio_on` is set (set at the start; a quest that
  sets it to 0 stops everything until it is set again).
- **Stanley** (host of every dial station except Att Rock and Growl FM; 539 events): waits once until a Stanley
  station is on, then loops: pick a block, **pause 12 minutes of real time**, pick the next. Block weights 3 : 1 : 1 :
  1 = Stanley's news block / N54 news / WNS news / "Your Business Is My Business". Stanley's block is one of his
  district news (by the player's district and the time of day: 4:30-11, 11-17, 17-22), quest-progress news or his
  `in_fluff` chatter (random, not the last one), usually followed by a weather report (by the current weather; clear
  weather at night skips it). After the first block the loop does not check that a radio is on **[inferred: blocks
  are queued on the closest Stanley station whether or not the player listens]**.
- **Maximum Mike** (Att Rock, 54): waits until Att Rock is on, plays a station ID (`station_id_morro_rock`), then
  (after the prologue) a story segment, in 1 of 6 cases another one, then pauses 12 minutes and waits for Att Rock
  again. So about one ID + story per 12 minutes of listening to Att Rock.
- **Ash** (Growl FM, 35): waits until Growl FM is on, one of 15 bits (random, not the last), pauses 10 minutes, waits
  for Growl FM again.
- **Kurtz** (Phantom Liberty, 44): 6-minute real-time loops while a Kurtz station is on (`radio_station_kurtz` is not
  on the dial), plus quest-triggered alerts (55 s, 2 min pauses). Not queued (`queueAnnouncement` false): they start
  at once **[inferred]**.
- **Queueing:** 611 of 672 events have `queueAnnouncement` true: they wait for the end of the current song (read
  from the 2.51 exe in 0.3.13: a one-slot queue per station, released only when a song ends by itself; see the
  implementation notes v0.3.13). So a listener hears news-type content roughly every 12-15 minutes at most, and only
  at a song boundary. Forced songs (skip, shuffle) may skip a queued segment (experiment E3).
- **Jingles / idents:** no rule in the data (see §1.4). The engine plays them; the 0.3.4 status line measures how
  often. The blip count per station (3-5) is a variety pool, not a rate, so 0.3.5 uses an estimate (about every 4
  songs, setting).
- **Skipping:** these timers keep running while the player skips; only the song boundaries are missing. 0.3.5's "Keep
  segments when skipping" tried to make room on NEXT; 0.3.6 removed it (the game plays no jingle on request, and a
  sought song end does not move the station on; implementation notes v0.3.6, issue #56).

## 2. Inventory (2.51, from the data above)

| UI | Station (`radio_station_…`) | Tracks | Idents |
|---|---|---|---|
| 0 | `09_downtempo` | 17 | 3 |
| 1 | `02_aggro_ind` | 15 | 4 |
| 2 | `12_growl_fm` | 13 | 0 |
| 3 | `08_jazz` | 9 | 5 |
| 4 | `03_elec_ind` | 14 | 5 |
| 5 | `06_minim_techno` | 5 | 3 |
| 6 | `11_metal` | 14 | 4 |
| 7 | `05_pop` | 13 (+2 quest) | 3 |
| 8 | `14_impulse_fm` | 1 (DJ set) | 0 |
| 9 | `04_hiphop` | 23 | 3 |
| 10 | `15_edgerunners` (HKGN) | 16 | 0 |
| 11 | `07_aggro_techno` | 16 | 3 |
| 12 | `10_latino` | 11 | 3 |
| 13 | `01_att_rock` | 15 | 0 |
| 14 | `13_dark_star` | 13 | 4 |

Total: 15 dial stations, 195 tracks (197 with the Kerry songs), no track on two stations. Police/Kurtz entries hold
only noise loops and are not on the dial. **Runtime enumeration:** dial = `VehiclesManagerDataHelper.GetRadioStations`
(skip index -1); per record, audio name = `GetStationNameByIndex(record.Index(), true)`. Tracks = that station's entry
in the loaded cooked metadata (Codeware `ResourceDepot.LoadResource` + `Resource/Load` callback). Titles come from
`audioRadioTracksMetadata` via `primaryLocKey`. Variant entries named `<station>_completed_*` are merged as gated
tracks. Nothing is hard-coded. A future patch's new tracks or stations appear as long as CDPR keeps this format. The
catalog logs station and track counts at session start, so a format change is visible at once.

## 3. Prior art and gaps

| Mod (Nexus) | Tech | How | Gaps |
|---|---|---|---|
| Skip Radio Song (6170, 2.6.0) | CET (+Codeware, Native Settings) | random song of current station, hard-coded track metadata | list maintained by hand (changelog: PL stations, Us Cracks songs added later); CET |
| Better Vehicle Radio (8864, 2.3, 2024-05) | redscript + Codeware | skip, disable songs, in-game config; optional **archives** "Disable blips/news" | last update 2024 (no HKGN); news-off is an archive replacement |
| Improved Radio (2292) / Continued (10006, 2.5) | CET ImGui | skip, track remover, cross-station playlists, shuffle | ImGui overlay; hand-kept database ("added HKGN and 15 songs" for 2.5) |
| RadioXL (33983, 2026-12, **MIT**) | RED4ext + Codeware + TweakXL + AudioXL | runtime catalog from cooked metadata; `RequestSongOnRadioStation`; in-memory mute of idents/announcements; tabs in the vanilla radio popup | heavy framework for custom stations; states "game 2.5"; no weights/VIP/cross-station shuffle |
| Radio Hosts (DJs) Fix (16643) | archive + CET + reds | edits `radio_content.questphase` + scenes | conflicts with anything replacing those files |

Why lists went stale: Skip Radio Song and Improved Radio ship their own track tables. Why segments broke: archive
replacements of the questphase, and forced songs at moments the queue does not expect **[inferred]**. Permissions:
only RadioXL (MIT), Codeware (MIT) and Mod Settings (MIT) publish source licenses. Nothing is copied. RadioXL was read
for mechanics only. Nexus permission texts were not readable via the API. RadioXL's own README (checked 2026-12-15):
"MIT. Take what's useful.", no restriction on AI tools.

## 4. Architecture (redscript + Codeware, no CET, no own RED4ext plugin)

Module `Choombox`. CET is not used and never required; since 0.3.18 an optional CET Lua bridge drives RadioExt's
stations when CET and RadioExt are installed (see "Implementation notes (v0.3.18, issue #110)"). Components:

- **`Catalog`** (ScriptableService): builds stations/tracks as in §2 at `Session/Ready` and refreshes on
  `Resource/Load` of the cooked metadata. Track id = `primaryLocKey` (stable across patches; the event name is the
  fallback).
- **`Receiver`**: resolves what the player hears. Mounted vehicle with an active receiver → vehicle. Else an active
  `PocketRadio` (not restricted) → Radioport. Else none. Same logic as `VehicleRadioPopupGameController`.
- **`Director`** (ScriptableSystem): tick via `DelaySystem` at 4 Hz while a receiver is on, stopped otherwise. It
  reads station + track key and detects transitions. A transition is classified as *ours* (key requested in the last
  2 s), *natural* (known track of that station), or *segment/none* (key not a track: announcement, ident, tuning).
- **`Selector`** (pure functions, unit-testable offline): the weighted draw (§4.2).
- **`Skip`**: radio key double tap (0.3.9 default; tap in 0.3.6 to 0.3.8; F8 before) or NEXT TRACK → `Selector` → play. Single-track stations (Impulse) → notification "nothing to skip".
- **Play** = `RequestSongOnRadioStation(station, event)`. Cross-station = `SendRadioEvent(true, true, uiIndex)`.
  Once the next tick sees the new station, request the track (no race with the station change).

### 4.1 Hooks used

`@wrapMethod` only, where needed: `PocketRadio.HandleRestriction` / `IsActive` (pause the director while
restricted), `VehicleComponent.OnVehicleRadioEvent` (instant tick on station change). Reading uses vanilla public
natives. No `@replaceMethod`. Forcing a single song needs no hook.

### 4.2 Next-track selection

States per track: **on** (weight 1), **VIP** (weight M, setting 2-10, default 4), **off** (0, never played by
Choombox and replaced when the engine picks it). Gated, streamer-filtered and quest-locked tracks are never drawn.

| Mode | Who picks | Rule |
|---|---|---|
| Vanilla (default) | engine | Off picks are replaced by a draw within the station. VIP: after a natural non-VIP pick, replace it with a random VIP track with p = (T − V/(V+N))·(V+N)/N, T = V·M/(V·M+N) (V VIP, N on tracks). VIP share then matches station shuffle and the engine's bag still orders the rest. |
| Station shuffle | Choombox | every natural transition is replaced by a draw within the station, weight = state weight |
| Cross-station shuffle | Choombox | draw over all dial stations, weight = station weight (1-10) × state weight. A track on another station hops the receiver there, then requests the track. |
| Order (0.3.27, #127) | Choombox | the next playable song (ON / VIP, not OFF) of the current station after the one that ended, in the player's order (Ctrl + drag in the menu), wrapping to the top. No draw, no no-repeat window. |

Draws exclude the last K played (setting, default 5, capped at candidates − 1). A station with every track off counts
as "no filter" in the first two modes (warning toast) and is skipped in cross-station mode. Skip uses the active mode.
In Vanilla mode skip draws within the station.

**Glitch budget:** a replaced pick is audible for up to one tick (≤ 250 ms) plus engine latency. Experiment E1 (§7):
remove off tracks from the in-memory `audioRadioStationMetadata.tracks` at `Resource/Load` so the engine never draws
them (RadioXL edits `blips` this way; the effect on the bag is **[unverified]**). If that works it becomes the primary
off mechanism and reactive replacement the fallback.

### 4.3 Ads, news, DJ talk

- **Default: untouched.** No archive, no edits. The director acts only on *natural track → track* transitions, so a
  queued segment has already played when Choombox sees the next song. It never calls `RequestSongOnRadioStation` while
  the receiver reports a non-track (segment playing). A skip press during a segment is ignored unless "Skip may cut
  announcements" is on.
- Off (optional, two toggles, both reversible at runtime, nothing written to disk):
  - *Idents*: clear each station's `blips` array in the loaded cooked metadata, keep a copy, restore it on re-enable.
  - *News, ads, DJ talk*: blank the `announcementScene` refs of the `questRadioAnnouncementNodeType` nodes in the
    loaded `radio_content.questphase` and clear their `blockSignal` (0.3.7: the block holds the station's music until
    the scene ends, a blank scene never ends **[RadioXL]**); keep the originals, restore on re-enable. The graph keeps
    its shape. In-memory edits also apply on top of an archive that replaces the file (Radio Hosts Fix), so no file
    conflict. The questphase comes from `Resource/Load` or (0.3.7) from the resource depot at each `Session/Ready`.
    Kurtz is left alone (0.3.7, his station is not on the dial).
- **Segments while skipping:** not shaped (0.3.6). 0.3.5's "Keep segments when skipping" (a jingle request on NEXT,
  or a seek to the song's end for due news) did not work in the game and was removed; see the v0.3.6 notes and #56.
- Suspend all forcing during scenes and quest locks (`QuestContentLock`, `VehicleScene`, PSM `SceneTier` > 1) so
  quest-forced songs and `questRadioTrack_ConditionType` checks are not disturbed.

## 5. In-game menu

- **Tech:** Codeware `InGamePopup` (`CustomPopupManager`, `inkCustomController`, `SimpleButton`, `ButtonHintsEx`): a
  custom ink widget tree built in script, game styles (`main_colors.inkstyle`, Rajdhani font), vignette and fade like
  vanilla popups, game cursor. Rejected: extending `VehicleRadioPopupGameController` (`vehicles_radio.inkwidget`, a
  virtual list of station items). It is hard to nest tracks in, and RadioXL already adds tabs there (conflict).
- **Layout** (medium, centred, about 45 % × 70 % of the screen): header "CHOOMBOX", now playing (station icon,
  station, title), mode selector. Body: scroll list of station rows (icon, name, weight − / +, summary "12 on · 2 VIP
  · 1 off"), each expandable to its track rows (title, playing marker, 3-segment switch ON | VIP | OFF). Footer:
  button hints.
- **Input:** mouse (hover, click title = play now and switch station if needed, click a segment = set state;
  0.3.27: Ctrl + press on a song title and drag = move the song within its station).
  Keyboard/gamepad: up/down move, left/right change the state or weight, confirm = play, expand/collapse, back =
  close. The popup registers its own input listener. Menu edits and Mod Settings share one state object (§6).
- **Open:** hold the game's radio key (0.3.6 gestures; 0.2.0-0.3.5 also F7), on foot and in vehicles, also when the
  radio is off (it can then start a station). Blocked in scenes, braindance, menus, photo mode.
- **Time:** default slow motion like the vanilla radio popup (`TimeDilationHelper`, profile `vehicleRadioMenu`). Option:
  full pause. While driving the car coasts, as with the vanilla popup.

## 6. Settings and persistence

Mod Settings (`@runtimeProperty("ModSettings.mod", "Choombox")`):

| Category | Field | Type, default |
|---|---|---|
| General | Enabled; Mode (Vanilla / Station shuffle / Cross-station / Order since 0.3.27) | Bool true; enum Vanilla |
| General | Live radio (0.3.33) | Bool false |
| General | VIP multiplier; no-repeat window; respect scenes; song toast on skip | Int 2-10 = 4; Int 0-20 = 5; true; true |
| Segments | Station idents; news, ads and DJ talk; skip may cut announcements | Bool true; true; false |
| Menu | Pause instead of slow motion | Bool false |
| Between songs | Show waiting news and DJ talk (0.3.34) | Bool true |
| Radio key (0.3.6) | Gestures; tap turns the radio on/off (0.3.9); double tap window; hold time; hold opens Choombox (gestures off) | Bool true; true; Float 0.15-0.6 = 0.3; Float 0.3-1.5 = 0.5; Bool true |
| Stations | weight per dial station (15 rows) | Int 1-10 = 5 |
| Playlist | track states (code; since 0.3.27 also the song order) | String ×5 (×3 up to 0.3.26), maxLength 1000 |

- **Keys (superseded 0.3.6):** 0.1.0-0.3.5 had an Input Loader XML with the actions `ChoomboxNext` (F8) and
  `ChoomboxMenu` (F7). 0.3.6 uses the game's own radio key instead (gestures, implementation notes v0.3.6); no own
  key, no Input Loader.
- **Per-track states:** Mod Settings rows cannot be created at runtime from script (only Mod Settings' C++
  `AddVariable` can). Proposal: the menu edits track states, and they persist as a compact code in two Mod Settings
  String fields. Only non-default entries are stored, `<primaryLocKey><v|o>` comma-separated (about 7 chars each, so
  250+ entries fit). The menu writes them with `ModConfigVarString.SetValue` + `ModSettings.AcceptChanges()`
  **[unverified from gameplay]**. Global, survives saves and new games, copy-pasteable. Unknown keys are kept, so
  states survive a patch that removes and re-adds a track. Alternatives: per save (`persistent` fields on the
  ScriptableSystem), or a RED4ext helper that registers one Mod Settings row per track (§9 Q1).
- **Station weight rows:** 15 static fields for today's dial are a convenience only. A station without a field (a
  future patch) gets weight 5 and is edited in the menu (stored in the same code as `s<uiIndex>=<w>`).

## 7. Feasibility per requirement

| Requirement | Verdict |
|---|---|
| a) per-track on/off | yes in the menu. In Mod Settings only as a code field or via a C++ helper (Q1) |
| b) station weight 1-10 | yes (Mod Settings rows for the current dial + menu for all) |
| c) cross-station weighted shuffle | yes via station hop. Requesting another station's track on the current one is E2 |
| d) shuffle within station | vanilla already shuffles (bag) **[RadioXL]**. The weighted option is the "Station shuffle" mode |
| e) news / ads / DJ / idents off | yes (in-memory, reversible). Default stays vanilla |
| f) hotkeys skip + menu | yes; since 0.3.6 through the game's radio key (tap / double tap / hold) |
| Menu: dropdowns, click-to-play, on/VIP/off, shared state | yes (Codeware popup) |
| Vehicle and on foot | yes (vehicle receiver / Radioport / metro via vehicle receiver) |
| All stations/tracks at runtime incl. PL | yes (dial list + cooked metadata + variants) |
| Segments intact | yes by design (only song→song transitions). Interaction of forced songs with the queue is E3 |

Experiments for the first build (owner runs the game, logs decide): **E1** removing off tracks from the in-memory
station list. **E2** `RequestSongOnRadioStation(stationA, trackOfB)`: plays, silent or refused. **E3** with a forced
song (skip), are queued announcements and idents still played (log the segment/none phases)? **E4**
`VehicleRadioSongChanged` fires for the Radioport too (then the 4 Hz poll can slow to 1 Hz).

## 8. Dependencies, files, tests, risks

- **Requires:** RED4ext 1.31.1, redscript 1.0.5, Codeware 1.21.6 (ResourceDepot, Resource/Load and Session callbacks,
  audio/quest type imports, InGamePopup), Mod Settings 0.2.38 (String fields; needs ArchiveXL 1.28.x). Input Loader
  0.2.6 up to 0.3.5 only. Not needed: CET, TweakXL, own `.archive`. Game 2.51 (+PL optional).
- **Files:** `r6/scripts/Choombox/*.reds` (Catalog, Receiver, Director, Selector, Segments, Menu, Settings,
  Compat), `README.md`, `tests/` (selector cases). `r6/input/choombox.xml` up to 0.3.5.
- **Compat:** `@if(ModuleExists("RadioXL"))` etc. detect other song-forcing mods (RadioXL; CET mods can't be detected
  from script) and show one warning. README: uninstall Skip Radio Song, BVR, Improved Radio.
- **Offline tests:** compile with redscript-cli against `final.redscripts` + Codeware/Mod Settings stubs. Selector
  tests: distribution over 10^5 draws (VIP share, off = 0, station weights, no-repeat window, all-off station).
- **In-game tests (owner):** T1 log shows 15 stations / 195 (+2) tracks. T2 skip in car, T3 on Radioport, T4 sync
  to car on/off, T5 metro. T6 off track never heard in 1 h (log). T7 VIP share from the log histogram. T8
  cross-station hop in car and on foot. T9 segment count per 30 min, with and without Choombox (defaults). T10
  idents/news off and back on without a restart. T11 menu in car, on foot, in combat (allowed), in scene (blocked),
  with a controller. T12 states survive restart and loading another save. T13 Kerry songs only after the quest. T14
  streamer mode.
- **Risks:** (1) `RequestSongOnRadioStation` semantics are known only from RadioXL; whether forced songs count toward
  ident/announcement pacing is unknown (E3). (2) Reactive replacement is audible briefly (E1 mitigates). (3) Quests
  that force or test songs: suspended during scenes only, a quest-forced off track outside a scene can be replaced.
  (4) Writing Mod Settings values from gameplay is unverified. Fallback: per-save storage. (5) Codeware or the audio
  data format changes in a patch → the catalog logs 0 stations and Choombox disables itself (fail closed). (6)
  Coexistence with other radio mods that force songs.

## 9. Open questions for the owner

1. Requirement a) in Mod Settings: accept per-track editing only in the menu (state stored as a code field), or add a
   small RED4ext helper that creates one Mod Settings row per track at runtime (C++, Mod Settings API only, no game
   hooks)?
2. Track states global (Mod Settings) or per save?
3. Default mode Vanilla? Is the VIP formula in Vanilla mode right, or should VIP switch to Station shuffle?
4. Cross-station shuffle visibly changes the station on the dial: OK?
5. One "news, ads and DJ talk" toggle, or per speaker (Stanley news/ads, Max Mike, Ash, Kurtz) plus idents?
6. Menu: slow motion (vanilla-like) or full pause by default? Default hotkeys?
7. Weight 1-10, or 0-10 with 0 = excluded from cross-station shuffle? VIP multiplier default 4?
8. May skip cut a running announcement (default no)?

## Decisions (2026-12-12)

1. Track states (on/VIP/off) and station weights are **global**, valid for all saves and new games.
2. **Default mode: pure vanilla.** The mod stays passive (only the menu and hotkeys are active) until the player picks
   station shuffle or cross-station shuffle.
3. Between songs: **three separate toggles** (news, ads, DJ talk), all on by default. **The skip key also cuts a
   running announcement.**
4. The menu **pauses the game** while open (the radio keeps playing). Default keys **F7 = menu, F8 = skip**, both
   rebindable. *Superseded 2026-12-14 (issue #51): the game's radio key (tap = next, double tap = on/off, hold =
   menu); F7 / F8 removed.*
5. Per-track on/VIP/off is edited **in the menu only** (Mod Settings can't create rows at runtime). No native helper
   in v1.
6. Station weight 0 is allowed and means "excluded from cross-station shuffle".

## Implementation notes (v0.3.35, issue #185): freeze with RadioXL

**Report.** The game freezes at startup while a news flash plays; RadioXL is installed. No logs, no versions.

**Chain** (sources of RadioXL 1.1.0 / 1.2.0 (MIT, read for mechanics only) and Codeware; not reproduced):

1. RadioXL copies every station's `tracks` into its catalog at the main menu session. Choombox appends the jingles at
   the first game session (`JinglesActive`, on by default), so the live lists are longer than the catalog's.
2. RadioXL looks up what the radio reports. In a vehicle also when the receiver comes on: during news that is the
   "no track" name (`Gameplay-Devices-Radio-NoneTrack`), which is not in the catalog. On foot its Radioport poll skips
   that name, but a jingle's own key is unknown too. It then re-reads the live list, finds it longer and sends
   `RadioXL/CatalogRefreshed`. So the report fits best with a save loaded, or a car entered, during news **[inferred]**.
3. Its shard service handles that event, adds the new entries (the jingles) to the shard station, refreshes that one
   too and so sends the event again from inside its handler. Codeware up to 1.22.5 locks a handler while it runs.
   Not with a shard slotted; RadioXL 0.11.0 to 1.1.0. RadioXL 1.2.0 sends the second event after the handler returned.

**Decision.** With RadioXL, `tracks` stay untouched for every version of it: its catalog and "All songs" would
otherwise list the jingles as songs, and only the module name can be tested, not the version. Without RadioXL nothing
changes, except that a list Choombox does not change is no longer written.

## Implementation notes (v0.3.34, issue #181): message and log for waiting news and DJ talk

**Goal.** A waiting block was only visible in the open menu, for the current station, and the log named one only when
NEXT met it.

**How.** `PollTalk` runs from the existing tick, at most once a second, only in a session and only with the plugin. It
reads `State` and `Queued` of the station heard and of stations whose block was announced (to notice that it is gone,
so the next one is a new block); with the debug log on, of every dial station. `CBXTalkLogic.Event` compares two looks.

| Before | Now | Log |
| --- | --- | --- |
| none waits (or not known) | waits | queued |
| waits | none waits, on air | plays (at the song's end on the station heard) |
| waits | none waits, and Choombox released it under 3 s ago | released by Choombox |
| waits | none waits, not on air | left the queue, not known how |
| not on air | on air, queue unchanged | on air without being seen in the queue |

State -1 (the station has not updated for 2 s, e.g. in a pause) changes nothing. Limits: the plugin says that a block
waits, not which. A block overwritten by the quest looks like the same one going on: no log line, no second message. By
the exe notes a station with no sound playing releases its queue even unheard, so blocks on other stations may be gone
between two looks; the last row of the table is there for them [inferred, not seen in game].

**Message** (`MessageDue`). Setting on, block audible, station in state 0 (only then does NEXT release it), not told
yet, not held. Decisions:

- 3 s of quiet after tuning in and after any Choombox message: hopping between stations shows nothing, and the song
  message of NEXT is not overwritten.
- "Told" belongs to the block on its station, not to the visit: radio off and on, or leaving and coming back, does not
  repeat it. It is cleared when the queue is seen empty.
- Scene or quest lock with Respect scenes, or the Choombox menu open (its status line says it): held back, then shown
  once if the block still waits.
- The text says "NEXT plays it" only where that is true: not with the setting off, and not with Live radio in
  Cross-station shuffle, where NEXT hops. The status line follows the same rule now.

## Implementation notes (v0.3.33, issue #153): silent Radioport

**Report.** On foot, a game station is silent at times; receiver, song, volume and position look normal, and switching
the radio off and on does not reliably bring the sound back. First seen after a RadioExt station, later without one,
around V's apartment.

**Ruled out** (read in both exes and in the game's scripts):

- *The switch from RadioExt to a game station.* For a RadioExt station the Radioport is set to `station_none` and stays
  on, so the way back sends `radio_port_station` without `radio_port_on`. `radio_port_on` and `radio_port_off` only set a
  flag that decides whether the emitter also listens to the switch `radio_station`. A station after "none" starts the
  receiver's sound and sets its channel the same way in both cases.
- *The receiver's channel lost in a race.* The parameters of an emitter are kept in a table and sent again at every
  start of a sound.

**Cause** [the mechanism is read in the sound data, identical on 2.51 and 2.50; that the music was playing in the
reported cases is inferred]. The Radioport's sound `radio_pocket` has a volume curve on the global parameter
`rms_loudness_pocket_radio_mb`: full at -48 dB, silent from -30 dB on. The only writer is a loudness meter on the
megabuilding's ambient music (`mus_e3_amb_music_play`). So the Radioport fades in and out with that music. World radios
(`radio_default`) and car radios do not have the curve; RadioExt plays outside the game's sound engine. That explains
the random pattern, the normal log and why RadioExt seemed to be involved.

**Fix.** `CBXRadioControl.KeepRadioportAudible`: the parameter set to -48 on the emitter `pocket_radio_emitter`. A value
on the sound's own object goes before the global one [sound engine rule, not seen in game]. Set in a wrap of
`PocketRadio.TurnOn`, which every start and change of a station goes through. No gap or click: nothing is restarted.
There is no way to take the value back, so switching Choombox off takes effect at the next load.

**Left as the game has it.** The bus of the player's radio (Radioport and car) is also turned down by 96 dB while music
plays on the combat, police and "quest, muting radios" buses. The debug log shows `in combat`; quest music is not
visible to scripts.

**Test.**

| # | Do | Expected |
| --- | --- | --- |
| 1 | Debug log on. Leave the apartment, stay in the corridor where the background music plays, tune the Radioport to a game station | the station is heard, with the music |
| 2 | Go in and out of the apartment three times, radio on | the station is back every time |
| 3 | RadioExt station, then a game station | heard at once |
| 4 | If it is silent again: note the time, whether other music plays, and whether a world radio on a game station is heard | log: `Radioport: station ...`, `audio:` |

## Implementation notes (v0.3.33, issue #156): Live radio

**Request.** Stations that go on with or without the listener; changing station lands wherever the station is. Owner
rules: switch, default off; a live hop draws a station (station weight only); OFF song there = another station; hop at
each song's end and on NEXT; a click on a song plays it from its start; world radios in step with the player's radio.

**What the engine does** (2.51 exe; [V] = read from the code or a log, [I] = inferred).

1. *Unheard game stations* [V]. The radio system updates every station on every frame (`0x140A0E540`; only a station
   that failed to load, +0x21A = 0, is left out), and the update adds the frame time to the song clock +0x14C first. But
   with no sound playing and nobody tuned in (+0x21B = 0) the update returns before `PlayTrack` / the song picker. So
   the clock runs past the song's end, the song name stays, and the next song is drawn only when someone tunes in; the
   picker (`0x1409E6FE0`) sets the clock to 0. At session start every station draws a song and starts at 0.
   A queued announcement is released before that check, so it runs (and is over) unheard.
   Owner log 2026-12-17: tuned to Dark Star, the receiver first names "Bigger Crimes", 0.5 s later "Nuclear Dreamland"
   at 303 ms; Downtempo the same ("Isometric Air" at 0 ms). Against it, a song still on: Body Heat Radio, first heard in
   that session, was 169 s into its song 0.2 s after the tune-in.
   Consequence: with 15 stations and a hop per song nearly every hop would start at 0:00, which is what the user saw.
2. *RadioExt* [V, RadioExt 2.93 Lua]: every station runs its own 1 s timer from load on and draws its next song whether
   heard or not (paused only in hub menus and outside a session). Tuning in starts the file at that second. Nothing to
   catch up.
3. *World radios, game stations* [V from the code and one log; in sync by ear, owner 2026-12-20]. `PlayTrack` posts the song once, on
   the station's own sound object, and sets `radio_broadcast_channel` (`_left`, `_right`) to the station's number; a
   receiver plays a sound of its own and gets the same channel numbers (`0x140A11480`). World radios (switch
   `radio_station`) and the Radioport (`radio_port_station`) are the same receiver class. So there is one sound per
   station: same song, same place, also after a forced song and after a seek (it moves that sound). Log 2026-12-17
   20:12: a world radio started Downtempo's song at :42.2; the player's radio joined at :46.5 without a new post.
   When nobody is tuned in any more the sound stops, and it starts again from the station's clock: a place reached by a
   seek is lost then. In the menu's pause they share the sound and the clock as well.
   Vehicle radio: same station, receiver class not looked up [I].
4. *World radios, RadioExt* [V, Lua]: a world radio is another channel of the same station object, started at the same
   `tick`, and `currentSongDone` / `startNewSong` (what the bridge calls for songs and seeks) run over all channels. So
   same song, same place to about a second (`tick` is whole seconds). If a world radio's channel was started less than
   1 s before, RadioExt refuses the new start and that radio is silent until the next song.

No fix was needed for world radios.

**Station clocks** (CPModCore 0.3.2, module `CPRadioLive`; its DESIGN.md, "CPRadioLive"). While Live radio is on
(`CBXService.SyncClocks`, kept across saves), the plugin draws an unheard station's next song when the old one ends, with
the game's picker, and starts each station's first song at a random place. So point 1 no longer holds: tuning in is a
plain tune-in, mid-song, without a seek. Through `CBXClocks`:

- `NoteSeek` (track bar, restart, every seek of Choombox) moves the station's clock too; nothing has to be remembered.
- Sound end of a moved song (`CheckSeekEnd`) or after the menu's pause (`CheckLiveEnd`, #151): the clock is put past the
  song's end instead of asking for a song. The station then goes on by itself when the sound ends, with its news and
  jingle slots, and that natural change is the next hop.
- `SyncClock`: the sound more than 1.5 s ahead of the clock (the menu's pause stops only the clock): the clock catches
  up. Only forward: 26 songs loop their sound file and report a small position near their end.
- An unheard station's song name is never stale, so OFF is certain before tuning in (`PlaysOff`), and a position under
  3 s is a real song start and stays.
- `OwnRequest` before every song request: a song requested by anyone else counts as a quest's, and the plugin does not
  end it unheard.

Every call asks first (`ClocksOn`, then the plugin's own checks). False = the way without the plugin, below. The new
module name keeps Choombox compiling with CPModCore 0.3.1 and older.

**Landing without the station clocks** (`Land`, every mode; any older CPModCore). After a tune-in the song has 2 s to
settle: a stale song is replaced by the station itself within about 0.5 s. A song at under 3 s was started by the
tune-in: `LandingMs` picks a random place (not the last 30 s; under 45 s: left alone) and `CBXSeek.Seek` goes there. A
random place is as right as any: the engine does not know how long the station would have played. `NoteSeek` already
ends such a song at the end of its sound (#68), here as an ordinary song end without a toast. `m_movedTrack` /
`m_movedEnd` per station: tuned in again during the song, it is moved to where it has got to (`LivePosition`); over =
treated like an OFF song. `LiveTick` does the same when the sound falls more than 5 s behind on the same station (sound
started again, for example on getting into a car). Without CPModCore nothing is moved.

**Live hop** (`LiveHop`, Cross-station shuffle). Weights: station weight, 0 for the current station, for stations without
a playable song and, if others are left, for those known to play an OFF song. A game station's song can be read before
tuning in (`GetRadioStationCurrentTrackName`), but after the song ran out it is stale, so an OFF song counts only for its
own length since it was first seen (`KnownOff`); otherwise a station could be barred for good. The song the station draws
on arrival is known only then, a RadioExt station's song too: OFF = `LiveHop(again)`, at most 3 further stations
(`MaxRedraws`), never one already tried nor the one the hop left. Then the radio stays and the song is replaced by one of
the station's (asked for at most twice per landing: a log shows a station losing a request sent right on arrival).
Only one station with weight: no hop; its songs go on, NEXT skips as in Station shuffle. Every station at weight 0 or
all OFF: as #116 / #123.

**Hop points.** `m_songHeard`: a song was heard since the tune-in. The next song the station starts by itself, or the end
of a moved song, is then the hop; the first song after news, DJ talk or a jingle is not. A moved song that ends first
lets a queued block play (`ReleaseTalk`). Jingles due by "Jingle every N songs" are not forced here. `HopWaiting` blocks
all other handling until the station is reached (3 s, RadioExt 6 s), so a song change or a late clock cannot hop twice.
NEXT during a hop draws again.

**Radio on:** as #122, a station is drawn only if none is remembered or its weight is 0; else the last station resumes
(and is joined mid-song). **Vanilla, Station shuffle, Order:** only the landing; an OFF song found there is replaced as
before, and the replacement is joined mid-song too.

**Open.** Without CPModCore 0.3.2 only: (a) a world radio left behind on a station whose song was moved plays the song
on from the station's clock when the moved sound ends; (b) landings are at a random place (older CPModCore) or at 0:00
(none). A world radio alone may only play streaming-friendly songs (the game's rule): if the player hops away from any
other song, the game gives that radio another song of the station.

**Owner test** (debug log on, CPModCore 0.3.2 installed, Live radio on; on 2.51 and 2.50):

1. After loading a save, the log says `live radio: CPRadioLive 0.3.2: ready, on`.
2. Right after the load, TUNE through five stations: each is mid-song at a different place, no 0:00 starts, no jump just
   after tuning in. Again after 5 minutes on one station: other songs, mid-song.
3. Tune away for 20 s and back: same song, about 20 s further on. Away for longer than the rest of the song: the next
   song, mid-song.
4. Cross-station shuffle, NEXT five times: five other stations, each mid-song, the toast names station and song.
5. Let a song run out: hop to another station mid-song, no toast, no repeat of the old song. Now and then news or DJ
   talk comes between.
6. Track bar: jump to 20 s before the end (Station shuffle mode). The song ends once, the next one starts, nothing is
   played twice (log `live: the sound of ... ends, the station goes on by itself`).
7. Set one station's current song to OFF and give only that station and one other a weight: the OFF station is not
   tuned to while the song is on. Set all but one weight to 0: no hop, NEXT changes the song on that station.
8. Click a song in the menu: from 0:00.
9. Stand at a world radio, tune your radio to its station: same song in step. Then check it again after a jump on the
   track bar, after 30 s of open menu, and after NEXT away and back. While away, the world radio plays on without a
   jump back.
10. On foot after a track bar jump, get into a car (radio synced): the song goes on from the same place.
11. RadioExt station in the hop: mid-song, hops on at the song's end.
12. Live radio off: cross-station shuffle starts every song at 0:00 as before; log `station clocks switched off` in
    `CPModCore.log`.
13. A quest that plays its own song on the radio (if one comes up): the song plays as before.
14. Once with CPModCore 0.3.1 instead: Live radio still works, with a short start of the song before the jump.

## Implementation notes (v0.3.32, issue #150): radio volume reaches the playing song

**Cause.** The menu's volume bar sets the game's `/audio/volume` `CarRadioVolume` / `RadioportVolume` with
`ConfigVarInt.SetValue`, exactly like the game's radio popup (`RadioVolumeSettingsController.ChangeValue`). Game stations:
the engine feeds these settings to global Wwise parameters (`volume_music_car_radio`, `volume_music_radioport` sit next
to `volume_master`, `volume_music`, `volume_sfx` in the exe's sound-system strings), so they follow at once [inferred,
not seen in game]. RadioExt 2.93 multiplies the setting into the channel volume only in `audio.playFile` (song start /
tune-in) and re-applies it to the playing channel only from its CET `Observe("RadioVolumeSettingsController",
"ChangeValue")` and on mount / unmount. Choombox's menu replaces that popup, so a RadioExt song kept the old volume until
RadioExt started the next song: the reported "takes a song advancement".

**Fix.** The CET bridge (`followVolume` in `init.lua`) reads the setting RadioExt uses (car radio while mounted, else
Radioport) on each 0.2 s poll while a RadioExt station plays on channel -1 and calls RadioExt's own
`radioManager:updateVRadioVolume()` when the value (or the setting) changed. `volumeStep(last, now, heard)`: nothing
heard = forget; first value = remember only; different = apply. Catches every source (Choombox menu, Settings > Audio,
external tools), not only Choombox's menu. All in the Lua main-thread update; redscript only logs (`LuaVolume`), no
shared state, no settings save. Protocol 3 (new call). Without the bridge, `ApplyVolumeFromDelay` logs that RadioExt
applies the value from its next song.

**Owner test** (0.3.32): debug log on. 1. Game station plays, open the menu, drag the volume from 100 to 20: louder /
quieter at once (log `volume: RadioportVolume = 20`). 2. Same on a RadioExt station on foot: the level changes within
a fraction of a second, log `RadioExt bridge: volume RadioportVolume = 20, applied to the RadioExt song that plays`.
3. Same in a vehicle (`CarRadioVolume`). 4. "Control RadioExt stations" off: the RadioExt song changes only at its next
song (old behaviour; log line about the missing bridge).

## Implementation notes (v0.3.32, issue #151): live radio while the menu pauses the game

**Cause.** Decision 4: the menu sets time dilation 0 (`ChoomboxMenu`). A game station moves on only when its own clock
(+0x14C) passes the song's length record (#70 section of the skill). Exe 2.51: the station update (`0x1409E6800`,
`elapsed += dt`) is called by the radio system update (`0x140A0E540`, `dt = *r8`), which the sound update job
(`0x1409F8390`) feeds with `&ctx+0x10`, while every other sound subsystem there gets `ctx+8`. The job context is built
by `0x1409F7F00(this, xmm1 = frame dt, r8 = time block)`: `ctx+8` = frame dt, `ctx+0x10` to `+0x1F` = the time block
(+0 delta, +4 a value the sound system caches and pushes on change). In the world path (`0x141DE1097`) the block is a
separate pointer of the game's update context; in the no-world path (`0x1409FC00F`) the same frame delta is passed
twice. So the station clock runs on the dilated delta [inferred: the block's meaning is not named in the exe; an
owner log of 0.3.0 had a station keep its song for 3 real minutes with 34 s unpaused]. The Wwise sound itself plays on
in real time: when it ends in the pause, `PlayTrack(current)` replays the song from the frozen clock (#68), and after
the close the station lags by the menu time. Choombox's own tick and engine time are not dilated.

**Fix (pause kept).** `m_liveTrack` / `m_liveEnd` (engine time the sound ends: start seen + `TrackLength`, or
CPModCore position on tune-in) / `m_liveDebt` (seconds of the menu's pause during that song, counted per tick by
`CountPause` while `m_menuOpen` or `IsTimeDilationActive(n"ChoomboxMenu")`). `CheckLiveEnd` (same place as
`CheckSeekEnd`): sound over (0.25 s early) and debt >= 1 s and no own request in flight and no seek check active ->
`SkipAs("live", "auto")`: NEXT's pick by mode, no toast. Runs in the pause (each song keeps its real length) and after
it (the song that played across the close catches up at its end; then debt 0 and the station runs by itself again).
`LiveTickDelay` shortens the tick so the request is on time. Cleared on radio off, another mod's station, tune-in
without position, segments and seeks.

**Limits:** tune-in without CPModCore: end unknown, old behaviour for that song. Jingle (state 5) or news ending in
the pause: the station drops song requests then, so it waits for the close. Vanilla mode: Choombox's draw replaces the
station's own pick at that moment (no jingle/news slot there). RadioExt: its Lua clock runs on CET's frame time and
pauses only on `UI_System.IsInMenu` (hub menus), not set by the Choombox popup [inferred].

**Silent game stations (owner test on 2.50, 2026-12-19).** All requests were taken and the Wwise instances ran
(CPModCore), yet nothing was heard on game stations while RadioExt was audible; everything happened inside the paused
menu. No 0.3.32 code writes to the game's audio. Added the setting `menuPause` (default on) as a switch to test the
pause, and the `audio:` debug line (volumes, Radioport active, time dilation) on radio on, station changes and menu
open/close. Cause open until that test.

**Owner test** (0.3.32, debug log on, CPModCore optional): 1. Game station, song with ~30 s left, open the menu and
wait 60 s: at the song's end the next song starts (log `live: ... ends now, the station's clock is N s behind`), not
the same song again. 2. Keep the menu open across two songs: both change on time. 3. Close the menu mid-song: at that
song's end the next starts on time (one more `live:` line), then the station runs on its own (no more `live:` lines).
4. NEXT in the menu still shows the song toast; the live change shows none. 5. RadioExt station with the menu open
60 s: songs move on and the track bar advances.

## Implementation notes (v0.3.31, issue #131): live drag preview

Owner: while Ctrl + dragging, draw the grabbed row (full text) under the pointer; the station's other rows move
live to open the gap; the drop inserts there; outside the station it cancels and snaps back. Built as one
self-contained change so that reverting its commit restores 0.3.27's drop line (no setting).

- `CBXOrderLogic.ViewIndex(pos, from, to)`: the entry a list position shows while `from` is dragged to `to`;
  `DrawRows` draws `ViewEntry(offset + slot)`, so the visible order is always the order after the drop. The dragged
  song itself shows faded in the gap.
- `TargetEntry(y, ...)`: the row under the pointer (slot from the press place plus the mapped distance, as in 0.3.27)
  if it is one of the station's rows (`m_moveFirst..m_moveLast`, contiguous entries found at the press), else -1:
  no gap, the release cancels. The drop index is that row's index among the station's items.
- Floating copy (`MakeGhost`, over the rows, nothing interactive): dark band, the hover look with an ActiveBlue
  frame, the full title (dots at the end only past the state box) and the state in its button's place;
  `GhostTop` keeps the grabbed point under the pointer and the copy within the list.
- During the drag `OnControlHover` does not move the selection and `RedrawEntry` redraws every row (a slot does not
  show its own entry). Auto-scroll at the edges as before: `Scroll` redraws with the preview, then `UpdateMove`
  finds the new target under the pointer.

**Owner test** (0.3.31): 1. Ctrl + drag a song down three rows: a copy of the row with its full title follows the
pointer, the rows below move up one by one, the song shows faded in the gap. Release: it stays there (log `menu:
"..." moved on ... from N to M`). 2. Drag onto the station header, another station or outside the list: the rows
snap back; release: nothing moves. 3. A long station: hold the copy at the bottom edge: the list scrolls and the gap
follows. 4. Same with a RadioExt station and with "Show jingles in the list" on (a jingle row). 5. If you prefer the
line: revert the 0.3.31 commit.

## Implementation notes (v0.3.29, issue #129): "Show jingles in the list" (optional)

Owner: an option, default off, to list the jingles again; on: listed once each, clickable, ON / VIP / OFF, Ctrl + drag
anywhere in the station; ORDER plays a non-OFF jingle at its place and "Jingle every N songs" adds none; other modes
pick a random non-OFF jingle. Off: 0.3.28 behaviour, saved jingle states and places ignored but kept.

- Setting `showJingles` (Advanced, behind `showAdvanced`; Choombox never rewrites it via `GetVars`).
- One order per station: `CBXStation.tracks` holds songs and jingles in the player's order; default = songs then jingles
  by catalog index (`DefaultTracks`). Moves are computed over the full list (`MovesFor` with all keys). 0.3.27 moves
  (songs only) apply unchanged. `Listed(st, show)` = what the menu lists and ORDER plays.
- A move in the menu (`MoveSong`, indices among the shown items) goes through `CBXOrderLogic.MoveListed`: the item is
  put right before the shown item that follows it in the new order (or after the one before it at the end), so
  hidden jingles keep their places among the songs.
- States: every track keeps its playlist state (0.3.28 dropped jingle states; reversed). A jingle's state counts only
  with the option on (`JingleOff`, `SetTrackState`, `ApplyHiddenTracks`, `DrawJingle` weights).
- `JinglesActive` (jingles in the game's lists, playable on request) = enabled, Ads and jingles on, and N > 0 or the
  option on. The every-N cadence still needs N > 0 (`Target(0)` = never due).
- ORDER with the option on: `OrderNext` walks the listed items (jingle playable = jingles active and not OFF);
  `DueJingle` returns none; a jingle the game draws by itself is kept only when it is the next place (else the next
  place plays); `m_lastSong` includes listed jingles, so ORDER goes on after a jingle. Option off: NEXT while a hidden
  jingle plays continues after the last song.

**Owner test** (0.3.29): 1. Option off (default): no jingle rows; jingles every N songs at random, also ones set OFF
before; Ctrl + drag of songs as before. 2. Turn it on (Mods > Choombox > Advanced): jingle rows appear under their
station with their earlier states; click one: it plays; set one OFF; Ctrl + drag a jingle between two songs. 3. Mode
Order: the jingle plays at its place, OFF ones never, no extra jingles. 4. Station shuffle with N = 3: random jingles,
never an OFF one. 5. Turn the option off and on again: the jingle's place and state come back; songs keep their order
while it is off.

## Implementation notes (v0.3.28, issue #128): jingles out of the track list, still played at random

Owner: jingles were set OFF to clean up the 0.3.10 track list, and then "Jingle every N songs" found nothing (log
`jingle due on 98.7 Body Heat Radio: 0 candidates, none usable`). Decided: jingles are no menu rows and have no state;
the due jingle is a random one of the station's jingles; they are never songs in any mode; counts are songs only.

- `CBXJingleLogic.Weights(ids, last)`: 1 per jingle, 0 for the last one while another exists. `DrawJingle` uses it;
  no `StateWeight`. `NaturalJingle` keeps a jingle the game drew when one is due or Choombox's jingles are off.
- Menu: `RebuildEntries` skips jingle tracks (no row, no state button, no Ctrl + drag); `SetTrackState` ignores them.
- Old states: `ApplyPlaylistToCatalog` forces jingles to ON and removes their playlist entries (state 0 removes an
  entry, the normal store path), marks the playlist dirty, so the next playlist save writes the cleaned code.
  (Reversed in 0.3.29, #129: states are kept and ignored while jingles are hidden.)
- Kept internally: jingles stay in `CBXCatalog.tracks` and `CBXStation.tracks` after the songs (the station plays a
  requested event only from its track list, Jingles.reds) and are added to the game's lists while "Jingle every N
  songs" > 0 and "Ads and jingles" is on. `IsUsable`, `OrderedSongs` and `CountStates` already left them out of every
  song draw, ORDER and the counts.

**Owner test** (0.3.28): 1. Open a station in the menu: only songs, no "Jingle ..." rows; counts unchanged for songs.
2. With jingles set OFF in 0.3.27 and "Jingle every N songs" 3: after about 3 songs (or NEXT presses) a jingle plays
(log `jingle due on ...: N candidates`, N > 0; once `old jingle states dropped`). 3. "Jingle every N songs" 0 or "Ads
and jingles" off: no jingles from Choombox. 4. Station shuffle, ORDER and cross-station shuffle never pick a jingle
as the next song.

## Implementation notes (v0.3.27, issue #127): Ctrl + drag song order, ORDER mode

**Owner's request (decided).** Ctrl held + press on a track row grabs it; drag within the same station only; drop
before or after another track, a line above or below the track under the pointer (nearer edge); a grabbing-hand
pointer if the game has one; without Ctrl press / hold as before. New mode ORDER: the current station's playable songs
top to bottom in the player's order, then from the top; OFF skipped, VIP = ON; NEXT and a natural song end go to the
next playable song. Existing modes ignore the order. The order is stored with the playlist; Mod Settings' Defaults
brings back the game's order.

**Order model.** A station's `tracks` (songs, then its jingles) and a RadioExt station's `songs` hold the player's
order; the default order is the catalog order (ascending index: the game's list, base list before quest variants;
RadioExt: the bridge's report order). Jingles are never moved and stay at the end (0.3.28, #128: no menu rows at all).

**Storage.** Moves in the playlist code: `m<key>@<anchor>` = song `key` right after `anchor` of the same station
(`@` alone = at the top). `CBXOrderLogic.Moves` keeps one longest run of songs that are still in default relative
order (O(n^2) DP, ties: the run ending last) and stores every other song as one move with its current predecessor as
anchor, in the player's order, so anchors are placed before the moves that use them. One drag = one move. Moves that
follow each other share one entry (`m5.4.3@6`, at most 200 characters). Applying (`CBXOrderLogic.Apply`): the
non-moved songs in default order, then each move inserted after its anchor (at the top for ""; at the end when the
anchor is gone). Robust to patches: a removed song drops out, an added one keeps its default place, moves of other
stations' songs are skipped. Five fields of 1000 characters now (worst case tested: all 197 tracks OFF, 15 weights,
every station reversed, a 40-song RadioExt station reversed with 20-digit keys). Reset: Mod Settings' Defaults
(`ModSettings.RestoreDefaults`) empties the fields, `OnModSettingsChange` re-reads the playlist, `ApplyOrder` with no
moves restores the default order (the same path as the track states and weights today).

**Menu drag (drag 4).** `OnButtonPress` with action 1 (title) and `evt.IsControlDown()` (vanilla reads the flag on
clicks too, `ArmorEquipInventoryItemController`). The press's place in its row: `GlobalToLocal(row root)` minus the
row's top (`PickLocal`, the #121 rule); later positions = that plus the mapped distance from the press (constant
mapping errors cancel, as the weight drag of #119). Slot = floor(y / 58); the lower half of a row (and the gap below
it) = after. Targets: song rows of the same station only (kind 1 of that station, no jingles; kind 3 of that RadioExt
station); elsewhere no line and the release cancels. The line is hidden where the drop changes nothing. Auto-scroll
one row per 0.12 s (delay callback, not dilated: the menu pauses the game) while the pointer is in the outer half row
of the list and the station's songs go on beyond it. `EndDrag` clears the stored press, so the title's own release
after the global release hook does not play the song.

**Hand pointer.** The game's cursor contexts (2.51 scripts): `Default`, `Hover`, `Hide`, `Show`, `HoldToComplete`,
`hoverOnHoldToComplete`, `InvalidAction`, and `Pan` (only the world map, while panning with the mouse).
`MouseCursorRootController` maps `Pan` to the animation `pan_mouse` of `default_cursor.inkwidget`, which fades in the
widget `pan` (texture part `hand` of `cursor_inventory.inkatlas`) and hides the arrow. No drag or grab context exists
(inventory drag and drop uses none). Choombox sets `Pan` on its game controller while dragging and `Default` after.
Whether the popup's controller owns the visible pointer is not seen in the game.

**ORDER in the director.** `OrderNext(station, current)`: playable = usable (not locked, streamer filter) and not OFF;
`CBXOrderLogic.Next`. Natural song end: after `m_lastSong` (the song before this one: set on tune-in, ours, natural;
not jingles). A due jingle and news / DJ talk on NEXT come first, as in the shuffle modes. NEXT: after the current
song (in a gap: after the last song); `NextOutcome` keeps #123 (only playable = restart via seek to 0, none = "nothing
to skip to"). Radio on: resumes as in Station shuffle, but stays off when the station that would start has no
playable song (#116 analogue, `OrderNothing`). An OFF song found after tuning in: the next one in order. RadioExt:
`PlanAction` 4 plans `ExtOrderNext` after RadioExt's current song (the bridge puts it first in RadioExt's queue; no
Lua change); NEXT and OFF replacement use it too; reordering bumps the plan stamp so the queue is planned again.

**Not done:** no keyboard / controller way to move songs (the owner said none is needed). Order is per station; the
cross-station mode ignores it.

**Owner test** (0.3.27):

1. Menu, open a station, hold Ctrl, press on a song title and drag down two rows: the song fades, a blue line
   appears in the gap below or above the row under the pointer (whichever edge is nearer), the pointer shows a hand
   (if not: say so; dragging still works). Release: the song is in its new place. Debug log: `drag: song "..."
   grabbed at N ...`, `menu: "..." moved on <station> from N to M (K order moves stored ...)`.
2. Drag over another station's row, its header, a jingle or outside the list and release: nothing moves (log
   `released outside its station's songs`). Press without Ctrl: plays the song as before; Ctrl + click without
   moving: nothing happens.
3. A station with more songs than fit: drag to the bottom edge and hold: the list scrolls one row at a time until
   the station's last song; same at the top.
4. Mode ORDER (menu or Mod Settings): let a song end: the next one in your list plays (OFF ones skipped, after the
   last the first). NEXT goes to the next in the list. One playable song: NEXT restarts it (toast); all OFF: NEXT says
   "nothing to skip to"; with the radio off, radio on does nothing.
5. Close the menu, wait until V stands still, reload a save or restart the game: the order is still there. Mod
   Settings > Choombox: the Track states fields contain `m...@...` entries.
6. Mod Settings > Choombox > Defaults: the menu shows the game's order again (and all tracks ON, weights 5).
7. RadioExt (bridge on): reorder a RadioExt station's songs and use ORDER there: RadioExt's next song is the next in
   your list; NEXT too.
8. Vanilla / Station shuffle / Cross-station shuffle: the order changes nothing.

## Implementation notes (v0.3.26, issue #124): STOP cancels queued bridge requests

`CBXBridge.CancelRequests()` writes the request text `cancel` (replacing a request Lua has not taken); `poll` sets
`s.pending = nil` on it. Callers: STOP in `ToggleRadio`, `LeaveOther` (every hop or tune to a game station). A request made
after a cancel replaces it (newest wins). A request Lua already applied cannot be taken back.

**Restart on game stations (#123):** `RestartSong`: `CBXSeek.Seek(event, 0)` + `NoteSeek` + song toast; the game ignores
a request for the song that plays. Owner test: Cross-station / other mode with one playable song on a game station: NEXT
restarts it audibly and shows the toast (needs CPModCore; without it nothing audible changes).

**Owner test** (0.3.26): RadioExt station, click TUNE 3-4 times quickly, then STOP within 1-2 s: wait 6 s, nothing starts.
Then PLAY and TUNE still work; tuning a game station right after TUNE on a RadioExt station: the RadioExt one does not
start afterwards.

## Implementation notes (v0.3.25, issue #123): NEXT with one or no playable song

`CBXRadioLogic.NextOutcome(pick, current)`: -1 -> toast "nothing to skip to"; pick == current -> `Play` again (restart +
usual song toast); else skip. Told apart in `FinishDraw`: the current song is zeroed only if another candidate has
weight > 0; `ExcludeRecent` keeps k <= candidates - 1 and falls back to the unchanged weights, so the single candidate
is never blocked. Same for Vanilla/Station shuffle (`DrawStation`), Cross-station (`DrawCross`) and RadioExt (`DrawExt`).

**Owner test** (0.3.25): 1. Station with one ON song (rest OFF), playing it: NEXT restarts it, song toast shows (game
and RadioExt station, all three modes). 2. Set everything to OFF or weight 0 while a song plays (or tune a station by
hand with all weights 0): NEXT shows "nothing to skip to", the song keeps playing. 3. Normal NEXT still skips.

## Implementation notes (v0.3.24, issue #116): radio on with nothing to draw does nothing

`ToggleRadio` returns without tuning when the cross-station draw for radio on finds nothing (log `menu: play ignored
(cross-station draw has nothing to pick)`). Only while the radio is off and the resume station is missing or weight 0;
a remembered station with weight > 0 resumes as before, even if all its songs are OFF. Song end and NEXT: unchanged.
A song end with nothing drawable: `DecideReplacement` returns -1, so the game's own pick plays on. NEXT: toast
"nothing to skip to on this station".

**Owner test** (0.3.24): Cross-station shuffle, all station weights 0, radio off: tap the radio key and PLAY: nothing
starts, no toast. Raise one weight above 0: the radio starts on that station's songs.

## Implementation notes (v0.3.23, issue #122): radio on respects weights in Cross-station shuffle

`Director.ToggleRadio` (radio key tap and menu PLAY) asks `CrossStartPick` first: mode CrossStation and
`CBXRadioLogic.NeedsCrossDraw(resume, weight)` (no resume station, or weight <= 0; RadioExt: bridge alive and
controlled) -> `DrawCross(-1)` and `Play(pick, "start")`. No result -> the old resume path. Other modes untouched.

**Owner test** (0.3.23): mode Cross-station shuffle, first dial station weight 0, others above 0.
1. Load a save, tap the radio key: a song of a station with weight > 0 starts (log `menu: play (cross-station draw)`).
2. Same with PLAY in the menu; with RadioExt stations (bridge on) they can be drawn too.
3. Stop, then tap again: a remembered station with weight > 0 resumes; set its weight to 0 and it draws instead.
4. Vanilla and Station shuffle: radio on works as before.

## Implementation notes (v0.3.22, issue #120): a drag's release clicks nothing

Owner test of 0.3.21: releasing a weight drag over TUNE tuned that station. Every control's `OnRelease` called
`CBXMenu.OnButton(slot, action)` with no link to the press; the drag's global release hook (`OnDragRelease`) can run
before the control's own release, so `m_drag` was already 0 and the control acted. Fix: `OnButtonPress` (called by
every control's press) stores the pressed slot and action; `OnButton` pairs them (`CBXMenuLogic.ReleaseIsClick(press
slot, press action, slot, action, dragging)`): a running drag ends and nothing else happens; otherwise only a release
on the pressed control acts; the stored press is cleared on every release. Covers weight boxes, volume, track bar,
scrollbar and all buttons. The `select` confirm after a drag stays blocked (`m_drag` / `m_lastClick`, 0.3.20).

**Volume knob jump (#121).** Owner log (21:9): `drag: volume press, screen x 2783, local raw 976, shifted 336 (side
bar 640), bar width 430, shifted mapping true, offset 0`, with the knob at 0 %. The raw reading of every slider press
was `screen x - 1807` (the body's left edge), for the track bar at x 52 and the volume slider at x 962 alike:
`WidgetUtils.GlobalToLocal` answered in the parent's space. 0.3.3's 640 px "side bar" shift was a lucky near match
for the volume slider (962), wrong by 322 px; 336 lay on the bar but not on the knob, so the knob jumped to about 88 %
and kept the offset. Fix: `CBXRadioLogic.PickLocal(mapped, offset, size)`: mapped minus the widget's own x in its
parent when that is on the widget (the hit test says the press is), else the plain value; used by both sliders
(`CBXSlider.marginX`) and the scrollbar (y, `ListTop`). The weight box needs no absolute mapping (zones, 0.3.21).

**Arrow edges (#114, from the owner's screenshots).** The stepper's sides overshoot its base line at both base
corners; `arrow_rect_fg` itself is drawn that way (its sides end about 4 of 38 rows below the base). Both the steppers
and the expand arrow are now `CBXArrow`: three 2 px rectangles (base x 3, y 2-26; sides 25.06 long at +-28.61 deg to
the tip at (25, 14)), pointing right; `root.SetRotation` 180 (left) / 90 (open station). Hover ActiveBlue + 115 %,
press 85 %, disabled Grey 35 %.

**Owner test** (0.3.22):

1. Drag a weight and release over TUNE (same row and another row): nothing tunes, the weight stays.
2. Drag the volume and the track bar, release over a row title, TUNE or a state button: nothing else happens.
3. Plain clicks still work: TUNE, a track title (plays), a state button, PLAY / STOP, NEXT TRACK, mode arrows,
   volume arrows, a click on the volume slider and on the track bar, the scrollbar.
4. Press on TUNE, move off it and release elsewhere: no tune.
5. Radio key: tap, double tap and hold (menu opens) behave as before.
6. Volume: drag the knob to 0, release, press the knob again: it stays at 0 under the pointer and follows the mouse.
   Same at 100 and in the middle; a click beside the knob jumps the knob there. Same on the track bar. Debug log:
   `drag: volume press, ... local ..., knob at ..., offset ...`.
7. Scrollbar: a click above the handle pages up, below it pages down.
8. Arrows (mode, volume, station expand): clean triangle outlines, no lines sticking out at the base corners; hover /
   press looks as before; an open station's arrow points down.

## Implementation notes (v0.3.21, issue #119): weight drag on wide screens, header, counts, tag

Owner test of 0.3.20 (21:9, screenshots and `choombox.log`). Offline only; not seen in the game.

**Weight drag offset.** 0.3.20 mapped absolute screen positions into the box (`WidgetUtils.GlobalToLocal`, the
#118 rule). The log shows every press setting weight 10 although the pointer was on the box, so the mapped x was
well right of the real one (a constant error for this widget; the track bar's knob drag hides such an error because
it only uses differences). Fix without trusting absolute mapping: the box is now a plain canvas (cell_bg + cell_fg,
Settings button style, state set by the menu for hover / drag) with eleven touching interactive zones on top, one
per weight: zone 0 = x 0 to the first bar minus half a gap, zone w = bar w-1 with the half gaps around it, zone 10
runs to the right edge (`CBXMenuLogic.ZoneLeft/Right`). Each zone has an almost invisible full-size fill (opacity
0.01) so it is hit everywhere. A press sets that zone's weight (game hit test); the drag uses `DragWeight(start,
mapped x now - mapped x at press)` from the zone's centre. Release on a zone or anywhere ends the drag as before.

**Header and columns.** Header line: "STATIONS AND TRACKS" (x 16), `WEIGHT` centred over 1092-1228, page range
centred over 1236-1476, all 34 px Medium White 0.6. Counts right-aligned in 718-1072 (20 px before the weight box);
the equaliser stays at 680, the title from 56. RADIOEXT 22 px Semi-Bold Blue, bottom-aligned, 4 px lift, 12 px after
the name.

**Resolutions.** All positions are ink units inside the 1700 x 1460 popup; the game scales the popup uniformly
(height-based at 16:9 and wider, width-based below 16:9), so 16:9, 16:10, 21:9 and 32:9 give the same relative
layout. Only absolute screen-to-local mapping differs between them, which the weight box no longer needs.

**Owner test** (0.3.21):

1. Header: WEIGHT centred over the weight boxes, page range centred over TUNE, both as large as "STATIONS AND
   TRACKS".
2. Counts end just before the weight boxes ("OFF" under "OFF"); long station names have room; nothing overlaps.
3. RADIOEXT after the name is smaller and stands on the name's baseline.
4. Press on any bar of a weight box: that bar's value (left strip = 0); drag left / right: the value follows the
   pointer bar by bar; release keeps it. Debug log: `drag: weight press on bar N, box x ...`.
5. Volume slider and track bar on the 21:9 screen: grab the knob and drag (stays under the pointer); click beside the
   knob (jumps to the pointer? if not, send the `drag: ... press` log lines).

## Implementation notes (v0.3.20, issues #117, #118): weight box, key routing, track bar drag

Owner test of 0.3.19 (screenshots and `choombox.log`). Offline only; not seen in the game.

**Arrow keys hit two controls, weight in steps of 2 (#117).** The game raises one input event per action mapped to a
key, and the Codeware popup's `OnGlobalReleaseInput` gets each of them. In the popup context (2.51
`inputContexts.xml` / `inputUserMappings.xml`) `IK_Left` and `IK_Pad_DigitLeft` are `left_button`,
`popup_navigate_left` (mapped to `left_button`) and `radio_volume_down` (also `IK_A`); up / down are `up_button` and
`popup_navigate_up`. 0.3.19 acted on `radio_volume_*` (volume step) and on `left_button` + `popup_navigate_left` (two
weight steps). Now `CBXMenuLogic.KeyDirection` takes only the four `*_button` actions; `KeyTarget(hoverSlot,
hoverAction)` sends Left / Right to the control under the mouse: list row (slot >= 0: weight or track state), mode
(20 / 27), volume (24 / 25 / 50 or nothing under the mouse), else nothing. Hover comes from the buttons'
`OnHoverOver` / new `OnHoverOut` (an out only clears the same control, since the next control's over may come
first). The station row's title hit area now runs to the weight box (the counts are part of it), so "the mouse is on
the row" there.

**Weight drag (#117).** The 0.3.19 meter canvas had only thin rectangles; a press between bars was not on it, and its
release reached the popup as `select` (left mouse) with no recent button click, which opened or closed the selected
station. Now the box is built like TUNE (`cell_bg` + `cell_fg` with the Settings button bindings), so the whole box
takes the press and hovers like TUNE; the bars are the track (`WeightAt(x)`: bar and half gap before it; left of the
bars 0; right of them 10), the drag keeps the mouse until the release and the last value stays. A `select` while a
drag runs or within 0.3 s after one ends is ignored (also for the volume and track bar).

**Row layout (#117).** Title from x 56 with the RADIOEXT tag (26 px Semi-Bold Blue, 16 px after the name, horizontal
panel); equaliser 680; counts 726-1080 (worst case `120 ON  /  15 VIP  /  300 OFF` about 350 px by the test's
conservative estimate; longer text ends in "..."); weight box 1092-1228 (80 % of 168); TUNE 1236. Bars 7 px, pitch
11, from x 12, 10-28 px tall, base 10 px above the bottom: the last bar ends at x 118, clear of the cut corner (about
x 121 at that height). Number: 34 px Medium like TUNE, centred on a 44 x 34 BgDarkest plate at 0.7 opacity over the
bars.

**Track bar knob jumps on the second seek (#118).** The owner's log shows the cause: `drag: track press, screen x
2554, local raw 747, shifted 107 (side bar 640), bar width 1100, shifted mapping true`. 0.3.3 used the shifted mapping
whenever both landed on the bar; on the 1100 px track bar that is every press right of x 640, so the knob jumped 640
px left (about 0:00) and the drag kept the offset (seeking still worked because the offset was constant). The
first seek worked because the knob was still left of 640. The game's mapping (`raw`) was right in every logged
press, so `UseShiftedMapping` now uses the shifted one only when the raw one is off the bar. `DragOffset`: a press on
the knob keeps it in place (offset = distance to its centre), a press beside it on the bar jumps there. Not caused
by #112 or #115. The level box (136 px) cannot have both mappings on it.

**Owner test** (0.3.20):

1. Station rows: weight box next to TUNE with the same frame and hover look, a small gap between them, the number in
   the middle (readable over the bars); RadioExt stations show "RADIOEXT" right after the name; counts at the same
   height on all rows, further right; nothing overlaps.
2. Press anywhere on a weight box (also between bars) and drag left / right: the bars follow, 0 at the far left, 10 at
   the far right; let go: the value stays; the station row does not open or close.
3. Mouse on a station's weight box or row, Left / Right: weight -1 / +1 per press, volume unchanged. Mouse on a track
   row: its state cycles. Mouse on the mode: mode changes. Mouse on nothing (e.g. the header): the volume changes, one
   step per press. Up / Down move the selection one row per press.
4. Seek twice (and more) on the track bar, also far right: the knob stays under the pointer from its current
   position; the debug log says `shifted mapping false`.

## Implementation notes (v0.3.19, issues #111-#115): menu rows, level meter, arrows, slider, RadioExt seek

Offline only; not seen in the game. Owner requests after the 0.3.18 screenshots.

**#111 row text overlap.** The 0.3.18 summary of a RadioExt row (`1 ON  /  0 VIP  /  10 OFF  /  RADIOEXT`, 26 px from
x 650) ran into the WEIGHT label at x 958. Row layout now (row coordinates, `CBXMenuLogic`): title 0-640, summary
650-1004 (fixed size, `DotsEnd`), weight number 1012, level meter 1058-1226, TUNE 1236-1476. The marker left the
summary: RadioExt rows show the counts 11 px higher and a 17 px MildBlue "RADIOEXT" tag under them. Game rows keep
their text and position. Budget check (test): with conservative Rajdhani advances (digit 0.55 em, capital 0.62 em,
space 0.30 em, slash 0.40 em) `120 ON  /  15 VIP  /  300 OFF` is 342 px at 26 px; real text is narrower. Anything
longer ends in "..." [DotsEnd on a fixed-size inkText unverified in game].

**#113 level meter.** Owner mockup: a row of rising bars, green to red, in a thin frame, in place of `< 5 >`.
`CBXLevelBar` (Menu.reds): hit area 168 x 52 (row action 5), frame of four 2 px rectangles 6 px from top and bottom,
ten bars (10 px wide, pitch 15, centred, 10 to 26 px tall, standing 6 px above the frame's bottom). Colour per bar:
linear mix of the palette's Green > Yellow (first half) and Yellow > Red (second half). Lit = weight bars at full
opacity, the rest at 0.16. `WeightAt(x)`: a bar and the half gap before it give that bar's number; left of the first
bar 0; clamped 0-10. Press = set at once + drag with mouse capture (`m_drag` 3, the entry and meter are kept for the
drag; each change goes through `SetStationWeight` / `SetExtStationWeight`, which only mark the playlist dirty). The
weight number stays visible (small, Blue) left of the meter; the description line explains the meter. Keyboard /
controller: Left / Right as before (actions 2 / 3, now without buttons).

**#114 arrows.** The atlas part `arrow_rect_fg` itself is a clean outlined triangle at all three resolutions (4K,
1080p, 720p textures exported with WolvenKit and checked). The selector arrows also drew `arrow_rect_bg` (a filled
triangle) on hover and bound the tint to `MainColors.PanelBlue`, unlike the expand arrow; that is the only difference
found, so it is taken as the source of the extra edges [inferred; screenshot not available here]. Now one image like
the expand arrow (28 x 28, fixed Blue); states by tint, size and opacity (`CBXButton.ArrowLook`). Remaining arrows:
mode < >, volume < >.

**#115 slider knob.** The knob (`cell_bg` DarkRed 0.9 + `cell_fg`) is see-through, and its bottom-right corner is
cut (nine-slice corner 30 texels; the cut reaches the line's height at the right edge), so the line under it showed,
and at 100 % a few pixels of it showed beside the cut. The line is now two rectangles: 0 to the knob's left edge and
from the knob's right edge to the end (hidden at length 0); the blue filled part ends at the knob's left edge. The
knob's colour and opacity are unchanged.

**#112 RadioExt seek (feasible, built).** RadioExt 2.93 (`radioStation.lua`, read for mechanics only): `tick` is the
song position in whole seconds, advanced by a 1 s Cron while not in a menu; `startNewSong()` plays `currentSong.path`
at `tick * 1000` ms on every active channel 0.05 s later (fade 0.75 s), and `activate` tunes in the same way, so
restarting at another `tick` is a seek. `currentSong.length` is seconds (from `RadioExt.GetSongLength` / 1000). Its
audio wrapper drops a second start on a channel within 1 s.

- Lua (`init.lua`, protocol 2): reports `LuaPosition(dial, path, tick, length)` when the heard station's `tick`
  changes (about once a second, and at once after a song change or seek). Request `<dial>|<path>|<seconds>`: waits
  like every request for 1.15 s after the last song change, then only if channel -1 plays that very song (not a
  stream) sets `tick = clamp(seconds, 0, floor(length) - 1)`, `currentSongDone()` + `startNewSong()`; counts as a
  song change for the gap.
- redscript: `CBXBridge.RequestSeek` / `PositionMs` / `LengthMs` (only while alive and for the song asked about);
  after a seek the target is shown until a report lands on it (`SeekSettled`: 0-2 s past it) or 4 s passed (so the
  knob does not jump back while the request waits for RadioExt's 1 s limit). `CBXSystem.ExtPosition` / `ExtLength`
  / `SeekExt`. Menu: bar shown for a bridged RadioExt song when position and length are known (no CPModCore
  needed); drag release = `SeekExt`, or NEXT for the last 3 s as on game stations.
- Resolution 1 s (RadioExt's clock). Open: whether RadioExt's Cron runs while the Choombox popup is open (it pauses
  for `RadialWheelController.OnIsInMenuChanged` menus; the popup is not one of those as far as known) [unverified].

**Owner test** (0.3.19; RadioExt steps need CET + RadioExt 2.93 + a station pack with songs):

1. Open the menu: station rows show the counts, a weight number and a ten-bar meter (green to red, lit bars =
   weight); nothing overlaps on any row, also with a RadioExt station ("RADIOEXT" under its counts).
2. Click into a station's meter: the weight jumps there; click and drag left and right: bars follow, 0 at the far
   left, 10 at the far right. Left / Right on the selected row still steps it. Same on a RadioExt station row.
3. Mode and volume arrows: clean triangles like the station expand arrow; brighter and larger on hover, smaller while
   pressed.
4. Volume slider at 0, 50 and 100: no line visible through the knob and none beside its cut corner at 100; the knob's
   colour is as before. Same on the track bar.
5. A RadioExt song (bridge on): the track bar shows position and length and moves in 1 s steps. Drag to the middle
   and release: within about a second the song continues there (short fade-in); the debug log says `RadioExt seek:
   ...`. Drag to the very end: next song.
6. Seek twice quickly: the second seek follows about a second later, no silence. Seek right after a song change: same.
7. Without CET (or "Control RadioExt stations" off): RadioExt songs show no track bar; game songs as before.

## Implementation notes (v0.3.18, issue #110): RadioExt bridge (CET, optional)

Goal (follow-up to #109): players with CET and RadioExt get Choombox's features on RadioExt stations as far as
feasible; without CET nothing changes and CET never becomes a requirement. Owner rule (CLAUDE.md, 2026-12-17): CET
may be used as an optional bridge to CET-based mods, never as a requirement and never with an overlay window.
RadioExt 2.93 was read again (its Lua) for its mechanics only; nothing copied. Offline only; not seen in the game.

**What RadioExt offers (2.93).** No interface for other mods. `GetMod("radioExt")` returns its mod table (what its
`init.lua` returns); after its `onInit` it holds `radioManager`, whose `radios` list has one object per station:
`index` (dial index), `path` (folder), `name`, `songs` (`{path, length}`, path = `<folder>\<file>`, unordered),
`metadata.streamInfo.isStream`, `channels[-1]` (true while the car radio or Radioport plays it), and its station
simulation: `currentSong`, `tick` (seconds into it), `shuffelBag` (the queue; refilled when empty; a 1 s timer moves on
to `shuffelBag[1]` when `tick` reaches the length). Methods used: `currentSongDone()` (stops its channels),
`startNewSong()` (starts `currentSong` at `tick` on every active channel 0.05 s later), `radioManager.managerV:
switchToRadio(radio)` (what its station list calls in a vehicle). Its audio wrapper drops a second start on a channel
within 1 s (`audio.playFile` returns false), so a switch right after a song change would leave silence.

**Design**

- **redscript** `CBXBridge` (ScriptableSystem `Choombox.CBXBridge`, `Bridge.reds`): plain data plus one request
  string; Lua calls `LuaPing(api, version)` (returns the protocol version 1 while Choombox and the setting are on, else
  0), `LuaNeedsStations` / `LuaBeginStations` / `LuaAddStation` / `LuaAddSong` / `LuaEndStations`, `LuaNowPlaying(dial,
  path, natural)`, `LuaPlanStamp()` (the service's plan generation: bumped by every state, weight, mode, settings or
  station-list change), `LuaPlanNext(dial, current, candidate)` and `LuaTakeRequest()` ("<dial>|<path>", path empty =
  switch station only). `Alive()` = complete station report and a ping with protocol 1 within 3 s while Choombox and
  "Control RadioExt stations" are on. Nothing calls into Lua; without CET nothing calls these methods and every code
  path is 0.3.17's (tests check the guards).
- **Catalog** `SyncExt` (on the director tick, cheap when the generation and the alive state are unchanged): bridged
  stations get folder, stream flag, key and weight; songs become `CBXExtSong`s. Ids from `CBXExtLogic.Base()` (1000000)
  up share `FinishDraw`, `ExcludeRecent` and the no-repeat list with the game's tracks. Keys: name hash
  (`NameToHash(StringToName(...))`, FNV-1a 64) of `radioext:<path lower case>` (track entry `<digits>v|o`) and of
  `radioext-station:<folder lower case>` (new entry `r<digits>=<weight>`; older versions keep it as unknown).
- **Plan instead of replace.** RadioExt's next song is decided before it starts: on every song change, queue-front
  change or plan-stamp change Lua asks `PlanExtNext` and puts the answer first in `shuffelBag`, so the natural move-on
  plays Choombox's pick with no audible replacement (the game's stations replace after the start, up to 0.25 s
  audible). `CBXExtLogic.PlanAction`: Vanilla keeps RadioExt's pick unless it is OFF or the queue is empty (draw) and
  rolls the VIP share (`CBXSelector.VipReplaceChance`) for an ON pick; station shuffle draws; cross-station shuffle
  draws over everything and, for a pick on another station, queues a song of this station and remembers the pick
  (`m_extHop`), switched to when the bridge reports the natural move-on.
- **Reactive part** (`ObserveExt`, on the director tick, 0.25 s while a bridged station plays): song of a station just
  tuned in is OFF: replaced; the planned cross-station switch; no-repeat list; "ours" for songs Choombox asked for.
  Respect scenes applies to plan and reaction.
- **Requests** (`PlayExt`, TUNE): Lua waits until 1.15 s after the last song change (RadioExt's 1 s limit), then sets
  the station's `currentSong` (taken out of the queue) and `tick = 0`, calls `currentSongDone` + `startNewSong`, and,
  when the station is not playing, switches to it: in a vehicle `managerV:switchToRadio` then
  `QuickSlotsManager.SendRadioEvent(true, true, index)` (RadioExt's own list path), on foot only the latter (RadioExt's
  override hands it to the Radioport, its `TurnOn` observer starts playback). Requests older than 5 s are dropped.
- **Errors:** every poll runs in `pcall`; after an error the bridge pauses 10 s, after three in a row it stops for the game
  run with one console line (a successful poll resets the count). All RadioExt fields are type-checked before use; the
  mounted vehicle is read through `Game.GetMountedVehicle` or the bare global, whichever exists. A RadioExt version that renames these
  internals switches the bridge off; RadioExt then runs as without Choombox and Choombox falls back to 0.3.17
  behaviour 3 s later.
- **Not covered:** the track bar (RadioExt's position is its 1 s `tick`; seeking would restart the file through
  `startNewSong` with `tick` set: built in 0.3.19, issue #112), jingles and the news / DJ talk switches (RadioExt stations have
  none), RadioExt's world radios (channels 1 and up follow the station's song changes, untouched otherwise), web
  streams (tuned only).
- **Packaging:** `deploy-mod.ps1` and `package-mod.ps1` already deploy / pack a mod's `bin` folder; the release
  workflow uses `package-mod.ps1`. No build output.

**Owner test** (needs CET + RadioExt 2.93 + one station pack with songs and, ideally, one web stream):

1. Debug log on. Load a save. The log should show `RadioExt bridge: CET part 0.3.18 connected`, `RadioExt bridge: N
   RadioExt stations, M songs reported` and `RadioExt bridge: M RadioExt songs under Choombox's control`.
2. On foot, open the menu: RadioExt stations show "RADIOEXT" with song counts; expand one; TUNE it; the now-playing
   line shows the RadioExt song. Click another song: it plays within about a second (log `RadioExt play (menu)` and
   `RadioExt ours`).
3. NEXT (double tap and NEXT TRACK) on the RadioExt station: a new song, no silence.
4. Set two songs OFF and one VIP, mode Vanilla, let songs end on their own: OFF songs never start (`RadioExt plan`).
   Station shuffle: every song picked by weight.
5. In a vehicle: TUNE a RadioExt station from the menu (no detour through the game's list), NEXT, then TUNE a game
   station and back.
6. Cross-station shuffle with a RadioExt station weight above 0: at a song end it switches between game and RadioExt
   stations both ways; weight 0 keeps it out.
7. "Control RadioExt stations" off: rows go back to "OTHER MOD", NEXT shows the 0.3.17 message, RadioExt plays on.
8. Without CET (rename the `choombox_bridge` folder or start without CET): Choombox as in 0.3.17, no errors.
9. A web-stream station: listed as "OTHER MOD", tunes, no song list.

## Implementation notes (v0.3.17, issue #109): RadioExt

Goal: work alongside RadioExt (Nexus 4591, keanuWheeze, github justarandomguyintheinternet/CP77_radioExt; CET + RED4ext
with FMOD) and its custom stations. Permissions: the source header asks for credit or permission before its code is
used and forbids competing forks; no AI-tool restriction in the repository or the Nexus description (Nexus permissions
tab unreadable). Read for mechanics only, nothing copied. Offline only; not seen in the game.

**How RadioExt works** (2.93, its Lua and C++ read 2026-12-17):

- Stations are folders under its CET mod (`radios/<folder>/metadata.json` + audio files or a web stream). Each gets a
  TweakDB record `RadioStation.<folder>_custom` cloned from `RadioStation.Pop`, `index` = `RadioStationDataProvider.
  GetStationsCount()` (15) + n, `displayName` = the plain name (no LocKey).
- CET `Override` of `VehiclesManagerDataHelper.GetRadioStations` adds them to the dial list and sorts everything by
  the FM number in the name. Overrides of `QuickSlotsManager.SendRadioEvent` (index >= 15: vehicle radio off, the
  Radioport gets the index), `VehicleRadioPopupGameController.Activate` (its own stations start here), `VehicleComponent.
  OnRadioToggleEvent` (off while one plays, resume when the vehicle blackboard's station name is one of them),
  `PocketRadio.IsActive` (true while one plays), `VehicleObject.GetCurrentRadioIndex` / `WasRadioReceiverPlaying`
  (its index / true while one plays), `PocketRadio.HandleRadioToggleEvent` (cycling). Observers on `PocketRadio.
  TurnOn` / `TurnOff` start / stop playback on foot; an observer on `VehicleObject.NextRadioReceiverStation` stops it.
- Playback: its RED4ext plugin plays files with FMOD on channel -1 (vehicle and Radioport) at the game's car radio /
  Radioport volume; songs advance on a Lua timer (shuffle bag plus an optional fixed order). Nothing of this is in
  Wwise or the game's radio, and there is no script API: the natives (`RadioExt` class: Play, Stop, SetVolume,
  GetVersion and others) are low-level and the station state lives in Lua. Skip, song states and weights for its
  stations would need CET-side interop, so they are out of scope (CET is not used by Choombox).

**What collided up to 0.3.16:** the catalog mapped every dial entry with `GetRadioStationByUIIndex`, which returns
Downtempo for an unknown index: each RadioExt station became a second Downtempo with Downtempo's tracks, and TUNE or
cross-station shuffle on it tuned Downtempo. While one played, the receiver read fell through to the Radioport
(`IsActive` overridden true) with the Radioport's last game station, so Choombox could force or skip songs on a
station nobody heard. STOP sent the popup's "No station" (`SendRadioEvent(false, false, -1)`), which RadioExt does not
watch in a vehicle: its station kept playing. And with the radio key gestures on, the game's station list (the only
place RadioExt stations can be picked in a vehicle) could not be opened at all.

**Design** (best level reachable without CET):

- `CBXCatalog.others`: dial entries with an index at or above the game's count (`CBXOtherStation`), never game stations.
- `CBXReceiverState.other`: vehicle: current radio index >= count while the receiver or `Vehicle.VehRadioState` is on
  (`CBXRadioLogic.VehicleSource`); on foot: Radioport station >= count (`PocketSource`). Vanilla reads are unchanged
  (the game's indices are always below the count).
- Director: `ObserveOther` only remembers the station (for PLAY) and resets the song tracking; nothing is forced,
  counted or measured. NEXT shows a toast. STOP / tap-off: the vehicle's `RadioToggleEvent` in a vehicle, the
  Radioport off on foot; PLAY resumes the same way (vehicle on/off event; on foot `SendRadioEvent(true, true, index)`).
  Before a game station is tuned from a RadioExt station in a vehicle, the same on/off event stops it (RadioExt's own
  popup also calls its stop first; its `NextRadioReceiverStation` observer is a second safety net).
- Menu: kind-2 rows after the game's stations. TUNE on foot = `SendRadioEvent` with the dial index (what the game's
  list sends; RadioExt takes it over). In a vehicle the menu closes and `CBXRadioControl.RequestGameStationList`
  queues `QuickSlotButtonHoldStartEvent` (the event the player state machine sends after a hold) on the player 0.3 s
  later; `CBXSystem.TakeGameListPass` (one request, 2 s) lets the PopupsManager hook run the wrapped method, so the
  game's list opens with RadioExt's stations in it.
- No new setting: nothing changes without RadioExt (no dial entry above the count, no index above it reported).

**Open** (in-game test with RadioExt): the vehicle detection (RadioExt's `GetCurrentRadioIndex` override is on a
native; inferred to work because RadioExt's own Radioport handover relies on it), the game list request from the
menu (`CanShowExclusivePopUp` right after the Choombox popup closed), and whether tuning a game station from a
RadioExt station in a vehicle ends with the game's receiver on.

## Implementation notes (v0.3.13, issue #70)

Goal: news and DJ talk should also come when NEXT is pressed, as jingles do since 0.3.10. Research offline: 2.51 exe
(3.0.88.65183) disassembled with cdb, the 2.51 scripts, the questphase notes in §1.5 and the owner's 0.3.8-0.3.12 logs.

**How a station runs (exe).** A station object (class size 0x220, vtable `0x1444EEF70`) is updated every frame by its
virtual update (slot 23, `0x1409E6800`, `void Update(station, float dt)`). Its state (+0x148): 0 song (or silence
after a song), 1 announcement running, 2 song change (a requested song is starting), 3 / 4 announcement starting (with
or without an intro sound), 5 one of its own blips. Elapsed time +0x14C, current track +0x158, blip +0x178, the
sounds it plays +0x120 (rebuilt every frame from its live sound instances), a pending request block +0x1E0 (byte
0 = song, 1 = announcement; +0x209 = 0 while pending). Order of one update: take a pending request (`0x1409E7CA0`),
run the state switch, then, **if none of its sounds plays**: (a) a queued announcement (+0x1A0 / +0x1A8) goes to the
release function `0x1409E6EC0` and the queue slot is cleared; else (b) in state 0 with blips and a song counter (+0x170)
of 3 or more, a blip plays (`0x1409E7E70`: counter 0, state 5); else (c) `PlayTrack(current)`: the station clock is
past the song's length, so the picker draws the next song (counter + 1), or it is not (a sought sound that ended
early) and the song plays on from the clock (the #68 jump back).

**How announcements reach it.** The quest node (`questRadioAnnouncementNodeType`, run function `0x142E22BD0`) walks its
events: `queueAnnouncement` true: the station named by the event (`stanleys_..._closest_to_the_player` and the like
are resolved by the radio system to a station) gets the event in its **one-slot queue** (+0x1A0 / +0x1A8, overwritten
by a newer one) if the station's speaker matches; false: the release function at once (that is how Kurtz and
Stanley's 16 time checks cut into a song). The release function sets the pending request to "announcement" when the
station's announcement player (+0x1C0) is alive and no announcement runs; the next update stops the song, the station
waits for the scene to end and then draws its next song itself. While an announcement starts or plays (states 1, 3,
4) the radio system's song request (`0x140A0F4E0`) returns false and stores nothing; in state 5 it stores the request,
and the update drops it when the blip ends.

**Answers to the three questions of #70:**

1. *Does a song that NEXT forced count as a natural end when it plays out?* Yes. A forced song is state 0 like any
   other; when its sound ends the same checks run (queued announcement, blip counter, picker). The log shows it too
   (2026-12-15: forced "IBDY - Crustpunk", 2.5 min later `natural: Us Cracks - PonPon Shit`; a forced jingle, then
   `natural: Kartel Sonoro - Dagga`). A skip itself never passes the check: the request stops the old song and starts
   the new one inside the switch (state 2), so the "no sound plays" branch is not reached. The blip counter counts
   only songs the station's own picker drew, so forced songs also delay the engine's jingles.
2. *Can a queued announcement be detected or started on demand?* Not from script (no API, event or blackboard; the
   queue is a native field). Natively yes: the queue slot is readable, and the release the update performs at a song
   end can be performed earlier. It is the same function the quest node calls for announcements that are not queued,
   so the station takes the path it already takes in vanilla when such an announcement cuts into a song.
3. *Fallback (estimate from timers, let the song play out):* not needed with the plugin. Without it NEXT stays a plain
   skip; the setting's description says the plugin is needed.

**Design.** Native (BreachSolverNative 0.2.7, now CPModCore; module `CPRadioStations`, CPModCore DESIGN.md): a hook on the
station update (exact game build, signature plus three layout checks, else off) copies each station's state and "queued
and player alive" into a table after every update, and performs a release that a script asked for before the next
update (state 0, nothing pending, player alive; the slot is cleared only when the station accepted). Script API:
`State(station)`, `Queued(station)`, `PlayQueued(station)` (station = audio name). Choombox (`Talk.reds`,
`CBXTalkLogic` pure, mirrored in tests): `Skip` asks first, before a due jingle: with the setting **News and DJ talk on
NEXT** on, a block queued on the current station and the station in state 0, it calls `PlayQueued` instead of a song
request. Only blocks that would be heard: Stanley's stations need News and DJ talk on (his queue holds news or his
chatter), Att Rock and Growl FM need DJ talk. The song that was cut is remembered; when the station's first pick after
the block is that song again, it is replaced by a draw (no doubled song). `RequestSong` no longer sends a request the
station would refuse or drop (states 1, 3, 4, 5) and says so in a toast. The menu's status line starts with "On air:
news or DJ talk", "News or DJ talk due: NEXT plays it" or (setting off) "... due after this song".

**Corrections to earlier notes:** decision 3 and the comment on `Skip` said NEXT also cuts a running announcement; the
station refuses song requests then (log 2026-12-15 17:20: every request during a blip was lost too). The jingle rate
is an engine rule after all: a blip at a natural song end once the station's picker has drawn 3 songs since the last
one (measured earlier: 4 jingles in 10 songs). §1.5 "611 of 672 wait for the end of the current song [inferred]" is
now read from the code.

**Unverified in game:** that the release on request plays the scene like a natural release (expected: same function,
same arguments, only earlier); how long the cut song fades; whether the receivers report "None" or
"Gameplay-Devices-Radio-NoneTrack" during the block (the phase classifier counts it either way).

## Implementation notes (v0.3.10, issues #49, #55, #56)

### #49 / #55: songs without a length

**Cause.** All radio songs are Wwise *music segments* (`radio.bnk`, bank version 150: event -> Play action ->
`CAkMusicSegment` -> one `CAkMusicTrack` with one streamed Vorbis source). The sound engine sends `AK_Duration` for the
track's source, with the audio file's length. 26 events have a clip whose end trim is positive: the clip is longer
than its audio file, so Wwise loops the file to fill it, and for these no `AK_Duration` arrives (two songs seen in the
game: `mus_radio_05_pop_whos_ready`, `mus_radio_09_downtempo_miami_suicide`; every other song reported its length
within 0.5 s). The 26: `mus_radio_01_att_rock_mstr01`, `mus_radio_01_attrock_whos_ready`,
`mus_radio_02_aggro_ind_night_city_aliens`, `mus_radio_03_elec_ind_neuron`, `mus_radio_03_elec_ind_ppgame18`,
`mus_radio_03_electind_be_machine`, `mus_radio_04_hiphop_yugen_blakrok`, `mus_radio_05_pop_whos_ready`,
`mus_radio_06_minim_tech_delirium2`, `mus_radio_06_minim_tech_harm_sweaty_pit`, `mus_radio_08_jazz_generique`,
`mus_radio_08_jazz_solo_dancer`, `mus_radio_08_jazz_you_dont_know_what_love_is`, `mus_radio_09_downtempo_cyberpunk06`,
`mus_radio_09_downtempo_dub_dub_mix_ambient`, `mus_radio_09_downtempo_miami_suicide`,
`mus_radio_10_latino_muertothrash`, `mus_radio_10_latino_westcoast_till_i_die`, `mus_radio_11_metal_2`,
`mus_radio_11_metal_fueled_by_poison`, `mus_radio_11_metal_future_drags`, `mus_radio_11_metal_kevin`,
`mus_radio_11_metal_the_loop`, `mus_radio_11_metal_zurawie`, `mus_radio_14impls_djset_pyramid_edit`,
`mus_radio_15_overheated` (not all are on the dial). "Looping clip, no callback" is inferred from this match (both
observed songs are in the set, no other song lacked a length); the Wwise documentation was not consulted.

**Fix (script).** `base\sound\event\eventsmetadata.json` (CR2W `JsonResource`, root `audioAudioEventArray`) lists every
event with `maxDuration` in seconds. For a radio song it is the segment (clip) length: equal to the in-game length to
the ms for 7 of 12 Body Heat songs measured in game; for the other 5 the in-game value is the audio file's length, up to 1.5 s off.
`tools/gen_lengths.py` turns the WolvenKit serialization of that file into `Lengths.reds` (`CBXLengthTable`, 248
`mus_radio_*` events: songs and jingles); `EnsureLengths` seeds `m_lengths` from it, so `TrackLength` = the plugin's
length, else one seen earlier, else the table. Not used: loading the JSON resource at runtime through Codeware
(`audioAudioEventArray` is declared there); the generated table is simpler to test.

**Fix (plugin 0.2.6).** `Position` asks every live copy, newest first, and returns the first readable position;
`Duration` returns the longest length any copy ever reported (`fDuration`, else `fEstimatedDuration`), kept per
watched event, while a copy is live (so `IsLive` keeps its meaning); `Seek` seeks every live copy; a copy without a
readable position for 5 s that is older than 5 s counts as ended.

### #56: jingles as tracks

**Why `RequestSongOnRadioStation(station, <blip>)` did nothing** (2.51 exe 3.0.88.65183, disassembly with cdb): the
native (`0x141DF0720`) calls the radio system's request (`0x140A0F4E0`): find the station by name, store
`{track name, "is in the station's metadata tracks"}` as a pending request under a spin lock, return. The station's
update (`0x1409E6800` -> `0x1409E7CA0`) takes the request: a playing song is stopped and the name queued as the next
track; then `PlayTrack` (`0x1409E73E0`) first calls a check (`0x1409E6F40`) that accepts a name only if it is in the
station's `audioRadioStationMetadata.tracks` (station + 0x110 -> + 0x38) and, while the station's streamer filter is
on, has an `audioRadioTrack` entry with `isStreamingFriendly`. A blip fails, nothing starts, and the station restarts
its current song a moment later (the 0.3.5 observation). The same check runs on the current track in every update of
an idle station, and the next-track picker (`0x1409E6FE0`) draws from a shuffle bag of **indices** into that tracks
array (refilled with 0..n-1 when empty) and checks each candidate the same way.

**Design.** With "Jingle every N songs" > 0 and "Ads and jingles" on, `CBXSegments.ApplyTrackLists` appends each
station's original blips to its `tracks` array (and to its `_completed_` variants) and adds one `audioRadioTrack` per
blip (`primaryLocKey` = hash of the event name, streaming-friendly) to the track table. Then the plain song request
plays a jingle; it stays in the list while it plays, and the station moves on by its own clock and draws the next song
itself. Because the bag holds indices, the array never shrinks again in a session: switched off (or at session end)
the appended slots hold copies of the station's own songs. `CBXCatalog.AddJingles` lists the blips after the songs
(`jingle` flag, key = event-name hash, title `Jingle 01 F`); song draws exclude them (`IsUsable`), `DrawJingle` draws
among them by state weight, never the same twice in a row. Cadence (`CBXJingleLogic`): per station, songs played since
the last jingle; target N - 1, N or N + 1; any jingle heard on the station (requested, drawn by the game, or the
game's own between-song blip seen by the plugin) resets it. `Skip` and the shuffle modes' replacement play a due jingle
first; a jingle the game draws itself is kept when due, otherwise replaced by a song.

**Segment types per station (2.51).** Jingles: the 40 blip events (aggro_ind 4, elec_ind 5, hiphop 3, pop 3,
minim_tech 3, aggro_techno 3, jazz 5, downtempo 3, latino 3, metal 4, dark_star 4; none on att_rock, growl_fm,
impulse_fm, HKGN), 5.2 to 13.2 s; all can be played as tracks. News and DJ talk: 672 announcement events in
`radio_content.questphase`, each a `.scene` (voice lines) run by the quest system's announcement player, not a Wwise
event; they cannot go through the song request. Ads: no radio ads in 2.51; there are 32 TV ad events
(`amb_g_city_el_adverts_tv_en_*`, 8 to 19.6 s) and 9 TV channel bumpers with lengths in the event metadata, which the
same mechanism could put on a station (not done: TV sound, not radio content). Other: `radio_jingle_stanley_enter` /
`_exit` (6.9 / 4.0 s, device sounds).

**Unverified in game:** the receiver's reported name during a jingle (the event name's hash is expected, which the
catalog indexes; otherwise the plugin's blip detection and the "no track" phase cover it), what the vehicle song pop-up
shows then, and whether the station reads the replaced metadata arrays at once (the E1 and jingle-muting edits work
the same way).

## Implementation notes (v0.3.7, issue #54)

**Symptom.** The News and DJ talk switches muted nothing: no `segments: N announcement nodes` line in any log up to
the 0.3.6 work, and `segments applied: news false, ...; 0 announcement events muted`.

**How news and DJ talk play (2.51).** Not in the scripts: the decompiled bundle has no radio announcement API, event
or blackboard (only an unrelated `LOUD_ANNOUNCEMENT` malfunction). They are `questRadioAnnouncementNodeType` nodes in
`base\media\radio\radio_content.questphase`, run by the quest system: each node hands its `radioStationEvents` to the
engine's radio announcement player (exe RTTI: `questRadioAnnouncementPlayer`, `audioBaseRadioAnnouncementPlayer`,
`RadioAnnouncement_PlayScene`), which plays the `announcementScene` (a `.scene` with the host's lines) at the next
song boundary (`queueAnnouncement` true) or at once (false). Every one of the 672 events has `blockSignal` true; 611
are queued, the 61 immediate ones are Kurtz (44) and Stanley's time-of-day intros (`in_time_*`, 16) plus one district
result line (re-checked with WolvenKit.CLI 9.1.1, 2026-12-14). Event targets: `stanleys_radio_station_closest_to_the_player`
539, `maximum_mikes_radio_station_closest_to_the_player` 54, `kurtz_radio_station_closest_to_the_player` 44,
`radio_station_12_growl_fm` 35.

**When the questphase loads.** At a save load (the quest system), not at engine start: the only capture line in the
owner's logs (2026-12-14, a 0.3.5 build in a later game run) came during the loading screen, 5 s before
`Session/Ready`; a second save load in the same run produced no new load (the instance stayed alive, Choombox holds a
reference). In all earlier runs neither this callback nor the metadata's `Resource/Load` callback fired (the metadata
came from the depot fallback every time); in the later runs both fired. The runs differ in the installed framework
versions **[inferred cause]**.

**Changes.**
- `CBXService.EnsureQuestphase` (polled from `EnsureCatalog`, so from `Session/Ready` and the director tick): once per
  session `ResourceDepot.LoadResource(radio_content.questphase)`. Nothing captured yet, or the last capture came from
  the depot and the depot now returns another instance -> capture it and apply the switches. Captured by a load
  callback -> keep that one and only log whether the depot returned the same instance (settles the open question of
  #54 in the next test). The depot keeps loaded resources in a cache (Codeware has `RemoveResourceFromCache`), and
  the metadata from the depot already carried the jingle mute, so the depot instance is expected to be the live one
  **[inferred]**.
- `CBXSegments.CaptureQuestphase(res, source, fromDepot)`: the same instance twice keeps the first capture (its
  events may already be muted; re-reading would take blank scenes for originals). The log line names the source.
- **Mute = blank scene + `blockSignal` false.** RadioXL (MIT, read for mechanics only) states that `blockSignal` stops
  the station's music while the announcement plays and is released when the scene ends, so a blank scene with the
  block left set keeps the station on "No Track" for good **[RadioXL]**. 0.3.6 blanked only the scene, so muting
  would have silenced the station once the capture worked. Unmuted events come back from the untouched copy (scene
  and block).
- **Kurtz untouched** (`Classify`: speaker 3 -> Other): his 44 events target a station that is not on the dial (no
  `RadioStation` record), are not queued, and include quest alerts (`q_yellow_alert_*`). RadioXL leaves him alone for
  the same reason. Split now: News 528, DJ talk 99 (Max Mike 54, Ash 35, Stanley fluff 10), untouched 45.

**Not changed:** a segment the station queued before the switch went off is not recalled (no script API sees the
queue). No skip-based fallback: whether a forced song stops a running announcement scene is unknown, and a skip
during a long non-song phase could cut jingles the player wants.

**Checked:** redscript 0.5.32 0 errors, 1.0.5 only the 48 known framework errors. Python tests: 103 (new: mute clears
the block, capture paths, Kurtz cases, `EnsureQuestphase` session gate).

**In-game test (0.3.7, Debug log on):**
1. Load a save: `segments: radio questphase captured (at load ...)` or `(resource depot)` with 672 events (news 528,
   ads 0, DJ talk 99, untouched 45), and a line saying whether the depot returned the same instance.
2. News off (Mod Settings or the menu header): `segments applied: news false, ...; 528 announcement events muted`.
3. Listen to a Stanley station (e.g. Body Heat Radio) for 15-20 minutes without skipping: songs keep playing, no
   long silence, no Stanley news (`between songs:` lines show only short phases).
4. News on again: news returns within one of his 12-minute cycles.
5. DJ talk off: Morro Rock Radio (Maximum Mike) and Growl FM (Ash) keep playing songs, no host talk.

## Implementation notes (v0.3.6, issues #49, #50, #51)

Owner test of 0.3.5 (2026-12-14): no jingles, ads or news between songs; NEXT sometimes pauses and restarts the same
song; a "between songs" text flashes (#50). The track bar's knob sometimes stays grey after a pick in the list (#49).
Wanted: the game's radio key for everything, F7 / F8 removed (#51).

### #50: what 0.3.5 did when a segment was due

NEXT drew the next song as a fallback, then (action 1 / 3) called `RequestSongOnRadioStation(station, <blip event>)`
or (action 2, never reached in the test) sought the current song to its end. The 2026-12-14 log (Body Heat Radio on
the Radioport, plugin loaded, all 40 blip events watched): 8 jingle requests, not one blip seen live by the plugin
(no `jingle playing` line); every request ended with `done (NEXT pressed again)` 1 to 3 s later, because the owner
heard a short pause and then the **same song again**. So the song request does not play a blip **[inferred: the
station drops the non-song request and posts its current song again; the station state is the song and its start,
receivers only select a station through a Wwise switch]**. The 2.51 scripts have no other way to start a blip
(0.3.4 notes). The seek-to-end path: in the 0.3.0 test log (2026-12-13) Lizzy Wizzy - 4ÆM was sought to 1 s before
its end and the Radioport kept reporting it for three more minutes (34 s of them with the menu closed and the game
running) **[inferred: the station keeps its own clock; the sound's end does not end the station's song]**, so letting
a song "end" would leave silence. Both paths are removed: `CBXCadence`, `keepSegmentsOnSkip`, `segmentEvery`, the
jingle and cadence state of the director and the `on NEXT` count of the status line. NEXT is a plain skip. Stale
keys in Mod Settings' user.ini are ignored. Native route for an on-demand jingle: #56.

**Natural flow with Choombox.** Choombox changes nothing between songs while the switches are on (log: `0
announcement events muted, jingles muted on 0 stations`); a natural transition is only replaced by a song (shuffle
modes, OFF, VIP) after the station already started it, so whatever came before it played. The logs hold only eight
natural song changes in all sessions (the owner skips), none after a phase of 2 s or more, so the game's jingle rate
is still unmeasured. **Found:** the radio questphase is never captured (no `segments: N announcement nodes` line in
any log), so News and DJ talk mute nothing (#54).

**"Between songs" flash.** The menu showed "Between songs" whenever the receiver reported no catalog track, which it
does for about 0.5 s after every song change (`Gameplay-Devices-Radio-NoneTrack`). Now the title stays on the song
asked for (`CBXSystem.RequestedTrack`, up to 3 s) or on the last song for up to `CBXSegmentLogic.GapSeconds()`
(2 s); only a longer phase shows "Between songs".

**Debug lines added.** `next (<source>): <song> on <station>, mode <mode>` per skip; `no track: "<name>" on
<station> (...)` when the receiver stops reporting a song; every `natural:` / `ours:` line ends with what came before
it (`(after 0.5 s of "...": a song change, not a segment)`, `(after jingle, 6.2 s)`, `(after news, 41.0 s)`);
`between songs:` lines name what the receiver reported during the phase; a jingle the plugin sees logs what the
receiver reported meanwhile.

### #49: grey track bar after a pick

The bar is usable when `CBXSeek.Position(event) >= 0` and `Duration(event) > 0`. CPRadio answers for the newest
instance of the event that has not ended. A station's song can have several instances: every receiver tuned to the
station posts it [corrected in 0.3.33: the station posts it once for all receivers, and again after a time unheard]
(world radios and elevators select a station through the `radio_station` switch on their `radio`
emitter, the Radioport through `radio_port_station` on `pocket_radio_emitter`), and the plugin's log shows the same
song event posted again within seconds (2026-12-13: one event at :41.9, :56.6 and :58.2). Some posts never report a
length: in the 0.3.5 log `song end possible false` (length unknown) appears for forced songs 1 to 8 s after they
started, while others had a length after about 1 s. Which part was missing in the owner's case is not in the log
(0.3.5 did not log the bar).

0.3.6: `CBXSystem.TrackLength` remembers a song's length once any instance reported it and serves it when the newest
instance has none; the director samples two catalog tracks per tick plus the current one (all in about 25 s), so the
stations' songs are mostly known before a pick. A missing **position** cannot be fixed from script (the plugin chooses
the instance): native follow-up #55 (position from the newest instance that has one, length from any, seek all). The
bar's hover text says which part is missing; `track bar: <title>: position ..., length ... -> usable | grey` is
logged on every change (at most six per song). After a seek the director logs whether the station moved on when the
sound should have ended (`seek: ...`), to settle the clock question above. On foot and in a car the path is the same
[unverified whether the vehicle receiver posts differently].

### #51: radio key gestures

**Vanilla (2.51 scripts, `r6/config/inputContexts.xml`, `inputUserMappings.xml`).** On foot the action is
`PocketRadio` (Z, D-pad left; `overridableUI="pocketRadio"`), in vehicles `VehicleInsideWheel` (R, right shoulder;
`overridableUI="radio"`); both have `<hold ... timeout="0.3"/>`. Tap: `PlayerPuppet.OnAction` calls
`PocketRadio.HandleInputAction`, which returns while mounted (except `MetroRide`) and queues `RadioToggleEvent` on a
release within 0.2 s; `VehicleComponent.OnAction` (listener registered on the player at every player mount, so also
for passengers and the metro) does the same for `VehicleInsideWheel`, only without the vehicle tag
`VehicleBlockRadioInput` and while `UIGameData.Popup_Radio_Enabled` is set, and with the game's cycling option queues
`VehicleRadioEvent(toggle)` (next station) instead. Hold: the player state machine (`PocketRadioWheelDecisions` /
`VehicleInsideWheelDecisions`, `IsActionJustHeld`) enters the quick-slot hold state, which queues
`QuickSlotButtonHoldStartEvent` for `PopupsManager` (0.2.0 notes).

**Implementation.** `@wrapMethod(PocketRadio) HandleInputAction` (on foot or metro) and `@wrapMethod(VehicleComponent)
OnAction` (`VehicleInsideWheel` only, radio not blocked) skip the vanilla code while the gestures are on
(`CBXService.GesturesReady`: setting on, Choombox enabled, session and catalog ready; read-only) and hand each press
or release with its engine time to `CBXSystem.OnRadioKey` in a new `CBXRadioKeyCallback`, next frame (thread rule).
`CBXGesture` (pure, `RadioControl.reds`, mirrored in `tests/choombox_ref.py`): phases idle / pressed / released once /
used up; a press held for the hold time is a hold, a second press within the window after a release is a double tap
(acts on the press), otherwise the tap acts when the window has passed. `Update(now)` runs before every press or
release, so a late timer is decided first; one `DelayCallback` (not affected by time dilation) per pending decision,
stale ones dropped by a generation counter. Presses closer than 50 ms count once (on the metro both actions may report
the key); a press while a release is missing (the menu took it) starts a new gesture. Actions (0.3.9, issue #65, pure `CBXGesture.RadioAction`): with "Swap tap and double tap" off (default; 0.3.10, in 0.3.9 "Tap turns the radio on/off" on) tap =
`ToggleRadio()` (the PLAY / STOP path) and double tap = `Skip("radio key")`; swapped, the other way round (0.3.6). Next
song with the radio off is `ToggleRadio()`. Hold = `OpenMenu`. The game's own 0.3 s hold still reaches `PopupsManager`: `CBXRadioLogic.RadioHoldAction` swallows it with
the gestures on (and leaves the hold state at once with `RadialWheelCloseRequest`), opens Choombox with the gestures
off and "Hold opens Choombox" on, else runs vanilla (also for a blocked vehicle radio: "action blocked"). Wrapping the
state machine's `EnterCondition` instead would avoid the hold state entirely, but the `PopupsManager` route is the
one already tested in the game since 0.2.0. F7 / F8 removed: `r6/input/choombox.xml`, the `EInputKey` settings and
`CBXInputListener`; Input Loader is no longer needed. Settings: `radioKeyGestures` (true), `doubleTapWindow` (0.3 s,
0.15-0.6, clamped 0.1-1.0), `holdTime` (0.5 s, 0.3-1.5, clamped 0.2-3.0), `replaceRadioMenu` kept (now "Hold opens
Choombox (gestures off)").

**0.3.8 fix (in-game finding):** every hold counted as a tap. Ending the game's hold with `RadialWheelCloseRequest`
makes the game report a release of the radio action about 0.34 s after the press while the key is still down, and no
real release follows (owner's debug log). The gestures waited for `holdTime` (0.5 s), saw that false release first
and decided "tap". Now the `PopupsManager` hook also hands the swallowed hold over (`CBXQueueRadioHold`, next frame,
`CBXSystem.OnRadioKeyHeld`) and `CBXGesture.GameHold` makes it the hold: phase "pressed" becomes "used up" (the false
release then only ends the gesture), or a press of at least 0.25 s whose false release came first. A short tap never
sees a game hold. `holdTime` stays as the fallback where the game does not report a hold.

**Checked:** redscript 0.5.32 0 errors, 1.0.5 only the 48 known framework errors (none in Choombox; a probe error
in `Hooks.reds` was reported by both). Python tests: 101.

**In-game test checklist (0.3.6, Debug log on, plugin deployed):**

1. On foot, Radioport playing: tap the radio key: about 0.3 s later the next song (toast), no vanilla on/off; log
   `radio key pressed (on foot)`, `radio key: tap -> next song`, `next (radio key): ...`.
2. Double tap: radio off; again: on (last station). Log `radio key: double tap -> radio off` / `on`.
3. Hold for half a second: the Choombox menu, no vanilla radio popup flashing; Esc closes it; no stuck input.
4. Radio off, single tap: radio on.
5. 1-4 in a car as driver (and as a passenger); a police car or driver combat keeps the vanilla key ("blocked").
6. Mod Settings: gestures off: vanilla tap, hold opens Choombox; "Hold opens Choombox" off as well: the game's radio
   popup. Changing the double tap window and hold time takes effect without a restart.
7. Metro (if reachable): one press is one action; the train's radio follows.
8. NEXT TRACK in the menu ten times quickly: never a pause with the same song again; the title does not flash
   "Between songs".
9. A jingle station (Pacific Dreams) for 20-30 minutes without skipping: `natural: ... (after ...)` and `between
   songs:` lines and the status line show whether and how often jingles and news play.
10. Track bar after picks in the list, on foot and in a car, several times (the playing track, one on another
    station): the knob is usable; if it reads 0:00 and does not react, the hover text and `track bar: ... -> grey` say what is missing.
11. Drag the knob near the end of a song: `seek: the station moved on ...` or `seek: ... still reports it`.

## Implementation notes (v0.3.5, issue #14)

*Superseded by 0.3.6: the mechanisms below did not work in the game and were removed (see the v0.3.6 notes).*

Owner correction (2026-12-13) of 0.3.4's "Next track: play a station jingle first": not a jingle on every NEXT, but
segments about as often while skipping as when songs run on their own (if every ~5th track would be a jingle or DJ
bit in vanilla, pressing NEXT repeatedly should bring one about every ~5th time).

**Settings.** `keepSegmentsOnSkip` (Bool, default true) replaces `jingleOnNext`; `segmentEvery` (Int 2-10, default
4). The old key in Mod Settings' user.ini is ignored.

**Cadence model** (`CBXCadence` in Segments.reds, pure, mirrored in `tests/choombox_ref.py`; bookkeeping in
`CBXSystem`):

- *Song count per station* (`m_cadSongs`, catalog station index): +1 for every song the station starts itself
  (`natural:`), every skip and menu pick (`Play` with a reason other than `auto`; a replacement is not counted twice).
  Reset to 0 by any segment counted on that station (status-line counts: jingle seen by the plugin, classified
  phase) and by a jingle NEXT requests. A new jitter (-1, 0, +1, `Jitter`) is drawn at each reset.
- *Jingle target:* `JingleTarget(segmentEvery, jitter)` = N±1, at least 1. With the song playing counted, N songs
  pass between two jingles; over many presses the mean is N (unit test: simulation, 20 000 presses).
- *Announcement due* (`AnnouncementDue`): host interval from the 2.51 questphase (Stanley 720 s, Maximum Mike 720 s,
  Ash 600 s; Kurtz and the police are not shaped: Kurtz's events are not queued), measured from the host's last
  announcement heard (Stanley: one clock for all his stations, his loop picks the closest one; Mike / Ash: their
  station) or, before the first one, from the session's first radio-on tick; only while the host's switch is on
  (Stanley = News, Mike / Ash = DJ talk). A try that brought nothing is retried after 180 s (`RetrySeconds`).
  [Inferred: the script cannot see whether an announcement is really queued; no API or event for it in the 2.51
  scripts.]
- *NEXT* (`NextAction`): option off or no song playing (a segment is running: NEXT cuts it) -> song. Announcement due
  -> `ActionEndSong` when the plugin knows the song's length, else `ActionJingleThenAnnouncement` when the station has
  jingles and "Ads and jingles" is on, else fall through. Jingles available and count >= target -> `ActionJingle`.
  Otherwise the song.

**Mechanisms** (one state machine, the 0.3.4 `m_jingle*` fields plus `m_jingleAction`):

- Jingle: the 0.3.4 transport unchanged (`RequestSongOnRadioStation(station, blip)`; stage 1 confirm 2.5 s, stage 2
  plugin "no song 3 s after the jingle" or 25 s timeout; fallback = the skip's draw).
- Jingle then announcement: the same, but stage 2 has no 3 s rule and a 180 s timeout, so a queued announcement after
  the jingle is not cut.
- Song end: `CBXSeek.Seek(song, length - 1500 ms)` (plugin); stage 1 waits up to 5 s for the receiver to leave the
  song or the event to end, else the fallback song; stage 2 waits up to 180 s for the station's next song. The next
  song is then a natural transition (the mode applies; Vanilla keeps the game's pick). [Unverified: that the station
  continues on a sought song's end; radio.md lists this as open since 0.3.0.]
- NEXT during any of these cuts it and plays the song (no second segment).

**Status line:** `CadenceStatus` appends `Next jingle in ~N songs` / `Jingle on the next skip` / `News due` / `DJ talk
due` for the current station while the option is on.

**Unverified in game:** everything in the 0.3.4 list, plus the seek-to-end path, whether a queued announcement plays
after a requested jingle, and whether 4 matches the game's real jingle rate (the status line with the option off and
no skipping measures it; set the slider to match).

**In-game test checklist (0.3.5, Debug log on, plugin deployed):**

1. Pacific Dreams, press NEXT every ~20 s for 5 minutes: about every 4th press a toast "station jingle", the log has
   `keep segments: ... songs 4 of ~4 ... -> action 1` and `requested jingle ...`; the status line counts down
   `Next jingle in ~N songs`.
2. Slider at 2: a jingle about every other press. Ads & jingles off: never (`action 0`).
3. After 12+ minutes on a Stanley station: the status line says `News due`; NEXT logs `news due on ..., letting
   <song> end` and the song jumps to its end; news (or the game's next song) follows. Without the plugin: a jingle
   first (`an announcement is due after it`).
4. Att Rock after 12+ minutes (plugin): `DJ talk due`, NEXT lets the song end, Maximum Mike should follow.
5. Natural playback (no skips) for 15 minutes: the log has no `keep segments` lines.

## Implementation notes (v0.3.4, issue #14)

Owner request (2026-12-13): verify that jingles, idents, news and DJ talk really play; they seemed rare.

**What the log showed.** The 2026-12-13 log had two `segment/none` lines and one "natural ... after a segment". All
three are **not segments**: the receiver reported `Gameplay-Devices-Radio-NoneTrack` for about 0.5 s right after a
forced song (skip) and after tuning to a station. In that session almost every song change was a skip (5 natural
transitions in the whole log), so the station hardly ever reached a song boundary where a queued segment or a jingle
could play. So the log says nothing yet about how often segments play; 0.3.4 makes that visible.

**1. Jingle first on NEXT** (Mod Settings "Next track: play a station jingle first", default off). Searched for a way
to start a blip on demand: the 2.51 scripts have no blip API (`AudioSystem`: `Play`, `PlayOnEmitter`, `Stop`,
`Switch`, `RequestSongOnRadioStation`, `RequestSongOnPlaylist`; no receiver method). `AudioSystem.Play` on the player
would play the jingle *over* the running song. The pure-script route is `RequestSongOnRadioStation(station,
blipEventName)`: the same call that forces songs, given the jingle's Wwise event. Whether the engine accepts a
non-song event there is **unverified**; a hint that it might: quest node `questRadioSongNodeType` forces
`mus_radio_01_attrock_whos_ready`, which is in no station's list. No native was added: posting the event through
Wwise directly (CPRadio) would also overlay it on the song, and stopping the station's song from native code would
need more engine internals. Flow (`CBXSystem.StartJingle` / `UpdateJingle`):

- NEXT draws the next song as before (kept as the fallback), then, if `WantsJingle` (option on, "Ads and jingles" on,
  the station has blips, a song is playing), requests a random blip of the current station (original list, also when
  muted in memory) and waits.
- Stage 1 (up to 2.5 s): with the plugin, the jingle must be seen live; without it, the receiver must stop reporting
  the song. Otherwise the fallback song plays at once (`jingle-first: ... playing the next song directly`).
- Stage 2: the station starts its next song by itself when the jingle ends; the director then handles it as any
  natural transition (Vanilla keeps the game's pick, shuffle modes replace it). Fallbacks: plugin, no song 3 s after
  the jingle ended; any case, no song within 25 s.
- NEXT again during the jingle cuts it (no second jingle). Station change or radio off drops the state.

**2. Status line** (bottom of the menu, `CBXSegmentStats` per session): counts jingles, news, DJ talk (and other)
with "N min ago" (engine time, which keeps running while the menu pauses the game; there is no wall clock in script).
Classification (`CBXSegmentLogic.ClassifyPhase`, mirrored in `tests/choombox_ref.py`): a *phase* starts when the
receiver reports a name that is no catalog track and ends when the next song starts.

- Shorter than 2 s: a gap (song change, tuning), not counted.
- With the plugin (BreachSolverNative's CPRadio): all blip events of the dial stations are registered
  (`CBXSeek.WatchBlips`); every tick asks whether one of the *current* station's blips is live (`IsLive` = length
  reported or position known). A jingle is counted when it starts, even if the receiver kept reporting the song. A
  phase with a jingle counts only if it lasted 30 s or more (an announcement followed).
- Without the plugin: a phase under 20 s on a station with jingles is a jingle **[inferred]**.
- Otherwise the kind follows the station's host (`audioRadioStationMetadata.speaker`): Maximum Mike, Ash, Kurtz = DJ
  talk; Stanley = news (his rare `in_fluff` chatter is counted as news here). Phases cut by tuning or radio off are
  not counted.
- Debug log: `between songs: <kind> (<length>, <how>) [counts: ...]` and `between songs: jingle <event> on <station>
  (played by the game | requested by NEXT), length <ms>`.

**3. Frequency answer:** §1.5.

**Unverified in game:** that the receivers report a non-track name during jingles and announcements (or keep the
song's name); that `RequestSongOnRadioStation` plays a blip event and the station continues with a song afterwards;
the blip lengths (the 20 s threshold is a guess); that in-game radio blips go through the hooked `PostEvent` path
(tracks do, verified 2026-12-13).

**In-game test checklist (0.3.4, Debug log on, plugin deployed):**

1. Log after loading: `jingles: 11 dial stations have jingles; 40 jingle events registered with the plugin` (2.51: 11
   stations, 3-5 jingles each).
2. Let a jingle station (e.g. Pacific Dreams) play 30 minutes without skipping. Open the menu: the bottom line counts
   jingles / news; the log has `between songs:` lines with lengths.
3. Turn the option on, press NEXT on Pacific Dreams: toast "station jingle", a jingle, then a song. Log
   `jingle-first: requested ...`, `playing after ...`, `done (the station started its next song: ...)`. If the log
   says `the jingle did not start` / `the receiver still reports the song`, the engine refuses blips this way.
4. NEXT on Att Rock (no jingles): plain skip. "Ads and jingles" off: plain skip.
5. Press NEXT twice quickly: the second press cuts the jingle and plays a song.

## Implementation notes (v0.3.0, issues #21 and #14)

Two owner requests (2026-12-13): seek within the current track, and a more game-native menu.

### A. Track bar and seek (issue #21)

**Why native code.** The 2.51 scripts have no call that reads or sets a radio track's position or length (0.1.1
notes). The position lives in Audiokinetic Wwise, which is linked statically into `Cyberpunk2077.exe`.

**Reaching Wwise.** RED4ext's address database (`bin/x64/cyberpunk2077_addresses.json`, about 1.0 M entries, 76
named) stores per entry a 32-bit `hash` and a `secondary hash` = SHA-256 of the function's **MSVC decorated name**
(checked against the named entries, e.g. `wWinMain`, `??0DefaultAllocator@memory@red@@QEAA@XZ`). Hashing decorated
names built from the public Wwise SDK signatures finds the Wwise functions: `AK::SoundEngine::PostEvent` (ID, char,
wchar overloads), `SeekOnEvent` (ms / percent, ID / name), `GetSourcePlayPosition`, `GetSourcePlayPositions`,
`Query::GetPlayingIDsFromGameObject`, `GetEventIDFromPlayingID`, `MusicEngine::GetPlayingSegmentInfo`,
`GetIDFromString` and more. The signatures match Wwise 2019.2 or later (`SeekOnEvent` takes a playing ID).

**How the game plays sounds (2.51, from the disassembly).** Only three call sites call `PostEvent(ID)`, all in the
game's audio layer. The main one (a sound-event instance) posts with flags `0x19` (`AK_EndOfEvent | AK_Duration |
AK_SpeakerVolumeMatrix`) plus `AK_EnableGetSourcePlayPosition` for some sounds, a callback that stores the length
(`fDuration`) in the instance and clears the playing ID on end, and then calls `SeekOnEvent(event, object, start
offset, false, playingID)` when the instance has a start offset (tuning into a song that is already running). The
game also has its own "play position" helper on top of `GetSourcePlayPositions`. So seeking a playing song by playing
ID is something the game does itself.

**Plugin.** Module `CPRadio` in BreachSolverNative 0.2.4, now CPModCore (`mods/cpmodcore/native/src/Radio.cpp`): one hook on
`PostEvent(ID)`. For events a script registered with `Watch(eventName)` it adds `AK_EnableGetSourcePlayPosition` (and
`AK_Duration | AK_EndOfEvent` with a forwarding callback wrapper that drops the added types, so the game's callback
sees exactly what it asked for) and records playing ID and game object. `Position` = `GetSourcePlayPosition`,
`Duration` = the `AK_Duration` callback's `fDuration`, `Seek` = `SeekOnEvent(event, object, ms, false, playingID)`.
Every other sound passes through untouched (one lock-free set lookup). Why the existing plugin: it already has the
static-native recipe that works on 2.51, the address resolver and the build guard (`check-addresses.py` now also
verifies the four Wwise entries by their decorated names), and CPModLog lives there; a second DLL would duplicate all
of that. The Wwise hashes are optional: if one is missing (another game version), only CPRadio switches off.

**Self-test (main menu, 2026-12-13, game 2.51).** A temporary script registered
`mus_radio_01_att_rock_heaven_ho`, started it with `AudioSystem.Play`, then: position 5.9 s and length 184.0 s after
6 s; `Seek(90 s)` accepted, position 92.9 s three seconds later; `Seek(10 s)` accepted, 11.9 s two seconds later;
after `Stop` the instance is gone (-1). The game's callback was wrapped (game flags 25 -> 1048601), the event ID
from the game matched FNV-1 of the lower-case name, and the game shut down cleanly.

**Script side.** `Seek.reds` (`CBXSeek`) wraps the natives behind `@if(ModuleExists("CPRadio"))` and has an
`@if(!...)` twin that answers "unknown", so Choombox compiles and runs without the plugin. `CBXService.EnsureCatalog`
registers all catalog tracks once (`WatchCatalog`). The menu reads position and length on open and on every
director tick (0.5 s while open), shows the bar only when the plugin is ready and a track is known. 0.3.12 (#69): never grey; while the
position or length is not known it keeps the Default look at 0:00 (hover text "length not known yet"), and a press does
nothing (`m_trackShown == 2` gates the drag), e.g. when the song started before registration. A press on the bar starts a drag with the 0.2.1
mouse capture; the knob and its time follow the cursor; the release seeks once (`CBXRadioLogic.SeekTarget`, never
later than 1 s before the end). Pure helpers (`BarFraction`, `SeekTarget`, `TrackFraction`, `FormatTime`) are
mirrored in `tests/choombox_ref.py`.

**Seek to the end (0.3.11, issue #68).** The station's own clock does not follow a seek, so when the sought sound ends
the station plays the song on from its clock (heard as a jump back). `FinishTrackDrag`: a target within 3 s of the end
(`CBXRadioLogic.SeekToNext`) skips to the next song instead of seeking. `CBXDirector.CheckSeekEnd` (director tick):
when `SeekSoundOver(now, m_seekEnd)` (about a quarter second before the sound's end) and the station still reports the
song, it calls `Skip("seek ended")`.

**Open (owner test):** the game's radio station keeps its own idea of the song's progress for tuning in mid-song;
whether it follows a seek (tune away and back after a seek) and whether the next song still starts when the sound
ends is unverified. The bar for the Radioport and the metro is unverified too (same Wwise path expected).

### B. Game-native look (issue #14)

Studied the game's own widgets (WolvenKit CLI: `settings_main.inkwidget`, `settings.inkstyle`, `main_colors.inkstyle`,
`dialogs_popups.inkstyle`, `vehicles_radio.inkwidget`, `atlas_shapes_sync.inkatlas`):

- **Settings rows and selectors:** `cell_bg` fill bound to `Button.bgColor` / `Button.bgOpacity` and `cell_fg` frame
  bound to `Button.frameColor` / `Button.frameOpacity` (style `settings.inkstyle`); labels `Button.textColorB`
  (SupRed) / `Button.textColor` (Blue). States: Default (dark fill, red frame 0.3), Hover (FaintBlue fill, Blue
  frame, label turns blue), Press (stronger), Selected (ActiveBlue frame), Disabled (grey).
- **Slider** (`settingsSelectorInt`): thin line, knob = `cell_bg` (`Button.knobBgColor`) + `cell_fg`
  (`Button.knobFrameColor`) with the value text inside; `arrow_rect_fg` / `arrow_rect_bg` arrows tinted
  `MainColors.PanelBlue`.
- **Category header** (`settingsCategory`): band `Fullscreen_PrimaryBackgroundDark` 0.4, 3 px `MildBlue` line on
  top, white label at 0.6.
- **Scrollbar:** 8 px track `DarkRed` 0.4, handle `Red`.
- **Radio list item** (`vehicles_radio.inkwidget`): `rect_shape_fg` border in Blue at 0.5 and four 4x34 bars
  (`IconPart1..4`, animated) next to the playing station.

| Before (0.2.1) | After (0.3.0) |
|---|---|
| Flat `inkRectangle` boxes in Codeware theme colours, own hover (opacity +0.3) | The game's `cell_bg` / `cell_fg` atlas parts with the Settings style states (Default / Hover / Press / Selected / Disabled) |
| One "now playing" text line | Receiver line, station (large, cyan), track (red), equaliser bars |
| MODE button, NEXT / UP / DOWN buttons, position text | `<` MODE `>` selector, NEXT TRACK under PLAY / STOP, list header with position, Settings scrollbar (click = page) |
| 20 volume cells, - / +, % text | Settings slider with the value in the knob, `<` `>` arrows (same 5 % steps, same mouse capture and deferred save) |
| No seek | Track bar (Settings slider look) with the elapsed time in the knob and the total time |
| Rows: flat red highlight on the cursor | Station = category band with accent line and expand arrow; track = indent line; cursor = Settings hover fill and frame; playing = Selected (cyan) title and equaliser |
| Two fixed hint lines | The game's button hints (Select, Close) and one description line for the control under the cursor |

Kept: F7 and the radio-key menu, PLAY / STOP, volume, track state cycle (ON green, VIP gold, OFF grey), weights,
keyboard / gamepad navigation, the caches (a hover redraws two rows). The list shows 12 rows (was 14).

**Not reused as library widgets, and why:** the Settings selectors and sliders (`settingsSelectorInt` etc.) come with
controllers (`SettingsSelectorController*`) that bind to a `ConfigVar` and write user settings themselves (the issue
#20 rule forbids settings writes inside menu callbacks), and their 900 px rows do not fit a popup. Instead the same
atlas parts, style sheet, properties and states are used on our own widgets. Reused as they are: Codeware's
`InGamePopupHeader` / `InGamePopupFooter` (the game's notification plate and vignette) and the game's
`buttonhints.inkwidget` (through Codeware's `ButtonHintsManager`).

**Unverified in game:** that style states set on a parent canvas reach the bound children (Codeware's `PopupButton`
relies on it), the arrow mirroring (`inkBrushMirrorType.Horizontal`), the 90 degree rotation of the expand arrow, the
equaliser animation while the game is paused, and the hint label `UI-UserActions-Select`.

**Checked:** redscript 0.5.32 and 1.0.5, each with and without the plugin's `.reds`, with all repository mods
(better-hacking, ssf and loot-and-crafting from the last commit) plus Codeware 1.22, ArchiveXL, TweakXL, Mod Settings:
0.5.32 0 errors (warnings only in Codeware and netwatch-bypass), 1.0.5 48 errors, all in Codeware / Mod Settings
sources (baseline), 0 in our files; a probe error in a Choombox file was reported (bodies are type-checked). 59
Python tests.

**In-game test checklist (0.3.0, Debug log on, plugin 0.2.4 deployed):**

1. Log after loading a save: `track bar: CPRadio 0.2.4: ready; ... track events registered` with about 195-200
   events, and `BreachSolverNative.log` shows `radio: hook on AK::SoundEngine::PostEvent installed`.
2. Car radio: let a new song start, open the menu: the bar shows elapsed / total, the knob moves every half second.
3. Drag the knob to the middle and release: the song jumps there (debug line `seek ... ok`). Click near the end: it
   jumps to at most one second before the end; when the song ends, the next song starts as usual.
4. After a seek, tune to another station and back (TUNE): at which position does the song continue? (Tells whether
   the game's station clock follows a seek.)
5. Radioport on foot: same as 2 and 3.
6. A song that was already playing when the save loaded: bar at 0:00 (red, no drag), description "length not known yet"; the next song
   works.
7. Without the plugin (move `red4ext/plugins/BreachSolverNative` out): the menu opens, no bar, no errors.
8. Look: buttons, rows and sliders look like the Settings menu (red at rest, cyan on hover), station headers have the
   dark band, the scrollbar pages on click, the equaliser bounces next to the playing station and track, the hints at
   the bottom show Select and Close, the description line follows the hovered control.
9. Everything from the 0.2.0 checklist still works (radio key, PLAY / STOP, volume drag with capture, F7, weights,
   track state cycle, keyboard / controller).

## Implementation notes (v0.2.0, issue #14 owner requests)

Three requests after the first in-game test: the radio key opens Choombox, a PLAY / STOP button, a volume bar.
Checked against the decompiled 2.51 bundle and `r6/config/settings/options.json`. New file `RadioControl.reds`
(`CBXRadioLogic` pure, `CBXRadioControl` game calls); changes in `Hooks`, `Director`, `Menu`, `Settings`.

**How vanilla opens its radio menu (2.51).** Holding the radio key puts the player state machine into a quick-slot
hold state: `VehicleInsideWheelDecisions` / `VehicleInsideWheelEvents` for the vehicle action `VehicleInsideWheel`,
`PocketRadioWheelDecisions` / `PocketRadioWheelEvents` for the on-foot action `PocketRadio` (enter condition
`IsActionJustHeld`; not in a vehicle unless on the metro; not while the Radioport is restricted). `QuickSlotsHoldEvents.
OnEnter` queues `QuickSlotButtonHoldStartEvent(dPadItemDirection)` on the player. `PopupsManager.
OnQuickSlotButtonHoldStartEvent` then calls `TrySpawnVehicleRadioPopup` (direction `VehicleInsideWheel`; needs
`UIGameData.Popup_Radio_Enabled`, else "action blocked") or `TrySpawnPocketRadioPopup` (direction `PocketRadio`); both
spawn `vehicles_radio.inkwidget` (`VehicleRadioPopupGameController`) if `CanShowExclusivePopUp()` and
`Popup_Radio_IsShown` is false. The popup leaves the hold state when it closes by queueing
`PSMPostponedParameterBool("RadialWheelCloseRequest", true)` on the player (`QuickSlotsHoldDecisions.ToQuickSlotsReady`).

**Tap vs. hold.** Taps never reach that event: `VehicleComponent.OnAction` (vehicle, `VehicleInsideWheel`) and
`PocketRadio.HandleInputAction` (on foot, via `PlayerPuppet.OnAction`) measure press → release; a release within
0.2 s queues `VehicleRadioEvent(toggle)` (when `/gameplay/radioport` `radioport_enable_cycling` is on: next station)
or `RadioToggleEvent` (on/off). A longer press does nothing there. So intercepting the hold event leaves taps vanilla.

**Replacement.** `@wrapMethod(PopupsManager) OnQuickSlotButtonHoldStartEvent`: for the two radio directions it asks
`CBXSystem.WantsRadioKey` (`CBXRadioLogic.InterceptRadioHold`: Choombox enabled, setting on, vanilla popup not shown,
`CanShowExclusivePopUp()`, and for the vehicle key also `Popup_Radio_Enabled`) and then `OpenFromRadioKey()`. When the
menu opens it returns without calling the wrapped method (no vanilla widget is created, so no flicker) and queues the
`RadialWheelCloseRequest` itself at once, so the player state machine never stays in the hold state (and its radial
input context) even if the popup failed to attach. In every other case (other directions, setting off, blocked
vehicle radio, catalog not loaded, scene) the wrapped method runs unchanged. F7 is unchanged (`ToggleMenu`); both paths
share `OpenMenu` with a re-entrancy guard. The radio key does not close the menu (Esc / B / F7 do).

**PLAY / STOP.** The vanilla popup's own calls (`VehicleRadioPopupGameController.Activate`):
`QuickSlotsManager.SendRadioEvent(false, false, -1)` ("No station": vehicle radio off via `VehicleComponent.
OnVehicleRadioEvent` → `ToggleRadioReceiver(false)`, Radioport off via `PocketRadio.HandleVehicleRadioEvent` →
`TurnOff`) and `SendRadioEvent(true, true, uiIndex)` (on, tuned). PLAY resumes the station the director last saw
playing, else the vehicle's `GetCurrentRadioIndex()`, else dial 0 (`CBXRadioLogic.ResumeStation`). Blocked when the
vehicle has `VehicleBlockRadioInput` or `Popup_Radio_Enabled` is false, or the Radioport is restricted (toast). The
button shows STOP while `CBXReceiver.Read` reports a receiver on, else PLAY; a one-shot refresh 0.2 s after the click
shows the new state (the radio events are queued).

**Volume.** The game's own settings, the ones the vanilla popup and Settings > Audio change: group `/audio/volume`,
`CarRadioVolume` while mounted in a vehicle (also the metro), else `RadioportVolume` (same rule as
`VehicleRadioPopupGameController.GetVolumeSettingVarName`). Both are `int` 0..100, step 5, `update_policy:
immediately` (`options.json`); the vanilla popup writes them with `ConfigVarInt.SetValue` per step and never saves.
No script `ConfigVarListener` watches `/audio/volume` in 2.51 (the Radioport only reads `RadioportVolume == 0` for its
on/off click sound), so a write is cheap. The menu shows 20 cells (one per step), - / + and the value; it reads the
setting once when it opens and then shows its own value. Writes are deferred: the menu only calls
`CBXSystem.RequestVolume`; a one-shot `DelayCallback` (0.05 s, not affected by the pause) applies the latest value;
on release (cell release, a release anywhere while dragging, - / +, menu closed mid-drag) a second one-shot 0.5 s later
calls `inkISystemRequestsHandler.RequestSaveUserSettings()` (the handler comes from the menu's game controller), only
if `WasModifiedSinceLastSave()` and no other setting needs confirmation, a restart or a checkpoint reload. The vanilla
popup's `radio_volume_down` / `radio_volume_up` actions are also handled in the menu **[unverified that they reach it]**.

**Mouse capture (0.2.1, owner feedback).** In 0.2.0 a drag only followed the cursor through the cells' hover events,
so it stopped as soon as the cursor left the bar. Now the press on a cell registers `OnPostOnRelative` ->
`OnDragMove` and `OnPostOnRelease` -> `OnDragRelease` on the menu (`RegisterToGlobalInputCallback`, from the cell's own
`OnPress`, not from a global callback). `OnDragMove` reacts to `mouse_x` / `mouse_y`, converts
`inkPointerEvent.GetScreenSpacePosition()` into the first cell's local space with `WidgetUtils.GlobalToLocal` and maps
x to a value (`CBXRadioLogic.VolumeForDrag`: x < 0 = minimum, then one cell per 46 units, clamped to the last cell).
The release (anywhere) ends the drag, persists the value as before and schedules the unregistering through a 0 s
`DelayCallback` (not affected by the pause), so a global callback is never removed during its own dispatch; a new
drag before that keeps the hooks. `OnDetach` / close mid-drag unregister directly. **[unverified in game]**: that ink
local space starts at the widget's top-left (if it were the centre, the value would lag by half a cell) and that
relative mouse events carry the cursor position while a popup has the cursor.

**Layout.** Line 1: PLAY / STOP + now playing. Line 2: mode, NEXT TRACK, UP, DOWN, position. Line 3: volume. The
list shows 14 rows (was 15).

Checked: redscript 0.5.32 with all repository mods (except loot-and-crafting, being edited elsewhere) plus Codeware
1.22.0, Mod Settings 0.2.38, TweakXL, ArchiveXL: 0 errors (warnings only in Codeware and netwatch-bypass). 1.0.5: 48
errors, all in the Codeware and Mod Settings sources (known), 0 in Choombox; a probe copy with two deliberate errors
confirmed 1.0.5 still type-checks Choombox bodies. Private `PopupsManager.CanShowExclusivePopUp()` is callable from the
wrapper in both. 54 Python tests (10 new: volume cells, steps, resume station, radio-key decision, consistency).

**In-game test checklist (0.2.0, Debug log on):**

1. Car: hold the radio key → Choombox menu, no vanilla popup flashing; log `menu opened (radio key)`. Close with Esc:
   car drives normally, no stuck input (weapons, camera, exit vehicle).
2. Car: tap the radio key → radio on/off as before (with "cycling" on: next station). No menu.
3. On foot with the Radioport: same as 1 and 2 (hold opens Choombox, tap toggles).
4. Setting off (Mods > Choombox > Hotkeys) → holding the key opens the game's radio menu again; on again → Choombox.
5. Driver combat or a police car (vanilla blocks the radio) → holding the key shows the game's "blocked" message.
6. F7 still opens and closes the menu in both places.
7. PLAY / STOP in the car and on foot: STOP silences, button turns to PLAY; PLAY resumes the same station. Also with
   the radio off when the menu opens (PLAY starts the last station or dial 0).
8. Volume: label says CAR RADIO VOLUME in a car, RADIOPORT VOLUME on foot; click cells, drag across cells, - / +; the
   radio gets louder/quieter at once; the value in Settings > Audio matches; after a game restart the value is kept
   (log `volume: user settings saved`). 0.2.1: press on a cell and drag left/right beyond the bar and above or
   below it: the bar keeps following until the button is released (0 % far left, 100 % far right), then the value is
   saved once.
9. Metro: hold the radio key on the train → which menu opens, and whether PLAY / STOP and the volume (car radio) act on
   the train's radio.
10. No freeze or stutter when closing the menu after volume changes (issue #20 lesson).

## Implementation notes (v0.1.1, issue #14 feedback)

First in-game feedback: the menu works, track switching works; it felt sluggish and the three buttons per row were
too wide. Changes in `Menu.reds`, `Director.reds`, `Service.reds`, `Codec.reds`:

- **One state button per track.** `CBXCodec.CycleState(state, delta)` = ON > VIP > OFF > ON (delta -1 goes back; an
  unknown state counts as ON). Click = forward; keyboard Left / Right = back / forward. Python mirror and tests in
  `tests/` (`CycleStateTests`). The freed width goes to the title.
- **Sluggishness, cause.** Every hover change called `Refresh()` (all 15 rows), and the director tick (0.25 s with the
  radio on) called it again while the menu was open. Each row then re-read the receiver (`CBXReceiver.Read`, several
  native calls), ran `FindTrack` and set text, tint, opacity and visibility on about ten widgets regardless of change;
  setting text on `fitToContent` widgets re-lays out the tree. That is thousands of widget calls per second while
  moving the mouse.
- **Fix.** Widgets are built once (`OnCreate`). `CBXButton.SetText/SetLook` and the row fields cache what is shown
  and skip equal values. The playing station and track are read once per redraw (`ReadPlaying`). Hover redraws only the
  old and new cursor row. `CBXSystem.OnTick` calls `RefreshPlaying()` (one receiver read, redraw only on change) and
  runs every 0.5 s while the menu is open. Track rows exist as data only (`RebuildEntries`) for opened stations;
  15 row widgets are reused (a window), so the list needs no virtualisation. Left: one global `OnPostOnRelative`
  listener for the mouse wheel (its handler returns at once for other input).
- **Re-entrancy.** `Observe()` has a guard flag (the `VehicleRadioEvent` hook calls `Poke()` while a tick or a forced
  song may be running). `SavePlaylist()` sets `m_saving`; `OnModSettingsChange()` returns at once while it is set, so the
  write-back (`AcceptChanges` calls the listeners) cannot re-read, re-apply or redraw. The tick is one delayed
  callback that reschedules itself only at the end; no loops other than bounded `for` / `while` over the catalog.
- **Weight explanation.** Label "WEIGHT" on station rows and a two-line hint below the list.
- **Seek (drag on the current track): not feasible.** Searched the decompiled 2.51 bundle for seek, position,
  progress, elapsed, duration and time on `AudioSystem`, `PocketRadio`, the `VehicleObject` radio members, vehicle
  radio events and music events. Radio API in script: `RequestSongOnRadioStation(station, song)` (starts a song from
  its beginning), `GetRadioReceiverTrackName`, `GetRadioStationCurrentTrackName`, `GetRadioReceiverStationName`,
  playlist calls (`RequestSongOnPlaylist`, `GetPlaylistSongs`, `GetPlaylistCurrentSong`), plus generic Wwise `Play`,
  `Stop`, `Switch`, `Parameter`, `GlobalParameter`. Nothing reads or sets a playback position or length. The position
  lives in the audio engine; a seek would need a native (RED4ext) plugin that calls Wwise. Not built; the UI is left
  out on purpose. **Superseded in 0.3.0:** the plugin route works, see "Implementation notes (v0.3.0)".
- Checked: redscript 0.5.32 with all mods in the repository plus Codeware 1.22, Mod Settings 0.2.38, TweakXL,
  ArchiveXL (with and without Red File System): 0 errors; 1.0.5: 0 errors in mod paths (the dependency sources have
  their known errors, which do not stop body checks of the mod: a probe error was reported). 44 Python tests.

## Implementation notes (v0.1.0, 2026-12-12)

Built in `r6/scripts/Choombox/` (module `Choombox`, class prefix `CBX`) and `r6/input/choombox.xml`. Checked offline
with redscript-cli 1.0.5 against the 2.51 `final.redscripts`, the Codeware 1.21.6 scripts and the Mod Settings
0.2.38 `module.reds` + native class block: `compile`, `compile --runtime-compatible`, a compile without Mod Settings
and `lint -L pedantic` with every `-W` check report 0 errors and 0 warnings in Choombox. Codeware's own scripts give
19 errors when compiled standalone against the vanilla bundle (duplicate `@addMethod`s, two override mismatches, two
visibility errors; the same without Choombox), so the final check used a scratch copy with those declarations
removed. 38 Python tests (`tests/`) cover the selector, the playlist code, the segment classification, the input XML
and the repository rules.

Files: `Types` (enums, catalog entries), `Settings` (Mod Settings page, playlist store), `Codec` (playlist code),
`Selector` (pure draw logic), `Catalog` (runtime stations and tracks), `Segments` (classification, in-memory edits),
`Service` (global `ScriptableService`), `Receiver` (vehicle and Radioport reading, tuning, scene checks), `Director`
(per-session `ScriptableSystem`: tick, transitions, skip, play, hotkeys), `Menu` (popup), `Hooks`, `Compat`, `Log`.

What differs from the design above, and why:

- **Global and session parts.** A Codeware `ScriptableService` holds settings, catalog, playlist and segment edits for
  the whole game run (`Resource/Load` fires before any session); a `ScriptableSystem` per session runs the director
  and the menu. Settings are created on first use in a session, because resources load before Mod Settings has read
  its values; segment edits captured earlier are applied at `Session/Ready`.
- **Station weights are edited in the menu only** and stored in the playlist code as `s<ERadioStationList value>=<w>`
  (default 5, range 0..10). The 15 static Mod Settings rows of §6 were dropped: they need a hard-coded station list
  and cannot follow a patch that adds a station. Keys use the enum value, not the dial index, because CDPR inserted
  HKGN at dial index 10 but appended it to the enum.
- **Playlist storage:** three String fields of 1000 characters (design: two). All 197 tracks plus 15 station weights
  fit in the worst case (tested). Written with `ModConfigVarString.SetValue` + `ModSettings.AcceptChanges()` when the
  menu closes and at session end; a mode picked in the menu is written the same way (`ModConfigVarEnum.SetIndex`).
- **Pause (decision 4):** the menu sets time dilation 0 under its own reason (`ChoomboxMenu`), as the vanilla tutorial
  popups do, instead of Codeware's `radialMenu` slow motion. The director tick is not affected by time dilation, so
  station hops and the now-playing line keep working while paused. The director also unsets the dilation whenever the
  menu closes (safety net).
- **Hotkeys** are appended to the `UIExploration` input context, which `Exploration` (and through `Aiming` and
  `Combat` every on-foot state) and every vehicle context include: one context instead of three, no double firing.
- **Three segment switches (decision 3).** The 672 announcement events of 2.51 (one per node) classify as News 528
  (Stanley except his `in_fluff_*` chatter, N54, WNS, Your Business Is My Business), DJ talk 143 (Max Mike, Ash,
  Kurtz, Stanley's 10 `in_fluff_*` bits) and untouched 1 (`q306_tv_bit`, a quest scene, recognised by its quest path
  or its `Start` entry). *0.3.7: Kurtz (44) moved to untouched, DJ talk 99, untouched 45 (implementation notes
  v0.3.7).* **2.51 has no ad segments** (checked against the English subtitles of the scenes), so the
  "Ads and jingles" switch empties the stations' `blips` (idents and jingles) and also catches announcements whose
  path or input names an ad (`advert`, `commercial`, an `ads` folder, `ad_`, `_ad_`) in later patches. Muting blanks
  `announcementScene` (§4.3); the originals are restored from a copy.
- **Track matching:** the receivers report a CName; the catalog indexes every track under the hash of its event
  name, its `localizationKey`, `LocKey#<primaryLocKey>` and the raw `primaryLocKey` (Codeware `NameToHash`). The debug
  log names the form that matched the first time.
- **Gated tracks** (`<station>_completed_<quest>` variants) are drawn only after the game itself played one of them
  in this game run; no quest fact is hard-coded. The menu shows them as "(locked)" and does not play them.
- **Replacement details:** in shuffle modes the natural pick stays a candidate (no forced switch when the draw lands
  on it). An OFF track found playing right after tuning in is replaced too. The skip key excludes the current track
  unless it is the only candidate (single-track stations: "nothing to skip").
- **Experiment E1** is the Mod Settings option "Hide OFF tracks from the game" (off by default).
- **Compat:** `@if(ModuleExists("RadioXL"))` writes a warning to the log (module name checked in 0.3.35).

Debug log lines for the in-game test (Mods > Choombox > Debug log): `catalog:` station and track counts plus one line
per station (T1); `catalog: receivers report tracks as ...` (which name form the engine uses); `natural:`, `ours:`,
`segment/none:` per transition (T6, T7, T9); `force (...)` and one second later `verify (...): playing` or
`NOT playing` (risk 1, E2, E3); `hop:` for station switches (T8); `segments applied:` with muted event and jingle
counts (T10); `E1:` hidden track count; `store:` whether the three playlist fields were found (risk 4, T12);
`Radioport restriction ...` (T3, T5); `menu ...` actions (T11).

Not verifiable offline: whether `Resource/Load` hands over the engine's own instances early enough, and whether the
audio engine reads `blips`, `tracks` and the questphase events again after loading; the behaviour of
`RequestSongOnRadioStation` (immediate switch, effect on announcement pacing); the reported track-name form; Mod
Settings writes from gameplay; the popup's look, size and input handling, and whether the radio keeps playing at
time dilation 0; the delivery of `PlayerAttachRequest` to the system (a `Session/Ready` fallback exists).

## Implementation notes (v0.3.2)

- **Header toggles.** Actions 30 / 31 / 32 -> `CBXService.ToggleSegment(kind)`: flips `newsOn` / `adsOn` / `djTalkOn` in
  memory, sets the dirty flag and calls `ApplySegments()` (the path `OnModSettingsChange` uses). The write to Mod
  Settings is the existing deferred save (`CBXSystem.RequestSave` after the menu closed, `CBXSaveCallback`):
  `CBXStoreSettings` now also takes the three values and writes a `ModConfigVarBool` only when it differs
  (`CBXStoreLogic.BoolDiffers`). `m_saving` still suppresses the echo callback.
- **Arrow cause.** `arrow_rect_fg` / `arrow_rect_bg` are up arrows. 0.3.0 mirrored the left ones
  (`SetBrushMirrorType`), a no-op for a symmetric up arrow. Fix: `SetRotation(-90 / +90)` about the centre pivot.
- **Volume flash / hitch cause.** The 0.2.x design saved after every step (`RequestSaveUserSettings`, 0.5 s after each
  - / + or drag release). That call writes UserSettings.json and re-applies the settings set, which flashes the screen
  and stalls briefly. The vanilla popup (`RadioVolumeSettingsController.ChangeValue`) only calls
  `ConfigVarInt.SetValue` (confirmed in the 2.51 scripts). Now: live `SetValue` only (deferred one frame as before),
  the save happens once from `SaveFromDelay` after the menu closed (`SaveVolumeAtClose`, only if a value was applied;
  `SaveUserSettings` additionally checks `WasModifiedSinceLastSave()`).
- **Volume drag.** The press/drag/release path is the same global-callback pattern vanilla controllers use
  (`OnPostOnRelative` + `GetScreenSpacePosition()`); the cause of "cannot slide" could not be determined offline.
  Hardening: any relative event with a non-zero screen position moves the knob (the axis name was the only
  filter that could silently reject events), and `drag: first move event` is logged (Debug log) once per drag.
  **Unverified in the game.**

## Game 2.50: News and DJ talk on NEXT through CPModCore 0.3.1 (issue #137)

CPModCore 0.3.1 carries a second set of exe signatures for game 2.50 (exe 3.0.88.46235) and picks the set by the exe
version at startup; this mod is unchanged. Details and the full list: CPModCore DESIGN.md, "Game 2.50".

| # | Version | Check | Expected |
| --- | --- | --- | --- |
| 1 | 2.51 | RED4ext log `radio stations: ready`; on a station with news or DJ talk wait until a block is queued, press NEXT | the song stops and the block plays; plugin log `stations: queued announcement released on request`, as before |
| 2 | 2.50 | Same on the 2.50 install | same as 2.51; no refusal lines in normal use; no crash after about 15 minutes of radio and at quit |
