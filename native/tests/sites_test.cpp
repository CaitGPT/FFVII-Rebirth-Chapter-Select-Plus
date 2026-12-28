// The helper's site search (src/sites.hpp) on exe files, offline: sites_test.exe <ff7rebirth_.exe> [more exes].
// Each exe is mapped as the loader would map it (tests/image.h); nothing runs in a game. On the two 1.005 copies the
// answer must equal the addresses the 1.0.x helper carried (checked byte for byte then, and in game); on any other
// build the search must succeed and is printed. Exit code: number of failures.
#include <windows.h>

#include <cstdio>
#include <string>

#include "../src/sites.hpp"
#include "image.h"

namespace
{
    // The 1.0.2 helper's table (RVAs; it wrote them at the preferred base 0x140000000), keyed by the PE link stamp.
    struct Oracle { uint32_t stamp; const char* name; uint32_t thunk, call, press, vtable, slot, keyDown, getKey, handled, back; };
    constexpr Oracle Oracles[] = {
        {0x6A176A26, "epic-1.005", 0x3c19294, 0x3c193cb, 0x354b66c, 0x65aecc8, 118, 0x3548b0c, 0x0dd819c, 0x0dd8bb4, 0x907f4e0},
        {0x6A16CED2, "steam-1.005", 0x3c19248, 0x3c1937f, 0x354b5dc, 0x65ae818, 118, 0x3548a7c, 0x0dd819c, 0x0dd8bb4, 0x907f4e0},
    };
    uint32_t Stamp(const uint8_t* base)
    {
        const auto* dos = reinterpret_cast<const IMAGE_DOS_HEADER*>(base);
        return reinterpret_cast<const IMAGE_NT_HEADERS64*>(base + dos->e_lfanew)->FileHeader.TimeDateStamp;
    }
}

int main(int argc, char** argv)
{
    background_priority();
    int failures = 0;
    for(int i = 1; i < argc; ++i) {
        const std::wstring path(argv[i], argv[i] + std::strlen(argv[i]));
        Image img;
        if(!map_exe(path.c_str(), img)) { std::printf("FAIL %s: cannot map\n", argv[i]); ++failures; continue; }
        rebirth_addr::bind_module(reinterpret_cast<uintptr_t>(img.base));
        csp::Sites s;
        std::string why;
        const bool ok = csp::FindSites(s, why);
        const auto r = [](uintptr_t a) { return rebirth_addr::rva_of(a); };
        const uint32_t stamp = Stamp(img.base);
        const Oracle* o = nullptr;
        for(const auto& c : Oracles) if(c.stamp == stamp) o = &c;
        std::printf("%s (stamp %08X%s%s)\n", argv[i], stamp, o ? ", " : "", o ? o->name : "");
        if(!ok) { std::printf("  FAIL: %s\n", why.c_str()); ++failures; continue; }
        std::printf("  thunk %#x call %#x press %#x state +%#x | vtable %#x slot %d keyDown %#x | GetKey %#x Handled %#x Virtual_Back %#x\n",
                    r(s.pressThunk), r(s.pressCall), r(s.press), s.stateOffset, r(s.vtable), s.keySlot, r(s.keyDown),
                    r(s.getKey), r(s.replyHandled), r(s.virtualBack));
        if(o) {
            const bool same = r(s.pressThunk) == o->thunk && r(s.pressCall) == o->call && r(s.press) == o->press
                && r(s.vtable) == o->vtable && uint32_t(s.keySlot) == o->slot && r(s.keyDown) == o->keyDown
                && r(s.getKey) == o->getKey && r(s.replyHandled) == o->handled && r(s.virtualBack) == o->back
                && s.stateOffset == 0x3c8;
            std::printf("  %s: the 1.0.2 table for %s\n", same ? "same as" : "FAIL: differs from", o->name);
            if(!same) ++failures;
        }
    }
    std::printf("%d failure(s)\n", failures);
    return failures;
}
