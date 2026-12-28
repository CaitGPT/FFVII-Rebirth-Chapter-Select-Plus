// Chapter Select Plus: the mod's DLL. Its Lua (Scripts/main.lua) runs in the Rebirth mod base's Lua host; the Story Steps core's Lua lies in
// ..\StoryStepsCore, its C++ part is compiled in here.
#include "menu.h"
#include <rb.h>
#include <rb_lua.h>
#include <storysteps_native.h>

static bool Search()
{
    csp::FindCode();            // each part does without its code when it isn't there, and says so
    storysteps::FindCode();
    return true;
}
static bool Ready()
{
    // settings.txt is the player's: taken over from the UE4SS version, else made from settings-default.txt
    const std::wstring mine = rb::ModFolder() + L"\\settings.txt", old = rb::OldFolder("ChapterSelectPlus");
    if (old.empty() || !rb::CopyOnce(old + L"\\settings.txt", mine)) rb::CopyOnce(rb::ModFolder() + L"\\settings-default.txt", mine);
    return rb::lua::Start({.open = [](lua_State* L) { storysteps::Register(L); csp::Register(L); }});
}
RB_START({.id = "ChapterSelectPlus", .name = "Chapter Select Plus", .version = CSP_VERSION, .old_folders = {"ChapterSelectPlus", "StoryStepsCore"},
          .search = Search, .ready = Ready})
