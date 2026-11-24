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
- Core 0.1.0 ran in the game on 2026-11-24. 0.1.1 has the fixes from that turn and still needs a game turn.
- **Release blockers to clear:**
  - after a jump without a chapter reset, Esc opened only Pause;
  - after the Mythril Mine jump, the main menu opened by itself.
- **Next:** prove core 0.1.1, investigate both oddities, then build the step menu after the vanilla chapter pick
  (keyboard and pad), then check the steps chapter by chapter.
