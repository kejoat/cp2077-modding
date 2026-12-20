<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 0.1.0 (unreleased)

### Summary

- New mod. Dialogue options that count for the relationship with Johnny or for the secret ending now carry a marker while the choice is on screen, in every game language, in the base game and Phantom Liberty.
- Four kinds of marker, one colour each in every quest. Only two are about the secret ending: violet shield with a tick (needed, pick it) and red shield with a no-entry sign (blocks it, never pick it).
- Green horns and the orange crossed page only concern the Johnny percentage in the pause menu and have no effect on the secret ending. Switch them off under What to mark if you only care about the ending.
- Spoiler-light mode shows one neutral marker instead. Marker style switches between Icon, Colour and Icon and colour.

### Details

Issue #154. `DialogHubLogicController.UpdateDialogHubData` is wrapped: the vanilla drawing runs first, then every row (`DialogChoiceLogicController`) gets or loses an extra panel at the end of its `mainContent`. `ListChoiceData` has no id, only the localized text, so `JNAService` reads the game's own subtitle files (Codeware `ResourceDepot`, `JsonResource`) for the interface and subtitle language after a load and links each text to its localization id. `Choices.reds` holds the ids of 34 choice nodes (56 marked options, two nodes unmarked on purpose) from six scenes, traced in the 2.51 files (docs/CHOICES.md). A list is recognised when at least two of its options belong to the same node. Rooftop options that block the ending need the fact `sq032_johnny_friend`. Offline simulation: 0 wrong marks in 2128 possible lists over 19 languages, no match in 3793 other English dialogue files. Compiles with 0 errors on the game's scc (0.5.32) and redscript 1.0.5 for 2.51 and 2.50. Seen in game (owner, 2026-12-20, 2.50, English): all text files read, every option id found, good and bad markers right on one list, other dialogues unmarked. Not seen yet: the markers for the secret ending, other languages, 2.51 beyond the main menu.
