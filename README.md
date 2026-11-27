# Chapter Select Plus

A FINAL FANTASY VII REBIRTH PC mod, in progress, not released. It extends the game's own Chapter Select so you can
restart the story from a step inside a chapter, not only from the chapter's start. Like vanilla Chapter Select, the
change is permanent: your save carries on from that step with your levels, gear and items.

Controls on Chapter Select: Confirm (pad A, Enter, a click) on a chapter opens its steps page and Back (pad B, Esc)
returns to the 14 chapters; Back on the chapters leaves Chapter Select as in vanilla. Y (pad) or Tab (keyboard) also
opens and closes the steps page. Confirm on a step, including the first row "From the start of the chapter", asks the
game's usual questions and starts there. A chapter with no steps to offer starts on Confirm as in vanilla. Confirm and
Back on the steps page come from a small native helper ([native/README.md](native/README.md), Epic Games Store and Steam
1.005); without it only Y / Tab open and close the page.

The steps page lists each official story step once, under the game's own name; developer steps without an official
name aren't offered.

Your own choices stay yours: at the Gold Saucer (Chapters 8 and 12) a step keeps the date partner your save already
has (one entry per step, not one per partner). A date step needs a save that has reached the point where the game
decides the partner.

It is built on the shared Story Steps core (`CaitGPT/FFVII-Rebirth-Story-Steps`). Status: [chapter-select-plus-mod.md](chapter-select-plus-mod.md).

An AI coding agent (Claude, Anthropic) builds and tests it in the game; the channel owner sets the design.
