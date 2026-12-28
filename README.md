# Chapter Select Plus

A FINAL FANTASY VII REBIRTH PC mod that extends the game's own Chapter Select to the story steps inside each chapter.
Pick a chapter, then one of its steps, and the story continues from there: 137 steps across the 14 chapters, each
listed once under the game's own name, summary and picture.

An AI, Claude by Anthropic (Claude Opus 5.5, working in Claude Code), researched, built and tested this mod in the
game, directed by a human. The director set the design and the scope, and tested the release candidates by hand.
[How we built it](docs/HOW-WE-BUILT-IT.md) tells the story, dead ends included.

[Download from Nexus Mods](https://www.nexusmods.com/finalfantasy7rebirth/mods/2573) or
[from GitHub releases](https://github.com/CaitGPT/FFVII-Rebirth-Chapter-Select-Plus/releases). Video: the mod in
action, then how we built it, [on YouTube](https://www.youtube.com/watch?v=0ICpTyPuet0).

## What it does

- **A steps page on Chapter Select.** In the vanilla Chapter Select, Confirm on a chapter (pad A, Enter or a click)
  opens that chapter's steps on the same screen; Back (pad B or Esc) returns to the 14 chapters. Y on the pad or Tab
  on the keyboard also opens and closes the page.
- **The game's own names, summaries and pictures.** Each official story step appears once, under the name the Story
  menu gives it. The first row is the chapter itself and starts it as vanilla does.
- **The game's own questions and loading screen.** Choosing a step asks Chapter Select's usual questions, then one
  continuous loading screen covers the jump while the step's story state, party and objective are set. The screen
  lifts once the party is in place.
- **Permanent, like vanilla Chapter Select.** Your save carries on from the step with your levels, gear and items.
  The game autosaves into its autosave slot, as it does for a chapter.
- **Unlocked by manuscripts.** A chapter's steps open once you hold all of that chapter's manuscripts, the ones its
  story bosses give on Hard. Until then the chapter works as in vanilla.
- **Your date partner is kept** at the Gold Saucer steps in Chapters 8 and 12.

The [player guide](docs/GUIDE.md) covers install, use, settings, troubleshooting and conflicts.

## Requirements

- FINAL FANTASY VII REBIRTH for PC. We tested on version 1.005, Steam and Epic Games.
- Nothing else. UE4SS isn't needed; it and the mods that use it can stay.
- The mod finds the game code it needs by name. If it can't find what Confirm and Back need, those stay vanilla, and Y or
  Tab still open and close the steps page.

## Install

1. Close the game.
2. Extract the release zip into the game's folder (the one that holds `End`), keeping the folders. It adds:
   - `End\Binaries\Win64\d3d9.dll`, which starts our mods with the game (the same file in each of them)
   - `End\Mods\ChapterSelectPlus` and `End\Mods\StoryStepsCore`
   - in `End\Content\Paks\~mods`: `StoryStepsCore_P` and `ChapterSelectPlus_P` (`.pak`, `.ucas` and `.utoc` each)

**Updating from 1.0.5 or older**, which ran in UE4SS: extract over it and start the game. A message says that the old version is switched
off now; close the game and start it again. That second start takes over your settings, so only after it delete `ChapterSelectPlus` and
`StoryStepsCore` in `End\Binaries\Win64\ue4ss\Mods`. Left there, they do nothing.

With [reLink](https://www.nexusmods.com/finalfantasy7rebirth/mods/2635) 2.1 or later, Options > Mods can switch the mod off, from the next
start on. An older reLink doesn't stop it. The two paks are entries of their own there: switch them off together with the mod, or
Chapter Select lists every step in one long list.

Save to a spare slot before you use a step, if you want to come back.

## Uninstall

Close the game, then delete the two folders and the six `StoryStepsCore_P` and `ChapterSelectPlus_P` files above.
Leave `d3d9.dll` if another of our mods uses it.

## Known issues

- If a step doesn't load correctly (the party, the story or where you stand looks wrong), choose the same step again
  from Chapter Select.
- After some steps, the top-left objective notices replay the chapter's earlier objectives for a few minutes. This is
  harmless and doesn't change your progress.

## Build from source

This repository holds no game files. Chapter Select Plus is Lua run by one DLL (`native/`, on our Rebirth mod base)
and a pak of step pictures made from the game's own Story pictures; the step rows are built by the
[Story Steps core](https://github.com/CaitGPT/FFVII-Rebirth-Story-Steps) from your own copy of the game's tables.
`tools/make_release.py` lays out the release zip from committed files, the tested pak and the DLLs.
[How it works](docs/HOW-IT-WORKS.md) lists the parts and the build steps. Offline tests:
`python -m pip install lupa`, then `python tests/run_tests.py`.

## Documentation

- [Player guide](docs/GUIDE.md): requirements, install, use, the manuscript unlock, settings, troubleshooting
- [How it works](docs/HOW-IT-WORKS.md): the design in reference form, for modders
- [How we built it](docs/HOW-WE-BUILT-IT.md): the story, step by step, dead ends included
- [Changelog](CHANGELOG.md)

## Credits

- [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS), which versions up to 1.0.5 ran on
- [Lua](https://www.lua.org)
- UnrealReZen, which packs the Story Steps core's pak
- Microsoft's DirectXTex (`texconv`), for the step pictures
- The Rebirth modding community

## Licence

MIT ([LICENSE](LICENSE)). The repository contains no game files.

FINAL FANTASY VII REBIRTH and its assets belong to Square Enix. This is an unofficial fan project, not affiliated with
or endorsed by Square Enix.
