# How we built Chapter Select Plus

The story of the build, step by step, dead ends included. The player guide and the reference description sit beside
this file in the repository.

## Why

Chapter Select Plus is a mod for Final Fantasy VII Rebirth on PC. The game's own Chapter Select restarts the story at
the start of a chapter. This mod extends that same screen to the story steps inside each chapter: 137 steps across the
14 chapters, each under the game's own name, summary and picture.

An AI built it. Claude Opus 5.5, Anthropic's AI model, working in Claude Code, read the game's tables and code,
wrote the mod, and tested each step it offers in the game through our own test harness. Nobody held a controller for those
tests. A human, the director, set the design and the scope, made the call whenever a step behaved oddly, and tested
the release candidates by hand.

The brief was the move vanilla Chapter Select already makes, made to a step. It is permanent, as it is for a chapter:
the save carries on from the chosen step with the player's levels, gear and items. The machinery for finding, starting
and checking a step lives in a shared core, so that more than one of our mods can use it.

We did the work in the last week of November 2026.

## Tools

| Tool | Used for |
| --- | --- |
| UE4SS 3.0.1 | Running our Lua scripts and our small C++ helper inside the game |
| Our data-table builder and UnrealReZen | Writing the step rows into the game's tables and packing them |
| The game's Unreal editor project and DirectXTex | Making and cooking the step pictures |
| Visual Studio 2022 and CMake | Building the C++ helper |
| Disassembly of the game's code | Finding how Chapter Select starts a chapter, and what Lua can't reach |
| Our test harness and step-testing tool | Letting the AI drive the game, start each step and check the result |
| Python and Lua | Generating the step lists, and offline tests |

## Can the game start a step at all?

The game keeps its chapters in a table. Besides one row per chapter start, it has about 370 rows the developers used
to jump to points inside chapters. Each has a start point, the story flags of that moment, a party preset and some
test actions. The game's own function for changing chapter still works in the released game, and our Lua scripts can
call it.

Our first probes applied one of these rows, and the story state followed. But the developers' party preset reset
levels and gear to test values. That is the opposite of what a player wants.

## Keeping the player's records

The fix was to clean the developers' rows: clear the party preset and drop the test-only actions, such as test
rewards, quest flags and card decks. With those gone, levels, gear and gil stayed as they were.

The first plan was to clean the rows in memory while the game runs, so no data file would compete with other mods.
That was a dead end. The rows are packed data, not objects Lua can edit, and their internal names change at every game
start. So the cleaned rows ship as one small data pak of our own rows. It adds to three tables that none of our other
mods replace.

A second dead end came later. Five early steps in Chapter 2 need the chocobo whistle back after the chapter's reset.
We tried giving it through a party preset of our own. Applying that preset reset the whole profile: gil went from
6,746 to zero and every member's stats went back to base values. We switched it off. The whistle now comes back
through the chapter reset each step runs, as it does in the vanilla reset of the next chapter.

## Placing the player by teleport

The first version applied the step, then teleported the player to the step's start point. Three problems followed.

- **A crash on the next Chapter Select.** Teleporting while the game was still replacing the player character made
  the next Chapter Select load crash. We now wait until the same character has had control for a few seconds.
- **The black void.** The world's origin shifts between regions, so start points read in one area are wrong in
  another. One jump left the player in darkness nearly eight kilometres away. We now read the start point live, after
  the step is applied.
- **The party left behind.** A step whose party set-up doesn't run where the player is leaves the others at the
  chapter's opening spots, often a kilometre away. Once that area unloads, the next save or Chapter Select reads data
  that is gone and crashes. In trials, a plain jump to one Chocobo Ranch step crashed about half the time. Going
  through an earlier step that gathers the party first gave no crash in 8 Chapter Selects and 7 test saves. We
  added a guard: a party member more than 200 metres away fails the jump.

The guard worked, but about a hundred steps had no step that gathered the party. We needed another way in.

## The game's own location jump

We read the code behind vanilla Chapter Select. It doesn't teleport. It lists one row per chapter from a small table,
asks its usual questions, then has the game load the chapter's level and place the party there, rebuilding the world
around them. Lua can't call that load directly, but it can press a row in the menu.

So the core adds one row per step to that table: 374 rows, and the menu then holds 388. Pressing a step's row loads
the game straight into the step, under the game's own loading screen. The core then applies the step's story state on
top. No gather step is needed, and steps on other levels, such as Midgar, the Gold Saucer and dungeon interiors, work
the same way.

Those extra rows had to stay out of sight.

- Hiding them half a second after the menu opened crashed the game. A second after was safe.
- The director then noticed the step rows stayed drawn over the chapter list for as long as the menu was open, past
  the bottom of the screen. The fix sets the list's size to 14 rows before the menu is even built. In the game, the
  core alone showed no overflow in 1,080 frames, and with the mod installed none in 4,800.

One step of our own, the Abandoned Dock in Chapter 2, crashed the game five times. Its row was the 389th, so we first
took it for a row limit and capped the count. Reading the crash in the game's code showed the real cause: the step had
no row of its own for the core to apply after the jump, and the game read a row that didn't exist. With that row added,
the dock works.

## A page of steps on the Chapter Select screen

Choosing a step took three designs.

- **Dead end: a list after the chapter loaded.** The first menu opened in the game's choice window once a vanilla
  Chapter Select had loaded the chapter's start. It worked by keyboard and pad, but it meant two loads.
- **Dead end: a list over Chapter Select.** Pressing Y on a chapter opened its steps in a choice window over the menu.
  It worked, but the director wanted the steps on the Chapter Select screen itself, named as the game names them,
  with each step's summary and picture.
- **The steps page.** The menu's list draws, highlights and presses each cell by its number. Hooks that change that
  number make the vanilla list show a chapter's step rows instead of the chapters. The game then draws its own cells,
  its own right-hand panel and its own text, taken from the step names, summaries and pictures of its Story menu. The
  mod ships only the references to that text.

Some developer rows start inside the same official step, and some match no official step at all. At the director's
call, each official step appears once, at the first row that reaches it, and rows with no official name are left out.

The keys took some care too. F and Enter already confirm on Chapter Select, so the extra key is Tab on the keyboard
and Y on the pad. While a menu has focus the keyboard can't be read by polling, so keyboard keys come from key bindings
and the pad is polled.

## Confirm and Back needed native code

The director then asked for Confirm on a chapter to open its steps, and Back to return to the chapters, as a player
would expect. Lua can do neither. The game's code for a press always opens the keep-progress question, and a Lua hook
can't skip it. Back is handled by the menu's own key handler in C++, which no Lua hook reaches.

So the mod carries a small C++ helper. For one press it sets the menu's state to "closing", which makes the press do
nothing, then sets it back. For Back it takes over one entry in the menu's table of functions while the steps page
shows. At start-up it checks every byte of game code it relies on, separately for the Epic Games Store and Steam
builds of version 1.005, and refuses any other build. Without it, Y and Tab still open and close the page. We proved
it on the Epic Games Store by keyboard, pad and mouse, and on Steam by keyboard and pad.

## Steps that needed their own fixes

Testing showed that some of the developers' rows don't match their place in the story. Each got its own correction.

- **The empty boat.** After the jump to the fight with the Terror of the Deep, the cutscene froze on its first shot.
  The director spotted the empty boat: the developers' row had marked the fight as done and used a party without
  Yuffie, so the scene waited for her. With the row corrected, Yuffie is in the boat, the scene plays and the fight
  begins.
- **The cargo ship.** Chapter 5's rows set none of Chapter 5's own story flags, so steps arrived with no objective. We
  added the flags each step needs.
- **Levels that reset the story.** Some Chapter 6 levels run their own chapter change on arrival and wipe the step's
  story flags. The core now writes those flags once the level has settled, and reads them back.
- **Date partners.** At the Gold Saucer the developers' rows each set one partner and never cleared the others. The
  director's call was to keep the player's own partner. The rows no longer touch it, and each date step appears once.
- **Party members the story places elsewhere.** At many steps the story splits the party on purpose. Each of those
  distances was measured and checked, and the director confirmed the cases where the story was unclear.
- **A locked main menu.** At a few steps the story itself keeps the main menu closed. The director's rule: not a
  problem if the player can move. The mod says the menu opens again once you walk on.

## Testing every step

Our harness drives the game, and a step-testing tool runs each step through the same round. It starts from the
chapter's start, jumps to the step, then checks items and set-up, the progress counter, that the game's objective is
the step's official one, the main menu, and how far each party member stands. It then makes a test save and goes back
through a vanilla Chapter Select, with no crash allowed. A missing reading, a timeout or an unexpected screen counts as
a failure. When the first round looks odd, the step gets three rounds.

The scope moved as we learned.

| Stage | Steps offered |
| --- | --- |
| First plan: open-world and town steps with a known start point | 149 |
| The director's scope: every official step with a start point, repeats merged | 152 |
| After testing, and the steps the director left out | 141 |
| After the director's test of the release candidates | 138 |
| 1.0.1: a Shinra Manor step that started straight in a cutscene, left out | 137 |

Steps left out include those that arrive with no objective, those whose arrival scene never hands back control, those
whose story moves on by itself, and a few that an offline check of their rows predicted would fail.

## The director's test of the release candidates

The director installed the first release candidate as a player would and tried it by hand. That test found what our
automated rounds had not.

- **Every step failed after one long page.** Opening Chapter 4's page of 18 rows and going back made the core record
  18 as the menu's full row count. Every later step press then failed with "data out of date", and the game's own jump
  ran on regardless. The count is now recorded only from a list we haven't redrawn, and the helper holds a step press
  until the core's check has passed. A refused step now shows only its reason.
- **Steps that begin in a fight.** Three steps start their fight before the step's party is set, so the fight used the
  save's party. They are left out.
- **Pictures.** The Story menu's pictures are rectangles, and they filled the round frame. Each step's picture now sits
  across Chapter Select's faded circle, on a blurred copy of itself.
- **Manuscripts.** Showing manuscript counts on the steps page crashed the game twice: once when a text setter was
  given the wrong kind of string, and once when the mod read a hook's values after the game's own function had run.
  The director chose no counts on the steps page, and set the unlock: a chapter's steps open once the player holds all
  of its manuscripts, the 29 the story bosses give on Hard.
- **A sticky menu.** Chapter Select felt slow to respond. Each look for the menu searched every live object, 100 to 190
  milliseconds on the game's main thread, twice a second. The core now finds the menu once and looks it up by name, at
  20 to 80 milliseconds, and the mod looks only every two seconds.
- **Two loads.** Every jump looked like two loads, with the area shown in its old state in between. The loading screen
  now stays up from the end of the game's own load until the party is in place. The area still showed for a second:
  each read of the game's state took over a tenth of a second, so the core saw the load's end late. A second loading
  screen raised early was taken down by the game with its own. What works is the game's black fade filter, held
  under its loading screen from the moment the party is back until our loading screen is up.
- **A late message.** A note from one step's checks could land during the next jump. A newer step now silences the
  older one's messages.

## Test results

| Test | Result |
| --- | --- |
| Steps offered | 137, each passed in the game |
| Chapter Select with the core installed | 14 chapters on screen; no overflow in 1,080 frames, and none in 4,800 with the mod |
| Confirm and Back | Work on the Epic Games Store 1.005 build by keyboard, pad and mouse, and on Steam 1.005 by keyboard and pad |
| Without the helper | Y and Tab open and close the steps page; Confirm and Back stay vanilla |
| Records after a jump | Levels, stats, gil and items unchanged, checked at every step |
| Saves and Chapter Select after a jump | A test save and a vanilla Chapter Select after each step (a fresh load where the story keeps the menu closed), with no crash |
| Date partners | The save's partner kept in Chapters 8 and 12 |
| The director's test | The issues above fixed; the release build checked in the game on 30 November 2026 |

## Known limits

- If a step doesn't load correctly, with the party, the story or where you stand looking wrong, choose the same step
  again from Chapter Select.
- The step pictures are framed automatically, and some show little of their subject. Version 1.0.1 will frame each one
  by hand.
- Some official steps have no start point in the game's tables, so the page doesn't offer them. We added one of our
  own, the Abandoned Dock, at the director's request; building more is left for later.
- Steps that failed testing are left out rather than offered half-working.
- We tested on the Epic Games Store build 1.005. The helper finds the game code by name and was checked offline on
  the Steam builds from January 2025 to 1.005 and the Epic 1.005 build; it stays off if it can't find something.
- A very short tap of Y on the pad can be missed. Confirm and Back aren't affected.

## Credits

- UE4SS, and the Final Fantasy VII Rebirth build of it on Nexus Mods
- UnrealReZen, which packs the core's data
- Microsoft's DirectXTex, for the step pictures
- The Rebirth modding community

## 1.1.0's first game test (2026-12-25)

- **Back stayed vanilla.** The code search runs on a copy of the game's code, so the addresses it returned were in the copy. Translating them
  to the running game (its base plus the offset) fixed it.
- **No player character isn't a sign of a jump.** There is none while Chapter Select is open, so the wait for the player's answers ended at
  once. Backing out of the questions could then bring up a loading screen in the field.
- **An open question has no time limit.** After five minutes a message covered it. Closing the menu or another press ends the wait instead.
- Tested on Steam and Epic 1.005: without UE4SS, beside UE4SS 3.0.1 and beside 4.0.0.
