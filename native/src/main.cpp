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
//   - the code search runs once, on UE4SS's thread, in on_unreal_init, under __try: sites.hpp finds everything the
//     helper relies on by name (the menu class, its natives, the address map's FReply::Handled) and checks its shape,
//     on any build of the game; when anything is not as expected the helper stays off, with the reason in the trace;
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
#include "sites.hpp"

namespace
{
    constexpr const char* Version = "0.3.0";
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

    // ---- guarded reads of game memory ----
    namespace Code
    {
        bool Byte(uintptr_t at, uint8_t& out) { __try { out = *reinterpret_cast<const volatile uint8_t*>(at); return true; } __except(1) { return false; } }
        bool Qword(uintptr_t at, uint64_t& out) { if(at < 0x10000) return false; __try { out = *reinterpret_cast<const volatile uint64_t*>(at); return true; } __except(1) { return false; } }
    }

    // ---- where the game's code is (sites.hpp: found by name on any build, no address table) ----
    constexpr uintptr_t KeyNameOffset = 0x18;    // FKeyEvent's key FName (FKeyEvent::GetKey, checked in sites.hpp)
    constexpr uintptr_t RepeatOffset = 0x0a;     // FInputEvent::bIsRepeat (the key handler reads it there)

    csp::Sites sites;                // filled by CheckGame when every check passed
    bool found = false;
    std::string buildName, refusal;  // the build (for the trace), and why the helper is off

    // Runs on UE4SS's thread in on_unreal_init. Reads code only (and the exe's header).
    void CheckGame()
    {
        const auto b = csp_addr::current_build();
        buildName = b == csp_addr::Build::Unknown ? "a build other than 1.005" : csp_addr::build_name(b);
        std::string why;
        found = csp::FindSites(sites, why);
        if(!found) refusal = "the game's Chapter Select code is not as expected (" + why + ")";
    }
    bool CheckGameGuarded() noexcept
    {
        __try { CheckGame(); return true; }
        __except(1) { return false; }
    }
    std::string SitesLine()
    {
        const auto r = [](uintptr_t a) { return Hex(csp_addr::rva_of(a)); };
        return "press thunk " + r(sites.pressThunk) + ", press " + r(sites.press) + ", state +" + Hex(sites.stateOffset)
            + ", vtable " + r(sites.vtable) + " slot " + std::to_string(sites.keySlot) + ", key handler " + r(sites.keyDown)
            + ", GetKey " + r(sites.getKey) + ", FReply::Handled " + r(sites.replyHandled) + ", Virtual_Back " + r(sites.virtualBack);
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
        const uintptr_t stateAt = reinterpret_cast<uintptr_t>(menu) + sites.stateOffset;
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
            SetStateIf(reinterpret_cast<uintptr_t>(menu) + sites.stateOffset, csp::MenuClosing, csp::MenuOpen);
        if(pressDepth == 1) swallowedMenu = nullptr;
        if(pressDepth > 0) --pressDepth;
    }

    // ---- whether Chapter Select is open (the menu command, 1.0.5) ----
    // Lua's own look (the core's cs_menu_open) is StaticFindObject on the menu's path, which in UE4SS 3.0.1 walks the
    // game's whole object table: 26-49 ms on the game thread every few seconds while Chapter Select is open, a hitch
    // players feel (a player, 2026-12-09). The game calls the menu's list callbacks (highlight, cell set-up, press)
    // and its key handler as it opens and is used; each notes the menu here. The answer reads that object's header
    // (guarded) and, while it is the same live menu, asks UWidget::IsVisible, as Lua's look did. Game thread only:
    // the ProcessEvent callbacks, the key handler and Abs_Int all run there.
    std::atomic<RC::Unreal::UFunction*> selectFn{nullptr}, setupFn{nullptr};
    std::atomic<bool> menuFind{false};   // published once the offsets and IsVisible are known
    RC::Unreal::UFunction* isVisibleFn = nullptr;
    int32_t isVisibleReturn = 0, isVisibleSize = 0;
    int32_t flagsAt = -1, indexAt = -1, classAt = -1, nameAt = -1;   // UObjectBase fields, from the default object
    csp::MenuSeen menuSeen;
    int32_t lastMenuAnswer = -1;
    int menuTraces = 0;
    bool ReadHeader(uintptr_t object, csp::MenuHeader& h)
    {
        if(object < 0x10000) return false;
        __try {
            h.vptr = *reinterpret_cast<const volatile uint64_t*>(object);
            h.flags = *reinterpret_cast<const volatile uint32_t*>(object + flagsAt);
            h.index = *reinterpret_cast<const volatile int32_t*>(object + indexAt);
            h.cls = *reinterpret_cast<const volatile uint64_t*>(object + classAt);
            h.name = *reinterpret_cast<const volatile uint64_t*>(object + nameAt);
            return true;
        } __except(1) { return false; }
    }
    // The game called the menu: keep it (a Chapter Select menu by its vtable, the class's own).
    void NoteMenu(RC::Unreal::UObject* menu)
    {
        if(!menu || indexAt < 0) return;
        const uintptr_t at = reinterpret_cast<uintptr_t>(menu);
        csp::MenuHeader h;
        if(!ReadHeader(at, h) || h.vptr != sites.vtable) return;
        const bool same = csp::SameLiveMenu(menuSeen, true, h) && menuSeen.object == at;
        menuSeen = {at, h};   // a new menu, or the same one again (its header read now)
        if(!same && menuTraces < 64) { ++menuTraces; Trace("menu seen: " + Hex(at) + " index " + std::to_string(h.index)); }
    }
    bool AskVisible(RC::Unreal::UObject* menu, bool& visible)
    {
        alignas(16) uint8_t parms[64]{};
        try { menu->ProcessEvent(isVisibleFn, parms); } catch(...) { return false; }
        visible = parms[isVisibleReturn] != 0;
        return true;
    }
    int32_t MenuNow()
    {
        if(!menuSeen.object) return csp::MenuUnknown;
        csp::MenuHeader now;
        const bool readOk = ReadHeader(menuSeen.object, now);
        const bool live = csp::SameLiveMenu(menuSeen, readOk, now);
        bool unreachable = false, visible = false;
        if(live) {
            auto* menu = reinterpret_cast<RC::Unreal::UObject*>(menuSeen.object);
            try { unreachable = menu->IsUnreachable(); } catch(...) { unreachable = true; }
            if(!unreachable && !AskVisible(menu, visible)) visible = false;
        }
        const int32_t answer = csp::MenuAnswerFor(true, live, unreachable, visible);
        // A menu once seen and now gone stays "gone" (never "unknown"), so Lua never falls back to its slow look; the
        // game's next call of a menu notes the new one.
        if(answer != lastMenuAnswer && menuTraces < 64) {
            ++menuTraces;
            Trace(std::string("menu: ") + (answer == csp::MenuShown ? "open" : live ? (unreachable ? "unreachable" : "hidden") : "gone"));
        }
        lastMenuAnswer = answer;
        return answer;
    }

    // ---- the channel: Abs_Int's ProcessEvent ----
    int firstRpcs = 0;
    void AbsPost(void* parms)
    {
        if(!parms) return;
        int32_t a = 0, reply = 0;
        if(!ReadInt(reinterpret_cast<uintptr_t>(parms) + absArgOffset, a) || (a & csp::TagMask) != csp::Tag) return;
        bool ours = false;
        // The menu's answer is worked out before the lock: it calls the game (IsVisible).
        const int32_t menuAnswer = ((a >> 20) & 0xF) == csp::Menu && menuFind.load(std::memory_order_acquire) ? MenuNow() : csp::MenuUnknown;
        {
            std::lock_guard<std::mutex> hold(stateLock);
            state.menuAnswer = menuAnswer;
            ours = state.Rpc(a, GetTickCount64(), reply);
        }
        if(!ours) return;
        WriteInt(reinterpret_cast<uintptr_t>(parms) + absReturnOffset, reply);
        const int cmd = (a >> 20) & 0xF;
        if(cmd != csp::Poll && cmd != csp::Set && cmd != csp::Menu && firstRpcs < 16) { ++firstRpcs; Trace("lua: command " + std::to_string(cmd) + " arg " + Hex(uintptr_t(a & 0xFFFFF)) + " -> " + Hex(uintptr_t(uint32_t(reply)))); }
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
            k.menuState = *reinterpret_cast<const volatile uint8_t*>(reinterpret_cast<uintptr_t>(menu) + sites.stateOffset);
            k.back = *reinterpret_cast<const volatile uint64_t*>(backGlobal);
            return true;
        } __except(1) { return false; }
    }
    std::atomic<int> firstBacks{0};
    void* KeyDownHook(void* menu, void* reply, const void* geometry, const void* keyEvent)
    {
        try {
            if(menuFind.load(std::memory_order_acquire)) NoteMenu(reinterpret_cast<RC::Unreal::UObject*>(menu));
            KeyRead k{};
            if(backLive.load(std::memory_order_acquire) && menu && keyEvent
               && ReadKey(menu, keyEvent, sites.virtualBack, k) && k.back != 0 && k.name == k.back) {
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
    // The menu command's parts: UObjectBase's field offsets (read from the menu's default object through UE4SS, and
    // checked against its raw bytes), the list callbacks that note the menu, and UWidget::IsVisible.
    bool ArmMenu(RC::Unreal::UObject* cdo, std::string& why)
    {
        using namespace RC::Unreal;
        uint64_t vptr = 0;
        if(!cdo || !Code::Qword(reinterpret_cast<uintptr_t>(cdo), vptr) || vptr != sites.vtable) { why = "the menu's default object is not as expected"; return false; }
        const uintptr_t base = reinterpret_cast<uintptr_t>(cdo);
        const auto off = [&](const void* field) { return int32_t(reinterpret_cast<uintptr_t>(field) - base); };
        // UObjectBase: ObjectFlags, InternalIndex, ClassPrivate, NamePrivate (8 bytes), OuterPrivate. UE4SS 3.0.1's
        // import library exports the name accessor under another signature, so the name is placed between the two
        // pointers around it.
        const int32_t flags = off(&cdo->GetObjectFlags()), cls = off(&cdo->GetClassPrivate()), outer = off(&cdo->GetOuterPrivate());
        const int32_t index = flags + 4, name = cls + 8;
        if(outer != cls + 16) { why = "UObject's header is not as expected (class +" + std::to_string(cls) + ", outer +" + std::to_string(outer) + ")"; return false; }
        int32_t rawIndex = -1; uint64_t rawClass = 0;
        if(flags < 8 || flags > 0x28 || cls < 8 || cls > 0x28 || name < 8 || name > 0x28 || cls == name || index == cls || index == name
           || !ReadInt(base + index, rawIndex) || rawIndex != cdo->GetInternalIndex()
           || !Code::Qword(base + cls, rawClass) || rawClass != reinterpret_cast<uint64_t>(cdo->GetClassPrivate())) {
            why = "UObject's header is not as expected (flags +" + std::to_string(flags) + ", class +" + std::to_string(cls) + ", name +" + std::to_string(name) + ")";
            return false;
        }
        auto* select = UObjectGlobals::StaticFindObject<UFunction*>(nullptr, nullptr, STR("/Script/EndGame.EndChapterSelectMenu:OnChapterListSelectedIndexChanged"));
        auto* setup = UObjectGlobals::StaticFindObject<UFunction*>(nullptr, nullptr, STR("/Script/EndGame.EndChapterSelectMenu:OnChapterListSetupItem"));
        auto* visible = UObjectGlobals::StaticFindObject<UFunction*>(nullptr, nullptr, STR("/Script/UMG.Widget:IsVisible"));
        if(!select || !setup) { why = "the menu's list callbacks not found"; return false; }
        if(!visible) { why = "UWidget:IsVisible not found"; return false; }
        int32_t ret = -1, found = 0;
        for(auto* field : visible->ForEachProperty()) {
            if(!field->HasAnyPropertyFlags(CPF_Parm)) continue;
            ++found;
            if(field->GetName() == STR("ReturnValue") && field->GetElementSize() == 1 && field->GetOffset_Internal() >= 0) ret = field->GetOffset_Internal();
        }
        const int32_t size = visible->GetPropertiesSize();
        if(found != 1 || ret < 0 || size < 1 || size > 64 || ret >= size) { why = "UWidget:IsVisible's parameters are not as expected"; return false; }
        flagsAt = flags; indexAt = index; classAt = cls; nameAt = name;
        isVisibleFn = visible; isVisibleReturn = ret; isVisibleSize = size;
        selectFn.store(select, std::memory_order_release);
        setupFn.store(setup, std::memory_order_release);
        menuFind.store(true, std::memory_order_release);
        Trace("menu check: header flags +" + std::to_string(flags) + ", index +" + std::to_string(index) + ", class +" + std::to_string(cls)
              + ", name +" + std::to_string(name) + "; IsVisible return +" + std::to_string(ret) + " of " + std::to_string(size));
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
                  + (func == sites.pressThunk ? " (the game's thunk)" : " (a hook in front of the game's thunk, e.g. a Lua RegisterHook)"));
        }
        else Say("Confirm stays vanilla: OnChapterListPressedItem " + why);
        // The vtable is the class's own: its default object's first qword must be it.
        auto* cdo = UObjectGlobals::StaticFindObject<UObject*>(nullptr, nullptr, STR("/Script/EndGame.Default__EndChapterSelectMenu"));
        uint64_t vptr = 0;
        if(cdo && Code::Qword(reinterpret_cast<uintptr_t>(cdo), vptr) && vptr == sites.vtable) {
            originalKeyDown = reinterpret_cast<KeyDownFn>(sites.keyDown);
            replyHandled = reinterpret_cast<HandledFn>(sites.replyHandled);
            keySlotAt = sites.vtable + uintptr_t(sites.keySlot) * 8;
            if(SwapSlot(keySlotAt, sites.keyDown, reinterpret_cast<uintptr_t>(&KeyDownHook))) {
                caps |= csp::CanBack;
                backLive.store(true, std::memory_order_release);
                Trace("key handler slot " + std::to_string(sites.keySlot) + " now ours");
            }
            else { keySlotAt = 0; Say("Back stays vanilla: the key handler's vtable slot could not be set"); }
        }
        else Say("Back stays vanilla: EndChapterSelectMenu's default object or vtable not as expected (vptr " + Hex(uintptr_t(vptr)) + ")");
        if(ArmMenu(cdo, why)) caps |= csp::CanMenu;
        else Say("Chapter Select's open check stays in Lua: " + why);
        {
            std::lock_guard<std::mutex> hold(stateLock);
            state.caps = caps;
        }
        if(caps & csp::CanConfirm) pressFn.store(press, std::memory_order_release);
        absFn.store(abs, std::memory_order_release);
        Say(std::string("ready on ") + buildName + ": Confirm " + ((caps & csp::CanConfirm) ? "on" : "off") + ", Back " + ((caps & csp::CanBack) ? "on" : "off")
            + ", open check " + ((caps & csp::CanMenu) ? "on" : "off"));
    }

    class ChapterSelectPlusNative : public RC::CppUserModBase
    {
    public:
        ChapterSelectPlusNative()
        {
            ModName = STR("Chapter Select Plus native helper");
            ModVersion = STR("0.3.0");
            ModDescription = STR("Confirm opens a chapter's steps page, Back returns to the chapters, and Chapter Select's open check, for Chapter Select Plus");
            ModAuthors = STR("CaitGPT");
        }
        ~ChapterSelectPlusNative() override
        {
            // Put the game's key handler back (UE4SS unloading the mod). The ProcessEvent callbacks can't be removed
            // in UE4SS 3.0.1; with the pointers cleared they do nothing, but they live in this DLL.
            pressFn.store(nullptr); absFn.store(nullptr); backLive.store(false);
            if(keySlotAt && found) SwapSlot(keySlotAt, reinterpret_cast<uintptr_t>(&KeyDownHook), sites.keyDown);
        }
        void on_unreal_init() override
        {
            std::error_code ec;
            std::filesystem::remove(ModDir() / L"csp-native-trace.txt", ec);
            Trace(std::string("start: helper ") + Version);
            const bool checked = CheckGameGuarded();
            if(!checked) { found = false; refusal = "reading the game's code faulted"; }
            if(!found) { Say("off: " + refusal + ". Chapter Select Plus works as without the helper (Y / Tab)."); Flush(); return; }
            Trace("start: code found (" + buildName + "): " + SitesLine());
            // UE4SS keeps ProcessEvent callbacks in a plain std::vector that the game thread walks on every
            // ProcessEvent; adding to it can move it under the game thread. Reserve room while it is empty, and add
            // ours once, now (Simulator Stages 1.3.0, Proton).
            for(auto* list : {&RC::Unreal::Hook::StaticStorage::ProcessEventPreCallbacks, &RC::Unreal::Hook::StaticStorage::ProcessEventPostCallbacks})
                if(list->empty() && list->capacity() < 256) list->reserve(256);
            Trace("start: callback lists hold " + std::to_string(RC::Unreal::Hook::StaticStorage::ProcessEventPreCallbacks.size())
                  + " / " + std::to_string(RC::Unreal::Hook::StaticStorage::ProcessEventPostCallbacks.size()) + ", room "
                  + std::to_string(RC::Unreal::Hook::StaticStorage::ProcessEventPreCallbacks.capacity()));
            RC::Unreal::Hook::RegisterProcessEventPreCallback([](RC::Unreal::UObject* object, RC::Unreal::UFunction* function, void* parms) {
                // Three compares per ProcessEvent, until one is the menu's.
                auto* press = pressFn.load(std::memory_order_acquire);
                if(press && function == press) {
                    try { if(menuFind.load(std::memory_order_acquire)) NoteMenu(object); PressPre(object, parms); } catch(...) {}
                    return;
                }
                if(function == selectFn.load(std::memory_order_acquire) || function == setupFn.load(std::memory_order_acquire)) {
                    if(function && menuFind.load(std::memory_order_acquire)) { try { NoteMenu(object); } catch(...) {} }
                }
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
