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
3. The decisions alone: add `-TestsOnly` (builds and runs `logic_test.exe`; no UE4SS needed).

## What it reads and writes in the game

Addresses are at the exe's preferred base 0x140000000, Epic Games Store 1.005 / Steam 1.005. Each is checked byte for
byte at start-up (on UE4SS's thread, under `__try`). `tools/scan_csp_exe.py` finds them in an exe file, read-only (the
exe has no RTTI: the key handler is found by its code with the call and rip displacements left open, its vtable by
the one pointer to it). The Epic ones also match a full process dump of the running game
(`TestEvidence\StoryRematch\2026-11-26-turn6`) and the disassembly in the 2026-11-27 research. The two builds' strings
differ only in call and rip displacements.

| Epic 1.005 | Steam 1.005 | What it is | Check | Why it is safe |
| --- | --- | --- | --- | --- |
| 0x6A176A26, 0x99D9000 | 0x6A16CED2, 0x99D9000 | PE header: link time stamp, image size | equal | identifies the build first |
| 0x143c19294 | 0x143c19248 | exec thunk of `EndChapterSelectMenu:OnChapterListPressedItem` | prologue and its last 24 bytes | proves it calls the press with (menu, CellIndex) and does nothing after |
| 0x14354b66c | 0x14354b5dc | the press | all 32 bytes | `cmp byte [rcx+0x3c8],2; je ret; call <prompt>; ret`: with the state byte at 2 it does nothing |
| menu +0x3c8 | menu +0x3c8 | the menu's state byte (1 open, 2 closing) | in the press and key handler bytes | set to 2 only for the one press call, only from 1, and put back to 1 right after |
| 0x143548b0c | 0x143548a7c | `UEndChapterSelectMenu`'s key handler (NativeOnKeyDown) | all 0x119 bytes | still runs, unchanged, for every key event the helper doesn't take |
| 0x1465aecc8 slot 118 | 0x1465ae818 slot 118 | the class's vtable entry for that handler | holds the handler; at arming, the class default object's vtable pointer must be the vtable | the only write to the game's image: one pointer, compare-exchanged, put back on unload; only Chapter Select menus (the class and its Blueprint `MainMenu_ChapterSelect_Top_C`) use this vtable |
| 0x140dd819c | 0x140dd819c | `FKeyEvent::GetKey` | all bytes | proves the key's FName is the qword at event +0x18 (bIsRepeat at +0xa comes from the handler's bytes) |
| 0x140dd8bb4 | 0x140dd8bb4 | `FReply::Handled` | all bytes (a leaf) | the helper fills the reply exactly as the handler does |
| 0x14907f4e0 | 0x14907f4e0 | `Virtual_Back` FName (a copy of `Gamepad_FaceButton_Right`) | its address is inside the checked handler bytes | read at each key event, compared as the handler compares it |

Steam's vtable: the handler's slot is the only pointer to it; 74 of the first 125 slots hold the same functions as
Epic's at the same index (13-18 at an offset of one or two), so the vtable starts where slot 118 says.

Through reflection, once armed (10 s after start-up, on UE4SS's thread): `OnChapterListPressedItem`'s one int32
parameter `CellIndex`, `KismetMathLibrary:Abs_Int`'s `A` and `ReturnValue`, and `Default__EndChapterSelectMenu`.

What it changes: the press's state byte for the length of one swallowed press; the `ReturnValue` of an `Abs_Int` call
whose argument carries CSP's tag; the vtable slot. It reads nothing else and changes no save.

## Supported builds

- **Epic Games Store 1.005** (exe SHA-256 73D13281...) and **Steam 1.005** (exe SHA-256 75280718...): supported (every
  check above).
- **Steam, January 2025 build**: recognised (Simulator Stages' loader check) and refused with a trace line; its code
  hasn't been read. Steam 1.005 is not that build (its loader check doesn't match either of Simulator Stages' rows).
- **Anything else**: refused ("unknown game build" in the trace).

A refusal registers nothing: Lua then finds no helper and CSP works with Y / Tab only.
