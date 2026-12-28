-- Chapter Select Plus: in the vanilla Chapter Select, Confirm on a chapter (or the expand button: pad Y, keyboard Tab)
-- makes the same list show that chapter's story steps by their official names, with each step's summary and picture in
-- the right-hand panel (the game draws them from the pak's step rows; csp/steps_page.lua). Confirm on a step asks
-- Chapter Select's usual questions and the game's own location jump starts it; the Story Steps core (StoryStepsCore,
-- shipped alongside) then applies the step. Back or the expand button returns to the chapters.
local MOD_DIR = debug.getinfo(1, "S").source:match("^@(.*[\\/])[Ss]cripts[\\/]") or ""
package.path = package.path .. ";" .. MOD_DIR .. "..\\StoryStepsCore\\Scripts\\?.lua"

local VERSION = "1.1.0"
local CORE_MIN = "0.4.0"
local function log(msg) print(msg) end

local function read(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local t = f:read("a"); f:close()
    return t
end

-- settings.txt: key=value lines.
--   show_candidates=1   offer steps not yet checked in the game (development)
--   expand_keys=...     the expand button: key names, comma separated (default: pad Y and keyboard Tab;
--                       F and Enter confirm in Chapter Select, seen 2026-11-26)
--   debug=1             log the highlighted chapter, the expand key, and Chapter Select's keys, opening and closing
--   native=0            Confirm on a chapter and Back stay vanilla (Y / Tab as always)
--   field_list=1        F8 at a chapter's start opens a step list in the field (development; the older teleport jump)
--   language=auto       the messages' language: auto (the game's text language), en or ja
local settings = {}
for line in ((read(MOD_DIR .. "settings.txt") or "") .. "\n"):gmatch("(.-)\r?\n") do
    local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
    if k then settings[k] = v end
end
local DEBUG = settings.debug == "1"
local EXPAND_KEYS = {}
for k in (settings.expand_keys or "Gamepad_FaceButton_Top,Tab"):gmatch("[^,%s]+") do EXPAND_KEYS[#EXPAND_KEYS + 1] = k end

local ok_api, api = pcall(require, "storysteps.api")
if not ok_api then log("Story Steps core not found (StoryStepsCore): " .. tostring(api)); return end
local function core_log(m) log("core: " .. m) end
local core, why, extra = api.open{log = core_log, min_version = CORE_MIN}
if not core then log("Story Steps core unavailable: " .. tostring(why) .. " " .. tostring(extra)); return end
require("storysteps.running").start{log = core_log}
local core_tick = require("storysteps.game").tick

local steps = require("csp.steps").parse(read(MOD_DIR .. "steps.tsv") or "", {show_candidates = settings.show_candidates == "1"})
local game = require("csp.window")
local model_module = require("csp.model")
-- The messages follow the game's text language (Options > Language Text & Audio), asked of the game on first use;
-- English is shown exactly as written (game_lang.lua).
model_module.use(require("game_lang").new({words = model_module.WORDS, force = settings.language, lookup = game.text, log = log}))
local browse = require("csp.browse").new()
local page_module = require("csp.steps_page")
local page = page_module.new()
local menu = require("csp.menu").new({game = game, core = core, steps = steps, log = log})
log(string.format("version %s, core %s, %d steps offered%s, expand keys %s", VERSION, api.VERSION, steps.count,
    settings.show_candidates == "1" and " (candidates shown: development)" or "", table.concat(EXPAND_KEYS, ",")))

-- A chapter's steps open only once the player holds all of its Hard manuscripts (csp/manuscripts.lua; owner,
-- 2026-11-30). Until then Confirm stays vanilla; Y / Tab says why.
local manuscripts = require("csp.manuscripts").parse(read(MOD_DIR .. "manuscripts.tsv") or "")
local item_count = require("storysteps.native").item_count
local function missing(n) return manuscripts:missing(n, function(id) return (item_count(id) or 0) > 0 end) end

local confirm_opens = settings.native ~= "0"
local presses = require("csp.presses").new{page = page, browse = browse, now = game.now,
    leave_waiting = function() menu:cancel_waiting_jump(); core:cancel_location_jump() end,
    opens = function(n)
        return confirm_opens and page_module.has_page(steps:of(n), core.catalogue) and missing(n) == 0
    end}
local native = require("csp.native")
local watching, back_ours = native.watch{
    setup = function(cell) return presses:setup(cell) end,
    highlight = function(cell)
        if DEBUG then log("highlight\t" .. cell) end
        return presses:highlight(cell)
    end,
    press = function(cell, state)
        local answer = presses:press(cell, state)
        if DEBUG then log("press\tcell " .. cell .. ", state " .. tostring(state) .. " -> " .. tostring(answer)) end
        return answer
    end,
    back = function(is_repeat, state) return confirm_opens and presses:back(is_repeat, state) or nil end,
}
native.log_keys(DEBUG)
if not watching then browse.on_highlight = function() end end -- without every one of them a page would start the wrong row
log("chapter select\tits list " .. (watching and "watched" or "NOT watched: no steps are offered") .. ", Back "
    .. (back_ours and "watched" or "stays vanilla"))

-- The keyboard: while a menu has the focus the game's own reading knows the pad but no keyboard key (2026-11-26: Tab
-- held 400 ms unseen), so keyboard keys come from key binds. A press counts for KB_FRESH seconds: a Tab pressed in the
-- field doesn't expand a chapter later.
local KB_FRESH = 0.75
local kb_expand_at, requested = nil, false
for _, name in ipairs(EXPAND_KEYS) do
    local k = Key[name:upper()]
    if k then RegisterKeyBind(k, function() kb_expand_at = game.now() end) end
end
for _, k in ipairs({Key.ESCAPE, Key.BACKSPACE}) do RegisterKeyBind(k, function() menu:back_key() end) end
-- F8: the list in the field, standing at a chapter's start. It uses the older teleport jump, not offered to players.
if settings.field_list == "1" then RegisterKeyBind(Key.F8, function() requested = true end) end

-- The steps page of chapter n. quiet: say nothing if the chapter has none. True when the page is showing.
local function open_page(n, quiet)
    local lacking = missing(n)
    if lacking > 0 then
        log("expand\tchapter " .. n .. ": locked (" .. lacking .. " manuscripts not held)")
        if not quiet then menu:notify(model_module.say("locked", {n = n})) end
        return false
    end
    local count = page:enter(n, n - 1, steps:of(n), core.catalogue)
    if not count then
        log("expand\tchapter " .. n .. ": no steps offered")
        if not quiet then menu:notify(model_module.say("no_steps", {n = n})) end
        return false
    end
    browse.hidden = true
    local t = game.now()
    local shown, err = core:show_cells(count, 1) -- the highlight on the first step
    log(string.format("expand\tchapter %d: %d cells%s (%.0f ms)", n, count, shown and "" or " failed: " .. tostring(err),
        (game.now() - t) * 1000))
    if not shown then page:exit() end
    return shown ~= nil
end
-- Back to the 14 chapters, the highlight on the page's chapter.
local function back_to_chapters()
    local n = page.chapter_no
    page:exit()
    core:show_cells(browse.VANILLA_ROWS, n - 1)
    log("steps page\tback to the chapters")
end

-- A step was chosen: the core checks it, then presses its row, so a refused step never reaches the game's questions.
-- A newer press supersedes an earlier run still in its after-arrival checks (they last up to a minute after the screen
-- comes back): its result is logged, never shown (the owner's test, 2026-11-30).
local run_serial = 0
local function start_step(row)
    log("step\tpressed " .. row .. ": checking it, then pressing its row")
    run_serial = run_serial + 1
    local serial = run_serial
    presses:pass(function()
        core:jump_via_location(row, {}, function(r)
            log(string.format("step\t%s %s %s placed_by=%s start_m=%s main_menu=%s%s", row, r.ok and "ok" or "failed",
                tostring(r.reason or "") .. (r.detail and (" (" .. tostring(r.detail) .. ")") or ""), tostring(r.placed_by),
                tostring(r.start_m), tostring(r.main_menu), serial ~= run_serial and " (superseded: not shown)" or ""))
            if serial ~= run_serial then return end
            local text = model_module.new(0, {}, true):result(r)
            if text then menu:notify(text) end
        end)
    end)
end

local function open_field_list()
    local g = core.game
    local progress = g.progress()
    for _, c in pairs(core.catalogue.chapters) do
        if progress == c.sort then
            if missing(c.chapter_no) == 0 then menu:open(c.chapter_no)
            else menu:notify(model_module.say("locked", {n = c.chapter_no})) end
            return
        end
    end
    log("F8\tnot at a chapter start (progress " .. tostring(progress) .. ")")
end

local was_open = false
local function tick()
    local now = game.now()
    if menu:is_open() then menu:tick(now); return end
    local note = presses:take()
    if note and note.kind == "step" then start_step(note.row); return end
    if requested then requested = false; open_field_list(); return end
    if not (note or browse.active) then return end -- nothing is read while Chapter Select is closed

    local open = core.game.cs_menu_open()
    if DEBUG and open ~= was_open then log("chapter select\topen=" .. tostring(open)) end
    was_open = open
    if note and open then
        if note.kind == "back" and page.active then back_to_chapters() end
        if note.kind == "open" and not page.active and not open_page(note.chapter, true) then
            -- No page after all: the chapter as vanilla Confirm would have it.
            presses:pass(function()
                local ok, err = core.game.cs_press(note.chapter - 1)
                log("confirm\tchapter " .. note.chapter .. ": no page, vanilla press " .. (ok and "ok" or tostring(err)))
            end)
        end
    end
    local down = next(game.system_keys_down(EXPAND_KEYS)) ~= nil
    local tapped = kb_expand_at ~= nil and now - kb_expand_at <= KB_FRESH
    kb_expand_at = nil
    local n = browse:tick(open, down, now, tapped)
    if not open and page.active then page:exit(); log("steps page\tclosed with the menu") end
    if page.active then browse.hidden = true end
    if browse:want_hide(now) and (core.game.cs_menu_rows() or 0) > browse.VANILLA_ROWS then core:hide_location_rows() end
    if n and page.active then back_to_chapters() elseif n then open_page(n) end
end

local errors = 0
LoopAsync(50, function()
    core_tick()
    local ok, err = pcall(tick)
    if not ok then
        errors = errors + 1
        if errors <= 3 or errors % 100 == 0 then log("tick error: " .. tostring(err)) end
    end
    return false
end)
