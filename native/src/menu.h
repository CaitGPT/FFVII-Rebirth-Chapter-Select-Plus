// Chapter Select Plus's own C++ part: the Lua module "csp.native" (used by csp/window.lua and main.lua only).
#pragma once
#include <lua.h>

namespace csp {
bool FindCode();                // in the mod's `search`; without it only Y / Tab open and close the steps page
void Register(lua_State* L);    // in `ready`, before any script runs
}  // namespace csp
