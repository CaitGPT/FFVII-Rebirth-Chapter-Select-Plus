-- The game's own choice window (UEndMenuAPI.ShowMessageWindow) and pausing. Game thread only.
-- A subset of Simulator Upgrade's ui_window.lua (same authors), which found in the game that:
--   * the window takes keyboard and pad natively, but doesn't close on B or Esc: B is read through the game's system
--     input (UEndSystemAPI.IsInputKeyDown), because the player controller reads nothing while the window is open;
--   * naming a member an object lacks breaks the Lua state, so only members the header dump shows are used.
local M = {}

local MENU_API = "/Script/EndGame.Default__EndMenuAPI"
local BATTLE_API = "/Script/EndGame.Default__EndBattleAPI"
local SYSTEM_API = "/Script/EndGame.Default__EndSystemAPI"
local STATICS = "/Script/Engine.Default__GameplayStatics"
M.PAUSE_MENU_FLAG = 2 -- EEndMenuMessageWindowFlags.PauseMenu

local function safe(f, ...)
    local ok, a, b = pcall(f, ...)
    if ok then return a, b end
    return nil
end

local function valid(o) return o ~= nil and safe(function() return o:IsValid() end) == true end
M.valid = valid

local cdos = {}
local function cdo(path)
    local o = cdos[path]
    if not valid(o) then o = StaticFindObject(path); cdos[path] = o end
    return valid(o) and o or nil
end

function M.leader()
    local b = cdo(BATTLE_API)
    local l = b and safe(function() return b:GetPartyLeader() end)
    return valid(l) and l or nil
end

function M.paused()
    local s, leader = cdo(STATICS), M.leader()
    return s ~= nil and leader ~= nil and safe(function() return s:IsGamePaused(leader) end) == true
end

function M.pause(on)
    local s, leader = cdo(STATICS), M.leader()
    if not (s and leader) then return false end
    return safe(function() s:SetGamePaused(leader, on); return true end) == true
end

function M.show(body, options)
    local menu, leader = cdo(MENU_API), M.leader()
    if not (menu and leader) then return nil, "no menu API or party leader" end
    local w = safe(function() return menu:ShowMessageWindow(leader, body, options, M.PAUSE_MENU_FLAG) end)
    if not valid(w) then return nil, "ShowMessageWindow returned nothing" end
    return w
end

-- true when closed (or gone), false while open.
function M.closed(w)
    if not valid(w) then return true end
    local menu = cdo(MENU_API)
    local c = menu and safe(function() return menu:IsMessageWindowClosed(w) end)
    return c ~= false
end

function M.selected(w)
    local menu = cdo(MENU_API)
    local i = menu and valid(w) and safe(function() return menu:GetMessageWindowSelectedIndex(w) end)
    return type(i) == "number" and i or nil
end

function M.hide(w)
    local menu = cdo(MENU_API)
    if menu and valid(w) then safe(function() menu:HideMessageWindow(w) end) end
end

local fkeys = {}
function M.system_keys_down(names)
    local down = {}
    local sys = cdo(SYSTEM_API)
    if not sys then return down end
    for _, name in ipairs(names) do
        local key = fkeys[name]
        if not key then key = {KeyName = FName(name)}; fkeys[name] = key end
        if safe(function() return sys:IsInputKeyDown(key) end) == true then down[name] = true end
    end
    return down
end

function M.now() return os.clock() end

return M
