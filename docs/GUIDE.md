# Chapter Select Plus: guide

Draft, 2026-11-26. The mod is not released; this describes the build under test.

## What it does

In the game's Chapter Select, highlight a chapter and press the expand button. The list then shows that chapter's
story steps, named as the game's Story menu names them, with each step's summary and picture in the panel on the
right. Confirm on a step asks Chapter Select's usual questions (quest progress, difficulty), then the story continues
from that step. Like vanilla Chapter Select, the move is permanent: your save carries on from the step with your
levels, gear and items.

## Keys

| | Pad | Keyboard |
| --- | --- | --- |
| Show a chapter's steps | Y on the chapter | Tab on the chapter |
| Back to the chapters | Y again | Tab again |
| Start a step | A (Confirm) | Enter or F (Confirm) |
| Close Chapter Select | B | Esc |

The first row of a chapter's steps is the chapter itself: Confirm there is the vanilla chapter start. The expand keys
can be changed with `expand_keys=` in `ChapterSelectPlus/settings.txt` (key names, comma separated).

## Install

Needs UE4SS v3 for FF7 Rebirth. Chapter Select Plus ships with the Story Steps core it runs on.

1. Copy `StoryStepsCore_P.pak`, `.ucas` and `.utoc` into `End/Content/Paks/~mods/`.
2. Copy the `StoryStepsCore` and `ChapterSelectPlus` folders into `End/Binaries/Win64/ue4ss/Mods/`.

The pak edits the `Chapter`, `ChapterReset` and `StoryJump` tables. Mods that replace those tables conflict with it.

## Good to know

- Steps appear once they have passed their checks in the game. Steps the game's Story menu names alike appear once.
- After some steps the main menu stays locked until you walk on or the next scene starts, as it does in the story.
- If a step can't start cleanly, a message says so. Use Chapter Select again before you save.
