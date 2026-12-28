-- The whole mod as installed: Scripts/main.lua with the real Story Steps core, over stand-ins for the DLL's two modules and the Lua host.
-- END (set by run_tests.py) is a game's End folder with both mods and the core's pak in place.
local results = {}
local function test(name, fn)
    local ok, err = pcall(fn)
    results[#results + 1] = (ok and "ok   " or "FAIL ") .. "main: " .. name .. (ok and "" or (": " .. tostring(err)))
end
local function eq(a, b, msg)
    if a ~= b then error(string.format("%s: expected %s, got %s", msg or "value", tostring(b), tostring(a)), 2) end
end
local MOD = END .. "\\Mods\\ChapterSelectPlus\\"

local function with_mod(opts, fn)
    local loaded, path, clock, printed = {}, package.path, os.clock, print
    for k in pairs(package.loaded) do loaded[k] = true end
    -- w: the game. cells: what the list shows; sel: its highlight; pressed: the cells the game itself went on with.
    local w = {t = 100, cells = 388, desired = 14, sel = 0, open = false, state = 1, pressed = {}, logs = {}, binds = {}, down = {}, held = 1,
        progress = 5000, shared = {}, windows = 0, rows = {}}
    local h -- what main.lua gave watch()
    function w.press(cell)
        local answer = h.press(cell, w.state)
        if answer == true then return end
        w.pressed[#w.pressed + 1] = answer or cell
    end
    function w.highlight(cell) w.sel = cell; w.told = h.highlight(cell); if w.on_menu then w.on_menu("highlight", cell) end end
    function w.back(is_repeat)
        if not h.back(is_repeat and 1 or 0, w.state) then w.open = false end
    end
    function w.draws(cell) return h.setup(cell) or cell end
    local none = function() return nil end
    local function module(t) return setmetatable(t, {__index = function() return none end}) end
    local core = module{
        version = 1, progress = function() return w.progress end, menu_open = function() return w.open end, selected = function() return w.sel end,
        menu_sizes = function() if w.open then return w.cells, w.desired, "List", 0, 0 end end,
        show_cells = function(cells, desired) w.cells, w.desired = cells, desired or w.desired; return true end,
        select = function(i) w.highlight(i); return true end,
        press = function(i) w.press(i); return true end,
        row_name = function(i) return w.rows[i] end,
        template_size = function() return 14 end, presize_menus = function() return 0 end,
        on_menu = function(f) w.on_menu = f; return true end,
        shared = function(k) return w.shared[k] end, share = function(k, v) w.shared[k] = v; return true end,
        item_count = function() return w.held end, loading_screens = function() return 0 end, pawn_id = function() return "P" end,
        streaming = none,
    }
    local csp = module{
        watch = function(t) h = t; return opts.list ~= false, true end,
        show = function(body) w.windows = w.windows + 1; w.message = body; return w.windows end,
        closed = function() return w.message == nil end, selected = function() return 0 end, hide = function() w.message = nil; return true end,
        is_down = function(key) return w.down[key] == true end, text = function(key) return key end,
    }
    package.preload["storysteps.native"], package.preload["csp.native"] = function() return core end, function() return csp end
    os.clock = function() return w.t end
    print = function(m) w.logs[#w.logs + 1] = tostring(m) end
    local loops = {}
    Key = {TAB = 9, ESCAPE = 27, BACKSPACE = 8, F8 = 119}
    RegisterKeyBind = function(key, f) w.binds[key] = f end
    LoopAsync = function(_, f) loops[#loops + 1] = f end
    function w.run(seconds)
        for _ = 1, math.ceil((seconds or 0.05) / 0.05 - 0.001) do
            w.t = w.t + 0.05
            for _, f in ipairs(loops) do assert(f() ~= true, "the loop ended") end
        end
    end
    function w.log() return table.concat(w.logs, "\n") end
    function w.open_menu(cell)
        w.open, w.cells = true, 388
        w.on_menu("new"); w.highlight(cell); w.run(1.5)
    end
    local ok, err = pcall(function()
        local f = assert(io.open(MOD .. "Scripts\\main.lua", "rb"))
        local source = f:read("a"); f:close()
        assert(load(source, "@" .. MOD .. "Scripts\\main.lua"))()
        w.catalogue = require("storysteps.catalogue")
        for line in io.lines(END .. "\\Mods\\StoryStepsCore\\catalogue.tsv") do -- the pak's rows by their place in the menu
            local row, index = line:match("^(Chapt_[%w_]+)\t"), tonumber((line:match("\t[%w_]+_L\t(%d+)\t")))
            if row and index then w.rows[index] = "SSC_LJ_" .. row end
        end
        fn(w)
        assert(not w.log():find("rror", 1, true), w.log())
    end)
    package.preload["storysteps.native"], package.preload["csp.native"] = nil, nil
    os.clock, print, package.path = clock, printed, path
    for k in pairs(package.loaded) do if not loaded[k] then package.loaded[k] = nil end end
    if not ok then error(err, 0) end
end

test("starts, runs the core's duties, and hides the extra rows", function()
    with_mod({}, function(w)
        assert(w.log():find("version 1.1.0, core 0.4.0", 1, true), w.log())
        eq(w.shared["StoryStepsCore.Version"], "0.4.0"); eq(w.shared["StoryStepsCore.PakInstalled"], "1")
        w.open_menu(4)
        eq(w.cells, 14)
    end)
end)
test("Confirm opens a chapter's page, its cells are the step rows, Back returns, Back again leaves", function()
    with_mod({}, function(w)
        w.open_menu(4)
        w.press(4); eq(#w.pressed, 0, "the game doesn't get the Confirm"); eq(w.cells, 14, "nothing changes inside the press")
        w.press(4); eq(#w.pressed, 0, "nor a second one before the page is there")
        w.run()
        assert(w.cells ~= 14, "the page is up"); eq(w.sel, 1); assert(w.told >= 14, "the panel shows a step's row")
        eq(w.draws(0), 4, "the first cell is the chapter itself"); assert(w.rows[w.draws(1)]:find("Chapt_0005", 1, true))
        w.back(); w.run()
        eq(w.open, true); eq(w.cells, 14); eq(w.sel, 4); eq(w.draws(1), 1)
        w.back(true); eq(w.open, true, "the key still held")
        w.back(); eq(w.open, false)
    end)
end)
test("the chapter's own cell on its page is vanilla", function()
    with_mod({}, function(w)
        w.open_menu(4); w.press(4); w.run(3); w.press(0)
        eq(table.concat(w.pressed, ","), "4")
    end)
end)
test("a step: checked first, then its own row is pressed, once", function()
    with_mod({}, function(w)
        w.open_menu(4); w.press(4); w.run(3)
        local row = w.draws(2)
        w.press(2); eq(#w.pressed, 0); w.press(2); w.run()
        eq(table.concat(w.pressed, ","), tostring(row)); eq(w.windows, 0)
    end)
end)
test("a refused step shows its reason and presses nothing", function()
    with_mod({}, function(w)
        w.open_menu(4); w.press(4); w.run(3)
        w.rows[w.draws(2)] = "SSC_LJ_SomethingElse"
        w.press(2); w.run()
        eq(#w.pressed, 0); eq(w.windows, 1); assert(#w.message > 0)
    end)
end)
test("Y and Tab open and close the page, also a second time", function()
    with_mod({}, function(w)
        w.open_menu(4)
        w.down.Gamepad_FaceButton_Top = true; w.run(0.2); assert(w.cells ~= 14, "Y opens")
        w.down.Gamepad_FaceButton_Top = nil; w.run(0.2)
        w.binds[Key.TAB](); w.run(0.2); eq(w.cells, 14, "Tab closes")
        w.binds[Key.TAB](); w.run(0.2); assert(w.cells ~= 14, "Tab opens")
    end)
end)
test("a chapter whose manuscripts are missing: Confirm is vanilla, Y says why", function()
    with_mod({}, function(w)
        w.held = 0
        w.open_menu(4); w.press(4); w.run()
        eq(table.concat(w.pressed, ","), "4"); eq(w.cells, 14); eq(w.windows, 0)
        w.down.Gamepad_FaceButton_Top = true; w.run(0.2); eq(w.windows, 1)
    end)
end)
test("a menu that is still opening, or whose state can't be read, keeps its own Confirm", function()
    for _, state in ipairs({0, "none"}) do
        with_mod({}, function(w)
            w.state = state ~= "none" and state or nil
            w.open_menu(4); w.press(4); w.run()
            eq(table.concat(w.pressed, ","), "4"); eq(w.cells, 14)
        end)
    end
end)
test("closing the menu ends the page; the next one starts with the chapters", function()
    with_mod({}, function(w)
        w.open_menu(4); w.press(4); w.run(3)
        w.open = false; w.run(0.2)
        eq(w.draws(1), 1)
        w.open_menu(2); eq(w.cells, 14)
    end)
end)
test("nothing is offered when the list's events can't all be watched", function()
    with_mod({list = false}, function(w)
        w.open_menu(4)
        w.down.Gamepad_FaceButton_Top = true; w.run(0.2); eq(w.cells, 14)
    end)
end)
return table.concat(results, "\n")
