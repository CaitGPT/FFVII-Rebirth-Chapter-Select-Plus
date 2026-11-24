# Chapter Select Plus: status

The vanilla Chapter Select, extended to the story steps inside each chapter. The change is permanent, like vanilla:
the player's save carries on from the chosen step with their levels, gear and items. It is built on the shared Story
Steps core (`CaitGPT/FFVII-Rebirth-Story-Steps`, UE4SS folder `StoryStepsCore` and the shared pak `StoryStepsCore_P`).

## Scope of 1.0 (owner, 2026-11-24: "Widen to 149")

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
  - **Fixed in 0.1.3 (not yet tried in the game):** the world origin shifts between regions, so the start point must
    be resolved live. With stale coordinates the player ended in a black void in Chapter 7.
- **The two menu oddities:**
  - **Pause-only after a jump** is the step's own state: `Chapt_0002_120` disables the main menu, and the next step
    re-enables it. No save is written. Per-step acceptance records whether Chapter Select is reachable after a step.
  - **The main menu opening by itself** also happens on a plain Chapter Select arrival, with no jump, on our rig.
    It closes normally. Not caused by CSP.
- **Not yet proven:** a long open-world jump on 0.1.3 (Chapter 7's `Chapt_0007_410` ended dark in Mount Corel on
  0.1.2 after the manual fix-up teleport).
- **CSP must wait for the arrival to settle** before calling the jump: straight after an arrival the core refuses
  with `no_field_control`.
- **Next:** one game turn with 0.1.3 (the Chapter 7 long jump, Chapter 2 steps), then build the step menu after the
  vanilla chapter pick (keyboard and pad), then check the steps chapter by chapter.
