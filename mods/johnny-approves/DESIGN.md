<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Johnny Approves: design

Game version 2.51, redscript 0.5.32 / 1.0.5, Codeware 1.22.2. **Nothing here was seen in the game yet.** What the choices
do is in [docs/CHOICES.md](docs/CHOICES.md).

## Recognising an option

What a script gets about a choice on screen (`DialogHubLogicController.m_data`, the same data as the blackboard
`UIInteractions.DialogChoiceHubs`):

| Field | Use as an id? |
| --- | --- |
| `ListChoiceHubData.id` | a runtime number, not a scene or node id |
| `ListChoiceHubData.title` | localized speaker name, often the same for many lists |
| `ListChoiceData.localizedName` | the option's text in the player's language |
| `ListChoiceData.type`, `captionParts`, `inputActionName` | look and icons, shared by many options |

`SceneSystemInterface` (vanilla) has no call for the running scene, node or option either, and Codeware 1.22.2 adds
none: it declares the scene resource classes, not the running scene. So no id reaches a script.

The scene files do have one. Every option points to a localization string id (`scnlocLocstringId`), the same number in
every language. The game keeps the texts in `localization\<language>\subtitles\...\<scene>.json`, lists of `stringId` and
text. The mod reads those files at runtime and turns its id table into texts **in the player's language**:

    Choices.reds (ids)  ->  game's localization file (id -> text)  ->  compare with localizedName

Alternatives that were dropped:

- Text or text hashes in the mod: one set per language, broken by every text fix or translation mod, and game text does
  not belong into this repository.
- Quest facts plus the position in the list: hidden options shift positions, and several lists follow each other without
  any fact changing.
- Loading the `.scene` files and reading the ids from there: the same comparison at the end, for much larger files.

Details:

- The interface and the subtitle language are both read, because it is not known which one the list uses. Both gender
  variants are kept.
- A leading "[Action]" tag is ignored if the full text does not match (the game may move it to a caption part).
- A list is taken for a node only if **at least two** of its options belong to it (one, if the node has only one). Short
  answers such as a plain agreement exist many times. Between nodes with the same answers the one with more exact texts
  wins, then the one with fewer options. Two unmarked nodes are in the table only for this.
- With Phantom Liberty the rooftop scene has a second text file (`overlays_quest`); both are read.
- Loading: one file every 0.1 s after `Session/Ready` (7 files, or 14 with two languages), kept for the whole run and read
  again when the language changes. A list that shows up earlier is marked once the texts are there.

Assumed, to be confirmed with the debug log: the `/language` settings return the folder names (`en-us`), `localizedName`
is the text of the file without changes, `ResRef.FromName` gives the path hash the depot expects.

## Drawing

`UpdateDialogHubData` (private final) is the one place all rows pass through, also after asynchronous spawns and when the
selection moves. The wrap calls vanilla first. The marker is a horizontal panel appended to the row's `mainContent`, after
the skill check icons, so:

- it is outside the selection background and never shifts the text or the key hint,
- it fades with the row,
- text, icon and background colours are the game's own; the marker only tints its own widgets.

Rows are reused for other options, so every call sets or clears the marker; a key avoids rebuilding it.

Icons are parts of the game's `mappin_icons.inkatlas`, referenced by path: `devil_horns`, `failed`, `Allow`, `BackOut`,
`relic_access_point`.

## Threads

Dialogue widgets, `Session/Ready` and delay callbacks run on the game thread; the mod has no other hooks and no shared
state elsewhere.

## Debug log

Advanced > Debug log. After a load: language, files read, `option ids found 7/7` per scene. For every new or changed list:
hub id, title, recognised node (`scene#node`), per option the string id, its effect, what was drawn, and the text. For
recognised lists also the percentage, its step counter and the facts behind the table.
