# Chapter Select Plus: how it works

Draft, 2026-11-26 (Chapter Select Plus 0.3.0, Story Steps core 0.3.0). Not released.

## Parts

- **`StoryStepsCore_P` (pak).** Built from the player's own game files by our table tool; the repository holds no game
  files. It edits three tables:
  - `Chapter`: each step row's debug party preset is cleared (so levels and gear stay) and a few debug-only actions
    are dropped; a clone of each step row (`<step>_L`) is added for the location jump.
  - `StoryJump`: one row per step (`SSC_LJ_<step>`), after the 14 chapters. It points at the step's clone and its
    location, and carries the step's title, summary and picture ids from the Story tables, so the game draws them.
  - `ChapterReset`: one row per step, a copy of its chapter's reset (a vanilla chapter reset that lands on the step).
- **`StoryStepsCore` (UE4SS Lua).** The shared core: the step catalogue (`catalogue.tsv`), the checks and the jumps.
  Boss Rematch uses the same core.
- **`ChapterSelectPlus` (UE4SS Lua).** The steps page and the expand keys.

## The steps page

Chapter Select draws one cell per `StoryJump` row. When the menu opens, the core hides the step rows (the list shows
the 14 chapters). The expand key on a chapter enters the steps page:

1. the list is set to show one cell for the chapter's start plus one per offered step, one per official step name;
2. pre-hooks on the menu's `OnChapterListSetupItem`, `OnChapterListSelectedIndexChanged` and
   `OnChapterListPressedItem` replace each cell index with its row, so the game draws the step's cell and panel and
   Confirm starts that row;
3. the expand key again shows the chapters.

## Starting a step

1. Confirm on a step: Chapter Select's own questions, then the game's location jump to the step row (its own loading
   screen, the world and party rebuilt).
2. The core watches the jump: the player character replaced, the progress counter on the step.
3. It applies the step's story state (`ChangeChapter(step, Debug=true)` on the cleaned row) under the loading screen,
   and waits until the area has streamed in.
4. Checks, each failing loudly: progress on the step; the player at the step's start (or where the step's party
   set-up puts the party); levels, gear and items unchanged; every party member within 200 m, except members the
   story places elsewhere at their known distance. A failure shows a message: use Chapter Select again before saving.

## Which steps are offered

A step is offered once it has passed one round of checks in the game: the jump, items, set-up, progress, the step's
own objective, the main menu, party distances, a test save and a vanilla Chapter Select afterwards. The list is
`data/vetted.tsv`; `tools/build_steps.py` writes `steps.tsv`.

## Limits

- Pad buttons are read by polling; a very short tap of the expand button can be missed.
- Some rows of the Chapter table start inside one official step; the page shows each official step once.
