# Chapter Select Plus: player guide

Chapter Select Plus extends the game's own Chapter Select to the story steps inside each chapter. Pick a chapter, then
one of its steps, and the story continues from that step with your levels, gear and items. It offers 137 steps across
the 14 chapters, each under the game's own name, summary and picture.

## Requirements

- FINAL FANTASY VII REBIRTH for PC. We tested on version 1.005, Steam and Epic Games.
- UE4SS isn't needed. If you use it for other mods, it can stay.
- On Linux or Steam Deck (Proton), the Steam launch option `WINEDLLOVERRIDES="d3d9=n,b" %command%`, so the game loads
  the mod. If you already have such an option, add `d3d9=n,b` to it, separated by a semicolon. We haven't tested the mod there.
- A save with Chapter Select open, and the manuscripts of each chapter whose steps you want (see
  [The manuscript unlock](#the-manuscript-unlock)).

The mod finds the game code it needs by name. If it can't find what Confirm and Back need, those stay vanilla, and Y (pad)
or Tab (keyboard) still open and close the steps page.

## Install

1. Close the game.
2. Extract the zip into the game's folder, the one that holds `End`, keeping the folders. It adds:
   - `End\Binaries\Win64\d3d9.dll`, which starts our mods with the game (the same file in each of them)
   - `End\Mods\ChapterSelectPlus` and `End\Mods\StoryStepsCore`
   - in `End\Content\Paks\~mods`: `StoryStepsCore_P` and `ChapterSelectPlus_P`, three files each (`.pak`, `.ucas`,
     `.utoc`)
3. Start the game.

**Updating from 1.0.5 or older**, which ran in UE4SS: extract over it and start the game. A message says that the old version is switched
off now; close the game and start it again. That second start takes over your settings, so only after it delete `ChapterSelectPlus` and
`StoryStepsCore` in `End\Binaries\Win64\ue4ss\Mods`. Left there, they do nothing.

With [reLink](https://www.nexusmods.com/finalfantasy7rebirth/mods/2635) 2.1 or later, Options > Mods can switch the mod off, from the next
start on. An older reLink doesn't stop it. The two paks are entries of their own there: switch them off together with the mod, or
Chapter Select lists every step in one long list.

## Use it

Open the main menu and choose Chapter Select. The list shows the 14 chapters, as in vanilla.

| | Pad | Keyboard | Mouse |
| --- | --- | --- | --- |
| Open the highlighted chapter's steps | A or Y | Enter or Tab | click |
| Move the highlight | D-pad | arrow keys | wheel |
| Back to the 14 chapters | B or Y | Esc or Tab | right-click |
| Start the highlighted step | A | Enter | click |
| Leave Chapter Select (on the chapters) | B | Esc | |

- **The steps page** lists the chapter's steps in story order, each under the name the game's Story menu gives it,
  with its summary and picture in the panel on the right. Long pages scroll.
- **The first row** is the chapter itself. Confirm there starts the chapter, exactly as vanilla Chapter Select does.
- **Choosing a step** asks Chapter Select's usual questions. Answer them as for a chapter; backing out of them leaves
  you on the steps page.
- **The load.** One loading screen stays up while the game moves you to the step and the step's story state, party
  and objective are set. It lifts once the party is in place. In our tests a step took between about one and three
  minutes to load, depending on where it is.
- **As in vanilla, the pointer doesn't move the highlight.** A click confirms the highlighted row.

### What carries over

The change is permanent, as with vanilla Chapter Select. Your levels, gear, items and gil carry on; the story, the
party and where you stand become the step's. The game autosaves into its autosave slot, as it does after a chapter
select. **Save to a spare slot first** if you want to come back to where you were.

At the Gold Saucer steps of Chapters 8 and 12 your date partner stays the one your save already has. These steps need
a save that has reached the point where the game chooses the partner.

### The main menu after some steps

At a few steps the story itself keeps the main menu closed for a while after you arrive (for example on the dolphin
pier in Junon, or in Barret's part of the Mythril Mine). The mod then says so: the main menu opens again once you walk
on or the next scene or fight has started.

## The manuscript unlock

A chapter's steps open once you hold all of that chapter's manuscripts: the 29 manuscripts the story bosses give when
beaten on Hard. Until then:

- Confirm on the chapter starts it as in vanilla;
- Y or Tab on the chapter shows "Chapter N's steps open once you hold all of its manuscripts."

The vanilla chapter list shows its own manuscript counts; the steps page shows none.

| Chapter | Manuscripts from |
| --- | --- |
| 1 | Materia Guardian |
| 2 | Midgardsormr |
| 3 | Rude and Elena (Mythril Mine); Mythril Golem |
| 4 | Terror of the Deep; Roche (Junon) |
| 5 | Jenova Emergent |
| 6 | Grasptropod |
| 7 | Custom Valkyrie; Gigatrice |
| 8 | Dyne; Anuran Suppressor |
| 9 | Specimen H1024; Crimson Mare Mk. II |
| 10 | Gi Nattak |
| 11 | Heretic Rayleigh; Yin and Yang; Forgotten Specimen; Galian Beast; Roche (Nibelheim) |
| 12 | Abzu (colosseum); Rude and Elena (colosseum); Rufus and Darkstar |
| 13 | Red Dragon; Reno and Rude (Temple); Tseng and Elena (Temple); Demon Gate |
| 14 | Jenova Lifeclinger; Sephiroth Reborn |

## Settings

`End\Mods\ChapterSelectPlus\settings.txt` (made at the first start), one `key=value` per line. The mod reads it when the
game starts, so restart the game after a change.

| Key | Default | What it does |
| --- | --- | --- |
| `expand_keys` | `Gamepad_FaceButton_Top,Tab` | The keys that open and close the steps page, comma separated: pad buttons by their Unreal name (`Gamepad_FaceButton_Top` is Y), keyboard keys by name |
| `native` | `1` | `0`: Confirm and Back stay vanilla, and Y or Tab open and close the page |
| `debug` | `0` | `1` logs the highlighted chapter, the expand key and Chapter Select opening and closing |
| `language` | `auto` | The messages' language: `auto` follows the game's text language (Options > Language Text & Audio; English and Japanese), `en` or `ja` chooses one |
| `show_candidates` | `0` | Development only. Leave it at `0` |

Only `show_candidates` and `language` are in the shipped file; add the others as you need them.

## Troubleshooting

The mod writes `ChapterSelectPlus.log` in its folder. `End\Mods\RebirthStarter.log` says which of our mods were started.

| What you see | What to do |
| --- | --- |
| A step doesn't load correctly: the party, the story or where you stand looks wrong | Choose the same step again from Chapter Select |
| "Chapter N's steps open once you hold all of its manuscripts." | Beat that chapter's story bosses on Hard (see the table above) |
| Confirm on a chapter asks the vanilla questions, but Y or Tab opens its steps | The mod didn't find the game code Confirm needs, or `native=0` is set. `ChapterSelectPlus.log` says which |
| Chapter Select lists every step in one long list, or neither Confirm nor Y or Tab opens any steps | The mod isn't running. Check that `d3d9.dll` is in `End\Binaries\Win64` and both folders are in `End\Mods`, and look at the two logs. On Linux or Steam Deck, also check the launch option under Requirements. Don't start a step from the long list |
| "Story Steps data is missing" or "Story Steps data is out of date" | The `StoryStepsCore_P` files are missing or from an older version. Reinstall from the zip |
| "The game is still busy. Try again in a moment." | Wait a few seconds and choose the step again |
| "The step started, but you weren't placed at its start." or "The step didn't finish starting." | Check where you are before you save; if it looks wrong, choose the step again |
| "Your party was left behind." | Don't save. Use Chapter Select to start the chapter or the step again |

After changing any of the mod's files, restart the game.

## Uninstall

Close the game, then delete:

- `End\Mods\ChapterSelectPlus` and `End\Mods\StoryStepsCore`;
- `End\Binaries\Win64\d3d9.dll`, if no other of our mods is in `End\Mods`;
- the six `StoryStepsCore_P` and `ChapterSelectPlus_P` files (`.pak`, `.ucas`, `.utoc`) in `End\Content\Paks\~mods`.

## Conflicts

The `StoryStepsCore_P` pak adds rows to three of the game's tables: `Chapter`, `ChapterReset` and `StoryJump`. A mod
that replaces any of these tables conflicts with it. None of our other mods changes them.
