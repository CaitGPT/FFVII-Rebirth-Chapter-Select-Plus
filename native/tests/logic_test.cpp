// Offline tests for the helper's decisions (src/logic.hpp): no game, no UE4SS.
//   cmake -S native -B <dir> -DCSP_LOGIC_TESTS_ONLY=ON && cmake --build <dir> --config Release && <dir>/Release/logic_test.exe
// The command and reply numbers are spelled out as literals here and in tests/lua/csp_test.lua, so the two sides
// can't drift apart unnoticed.
#include "../src/logic.hpp"
#include <cstdio>

static int failures = 0;
#define CHECK(cond) do { if(!(cond)) { std::printf("FAIL line %d: %s\n", __LINE__, #cond); ++failures; } } while(0)

using csp::State;
using Confirm = csp::State::Confirm;
using csp::KeyAction;

static int32_t Call(State& s, int32_t a, uint64_t now)
{
    int32_t reply = a;   // Abs_Int's own answer for a positive A
    s.Rpc(a, now, reply);
    return reply;
}
static State Ready(uint64_t now, uint32_t flags, uint32_t caps = csp::CanConfirm | csp::CanBack)
{
    State s;
    s.caps = caps;
    Call(s, 0x43100002, now);           // hello, protocol 2
    Call(s, 0x43203FFE, now);           // mask: every chapter but Chapter 1
    Call(s, 0x43300000 | int32_t(flags), now);
    return s;
}

int main()
{
    // The literal encodings.
    CHECK(csp::Encode(csp::Hello, 2) == 0x43100002);
    CHECK(csp::Encode(csp::Poll, 0) == 0x43400000);
    CHECK(csp::Answer(csp::Hello, 0x203) == 0x48100203);

    {   // hello: version and capabilities; a wrong version gets capabilities 0 and nothing works
        State s; s.caps = 3;
        CHECK(Call(s, 0x43100002, 10) == 0x48100203);
        CHECK(s.helloed);
        State t; t.caps = 3;
        CHECK(Call(t, 0x43100001, 10) == 0x48100200);   // protocol 1: refused
        CHECK(!t.helloed);
        CHECK(Call(t, 0x43203FFE, 10) == 0x482FFFFF);   // mask before a good hello: refused
        State none;                                     // checks failed: caps 0
        CHECK(Call(none, 0x43100002, 10) == 0x48100200);
    }
    {   // not ours: untouched
        State s; s.caps = 3;
        int32_t reply = 5;
        CHECK(!s.Rpc(5, 0, reply) && reply == 5);
        CHECK(!s.Rpc(0x43F00000, 0, reply));          // unknown command
        CHECK(!s.Rpc(-0x43100002, 0, reply));
    }
    {   // Confirm on a chapter with steps: swallowed once, Lua polls it, then set clears the settling
        State s = Ready(1000, csp::WantConfirm);
        CHECK(s.mask == 0x3FFE);
        CHECK(s.OnConfirm(0, csp::MenuOpen, 1100) == Confirm::Pass);     // Chapter 1: not in the mask
        CHECK(s.OnConfirm(14, csp::MenuOpen, 1100) == Confirm::Pass);    // a location row
        CHECK(s.OnConfirm(-1, csp::MenuOpen, 1100) == Confirm::Pass);
        CHECK(s.OnConfirm(1, csp::MenuClosing, 1100) == Confirm::Pass);  // a menu already closing
        CHECK(s.OnConfirm(1, csp::MenuOpen, 1100) == Confirm::Signal);
        s.Commit(Confirm::Signal, 1, 1100);
        CHECK(s.OnConfirm(2, csp::MenuOpen, 1120) == Confirm::Drop);     // a second press before Lua acted
        CHECK(Call(s, 0x43400000, 1150) == 0x48400101);                  // poll: confirm on cell 1
        CHECK(Call(s, 0x43400000, 1200) == 0x48400000);                  // nothing more
        CHECK(Call(s, 0x43300003, 1210) == 0x48300003);                  // set: Confirm | Page
        CHECK(s.OnConfirm(3, csp::MenuOpen, 1250) == Confirm::Pass);     // on the steps page: vanilla (the step's prompts)
    }
    {   // Steps (protocol 2): on the page, Confirm on a step cell is swallowed and reported as a step event; cell 0
        // (the chapter's own start) stays vanilla; a press Lua makes itself after set without Steps passes
        State s = Ready(1000, csp::WantConfirm | csp::PageShowing | csp::SwallowSteps);
        CHECK(s.flags == 7);
        CHECK(s.OnConfirm(0, csp::MenuOpen, 1100) == Confirm::Pass);
        CHECK(s.OnConfirm(17, csp::MenuOpen, 1100) == Confirm::Signal);
        s.Commit(Confirm::Signal, 17, 1100);
        CHECK(s.OnConfirm(5, csp::MenuOpen, 1120) == Confirm::Drop);     // nothing reaches the game until Lua acts
        CHECK(Call(s, 0x43400000, 1150) == 0x48400411);                  // poll: step cell 17
        CHECK(Call(s, 0x43300003, 1160) == 0x48300003);                  // set: Confirm | Page, no Steps
        CHECK(s.OnConfirm(237, csp::MenuOpen, 1170) == Confirm::Pass);   // Lua's own press of the step's row
        CHECK(Call(s, 0x43300007, 1180) == 0x48300007);
        CHECK(s.OnConfirm(300, csp::MenuOpen, 1190) == Confirm::Pass);   // past a byte: not a page cell
        State v = Ready(1000, csp::WantConfirm | csp::PageShowing);      // Steps off: the page's presses stay vanilla
        CHECK(v.OnConfirm(3, csp::MenuOpen, 1100) == Confirm::Pass);
    }
    {   // Confirm off, or Lua silent for the lease: vanilla
        State s = Ready(1000, 0);
        CHECK(s.OnConfirm(1, csp::MenuOpen, 1100) == Confirm::Pass);
        State t = Ready(1000, csp::WantConfirm);
        CHECK(t.OnConfirm(1, csp::MenuOpen, 1000 + csp::LeaseMs - 1) == Confirm::Signal);
        CHECK(t.OnConfirm(1, csp::MenuOpen, 1000 + csp::LeaseMs) == Confirm::Pass);
        t.settling = true;                                               // even a settling swallow lapses with the lease
        CHECK(t.OnConfirm(1, csp::MenuOpen, 1000 + csp::LeaseMs) == Confirm::Pass);
        State u = Ready(1000, csp::WantConfirm, csp::CanBack);           // the press checks failed
        CHECK(u.OnConfirm(1, csp::MenuOpen, 1100) == Confirm::Pass);
    }
    {   // Back on the steps page: swallowed, its repeats too; then vanilla on the chapters
        State s = Ready(1000, csp::WantConfirm | csp::PageShowing);
        CHECK(s.OnBack(true, csp::MenuOpen, 1100) == KeyAction::Original);  // a repeat of a key not ours
        CHECK(s.OnBack(false, csp::MenuOpen, 1100) == KeyAction::HandledAndSignal);
        CHECK(s.OnBack(true, csp::MenuOpen, 1150) == KeyAction::Handled);   // still held
        CHECK(s.OnBack(false, csp::MenuOpen, 1160) == KeyAction::Handled);  // pressed again before Lua acted: dropped
        CHECK(Call(s, 0x43400000, 1170) == 0x48400200);                     // poll: back
        CHECK(Call(s, 0x43300001, 1180) == 0x48300001);                     // set: Confirm (page gone)
        CHECK(s.OnBack(false, csp::MenuOpen, 1300) == KeyAction::Original); // on the chapters: leaves Chapter Select
        CHECK(s.OnBack(true, csp::MenuOpen, 1320) == KeyAction::Original);
    }
    {   // Back while closing, without the capability, or with Lua silent: vanilla
        State s = Ready(1000, csp::PageShowing);
        CHECK(s.OnBack(false, csp::MenuClosing, 1100) == KeyAction::Original);
        CHECK(s.OnBack(false, csp::MenuOpen, 1000 + csp::LeaseMs) == KeyAction::Original);
        State t = Ready(1000, csp::PageShowing, csp::CanConfirm);
        CHECK(t.OnBack(false, csp::MenuOpen, 1100) == KeyAction::Original);
    }
    {   // events: in order, stale ones dropped, a new hello clears everything
        State s = Ready(1000, csp::WantConfirm);
        s.Push(0x105, 1000); s.Push(0x200, 1010);
        CHECK(Call(s, 0x43400000, 1020) == 0x48400105);
        CHECK(Call(s, 0x43400000, 1030) == 0x48400200);
        s.Push(0x106, 1000);
        CHECK(Call(s, 0x43400000, 1000 + csp::EventMaxAgeMs + 1) == 0x48400000);
        s.Push(0x107, 5000); s.settling = true;
        CHECK(Call(s, 0x43100002, 5001) == 0x48100203);
        CHECK(s.count == 0 && !s.settling && s.flags == 0 && !s.Fresh(5002));
        for(int i = 0; i < 10; ++i) s.Push(0x100 + i, 6000);                 // full: the oldest go
        CHECK(Call(s, 0x43300000, 6001) == 0x48300000);
        CHECK(Call(s, 0x43400000, 6002) == 0x48400102);
    }
    {   // menu (1.0.5): only with CanMenu and after hello; the answer main.cpp worked out goes back as it is
        State s; s.caps = csp::CanConfirm | csp::CanBack | csp::CanMenu;
        CHECK(Call(s, 0x43500000, 10) == 0x485FFFFF);              // before hello: NoHello
        CHECK(Call(s, 0x43100002, 10) == 0x48100207);              // hello reports CanMenu
        s.menuAnswer = csp::MenuShown;  CHECK(Call(s, 0x43500000, 20) == 0x48500001);
        s.menuAnswer = csp::MenuGone;   CHECK(Call(s, 0x43500000, 30) == 0x48500002);
        s.menuAnswer = csp::MenuUnknown; CHECK(Call(s, 0x43500000, 40) == 0x48500000);
        State old; old.caps = csp::CanConfirm | csp::CanBack;     // a helper whose menu check didn't arm
        Call(old, 0x43100002, 10);
        old.menuAnswer = csp::MenuShown; CHECK(Call(old, 0x43500000, 20) == 0x485FFFFF);
        // the menu command doesn't renew the lease
        CHECK(!s.Fresh(5000));
    }
    {   // the same live menu: every header field must match and the object not be destroyed
        csp::MenuSeen seen{0x1000, {0xAA, 0xC1, 0x77, 42, 0}};
        csp::MenuHeader h = seen.header;
        CHECK(csp::SameLiveMenu(seen, true, h));
        CHECK(!csp::SameLiveMenu(seen, false, h));                 // the read faulted (memory gone)
        CHECK(!csp::SameLiveMenu(csp::MenuSeen{}, true, h));       // nothing seen
        auto with = [&](auto f) { csp::MenuHeader x = seen.header; f(x); return csp::SameLiveMenu(seen, true, x); };
        CHECK(!with([](csp::MenuHeader& x) { x.vptr = 0xBB; }));    // freed: the allocator's data over the vtable
        CHECK(!with([](csp::MenuHeader& x) { x.index = 43; }));     // another object here
        CHECK(!with([](csp::MenuHeader& x) { x.cls = 0xC2; }));
        CHECK(!with([](csp::MenuHeader& x) { x.name = 0x78; }));
        CHECK(!with([](csp::MenuHeader& x) { x.flags = csp::BeginDestroyed; }));
        CHECK(!with([](csp::MenuHeader& x) { x.flags = csp::FinishDestroyed; }));
        CHECK(with([](csp::MenuHeader& x) { x.flags = 0x1; }));    // other flags: still the menu
        CHECK(csp::MenuAnswerFor(false, false, false, false) == csp::MenuUnknown);
        CHECK(csp::MenuAnswerFor(true, false, false, true) == csp::MenuGone);
        CHECK(csp::MenuAnswerFor(true, true, true, true) == csp::MenuGone);
        CHECK(csp::MenuAnswerFor(true, true, false, false) == csp::MenuGone);
        CHECK(csp::MenuAnswerFor(true, true, false, true) == csp::MenuShown);
    }
    std::printf(failures ? "%d failure(s)\n" : "all passed\n", failures);
    return failures ? 1 : 0;
}
