# Chapter Select Plus: status

The vanilla Chapter Select, extended to the story steps inside each chapter. The change is permanent, like vanilla:
the player's save carries on from the chosen step with their levels, gear and items. It is built on the shared Story
Steps core (`CaitGPT/FFVII-Rebirth-Story-Steps`, UE4SS folder `StoryStepsCore` and the shared pak `StoryStepsCore_P`).

## Scope of 1.0: superseded (see "Scope change" below)

Earlier (owner, 2026-11-24: "Widen to 149"):

- **In:** the 149 open-world and town steps on their chapter's level with a known start point. They ship in chapter
  batches, and each step is checked in the game before it ships.
- **Out of 1.0:**
  - 34 interiors filed under the open world (mines, reactors, Shinra Manor, Junon's facility): they need one teleport
    test per interior;
  - 51 steps on other levels (Midgar, Gold Saucer, Chapter 12's areas): they need travel to the level first;
  - 25 steps whose start points aren't read yet;
  - 3 steps with the whistle gap.

## Where things stand

- Feasibility and probes: `chapter-select-plus-feasibility.md` on FFVII-Modding branch
  `claude/chapter-select-plus-4b459b` (§6 probes, §8 Stage 0b, the scope proposal beside it).
- **Core in the game (2026-11-24, second turn; details in the core's `docs/CORE.md`):**
  - **Fixed in 0.1.2:** 0.1.1 crashed the next Chapter Select load after every jump. The cause was teleporting
    while the game was still replacing the pawn; 0.1.2 waits until the game is ready, and the crashing flow then
    loaded cleanly.
  - **Fixed in 0.1.3, proven in the game:** the world origin shifts between regions, so the start point is resolved
    live. With stale coordinates (0.1.2) the player ended in a black void in Chapter 7. On 0.1.3 the same jump
    (`Chapt_0007_410`, 2,232 m) placed the player on the start point, and the next Chapter Select load was normal.
- **The two menu oddities:**
  - **Pause-only after a jump** came from the early teleport in core 0.1.0/0.1.1 and is gone since 0.1.2. What
    remains is the game's own:
    - a ~1 s menu lock after any teleport;
    - up to ~20 s at `Chapt_0002_120`, whose start point sits inside the first chocobo sighting's "action limit"
      (forced walk, camera held). This is the owner's slow-walk state, driven by `ActionLimit` rows.

    Core 0.1.5 reports `main_menu` after every jump and never refuses for it. CSP shows the note.
  - **The main menu opening by itself** is the test harness's cutscene auto-skip. It presses Menu to skip a scene
    and leaves the main menu open when there's nothing to skip; its own log matches every case. Reported as
    CaitGPT/FFVII-Modding#799. Not CSP, not the game.
- **CSP must wait for the arrival to settle** before calling the jump: straight after an arrival the core refuses
  with `no_field_control`.
- **Still open:** walking into the Turks zone (the route was blocked ~50 m out; the menu stayed free).
- **The step menu works in the game (2026-11-24, 13:19–13:35 UTC, evidence
  `D:\FF7RebirthModding\Mods\ChapterSelectPlus\Evidence-20261124g`):**
  - After the vanilla Chapter Select (Chapter 2), the list opened by itself in the game's own window.
  - **Keyboard:** arrows and Enter picked "Kalm: climb the tower", the confirmation appeared, and the step started
    (core jump ok, teleport, 0 m from the start, menu free).
  - **Pad:** D-pad and A picked and started "Kalm: escape to the inn" (ok). B goes back from the confirmation, B on
    the first page closes the list, and F8 reopens it at the chapter's start.
  - **Fixed after the test:** the menu now samples every 50 ms while open (at 200 ms a short B could be missed), and
    labels start with a capital.
  - **Known:**
    - Esc closes the list, but the game then opens its own main menu (Esc's own key; it can't be closed from Lua).
    - Backspace isn't read.
    - On the keyboard the clean way out is the first row, "From the start of the chapter".
- **Next:** check the steps chapter by chapter (vetted steps go in `data/vetted.tsv`, then `tools/build_steps.py`).

## Chapter 12 date partner (core 2164f92, 2026-11-26; 131 proven in the game, the others after core a3efdc7)

- The partner is six story flags, `stfStory2350_GOLDS_ch12_datePartner_is{Tifa,Aerith,Yuffie,Barret,RedXIII,Hazure}`.
  Rows `Chapt_0012_130`-`135` are one story step (`2350_GOLDS_ch12_step065_010`, "before joining the colosseum") in
  six partner versions: 130 Tifa, 131 Aerith, 132 Yuffie, 133 Barret, 134 Nanaki, 135 the others (Cait Sith). The
  developer rows `138debug1`-`3` (Colosseum fights; not offered, Boss Rematch uses them) set Barret.
- Each row's debug group sets its own flag (Type 202) and never clears the others. Only
  `act2350_setFlag_datePartner_ch12_allOFF` (Type 57, unset) does, and no row runs it. A jump from a save with another
  partner left two set (Boss Rematch: a Tifa save plus 133 gave Tifa and Barret). The game's conditions test them in a
  fixed order, so the earlier partner wins and the row's own party set and lock don't run.
- **Fix (core row_fixes):** all nine rows run allOFF before their own group, so after the jump only the row's partner
  is set. The steps page lists the six versions by partner, so the player picks the partner; nothing of the old
  partner is kept.
- **Possible later (not built):** offer one entry that picks the version matching the save's own partner flag (the
  core can read story flags, `game_ue4ss.lua` IsStoryFlag), falling back to the list when none is set.
- **Check at Chapter 12 vetting:** from a save with another partner, jump to 133; only `isBarret` is set and Barret is
  in the party. Then the same for one more version.

## Testing plan (owner, 2026-11-24: "Go with the recommendation")

- **Every step gets an automatic jump check in the game**, scripted to run unattended:
  1. the vanilla Chapter Select into the chapter;
  2. the core's jump;
  3. four checks:
     - landed on the start point (or placed by the game for a party switch);
     - levels, stats, gil and items unchanged;
     - main menu free, or locked where the step is known to lock it;
     - the step's own objective showing.

  The next step's Chapter Select load also checks that the jump left nothing that crashes the game.
- **Play on to the next objective** for one or two steps per group (docs/STEP-GROUPS.md in the core) and for every
  outlier. A play-on that needs a fight or minigame the harness can't handle yet is skipped and marked so, not
  forced.
- **A step goes into `data/vetted.tsv`** once its checks pass. Anything that fails is held back and listed.
- **Order:** the offline grouping first (done: core `docs/STEP-GROUPS.md`), then chapter by chapter, with a report
  after each chapter batch.
- **Open:** the owner's answer approved the recommendation that included leaving out the 48 Temple of the Ancients
  steps (101 steps), while the plan message names 149. Chapter 13 waits for this to be confirmed.

## Chapter 2 batch (2026-11-24, 13:43–14:20 UTC, evidence `Evidence-20261124h`)

- **Jump checks:** all 10 steps passed the four checks (landed at 0 m, set-up and all 1,068 item counts unchanged,
  menu free, the step's own objective). `Chapt_0002_120` passed on review: its ~20 s menu lock is over within the
  core's 30 s re-check.
- **Vetted (8):** 010, 030, 050, 060, 070, 100, 130, 135.
- **Held (2):** 110 and 120. The vanilla Chapter Select load after them crashed: after 110 once in two runs, after
  120 once in one. It is the same call stack (4D716419, `ff7rebirth_+f4a3a3`) as this morning's crashes with core
  0.1.1. The 0.1.2 ready-wait made it rarer but didn't remove it. No save was damaged: the crash comes before the new
  chapter's autosave.
- **This crash blocks the release** until it's understood. A player who uses Chapter Select again after a step
  could hit it.
- **Not done yet:** the play-ons (one or two per group, and the outlier 120, whose next objective is the Piko catch, a
  one-off minigame the owner plays).

## Scope change (owner, 2026-11-24: "I want to get every step working before we release")

- **The release scope is every real story step**, not the 149: the Temple of the Ancients, the interiors (34), the
  other levels such as Midgar and the Gold Saucer (51), the unread start points (25) and the whistle-gap steps.
  Nothing releases until all of them work.
- **The testing plan is unchanged:** an automatic check for every step, plus playing on to the next objective for
  the sample and the outliers.
- **Order:**
  1. the Chapter Select crash first (it blocks everything);
  2. then the chapters, taking the hard groups as they come: read the missing start points; placement in interiors
     and on other levels (load first, then teleport); the Temple of the Ancients;
  3. the whistle: options (compatible builds of Junon Colosseum and No Popups carrying the redirect, or a single
     shared table build) go to the parent before anything is built;
  4. anything that needs the owner (for example the Piko catch play-on) is marked, and work goes on with the rest.

## The crash after some jumps, fixed in core 0.1.6 (2026-11-24/25)

- Cause: a step whose party set-up doesn't run where the player is leaves the party at the chapter's opening spots;
  once that area unloads, the next save-data export (Chapter Select or a save) can crash. Details in the core's
  `docs/CORE.md`.
- Core 0.1.6: every step needs a confirmed gather route (`data/gather.tsv`): `self`, or a step whose set-up brings the
  party, jumped to first. No route: refused (`no_gather_route`). A party member over 200 m away after placement fails
  the jump (`party_left_behind`). CSP 0.1.0 now needs core 0.1.6 and explains the three new refusals.
- Checked: 110 and 120 through 100, 4 Chapter Selects and 3-4 test saves each, no crash (Evidence-20261125).
- Steps with no party set-up at or before them (all of Chapters 3 and 13, most of 8, some of 1, 4, 12 and 14) are
  tried with their own jump first; the guard decides. The game's own location jump (probe LJ1, built, untried) is the
  fallback for steps that strand the party.

## Vetting rules (owner, 2026-11-25)

- **One round per step:** the core's jump from the chapter's start, then items, set-up, progress, objective, main
  menu, party distances (all must read positively), a test save to slot 10, and a vanilla Chapter Select back to the
  chapter's start (exit 0, progress back, no crash). **Three rounds** when round 1 looks off: a party member over
  30 m away, an arrival over 120 s, or a warning.
- **Fail loudly:** a missing reading, a timeout, a refused action, an unexpected screen or a non-zero exit is a
  failure. A failing step is held with its reason and a screenshot; the run goes on only if a Chapter Select brings the
  game back to the chapter's start cleanly. A crash always stops the run.
- Tool: `Stage0b/vet3.py` (outside the repos). Self-test: the core's guard flagged party members moved 1 km away;
  vet3's party decision checked on the recorded readings (stranded fails, gathered passes, unreadable fails). "Plain"
  jumps to 120 seemed to gather the party on 2026-11-25; the cause was the tool: its `self` route didn't send
  `gather=self`, so the core used the catalogue's route through 100. Fixed (vet3, core test a0a8f99); the real
  known-bad self-test is rerun after the Chapter 2 batch.
- **Unreachable main menu (owner, 2026-11-26: "When the menu isnt reachable after a step, as long as we can move
  around, don't consider that a blocker"):** when the test save can't open the main menu, or the step's note says the
  game locks it (`No test save or Chapter Select back`), vet3 proves the player moves (one or two short pulses, at
  least 0.5 m) and goes back by a fresh load instead of a Chapter Select. First case: `Chapt_0004_060` (dolphin pier).
- Fewer actions per step: no save loads between steps (only at the start of a run or after a crash), one Chapter
  Select per step (CSP always jumps from the chapter's start), waits for conditions instead of fixed sleeps,
  screenshots on failure only.

## The steps page on Chapter Select (owner, 2026-11-25: "Expand button")

- **Design:** in the vanilla Chapter Select, highlight a chapter and press the expand button (pad Y, keyboard Tab by
  default; `expand_keys=` in settings.txt) to open that chapter's steps on a page of their own, named by step, paged
  ten at a time. Never one long list. Confirm on a chapter stays vanilla. "From the start of the chapter" on the page
  presses the chapter as Confirm would.
- **How a step starts:** the Story Steps core's location jump (core 0.2.0): CSP presses the step's hidden row, the
  game asks its usual questions (keep progress, difficulty), then loads straight into the step under its own loading
  screen. One load, no chapter-start load first. The pak's 374 extra rows are hidden each time the list opens.
- **Replaced:** the step list that opened by itself after a chapter's start loaded. F8 at a chapter's start still
  offers the list in the field (the core's teleport jump).
- **Why not Confirm or inline rows:** a Lua hook can't stop the vanilla press (Confirm always opens the reset
  question), and the list's extra rows show the chapter's own title (seen: "Chapter 10 Watcher of the Vale" 23 times).
- **Owed in the game:** the choice window over the Chapter Select menu; which keys the menu leaves free (Y/F
  assumed); the highlight hook firing on open; the whole flow by keyboard and by pad. Vetting so far used the
  teleport jump: steps started this way need the location jump vetted (no gather routes needed).

### Game turn 2026-11-26 (evidence `Evidence-20261126`)

- **Worked, by pad and keyboard:** Y (pad) or Tab (keyboard) on Chapter 2 opened its steps page over Chapter Select;
  a step, its confirm page, the vanilla questions, then the location jump put Cloud 1 m from "Kalm: climb the tower"
  (party guard passed, main menu enabled). B and Esc close the steps page only; Chapter Select stays open. Chapter 1
  (no steps) shows a message. The refusal path showed "Story Steps data is out of date" when the pak lacked the rows.
- **Fixed during the turn:** F confirms in Chapter Select (now Tab). The keyboard isn't readable by polling while a
  menu has the focus (Tab held 400 ms unseen), so keyboard keys come from UE4SS key binds. Hiding the location rows
  0.5 s after the list opened crashed the game (access violation); they are now hidden 1 s after, with no hook on
  cell set-up (no crash in 3 openings since). One game-thread call at a time (UE4SS's `lua_instances` race).
- **Open:** pad taps are polled: Y was missed 1 of 5 at the harness's 120 ms tap (all 150 ms and longer taps seen).
  A hook-driven or per-frame read would fix it.

### Owner, 2026-11-26: the steps page is the vanilla Chapter Select screen itself

"I want the list of substeps to be displayed on a screen just like this screen [Chapter Select] ... not as a popup
menu", with the game's **official step names** (Chapter 2: "Searching for Friends", "Bucolic Kalm" with two child
steps, "A Date with Aerith" ...), and the **right-hand panel filled with each step's description and picture** as the
Story menu shows them.

- **Proven in the game (probe `eval-csinfo.lua remap`):** pre-hooks on `OnChapterListSetupItem` and
  `OnChapterListSelectedIndexChanged` that add an offset to the cell index (`param:set`), plus `SetItemCount` and
  `RefreshItems`, make the vanilla list draw a chapter's own step rows (rows 29-44 for Chapter 2) with the game's
  cells, highlight and right-hand panel; undoing it restores the 14 chapters. `_ChapterInfos` (18 leftover
  description ids) is not what the cells are drawn from.
- **Official names, descriptions:** the game's Story tables (`StoryResident` and per-area `Story`; columns
  `ItemName` title id, `Description`, `ParentID`, `StoryType` 1 chapter / 2 step / 4 sub-step,
  `StoryProgressFlagID`). Titles `$str<area>_ChNN_StepNNN`, sub-steps `..._sNNN`. A Chapter row links to its
  current step through the story flags its actions raise (268 of 366 rows resolved offline; the rest need more
  tracing or a runtime read). Mapping: `Evidence-20261126/chapter-row-step-names.tsv` (development data, not shipped).
  The mod ships text ids only; the game draws its own text.
- **Plan:**
  1. Pak: each step's location row gets the step's title and description text ids and the step's picture (the Story
     row's image column, to be found), so the game draws them.
  2. CSP: expand (Y / Tab) remaps the list to that chapter's rows (cell, highlight and press), one cell per step;
     Confirm on a step goes through the vanilla questions; the core watches that press and applies the step.
  3. Back: B/Esc on the steps page should return to the chapters, not close Chapter Select (vanilla handles B; to
     be solved: re-open, or catch it before the menu closes).
  4. Rows the Story data names twice (e.g. Chapter 3 020/030/040 all "Where They Lead") need a rule: one cell per
     official step (the first row reaching it), or sub-step names where they differ.
- **Found on the way:** after the location jump to Chapter 3 020/030/050/060 the HUD objective read "Shadowy
  Figures" (a step 010 sub-step) where the Story data expects "Where They Lead" / "Escape the Depths": the step's
  story flags aren't all set. To fix in the core before those steps can be vetted.

### Game turn 2026-11-26 (02:31-, evidence `Evidence-20261126b`): the steps page in the game

- **Works (CSP 0.3.0, core 0.3.0):** Tab (keyboard) and Y (pad) on Chapter 2 turn the vanilla list into the chapter's
  steps, drawn by the game: "Chapter 2 A New Journey Begins" (the chapter's start), then Bucolic Kalm, A Date with
  Aerith, Fugitives, Fleeing the Scene, Help from a Local, On Our Way, Bill's Chocobo Ranch, Tracing the Tracks, Home
  on the Range, Piko's Prep. The panel shows each step's picture and summary (A Date with Aerith: "After reuniting
  with Aerith at the base of the clock tower..."). Enter on "A Date with Aerith": the vanilla questions, the jump, the
  core's check ok (1 m from the start, main menu enabled), Cloud at the clock tower stairs. Y/Tab again returns to
  the chapters; B/Esc leave Chapter Select as in vanilla.
- **Fixed in the turn:** the highlight now lands on the first step on entering and back on the chapter on leaving
  (`SetSelectedIndex` with the callback; the panel follows).
- **Look:** the Story menu's pictures are rectangular, so they fill the panel instead of the round frame.
- **The stale "Shadowy Figures":** only the HUD's objective banner at arrival. After the jump to Chapter 3 020 the
  story flags are right (step 010 and its sub-step complete, step 020 in progress) and the game's objective is
  "Where They Lead".
- **Whistle preset: a dead end.** The core's `ChangeChapter(140, Debug)` with a whistle-only `DebugPartyList` preset
  reset the profile (gil 6,746 -> 0, every member's stats to base). Off in the pak; the whistle gap stays open.
- **Harness:** redeployed at c97f2376 (MCP). The exporter samplers were not installed: `Install-PersistentSamplers.ps1`
  refuses because `FF7RNavigationProbe` is disabled in this rig's mods.txt (the coordinator's call).
- **Chapter 2 re-vetted on the location-jump path (vet3 `VET_MODE=location`, the steps page's path):** 7 of the 10
  pass (010, 030, 050, 060 and 110 with 3 rounds each, for the party scattered around Kalm by the story, 83-125 m, and
  110's 125 s arrival; 070 and 100 with one). Each round: the jump, items and set-up unchanged, progress, the game's
  objective equal to the step's official Story step, main menu, party, a test save and a Chapter Select, no crash.
  120, 130 and 135 next turn (`Evidence-20261126b/vet3-ch2-lj.tsv`).
- **Tool fixes on the way:** vet3's party reading replaced the driver's probe (the next jump ran the wrong probe);
  `tasklist` answering empty for a moment read as a crash. Both fixed in `Stage0b`.

### Game turn 2026-11-26 (05:17-06:36 UTC, evidence `Evidence-20261126c`): Chapter 2 done, Chapter 3 begun, footage

- **Chapter 2 passes on the location-jump path, all 10 steps** (120, 130 and 135 this turn, one round each; the other
  seven last turn). `data/vetted.tsv` now carries the location-path evidence for each.
- **Chapter 3:** 020, 030 and 040 pass with 3 rounds each. 020 and 030: Barret and Red XIII stand where the story puts
  them (528 m and 247 m; `data/elsewhere.tsv` in the core); 040: both 49 m off. The core accepted those placements;
  the test tool (vet3) now reads the catalogue's `elsewhere` too and counts such members toward the 3-round rule.
- **Held: `Chapt_0003_050` (Barret's part).** It arrives with the main menu locked: pausing shows only Resume, still
  locked 5 min later, so Chapter Select can't be reached until the segment moves on. The Mythril Mine's tables set
  camera limits over Barret's part (`lim1230_Barret_Long`, look-at on Cloud, 500 m interest radius; action type 207
  in `Action.csv`), so vanilla very likely locks it there too. To confirm against a vanilla save at that point before
  it is offered. Recovered by force-closing and reloading the Chapter 12 save. 060-090 next turn.
- **Footage (Mod Demo, recording active):** Chapter Select, Y on Chapter 2 (the steps page with the official names,
  pictures and summaries), down to "A Date with Aerith", Confirm, the vanilla questions, the loading screen, Cloud at
  the clock tower stairs in Kalm (core check ok, 1 m from the start, main menu enabled). **2026-11-26 06:32:28Z to
  06:35:08Z.** No production test event: registration was refused because Boss Rematch's test from 05:09Z ("Relive
  Memories at Chadley's machine") was still open in the harness. Cut by time from the session recording.
- **Scope in the steps list:** `tools/build_steps.py` now follows the owner's "every real story step" (2026-11-26):
  262 non-developer steps with a location-jump row, interiors and other levels included (was the 149 open-world
  steps). 13 vetted.
- **Tool fixes:** vet3 looks again 5 s later before deciding Chapter Select didn't open (it drew late after a test
  save at 040).

### Game turn 2026-11-26 (07:54-09:19 UTC, evidence `Evidence-20261126d`): Chapter 3 done but 050, Chapter 4 begun

- **Chapter 3: 060, 070, 080 and 090 pass** (one round each, 070 three rounds: Tifa and Aerith 38-39 m off). Chapter 3
  is 7 of 8; 050 stays held.
- **`Chapt_0003_050` probed again** (`probe050-console.txt`, `p050-standing.png`): the location jump places Barret's
  party on the step's own set-up points (the "Cave" points, 124 m from `Start_Chapt_0003_050`, 51 m below the Gate
  aim-camera point). `IsEnableFieldFullScreenMainMenu` stayed false for 60 s standing; the route to the objective was
  refused (317 m away, off the baked navmesh), so walking on wasn't tried. Still no vanilla save at that point to
  compare. Force-closed and reloaded the Chapter 12 save.
- **Chapter 4 (location path): 010, 020, 080 and 030 pass** (020 and 030 three rounds: Red XIII 61 m, Yuffie 77 m).
- **040, 050, 060 and 090 held on the objective check.** The game's objective on arrival is exactly what each row's
  own debug flags predict: 050 Step080 ("Fact-Finding" on the HUD), 060 Step093, 040 and 090 none (040's HUD still
  showed Chapter 4's first objective; 090's was empty). The page had named 050 and 060 after the next step, because
  the naming also counted flags the step's scene objects raise later. **Core `032237c`** names each step by its
  arrival state, falling back to the objects' flags only where the row's own flags name no step. That changes 19 rows'
  names and gives `Chapt_0012_120`-`125`, which had none, a name. 050 and 060 need checking again.
- **No objective on arrival, predicted offline for 25 rows** (their own flags name no step): Ch1 010, 020, 110;
  Ch4 040, 090, 510; Ch5 020, 040, 060; Ch6 0300; Ch9 220, 410, 420, 610, 620, 630, 640; Ch11 050, 540, 550;
  Ch12 140; Ch14 010, 020, 040, 050. For each, the game turn has to show whether the story moves on from the arrival
  (a trigger nearby) or the step is stuck.
- **The run stopped at 060's Chapter Select back:** the harness refused an Esc in the field (`field_input_not_requested`).
  To look at next turn. 070 and 499-680 not run.
- **No footage this turn.** Saves restored (slot 000, common, device); only test slot 10 differs.
- **Tool changes (Stage0b, not in a repo):** vet3 writes the harness's full objective reply per step
  (`objective-<row>.json`) and saves its screenshots in the current evidence folder (they went to
  `Evidence-20261125b` before).

### Official steps with no start point (owner, 2026-11-26: "We'll save that for later")

The page lists the game's own start points only (Chapter table rows). Chapter 2's Story menu has 20 official steps;
11 of them (and one named part) have a start point. The other 9 (Searching for Friends, which the chapter start
covers, View from the Top, Quite the Sight, Abandoned Dock, Shopkeeper Chloe, Downtime, Bringing the World to Life,
Practice, Break in the Saddle) and the parts Maghnata Books, Armed and Dangerous and Up and Over have none. Building our
own starts for them (story flags, position, party) is deferred: not for the first release unless the owner asks.

### Abandoned Dock, Through the Swamplands and Down and Out (owner, 2026-11-26)

Owner: "try adding the Abandoned Dock and Through the Swamplands steps and put the start points as the Fast Travel
Arrival point for the Grasslands' Abandoned Dock ... also put Down and Out on there too".
- **Abandoned Dock** (`Chapt_0002_105`, core `1ddf724`): our own step row (core `data/extra_steps.tsv`), a clone of
  On Our Way (`Chapt_0002_100`) with the Abandoned Dock story flags (Step010 complete, Step020) and its start at the
  dock's fast travel arrival point (`Area_1000_PlaceIcon_03_WarpPoint`). Progress 2100, as at On Our Way.
- **Through the Swamplands** (`Chapt_0002_140`, `180`, `190`; the page shows the first): the game's own start points.
  The whistle gap is closed on the location path: each step's ChapterReset clone gives the chocobo whistle back, as
  the vanilla Chapter 3 reset does.
- **Down and Out** (`Chapt_0002_080`, Kalm underground) was never dropped: it was an interior, outside the old
  149-step scope, and hasn't had its game check yet.
All three to check in the game.

### Game turn 2026-11-26 (10:05-11:21 UTC, evidence `Evidence-20261126e`): Down and Out, Swamplands, Abandoned Dock

- **Down and Out (`Chapt_0002_080`) passes**, one round.
- **Through the Swamplands passes on all three rows (140, 180, 190)**, one round each. The chocobo whistle is given by
  each step's ChapterReset clone (0 at Chapter 2's start, 1 after the jump; core `1ddf724`). The page shows the step
  once (140). Chapter 2 will offer 12 page entries once Abandoned Dock passes: every official step with a start point.
- **Abandoned Dock (`Chapt_0002_105`) crashed the game three times on its jump** (`EXCEPTION_ACCESS_VIOLATION` at
  `ff7rebirth_+257b31f`, dumps in `crashes/`): with the fast travel arrival point, with the story's lie-low point
  (`obl1000_Point_Story_WaitingArea`), and as a plain copy of On Our Way with On Our Way's start point. The common
  factor was its menu index, 388: the 389th StoryJump row. Every row up to 387 works. Core `25708bc`: our own steps
  take a developer row's slot (Abandoned Dock takes `Chapt_0002_140_Debug2`'s, index 42), the tables keep the sizes
  that work, and the pak planner refuses more than 388 rows. Start point back to the fast travel arrival point (the
  game's target-point registry resolves it in the Chapter 2 world: `probe-points-console.txt`). To check next turn.
- **Tool fixes (Stage0b):** vet3 waits up to a minute for the Chapter Select list and also asks the core whether the
  menu is open (the screen-text read missed the drawn list twice right after a Chapter Select back to Chapter 2); it
  expects the whistle on the whistle steps; the menu's row count comes from the catalogue.
- Saves restored; only test slot 10 differs.

### Chapter 3 050: owner decision (2026-11-26)

"The vanilla game probably is menu-locked there, I wouldn't worry about it." `Chapt_0003_050` (Barret's part) is
offered: it passed the jump, items, set-up, progress and objective checks; the locked main menu is taken as the game's
own (core step note, `Chapt_0003_050`), and the mod's message tells the player the menu opens again once they walk on.
No vanilla comparison will be made. Chapter 3 is complete: 8 of 8.

### Game turn 2026-11-26 (12:04-13:06 UTC, evidence `Evidence-20261126f`): pak hang test, Bottomswell, Abandoned Dock

- **Core pak load hang (investigator's plan, `D:\AgentWork\story-steps-core-notes\core-pak-hang-2026-11-26.md`):**
  five cold loads of library save `2b1964276e83` plus Boss Rematch's teleport, no hang: 3/3 on the old pak
  (`25708bc`), 2/2 on the pak with distinct `UniqueIndex` (`77c0340`). By the plan, an intermittent engine stall;
  Boss Rematch may run with the pak.
- **`Chapt_0004_080` held again: the Bottomswell cutscene freezes on its first shot** after our jump (walk ~15 m onto
  the jetty: the cutscene starts, then Cloud and Priscilla stay in the first shot, 70+ s). Same as Boss Rematch's three
  freezes on saves made from these jumps. Keeping the step's debug party preset changed nothing. Cause unknown.
- **Abandoned Dock still crashes** (`ff7rebirth_+257b31f`), now also in a developer row's slot (index 42) with distinct
  `UniqueIndex`, and with On Our Way's title, text and picture. So it is neither the 389th row nor the shared index
  nor the menu fields. Common to all five crashes: a second Chapter clone of one source row (`Chapt_0002_100`). Next:
  build the dock from another source row (e.g. `Chapt_0002_110` with its flags rolled back), or read the jump in the
  disassembly. The 388-row cap stays in the planner as a precaution until a 389th row is shown to work.
- Saves identical to the start (no test save this turn).
- **Abandoned Dock crash explained (13:15, the pak-hang review's disassembly):** after the location jump the core
  applies the step with `ChangeChapter("Chapt_0002_105", Debug=true)`; the pak had only `Chapt_0002_105_L`, so the game
  read a missing row. Not a row limit. Core `596b4bb` adds the step's own cleaned row and tests that every offered
  step's row exists. To check next turn.

### Game turn 2026-11-26 (14:38-15:59 UTC, evidence `Evidence-20261126g`): Abandoned Dock and Bottomswell work

- **Abandoned Dock (`Chapt_0002_105`) passes**, one round, objective "Abandoned Dock", on core `596b4bb` (its own
  Chapter row). Chapter 2 now offers every official step that has a start point.
- **Bottomswell (`Chapt_0004_080`) fixed and passes** (3 rounds: Yuffie 67 m away, out in the boat). Core `736f12b`
  row fix: the developers' boss-check row marked the fight done (Step050/055) and used a party set with Yuffie absent,
  so no Yuffie was in the boat and the cutscene waited for her. **The owner spotted the empty boat.** With the fix,
  Yuffie is spawned at the boat, the cutscene plays and the Terror of the Deep fight begins (`bs5-after3.png`). The
  step's page name is now "Trouble Brewing" (the fight's own step).
- **`Chapt_0004_050` passes** (3 rounds: one slow arrival, 143 s), arriving on Step080 as its new name says.
- **`Chapt_0004_060` held:** at the dolphin pier the main menu won't open for the test save.
- Not run: Chapter 4 040/090 (no objective on arrival), 070, 499-680.
- Saves restored (only test slot 10 differs). Boss Rematch told about the fix (new saves need a pak from `736f12b`).

### Game turn 2026-11-26 (21:16-22:35 UTC, evidence `Evidence-20261126i`): steps-page scrolling, Junon, date partner

- **Steps-page scrolling (owner: the list ran past the screen; core c21dbe7) works:** Chapter 13's steps page (20
  rows with the development setting showing unchecked steps) stays in the 14-row frame and scrolls as the highlight
  moves, down to the last step ("In Wicked Hands") and back up to the chapter's own row, by D-pad and by keyboard.
  Y/Tab back gives the 14 chapters with Chapter 13 highlighted; Y/Tab again re-expands. The core logged the list's
  own values once (`DesiredCount=0 ItemCount=14`). Screenshots `scroll-01` to `scroll-12`.
- **To retest: keyboard right after the first Tab.** The first time, 21 keyboard Down presses after Tab did nothing
  until a D-pad press. Later in the same session, Tab then keyboard Down worked at once. Not reproduced, so the cause
  is unknown.
- **Junon 510, 530, 540, 550 pass** (3 rounds each, Yuffie at her own story point 495-691 m away; the trial
  catalogue's elsewhere rows, now verified in core a3efdc7). 510 passes with core 784ca4f's row fix. 570, 610 and
  630-680 next turn.
- **Date partner:** from a save with Tifa as partner, the jump to 131 (Aerith) applied and left only `isAerith` set,
  so the allOFF fix works. 130 and 133 were refused as `wrong_row_jumped`: the game reports the row's own
  `rswChapterProgress` (12130 for all six versions), not its sort (12131-12135). Core a3efdc7 checks that value. The
  same mismatch affects 17 other steps (Chapter 8 040-044/100-104/110-114, Chapter 12 120-125, 128start/end, Chapter
  13's start rows). Re-checked 2026-11-27: all three pass.
- **For the harness session:** a save with no story step active (the 499 jump), `f2bdd20e408d` in the save library.
- Saves restored (only test slot 10 differs); rig down; Chapter Select Plus was installed only for the scroll check.

### Game turn 2026-11-26/27 (23:52-01:28 UTC, evidence `Evidence-20261126j`): date partner, Junon

- **Date partner works (core a3efdc7):** from a save with Tifa as partner, the jumps to 130, 133 and 131 each left
  only their own partner set (Tifa, then Barret, then Aerith), at progress 12130, in the field at the Gold Saucer
  entrance. These are partner checks only; the date rows go through the full vet3 path when Chapter 12 comes up.
- **Junon 570, 610, 630, 640, 650, 660 pass** (3 rounds each). Two fixes were needed first:
  - 610 is played as Yuffie (`act1350_SetParty_YuffieSolo`), who starts at her own point 39 m from the step's start.
    The catalogue took the set-up's first named point (Aerith's), so the core refused the landing
    (`placed_far_from_start`). Core 8de581a takes the solo member's point; for the `CloudSolo` steps 630-680 it now
    excuses no landing (before, Aerith's point would have).
  - 570's elsewhere row lacked Barret and Red XIII, who stand at their story points 95 m away; added and verified.
    The vet tool also missed costume pawns (`5_01_Yuffie_Moogle_C`) when matching elsewhere rows; fixed (Stage0b).
- 640, 650 and 660 show the same official Story step as 630 ("Hue and Cry"), so the steps page shows them as one cell.
- Done the next turn (2026-11-27 02:52-03:59): 670, 680 and the keyboard retest.
- Saves restored (only test slot 10 differs); rig down.

### Game turn 2026-11-27 (02:52-03:59 UTC, evidence `Evidence-20261127a`): Junon done, keyboard, Chapter 5

- **Junon 670 and 680 pass** (3 rounds each; Cloud alone, the others at their Port points 61-163 m away, under the
  200 m guard). Chapter 4 is done: every step but 499 is vetted.
- **499 left out** (`data/held.tsv`, "left out: ..."; `tools/build_steps.py` now skips such rows): the jump leaves no
  story step active (no objective), so the story may not continue from it, and no official Story step names it.
- **Keyboard right after the first Tab works:** a fresh Chapter Select, Down to Chapter 13, Tab, then keyboard Down x5
  moved the highlight five rows at once, and Down x10 more scrolled the list to its last step
  (`kb-01` to `kb-06`). The earlier miss didn't recur. Esc on the steps page still closes Chapter Select (the open
  "Back" item).
- **Chapter 5 (the cargo ship): all four steps held, fixes in core e9a226c, to rerun next turn.**
  - The chapter's start reports 5005 (its own flow, `act1360_Progress_5005`); the vet tool now accepts a chapter
    start up to its first step's progress.
  - 020 reported 5019: its own set-up replays the tournament ending (`act1360_Progress_5019`). The catalogue takes that
    value from the core's new `data/arrival_progress.tsv`.
  - 040 and 080 arrived with no objective; 060 showed "Passengers in Peril" on the HUD, but the harness read the
    chapter's Parent flag as off for all of them. Chapter 5 rows raise no Chapter 5 story flag of their own (their
    debug group covers chapters 1-4), so core row fixes add Parent and the steps done by then (020, 040, 060, 080).
    080 now has its Story row (Step100_010).
  - 060's Yuffie stands at her story point 213 m away (`obl1360_Point_Yuffie_Ch05_050`); proposed elsewhere row.
    080's Aerith and Red XIII (252/255 m) likewise, proposed.
  - Offline research: `csp-ch5-findings-20261127.md` in the coordinator's side-session notes folder.
- Saves restored (only test slot 10 differs); rig down; Chapter Select Plus was installed only for the keyboard check.

### Game turn 2026-11-27 (04:28-05:49 UTC, evidence `Evidence-20261127b`): Chapter 5 done, Chapter 6 begun

- **Chapter 5 passes: 020, 040, 060, 080** (3 rounds each), with core e9a226c's row fixes (the chapter's Parent story
  flag and the earlier steps' flags; Chapter 5 rows set none of their own) and the elsewhere rows (060 Yuffie 213 m,
  080 Aerith/Red XIII 252-255 m, now verified).
- **020 needed a second core change (47ad445):** the location jump lands at 5019 (the location row replays the
  tournament ending) and applying the step then sets the row's own 5020. The catalogue keeps `progress` (5020) and adds
  `lj_progress` (5019, from `data/lj_progress.tsv`), which the core checks straight after the location jump.
- **Chapter 6:** 0200 passes. 0300 and 0651 arrive with no objective (likely the Chapter 5 pattern: missing story
  flags; offline research in `csp-ch6-findings-20261127.md`). 0411 is played as Aerith; Barret and Cloud stand 204 m
  away (core elsewhere row proposed). 0900 and 0999 not run (paused for time).
- Saves restored (only test slot 10 differs); rig down.

### Game turn 2026-11-27 (06:39-08:06 UTC, evidence `Evidence-20261127c`): Chapter 6 fixes, Chapter 7 begun

- **Chapter 6 0900 passes** (3 rounds, "On the Road Again") with core bbb4470's row fix: the developer row ended the
  chapter (`act2100_Ch06_Parent_End`). The vet tool now ignores vehicles (Costa del Sol's rental bikes).
- **0999 left out** (`data/held.tsv`): the jump plays Yuffie joining (progress 7000), then the row sets 6998 with every
  Chapter 6 step complete: no story step active. Chapter 7's start, which vanilla Chapter Select offers, follows it.
- **0300, 0411 and 0651 still arrive with no objective, even with core row fixes.** Cause (offline research,
  `csp-ch6-findings-20261127.md`): their levels run their own ChangeChapter to the step on arrival (an assign state's
  Type 201 action, `act2100_ChapterStart_COSTA_Ch06_NNN`), after the core's apply and without its Debug arrays, which
  resets the step's story flags; 0900's state has none. A second apply (core 883c7bf) didn't help, so it is off
  (2467463). Core 5ed3eb3 writes the step's flags directly after the level settles (`SetStoryFlagBP`,
  `data/post_flags.json`), read back and rechecked: first game test next turn. Other rows with such an action:
  Chapter 6 0500/0600/0800 (developer rows), Chapter 7 001/002, Chapter 11 510/810.
- **Chapter 7: 010, 030 and 050 pass.** 070 held: Barret, Tifa and Yuffie 304-305 m away (elsewhere row proposed).
- Saves restored (only test slot 10 differs); rig down.

### Game turn 2026-11-27 (08:38-09:59 UTC, evidence `Evidence-20261127d`): Chapter 6 done, Chapter 7 continued

- **Chapter 6 complete:** 0300, 0411 and 0651 pass (3 rounds each) with core 5ed3eb3's `post_flags`: their levels run
  their own ChangeChapter to the step after the core's and reset its story flags, so the core writes the step's flags
  with `SetStoryFlagBP` once the level has settled and reads them back (22/22, 27/27, 40/40; never cleared again).
  First use of that setter on the game's own story flags. 0651 also has a second Yuffie pawn 2481 m away beside the
  party's moogle-costume Yuffie; the vet tool notes such a far duplicate with `VET_DUP_OK=1`, and the test saves and
  Chapter Select backs ran without a crash.
- **Chapter 7: 070, 090 and 130 pass** (070 with its elsewhere row, verified). 110 arrives with no objective (no
  Story row; to look at).
- **Owner decisions (2026-11-27, via the coordinator):** "Keep the player's date partner": Chapter 12's six
  partner rows become one entry per step, and a jump must not change the player's partner flags (where none is set,
  the game's own affinity rule). Offline research running; retest next turn. "It does apply to every step": a locked
  main menu is no blocker at any step if the player can move; the vet tool now sends any locked-menu arrival to the
  movement check (Stage0b vet3).
- Saves restored (only test slot 10 differs); rig down.

### Owner decision implemented offline (2026-11-27 ~10:30 UTC): keep the player's date partner

- Owner: "Keep the player's date partner." Core 61b32e3: the date rows 120-125 ("Before the date") and 130-135
  ("Before joining the colosseum") no longer set or lock a partner (row fixes drop their partner groups and keep the
  rest), so a jump leaves the save's partner flags as they were; the rows' assign states set the party and lock for
  that partner. This replaces the earlier "clear all, then set the row's own" fix for those twelve rows.
- One entry per step: 121 and 131 are offered (labels without a partner name); the other ten versions are left out
  (`data/held.tsv`). 251 steps.
- No partner set yet (a save from before the hotel front desk, where the game decides it with
  `act2350_datePartner_fix_ch12`): the core refuses these steps (`requires_flag_unset`, `data/requires_flag.tsv`)
  until it can apply the game's affinity rule (candidate: `GetPlayerTypeListSortFavPointBP(..., Chapter12)`, to probe
  in the game against the front desk's own choice).
- Boss Rematch's colosseum rows 138debug1-3 (agreed by Boss Rematch): core a4130aa runs the game's own
  `acg2350_partySet_datePartner_ch12_beforeColosseum` (the save's partner's party) instead of Barret's.
- Chapter 8 too (owner, 2026-11-27: "Yes"). Core 862c955: rows 040-044, 100-104, 110-114 drop their partner flag
  set and use the game's flag-gated all-partner actions for the party, date music and affinity display; a save with
  no Chapter 8 partner is refused. Offered: 041, 101, 111; the other twelve left out. 239 steps.
- Open: 128start/128end ("do not select" in the labels)
  may arrive with no LOVELESS heroine: to check when vetting.
- Research: `csp-ch12-datepartner-20261127.md` in the coordinator's side-session notes folder.

### Open release issue (owner noticed 2026-11-27): Chapter Select shows the core's location rows

- The vanilla Chapter Select list draws one cell per StoryJump row, so with the core's pak installed it draws the 374
  location rows ("Chapter 10 Homeward Bound", ...) past the bottom of the screen (screenshots `popup-03`/`popup-05`
  in `Evidence-20261127e`, during the vet tool's walk). Not a flash (owner, 2026-11-27): "all of the steps from
  chapter 10 stay on the screen, and the actual chapter select menu is behind it the whole time ... as long as you're
  on that screen." Seen in the vet tool's runs, where Chapter Select Plus isn't installed: the tool's hide
  (`hide_location_rows` -> `cs_menu_show_rows`, SetItemCount only, no RefreshItems) leaves the drawn cells on screen
  for as long as the menu is open (popup-03 and popup-05, 16 s apart, show the same overflow). With the core's pak
  but without Chapter Select Plus (Boss Rematch alone) nothing hides them at all. With Chapter Select Plus installed
  the keyboard retest's screenshot 1 s+ after opening showed a clean 14-chapter list (`kb-01-chapters`,
  `Evidence-20261127a`); whether that holds every time is part of the research.
- To solve before any release that ships the pak: hide them before the list first draws (a safe pre-draw hook), or
  have the core itself hide them for every mod that ships it.

### Game turn 2026-11-27 (10:39-12:01 UTC, evidence `Evidence-20261127e`): date partner retest, early hide

- **Date partner kept:** from the test save (Tifa as partner in both chapters), jumps to Chapter 12 121/131 and
  Chapter 8 041/101/111 left the partner flags exactly as they were (`chk_partner.py`). Chapter 8's location jumps land
  at 8545 (the Gold Saucer arrival), now `lj_progress` (core 60eb17c).
- **Chapter 12 131 passes** (3 rounds, "The Fight for Naming Rights"). 121 and Chapter 8 041 arrive with no objective
  (to look at); Chapter 8 101 has Aerith, Red XIII and Yuffie 222-383 m away and 041 Aerith/Red XIII 297-424 m
  (elsewhere rows proposed); 111 reached its objective ("Tragedy") but was held by a case bug in the vet tool (fixed),
  to rerun. Chapter starts: 8 reports 8545 and 12 reports 11910 (the vet tool accepts both).
- **Early hide of the location rows (core 173ab65): not working yet.** With the pak alone, the list still drew the
  location rows and the core logged nothing; core 60eb17c tries every menu and logs what it sees on each press.
- Owner: a party placement check (each member where the step's set-up puts them, partner-dependent spots included) for
  steps vetted from now on; do not recheck passed steps. Not built yet.
- Saves restored (only test slot 10 differs); rig down.
- 2026-11-27 12:34-13:13 (Evidence-20261127f): the core's early hide doesn't work yet. The press hook runs before the
  menu exists; hiding in the window where the list holds 388 rows and no cell (found by a probe) didn't hold (the
  count is set again afterwards); two variants hung or crashed the game and are reverted (core back at 60eb17c).
  Options and evidence: `core-chapterselect-rows-20261127.md` (side-session notes). The fallback (StoryJump rows in a
  CSP-only pak) needs the owner's decision.
- 2026-11-27 13:13-13:57: **Chapter 8 101 and 111 pass** (3 rounds each, "Paint the Town Red", "Tragedy"; the save's
  partner Tifa kept). 041 still arrives with no objective (with Chapter 12 121, to look at offline). Saves restored
  (only test slot 10 differs); rig down.

### Owner decisions (2026-11-27 ~15:00 UTC, via the coordinator), implemented

1. Steps page: "repeats should merge into one entry, and unnamed steps should be left out." `tools/build_steps.py`
   now offers each official Story step (title id, else Story row) once, at the first row that reaches it, and leaves
   out rows with no official step; `data/merged.tsv` lists the rest. **152 steps offered** (51 vetted; 73 merged, 14
   unnamed). Twelve vetted rows are now merged into an earlier entry (e.g. Junon 640-660 into 630).
2. Vet rule: Zack's steps with no readable objective, and steps arriving in a minigame or forced fight (the deep
   review's `arrival_busy`), pass "if the scene starts correctly and play continues, just like the menu rule" (vet3:
   two readings 5 s apart, not paused, control or a fight running; fresh load back).
3. "1 round instead of 3, where the model explains the distances": vet3 runs one round when every member over 30 m
   is explained by a verified elsewhere row or by the set-up model (`party_placement.tsv`, within max(25 m, 15 %)).
   Three rounds only for a fix of a kind never yet seen working in the game (today: the Zack/Cloud record switch,
   14_050) or when a first round shows anything odd (an unexplained distance, a slow arrival, a locked menu).
   (Corrected 2026-11-28: the earlier "three for new or unverified fixes" was the coordinator's addition, not the
   owner's rule.)
4. Chapter Select rows: research continues in a separate session; neither mod ships while the location rows can
   stay drawn over the menu.
5. "The ones that are predicted to fail, I would say just drop all those" (owner, 2026-11-27): the review's
   checker on core 230ec8a predicts 3 of the offered steps to fail: 10_410 and 14_005 (their level moves on to
   10_420 / 14_010, which now carry those entries) and 12_121 (its arrival scene advances a story object that the
   apply puts back). All three left out (`data/held.tsv`); none is one of Boss Rematch's checkpoint rows. **150 steps
   offered** (51 vetted).

### Game turn 2026-11-27 (14:12-15:52 UTC, evidence `Evidence-20261127g`): Chapter 8 041, Chapter 7

- **Pass:** Chapter 8 041 (3 rounds; with the deep review's flags and the date-partner fix; the save's partner Tifa);
  Chapter 7 110 (review add_flags), 210, 230, 270, 290, 310, 330.
- **Held:** Chapter 7 250 (`placed_far_from_start` 56 m: the landing isn't at the step's start or set-up point);
  12_121 (no objective; left out anyway, predicted fail).
- Not run: Chapter 7 350-570 (paused for the queue).
- Saves restored (only test slot 10 differs); rig down.

## Native helper (owner, 2026-11-27: Confirm opens a chapter's steps, Back returns), built offline, not yet in the game

Owner's decision: keep Y / Tab exactly as they are, and add, with a native helper: Confirm (pad A / Enter / a click)
on a chapter opens its steps page cleanly (no prompt, no prompt sounds); Back (pad B / Esc / right-click) on the steps
page returns to the 14 chapters cleanly (no close and reopen, no cancel sound), the highlight on that chapter. Back
on the chapters leaves Chapter Select as in vanilla; Confirm on the steps page (its first row included) works as today.
Without the helper, or if it refuses, everything works as today. Research: `csp-steps-page-confirm-back-20261127.md`
(coordinator's side-session notes). Branch `native-confirm-back`.

### Design

- **What it is:** a UE4SS 3.0.1 C++ mod in `native/` (one source file plus `logic.hpp`), shipped as
  `ChapterSelectPlus\dlls\main.dll` in CSP's own folder: UE4SS 3.0.1 makes a Lua mod and a C++ mod from one folder
  and starts both from the same `enabled.txt` (Simulator Stages ships its helper the same way). Details, addresses and
  why each is safe: [native/README.md](native/README.md).
- **Confirm on a chapter.** The press's native code (`0x14354b66c`) is reached only through
  `OnChapterListPressedItem` and does exactly one thing: unless the menu's state byte (`+0x3c8`) reads 2 (closing), it
  opens the keep-progress prompt. A Lua hook can't skip it. The helper's ProcessEvent pre-callback sets that byte from 1
  to 2 for the one press call, and its post-callback sets it back to 1; the press then does nothing (no window, no
  `UI055`/`UI056` sounds). Lua's own hooks on the press still run. Only cells 0-13, only chapters that have a page
  (Chapter 1 has none: vanilla Confirm), only while CSP says the steps page is not showing.
- **Back on the steps page.** The menu's C++ key handler (`0x143548b0c`, vtable `0x1465aecc8` slot 118) closes Chapter
  Select on `Virtual_Back` (pad B; Esc is turned into it by the game). The helper puts its own function in that one
  vtable slot: while CSP says the steps page shows, Back (and its key repeats) answers `FReply::Handled` and nothing
  else runs (no `UI003_Cancel`, no `Menu_In` reversed); every other key event, and Back on the chapters, goes to the
  game's handler unchanged.
- **Talking to Lua:** `csp/native.lua` calls `KismetMathLibrary:Abs_Int(A)` on the game thread with a tagged `A`; the
  helper's post-callback overwrites the return value with its answer. No helper: Abs_Int returns `A`, which Lua reads
  as "no helper". Commands: hello (protocol version; answer: what the helper's checks proved), mask (the chapters with
  a page), set (CSP wants Confirm; the page shows), poll (what was swallowed: Confirm on cell n, or Back). No files, no
  shared memory, nothing on the UE4SS side's Lua internals. Set and poll renew a 1.5 s lease: if Lua stops talking,
  the helper swallows nothing. After a swallow, further presses are dropped (never vanilla) until Lua answers.
- **What Lua does with it** is exactly what Y / Tab do: the page opens with the highlight on its first row; Back
  returns to the 14 chapters with the highlight on the chapter. If a swallowed chapter can't show its page after all,
  CSP presses the chapter with the helper told to let it through, so the vanilla prompt follows.
- **Safety (Simulator Stages' Proton lessons):** code checks once on UE4SS's thread in `on_unreal_init` under `__try`;
  the two callbacks registered once, there, after reserving UE4SS's callback lists; nothing on the game thread until 10
  s after start-up (the callbacks compare one pointer with null and return); the game's objects looked up and the vtable
  slot set from UE4SS's thread; game-thread log lines queued and written by `on_update`; a trace file
  (`csp-native-trace.txt`); no `thread_local`.

### Supported builds

- **Epic Games Store 1.005 and Steam 1.005** (follow-up, 2026-11-27): every byte the helper relies on is checked
  exactly, per build: the PE time stamp and image size, the press thunk, the press, the key handler, `GetKey`,
  `FReply::Handled` and the vtable slot. `native/tools/scan_csp_exe.py` finds them in each exe file, read-only (no RTTI:
  the key handler by its code with displacements open, the vtable by the one pointer to it); a re-run of `main.cpp`'s
  table against both exe files passes each build on its own exe and refuses it on the other. The Epic table is
  unchanged and also matches a full process dump of the Epic rig's game
  (`D:\FF7RebirthModding\TestEvidence\StoryRematch\2026-11-26-turn6`) and the research's disassembly. Steam's vtable
  start is supported by 74 of its first 125 slots holding the same functions as Epic's at the same index; the helper
  also checks at arming that the class default object's vtable pointer is that vtable.
- **Steam January 2025 build:** recognised by Simulator Stages' loader check and refused with a trace line (its code
  hasn't been read). The Steam exe on disk (1.005, SHA-256 75280718...) is not that build.
- **Anything else:** refused ("unknown game build").

### Build

`tools\Build-Native.ps1 -BuildDirectory <folder> -ConfigPath native\build-config.local.json` (keys as in
`native\build-config.example.json`; Simulator Stages' and Junon Colosseum's configs work). `-TestsOnly` builds and runs
the logic tests alone.

### Proven offline (2026-11-27)

- **Built:** `D:\FF7RebirthModding\Mods\ChapterSelectPlus\native-build-011\Release\main.dll` (Epic and Steam 1.005),
  SHA-256 `E9D30562A02886CC7B52263E249DEE80FF9774658B504C226FCFD41F0605BC31` (010, Epic only: C4BC2332...), against UE4SS 3.0.1 (MSVC 19.44). It exports
  `start_mod` / `uninstall_mod` and imports from `UE4SS.dll` only what Simulator Stages' helper already uses, plus
  `UFunction::GetFuncPtr` (read for the trace only).
- **The bytes:** read from the dump (above), the same as the research's addresses; slot 118 of the vtable holds the key
  handler in the running game; `Virtual_Back` held FName 0x472d4.
- **The decisions:** `native\tests\logic_test.cpp` (the channel's numbers, lease, settling, Confirm per chapter and
  state, Back and its repeats, stale events) all pass. Lua: `tests/run_tests.py` covers `csp/native.lua` (no helper,
  an old or refusing helper, set on change or forced, poll, losing the helper) and `steps_page.has_page`; all new tests
  pass. (The one failing test is the existing step count, 263 expected, 150 offered since the owner's 2026-11-27
  merge; not this branch's.)
- **Not proven, needs the game:** that the checks pass on the live exe (Epic and Steam); Steam's slot 118 as its
  vtable index (offline evidence above; the arming check confirms it); that the one-call state byte skips the prompt
  with no side effect and focus stays on the list; that the list itself plays no sound on a swallowed press; that Esc
  and right-click reach the key handler as `Virtual_Back` (right-click: unknown); that UE4SS's Lua sees the overwritten
  `Abs_Int` return value; timings; Proton.

### In-game proof plan (Epic rig, then a Steam install for steps 1, 2 and 7, a save with Chapter Select, OBS recording with game audio)

Install `dlls\main.dll` in `Mods\ChapterSelectPlus\`, `debug=1` in settings.txt. Before the first input, check
`csp-native-trace.txt` ("code checks passed for epic-1.005" or "steam-1.005", "arming", "ready on ...: Confirm on, Back on") and
`csp-log.txt` ("native helper ready").

1. **Pad.** On Chapter Select, Chapter 2: A. Screenshot right after: only Chapter 2's steps, highlight on row 1, no
   prompt; no window sounds. Scroll to the end: screenshot (only Chapter 2's steps). B: back on the 14 chapters,
   highlight on Chapter 2, no fade, no cancel sound; screenshot, and scrolled to the end (only the 14 chapters). B again:
   Chapter Select closes as vanilla. Repeat on Chapter 13 (55 steps, scrolling).
2. **Keyboard.** The same with Enter (and F) to open, Esc to return, Esc on the chapters to leave.
3. **Mouse.** Click a chapter: its page opens. Right-click on the page: note what it does (returns, nothing, or closes
   Chapter Select; if it closes, the page resets as today).
4. **Confirm on the page still vanilla:** "From the start of the chapter" (row 1): the vanilla prompts; cancel them and
   stay on the page; accept: Chapter 2 starts (one load). A step row: the prompts, then the core's location jump.
5. **Y / Tab unchanged:** open and close the page with Y and Tab on the same chapters.
6. **Edges:** Chapter 1 (no page): Confirm gives the vanilla prompt. A then B quickly, B held, A twice quickly: no
   vanilla prompt, no lost menu, no crash. Ten open/back cycles per device.
7. **Helper absent:** remove `dlls\` (or `native=0`): Y / Tab work, Confirm on a chapter gives the vanilla prompt, B
   closes Chapter Select; the log says "no helper: Y / Tab only".
8. Keep the trace, the CSP log, UE4SS.log and the screenshots in an `Evidence-` folder.
- 2026-11-27 ~17:40: **fixed** in core ffc8e02 (merge of the research session's cs-rows-desiredcount): the list
  template is sized to 14 rows before the menu exists, and the core's settled hide holds DesiredCount and redraws.
  Proven in the game (Evidence-csrows-20261127, cs-rows-fix-20261127.md in the side notes): pak alone 0 overflow
  frames in 1,080, with Chapter Select Plus 0 in 4,800; the steps page and a steps-page jump work. The template path
  lookup missed on the research session's first run, before its name fallback (f0783d1); with the fallback both later
  cold starts sized the list on the first press. Open: mouse wheel untested.

### Game turn 2026-11-27 (17:20-18:42 UTC, evidence `Evidence-20261127h`): Boss Rematch's checkpoint rows

- **Pass (for Boss Rematch's checkpoints):** Chapter 13 180, 265, 282, 285, 440.
- **Not yet:** 10_270 (objective "To Thine Own Self Be True" right, but the core's apply reported `not_ready`; 10_280
  not run); Chapter 9 420/620 (the vet tool's walk couldn't open the main menu at Chapter 9's start); 14_050 (the core
  refused it as `setup_changed`: Chapter 14's start is Zack's Midgar, where every party record reads level 1 and gil 0,
  so the jump to Cloud's step looks like a set-up change; a false alarm the core needs a rule for).
- Chapter starts: 10 reports 10010, 13 reports 12980 (the Bronco); the vet tool accepts both.
- Saves restored (only test slot 10 differs); rig down.

### Native helper proven on the Epic copy (2026-11-27 20:29-21:03 UTC, evidence `Evidence-20261127i`)

- Helper E9D30562 (native-build-011) in `Mods\ChapterSelectPlus\dlls\main.dll`, CSP from this branch (merged with
  main f7ba506), core 73c882d. Trace: code checks passed for epic-1.005, callbacks registered, armed at 10 s, "ready on
  epic-1.005: Confirm on, Back on" (`csp-native-trace-epic.txt`).
- Keyboard: Enter on Chapter 2 opened its steps (no prompt; only Chapter 2's steps, also scrolled to the end); Esc on
  the steps returned to the 14 chapters with Chapter 2 highlighted; Esc on the chapters left Chapter Select as vanilla
  (`nav-kb-*`).
- Pad: A on Chapter 11 opened its 10 steps; B returned with Chapter 11 highlighted; B on the chapters left (`nav-pad-*`).
- Mouse: right-click on the steps page returned to the chapters (Chapter 13 highlighted); left-click confirmed the
  highlighted chapter (Chapter 13) into its steps with no prompt (`mouse-*`). Moving the cursor over another row didn't
  move the highlight before the click (to look at: hover).
- Mouse wheel (harness #839): 3 notches down moved the highlight 3 rows on Chapter 13's steps page, 3 up back.
- "From the start of the chapter" still gives the vanilla quest-reset prompt; Esc in the prompt cancels it and stays on
  the steps page (`first-*`). Y and Tab still toggle as before (`tab-*`).
- Helper absent (`dlls\` removed): CSP logs "no helper: Y / Tab only"; Enter on a chapter gives the vanilla prompt; Tab
  opens the steps (`nohelper-*`).
- Not yet: the Steam copy (needs the harness pointed at it and the D3D12IntelFilter proxy); Proton.

### Native helper proven on the Steam copy (2026-11-27 21:52-22:12 UTC, evidence `Evidence-20261127j`)

- Steam 1.005 (D:\SteamLibrary; installed player-style with `Stage0b\steam_rig.py`, restored by snapshot afterwards),
  harness on the Steam store. Trace: "ready on steam-1.005: Confirm on, Back on" (the Steam vtable start check passed;
  `csp-native-trace-steam.txt`).
- Keyboard: Enter on Chapter 2 opened its steps (no prompt); Esc returned with Chapter 2 highlighted; Esc on the
  chapters left (`nav-kb-*`). Pad: A on Chapter 13 opened its steps; B returned with Chapter 13 highlighted; B on the
  chapters left (`nav-pad-*`). The mouse path is the same code as on Epic.
- Not yet: Proton (no Proton machine here); the hover-before-click behaviour seen on Epic.

### Game turn 2026-11-27/28 (22:12-23:48 UTC, evidence `Evidence-20261127k`): Chapters 13 and 10

- **Pass:** Chapter 13 w01, 010, 110, 120, 200, 210, 232, 252; Chapter 10 010, 030.
- **Held:** 13_230 (`not_ready` after the apply, the same as 10_270: a pattern to look at), 13_250
  (`arrival_not_seen`), and the run stopped at 13_270's first Chapter Select back (the chapter start wasn't settled).
- Not run (paused for the queue): Chapter 10 from 040, Chapters 11, 9, 14_050, 1.
- Also: CSP has the Proton start-up gate (a28908b, from the proton-egt-fix session's patch), not yet run in the game.
- Saves restored (only test slot 10 differs); rig down.

### Game turn 2026-11-28 (00:18-01:46 UTC, evidence `Evidence-20261128a`): the scene rule in the game

- **Pass with core da35999's scene rule:** 13_230 (a story scene after the apply), 13_250 (arrives in the Blight
  Frog fight), 10_270 (Boss Rematch's checkpoint), 3 rounds each.
- The Chapter 13 run stopped at 13_250's first Chapter Select back (the walk failed after the fight's round); the
  rest of Chapter 13, Chapters 10, 11, 9, 14_050 and 1 are next turn.
- The owner's Streamlined Progression toggle (00:16 UTC, before this turn) went to `GameUserSettings.ini`; no save
  file changed, and the turn's snapshot was taken after it.
- Saves restored (only test slot 10 differs); rig down.

### Game turn 2026-11-28 (02:53-04:25 UTC, evidence `Evidence-20261128b`): Chapter 13, vet3 recovery

- **Pass:** Chapter 13 290, 300, 305; Chapter 10 040.
- **Held** (the run recovered and went on each time; vet3's new recovery works in the game):
  - 13_270: a scene after the apply that hadn't ended within 180 s (and a slow arrival, 155 s).
  - 13_301: `placed_far_from_start` 5500 m (the location jump lands elsewhere; no start point was read, per the
    review).
  - 13_400: no objective.
  - 13_500: `progress_changed` 13550 after the apply.
  - 13_600: items changed (3039, the Fake Black Materia: the review predicted it; vet3 must expect it).
  - 13_705: main menu unreachable and the game paused (no movement).
- Saves restored (only test slot 10 differs); rig down.

### Game turn 2026-11-28 (05:20-06:48 UTC, evidence `Evidence-20261128c`): the predicted-pass batch, first turn

- **Pass: 9** (Chapter 10 050, 060, 200, 290, 300, 420, 450, 460, 470; mostly one round).
- **Held:** 10_220 and 10_230 (`party_left_behind Cloud=568-587 m`: the player isn't Cloud there, and their proposed
  elsewhere rows lack Cloud, as the review's Fable pass warned); Chapter 9 020, 110, 220, 225, 310 (items changed:
  key items 3036 and 3112 given on arrival, to check offline whether the step's own story gives them).
- Saves restored (only test slot 10 differs); rig down.

(Correction: the Chapter 9 key items were taken on arrival, 1 -> 0, not given. The test save is later in the story, and
the step's own state doesn't have them yet. vet3 now notes `key_*` item changes instead of holding the step.)

### Game turn 2026-11-28 (07:04-09:21 UTC, evidence `Evidence-20261128d`): the batch, second turn

Core 7dac46c (Cloud added to the 10_220/230 elsewhere rows); paused before Chapter 12 for Boss Rematch.

- **Pass: 10** (Chapter 9 020, 110, 220, 225, 310, 800, 820; Chapter 11 010, 020, 560). 11_560 passed by the scene
  rule (arrives in a fight, and play continues). Now **93 of 150** vetted.
- **Held:**
  - 10_220, 10_230: Cloud is now explained, but a pawn `Debumoogle` (party table slot 8) stands 566-587 m away at
    Cosmo Canyon. Check offline what it is; perhaps skip it like the vehicle pawns.
  - 9_420 (a Boss Rematch checkpoint): Yuffie, Aerith and Tifa ~1,365 m away.
  - 11_060: Barret, Aerith, Cait Sith and Red XIII ~711 m away. 11_520: Red XIII, Yuffie and Tifa ~211 m away.
  - 9_640: `placed_far_from_start` 54 m (like 7_250's 56 m).
  - 9_810: arrives in a scene, and play didn't continue within the wait.
- Not reached: 11_800, 11_805, then Chapters 12, 8, 7, 1 and the review steps.
- Offline since: core ed77c59 gives 13_301 its set-up point (Start_Chapt_0013_302; its own start is a placeholder).
- Saves restored (only test slot 10 differs); rig down.

### Game turn 2026-11-28 (11:07-12:37 UTC, evidence `Evidence-20261128e`): Boss Rematch checkpoints and the batch

Core ed77c59 (trial catalogue). Library check-ins for Boss Rematch at its fight steps (vet3 `CHECKIN`).

- **New passes: 7** (9_420; 10_220, 230, 440; 11_550, 800, 805). Now **100 of 150** vetted.
  - 9_420: the owner confirmed the girls are over a kilometre away; its proposed elsewhere row matched. Last turn's hold
    (and 11_060/520's) came from a plain catalogue rebuilt mid-turn; see the next-turn notes.
  - 10_220/230: Cloud's elsewhere entry (core 7dac46c) and Cait Sith's moogle counted as Cait Sith (vet3).
- **Re-run for library saves (already vetted), passed:** 10_270, 13_265, 282, 285, 440.
- **Held:**
  - 13_180 (vetted 2026-11-27): `placed_far_from_start` 865 m. A regression to look into before the
    Red Dragon checkpoint.
  - 13_301: still 5,500 m. Its start point equals the core's "not loaded" answer (-4000,-2000,0 m).
  - 9_510: arrives in a scene, and play doesn't continue. 9_610: `placed_far_from_start` 525 m.
- Library: 9_420 47059403f500, 10_270 4eb025c9b1b5, 11_550 0c5f02847aed, 11_800 cda4f87d1eae, 13_265 cfbda2c0e672,
  13_282 98add0eefdf2, 13_285 c4d45464cebc, 13_440 b1ce35794039.
- Offline: core branch leader-from-party. The set-up model takes each step's own party leader (c9d4b18), and owner-confirmed
  set-up points go in data/setup_points.tsv: 9_640, where Tifa starts apart (37d89f9).
- Saves restored (only test slot 10 differs); rig down.

### Game turn 2026-11-28 (14:13-15:41 UTC, evidence `Evidence-20261128f`): the batch, fourth turn

Core 75e6d79 (leader fix, trial catalogue).

- **Passes: 10** (11_540, a merged row, with a library save for Boss Rematch, 2e10d28c8cc3; 12_005, 010; 7_370, 390,
  510, 550, 570; 8_600, 610).
- **Held:**
  - 8_520 (Barret 646 m) and 8_560 (Barret 673 m): `party_left_behind`. 8_540: everyone 408-570 m away.
  - 9_640: 53 m again. The game answers an unknown point name with a location; fixed in core bb059a3 (observed points
    are checked by distance only).
- **Not run:** 1_730 (Chapter 1's start reads progress 1, not known to vet3); 13_180 (the Chapter Select walk failed
  after that stop).
- Saves restored (only test slot 10 differs); rig down.

### Game turn 2026-11-28 (16:47-18:12 UTC, evidence `Evidence-20261128g`): the batch, fifth turn

Core bb059a3 (observed set-up points checked by distance only).

- **Pass:** 9_640 (the owner's "Tifa starts apart", with the observed set-up point; key items 3014/3015/3021/3035/3045
  given on arrival, noted). Re-run: 13_180 passed after a clean start, library ab95f1c98354 (Red Dragon). Now **110 of
  150** vetted.
- **Held:**
  - 10_280 arrives in a fight (Gi Nattak); rounds 1-2 passed by the scene rule, then not_settled.
  - 9_620: `placed_far_from_start` 291 m. 11_060: the objective isn't the step's.
  - 11_500 and 11_520: the harness's test save failed (`save_prompt_unverified`). 1_730 and 14_040: a helper exit.
- **Not run:** 5_080 (not ready after Chapter Select into Chapter 5), and from about 17:58 most chapter starts. The
  Chapter Select walk kept missing its row (cursor at "Change equipment..." after the down presses); to look into
  before the next turn.
- Offline: core b4061f3 (Barret apart at 8_520/560) and f25d492 (8_540: Cloud alone, owner), all proposed.
- Saves restored (only test slot 10 differs); rig down.

### Game turn 2026-11-29 (16:16-17:43 UTC, evidence `Evidence-20261129a`): the batch, sixth turn

Core f25d492. Owner, 2026-11-29: Chapter 1's first step (1_010) is a prologue step where the menu can't open and
going there stalls progress, so it's left out (CSP 10f97a4), and Chapter 1 runs now skip the chapter-start Chapter Select.

- **Passes: 5** (8_520, 8_560: Barret apart by the story; 11_500, 11_520; 12_150). Now **115 of 149** vetted.
- **5_080:** rounds 1-2 left Aerith at 252 m, Red XIII at 255 m and Yuffie (BlackMantle) at 74 m, as the story has
  them. Round 3's Chapter Select into Chapter 5 loaded Zack's segment (progress 1, 4000-MIDGR), which also stalled
  the next chapter's run.
  - Cause: the walk pressed Down blindly from an assumed first row. After a location jump the menu keeps the pressed
    pak row (81) highlighted, so Down from there reaches hidden rows.
  - Fixes: the core's hide_location_rows moves a highlight on a hidden row back to the current chapter's row (core
    7d9af7c; players hit the same). The walk (lj.py) moves from the real highlight and checks it's on the chapter's
    row before Enter.
- **8_540:** held again, with members swapped between spots (Tifa 570, Barret 417 against Aerith 408, Tifa 409,
  Barret 570 last time). With no set-up points they stand where they were, so the placement isn't deterministic.
  Core 2878ec4 adds `Name=away` (away from the player at any distance) and names them so (owner: Cloud alone).
- **Held:** 12_100 (`placed_far_from_start` 31 m, 1 m past the limit); 12_140 (Vincent 464 m, Cid 394 m).
  1_730 stalled at the prologue (now fresh mode). 13_286 didn't start (the game was closed to end the stall).
- Saves restored (only test slot 10 differs); rig down.

### Long session 2026-11-29/30 (from 20:47 UTC, evidence `Evidence-20261129b`): every remaining step

Owner, 2026-11-29: hold the game until CSP is finished; check every 30 minutes that nothing has stalled.

- **Fixed in the game:**
  - **Chapter Select picked the wrong chapter** (5_080's round 3). The test harness's party read installs its own driver
    script, so the walk's hide/select commands ran the wrong script, and the location rows were never hidden. Fixed:
    the walk installs its probe before every command, and the menu selects the chapter's row itself (core 8f308af,
    which also reads the highlight from the menu's own event).
  - **Set-up points:** action names checked by distance (9_610/620); owner-confirmed landings (`observed_<row>`), also
    with members elsewhere (core 21aca70); `Name=away` (2878ec4).
  - **vet3:** the present-day party in the Chapter 1 flashback is ignored; the movement check clears a pause first
    (13_705); a held step whose menu can't open restarts the game instead of walking Chapter Select (8_540 stalled).
- **Owner decisions:** 8_540 left out (paused, no menu). Owner-confirmed: Barret away at 8_120; the party away at
  12_100; Sephiroth away at 1_100/110; Zack and Sephiroth away at 14_050; landings at 7_250 and 12_100.
- **Passes: 25** (9_610, 620; 12_140, 100; 1_020, 030, 040, 050, 090, 100, 110, 710, 730; 10_280; 11_060; 8_020,
  120, 500; 14_010, 040, 050; 13_270, 600, 705; 7_430; 5_080). 14_050 proves the Zack/Cloud record switch. Now
  **139 of 148** vetted.
- **5_080 save and reload (Boss Rematch):** the step's test save (library d170a21162e7) reloads with Yuffie at her
  cutscene point and Aerith/Red XIII away, as the jump left them.
- **After the re-run:** 8_580 now passes the party check (Barret apart, core 749e920) but arrives in a scene that doesn't
  hand back control, like 9_510 and 9_810 (9_510's first frames: the Gongaga area not yet streamed in, `not_settled`).
- **CSP feature test, mod installed (2026-11-30 05:05-05:20 UTC; `Evidence-20261129b\csp-mod-logs`):**
  - CSP 0.3.0 with 139 steps offered; native helper build 011 "ready on epic-1.005: Confirm on, Back on"; the Proton
    start-up gate (`game_thread_gate.lua`) opened at ClientRestart on Windows, with no regression.
  - Chapter Select: 14 rows. Enter on Chapter 1 and Chapter 8 opened their steps pages; Esc returned with the same
    chapter highlighted. Chapter 1's page has no 010; Chapter 8's has no 540.
  - A step from the steps page by keyboard: Chapter 2's "Bucolic Kalm" asked the vanilla question, then the core's
    jump placed the player 1 m from the start, menu free. Reopened, Chapter Select showed the 14 rows with a chapter
    row highlighted (Chapter 1), no hidden row.
  - Mouse hover: vanilla Chapter Select (core only, no CSP) doesn't move the highlight on hover either, so CSP matches
    vanilla; nothing to change.
  - The harness doesn't send pad (or plain key) input to the vanilla question shown over the steps page (it reads the
    field); keyboard with field=true worked. Harness limit, not CSP; pad navigation itself was proven 2026-11-27.
- **Remaining (9 of 148), for the owner:** 8_010, 8_030, 13_301, 13_400 (no main objective); 13_500 (its arrival scene
  moves the story to 13550); 7_250 (Yuffie's landing varies 56-104 m); 8_580, 9_510, 9_810 (a scene that doesn't hand
  back control).
- Saves restored (only test slot 10 differs: the 5_080 save); rig and mod removed; the game went to Boss Rematch.

### Owner, 2026-11-30: call it quits on the held steps; release with what passes

- The nine held steps are left out (8_010, 8_030, 13_301, 13_400, 13_500, 7_250, 8_580, 9_510, 9_810). Leaving them
  out let other rows with the same official step surface: 7_290 ("Reach the Control Panel") and 13_440 ("The Materia
  Awaits", the Demon's Gate) were already vetted and are now offered; 8_590, 13_302, 13_410, 13_420, 13_430 and 13_550
  were never vetted and are left out too. **141 steps offered, every one vetted.**
- Every chapter still starts from its beginning through the steps page's first row, "From the start of the chapter"
  (the vanilla chapter press). Its prompt was proven 2026-11-27; a full load through it with the finished mod is not yet.

## Owner's test of rc1 and rc2 (2026-11-30)

- rc1: every step press failed `pak_without_location_rows` after an 18-row steps page (core row-count bug) and the
  game's own jump ran on unprotected; fixed in core 0.3.2, and the native helper (protocol 2) now holds step presses
  until the core's check passes. Evidence: `D:\FF7RebirthModding\Mods\ChapterSelectPlus\Evidence-20261130b\FINDINGS.md`.
- Cut by the owner: 10_270, 13_230, 13_250 (they start in a fight before the step's party applies). 138 steps.
- Owner's calls for 1.0.0: no manuscript counts on the steps page (the vanilla chapter list only); a chapter's steps
  open once the player holds all its Hard manuscripts (`data/hard_manuscripts.tsv`); the locked message is "Chapter N's
  steps open once you hold all of its manuscripts."
- Step pictures: the whole Story picture across Chapter Select's faded circle on a blurred copy of itself
  (`tools/make_billboards.py`, `ChapterSelectPlus_P`). **For 1.0.1 (owner):** hand-pick the focus and framing of
  every step's picture; the automatic framing still lands on little or nothing in some.
