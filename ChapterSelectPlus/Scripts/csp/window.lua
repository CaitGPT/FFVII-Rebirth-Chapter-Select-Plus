-- The game's own choice window (UEndMenuAPI.ShowMessageWindow), pausing, pad keys and texts, over the DLL's functions
-- (native/src/menu.cpp). The window takes keyboard and pad natively, but doesn't close on B or Esc: menu.lua does that.
local native = require("csp.native")
local M = {paused = native.paused, pause = native.pause, show = native.show, closed = native.closed, selected = native.selected,
    hide = native.hide}

-- The pad's keys only: while a menu has the focus the game reads no keyboard key (2026-11-26).
function M.system_keys_down(names)
    local down = {}
    for _, name in ipairs(names) do
        if native.is_down(name) then down[name] = true end
    end
    return down
end

-- The game's text for a key ("$..."), or nil. GetString echoes a key it doesn't know (and a key without its "$").
function M.text(key)
    if type(key) ~= "string" or key == "" then return nil end
    local text = native.text(key)
    if not text or text == "" or text == key or text == key:gsub("^%$", "") then return nil end
    return text
end

function M.now() return os.clock() end

return M
