-- Offline tests for Chapter Select Plus. STEPS_TEXT is set by the runner to the generated steps.tsv.
local steps_module = require("csp.steps")
local model_module = require("csp.model")
local browse_module = require("csp.browse")
local menu_module = require("csp.menu")

local results = {}
local function test(name, fn)
    local ok, err = pcall(fn)
    results[#results + 1] = (ok and "ok   " or "FAIL ") .. name .. (ok and "" or (": " .. tostring(err)))
end
local function eq(a, b, msg)
    if a ~= b then error(string.format("%s: expected %s, got %s", msg or "value", tostring(b), tostring(a)), 2) end
end

-- steps ------------------------------------------------------------------------------------------------------------
test("only vetted steps are offered unless candidates are shown", function()
    local vetted = 0
    for line in STEPS_TEXT:gmatch("[^\n]+") do if line:find("\tvetted\t", 1, true) then vetted = vetted + 1 end end
    eq(steps_module.parse(STEPS_TEXT).count, vetted, "only the vetted steps")
    local s = steps_module.parse(STEPS_TEXT, {show_candidates = true})
    -- every offered step (one per official step since the owner's 2026-11-27 merge rule), counted from the file
    local all, per = 0, {}
    for line in STEPS_TEXT:gmatch("[^\n]+") do
        local ch, status = line:match("^[^\t]+\t(%d+)\t%d+\t(%a+)\t")
        if status == "vetted" or status == "candidate" then
            all = all + 1
            per[tonumber(ch)] = (per[tonumber(ch)] or 0) + 1
        end
    end
    eq(s.count, all, "every offered step")
    eq(#s:of(2), per[2]); eq(#s:of(13), per[13]); eq(#s:of(1), per[1] or 0)
    eq(s:of(2)[1].row:sub(1, 11), "Chapt_0002_")
    local text = "row\tchapter_no\tsort\tstatus\tlabel\tnote\nA\t2\t2030\tvetted\tOne\t\nB\t2\t2010\tcandidate\tTwo\t\n"
    local v = steps_module.parse(text)
    eq(v.count, 1); eq(v:of(2)[1].row, "A")
end)

-- model ------------------------------------------------------------------------------------------------------------
local function fake_steps(n)
    local out = {}
    for i = 1, n do out[i] = {row = "S" .. i, label = "Step " .. i, sort = 1000 + i} end
    return out
end

test("one page: stay first, then the steps", function()
    local m = model_module.new(6, fake_steps(6))
    local w = m:window()
    eq(#w.options, 7); eq(w.options[1], model_module.TEXT.stay); eq(w.options[7], "Step 6")
    eq(w.body, "Chapter 6: where should the story continue?")
end)
test("paging: later and earlier rows, numbered body", function()
    local m = model_module.new(13, fake_steps(23))
    local w = m:window()
    eq(#w.options, 12, "stay + 10 + later"); eq(w.options[12], model_module.TEXT.more)
    eq(w.body, "Chapter 13: where should the story continue? (1/3)")
    eq(m:choose(11).kind, "show"); eq(m.page, 2)
    w = m:window()
    eq(w.options[1], "Step 11"); eq(w.options[11], model_module.TEXT.more); eq(w.options[12], model_module.TEXT.earlier)
    m:choose(10); m:window() -- to page 3
    eq(m.page, 3); w = m:window()
    eq(#w.options, 4, "3 steps + earlier"); eq(w.options[4], model_module.TEXT.earlier)
    eq(m:choose(nil).kind, "show", "back goes a page back"); eq(m.page, 2)
end)
test("picking a step asks first; Back returns to the list; Start jumps", function()
    local m = model_module.new(2, fake_steps(3))
    m:window()
    eq(m:choose(2).kind, "show"); eq(m.screen, "confirm")
    local w = m:window()
    assert(w.body:find("Step 2", 1, true), "body names the step"); eq(w.options[1], model_module.TEXT.start)
    eq(m:choose(1).kind, "show"); eq(m.screen, "list")
    m:window(); m:choose(2)
    local a = m:choose(0)
    eq(a.kind, "jump"); eq(a.step.row, "S2")
end)
test("stay picks the chapter's start; closing the first page closes the menu", function()
    local m = model_module.new(2, fake_steps(3)); m:window()
    eq(m:choose(0).kind, "stay")
    m = model_module.new(2, fake_steps(3)); m:window()
    eq(m:choose(nil).kind, "close")
end)
test("results: failures and a locked menu get a message, a clean jump none", function()
    local m = model_module.new(2, fake_steps(3))
    eq(m:result({ok = true, main_menu = "enabled"}), nil)
    assert(m:result({ok = true, main_menu = "locked"}):find("main menu", 1, true))
    eq(m:result({ok = false, reason = "return_pending"}), "A Boss Rematch is in progress. Return from it first.")
    local other = m:result({ok = false, reason = "something_new"})
    eq(other, "That step couldn't be started. Check where you are before you save.")
    assert(not other:find("something_new", 1, true), "no raw reason code on screen")
    eq(m:result({ok = false, reason = "requires_flag_unset"}), model_module.say("requires_flag_unset"))
    eq(m:result({ok = false, reason = "location_jump_cancelled"}), nil, "backing out says nothing")
    eq(m:choose(0).kind, "close", "OK on a message closes")
end)

-- browse (the expand button on Chapter Select) -------------------------------------------------------------------
test("browse: the expand key opens the highlighted chapter, once per press", function()
    local b = browse_module.new()
    eq(b:tick(false, true), nil, "Chapter Select closed")
    b:on_highlight(3)
    eq(b:tick(true, true), nil, "a key already held when the list is first seen is not a press")
    eq(b:tick(true, false), nil)
    eq(b:tick(true, true), 4, "cell 3 = Chapter 4")
    eq(b:tick(true, true), nil, "held: not again")
    b:on_highlight(20); eq(b:tick(true, false), nil); eq(b:tick(true, true), nil, "not a vanilla chapter cell")
end)
test("browse: the location rows are hidden once per opening, after the list has settled; closing resets", function()
    local b = browse_module.new()
    b:on_highlight(0); eq(b.active, true)
    eq(b:want_hide(10), false, "not seen open yet")
    b:tick(true, false, 10)
    eq(b:want_hide(10.5), false, "too soon: the list is still drawing")
    eq(b:want_hide(11), true); eq(b:want_hide(12), false, "once")
    b:tick(false, false, 13); eq(b.active, false); eq(b.cell, nil)
    b:on_highlight(1); b:tick(true, false, 20); eq(b:want_hide(21.2), true, "again after reopening")
end)

-- steps page (the vanilla list shows a chapter's steps) ------------------------------------------------------------
local page_module = require("csp.steps_page")
local function fake_catalogue(t) return {get = function(_, row) return t[row] end} end
test("steps page: the chapter's start first, then one cell per official step, mapped to the pak rows", function()
    local cat = fake_catalogue({
        A = {lj_index = 29, title_id = "$bucolic"}, B = {lj_index = 30, title_id = "$date"},
        C = {lj_index = 31, title_id = "$date"}, D = {lj_index = 32, title_id = ""}, E = {lj_index = 33, title_id = "$fug"}})
    local p = page_module.new()
    eq(p:map(0), nil, "inactive: no remap")
    eq(p:enter(2, 1, {{row = "A"}, {row = "B"}, {row = "C"}, {row = "D"}, {row = "E"}}, cat), 4,
        "chapter + A, B, E (C has B's name, D no name)")
    eq(p:map(0), 1, "cell 0: the chapter's own row"); eq(p:step_at(0), nil)
    eq(p:map(1), 29); eq(p:step_at(1), "A"); eq(p:map(3), 33); eq(p:step_at(3), "E")
    eq(p:map(4), nil, "past the page")
    p:exit(); eq(p:map(1), nil); eq(p.active, false)
    eq(p:enter(3, 2, {{row = "D"}}, cat), nil, "nothing nameable: no page"); eq(p.active, false)
end)


-- menu -------------------------------------------------------------------------------------------------------------
local function fake_game()
    local g = {shown = {}, paused_flag = false, keys = {}, open = nil, picked = nil}
    function g.paused() return g.paused_flag end
    function g.pause(on) g.paused_flag = on; return true end
    function g.show(body, options) g.open = {body = body, options = options}; g.shown[#g.shown + 1] = g.open; g.picked = nil; return g.open end
    function g.closed(w) return g.picked ~= nil or g.open ~= w end
    function g.selected(w) return g.picked end
    function g.hide(w) if g.open == w then g.open = nil end end
    function g.system_keys_down() return g.keys end
    function g.now() return 0 end
    return g
end
local function fake_core(result, check_reason)
    local c = {jumps = {}}
    function c:allows() return true end
    function c:check(row) if check_reason then return nil, check_reason end return {row = row} end
    function c:jump(row, opts, cb) c.jumps[#c.jumps + 1] = row; cb(result or {ok = true, main_menu = "enabled"}) end
    function c:check_location(row) if check_reason then return nil, check_reason end return {row = row} end
    function c:jump_via_location(row, opts, cb)
        c.location_jumps[#c.location_jumps + 1] = row; c.waiting = cb
    end
    function c:cancel_location_jump() c.cancelled = true end
    c.location_jumps, c.presses = {}, {}
    c.game = {cs_press = function(i) c.presses[#c.presses + 1] = i; return true end}
    return c
end
local function steps_of(n) return {of = function() return fake_steps(n) end} end

test("menu: pick a step, confirm, the core jumps, the game is unpaused", function()
    local g, c = fake_game(), fake_core()
    local m = menu_module.new({game = g, core = c, steps = steps_of(3)})
    assert(m:open(2), "opened"); eq(g.paused_flag, true, "paused while open")
    g.picked = 2; m:tick(1) -- pick Step 2
    eq(g.open.options[1], "Start here")
    g.picked = 0; m:tick(2) -- confirm
    eq(g.paused_flag, false, "unpaused before the jump")
    m:tick(2.2); eq(#c.jumps, 0, "waits JUMP_DELAY")
    m:tick(2.6); eq(c.jumps[1], "S2")
    eq(m:is_open(), false, "closed after a clean jump")
end)
test("menu: a refused check shows the reason", function()
    local g, c = fake_game(), fake_core(nil, "in_battle")
    local m = menu_module.new({game = g, core = c, steps = steps_of(3)})
    m:open(2); g.picked = 1; m:tick(1); g.picked = 0; m:tick(2); m:tick(3)
    eq(#c.jumps, 0); eq(g.open.body, "Not during a battle."); eq(g.paused_flag, true)
    g.picked = 0; m:tick(4)
    eq(m:is_open(), false); eq(g.paused_flag, false)
end)
test("menu: a locked main menu after the jump is explained", function()
    local g, c = fake_game(), fake_core({ok = true, main_menu = "locked"})
    local m = menu_module.new({game = g, core = c, steps = steps_of(3)})
    m:open(2); g.picked = 1; m:tick(1); g.picked = 0; m:tick(2); m:tick(3)
    eq(g.open.body, "The main menu opens again once you walk on or the next scene or fight has started.")
end)
test("menu: B (pressed after being up) goes back", function()
    local g, c = fake_game(), fake_core()
    local m = menu_module.new({game = g, core = c, steps = steps_of(3)})
    m:open(2); m:tick(0.1)
    g.keys = {Gamepad_FaceButton_Right = true}; m:tick(0.2)
    eq(m:is_open(), false, "back on the first page closes"); eq(g.paused_flag, false)
    g.keys = {}
    m:open(2); g.keys = {Gamepad_FaceButton_Right = true}; m:tick(0.1)
    eq(m:is_open(), true, "a B already held as it opens is not a press")
end)
test("keyboard: a bound expand key opens the chapter; a bound back key goes back", function()
    local b = browse_module.new()
    b:on_highlight(1); b:tick(true, false, 0)
    eq(b:tick(true, false, 0.1, true), 2, "Tab (key bind) on Chapter 2")
    local g, c = fake_game(), fake_core()
    local m = menu_module.new({game = g, core = c, steps = steps_of(3)})
    m:open(2); m:tick(0.1); m:back_key(); m:tick(0.2)
    eq(m:is_open(), false, "Esc on the first page closes")
    m:back_key(); eq(m.kb_back == true, false, "ignored while closed")
end)
test("menu: nothing to offer, or a pending rematch, opens nothing", function()
    local g = fake_game()
    local m = menu_module.new({game = g, core = fake_core(), steps = steps_of(0)})
    eq(m:open(2), false)
    local c = fake_core(); function c:allows() return false, "return_pending" end
    m = menu_module.new({game = g, core = c, steps = steps_of(3)})
    eq(m:open(2), false); eq(#g.shown, 0)
end)
test("menu from Chapter Select: a step starts by the location jump, unpaused by nobody", function()
    local g, c = fake_game(), fake_core()
    g.paused_flag = true -- Chapter Select pauses the game
    local m = menu_module.new({game = g, core = c, steps = steps_of(3)})
    assert(m:open(4, {location = true, cell = 3}), "opened")
    assert(g.open.body:find("Chapter 4", 1, true), g.open.body)
    g.picked = 1; m:tick(1)
    assert(g.open.body:find("usual questions", 1, true), "location wording: " .. g.open.body)
    g.picked = 0; m:tick(2); m:tick(2.6)
    eq(c.location_jumps[1], "S1"); eq(#c.jumps, 0, "no teleport jump"); eq(g.paused_flag, true, "left as the game had it")
    m:cancel_waiting_jump(); eq(c.cancelled, true, "browsing again ends the wait")
    c.waiting({ok = false, reason = "location_jump_cancelled"})
    eq(m:is_open(), false, "backing out of the questions says nothing")
end)
test("menu from Chapter Select: 'From the start of the chapter' presses the chapter", function()
    local g, c = fake_game(), fake_core()
    local m = menu_module.new({game = g, core = c, steps = steps_of(3)})
    m:open(4, {location = true, cell = 3}); g.picked = 0; m:tick(1)
    eq(m:is_open(), false); eq(c.presses[1], 3)
end)
test("menu from Chapter Select: a chapter with no steps says so; OK closes", function()
    local g, c = fake_game(), fake_core()
    local m = menu_module.new({game = g, core = c, steps = steps_of(0)})
    assert(m:open(1, {location = true, cell = 0}), "opened")
    eq(g.open.body, "Chapter 1 has no story steps to choose from yet."); eq(g.open.options[1], "OK")
    g.picked = 0; m:tick(1)
    eq(m:is_open(), false); eq(#c.presses, 0, "the chapter isn't pressed")
end)
test("menu from Chapter Select: a refused location check shows the reason", function()
    local g, c = fake_game(), fake_core(nil, "pak_without_location_rows")
    local m = menu_module.new({game = g, core = c, steps = steps_of(3)})
    m:open(4, {location = true, cell = 3}); g.picked = 1; m:tick(1); g.picked = 0; m:tick(2); m:tick(3)
    eq(#c.location_jumps, 0); eq(g.open.body, "Story Steps data is out of date. Reinstall Chapter Select Plus.")
end)

test("menu: notify shows a message on its own; OK closes it", function()
    local g = fake_game()
    local m = menu_module.new({game = g, core = fake_core(), steps = steps_of(0)})
    assert(m:notify("Chapter 1 has no story steps to choose from yet."))
    eq(g.open.options[1], "OK")
    g.picked = 0; m:tick(1); eq(m:is_open(), false)
end)

-- language (game_lang.lua; the game asked through a fake GetString) ---------------------------------------------------
local game_lang = require("game_lang")
local english_default = model_module.L
local function with_lang(answers, force, fn)
    local asked = {}
    model_module.use(game_lang.new({words = model_module.WORDS, force = force,
        lookup = function(key) asked[#asked + 1] = key; return answers[key] end}))
    local ok, err = pcall(fn, asked)
    model_module.use(english_default)
    if not ok then error(err, 0) end
end
local JA = {
    [game_lang.PROBE] = "はい",
    ["$minigame_cardgame_cardbout_cannot_start_yes"] = "ＯＫ",
    ["$menu_button_guide_00_130_001"] = "<button=cancel> 戻る",
    ["$menu_mainmenu_0001_0006"] = "CHAPTER SELECT",
    ["$tutorial_Fld_01_0070"] = "メインメニュー",
    ["$menu_mainmenu_0003_0012"] = "スキルブック",
    ["$chapter_number_0004"] = "CHAPTER 4",
}
-- 1.0.3's English, byte for byte (the raw-code fallback aside, which 1.0.4 replaces).
local EN_103 = {
    ok = "OK",
    no_steps_4 = "Chapter 4 has no story steps to choose from yet.",
    locked_4 = "Chapter 4's steps open once you hold all of its manuscripts.",
    menu_locked = "The main menu opens again once you walk on or the next scene or fight has started.",
    reasons = {
        return_pending = "A Boss Rematch is in progress. Return from it first.",
        pak_missing = "Story Steps data is missing (StoryStepsCore_P). Reinstall Chapter Select Plus.",
        game_paused = "The game is paused. Close the menu and try again.",
        in_battle = "Not during a battle.",
        not_stable = "The game is still busy. Try again in a moment.",
        no_field_control = "The game is still busy. Try again in a moment.",
        not_ready = "The game didn't settle after the step started. Check where you are before you save.",
        start_point_not_loaded = "That step is in another area. It can't be started from here.",
        wrong_chapter = "Pick this chapter in Chapter Select first.",
        already_at_step = "You are already at this step.",
        placed_far_from_start = "The step started, but you weren't placed at its start. Check where you are before you save.",
        setup_changed = "The step started, but something of yours changed. Please report it.",
        jump_stalled = "The step didn't finish starting. Check where you are before you save.",
        no_gather_route = "This step isn't ready yet: it can't bring your party along.",
        gather_failed = "Your party didn't join you, so the step wasn't started. Use Chapter Select before you save.",
        party_left_behind = "Your party was left behind. Don't save: use Chapter Select to start the chapter again.",
        chapter_select_closed = "Open Chapter Select from the main menu first.",
        pak_without_location_rows = "Story Steps data is out of date. Reinstall Chapter Select Plus.",
        no_location_jump_row = "Story Steps data is out of date. Reinstall Chapter Select Plus.",
        location_jump_not_seen = "Chapter Select didn't start the step. Close the menu and try again.",
        wrong_row_jumped = "A different step started. Use Chapter Select again before you save.",
        apply_failed = "The step's story state wasn't set. Use Chapter Select again before you save.",
    },
}
local function english_as_103()
    eq(model_module.say("ok"), EN_103.ok)
    eq(model_module.say("no_steps", {n = 4}), EN_103.no_steps_4)
    eq(model_module.say("locked", {n = 4}), EN_103.locked_4)
    eq(model_module.say("menu_locked"), EN_103.menu_locked)
    for reason, text in pairs(EN_103.reasons) do eq(model_module.reason_text(reason), text, reason) end
    eq(model_module.say("back"), "Back")
end
test("language: English is 1.0.3's text, byte for byte, with no game word fetched", function()
    english_as_103() -- before main.lua hands over the game's language (offline: English)
    with_lang({[game_lang.PROBE] = "Yes"}, nil, function(asked)
        english_as_103()
        for _, key in ipairs(asked) do eq(key, game_lang.PROBE, "only the language is asked") end
    end)
    with_lang(JA, "en", function(asked)
        english_as_103(); eq(#asked, 0, "language=en: the game isn't asked")
    end)
end)
test("language: Japanese messages, the game's own words in them", function()
    with_lang(JA, nil, function()
        eq(model_module.say("ok"), "ＯＫ"); eq(model_module.say("back"), "戻る", "the button tag goes")
        eq(model_module.say("locked", {n = 4}), "CHAPTER 4のスキルブックをすべて入手すると、ステップを選べるようになります。")
        eq(model_module.say("no_steps", {n = 4}), "CHAPTER 4には、まだ選べるステップがありません。")
        eq(model_module.reason_text("chapter_select_closed"), "先にメインメニューから「CHAPTER SELECT」を開いてください。")
        eq(model_module.say("menu_locked"), "少し歩くか、次のイベントやバトルが始まると、メインメニューを開けるようになります。")
        eq(model_module.reason_text("something_new"), "ステップを開始できませんでした。セーブする前に現在地を確認してください。")
        eq(model_module.reason_text("location_jump_cancelled"), nil)
        for reason in pairs(EN_103.reasons) do
            local t = model_module.reason_text(reason)
            assert(not t:find("[{}]"), reason .. ": a value left unfilled: " .. t)
            assert(t:find("\227\129[\128-\191]") or t:find("\227\130[\128-\191]") or t:find("\227\131[\128-\191]"),
                reason .. ": no kana: " .. t)
        end
        -- The steps page's notices go through the game's message window with the game's OK.
        local g = fake_game()
        local m = menu_module.new({game = g, core = fake_core(), steps = steps_of(0)})
        assert(m:notify(model_module.say("locked", {n = 4})))
        eq(g.open.options[1], "ＯＫ"); assert(g.open.body:find("スキルブック", 1, true), g.open.body)
        g.picked = 0; m:tick(1)
        m = menu_module.new({game = g, core = fake_core(nil, "requires_flag_unset"), steps = steps_of(3)})
        m:open(4, {location = true, cell = 3}); g.picked = 1; m:tick(1); g.picked = 0; m:tick(2); m:tick(3)
        assert(g.open.body:find("デートパートナー", 1, true), g.open.body)
    end)
end)
test("language: Japanese without the game's words falls back to ours; settings choose", function()
    with_lang({[game_lang.PROBE] = "はい"}, nil, function()
        eq(model_module.say("ok"), "ＯＫ")
        eq(model_module.say("locked", {n = 12}), "CHAPTER 12のスキルブックをすべて入手すると、ステップを選べるようになります。")
        eq(model_module.reason_text("wrong_chapter"), "先に「CHAPTER SELECT」でこの章を選んでください。")
    end)
    with_lang({}, "ja", function()
        eq(model_module.reason_text("in_battle"), "バトル中は使用できません。", "language=ja with a silent game")
    end)
    with_lang({}, nil, function() eq(model_module.say("ok"), "OK", "no answer yet: English") end)
end)
test("language: other languages keep English sentences and take the game's OK and Back", function()
    with_lang({[game_lang.PROBE] = "Oui", ["$minigame_cardgame_cardbout_cannot_start_yes"] = "OK",
               ["$menu_button_guide_00_130_001"] = "<button=cancel> Retour", ["$chapter_number_0004"] = "Chapitre 4"},
        nil, function()
        eq(model_module.say("locked", {n = 4}), EN_103.locked_4)
        eq(model_module.say("back"), "Retour")
    end)
end)
test("language: every word has English and Japanese; every core reason has a sentence", function()
    for name, w in pairs(model_module.WORDS) do
        assert(type(w.en) == "string" and w.en ~= "", name .. ": no English")
        assert(type(w.ja) == "string" and w.ja ~= "", name .. ": no Japanese")
        local function names(t) local s = {} for v in t:gmatch("{([%w_]+)}") do s[#s + 1] = v end return s end
        for _, v in ipairs(names(w.en)) do eq(v, "n", name .. ": English takes only {n}") end
        for _, v in ipairs(names(w.ja)) do
            assert(v == "n" or v == "chapter" or v == "cs" or v == "main_menu" or v == "manuscripts", name .. ": {" .. v .. "}")
        end
    end
    for reason, word in pairs(model_module.REASONS) do assert(model_module.WORDS[word], reason .. " -> " .. word) end
end)

-- Confirm and Back on the menu (csp/presses.lua) ------------------------------------------------------------------
local presses_module = require("csp.presses")
local function new_presses()
    local w = {t = 100, left = 0}
    w.page, w.browse = page_module.new(), browse_module.new()
    w.p = presses_module.new{page = w.page, browse = w.browse, now = function() return w.t end,
        opens = function(n) return n == 2 or n == 10 end, leave_waiting = function() w.left = w.left + 1 end}
    function w.enter(n)
        local cat = fake_catalogue({A = {lj_index = 29, title_id = "$a"}, B = {lj_index = 30, title_id = "$b"}})
        w.page:enter(n, n - 1, {{row = "A"}, {row = "B"}}, cat)
    end
    return w, w.p
end
test("presses: Confirm on a chapter with a page is noted and kept from the game; others are vanilla", function()
    local w, p = new_presses()
    eq(p:press(4, 1), nil); eq(p:take(), nil)
    eq(p:press(1, 1), true); eq(p:press(4, 1), true, "dropped until the page is there")
    local note = p:take(); eq(note.kind, "open"); eq(note.chapter, 2); eq(p:take(), nil)
    eq(p:press(1, 0), nil, "still opening"); eq(p:press(1, 2), nil, "closing"); eq(p:press(1, nil), nil, "state unknown")
    eq(p:press(40, 1), nil, "one of the pak's rows")
end)
test("presses: on the page a step is noted, the first cell is the chapter; every press ends an earlier wait", function()
    local w, p = new_presses()
    w.enter(2)
    eq(p:press(0, 1), 1); eq(p:press(2, 1), true); eq(p:take().row, "B"); eq(w.left, 2)
    eq(p:press(1, nil), true, "also when the state can't be read"); p:take()
    p:pass(function() eq(p:press(30, 1), nil, "the core's own press") end)
    eq(pcall(p.pass, p, function() error("x") end), false); eq(p.passing, nil)
end)
test("presses: the Confirm that opened a page isn't a step press", function()
    local w, p = new_presses()
    p:press(9, 1); p:take(); w.enter(10)
    w.t = w.t + 1; eq(p:press(9, 1), true); eq(p:take(), nil)
    p:press(1, 1); eq(p:take().row, "A", "another cell is a real press")
    w, p = new_presses(); p:press(1, 1); p:take(); w.enter(2)
    w.t = w.t + 2; eq(p:press(1, 1), true); eq(p:take().row, "A", "later it is real")
end)
test("presses: Back is ours on the page only, and while the key is held", function()
    local w, p = new_presses()
    eq(p:back(0, 1), nil); eq(p:back(1, 1), nil)
    w.enter(2)
    eq(p:back(0, 2), nil, "closing")
    eq(p:back(0, 1), true); eq(p:take().kind, "back"); w.page:exit()
    eq(p:back(1, 1), true, "held"); eq(p:back(0, 1), nil, "pressed again: vanilla")
end)
test("presses: the page's cells are drawn and described as their rows", function()
    local w, p = new_presses()
    eq(p:setup(1), nil); eq(p:highlight(3), nil); eq(w.browse.cell, 3)
    w.enter(2)
    eq(p:setup(1), 29); eq(p:highlight(2), 30); eq(w.browse.cell, 3, "the chapter highlighted before stays known")
end)
test("steps page: has_page says which chapters Confirm may open", function()
    local cat = fake_catalogue({A = {lj_index = 29, title_id = "$a"}, D = {lj_index = 32, title_id = ""}})
    eq(page_module.has_page({{row = "A"}}, cat), true)
    eq(page_module.has_page({{row = "D"}}, cat), false, "no official name")
    eq(page_module.has_page({}, cat), false)
end)

-- a chapter's Hard manuscripts unlock its steps (csp/manuscripts.lua) ---------------------------------------------
local manuscripts_module = require("csp.manuscripts")
test("manuscripts: a chapter counts the ones the player doesn't hold", function()
    local m = manuscripts_module.parse("# x\nchapter_no\titem_ids\tbosses\n11\t4046,4047\tA; B\n3\t3995\tC\n")
    local held = {[4047] = true, [3995] = true}
    local function owned(id) return held[id] == true end
    eq(m:missing(11, owned), 1, "one of two held")
    eq(m:missing(3, owned), 0, "all held: the steps open")
    eq(m:missing(6, owned), 0, "a chapter without a row has none to collect")
end)
test("manuscripts: the shipped table has all 29, in all 14 chapters", function()
    local f = assert(io.open("ChapterSelectPlus/manuscripts.tsv"))
    local m = manuscripts_module.parse(f:read("a")); f:close()
    local n, chapters = 0, 0
    for _, list in pairs(m.by_chapter) do n = n + #list; chapters = chapters + 1 end
    eq(n, 29, "29 Hard manuscripts"); eq(chapters, 14, "every chapter has one")
end)

return table.concat(results, "\n")
