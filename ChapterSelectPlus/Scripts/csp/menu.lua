-- The step menu: shows the model's windows in the game's choice window, handles back, and starts the chosen step
-- through the Story Steps core. deps: game (csp/window.lua or a fake), core (storysteps.api object or a fake),
-- steps (csp/steps.lua), log(message). tick(now) runs on the game thread.
local model_module = require("csp.model")

local M = {}
M.__index = M
M.BACK_KEYS = {"Gamepad_FaceButton_Right"} -- B on the pad (read by polling)
-- Esc and Backspace: the keyboard isn't readable by polling while a menu has the focus (2026-11-26), so main.lua
-- binds them (UE4SS RegisterKeyBind) and calls back_key().
M.JUMP_DELAY = 0.5 -- seconds between closing the window (unpausing) and asking the core to jump

function M.new(deps)
    return setmetatable({game = deps.game, core = deps.core, steps = deps.steps, log = deps.log or function() end,
        model = nil, window = nil, paused_by_us = false, back_was = nil, jump_at = nil, jumping = false}, M)
end

function M:is_open() return self.model ~= nil end

-- A keyboard back key (Esc, Backspace) was pressed: handled on the next tick while a window is up.
function M:back_key() if self.model and self.window then self.kb_back = true end end

-- opts.location: opened from the vanilla Chapter Select (the expand button) with opts.cell the chapter's cell; steps
-- start through the game's own location jump (core:jump_via_location) and "From the start of the chapter" picks the
-- chapter there. Without it: in the field at the chapter's start (F8), steps start by the core's teleport jump.
function M:open(chapter_no, opts)
    if self.model then return false end
    opts = opts or {}
    local steps = self.steps:of(chapter_no)
    if #steps == 0 and not opts.location then
        self.log("open\tchapter " .. chapter_no .. ": no steps offered"); return false
    end
    local ok, why = self.core:allows("csp_menu")
    if not ok then self.log("open\trefused: " .. tostring(why)); return false end
    self.location, self.cell = opts.location == true, opts.cell
    self.model = model_module.new(chapter_no, steps, self.location)
    -- From Chapter Select, the expand button on a chapter with nothing to offer says so (the press isn't lost).
    if #steps == 0 then self.model:message(string.format(model_module.TEXT.no_steps, chapter_no)) end
    -- Chapter Select already pauses the game.
    if not self.location and not self.game.paused() then self.paused_by_us = self.game.pause(true) end
    self.back_was, self.kb_back = nil, false
    self.log("open\tchapter " .. chapter_no .. ", " .. #steps .. " steps" .. (self.location and ", from Chapter Select" or ""))
    return self:show()
end

-- A message on its own (the steps page: no steps to offer, or a step that didn't start cleanly). OK closes it.
function M:notify(text)
    if self.model then return false end
    self.location, self.cell = true, nil
    self.model = model_module.new(0, {}, true)
    self.model:message(text)
    self.back_was, self.kb_back = nil, false
    self.log("notify\t" .. tostring(text))
    return self:show()
end

-- The player is browsing Chapter Select again while a location jump waits on its questions: end that wait.
function M:cancel_waiting_jump()
    if self.jumping and self.location and self.core.cancel_location_jump then self.core:cancel_location_jump() end
end

function M:show()
    local w = self.model:window()
    local window, err = self.game.show(w.body, w.options)
    if not window then self.log("window\tnot shown: " .. tostring(err)); self:close("no window"); return false end
    self.window = window
    self.log("window\t" .. w.screen .. "\t" .. table.concat(w.options, " | "))
    return true
end

function M:close(why)
    if self.window and not self.game.closed(self.window) then self.game.hide(self.window) end
    self.window, self.model = nil, nil
    if self.paused_by_us then self.game.pause(false); self.paused_by_us = false end
    self.log("close\t" .. tostring(why))
end

function M:on_closed(choice)
    local action = self.model:choose(choice)
    self.log("chosen\t" .. tostring(choice) .. "\t" .. action.kind)
    if action.kind == "show" then return self:show() end
    if action.kind == "close" then return self:close("closed") end
    if action.kind == "stay" then
        local location, cell, g = self.location, self.cell, self.core.game
        self:close("stay")
        -- From Chapter Select: the chapter itself, as Confirm on it would (the vanilla questions follow).
        if location and cell and g and g.cs_press then
            local ok, err = g.cs_press(cell)
            self.log("stay\tchapter cell " .. tostring(cell) .. (ok and "" or (" failed: " .. tostring(err))))
        end
        return
    end
    if action.kind == "jump" then
        local step = action.step
        self.window = nil
        if self.paused_by_us then self.game.pause(false); self.paused_by_us = false end
        self.pending_step, self.jump_at = step, (self.now or 0) + M.JUMP_DELAY
        self.log("jump\tqueued " .. step.row)
    end
end

function M:start_jump()
    local step = self.pending_step
    self.pending_step, self.jump_at = nil, nil
    local ok, why, detail
    if self.location then ok, why, detail = self.core:check_location(step.row)
    else ok, why, detail = self.core:check(step.row) end
    if not ok then
        self.log("jump\trefused " .. step.row .. ": " .. tostring(why) .. " " .. tostring(detail))
        self.model:result({ok = false, reason = why})
        if not self.location and not self.game.paused() then self.paused_by_us = self.game.pause(true) end
        return self:show()
    end
    self.jumping = true
    self.log("jump\tstart " .. step.row .. (self.location and " (location jump)" or ""))
    local start = self.location and self.core.jump_via_location or self.core.jump
    start(self.core, step.row, nil, function(r)
        self.jumping = false
        self.log(string.format("jump\t%s %s %s placed_by=%s start_m=%s main_menu=%s", step.row,
            r.ok and "ok" or "failed", tostring(r.reason or ""), tostring(r.placed_by), tostring(r.start_m),
            tostring(r.main_menu)))
        if not self.model then return end
        if self.model:result(r) then
            if not self.game.paused() then self.paused_by_us = self.game.pause(true) end
            return self:show()
        end
        self:close("jumped")
    end)
end

function M:tick(now)
    self.now = now
    if not self.model then return false end
    if self.jump_at then
        if now >= self.jump_at then self:start_jump() end
        return true
    end
    if self.jumping or not self.window then return true end
    if self.game.closed(self.window) then
        self.back_was = nil
        self:on_closed(self.game.selected(self.window))
        return self.model ~= nil
    end
    -- Back (B, Esc, Backspace): pressed after being up. The window doesn't close on these keys itself.
    local down = next(self.game.system_keys_down(M.BACK_KEYS)) ~= nil
    local kb = self.kb_back
    self.kb_back = false
    if (down and self.back_was == false) or kb then
        self.game.hide(self.window)
        self.log("back\tkey")
        self:on_closed(nil)
    end
    self.back_was = down
    return self.model ~= nil
end

return M
