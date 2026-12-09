// Chapter Select Plus native helper: the decisions, as plain C++ with no game or UE4SS types, so they can be tested
// offline (native/tests/logic_test.cpp). main.cpp feeds it what it reads from the game and does what it says.
//
// The channel to CSP's Lua (csp/native.lua speaks the other side). Lua calls KismetMathLibrary.Abs_Int(A) on the
// game thread with a tagged A; the helper sees that ProcessEvent and, after the call, overwrites its ReturnValue with
// its reply. Without the helper the call returns A itself, which Lua reads as "no helper".
//   A     = 0x43000000 | cmd << 20 | arg   (arg < 2^20; 0x43 = 'C')
//   reply = 0x48000000 | cmd << 20 | value (0x48 = 'H')
//   1 hello  arg: Lua's protocol version   value: Proto << 8 | capabilities (0 if the versions differ)
//   2 mask   arg: chapters with a steps page (bit 0 = Chapter 1)       value: the mask kept (0xFFFFF: say hello first)
//   3 set    arg: Confirm (1: CSP wants Confirm on a chapter) | Page (2: the steps page is showing)
//                | Steps (4: swallow Confirm on the page's step cells, 1 and on)   value: flags kept
//   4 poll   arg: 0                         value: 0, or 0x100 | cell (a Confirm on that chapter cell was swallowed),
//                                           or 0x200 (a Back on the steps page was swallowed),
//                                           or 0x400 | cell (a Confirm on that step cell was swallowed: Lua checks the
//                                           step and presses its row itself, so a step the check refuses never reaches
//                                           the game's prompts; 2026-11-30, the owner's test)
//   5 menu   arg: 0                         value: 0 (no Chapter Select menu seen yet: Lua looks itself), 1 (the menu
//                                           last seen is alive and visible: Chapter Select is open), 2 (it is gone,
//                                           being destroyed, or hidden: closed). Only with CanMenu (hello). Lua's own
//                                           look walks the game's object table, 26-49 ms on the game thread every few
//                                           seconds (felt as a hitch); this one reads one object's header and asks
//                                           IsVisible, microseconds (1.0.5).
// After a swallow, further presses are dropped (never handed to vanilla) until Lua's next set, which Lua sends
// after every event. set and poll renew a lease: the helper swallows nothing unless Lua spoke in the last LeaseMs, so a Lua state that
// stopped (an error, a reload) leaves the game as vanilla within 1.5 s.
#pragma once
#include <cstdint>

namespace csp
{
    constexpr int32_t Tag = 0x43000000, TagMask = int32_t(0xFF000000), Reply = 0x48000000;
    constexpr int32_t Proto = 2;   // 2: the Steps flag and the step event
    enum Command { Hello = 1, Mask = 2, Set = 3, Poll = 4, Menu = 5 };
    enum Flags : uint32_t { WantConfirm = 1, PageShowing = 2, SwallowSteps = 4 };
    enum Capabilities : uint32_t { CanConfirm = 1, CanBack = 2, CanMenu = 4 };
    constexpr int32_t NoHello = 0xFFFFF;
    constexpr int32_t ConfirmEvent = 0x100, BackEvent = 0x200, StepEvent = 0x400;
    constexpr int32_t MaxStepCells = 0xFF;   // the cell rides in the event's low byte
    constexpr uint64_t LeaseMs = 1500, EventMaxAgeMs = 2000;
    constexpr int Chapters = 14;
    // The menu's state byte (UEndUserWidget +0x3c8): 1 open, 2 closing (bytes checked in main.cpp).
    constexpr int MenuOpen = 1, MenuClosing = 2;
    // The menu command's answers.
    enum MenuAnswer : int32_t { MenuUnknown = 0, MenuShown = 1, MenuGone = 2 };
    constexpr uint32_t BeginDestroyed = 0x8000, FinishDestroyed = 0x10000;   // EObjectFlags

    // The Chapter Select menu the game last called (its list callbacks or key handler): its address and the header it
    // had then. The object may since have been destroyed and its memory freed or reused, so it is never used until
    // the header read now (guarded) matches: the class's vtable, InternalIndex, class and name. Freed memory fails
    // that (the allocator writes its own data over the vtable; a destroyed object's vtable is UObject's); memory
    // reused by another Chapter Select menu at the same index and name is a live menu, which is what is asked.
    struct MenuHeader { uint64_t vptr = 0, cls = 0, name = 0; int32_t index = -1; uint32_t flags = 0; };
    struct MenuSeen { uint64_t object = 0; MenuHeader header; };
    inline bool SameLiveMenu(const MenuSeen& seen, bool readOk, const MenuHeader& now)
    {
        return seen.object != 0 && readOk && now.vptr == seen.header.vptr && now.cls == seen.header.cls
            && now.name == seen.header.name && now.index == seen.header.index
            && (now.flags & (BeginDestroyed | FinishDestroyed)) == 0;
    }
    // The answer: nothing seen yet; gone (not the same live object, or the game has marked it unreachable); or by its
    // visibility (UWidget::IsVisible, asked only of a live menu).
    inline int32_t MenuAnswerFor(bool seen, bool live, bool unreachable, bool visible)
    {
        if(!seen) return MenuUnknown;
        if(!live || unreachable) return MenuGone;
        return visible ? MenuShown : MenuGone;
    }

    constexpr int32_t Encode(int cmd, int32_t arg) { return Tag | (cmd << 20) | (arg & 0xFFFFF); }
    constexpr int32_t Answer(int cmd, int32_t value) { return Reply | (cmd << 20) | (value & 0xFFFFF); }

    enum class KeyAction { Original, Handled, HandledAndSignal };

    struct State
    {
        uint32_t caps = 0;           // what the start-up checks proved (main.cpp)
        bool helloed = false;
        uint32_t flags = 0, mask = 0;
        uint64_t luaAt = 0;          // last set or poll
        bool holdingBack = false;    // a swallowed Back is still held: its key repeats are swallowed too
        bool settling = false;       // a press was swallowed and Lua hasn't sent set since: further presses are dropped
        struct Event { int32_t code; uint64_t at; };
        Event queue[8]{};
        int head = 0, count = 0;
        uint64_t swallowedConfirms = 0, swallowedBacks = 0;
        int32_t menuAnswer = MenuUnknown;   // set by main.cpp just before a menu command is answered

        bool Fresh(uint64_t now) const { return luaAt != 0 && now >= luaAt && now - luaAt < LeaseMs; }
        void Push(int32_t code, uint64_t now)
        {
            if(count == 8) { head = (head + 1) % 8; --count; }   // full: drop the oldest
            queue[(head + count) % 8] = {code, now};
            ++count;
        }
        int32_t Pop(uint64_t now)
        {
            while(count > 0) {
                const Event e = queue[head];
                head = (head + 1) % 8;
                --count;
                if(now >= e.at && now - e.at <= EventMaxAgeMs) return e.code;   // stale events are dropped
            }
            return 0;
        }

        // A ProcessEvent of Abs_Int returned a; true (and reply) when a was one of ours.
        bool Rpc(int32_t a, uint64_t now, int32_t& reply)
        {
            if((a & TagMask) != Tag) return false;
            const int cmd = (a >> 20) & 0xF;
            const int32_t arg = a & 0xFFFFF;
            switch(cmd) {
            case Hello:
                helloed = arg == Proto && caps != 0;
                flags = 0; mask = 0; luaAt = 0; head = count = 0; holdingBack = settling = false;   // a new Lua state
                reply = Answer(Hello, (Proto << 8) | (helloed ? int32_t(caps) : 0));
                return true;
            case Mask:
                if(helloed) mask = uint32_t(arg) & ((1u << Chapters) - 1);
                reply = Answer(Mask, helloed ? int32_t(mask) : NoHello);
                return true;
            case Set:
                if(helloed) { flags = uint32_t(arg) & 7; luaAt = now; settling = false; }
                reply = Answer(Set, helloed ? int32_t(flags) : NoHello);
                return true;
            case Poll:
                if(helloed) luaAt = now;
                reply = Answer(Poll, helloed ? Pop(now) : NoHello);
                return true;
            case Menu:
                reply = Answer(Menu, helloed && (caps & CanMenu) ? menuAnswer : NoHello);
                return true;
            default:
                return false;   // not a command: leave Abs_Int's own answer
            }
        }

        // OnChapterListPressedItem(cell) is about to run on a menu whose state byte reads menuState. Pass: let it
        // run. Drop or Signal: swallow it (main.cpp makes that one call see a closing menu, then calls Commit); Signal
        // also tells Lua: open that chapter's steps page, or (on the page) check that step and press it. Drop: a
        // second press before Lua acted on the first. Cell 0 on the page, the chapter's own start, stays vanilla.
        enum class Confirm { Pass, Drop, Signal };
        Confirm OnConfirm(int32_t cell, int menuState, uint64_t now) const
        {
            if(!helloed || !(caps & CanConfirm) || !Fresh(now) || menuState != MenuOpen) return Confirm::Pass;
            if(settling) return Confirm::Drop;   // never vanilla in between: Lua is about to change the page
            if(flags & PageShowing) {
                if(!(flags & SwallowSteps) || cell < 1 || cell > MaxStepCells) return Confirm::Pass;
                return Confirm::Signal;
            }
            if(!(flags & WantConfirm)) return Confirm::Pass;
            if(cell < 0 || cell >= Chapters || !(mask & (1u << cell))) return Confirm::Pass;
            return Confirm::Signal;
        }
        // The swallow happened (the state byte was written).
        void Commit(Confirm c, int32_t cell, uint64_t now)
        {
            if(c != Confirm::Signal) return;
            Push(((flags & PageShowing) ? StepEvent : ConfirmEvent) | (cell & 0xFF), now);
            settling = true;
            ++swallowedConfirms;
        }

        // The Chapter Select menu got Virtual_Back (pad B; the game turns Esc into it). repeat: a key repeat.
        KeyAction OnBack(bool repeat, int menuState, uint64_t now)
        {
            if(repeat) return holdingBack ? KeyAction::Handled : KeyAction::Original;
            holdingBack = false;
            if(!helloed || !(caps & CanBack) || !Fresh(now) || menuState != MenuOpen) return KeyAction::Original;
            if(settling) { holdingBack = true; return KeyAction::Handled; }
            if(!(flags & PageShowing)) return KeyAction::Original;   // on the chapters: vanilla leaves Chapter Select
            Push(BackEvent, now);
            settling = true;
            holdingBack = true;
            ++swallowedBacks;
            return KeyAction::HandledAndSignal;
        }
    };
}
