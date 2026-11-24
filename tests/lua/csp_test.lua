-- Offline tests for Chapter Select Plus. STEPS_TEXT is set by the runner to the generated steps.tsv.
local steps_module = require("csp.steps")
local model_module = require("csp.model")
local trigger_module = require("csp.trigger")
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
    eq(s.count, 149, "all candidates")
    eq(#s:of(2), 10); eq(#s:of(13), 51); eq(#s:of(1), 0)
    eq(s:of(2)[2].row, "Chapt_0002_030"); eq(s:of(2)[2].label, "Kalm: climb the tower")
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
test("stay, or closing the first page, closes the menu", function()
    local m = model_module.new(2, fake_steps(3)); m:window()
    eq(m:choose(0).kind, "close")
    m = model_module.new(2, fake_steps(3)); m:window()
    eq(m:choose(nil).kind, "close")
end)
test("results: failures and a locked menu get a message, a clean jump none", function()
    local m = model_module.new(2, fake_steps(3))
    eq(m:result({ok = true, main_menu = "enabled"}), nil)
    assert(m:result({ok = true, main_menu = "locked"}):find("main menu", 1, true))
    eq(m:result({ok = false, reason = "return_pending"}), model_module.REASONS.return_pending)
    assert(m:result({ok = false, reason = "something_new"}):find("something_new", 1, true))
    eq(m:choose(0).kind, "close", "OK on a message closes")
end)

-- trigger ----------------------------------------------------------------------------------------------------------
test("trigger: offers the picked chapter once it has started and stayed ready", function()
    local t = trigger_module.new(function(n) return n * 1000 end)
    eq(t:tick(0, {progress = 12980, ready = true}), nil, "nothing pending")
    t:on_pressed(1, 10) -- cell 1 = Chapter 2
    eq(t:tick(11, {progress = 12980, ready = true}), nil, "still loading")
    eq(t:tick(40, {progress = 2000, ready = false}), nil, "arrived, not ready")
    eq(t:tick(41, {progress = 2000, ready = true}), nil, "ready, not long enough")
    eq(t:tick(44, {progress = 2000, ready = true}), 2, "offered")
    eq(t:tick(45, {progress = 2000, ready = true}), nil, "only once")
end)
test("trigger: a pick that leads nowhere expires", function()
    local t = trigger_module.new(function(n) return n * 1000 end)
    t:on_pressed(2, 0)
    eq(t:tick(trigger_module.EXPIRE_S + 1, {progress = 3000, ready = true}), nil)
    eq(t.pending, nil)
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
    eq(#c.jumps, 0); eq(g.open.body, model_module.REASONS.in_battle); eq(g.paused_flag, true)
    g.picked = 0; m:tick(4)
    eq(m:is_open(), false); eq(g.paused_flag, false)
end)
test("menu: a locked main menu after the jump is explained", function()
    local g, c = fake_game(), fake_core({ok = true, main_menu = "locked"})
    local m = menu_module.new({game = g, core = c, steps = steps_of(3)})
    m:open(2); g.picked = 1; m:tick(1); g.picked = 0; m:tick(2); m:tick(3)
    eq(g.open.body, model_module.MENU_LOCKED)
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
test("menu: nothing to offer, or a pending rematch, opens nothing", function()
    local g = fake_game()
    local m = menu_module.new({game = g, core = fake_core(), steps = steps_of(0)})
    eq(m:open(2), false)
    local c = fake_core(); function c:allows() return false, "return_pending" end
    m = menu_module.new({game = g, core = c, steps = steps_of(3)})
    eq(m:open(2), false); eq(#g.shown, 0)
end)

return table.concat(results, "\n")
