// Where the helper's game code is, found at start-up on any build of the game, by name: no address is written here.
// Plain C++ over the address map library (the Rebirth mod base's copy), so tests/sites_test.cpp runs
// the same code on exe files offline. It reads the exe image only (code and .rdata) and writes nothing.
//
//   1. The class by the name it registers, EndChapterSelectMenu: its vtable (from its constructor) and its natives
//      table, where OnChapterListPressedItem's exec thunk is.
//   2. The press: the thunk ends with P_FINISH, (menu, CellIndex) into rcx/edx and one call, the press. The press is
//      `cmp byte [rcx+S], 2; je ret; call <the keep-progress prompt>; ret`: with the state byte S at 2 it does nothing.
//      S is read from that cmp.
//   3. The key handler (NativeOnKeyDown): the one slot of the class's vtable whose function starts as the handler does,
//      calls FKeyEvent::GetKey and compares the key with a global FName (Virtual_Back), tests the same state byte S for
//      1, and calls FReply::Handled (the map's ue.FReply.Handled). Its slot moves between builds (117 before 1.005, 118
//      on 1.005: one more UObject virtual), so it is searched for.
//   4. FKeyEvent::GetKey: the key FName is the qword at event+0x18 (the helper reads it there).
// Every pattern is at most 16 bytes; call and rip displacements are left open.
#pragma once
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string>
#include "rebirth_addr.h"

namespace csp
{
    struct Sites
    {
        uintptr_t pressThunk = 0, pressCall = 0, press = 0;   // addresses in the running (or mapped) image
        uintptr_t vtable = 0, keyDown = 0, getKey = 0, replyHandled = 0, virtualBack = 0;
        int keySlot = -1;
        uint32_t stateOffset = 0;                              // the menu's state byte (1 open, 2 closing)
    };

    namespace detail
    {
        inline bool Read(uintptr_t at, void* out, size_t n)
        {
            if(!rebirth_addr::rva_of(at) || !rebirth_addr::rva_of(at + n - 1)) return false;
            std::memcpy(out, reinterpret_cast<const void*>(at), n);
            return true;
        }
        inline uintptr_t Rel32(uintptr_t insn, int dispAt, int length)
        {
            int32_t d = 0;
            return Read(insn + dispAt, &d, 4) ? insn + length + d : 0;
        }
        inline std::string Hex(uintptr_t v)
        {
            char b[32];
            std::snprintf(b, sizeof b, "0x%llx", static_cast<unsigned long long>(v));
            return b;
        }
        // Every place in [from, from + span) where the pattern matches.
        inline int FindIn(uintptr_t from, size_t span, const char* pattern, uintptr_t& first)
        {
            int n = 0;
            for(size_t i = 0; i < span; ++i)
                if(rebirth_addr::pattern_at(from + i, pattern) && n++ == 0) first = from + i;
            return n;
        }
        // The handler's whole body is about 0x119 bytes; it is searched up to this far.
        constexpr size_t KeyDownSpan = 0x140;
        inline bool IsKeyDown(uintptr_t fn, uint32_t stateOffset, uintptr_t handled, Sites& s)
        {
            // prologue: mov rax, rsp; save rbx, rbp, rsi, rdi; push r14
            if(!rebirth_addr::pattern_at(fn, "48 8B C4 48 89 58 08 48 89 68 10 48 89 70 18 48")) return false;
            // GetKey(event, &key) and at once: mov r8, [rip+Virtual_Back]; cmp [rax], r8; jne
            uintptr_t at = 0;
            if(FindIn(fn, 0x60, "E8 ?? ?? ?? ?? 4C 8B 05 ?? ?? ?? ?? 4C 39 00 75", at) != 1) return false;
            const uintptr_t getKey = Rel32(at, 1, 5), back = Rel32(at + 5, 3, 7);
            // cmp byte [rdi or rbx + S], 1; jne
            char stateTest[64];
            std::snprintf(stateTest, sizeof stateTest, "80 B8&F8 %02X %02X %02X %02X 01 0F 85", stateOffset & 0xFF,
                          (stateOffset >> 8) & 0xFF, (stateOffset >> 16) & 0xFF, stateOffset >> 24);
            uintptr_t ignored = 0;
            if(FindIn(fn, KeyDownSpan, stateTest, ignored) != 1) return false;
            // calls FReply::Handled
            bool callsHandled = false;
            for(size_t i = 0; i + 5 <= KeyDownSpan && !callsHandled; ++i) {
                uint8_t op = 0;
                callsHandled = Read(fn + i, &op, 1) && op == 0xE8 && Rel32(fn + i, 1, 5) == handled;
            }
            if(!callsHandled) return false;
            s.keyDown = fn; s.getKey = getKey; s.virtualBack = back;
            return true;
        }
    }

    // Fills s, or says why not. Code reads only; safe to call before the engine has started.
    inline bool FindSites(Sites& s, std::string& why)
    {
        using namespace detail;
        s = Sites{};
        const auto cls = rebirth_addr::class_sites("EndChapterSelectMenu");
        if(!cls) { why = std::string("class EndChapterSelectMenu: ") + rebirth_addr::status_name(cls.status) + " (" + cls.detail + ")"; return false; }
        if(!cls.vtable) { why = "EndChapterSelectMenu's vtable not found in its constructor"; return false; }
        const auto thunk = rebirth_addr::native(cls, "OnChapterListPressedItem");
        if(!thunk) { why = std::string("OnChapterListPressedItem's exec thunk: ") + thunk.detail; return false; }
        s.vtable = cls.vtable;
        s.pressThunk = thunk.exec;

        // 2. the press: mov rcx, rsi; mov edx, [rsp+CellIndex]; setne dil; add [rbx+0x20], rdi (P_FINISH); call press;
        // then only the thunk's epilogue (restore rbx and rsi, free the frame, pop rdi, ret): nothing after the press.
        // The first such call from the thunk's start is the thunk's own (the window can reach into the next function).
        uintptr_t tail = 0;
        if(!FindIn(s.pressThunk, 0x200, "48 8B CE 8B 54 24 ?? 40 0F 95 C7 48 01 7B 20 E8", tail)) { why = "press thunk: no call of the press shape"; return false; }
        s.pressCall = tail + 15;
        if(!rebirth_addr::pattern_at(s.pressCall + 5, "48 8B 5C 24 ?? 48 8B 74 24 ?? 48 83 C4 ?? 5F C3")) { why = "press thunk: more code after the press"; return false; }
        s.press = Rel32(s.pressCall, 1, 5);
        if(!rebirth_addr::pattern_at(s.press, "B8 28 00 00 00 E8 ?? ?? ?? ?? 48 2B E0 80 B9")
           || !rebirth_addr::pattern_at(s.press + 0x0D, "80 B9 ?? ?? 00 00 02 74 05 E8 ?? ?? ?? ?? 48 83")
           || !rebirth_addr::pattern_at(s.press + 0x1B, "48 83 C4 28 C3")) { why = "press at " + Hex(s.press) + ": not the shape expected"; return false; }
        if(!Read(s.press + 0x0F, &s.stateOffset, 4) || s.stateOffset < 0x30 || s.stateOffset > 0x1000) { why = "press: state offset"; return false; }

        // 3. the key handler: its vtable slot
        const auto handled = rebirth_addr::resolve("ue.FReply.Handled");
        if(!handled) { why = std::string("ue.FReply.Handled: ") + rebirth_addr::status_name(handled.status) + " (" + handled.detail + ")"; return false; }
        s.replyHandled = handled.address;
        if(!rebirth_addr::pattern_at(s.replyHandled, "33 C0 C6 01 01 48 89 41 08 48 89 41 10 88 41 20")) { why = "FReply::Handled: not the leaf expected"; return false; }
        int found = 0;
        for(int slot = 0; slot < 400; ++slot) {
            uint64_t fn = 0;
            if(!Read(s.vtable + uintptr_t(slot) * 8, &fn, 8) || !rebirth_addr::rva_of(uintptr_t(fn))) break;   // past the vtable
            Sites probe = s;
            if(IsKeyDown(uintptr_t(fn), s.stateOffset, s.replyHandled, probe)) {
                if(found++ == 0) { s.keyDown = probe.keyDown; s.getKey = probe.getKey; s.virtualBack = probe.virtualBack; s.keySlot = slot; }
                else if(uintptr_t(fn) != s.keyDown) { why = "two vtable slots look like the key handler"; return false; }
            }
        }
        if(!s.keyDown) { why = "no slot of EndChapterSelectMenu's vtable holds the key handler"; return false; }

        // 4. GetKey copies the key: FName from event+0x18, details from +0x20 and +0x28
        if(!rebirth_addr::pattern_at(s.getKey, "48 8B 41 18 48 89 02 48 8B 41 20 48 89 42 08 48")) { why = "FKeyEvent::GetKey at " + Hex(s.getKey) + ": not the copy expected"; return false; }
        if(!rebirth_addr::rva_of(s.virtualBack)) { why = "Virtual_Back global outside the image"; return false; }
        return true;
    }
}
