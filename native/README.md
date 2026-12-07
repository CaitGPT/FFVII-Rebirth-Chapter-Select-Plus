# The native helper

A small UE4SS 3.0.1 C++ mod for Chapter Select Plus. On the vanilla Chapter Select it lets **Confirm** (pad A, Enter, a
click) on a chapter open that chapter's steps page, and **Back** (pad B, Esc) on the steps page return to the 14
chapters, both without the game's prompt, fade or sounds. UE4SS's Lua can do neither: a Lua hook can't skip the press's
native code (which always opens the "keep progress?" prompt), and Back is handled by the menu's C++ key handler, which
no hook reaches. Without the helper, or when it refuses to start, CSP works as before: Y / Tab open and close the page.

- `src/main.cpp`: the mod: start-up checks, the two ProcessEvent callbacks, the key handler, the trace.
- `src/logic.hpp`: its decisions and the channel to Lua, plain C++ (tested by `tests/logic_test.cpp`).
- Lua side: `ChapterSelectPlus/Scripts/csp/native.lua`, used by `main.lua`.

Design, supported builds and the in-game proof plan: [chapter-select-plus-mod.md](../chapter-select-plus-mod.md),
"Native helper".

## Install

`End\Binaries\Win64\ue4ss\Mods\ChapterSelectPlus\dlls\main.dll`, in CSP's own mod folder beside `Scripts\`. UE4SS 3.0.1
makes a Lua mod and a C++ mod from one folder that has both `scripts` and `dlls` (`UE4SSProgram.cpp`, mod discovery) and
starts each by its type from the same `enabled.txt` or `mods.txt` line, so one switch turns both on or off. Simulator
Stages ships its helper the same way. Removing `dlls\` is the way back to Lua only; `native=0` in `settings.txt` makes the
Lua side ignore a helper that is present.

The helper writes `csp-native-trace.txt` in the mod folder: its start-up steps, the build it recognised or why it
refused, arming, the first commands from Lua and the first swallowed presses.

Known limit: UE4SS 3.0.1 can't remove a ProcessEvent callback, so UE4SS's hot reload of C++ mods (off unless
`EnableHotReloadSystem` is set) would leave the helper's callbacks pointing into an unloaded DLL. Simulator Stages'
helper has the same limit. Restart the game instead.

## Build

Needs Visual Studio 2022 (C++), CMake, the RE-UE4SS 3.0.1 sources and an import library from a 3.0.1 build (the same as
Simulator Stages and Junon Colosseum).

1. Copy `build-config.example.json` to `build-config.local.json` and set your paths.
2. `tools\Build-Native.ps1 -BuildDirectory <folder> -ConfigPath native\build-config.local.json` (runs at BelowNormal
   priority). It prints the SHA-256 of `<folder>\Release\main.dll`.
3. The offline tests alone: add `-TestsOnly` (builds and runs `logic_test.exe`; no UE4SS needed). With
   `-GameExe <ff7rebirth_.exe> [...]` it also runs the code search (`sites_test.exe`) on those exes.

## What it reads and writes in the game

No address is written in the helper. At start-up (on UE4SS's thread, under `__try`) `src/sites.hpp` finds everything
by name in the running exe, with the [address map library](https://github.com/CaitGPT/FFVII-Rebirth-Address-Map)
(`third_party/rebirth_addr`, MIT, built in its own namespace `csp_addr`), and checks its shape with patterns of at most
16 bytes, call and rip displacements left open:

| What it is | How it is found | Check | Why it is safe |
| --- | --- | --- | --- |
| `UEndChapterSelectMenu`'s vtable | the class's registered name, then the vtable its constructor stores | at arming, the class default object's vtable pointer must be it | only Chapter Select menus (the class and its Blueprint `MainMenu_ChapterSelect_Top_C`) use this vtable |
| exec thunk of `EndChapterSelectMenu:OnChapterListPressedItem` | the class's natives table, by name | its call of the press, then only its epilogue | it calls the press with (menu, CellIndex) and does nothing after |
| the press | the thunk's call | `cmp byte [rcx+S],2; je ret; call <prompt>; ret` | with the state byte at 2 it does nothing |
| menu +S | read from the press's `cmp` (0x3c8 on every build so far) | the key handler tests the same byte for 1 | set to 2 only for the one press call, only from 1, and put back to 1 right after |
| the key handler (NativeOnKeyDown) | the one vtable slot whose function starts as the handler does, calls `FKeyEvent::GetKey` and compares the key with a global FName, tests the state byte for 1 and calls `FReply::Handled` | as found | still runs, unchanged, for every key event the helper doesn't take; its slot is 117 before 1.005 and 118 on 1.005 |
| `FKeyEvent::GetKey` | the key handler's first call | copies the key FName from event +0x18 | the helper reads the key there (bIsRepeat at +0xa, as the handler does) |
| `FReply::Handled` | the address map's `ue.FReply.Handled` | a leaf that fills the reply | the helper fills the reply exactly as the handler does |
| `Virtual_Back` FName | the global the key handler compares the key with | inside the found handler | read at each key event, compared as the handler compares it |

`csp-native-trace.txt` lists what was found (as RVAs) or why the helper is off.

`tests/sites_test.cpp` runs the same search on exe files, offline. On the two 1.005 builds it must find the addresses
the 1.0.x helper carried (checked byte for byte then, and in game). Results on 2026-12-07: found on the six Steam builds
(2025-01-23, 2025-02-03, 2025-02-14, 2025-03-06, 2025-11-04, 1.005) and Epic 1.005, equal to the old table on both
1.005 builds.

Through reflection, once armed (10 s after start-up, on UE4SS's thread): `OnChapterListPressedItem`'s one int32
parameter `CellIndex`, `KismetMathLibrary:Abs_Int`'s `A` and `ReturnValue`, and `Default__EndChapterSelectMenu`.

What it changes: the press's state byte for the length of one swallowed press; the `ReturnValue` of an `Abs_Int` call
whose argument carries CSP's tag; the vtable slot. It reads nothing else and changes no save.

## Supported builds

Any build where the search above succeeds. Checked offline on every Steam build from January 2025 to 1.005 and on Epic
1.005. In game, the 0.1.0 helper was tested on Epic and Steam 1.005; 0.2.0 waits for its game test there.

A refusal registers nothing: Lua then finds no helper and CSP works with Y / Tab only.
