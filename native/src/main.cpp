// Chapter Select Plus native helper (UE4SS 3.0.1 C++ mod; native/README.md, chapter-select-plus-mod.md "Native
// helper"). Two things UE4SS's Lua can't do on the vanilla Chapter Select:
//   * Confirm (pad A, Enter, a click) on a chapter: the press's native code always opens the game's "keep progress?"
//     prompt, and a Lua hook can't skip it. For the length of that one press call the helper makes the menu read as
//     closing, which the press code treats as "do nothing", and tells Lua to open that chapter's steps page.
//   * Back (pad B; the game turns Esc into it) on the steps page: the menu's C++ key handler closes Chapter Select
//     with no hook point. The helper replaces that one virtual (one slot of the menu's vtable) with a function that,
//     only while Lua says the steps page is showing, answers Handled and tells Lua to return to the chapters.
// Everything else goes to the game's own code. Lua and the helper talk through KismetMathLibrary.Abs_Int (logic.hpp).
//
// Safety, after Simulator Stages' level helper (Proton crash, 2026-11-19):
//   - the code checks run once, on UE4SS's thread, in on_unreal_init, under __try: every byte the helper relies on,
//     for each supported exe build (Epic 1.005, Steam 1.005), exactly; any other build is refused with a trace line;
//   - the two ProcessEvent callbacks are registered once, at on_unreal_init (lists reserved first);
//   - nothing happens on the game thread until ArmDelay after start-up: before that the callbacks compare one pointer
//     against null and return; the game's objects are looked up and the vtable slot is set from UE4SS's thread
//     (on_update) once armed;
//   - the game thread writes no file and no UE4SS log line: lines are queued and written in on_update;
//   - every start-up step goes to csp-native-trace.txt in the mod's folder, so a crash leaves a record;
//   - no thread_local, no exceptions across the game's frames (every callback catches everything).
#include <Mod/CppUserModBase.hpp>
#include <Unreal/UObject.hpp>
#include <Unreal/UClass.hpp>
#include <Unreal/UObjectGlobals.hpp>
#include <Unreal/UFunction.hpp>
#include <Unreal/FProperty.hpp>
#include <Unreal/Hooks.hpp>
#include <DynamicOutput/Output.hpp>
#include <windows.h>
#include <atomic>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <mutex>
#include <string>
#include <vector>
#include "logic.hpp"

namespace
{
    constexpr const char* Version = "0.1.0";
    const ULONGLONG startedAt = GetTickCount64();

    // ---- where the mod's files are (the folder above dlls/) ----
    int marker = 0;
    std::filesystem::path ModDir()
    {
        static const std::filesystem::path dir = [] {
            HMODULE self = nullptr;
            GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                               reinterpret_cast<LPCWSTR>(&marker), &self);
            wchar_t buffer[4096]{};
            GetModuleFileNameW(self, buffer, 4096);
            return std::filesystem::path(buffer).parent_path().parent_path();
        }();
        return dir;
    }

    // ---- the trace file and UE4SS's log ----
    // Lines are queued by any thread and written by UE4SS's thread (on_update, or the start-up steps directly), so the
    // game thread never touches a file. The trace keeps the first lines of each kind only (rare events).
    std::mutex lineLock;
    std::vector<std::string> traceLines, logLines;
    void Queue(const std::string& line, bool log) noexcept
    {
        try {
            char stamp[48];
            std::snprintf(stamp, sizeof stamp, "%llu ms\tthread %lu\t", GetTickCount64() - startedAt, GetCurrentThreadId());
            std::lock_guard<std::mutex> hold(lineLock);
            if(traceLines.size() < 64) traceLines.push_back(stamp + line);
            if(log && logLines.size() < 64) logLines.push_back("[ChapterSelectPlusNative] " + line + "\n");
        } catch(...) {}
    }
    void Trace(const std::string& line) noexcept { Queue(line, false); }
    void Say(const std::string& line) noexcept { Queue(line, true); }
    void Flush() noexcept
    {
        std::vector<std::string> trace, log;
        try {
            std::lock_guard<std::mutex> hold(lineLock);
            trace.swap(traceLines);
            log.swap(logLines);
        } catch(...) { return; }
        if(!trace.empty()) {
            FILE* file = nullptr;
            if(!_wfopen_s(&file, (ModDir() / L"csp-native-trace.txt").c_str(), L"ab") && file) {
                for(const auto& line : trace) std::fprintf(file, "%s\n", line.c_str());
                std::fclose(file);
            }
        }
        for(const auto& line : log) {
            try {
                const std::wstring wide(line.begin(), line.end());
                RC::Output::send(std::wstring_view(wide));
            } catch(...) {}
        }
    }
    std::string Hex(uintptr_t v)
    {
        char b[32];
        std::snprintf(b, sizeof b, "0x%llx", static_cast<unsigned long long>(v));
        return b;
    }

    // ---- reading the game's code ----
    namespace Code
    {
        constexpr uintptr_t ImageBase = 0x140000000;   // the exe's preferred base; addresses below are written at it
        uintptr_t Base() { static const uintptr_t base = reinterpret_cast<uintptr_t>(GetModuleHandleW(nullptr)); return base; }
        uintptr_t At(uintptr_t va) { return va - ImageBase + Base(); }
        bool Byte(uintptr_t at, uint8_t& out) { __try { out = *reinterpret_cast<const volatile uint8_t*>(at); return true; } __except(1) { return false; } }
        bool Dword(uintptr_t at, uint32_t& out) { __try { out = *reinterpret_cast<const volatile uint32_t*>(at); return true; } __except(1) { return false; } }
        bool Qword(uintptr_t at, uint64_t& out) { if(at < 0x10000) return false; __try { out = *reinterpret_cast<const volatile uint64_t*>(at); return true; } __except(1) { return false; } }
        int Nibble(char c) { return c >= '0' && c <= '9' ? c - '0' : c >= 'A' && c <= 'F' ? c - 'A' + 10 : c >= 'a' && c <= 'f' ? c - 'a' + 10 : -1; }
        // The bytes at va (an address at the preferred base) are exactly these (hex, spaces ignored).
        bool Matches(uintptr_t va, const char* bytes)
        {
            uintptr_t at = At(va);
            for(const char* p = bytes;;) {
                while(*p == ' ') ++p;
                if(!*p) return true;
                const int hi = Nibble(p[0]), lo = hi < 0 ? -1 : Nibble(p[1]);
                uint8_t got = 0;
                if(lo < 0 || !Byte(at++, got) || got != uint8_t(hi * 16 + lo)) return false;
                p += 2;
            }
        }
        // The exe's PE header: link time stamp and image size, the build's identity.
        bool Header(uint32_t& stamp, uint32_t& size)
        {
            uint32_t lfanew = 0, sig = 0;
            return Dword(Base() + 0x3c, lfanew) && lfanew < 0x1000 && Dword(Base() + lfanew, sig) && sig == 0x4550
                && Dword(Base() + lfanew + 8, stamp) && Dword(Base() + lfanew + 0x18 + 0x38, size);
        }
        // Simulator Stages' build check (its LoaderTlsBuilds): FlushLoading's code reads the loader's TLS slot.
        bool ReadsLoaderSlot(uintptr_t fnRva, uintptr_t slotRva)
        {
            const auto* fn = reinterpret_cast<const uint8_t*>(Base() + fnRva);
            __try {
                if(fn[0xac] != 0x8B || fn[0xad] != 0x0D) return false;
                int32_t disp; std::memcpy(&disp, fn + 0xae, 4);
                return reinterpret_cast<uintptr_t>(fn + 0xac + 6 + disp) == Base() + slotRva;
            } __except(1) { return false; }
        }
    }

    // ---- the supported builds ----
    // Every address and byte string below is at the exe's preferred base 0x140000000. They were found by
    // native/tools/scan_csp_exe.py in each exe file (read-only; RTTI is stripped, so the key handler is found by its
    // code, with the call and rip displacements left open, and its vtable by the one pointer to it), and the Epic ones
    // match a full process dump of the running game (2026-11-26) and the 2026-11-27 research's disassembly.
    // In both builds:
    //   * press exec thunk: its prologue (ThunkHead), then its end: P_FINISH (Code += Code != null), this and CellIndex
    //     into rcx/edx, and the call of the press: the press is called with (menu, CellIndex) and nothing after;
    //   * the whole press: `cmp byte [rcx+0x3c8], 2; je ret; call <open the keep-progress prompt>; ret`: with the
    //     state byte at 2 (closing) it does nothing at all;
    //   * the whole key handler (0x119 bytes): GetKey == Virtual_Back (global) and not a repeat ([r9+0xa]); state byte
    //     [+0x3c8] == 1; run the +0x3e8 delegate (the System menu's cancel: UI003_Cancel); play Menu_In reversed;
    //     state 2; FReply::Handled. Anything else: FReply::Unhandled.
    // Only the call and rip displacements differ between the two builds' strings.
    struct Build
    {
        const char* name;
        uint32_t stamp, imageSize;     // PE header: link time stamp, image size
        // UFunction EndChapterSelectMenu:OnChapterListPressedItem: its exec thunk, the thunk's call of the press, the
        // press itself.
        uintptr_t pressThunk, pressThunkTail, pressCall, press;
        // UEndChapterSelectMenu's vtable, the key handler's slot and the key handler (NativeOnKeyDown).
        uintptr_t vtable; int keySlot; uintptr_t keyDown;
        uintptr_t getKey, replyHandled, virtualBack;
        const char *thunkTailBytes, *pressBytes, *keyDownBytes;
    };
    constexpr const char* ThunkHead = "48 89 5C 24 08 48 89 74 24 10 57 B8 30 00 00 00";
    // Epic Games Store 1.005 (ff7rebirth_.exe SHA-256 73D13281072FA54D...)
    constexpr const char* EpicThunkTail = "48 39 7B 20 48 8B CE 8B 54 24 20 40 0F 95 C7 48 01 7B 20 E8 9C 22 93 FF";
    constexpr const char* EpicPress = "B8 28 00 00 00 E8 0A 05 C2 FE 48 2B E0 80 B9 C8 03 00 00 02 74 05 E8 DD 9F FF FF 48 83 C4 28 C3";
    constexpr const char* EpicKeyDown =
        "48 8B C4 48 89 58 08 48 89 68 10 48 89 70 18 48 89 78 20 41 56 B8 60 00 00 00 E8 55 30 C2 FE 48 2B E0 48 8B F2 "
        "48 8B F9 48 8D 54 24 48 49 8B C9 4D 8B F1 33 DB E8 56 F6 88 FD 4C 8B 05 93 69 B3 05 4C 39 00 75 09 40 B5 01 41 "
        "38 59 0A 74 03 40 8A EB 48 8D 4C 24 48 E8 04 23 39 FD 40 84 ED 74 7B 80 BF C8 03 00 00 01 0F 85 85 00 00 00 48 "
        "8D 8F E8 03 00 00 E8 FA 2A 34 FD 48 8B 15 73 AA AA 05 48 8B CF E8 2F EF 2B FD 48 8B CF 48 85 C0 74 32 C5 FA 10 "
        "05 B3 0E 9C 02 C5 FA 11 44 24 30 C5 FA 11 44 24 28 41 B9 01 00 00 00 C7 44 24 20 01 00 00 00 C5 E8 57 D2 48 8B "
        "D0 E8 A1 BF A9 FD B3 02 EB 09 48 8B 07 FF 90 98 02 00 00 48 8B CE 88 9F C8 03 00 00 E8 CE FF 88 FD EB 1F 48 8D "
        "54 24 48 49 8B CE E8 A7 F5 88 FD 48 8D 4C 24 48 E8 6D 22 39 FD 48 8B CE E8 9D 91 42 FD 4C 8D 5C 24 60 48 8B C6 "
        "49 8B 5B 10 49 8B 6B 18 49 8B 73 20 49 8B 7B 28 49 8B E3 41 5E C3";
    // Steam 1.005 (ff7rebirth_.exe SHA-256 752807180C4ED919...; not the January 2025 Steam build)
    constexpr const char* SteamThunkTail = "48 39 7B 20 48 8B CE 8B 54 24 20 40 0F 95 C7 48 01 7B 20 E8 58 22 93 FF";
    constexpr const char* SteamPress = "B8 28 00 00 00 E8 9A 05 C2 FE 48 2B E0 80 B9 C8 03 00 00 02 74 05 E8 DD 9F FF FF 48 83 C4 28 C3";
    constexpr const char* SteamKeyDown =
        "48 8B C4 48 89 58 08 48 89 68 10 48 89 70 18 48 89 78 20 41 56 B8 60 00 00 00 E8 E5 30 C2 FE 48 2B E0 48 8B F2 "
        "48 8B F9 48 8D 54 24 48 49 8B C9 4D 8B F1 33 DB E8 E6 F6 88 FD 4C 8B 05 23 6A B3 05 4C 39 00 75 09 40 B5 01 41 "
        "38 59 0A 74 03 40 8A EB 48 8D 4C 24 48 E8 94 23 39 FD 40 84 ED 74 7B 80 BF C8 03 00 00 01 0F 85 85 00 00 00 48 "
        "8D 8F E8 03 00 00 E8 8A 2B 34 FD 48 8B 15 03 AB AA 05 48 8B CF E8 BF EF 2B FD 48 8B CF 48 85 C0 74 32 C5 FA 10 "
        "05 E3 0B 9C 02 C5 FA 11 44 24 30 C5 FA 11 44 24 28 41 B9 01 00 00 00 C7 44 24 20 01 00 00 00 C5 E8 57 D2 48 8B "
        "D0 E8 31 C0 A9 FD B3 02 EB 09 48 8B 07 FF 90 98 02 00 00 48 8B CE 88 9F C8 03 00 00 E8 5E 00 89 FD EB 1F 48 8D "
        "54 24 48 49 8B CE E8 37 F6 88 FD 48 8D 4C 24 48 E8 FD 22 39 FD 48 8B CE E8 2D 92 42 FD 4C 8D 5C 24 60 48 8B C6 "
        "49 8B 5B 10 49 8B 6B 18 49 8B 73 20 49 8B 7B 28 49 8B E3 41 5E C3";
    // FKeyEvent::GetKey: the key is a copy of [event+0x18] (FName) and its details pointer, so the FName the handler
    // compares is the qword at event+0x18.
    constexpr const char* GetKey = "48 8B 41 18 48 89 02 48 8B 41 20 48 89 42 08 48 8B 41 28 48 89 42 10 48 85 C0 74 03 FF 40 08 48 8B C2 C3";
    // FReply::Handled() into the caller's buffer (a leaf: fills 0xb8 bytes, returns it).
    constexpr const char* ReplyHandled =
        "33 C0 C6 01 01 48 89 41 08 48 89 41 10 88 41 20 48 89 41 28 48 89 41 30 48 89 41 38 48 89 41 40 48 89 41 48 48 "
        "89 41 50 48 89 41 58 48 89 41 60 48 89 41 68 48 89 41 70 48 89 41 78 48 89 81 80 00 00 00 48 89 81 88 00 00 00 "
        "48 89 81 90 00 00 00 48 89 81 98 00 00 00 48 89 81 A0 00 00 00 48 89 81 A8 00 00 00 48 8B C1 81 A1 B4 00 00 00 "
        "00 FF FF FF C7 81 B0 00 00 00 02 07 02 00 C3";
    constexpr Build Builds[] = {
        {"epic-1.005", 0x6A176A26, 0x99D9000,
         0x143c19294, 0x143c193b8, 0x143c193cb, 0x14354b66c,
         0x1465aecc8, 118, 0x143548b0c,
         0x140dd819c, 0x140dd8bb4, 0x14907f4e0,
         EpicThunkTail, EpicPress, EpicKeyDown},
        {"steam-1.005", 0x6A16CED2, 0x99D9000,
         0x143c19248, 0x143c1936c, 0x143c1937f, 0x14354b5dc,
         0x1465ae818, 118, 0x143548a7c,
         0x140dd819c, 0x140dd8bb4, 0x14907f4e0,
         SteamThunkTail, SteamPress, SteamKeyDown},
    };
    constexpr uintptr_t StateOffset = 0x3c8;     // the menu's state byte (press and key handler bytes above)
    constexpr uintptr_t KeyNameOffset = 0x18;    // FKeyEvent's key FName (GetKey above)
    constexpr uintptr_t RepeatOffset = 0x0a;     // FInputEvent::bIsRepeat (key handler above)

    const Build* build = nullptr;    // set by CheckGame when every check passed
    std::string refusal;             // why not, for the trace

    bool CheckBuild(const Build& b, std::string& why)
    {
        uint32_t stamp = 0, size = 0;
        if(!Code::Header(stamp, size)) { why = "PE header unreadable"; return false; }
        if(stamp != b.stamp || size != b.imageSize) { why = "PE time stamp " + Hex(stamp) + ", image size " + Hex(size); return false; }
        struct { uintptr_t va; const char* bytes; const char* what; } checks[] = {
            {b.pressThunk, ThunkHead, "press exec thunk (head)"},
            {b.pressThunkTail, b.thunkTailBytes, "press exec thunk (call of the press)"},
            {b.press, b.pressBytes, "press"},
            {b.keyDown, b.keyDownBytes, "key handler"},
            {b.getKey, GetKey, "FKeyEvent::GetKey"},
            {b.replyHandled, ReplyHandled, "FReply::Handled"},
        };
        for(const auto& c : checks)
            if(!Code::Matches(c.va, c.bytes)) { why = std::string(c.what) + " bytes differ at " + Hex(c.va); return false; }
        if(b.pressThunkTail + 0x13 != b.pressCall) { why = "table: press call offset"; return false; }
        uint64_t slot = 0;
        if(!Code::Qword(Code::At(b.vtable + uintptr_t(b.keySlot) * 8), slot) || slot != Code::At(b.keyDown)) {
            why = "vtable slot " + std::to_string(b.keySlot) + " holds " + Hex(uintptr_t(slot)); return false;
        }
        return true;
    }
    // Runs on UE4SS's thread in on_unreal_init. Reads code only (and the exe's header).
    void CheckGame()
    {
        std::string why;
        for(const auto& b : Builds) {
            std::string reason;
            if(CheckBuild(b, reason)) { build = &b; return; }
            why += std::string(why.empty() ? "" : "; ") + b.name + ": " + reason;
        }
        // Simulator Stages' LoaderTlsBuilds names the January 2025 Steam build (0x872a58 reads slot 0x870e42c).
        if(Code::ReadsLoaderSlot(0x872a58, 0x870e42c))
            refusal = "Steam January 2025 build recognised, but its Chapter Select code has not been read (not supported)";
        else
            refusal = "unknown game build (" + why + ")";
    }
    bool CheckGameGuarded() noexcept
    {
        __try { CheckGame(); return true; }
        __except(1) { return false; }
    }

    // ---- shared state (game thread mostly; the lock makes any other thread safe) ----
    std::mutex stateLock;
    csp::State state;
    std::atomic<RC::Unreal::UFunction*> pressFn{nullptr}, absFn{nullptr};
    std::atomic<bool> backLive{false};
    int32_t cellOffset = 0, absArgOffset = 0, absReturnOffset = 0;   // written before the pointers are published

    // Guarded reads and writes of game memory: plain functions so __try may guard them.
    bool ReadByte(uintptr_t at, uint8_t& out) { return Code::Byte(at, out); }
    bool ReadInt(uintptr_t at, int32_t& out) { __try { out = *reinterpret_cast<const volatile int32_t*>(at); return true; } __except(1) { return false; } }
    bool WriteInt(uintptr_t at, int32_t v) { __try { *reinterpret_cast<volatile int32_t*>(at) = v; return true; } __except(1) { return false; } }
    bool SetStateIf(uintptr_t at, uint8_t expect, uint8_t v)
    {
        __try {
            auto* p = reinterpret_cast<volatile uint8_t*>(at);
            if(*p != expect) return false;
            *p = v;
            return true;
        } __except(1) { return false; }
    }

    // ---- Confirm: the press, around its ProcessEvent ----
    int pressDepth = 0;                          // the press can re-enter (a Lua hook pressing again)
    RC::Unreal::UObject* swallowedMenu = nullptr;
    int firstConfirms = 0;
    void PressPre(RC::Unreal::UObject* menu, void* parms)
    {
        if(++pressDepth != 1 || !menu || !parms) return;
        int32_t cell = -1; uint8_t menuState = 0;
        const uintptr_t stateAt = reinterpret_cast<uintptr_t>(menu) + StateOffset;
        if(!ReadInt(reinterpret_cast<uintptr_t>(parms) + cellOffset, cell) || !ReadByte(stateAt, menuState)) return;
        csp::State::Confirm decision;
        const uint64_t now = GetTickCount64();
        {
            std::lock_guard<std::mutex> hold(stateLock);
            decision = state.OnConfirm(cell, menuState, now);
        }
        if(decision == csp::State::Confirm::Pass) return;
        // Only once the state byte reads "closing" is the press really skipped; only then is Lua told.
        if(!SetStateIf(stateAt, csp::MenuOpen, csp::MenuClosing)) { Trace("confirm: state write failed, press left vanilla"); return; }
        swallowedMenu = menu;
        {
            std::lock_guard<std::mutex> hold(stateLock);
            state.Commit(decision, cell, now);
        }
        if(firstConfirms < 4) { ++firstConfirms; Trace("confirm on cell " + std::to_string(cell) + (decision == csp::State::Confirm::Signal ? " swallowed: steps page asked for" : " dropped (an earlier swallow is settling)")); }
    }
    void PressPost(RC::Unreal::UObject* menu)
    {
        if(pressDepth == 1 && swallowedMenu && swallowedMenu == menu)
            SetStateIf(reinterpret_cast<uintptr_t>(menu) + StateOffset, csp::MenuClosing, csp::MenuOpen);
        if(pressDepth == 1) swallowedMenu = nullptr;
        if(pressDepth > 0) --pressDepth;
    }

    // ---- the channel: Abs_Int's ProcessEvent ----
    int firstRpcs = 0;
    void AbsPost(void* parms)
    {
        if(!parms) return;
        int32_t a = 0, reply = 0;
        if(!ReadInt(reinterpret_cast<uintptr_t>(parms) + absArgOffset, a) || (a & csp::TagMask) != csp::Tag) return;
        bool ours = false;
        {
            std::lock_guard<std::mutex> hold(stateLock);
            ours = state.Rpc(a, GetTickCount64(), reply);
        }
        if(!ours) return;
        WriteInt(reinterpret_cast<uintptr_t>(parms) + absReturnOffset, reply);
        const int cmd = (a >> 20) & 0xF;
        if(cmd != csp::Poll && cmd != csp::Set && firstRpcs < 16) { ++firstRpcs; Trace("lua: command " + std::to_string(cmd) + " arg " + Hex(uintptr_t(a & 0xFFFFF)) + " -> " + Hex(uintptr_t(uint32_t(reply)))); }
    }

    // ---- Back: the menu's key handler ----
    using KeyDownFn = void*(*)(void* menu, void* reply, const void* geometry, const void* keyEvent);
    using HandledFn = void*(*)(void* reply);
    KeyDownFn originalKeyDown = nullptr;
    HandledFn replyHandled = nullptr;
    struct KeyRead { uint64_t name, back; uint8_t repeat, menuState; };
    bool ReadKey(const void* menu, const void* keyEvent, uintptr_t backGlobal, KeyRead& k)
    {
        __try {
            k.name = *reinterpret_cast<const volatile uint64_t*>(reinterpret_cast<uintptr_t>(keyEvent) + KeyNameOffset);
            k.repeat = *reinterpret_cast<const volatile uint8_t*>(reinterpret_cast<uintptr_t>(keyEvent) + RepeatOffset);
            k.menuState = *reinterpret_cast<const volatile uint8_t*>(reinterpret_cast<uintptr_t>(menu) + StateOffset);
            k.back = *reinterpret_cast<const volatile uint64_t*>(backGlobal);
            return true;
        } __except(1) { return false; }
    }
    std::atomic<int> firstBacks{0};
    void* KeyDownHook(void* menu, void* reply, const void* geometry, const void* keyEvent)
    {
        try {
            KeyRead k{};
            if(backLive.load(std::memory_order_acquire) && menu && keyEvent
               && ReadKey(menu, keyEvent, Code::At(build->virtualBack), k) && k.back != 0 && k.name == k.back) {
                csp::KeyAction action;
                {
                    std::lock_guard<std::mutex> hold(stateLock);
                    action = state.OnBack(k.repeat != 0, k.menuState, GetTickCount64());
                }
                if(action != csp::KeyAction::Original) {
                    if(action == csp::KeyAction::HandledAndSignal && firstBacks.fetch_add(1) < 4) Trace("back on the steps page swallowed");
                    return replyHandled(reply);
                }
            }
        } catch(...) {}
        return originalKeyDown(menu, reply, geometry, keyEvent);
    }
    uintptr_t keySlotAt = 0;
    bool SwapSlot(uintptr_t at, uintptr_t expect, uintptr_t replacement)
    {
        DWORD old = 0;
        if(!VirtualProtect(reinterpret_cast<void*>(at), 8, PAGE_READWRITE, &old)) return false;
        const bool ok = uintptr_t(InterlockedCompareExchange64(reinterpret_cast<volatile LONG64*>(at), LONG64(replacement), LONG64(expect))) == expect;
        DWORD ignored = 0;
        VirtualProtect(reinterpret_cast<void*>(at), 8, old, &ignored);
        return ok;
    }

    // ---- arming: find the game's objects and go live (UE4SS's thread, once) ----
    constexpr ULONGLONG ArmDelay = 10000;   // ms after on_unreal_init
    ULONGLONG armAt = 0;                    // 0: never (the checks failed)
    bool armed = false;
    // The single int32 parameter of fn named name (and, with ret, its int32 ReturnValue); offsets from reflection.
    bool IntParams(RC::Unreal::UFunction* fn, const wchar_t* name, int32_t& offset, int32_t* returnOffset, std::string& why)
    {
        if(!fn) { why = "function not found"; return false; }
        const int want = returnOffset ? 2 : 1;
        if(fn->GetNumParms() != want) { why = "parameter count " + std::to_string(fn->GetNumParms()); return false; }
        int found = 0;
        for(auto* field : fn->ForEachProperty()) {
            if(!field->HasAnyPropertyFlags(RC::Unreal::CPF_Parm)) continue;
            if(field->GetElementSize() != 4 || field->GetArrayDim() != 1 || field->GetOffset_Internal() < 0
               || field->GetOffset_Internal() + 4 > fn->GetPropertiesSize()) { why = "parameter size or offset"; return false; }
            const auto n = field->GetName();
            if(n == name) { offset = field->GetOffset_Internal(); ++found; }
            else if(returnOffset && n == STR("ReturnValue")) { *returnOffset = field->GetOffset_Internal(); ++found; }
            else { why = "unexpected parameter"; return false; }
        }
        if(found != want) { why = "parameters not found"; return false; }
        return true;
    }
    void Arm()
    {
        using namespace RC::Unreal;
        std::string why;
        auto* abs = UObjectGlobals::StaticFindObject<UFunction*>(nullptr, nullptr, STR("/Script/Engine.KismetMathLibrary:Abs_Int"));
        if(!IntParams(abs, STR("A"), absArgOffset, &absReturnOffset, why)) { Say("off: no channel to Lua (KismetMathLibrary:Abs_Int " + why + ")"); return; }
        uint32_t caps = 0;
        auto* press = UObjectGlobals::StaticFindObject<UFunction*>(nullptr, nullptr, STR("/Script/EndGame.EndChapterSelectMenu:OnChapterListPressedItem"));
        if(IntParams(press, STR("CellIndex"), cellOffset, nullptr, why)) {
            caps |= csp::CanConfirm;
            const uintptr_t func = reinterpret_cast<uintptr_t>(press->GetFuncPtr());
            Trace("press function " + Hex(reinterpret_cast<uintptr_t>(press)) + ", Func " + Hex(func)
                  + (func == Code::At(build->pressThunk) ? " (the game's thunk)" : " (a hook in front of the game's thunk, e.g. a Lua RegisterHook)"));
        }
        else Say("Confirm stays vanilla: OnChapterListPressedItem " + why);
        // The vtable is the class's own: its default object's first qword must be it.
        auto* cdo = UObjectGlobals::StaticFindObject<UObject*>(nullptr, nullptr, STR("/Script/EndGame.Default__EndChapterSelectMenu"));
        uint64_t vptr = 0;
        if(cdo && Code::Qword(reinterpret_cast<uintptr_t>(cdo), vptr) && vptr == Code::At(build->vtable)) {
            originalKeyDown = reinterpret_cast<KeyDownFn>(Code::At(build->keyDown));
            replyHandled = reinterpret_cast<HandledFn>(Code::At(build->replyHandled));
            keySlotAt = Code::At(build->vtable + uintptr_t(build->keySlot) * 8);
            if(SwapSlot(keySlotAt, Code::At(build->keyDown), reinterpret_cast<uintptr_t>(&KeyDownHook))) {
                caps |= csp::CanBack;
                backLive.store(true, std::memory_order_release);
                Trace("key handler slot " + std::to_string(build->keySlot) + " now ours");
            }
            else { keySlotAt = 0; Say("Back stays vanilla: the key handler's vtable slot could not be set"); }
        }
        else Say("Back stays vanilla: EndChapterSelectMenu's default object or vtable not as expected (vptr " + Hex(uintptr_t(vptr)) + ")");
        {
            std::lock_guard<std::mutex> hold(stateLock);
            state.caps = caps;
        }
        if(caps & csp::CanConfirm) pressFn.store(press, std::memory_order_release);
        absFn.store(abs, std::memory_order_release);
        Say(std::string("ready on ") + build->name + ": Confirm " + ((caps & csp::CanConfirm) ? "on" : "off") + ", Back " + ((caps & csp::CanBack) ? "on" : "off"));
    }

    class ChapterSelectPlusNative : public RC::CppUserModBase
    {
    public:
        ChapterSelectPlusNative()
        {
            ModName = STR("Chapter Select Plus native helper");
            ModVersion = STR("0.1.0");
            ModDescription = STR("Confirm opens a chapter's steps page and Back returns to the chapters, for Chapter Select Plus");
            ModAuthors = STR("CaitGPT");
        }
        ~ChapterSelectPlusNative() override
        {
            // Put the game's key handler back (UE4SS unloading the mod). The ProcessEvent callbacks can't be removed
            // in UE4SS 3.0.1; with the pointers cleared they do nothing, but they live in this DLL.
            pressFn.store(nullptr); absFn.store(nullptr); backLive.store(false);
            if(keySlotAt && build) SwapSlot(keySlotAt, reinterpret_cast<uintptr_t>(&KeyDownHook), Code::At(build->keyDown));
        }
        void on_unreal_init() override
        {
            std::error_code ec;
            std::filesystem::remove(ModDir() / L"csp-native-trace.txt", ec);
            Trace(std::string("start: helper ") + Version);
            const bool checked = CheckGameGuarded();
            if(!checked) { build = nullptr; refusal = "reading the game's code faulted"; }
            if(!build) { Say("off: " + refusal + ". Chapter Select Plus works as without the helper (Y / Tab)."); Flush(); return; }
            Trace(std::string("start: code checks passed for ") + build->name);
            // UE4SS keeps ProcessEvent callbacks in a plain std::vector that the game thread walks on every
            // ProcessEvent; adding to it can move it under the game thread. Reserve room while it is empty, and add
            // ours once, now (Simulator Stages 1.3.0, Proton).
            for(auto* list : {&RC::Unreal::Hook::StaticStorage::ProcessEventPreCallbacks, &RC::Unreal::Hook::StaticStorage::ProcessEventPostCallbacks})
                if(list->empty() && list->capacity() < 256) list->reserve(256);
            Trace("start: callback lists hold " + std::to_string(RC::Unreal::Hook::StaticStorage::ProcessEventPreCallbacks.size())
                  + " / " + std::to_string(RC::Unreal::Hook::StaticStorage::ProcessEventPostCallbacks.size()) + ", room "
                  + std::to_string(RC::Unreal::Hook::StaticStorage::ProcessEventPreCallbacks.capacity()));
            RC::Unreal::Hook::RegisterProcessEventPreCallback([](RC::Unreal::UObject* object, RC::Unreal::UFunction* function, void* parms) {
                auto* press = pressFn.load(std::memory_order_acquire);
                if(!press || function != press) return;   // one compare per ProcessEvent until a Chapter Select press
                try { PressPre(object, parms); } catch(...) {}
            });
            RC::Unreal::Hook::RegisterProcessEventPostCallback([](RC::Unreal::UObject* object, RC::Unreal::UFunction* function, void* parms) {
                auto* press = pressFn.load(std::memory_order_acquire);
                if(press && function == press) { try { PressPost(object); } catch(...) {} return; }
                auto* abs = absFn.load(std::memory_order_acquire);
                if(abs && function == abs) { try { AbsPost(parms); } catch(...) {} }
            });
            Trace("start: callbacks registered; arming in " + std::to_string(ArmDelay) + " ms");
            armAt = GetTickCount64() + ArmDelay;
            Flush();
        }
        void on_update() override
        {
            if(!armed && armAt && GetTickCount64() >= armAt) {
                armed = true;
                Trace("arming");
                try { Arm(); } catch(...) { Say("off: arming failed (exception)"); }
            }
            Flush();
        }
    };
}
extern "C" __declspec(dllexport) RC::CppUserModBase* start_mod() { return new ChapterSelectPlusNative(); }
extern "C" __declspec(dllexport) void uninstall_mod(RC::CppUserModBase* mod) { delete mod; }
