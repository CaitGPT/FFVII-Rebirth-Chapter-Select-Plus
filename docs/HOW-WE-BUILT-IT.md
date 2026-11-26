# How we built Chapter Select Plus

Draft, 2026-11-26. The mod is not released. An AI coding agent (Claude, Anthropic) researched, built and tested it in
the game; the channel owner set the design and the scope. This page records the path, dead ends included, so others
can build on it.

## The idea

Vanilla Chapter Select restarts the story at a chapter's start. The owner asked for the same, permanent move to any
story step inside a chapter: the save carries on from the chosen step with its levels, gear and items, as vanilla
does for chapters.

## 1. Can the game start a step at all?

The Chapter table (`DataObject/Resident/Chapter.uasset`) has one row per chapter start and 372 developer rows for
points inside chapters (`Chapt_0002_030` ...). Each has a start point (`debugTargetPointName`), story flags, a party
preset and debug actions. `UEndFieldAPI::ChangeChapter(row, Debug=true)` still works in the shipped game and Lua can
call it.

- **Probe P1-P3:** a step row applied with `ChangeChapter` set its story state. Its debug party preset reset levels
  and gear, so our pak clears that preset (`DebugPartyListID`) and drops a few debug-only actions. With those cleared,
  levels, gear and gil stayed as they were.
- **Dead end:** editing the Chapter rows from Lua at run time. The packed rows are read-only from Lua, so the changes
  ship as one small pak (`StoryStepsCore_P`), built from the player's own game files by our table tool.

## 2. Placing the player: the teleport jump (core 0.1.x)

The first core applied the step with `ChangeChapter`, then teleported the player to the step's start point.

- **Crash 1:** teleporting while the game was still replacing the player character made the next Chapter Select load
  crash. Fix: wait until the same character has had field control for a few seconds.
- **The black void:** the world origin shifts between regions, so start point coordinates read in one area are wrong
  in another. Fix: resolve the start point live, after the step is applied.
- **Crash 2, the party left behind:** a step whose party set-up doesn't run where the player is leaves the other party
  members at the chapter's opening spots, often a kilometre away. Once that area unloads, the next save or Chapter
  Select reads freed data and crashes (`ff7rebirth_+f4a3a3`). We confirmed it with repeatable trials, then added a
  guard: a member more than 200 m away fails the jump, and each step needs a "gather route", a step whose own set-up
  brings the party. About 100 steps had no such route.

## 3. The game's own location jump (core 0.2.0)

Vanilla Chapter Select doesn't teleport. It loads the chapter through a location jump, which rebuilds the world and
the party. Its menu lists one cell per row of the `StoryJump` table, and pressing a cell asks the usual questions
(keep quest progress, difficulty), then jumps to that row's location and chapter row.

So the shared pak adds one `StoryJump` row per step (with a cloned Chapter row and a `ChapterReset` row), and the core
presses that row's cell in the vanilla menu. The game loads straight into the step under its own loading screen; the
core then applies the step's story state with `ChangeChapter`.

- **The extra rows show in the menu.** With 374 step rows the vanilla list had 388 cells, all titled with chapter
  names. The core hides them (`SetItemCount(14)`) when the menu opens. Hiding them while the list was still drawing
  its cells crashed the game once; hiding them a second after it opens has not.
- **Party splits.** Some steps place party members elsewhere on purpose (Chapter 3: Barret and Red XIII wait in
  another part of the Mythril Mine). The guard now allows members the story places elsewhere, at their measured
  distance, once a save and a Chapter Select after the jump have run without a crash.
- **Starts at the party's spot.** In the Mythril Mine the game starts some steps where the step's party set-up puts
  the party, not at the row's start point. The core accepts a landing at that point.

## 4. Choosing a step

- **Dead end: a list that opened after the chapter loaded.** The first menu was the game's choice window, shown after
  a vanilla Chapter Select had loaded the chapter's start. It worked by keyboard and pad, but it meant two loads.
- **Dead end: a choice window over Chapter Select.** An expand button (pad Y) opened the chapter's steps in the
  game's choice window over the menu. It worked, but the owner wanted the steps on the Chapter Select screen itself,
  named as the game names them.
- **The steps page.** The menu's cells are drawn by `OnChapterListSetupItem(cell)`, highlighted by
  `OnChapterListSelectedIndexChanged(cell)` and pressed by `OnChapterListPressedItem(cell)`. Pre-hooks that replace
  the cell index make the vanilla list draw, describe and start our step rows instead of the chapters. The step rows
  carry the game's own text: the step's title, its summary and picture as the Story menu shows them, taken from the
  Story tables (`ItemName`, the completed entry's `Description` and `ImageName`). The mod ships the text ids only; the
  game draws its own text.
- **Keys.** F and Enter confirm in Chapter Select, so the expand key is Tab on the keyboard. The keyboard can't be
  read by polling while a menu has the focus, so keyboard keys come from key binds; the pad is read by polling.

## 5. Testing

Every step is checked in the game, one round each: the jump, then items, set-up, progress, the objective, the main
menu, party distances, a test save and a vanilla Chapter Select. A missing reading or a timeout counts as a failure.
Three rounds when the first looks off. A test harness (our own) drives the game; nobody holds a controller.
