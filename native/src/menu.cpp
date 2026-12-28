// See menu.h. The Chapter Select menu's four events go to Lua, which decides (csp/presses.lua); the rest is the game's message window,
// pausing, the pad's keys and texts. Everything runs on the game's thread.
#include "menu.h"
#include "sites.hpp"
#include <lauxlib.h>
#include <rb.h>

namespace csp {
namespace {

using rb::Call;
using rb::Object;

std::wstring TextAt(lua_State* L, int i)
{
    size_t size = 0;
    const char* text = lua_type(L, i) == LUA_TSTRING ? lua_tolstring(L, i, &size) : nullptr;
    return text ? rb::Wide({text, size}) : std::wstring();
}
int Yes(lua_State* L, bool value) { lua_pushboolean(L, value); return 1; }
bool Answer(Call& c) { return c.Run() && c["ReturnValue"].Get<bool>(); }

// ---- The menu's events ----
Sites sites;
bool found = false;
lua_State* lua = nullptr;       // the main thread of the mod's Lua
int events = LUA_NOREF;         // the table of functions Lua gave
bool log_keys = false;

struct Reply { bool yes = false, number = false; int32_t value = 0; };
// events[what](a, b): true, a number, or nothing
Reply Ask(const char* what, int32_t a, int b)   // b: -1 for nil
{
    Reply reply;
    const int top = lua_gettop(lua);
    if (!lua_checkstack(lua, 5)) return reply;
    lua_rawgeti(lua, LUA_REGISTRYINDEX, events);
    lua_pushstring(lua, what);
    lua_rawget(lua, -2);
    lua_pushinteger(lua, a);
    if (b < 0) lua_pushnil(lua);
    else lua_pushinteger(lua, b);
    if (lua_pcall(lua, 2, 1, 0) != LUA_OK) {
        const char* why = lua_tostring(lua, -1);
        rb::Log("error in %s: %s", what, why ? why : "?");
    }
    else if (lua_isinteger(lua, -1)) reply = {false, true, int32_t(lua_tointeger(lua, -1))};
    else reply.yes = lua_toboolean(lua, -1) != 0;
    lua_settop(lua, top);
    return reply;
}
int StateOf(Object menu)   // the menu's state byte: 1 open, 2 closing; -1 when the code search failed
{
    uint8_t state = 0;
    return found && rb::Read(menu + sites.stateOffset, &state) ? state : -1;
}
// On the steps page the count of manuscripts to collect, which the game draws on each row, belongs to no step.
void HideCount(Object row)
{
    Call parent(rb::Get(row, "Icon_SkillPointAdd").AsObject(), "GetParent");
    const Object box = parent.Run() ? parent["ReturnValue"].AsObject() : nullptr;
    if (!box) return;
    Call c(box, "SetVisibility");
    c.Set("InVisibility", uint8_t(2)).Run();   // Hidden
}

// The menu's key handler, UEndChapterSelectMenu::NativeOnKeyDown: Back (pad B; the game turns Esc into it) closes the menu there.
using KeyDownFn = void* (*)(void* menu, void* reply, const void* geometry, const uint8_t* key);
KeyDownFn game_key_down = nullptr;
void* OnKeyDown(void* menu, void* reply, const void* geometry, const uint8_t* key)
{
    rb::Name name, back;
    uint8_t repeat = 0;
    if (rb::OnGameThread() && rb::Read(key + 0x18, &name) && rb::Read(key + 0x0A, &repeat)) {   // FKeyEvent's key, FInputEvent's bIsRepeat
        if (log_keys && !repeat) rb::Log("key\t%s reached the menu", rb::NameText(name).c_str());
        if (rb::Read(reinterpret_cast<void*>(sites.virtualBack), &back) && back && name == back &&
            Ask("back", repeat != 0, StateOf(static_cast<Object>(menu))).yes)
            return reinterpret_cast<void* (*)(void*)>(sites.replyHandled)(reply);
    }
    return game_key_down(menu, reply, geometry, key);
}

// watch{setup = fn(cell), highlight = fn(cell), press = fn(cell, state), back = fn(repeat, state)}, once. setup, highlight and press answer
// with another cell, or press with true for "not this press"; back with true for "handled". Returns whether the list's events are ours,
// and whether Back is.
int Watch(lua_State* L)
{
    if (events != LUA_NOREF || !lua_istable(L, 1)) return luaL_error(L, "watch: once, with a table");
    lua_rawgeti(L, LUA_REGISTRYINDEX, LUA_RIDX_MAINTHREAD);
    lua = lua_tothread(L, -1);
    lua_pushvalue(L, 1);
    events = luaL_ref(L, LUA_REGISTRYINDEX);
    const auto on = [](const char* function, const char* what) {
        return rb::HookFunction(rb::Find(L"/Script/EndGame.EndChapterSelectMenu:" + rb::Wide(function)), [what](rb::Event& e) {
            const rb::Field cell = e["CellIndex"];
            if (!cell) return;
            const Reply reply = Ask(what, cell.Get<int32_t>(), StateOf(e.self));
            if (reply.yes) e.skip = true;
            else if (reply.number) cell.Set(reply.value);
            if (reply.number && what[0] == 's')   // a row of the steps page: once the game has filled it
                rb::NextFrame([row = rb::Handle(e["ItemWidget"].AsObject())] { if (const Object o = row.Get()) HideCount(o); });
        });
    };
    bool list = on("OnChapterListSetupItem", "setup");
    list &= on("OnChapterListSelectedIndexChanged", "highlight");
    list &= on("OnChapterListPressedItem", "press");
    void* table = nullptr;
    const Object made_from = rb::DefaultOf(rb::FindClass("EndChapterSelectMenu"));
    const bool back = found && rb::Read(made_from, &table) && uintptr_t(table) == sites.vtable &&
        rb::SwapPointer("Chapter Select's keys", static_cast<void**>(table) + sites.keySlot, reinterpret_cast<const void*>(&OnKeyDown),
                        reinterpret_cast<void**>(&game_key_down));
    if (found && !back) rb::Log("Chapter Select's class at %p has its functions at %p, not at %p", static_cast<void*>(made_from), table, reinterpret_cast<void*>(sites.vtable));
    lua_pushboolean(L, list);
    lua_pushboolean(L, back);
    return 2;
}
int LogKeys(lua_State* L) { log_keys = lua_toboolean(L, 1) != 0; return 0; }

// ---- The game's choice window and pausing ----
Object MenuApi() { return rb::Find(L"/Script/EndGame.Default__EndMenuAPI"); }
Object Statics() { return rb::Find(L"/Script/Engine.Default__GameplayStatics"); }
Object Leader()
{
    Call c(rb::Find(L"/Script/EndGame.Default__EndBattleAPI"), "GetPartyLeader");
    return c.Run() ? c["ReturnValue"].AsObject() : nullptr;
}
int Paused(lua_State* L)
{
    const Object leader = Leader();
    Call c(Statics(), "IsGamePaused");
    c.Set("WorldContextObject", leader);
    return Yes(L, leader && Answer(c));
}
int Pause(lua_State* L)
{
    const Object leader = Leader();
    if (!leader) return Yes(L, false);
    Call c(Statics(), "SetGamePaused");
    c.Set("WorldContextObject", leader).Set("bPaused", lua_toboolean(L, 1) != 0);
    return Yes(L, c.Run());
}
rb::Handle window;              // one at a time; Lua knows it by its number
lua_Integer window_number = 0;
Object Window(lua_State* L) { return lua_tointegerx(L, 1, nullptr) == window_number ? window.Get() : nullptr; }
int Show(lua_State* L)          // show(body, {option, ...}): its number, or nil and why
{
    const auto no = [L](const std::string& why) { lua_pushnil(L); lua_pushlstring(L, why.data(), why.size()); return 2; };
    const Object leader = Leader();
    if (!leader) return no("no party leader");
    std::vector<std::wstring> options;
    if (lua_istable(L, 2))
        for (lua_Integer i = 1, n = lua_Integer(lua_rawlen(L, 2)); i <= n; ++i) { lua_rawgeti(L, 2, i); options.push_back(TextAt(L, -1)); lua_pop(L, 1); }
    Call c(MenuApi(), "ShowMessageWindow");
    c.Set("WorldContextObject", leader).Set("TextId", TextAt(L, 1)).SetList("OptionTextIds", options);
    if (const rb::Field flags = c["Flags"]; flags.property && flags.property->size == 4) c.Set("Flags", int32_t(2));   // PauseMenu: also while paused
    else c.Set("Flags", uint8_t(2));
    if (!c.Run()) return no(c.Error());
    window = rb::Handle(c["ReturnValue"].AsObject());
    if (!window) return no("the game made no window");
    lua_pushinteger(L, ++window_number);
    return 1;
}
int Closed(lua_State* L)        // closed(number): also when it is gone
{
    const Object w = Window(L);
    if (!w) return Yes(L, true);
    Call c(MenuApi(), "IsMessageWindowClosed");
    c.Set("Widget", w);
    return Yes(L, !c.Run() || c["ReturnValue"].Get<bool>());
}
int Selected(lua_State* L)
{
    const Object w = Window(L);
    if (!w) return 0;
    Call c(MenuApi(), "GetMessageWindowSelectedIndex");
    if (!c.Set("Widget", w).Run()) return 0;
    lua_pushinteger(L, c["ReturnValue"].Get<int32_t>());
    return 1;
}
int Hide(lua_State* L)
{
    const Object w = Window(L);
    Call c(MenuApi(), "HideMessageWindow");
    return Yes(L, w && c.Set("Widget", w).Run());
}

// ---- Keys and texts ----
int IsDown(lua_State* L)        // is_down("Gamepad_FaceButton_Top"): the game's own reading. In a menu it knows the pad only
{
    Call c(rb::Find(L"/Script/EndGame.Default__EndSystemAPI"), "IsInputKeyDown");
    return Yes(L, c["Key"]["KeyName"].SetText(TextAt(L, 1)) && Answer(c));
}
int Text(lua_State* L)          // text("$key"): what the game answers, which for an unknown key is the key
{
    Call c(MenuApi(), "GetString");
    if (!c.Set("TextId", TextAt(L, 1)).Run()) return 0;
    const std::string text = rb::Utf8(c["ReturnValue"].GetText());
    lua_pushlstring(L, text.data(), text.size());
    return 1;
}

const luaL_Reg functions[] = {{"watch", Watch}, {"log_keys", LogKeys}, {"paused", Paused}, {"pause", Pause}, {"show", Show}, {"closed", Closed},
    {"selected", Selected}, {"hide", Hide}, {"is_down", IsDown}, {"text", Text}, {nullptr, nullptr}};
int Open(lua_State* L) { luaL_newlib(L, functions); return 1; }

}  // namespace

bool FindCode()
{
    std::string why;
    found = FindSites(sites, why);
    // The search reads a copy of the game's code: its answers are places in the copy, and the running game's are as far from its start.
    const uintptr_t game = reinterpret_cast<uintptr_t>(GetModuleHandleW(nullptr));
    for (uintptr_t* at : {&sites.vtable, &sites.keyDown, &sites.getKey, &sites.replyHandled, &sites.virtualBack})
        if (found) *at = game + rebirth_addr::rva_of(*at);
    if (!found) rb::Log("Chapter Select's code is not as expected (%s): only Y / Tab open and close the steps page", why.c_str());
    return found;
}
void Register(lua_State* L)
{
    luaL_getsubtable(L, LUA_REGISTRYINDEX, LUA_PRELOAD_TABLE);
    lua_pushcfunction(L, Open);
    lua_setfield(L, -2, "csp.native");
    lua_pop(L, 1);
}

}  // namespace csp
