# Changelog

## 1.1.0

- **No UE4SS needed.** The mod starts by itself from `End\Mods` and runs beside UE4SS and its mods. An installed older
  version is switched off, and its settings are taken over.
- With reLink 2.1 or later, the mod can be switched off in Options > Mods, from the next start on. Without reLink it starts by itself as before.
- **No frame rate drop while a step starts.** Until the party had caught up, the mod kept searching the whole game: on 1.0.5 about 21 fps
  instead of 30, with a stall of about 0.4 s every second, for 12 s after arriving. The steps page opens in about 0.01 s instead of 1 s.
- Confirm and Back on the steps page no longer need a separate helper file.
- **Backing out of a step's questions no longer starts it later.** Leaving Chapter Select after cancelling a step could bring up a
  loading screen or "The step didn't finish starting", and so could a few minutes on the questions.
- The game's own loading can get stuck, rarely, on a black screen. The mod repairs that fault on game version 1.005.
- Before a step starts, the mod checks that Chapter Select's row is that step's own, by name.

## 1.0.5

- **No hitch every few seconds on Chapter Select.** To notice Chapter Select closing, the mod looked up the menu by
  its path, which walks every object in the game: 26-49 ms on the game thread every few seconds, and every second
  after Back or Confirm. The native helper now answers instead, from the menu the game itself calls, in microseconds.
  Without the helper, the old look stays. Helper 0.3.0.

## 1.0.4

- **Japanese.** The mod's messages follow the game's text language (Options > Language Text & Audio). Words the game
  has (OK, CHAPTER 12, CHAPTER SELECT, the main menu, manuscripts) come from the game itself. The steps page was
  already in the game's language. English is unchanged. `language=auto` in `settings.txt` (or `en`, `ja`) chooses.
- **No internal codes on screen.** A step that couldn't start for a reason without its own message showed the core's
  code, such as "(requires_flag_unset)". Each now has a sentence; Chapter 8 and 12's date steps say that the save has
  no date partner yet. The code still goes to `csp-log.txt`.
- The F8 field list, a development path that is off in the release, stays in English.

## 1.0.3

- **Native helper on any game build.** The helper now finds the game code it needs by name, through the address map
  library, instead of a table of addresses for the two 1.005 builds. Checked offline on the six Steam builds from
  January 2025 to 1.005 and on the Epic 1.005 build, and tested in the game on Epic and Steam 1.005. Helper 0.2.0.

## 1.0.2

- **Voices after a step, the remaining cases.** 1.0.1 reset the game's sound categories only when the loading screen
  lifted in the usual way. The reset now runs once however the cover over a step's load ends, including the fallbacks
  used when the loading screen can't stay up. A step that starts straight in a scene raises no cover and resets
  nothing, so the scene's own sound is left alone.
- **Linux and Steam Deck.** The guide and README now give the Steam launch option the game needs under Proton to load
  UE4SS, and what a Chapter Select listing every step in one long list means.
- Requires UE4SS v3, and the Story Steps core 0.3.5, which the zip includes.

## 1.0.1 (2026-12-05)

- **Voices after a step.** After some steps, characters' voices stayed silent until the game was reloaded, while music
  and sound effects played. The game's sound categories are now reset once as the loading screen lifts.
- **Temple of the Ancients labyrinth.** The two steps at the start of the labyrinth ("Level 1: maze entrance" and
  "Level 1: before the gravity switch") left the party standing in open sky. The first maze room now shows, as in the
  story, and stays after a save and reload.
- **Step presses.** The Confirm that opens a chapter's steps no longer starts a step by itself, and a step press is no
  longer now and then taken for a chapter press.
- **Fewer stalls.** Chapter Select Plus no longer reads the game while Chapter Select sits idle, and the core's checks
  after a step run on one scheduler.
- **Step pictures framed by hand.** Each step's picture now centres on its subject in Chapter Select's faded circle;
  four wide group shots keep the whole picture. In 1.0.0 the framing was automatic and some pictures showed little.
- **One step left out: Chapter 11's "before the Vincent fight".** It started straight in a Shinra Manor cutscene. The
  step before it, "after Cloud rejoins", starts a short walk from the same scene. 137 steps.
- Requires UE4SS v3, and the Story Steps core 0.3.4, which the zip includes.

## 1.0.0 (2026-11-30)

First release.

- **Steps page on Chapter Select.** Confirm (pad A, Enter or a click) on a chapter opens its steps on the vanilla
  Chapter Select screen; Back (pad B or Esc) returns to the 14 chapters. Y on the pad or Tab on the keyboard also
  opens and closes the page.
- **138 story steps** across the 14 chapters, each listed once under the game's own name, summary and picture, each
  tested in the game. The first row starts the chapter as vanilla does.
- **Starting a step** asks Chapter Select's usual questions, then one continuous loading screen covers the game's own
  location jump and the setting of the step's story state, party and objective. It lifts once the party is in place.
- **Permanent, like vanilla Chapter Select.** Levels, gear and items carry on; the game autosaves into its autosave
  slot.
- **Manuscript unlock.** A chapter's steps open once the player holds all of its manuscripts, the 29 the story bosses
  give on Hard. Until then the chapter works as in vanilla.
- **Date partners kept** at the Gold Saucer steps of Chapters 8 and 12.
- **Native helper** for Confirm and Back on the steps page, for the Epic Games Store and Steam 1.005 builds. Without
  it, Y and Tab open and close the page.
- Requires UE4SS v3, and the Story Steps core 0.3.3, which the zip includes.
- Known issue: if a step doesn't load correctly (the party, the story or where you stand looks wrong), choose the same
  step again from Chapter Select.
