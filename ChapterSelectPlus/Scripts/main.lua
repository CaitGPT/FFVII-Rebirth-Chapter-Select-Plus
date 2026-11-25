-- Chapter Select Plus: after the vanilla Chapter Select has started a chapter, offers the story steps inside it and
-- starts the chosen one through the Story Steps core (StoryStepsCore, shipped alongside).
local MOD_DIR = (debug.getinfo(1, "S").source:match("^@(.*[\\/])[Ss]cripts[\\/]")) or ""
package.path = MOD_DIR .. "Scripts\\?.lua;" .. MOD_DIR .. "..\\StoryStepsCore\\Scripts\\?.lua;" .. package.path

local VERSION = "0.1.0"
local CORE_MIN = "0.1.6"

local function log(msg)
    local f = io.open(MOD_DIR .. "csp-log.txt", "a")
    if f then f:write(os.date("!%Y-%m-%dT%H:%M:%SZ "), msg, "\n"); f:close() end
    print("[ChapterSelectPlus] " .. msg .. "\n")
end

local function read(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local t = f:read("a"); f:close()
    return t
end

-- settings.txt: key=value lines. show_candidates=1 offers steps not yet checked in the game (development).
local settings = {}
for line in ((read(MOD_DIR .. "settings.txt") or "") .. "\n"):gmatch("(.-)\r?\n") do
    local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
    if k then settings[k] = v end
end

local ok_api, api = pcall(require, "storysteps.api")
if not ok_api then log("Story Steps core not found (StoryStepsCore): " .. tostring(api)); return end
local core, why, extra = api.open{log = function(m) log("core: " .. m) end, min_version = CORE_MIN}
if not core then log("Story Steps core unavailable: " .. tostring(why) .. " " .. tostring(extra)); return end

local steps = require("csp.steps").parse(read(MOD_DIR .. "steps.tsv") or "", {show_candidates = settings.show_candidates == "1"})
local starts = {}
for _, c in pairs(core.catalogue.chapters) do starts[c.chapter_no] = c.sort end
local trigger = require("csp.trigger").new(function(n) return starts[n] end)
local game = require("csp.window")
local menu = require("csp.menu").new({game = game, core = core, steps = steps, log = log})
log(string.format("version %s, core %s, %d steps offered%s", VERSION, api.VERSION, steps.count,
    settings.show_candidates == "1" and " (candidates shown: development)" or ""))

-- The vanilla Chapter Select's chapter pick.
local hooked = pcall(RegisterHook, "/Script/EndGame.EndChapterSelectMenu:OnChapterListPressedItem", function(_, cell)
    local n = cell and cell:get()
    trigger:on_pressed(n, game.now())
    log("chapter select\tcell " .. tostring(n))
end)
if not hooked then log("chapter select hook unavailable: the list opens with F8 only") end

-- F8: open the list again while standing at a chapter's start.
local requested = false
pcall(RegisterKeyBind, Key.F8, function() requested = true end)

local function read_state()
    local g = core.game
    return {progress = g.progress(), ready = not g.paused() and g.field_control() and g.pawn() ~= nil}
end

-- 50 ms while the step menu is open (a quick tap of B lasts ~100 ms), 200 ms otherwise.
local last_trigger_check, last_idle = 0, 0
LoopAsync(50, function()
    local now = game.now()
    if not menu:is_open() and not requested and now - last_idle < 0.2 then return false end
    last_idle = now
    ExecuteInGameThread(function()
        local ok, err = pcall(function()
            local now = game.now()
            if menu:is_open() then menu:tick(now); return end
            if requested then
                requested = false
                local s = read_state()
                for n, start in pairs(starts) do
                    if s.progress == start then menu:open(n); return end
                end
                log("F8\tnot at a chapter start (progress " .. tostring(s.progress) .. ")")
                return
            end
            if trigger.pending and now - last_trigger_check >= 1 then
                last_trigger_check = now
                local n = trigger:tick(now, read_state())
                if n then menu:open(n) end
            end
        end)
        if not ok then log("tick error: " .. tostring(err)) end
    end)
    return false
end)
