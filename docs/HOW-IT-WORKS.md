# Chapter Select Plus: how it works

The design of Chapter Select Plus 1.0.2 in reference form, for modders. It runs on the Story Steps core 0.3.5
([CaitGPT/FFVII-Rebirth-Story-Steps](https://github.com/CaitGPT/FFVII-Rebirth-Story-Steps)), which it ships. For the
story of how each part came about, see [HOW-WE-BUILT-IT.md](HOW-WE-BUILT-IT.md); to install and play, see
[GUIDE.md](GUIDE.md).

Addresses below are virtual addresses at the exe's preferred base `0x140000000`, Epic Games Store 1.005 unless noted.

## Parts

| Part | Where it installs | What it is |
| --- | --- | --- |
| `StoryStepsCore_P` | `End\Content\Paks\~mods` | The core's pak: the step rows in `Chapter`, `ChapterReset` and `StoryJump` |
| `StoryStepsCore` | `End\Mods` | The core (Lua): the step catalogue (`catalogue.tsv`), the jump, the checks, the loading cover |
| `ChapterSelectPlus` | `End\Mods` | This mod (Lua): the steps page, the keys, the manuscript lock, the messages |
| `ChapterSelectPlus.mod.dll` | inside the mod folder | Runs both; holds the C++ parts of the mod (`native/src/menu.cpp`) and of the core |
| `d3d9.dll` | `End\Binaries\Win64` | The Rebirth mod base's starter: loads each `End\Mods\<folder>\*.mod.dll` |
| `ChapterSelectPlus_P` | `End\Content\Paks\~mods` | The step pictures, one texture per offered step |

The DLL is built on our Rebirth mod base (finding game code and objects, calls, hooks) and its Lua host. Up to 1.0.5 the
mod ran on UE4SS with a separate C++ helper; [How we built it](HOW-WE-BUILT-IT.md) tells that story.

The core loads as a Lua library inside this mod's own Lua (`require("storysteps.api")`, minimum version 0.4.0). Each mod
that ships the core calls `storysteps.running`'s `start()`; the first does the shared start-up duties, the others stay
passive.

## The pak: rows the game already knows how to use

Vanilla Chapter Select lists one cell per `StoryJump` row. Pressing a cell asks the keep-progress and difficulty
questions, then requests a location jump to the row's `LocationId` with its `ChapterID` and `selectChapter` set: a
vanilla chapter reset that loads the level and lands on the Chapter row's `debugTargetPointName`. The pak gives each
step that path.

| Table | Rows | What |
| --- | --- | --- |
| `Chapter` | each developer step row (Type 1), cleaned | The debug party preset cleared (`DebugPartyListID`), debug-only actions dropped (rewards, quest flags, card decks), per-row corrections (`row_fixes`) |
| `Chapter` | `<step>_L` per step | A clone of the cleaned step row (same sort, start point and world-state sets) for the location jump |
| `ChapterReset` | `<step>_L` per step | A clone of the chapter's reset chain head: the jump is a full vanilla chapter reset |
| `StoryJump` | `SSC_LJ_<step>` per step | After the 14 vanilla rows: `ChapterID = <step>_L`, `LocationId` = the step's level, and the step's title, summary and picture ids, so the game draws them |

- 374 step rows: the menu holds 388 rows (14 chapters and 374 steps). The catalogue's `lj_index` is each step's menu
  index.
- Titles and summaries are the Story tables' own text ids (`ItemName`, `Description`), so the game draws its own text;
  the mod ships no text of the game's. The picture is `U_Com_Billboard_CSP_<step>` from `ChapterSelectPlus_P`.
- Our own step, Abandoned Dock in Chapter 2, has its own `Chapter` row as well as `<step>_L` (a clone of On Our Way
  with its story flags, starting at the dock's fast travel arrival point).
- No `Action` or `Reward` rows: other mods of ours replace those tables whole.

The pictures: each step's Story picture (600x600, a 16:9 image in its top rows) is framed by hand in
`data/picture_framing.tsv` (1.0.1): most steps take a square of the picture centred on its subject (`crop`, with the
centre and zoom chosen per step), and four wide group shots keep the whole picture across the circle on a blurred copy
of itself (`band`). The result gets the faded circle of a vanilla Chapter Select painting, at 512x512 BC7, as the
game's billboards are (`tools/make_billboards.py --framing`, `tools/Build-Billboards.ps1`: imported and cooked in the
editor project, packed as IoStore).

## Keeping the 14 chapters on screen

With 388 rows the vanilla list sized itself to every row and drew the step rows past the bottom of the screen. The
core:

1. sets the cooked menu template's list `DesiredCount` to 14 when the System menu's Chapter Select entry is pressed,
   before the menu exists;
2. once the menu has settled (about a second after it opens), sets `DesiredCount` and `ItemCount` to 14 and redraws
   (`hide_location_rows`). Hiding earlier, while the list was still building its cells, crashed the game;
3. moves a highlight left on a hidden row (after a location jump the menu keeps the pressed row highlighted) back to
   the current chapter's row.

The real row count is kept for the check that the pak's rows are present (`pak_without_location_rows`). Lookups of
the menu and its list run once per menu by full search, then by path name (`StaticFindObject`); each look costs the
game thread 20-80 ms, so Chapter Select Plus looks for the menu closing every 2 s.

## The steps page

The steps page is the vanilla Chapter Select list showing other rows. Pre-hooks on three `EndChapterSelectMenu`
functions replace the cell index with the row it should show (`param:set`):

| Hook | Effect while the page is active |
| --- | --- |
| `OnChapterListSetupItem(widget, cell)` | The game draws the step's cell |
| `OnChapterListSelectedIndexChanged(cell)` | The game fills the right-hand panel with the step's summary and picture |
| `OnChapterListPressedItem(cell)` | The press goes to the step's row |

Entering the page sets the list to one cell for the chapter's own row plus one per offered step, with the highlight
on the first step; leaving restores 14 cells with the highlight on the chapter (`core:show_cells`). A page longer than
14 cells stays in the 14-row frame and scrolls.

- **One cell per official step.** Rows are offered in story order, once per official Story step (title id), at the
  first row that reaches it. Rows with no official step aren't offered.
- **Manuscript counts are hidden on the page.** The game draws its count panel (`Icon_SkillPointAdd`'s parent) on
  every cell. The setup hook only notes the widget; on the next tick (within about 50 ms) the panel is set to Hidden.
  Reading the hook's parameters in a post-hook, and writing the count with an `FText` (`UEndTextBlock:SetText` takes an
  `FString`), each crashed the game.

## Keys

| Input | Read by | On the chapters | On the steps page |
| --- | --- | --- | --- |
| Y (pad) | Polling `UEndSystemAPI.IsInputKeyDown` every 50 ms | Opens the page | Returns to the chapters |
| Tab (keyboard) | A key bind (the keyboard can't be polled while a menu has focus) | Opens the page | Returns to the chapters |
| Confirm (A, Enter, click) | The game; the mod keeps the press from it | Opens the page | Starts the highlighted row |
| Back (B, Esc, right-click) | The game's key handler; the mod takes it | Leaves Chapter Select (vanilla) | Returns to the chapters |

A keyboard expand press counts for 0.75 s, so a Tab pressed in the field doesn't expand a chapter later. The expand
keys are set by `expand_keys` in `settings.txt`.

## The menu's events

`native/src/menu.cpp` hands four events of the menu to Lua, which answers at once (`csp/presses.lua`) and does the work in
its next tick.

- **A row is filled, a row is highlighted** (`OnChapterListSetupItem`, `OnChapterListSelectedIndexChanged`). On the steps
  page Lua answers with the pak row the cell stands for, and the game draws that row and its panel.
- **Confirm** (`OnChapterListPressedItem`). On a chapter with a page, and on a step, the game's function is not called:
  Lua opens the page, or has the core check the step and then press the step's own row. A refused step shows only its
  reason. Cell 0, the chapter's own start, goes to the game as the chapter. The menu's state byte must read 1 (open).
- **Back.** `UEndChapterSelectMenu`'s key handler is replaced in its vtable. While the page shows, `Virtual_Back` answers
  `FReply::Handled`; every other key, and Back on the chapters, goes to the game's handler unchanged.
- **When something isn't as expected.** `native/src/sites.hpp` finds and checks the code for Confirm and Back at start-up,
  by name, on any build. Without it both stay vanilla. If the list's events can't all be watched, no steps are offered.

## The manuscript lock

`ChapterSelectPlus\manuscripts.tsv` lists each chapter's Hard manuscripts by item id: the 29 rewards
`rwdHrd_Boss_000` to `028`, each placed on the chapter of its fight (`data/hard_manuscripts.tsv`,
`tools/build_manuscripts.py`). A chapter is unlocked when `EndDataBaseDataBaseAPI:GetItemNumBP(id)` is above 0 for every
one. A locked chapter opens no page: Confirm is passed to the game as a vanilla press, and Y or Tab shows "Chapter N's
steps open once you hold all of its manuscripts."

## Starting a step

`core:jump_via_location(row, opts, done)`:

1. **Check.** Refuses, changing nothing: a Boss Rematch return pending (the core is shared with that mod), the pak
   missing, an unknown or developer row, no location row, Chapter Select closed, the pak's rows missing from the menu
   (`pak_without_location_rows`), a save with no date partner yet for a date step (`requires_flag_unset`).
2. **Press.** The step's row, `OnChapterListPressedItem(lj_index)`. The player answers the vanilla questions; backing
   out is `location_jump_cancelled` (no message).
3. **The game's location jump.** The game's own loading screen; the world, the level and the party are rebuilt. The
   core makes only light reads meanwhile.
4. **The cover.** Once the player is back under the game's load, the core puts the game's own black fade filter
   (`UEndMenuAPI.AddFadeFilter`) under its loading screen. When the game's loading screen ends, the core shows the
   loading screen again (`UEndMenuAPI.ShowLoadingScreen`), keeps it through the next steps and drops the black, so the
   player sees one load. A step that arrives in a scene gets no cover: the black comes down as the scene starts.
5. **Arrival.** A new pawn, the same object for 3 s, field control back. Progress must equal the step's arrival value
   (`lj_progress` where a location row replays an earlier scene), else `wrong_row_jumped`.
6. **Apply.** `ChangeChapter(<step>, Debug=true)` on the cleaned row sets the step's story state, party and objective
   (the menu path doesn't run the row's debug actions). Where the level runs its own chapter change on arrival and
   resets the step's story flags, the core writes them once the level settles (`SetStoryFlagBP`, `data/post_flags.json`)
   and reads them back.
7. **Settle and check.**
   - Placement: within 30 m of the step's start point, of the point where the step's party set-up puts the leader, or
     of a landing confirmed in vetting (`placed_far_from_start` otherwise).
   - Set-up: every member's level, EXP and stats, gil and items compared with the snapshot taken before the press
     (`setup_changed`). Key-item changes are noted, not failed, since a vanilla chapter reset changes them too; when
     the step starts in a fight, increases from that fight are not compared.
   - Party: every member within 200 m, except members the step's story places elsewhere at their known distance
     (verified `elsewhere` rows) (`party_left_behind`).
   - Main menu: checked for up to 30 s; `locked` adds the note that it opens once the player walks on.
8. **Reveal.** After the area has streamed in, every visible party member must be within 10 m or past 60 m for up to
   4 s, then 0.5 s more, and the cover lifts.

The result goes to Chapter Select Plus, which shows a message only for a refusal, a failed check or a locked menu. A
newer step press supersedes an earlier run still in its after-arrival checks: the earlier result is logged, never shown.

### Date partners (Chapters 8 and 12)

The developer rows set a partner per row (six versions of each Chapter 12 date step). The pak drops their partner
flags and uses the game's own flag-gated actions for the party, so a jump keeps the save's partner. One version per
step is offered.

## Which steps are offered

`ChapterSelectPlus\steps.tsv` (`tools/build_steps.py`, from the core's catalogue, `data/vetted.tsv`,
`data/held.tsv` and `data/merged.tsv`) lists 137 rows, all `vetted`. A row is vetted when one round in the game
passes: the jump from the chapter's start, items and set-up unchanged, progress, the game's objective equal to the
step's official Story step, the main menu (or, where the story locks it, the player able to move), party distances, a
test save, and a vanilla Chapter Select back with no crash. Three rounds where the first looked off. A missing reading,
a timeout or a refused action counts as a failure.

| Chapter | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Steps | 9 | 13 | 4 | 17 | 4 | 5 | 17 | 10 | 11 | 15 | 9 | 6 | 15 | 3 |

Left out (`data/held.tsv`), among others:

| Rows | Why |
| --- | --- |
| `Chapt_0010_270`, `Chapt_0013_230`, `Chapt_0013_250` | They begin in a fight that starts before the step's party is set, so the fight uses the save's party |
| `Chapt_0008_010`, `030`, `Chapt_0013_301`, `400` | No main objective after arrival |
| `Chapt_0013_500` | Its arrival scene moves the story on to the next step |
| `Chapt_0007_250` | The landing varied from test to test |
| `Chapt_0008_580`, `Chapt_0009_510`, `810` | A scene that doesn't hand back control |
| `Chapt_0008_540`, `Chapt_0001_010` | The game arrives paused with no menu, or a prologue step where progress stalls |
| `Chapt_0004_499`, `Chapt_0006_0999` | The jump leaves no story step active |
| `Chapt_0010_410`, `Chapt_0014_005`, `Chapt_0012_121` | Predicted to fail by an offline check of the rows; the level moves on, or its arrival scene undoes the apply |
| The other date-partner versions | One version per step is offered |

Developer test rows and rows with no official step name are not offered.

## Timing

Everything runs on the game's thread. One tick every 50 ms; while Chapter Select is closed it reads nothing.

## The field list (F8)

With `field_list=1` in `settings.txt`, F8 at a chapter's start, in the field, opens a step list in the game's choice
window and starts a step with the core's earlier teleport jump. It is a development path kept from before the steps
page and is off by default; the steps page is the way Chapter Select Plus 1.0.0 is meant to be used, and the path we
tested for this release.

## Language

The steps page is the game's own list, drawn from game text keys, so it is in every language the game has. The mod's
own messages (`csp/model.lua`, `WORDS`) follow the game's text language through `game_lang.lua` (copied from the
FFVII-Modding mod skill): the game's Yes in its Pause menu tells the language, the game's own words (OK, CHAPTER N,
CHAPTER SELECT, the main menu, manuscripts) are fetched by key, and the rest has an English and a Japanese sentence.
English is shown as written and nothing is fetched for it. Other languages get the English sentences with the game's
OK. The F8 field list stays in English.

## Settings and logs

`settings.txt`: `expand_keys`, `native`, `debug`, `language`, `show_candidates`, `field_list` (see the [guide](GUIDE.md#settings)). The log in
the mod folder is `ChapterSelectPlus.log` (this mod, and the core prefixed `core:`).

## Building

- **Lua tests:** `python -m pip install lupa`, then `python tests/run_tests.py` (compiles every Lua file with Lua 5.4,
  tests the parts, and runs the whole mod with the real core over a stand-in game).
- **Steps list:** `tools/build_steps.py`; manuscripts: `tools/build_manuscripts.py`.
- **The DLL:** Visual Studio 2022 (C++), CMake, Ninja, the Rebirth mod base and the core's repository. Name them in
  `native/build-config.local.json` (see `tools/Build-Native.ps1`), then run that script; `-Game <ff7rebirth_.exe>` also
  checks the code search on a game file.
- **The core's pak:** in the core's repository, `tools/build_pak_spec.py` from your own export of the Resident tables,
  then `tools/Build-Pak.ps1` (our data-table builder and UnrealReZen).
- **Pictures:** `tools/make_billboards.py`, then `tools/Build-Billboards.ps1`.
- **Release:** `tools/make_release.py --version <v>` builds the zip from committed files (both repositories must be
  clean), the tested pak and the DLLs, with a manifest of every file's SHA-256 and both commits.

## Limits

- Pad buttons for the expand key are polled every 50 ms; a very short tap of Y can be missed. Confirm and Back come
  through the game and aren't affected.
- The pointer doesn't move the highlight, as in vanilla Chapter Select.
- A step that doesn't load correctly can be chosen again from Chapter Select.
