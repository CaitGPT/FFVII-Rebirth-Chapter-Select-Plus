-- Chapter Select Plus: in the vanilla Chapter Select, highlight a chapter and press the expand button to see the
-- story steps inside it; the chosen step starts through the Story Steps core (StoryStepsCore, shipped alongside),
-- by the game's own location jump. Confirm on a chapter stays vanilla. F8 at a chapter's start offers the same list
-- in the field (the core's teleport jump).
local MOD_DIR = (debug.getinfo(1, "S").source:match("^@(.*[\\/])[Ss]cripts[\\/]")) or ""
package.path = MOD_DIR .. "Scripts\\?.lua;" .. MOD_DIR .. "..\\StoryStepsCore\\Scripts\\?.lua;" .. package.path

local VERSION = "0.2.0"
local CORE_MIN = "0.2.0"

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

-- settings.txt: key=value lines.
--   show_candidates=1   offer steps not yet checked in the game (development)
--   expand_keys=...     the expand button: key names, comma separated (default: pad Y and keyboard F)
local settings = {}
for line in ((read(MOD_DIR .. "settings.txt") or "") .. "\n"):gmatch("(.-)\r?\n") do
    local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
    if k then settings[k] = v end
end
local EXPAND_KEYS = {}
for k in (settings.expand_keys or "Gamepad_FaceButton_Top,F"):gmatch("[^,%s]+") do EXPAND_KEYS[#EXPAND_KEYS + 1] = k end

local ok_api, api = pcall(require, "storysteps.api")
if not ok_api then log("Story Steps core not found (StoryStepsCore): " .. tostring(api)); return end
local core, why, extra = api.open{log = function(m) log("core: " .. m) end, min_version = CORE_MIN}
if not core then log("Story Steps core unavailable: " .. tostring(why) .. " " .. tostring(extra)); return end

local steps = require("csp.steps").parse(read(MOD_DIR .. "steps.tsv") or "", {show_candidates = settings.show_candidates == "1"})
local starts = {}
for _, c in pairs(core.catalogue.chapters) do starts[c.chapter_no] = c.sort end
local browse = require("csp.browse").new()
local game = require("csp.window")
local menu = require("csp.menu").new({game = game, core = core, steps = steps, log = log})
log(string.format("version %s, core %s, %d steps offered%s, expand keys %s", VERSION, api.VERSION, steps.count,
    settings.show_candidates == "1" and " (candidates shown: development)" or "", table.concat(EXPAND_KEYS, ",")))

-- The vanilla Chapter Select's list: the highlighted chapter, cells being drawn, and presses.
local MENU = "/Script/EndGame.EndChapterSelectMenu:"
local hooked = pcall(RegisterHook, MENU .. "OnChapterListSelectedIndexChanged", function(_, cell)
    browse:on_highlight(cell and cell:get())
end)
pcall(RegisterHook, MENU .. "OnChapterListSetupItem", function(_, _, cell) browse:on_setup(cell and cell:get()) end)
pcall(RegisterHook, MENU .. "OnChapterListPressedItem", function(_, cell)
    local n = cell and cell:get()
    -- A chapter pressed while one of our steps waits on Chapter Select's questions: the player chose otherwise.
    if n and n < browse.VANILLA_ROWS then menu:cancel_waiting_jump() end
end)
if not hooked then log("Chapter Select hooks unavailable: the step list opens with F8 at a chapter's start only") end

-- F8: the list in the field, standing at a chapter's start.
local requested = false
pcall(RegisterKeyBind, Key.F8, function() requested = true end)

local function read_state()
    local g = core.game
    return {progress = g.progress(), ready = not g.paused() and g.field_control() and g.pawn() ~= nil}
end

-- 50 ms while the step menu or Chapter Select is open (a quick tap lasts ~100 ms), 200 ms otherwise.
local last_idle, last_menu_check, chapter_select_open = 0, 0, false
LoopAsync(50, function()
    local now = game.now()
    if not menu:is_open() and not requested and not browse.active and now - last_idle < 0.2 then return false end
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
            if browse.active then
                if now - last_menu_check >= 0.5 or browse.need_hide then
                    last_menu_check = now
                    chapter_select_open = core.game.cs_menu_open() == true
                end
                if browse.need_hide and chapter_select_open then
                    browse.need_hide = false
                    local total, shown = core:hide_location_rows()
                    log("chapter select\tlocation rows hidden: " .. tostring(total) .. " -> " .. tostring(shown))
                end
                local down = next(game.system_keys_down(EXPAND_KEYS)) ~= nil
                local n = browse:tick(chapter_select_open, down)
                if n then
                    log("expand\tchapter " .. n)
                    menu:open(n, {location = true, cell = n - 1})
                end
            end
        end)
        if not ok then log("tick error: " .. tostring(err)) end
    end)
    return false
end)
