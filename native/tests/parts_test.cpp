// Runs in no game: opens the two C++ modules in a real Lua and calls every function they offer. Without a game each must answer nil or false,
// never an error or a crash.
#include "menu.h"
#include <lua.hpp>
#include <storysteps_native.h>
#include <cstdio>

int main()
{
    lua_State* L = luaL_newstate();
    luaL_openlibs(L);
    storysteps::Register(L);
    csp::Register(L);
    const char* script = R"lua(
        local called, failed = 0, 0
        for _, module in ipairs({"storysteps.native", "csp.native"}) do
            local names = {}
            for name in pairs(require(module)) do names[#names + 1] = name end
            table.sort(names)
            for _, name in ipairs(names) do
                local f = require(module)[name]
                if type(f) == "function" then
                    for _, args in ipairs({{}, {1, 2, 3}, {"$x", {"a", "b"}}, {true, "x"}}) do
                        -- watch and on_menu take a table or a function, once
                        if name ~= "watch" then
                            local ok, answer = pcall(f, table.unpack(args))
                            called = called + 1
                            if not ok or (answer and name ~= "closed" and name ~= "loading_screens" and name ~= "presize_menus" and name ~= "party"
                                    and name ~= "share" and name ~= "shared") then
                                failed = failed + 1
                                print("FAIL " .. module .. "." .. name .. ": " .. tostring(answer))
                            end
                        end
                    end
                end
            end
        end
        local list, back = require("csp.native").watch({})
        if list or back then failed = failed + 1; print("FAIL watch says it is in place") end
        print(called .. " calls, " .. failed .. " failure(s)")
        return failed)lua";
    if (luaL_dostring(L, script) != LUA_OK) { std::printf("FAIL %s\n", lua_tostring(L, -1)); return 1; }
    const int failed = int(lua_tointeger(L, -1));
    lua_close(L);
    return failed;
}
