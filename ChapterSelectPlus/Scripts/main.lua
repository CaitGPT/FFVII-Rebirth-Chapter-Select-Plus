-- Chapter Select Plus: in the vanilla Chapter Select, highlight a chapter and press the expand button (pad Y,
-- keyboard Tab): the same list then shows that chapter's story steps by their official names, with each step's
-- summary and picture in the right-hand panel (the game draws them from the pak's step rows; csp/steps_page.lua).
-- Confirm on a step asks Chapter Select's usual questions and the game's own location jump starts it; the Story
-- Steps core (StoryStepsCore, shipped alongside) then applies the step. The expand button again returns to the
-- chapters. F8 at a chapter's start offers a step list in the field (the core's teleport jump).
-- With the native helper (dlls/main.dll, csp/native.lua) Confirm on a chapter also opens its steps page, and Back on
-- the page returns to the chapters; without it only the expand button does, as before.
local MOD_DIR = (debug.getinfo(1, "S").source:match("^@(.*[\\/])[Ss]cripts[\\/]")) or ""
package.path = MOD_DIR .. "Scripts\\?.lua;" .. MOD_DIR .. "..\\StoryStepsCore\\Scripts\\?.lua;" .. package.path

local VERSION = "1.0.5"
local CORE_MIN = "0.3.3"

local function log(msg)
    local f = io.open(MOD_DIR .. "csp-log.txt", "a")
    if f then f:write(os.date("!%Y-%m-%dT%H:%M:%SZ "), msg, "\n"); f:close() end
    print("[ChapterSelectPlus] " .. msg .. "\n")
end

-- No game-thread call until the game is up: one queued while mods start stops the game under Proton (2026-11-27).
-- game_thread_gate.lua makes this mod's first call on the game thread, when the game first possesses a pawn.
local gate = require("game_thread_gate")
gate.start(log)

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
--   debug=1             log the highlighted chapter, the expand key and Chapter Select opening and closing
--   native=0            don't use the native helper (Confirm and Back stay vanilla; Y / Tab as always)
--   field_list=1        F8 at a chapter's start opens a step list in the field (development; the older teleport jump)
--   language=auto       the messages' language: auto (the game's text language), en or ja
local settings = {}
for line in ((read(MOD_DIR .. "settings.txt") or "") .. "\n"):gmatch("(.-)\r?\n") do
    local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
    if k then settings[k] = v end
end
local EXPAND_KEYS = {}
for k in (settings.expand_keys or "Gamepad_FaceButton_Top,Tab"):gmatch("[^,%s]+") do EXPAND_KEYS[#EXPAND_KEYS + 1] = k end
-- Polled with the expand keys while Chapter Select is followed: pad Back and Confirm, after which the menu may close
-- (csp/schedule.lua).
local CLOSE_PAD_KEYS = {"Gamepad_FaceButton_Right", "Gamepad_FaceButton_Bottom"}
local POLL_KEYS = {}
for _, k in ipairs(EXPAND_KEYS) do POLL_KEYS[#POLL_KEYS + 1] = k end
for _, k in ipairs(CLOSE_PAD_KEYS) do POLL_KEYS[#POLL_KEYS + 1] = k end

local ok_api, api = pcall(require, "storysteps.api")
if not ok_api then log("Story Steps core not found (StoryStepsCore): " .. tostring(api)); return end
local core, why, extra = api.open{log = function(m) log("core: " .. m) end, min_version = CORE_MIN}
if not core then log("Story Steps core unavailable: " .. tostring(why) .. " " .. tostring(extra)); return end

local steps = require("csp.steps").parse(read(MOD_DIR .. "steps.tsv") or "", {show_candidates = settings.show_candidates == "1"})
local starts = {}
for _, c in pairs(core.catalogue.chapters) do starts[c.chapter_no] = c.sort end
local browse = require("csp.browse").new()
local page_module = require("csp.steps_page")
local page = page_module.new()
local model_module = require("csp.model")
-- The messages follow the game's text language (Options > Language Text & Audio), asked of the game on first use, on
-- the game thread; English is shown exactly as written (game_lang.lua).
model_module.use(require("game_lang").new({words = model_module.WORDS, force = settings.language,
    log = function(line) log(line) end}))
local pending_step = nil -- a step row pressed on the steps page, handed to the core on the next tick
-- With the helper swallowing step presses (protocol 2): the press never reaches the game; the helper's step event
-- says so, and CSP has the core check the step and press its row itself (a refused step shows only its reason; the
-- owner's test, 2026-11-30, saw the game's own prompts and jump run on behind a refusal).
local pending_at, pending_expect_swallow, step_event_cell, self_pressing = 0, false, nil, false
local opened_by_confirm = nil -- {cell, at}: the chapter Confirm that opened the page (native.is_open_echo)
local SWALLOW_WAIT = 0.6 -- seconds to wait for the helper's step event before treating the press as vanilla
local force_menu_check = false -- a highlight while not browsing: a menu has opened, look at once
local run_serial = 0 -- the latest step run; an earlier one still checking is superseded (its result not shown)
local schedule = require("csp.schedule")
local close_input_at = nil -- the latest Back, Confirm or press: Chapter Select may be closing (csp/schedule.lua)
local jump_running = false -- the latest step run hasn't finished (its questions may still be up)
local game = require("csp.window")
local menu = require("csp.menu").new({game = game, core = core, steps = steps, log = log})
log(string.format("version %s, core %s, %d steps offered%s, expand keys %s", VERSION, api.VERSION, steps.count,
    settings.show_candidates == "1" and " (candidates shown: development)" or "", table.concat(EXPAND_KEYS, ",")))

-- The native helper (csp/native.lua). Its channel is KismetMathLibrary:Abs_Int, called on the game thread only;
-- the object is checked first (a call on an invalid object is an error pcall can't catch).
local native_module = require("csp.native")
local KML = "/Script/Engine.Default__KismetMathLibrary"
local kml = nil
local native = native_module.new(function(a)
    if not (kml and kml:IsValid()) then kml = StaticFindObject(KML) end
    if not (kml and kml:IsValid()) then return nil end
    return kml:Abs_Int(a)
end, log)
if settings.native == "0" then native.tried = true; log("native\toff in settings.txt: Y / Tab only") end
-- Confirm opens a page only on chapters that have one; the others keep vanilla Confirm (Chapter 1 has no steps).
local page_mask = 0
for n = 1, browse.VANILLA_ROWS do
    if page_module.has_page(steps:of(n), core.catalogue) then page_mask = page_mask | (1 << (n - 1)) end
end

-- The vanilla Chapter Select's list: the highlighted chapter, cells being drawn, and presses.
local MENU = "/Script/EndGame.EndChapterSelectMenu:"
local DEBUG = settings.debug == "1"
-- While the steps page is active these pre-hooks replace the cell index with the row it shows (page:map); the game
-- then draws, describes and starts that row itself.
local function remap(cell)
    local m = page:map(cell:get())
    if m then cell:set(m) end
end
local hooked = pcall(RegisterHook, MENU .. "OnChapterListSelectedIndexChanged", function(_, cell)
    if not cell then return end
    if page.active then remap(cell); return end
    local n = cell:get()
    if DEBUG then log("highlight\t" .. tostring(n)) end
    if not browse.active then force_menu_check = true end
    browse:on_highlight(n)
end)
-- The Hard manuscripts (csp/manuscripts.lua; owner, 2026-11-30): a chapter's steps page opens only once the player
-- holds all of its manuscripts, and the counts show on the vanilla chapters only: on the page every row's count panel
-- is hidden after the game draws it.
local manuscripts = require("csp.manuscripts").parse(read(MOD_DIR .. "manuscripts.tsv") or "")
local MS_HIDDEN = 2 -- ESlateVisibility Hidden (the count panel)
local db_cdo, ms_logged = nil, 0
local function owned(id)
    if not (db_cdo and db_cdo:IsValid()) then db_cdo = StaticFindObject("/Script/EndDataBase.Default__EndDataBaseDataBaseAPI") end
    if not (db_cdo and db_cdo:IsValid()) then return false end
    local ok, n = pcall(function() return db_cdo:GetItemNumBP(id) end)
    return ok and type(n) == "number" and n > 0
end
local function live(o) return o ~= nil and pcall(function() return o:IsValid() end) and o:IsValid() end
local function dlog(msg)
    if DEBUG and ms_logged < 60 then ms_logged = ms_logged + 1; log("manuscripts\t" .. msg) end
end
-- True when the player holds every Hard manuscript of chapter n (the steps page may open).
local function chapter_unlocked(n) return manuscripts:missing(n, owned) == 0 end
local function draw_manuscripts(widget, row)
    -- Only the steps page: the chapters are the game's own. The game shows or hides the count's panel
    -- (SkillPointAddBox) itself on the chapters, so the reused row widgets need nothing put back.
    if not page.active then return end
    if not live(widget) then dlog("widget not live"); return end
    local icon = widget.Icon_SkillPointAdd
    if not live(icon) then dlog("no count icon"); return end
    local box = icon:GetParent()
    if not live(box) then dlog("no count panel"); return end
    box:SetVisibility(MS_HIDDEN)
    dlog("count hidden on row " .. tostring(row))
end
-- Rows the game is drawing: their counts are set on the next tick, once the game has filled them. A post-hook read of
-- the hook's parameters crashed the game (2026-11-30 21:21, UE4SS reading freed parameter memory), so the pre-hook
-- only notes the widget and the row; the tick draws within ~50 ms, while the list (and its widgets) still stand.
local pending_draws = {}
pcall(RegisterHook, MENU .. "OnChapterListSetupItem", function(_, widget, cell)
    if not cell then return end
    if page.active then remap(cell) end
    if #pending_draws < 64 then
        local okw, w = pcall(function() return widget:get() end)
        local okc, c = pcall(function() return cell:get() end)
        if okw and okc then pending_draws[#pending_draws + 1] = {w = w, row = c, at = os.clock()} end
    end
end)
local function draw_pending()
    if #pending_draws == 0 then return end
    local list = pending_draws
    pending_draws = {}
    for _, d in ipairs(list) do
        if os.clock() - d.at < 0.5 then draw_manuscripts(d.w, d.row) end
    end
end
pcall(RegisterHook, MENU .. "OnChapterListPressedItem", function(_, cell)
    close_input_at = os.clock()
    if not cell or self_pressing then return end -- the core's own press of a checked step's row
    local n = cell:get()
    if page.active then
        if native_module.is_open_echo(opened_by_confirm, n, os.clock()) then
            opened_by_confirm = nil
            log("pressed\tcell " .. tostring(n) .. ": the Confirm that opened the page, not a step press")
            return
        end
        -- A new press ends any wait on an earlier press whose questions the player backed out of.
        core:cancel_location_jump()
        pending_step = page:step_at(n)
        pending_at, pending_expect_swallow, step_event_cell = os.clock(), pending_step ~= nil and native:swallows_steps(), nil
        remap(cell)
        if DEBUG then log("pressed\tcell " .. tostring(n) .. " -> " .. tostring(pending_step or "chapter start")) end
        return
    end
    -- A chapter pressed while one of our steps waits on Chapter Select's questions: the player chose otherwise.
    if n < browse.VANILLA_ROWS then menu:cancel_waiting_jump() end
end)
if not hooked then log("Chapter Select hooks unavailable: the step list opens with F8 at a chapter's start only") end

-- F8: the list in the field, standing at a chapter's start.
local requested = false
-- Off unless field_list=1 (development): it uses the older teleport jump, which 1.0.0 does not offer players.
if settings.field_list == "1" then pcall(RegisterKeyBind, Key.F8, function() requested = true end) end

-- The keyboard: while a menu has the focus, polling (UEndSystemAPI.IsInputKeyDown) reads the pad but no keyboard key
-- (2026-11-26: Tab held 400 ms unseen), so keyboard keys come from UE4SS key binds. A press counts for KB_FRESH
-- seconds: a Tab pressed in the field doesn't expand a chapter later.
local KB_FRESH = 0.75
local kb_expand_at = nil
for _, name in ipairs(EXPAND_KEYS) do
    local k = Key[name:upper()]
    if k then pcall(RegisterKeyBind, k, function() kb_expand_at = os.clock() end) end
end
for _, k in ipairs({Key.ESCAPE, Key.BACKSPACE}) do
    pcall(RegisterKeyBind, k, function() close_input_at = os.clock(); menu:back_key() end)
end

-- The steps page of chapter n (the expand button on a chapter, or Confirm with the helper). quiet: say nothing if the
-- chapter has no page. True when the page is showing.
local function open_page(n, quiet)
    -- Owner, 2026-11-30: a chapter's steps only once all its Hard manuscripts are held. Confirm then stays vanilla
    -- (native_tick presses the chapter itself when no page opens); Y / Tab says why.
    if not chapter_unlocked(n) then
        log("expand\tchapter " .. n .. ": locked (" .. manuscripts:missing(n, owned) .. " manuscripts not held)")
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
    local t = os.clock()
    local shown, err = core:show_cells(count, 1) -- the highlight on the first step
    log("expand\tchapter " .. n .. ": " .. count .. " cells" .. (shown and "" or (" failed: " .. tostring(err)))
        .. string.format(" (%.0f ms)", (os.clock() - t) * 1000))
    if not shown then page:exit() end
    return shown ~= nil
end
-- Back to the 14 chapters, the highlight on the page's chapter (the expand button on the page, or Back with the
-- helper).
local function back_to_chapters()
    local n = page.chapter_no
    page:exit()
    local t = os.clock()
    core:show_cells(browse.VANILLA_ROWS, n - 1)
    log(string.format("steps page\tback to the chapters (%.0f ms)", (os.clock() - t) * 1000))
end

-- The helper's part of a tick while the browse loop runs: keep it told, and act on what it swallowed.
local on_native_event
local function native_tick(open)
    if not open then native:sync(false, false); return end
    if not native:hello(page_mask) then return end
    native:sync(native:can_confirm(), page.active, false, page.active and native:can_confirm())
    on_native_event(native:poll(), open)
end

-- What the helper swallowed (native_tick, or a step press asking at once below).
function on_native_event(ev, open)
    if not ev then return end
    local act = native_module.action(ev, page.active)
    if DEBUG then log("native\t" .. ev.kind .. (ev.cell and (" cell " .. ev.cell) or "") .. " -> " .. tostring(act)) end
    if ev.kind == "step" then
        step_event_cell = ev.cell
    elseif act == "open" then
        menu:cancel_waiting_jump()
        -- Set before the page is built (the echo may come while the cells change): ignored on the page for OPEN_ECHO.
        opened_by_confirm = {cell = ev.cell, at = os.clock()}
        if not open_page(ev.cell + 1, true) then
            opened_by_confirm = nil
            -- No page after all: the chapter as vanilla Confirm would have it (the helper lets this press through).
            native:sync(false, false, true)
            local ok, err = core.game.cs_press(ev.cell)
            log("confirm\tchapter " .. (ev.cell + 1) .. ": no page, vanilla press " .. (ok and "ok" or tostring(err)))
        end
    elseif act == "back" then
        back_to_chapters()
    end
    native:sync(native:can_confirm(), page.active, true, page.active and native:can_confirm()) -- after every event
end

local function read_state()
    local g = core.game
    return {progress = g.progress(), ready = not g.paused() and g.field_control() and g.pawn() ~= nil}
end

-- 50 ms while the step menu or Chapter Select is open (a quick tap lasts ~100 ms); otherwise nothing is queued
-- (csp/schedule.lua: the hooks and key binds start the loop's work). One game-thread call at a time: each
-- ExecuteInGameThread makes a new Lua thread in UE4SS's unlocked lua_instances map, and too many of them have crashed
-- the game (Simulator Upgrade, 2026-11-21). A call that never finished (an uncatchable UE4SS error) stops counting
-- after IN_FLIGHT_STALE seconds.
local IN_FLIGHT_STALE = 2
local SLOW_TICK_MS, last_slow_log, prof = 15, 0, {}
local last_menu_check, chapter_select_open, in_flight = nil, false, nil
LoopAsync(50, function()
    if not gate.is_ready() then return false end
    local now = game.now()
    if not schedule.needs_game_thread({menu_open = menu:is_open(), requested = requested, browsing = browse.active,
            pending_step = pending_step ~= nil}) then
        return false
    end
    if in_flight and now - in_flight < IN_FLIGHT_STALE then return false end
    in_flight = now
    gate.run(function()
        local t0 = os.clock()
        prof = {}
        local ok, err = pcall(function()
            local now = game.now()
            if menu:is_open() then menu:tick(now); return end
            -- A step press waiting for the helper's event asks the helper now, in this tick: the decision below
            -- must rest on an answer given after the press, not on time alone. 2026-12-02 (Evidence-20261202e,
            -- 13_120): the helper swallowed the press, its event wasn't read within SWALLOW_WAIT, the press was
            -- taken as vanilla (watched, never pressed) and no jump came: "Couldn't start that step".
            if pending_step and pending_expect_swallow and step_event_cell == nil then
                on_native_event(native:poll(), chapter_select_open)
            end
            if pending_step and not (pending_expect_swallow and step_event_cell == nil
                    and os.clock() - pending_at < SWALLOW_WAIT) then
                local swallowed = step_event_cell ~= nil
                local row = swallowed and page:step_at(step_event_cell) or pending_step
                pending_step, pending_expect_swallow, step_event_cell = nil, false, nil
                log("step\tpressed " .. row .. (swallowed and ": checking it, then pressing its row"
                    or ": watching the location jump"))
                -- A newer press supersedes an earlier run still in its after-arrival checks (they last up to a
                -- minute after the screen comes back): its result is logged, never shown. The owner's test,
                -- 2026-11-30: 8_600's main-menu note and a 37 m placement report landed during the next jump.
                run_serial = run_serial + 1
                local serial = run_serial
                jump_running = true
                local function done(r)
                    if serial == run_serial then jump_running = false end
                    log(string.format("step\t%s %s %s placed_by=%s start_m=%s main_menu=%s%s", row,
                        r.ok and "ok" or "failed", tostring(r.reason or ""), tostring(r.placed_by), tostring(r.start_m),
                        tostring(r.main_menu), serial ~= run_serial and " (superseded: not shown)" or ""))
                    if serial ~= run_serial then return end
                    local text = model_module.new(0, {}, true):result(r)
                    if text then menu:notify(text) end
                end
                if swallowed then
                    -- Our own press of the row must reach the game: the helper passes it once told Steps is off.
                    native:sync(native:can_confirm(), page.active, true, false)
                    self_pressing = true
                    local okj, errj = pcall(function() core:jump_via_location(row, {}, done) end)
                    self_pressing = false
                    if not okj then log("step\t" .. row .. " error: " .. tostring(errj)) end
                else
                    core:jump_via_location(row, {pressed = true}, done)
                end
                return
            end
            if requested then
                requested = false
                local s = read_state()
                for n, start in pairs(starts) do
                    if s.progress == start then
                        if chapter_unlocked(n) then menu:open(n)
                        else menu:notify(model_module.say("locked", {n = n})) end
                        return
                    end
                end
                log("F8\tnot at a chapter start (progress " .. tostring(s.progress) .. ")")
                return
            end
            if browse.active then
                local tp = os.clock()
                -- Only to notice Chapter Select closing. The helper answers each tick in microseconds (1.0.5: it reads
                -- the menu the game last called). Without it, the core's look costs 26-49 ms on the game thread
                -- (2026-12-01), a hitch players feel (a player, 2026-12-09), so it runs only after an input that can
                -- close the menu, and otherwise seldom (csp/schedule.lua).
                local was = chapter_select_open
                local by_helper = nil
                if native.available then by_helper = native:menu_open() end
                if by_helper ~= nil then
                    chapter_select_open = by_helper
                    -- debug=1 (game tests): the core's look too, on its usual schedule, and any disagreement logged.
                    if DEBUG and schedule.menu_check_due(now, last_menu_check, close_input_at, force_menu_check,
                            jump_running) then
                        force_menu_check = false
                        last_menu_check = now
                        local looked = core.game.cs_menu_open() == true
                        if looked ~= by_helper then
                            log("chapter select\tthe helper says open=" .. tostring(by_helper) .. ", the look says open="
                                .. tostring(looked))
                        end
                    end
                elseif schedule.menu_check_due(now, last_menu_check, close_input_at, force_menu_check, jump_running) then
                    force_menu_check = false
                    last_menu_check = now
                    chapter_select_open = core.game.cs_menu_open() == true
                end
                if DEBUG and was ~= chapter_select_open then
                    log("chapter select\topen=" .. tostring(chapter_select_open) .. (by_helper ~= nil and " (helper)" or " (look)"))
                end
                prof.open = (os.clock() - tp) * 1000; tp = os.clock()
                local keys = game.system_keys_down(POLL_KEYS)
                local down = false
                for _, k in ipairs(EXPAND_KEYS) do down = down or keys[k] == true end
                for _, k in ipairs(CLOSE_PAD_KEYS) do if keys[k] then close_input_at = os.clock() end end
                prof.keys = (os.clock() - tp) * 1000; tp = os.clock()
                if DEBUG and down ~= (browse.was_down == true) then log("expand key\tdown=" .. tostring(down)) end
                local tapped = kb_expand_at ~= nil and os.clock() - kb_expand_at <= KB_FRESH
                kb_expand_at = nil
                local n = browse:tick(chapter_select_open, down, now, tapped)
                if not chapter_select_open and page.active then page:exit(); log("steps page\tclosed with the menu") end
                if page.active then browse.hidden = true end
                prof.browse = (os.clock() - tp) * 1000; tp = os.clock()
                if browse:want_hide(now) then
                    local rows = core.game.cs_menu_rows()
                    if rows and rows > browse.VANILLA_ROWS then
                        local total, shown = core:hide_location_rows()
                        log("chapter select\tlocation rows hidden: " .. tostring(total) .. " -> " .. tostring(shown))
                    end
                end
                prof.hide = (os.clock() - tp) * 1000; tp = os.clock()
                if n and page.active then
                    back_to_chapters()
                elseif n then
                    open_page(n)
                end
                prof.page = (os.clock() - tp) * 1000; tp = os.clock()
                native_tick(chapter_select_open)
                if chapter_select_open then draw_pending() else pending_draws = {} end
                prof.native = (os.clock() - tp) * 1000
            end
        end)
        in_flight = nil
        if not ok then log("tick error: " .. tostring(err)) end
        -- A slow tick on the game thread is felt as a sticky menu (owner, 2026-11-30): logged, at most every 2 s.
        local ms = (os.clock() - t0) * 1000
        if ms > SLOW_TICK_MS and os.clock() - last_slow_log > 2 then
            last_slow_log = os.clock()
            local parts = {}
            for k, v in pairs(prof) do if v >= 1 then parts[#parts + 1] = string.format("%s %.0f", k, v) end end
            log(string.format("slow tick	%.1f ms (menu %s, page %s, browse %s) %s", ms, tostring(menu:is_open()),
                tostring(page.active), tostring(browse.active), table.concat(parts, ", ")))
        end
    end)
    return false
end)
