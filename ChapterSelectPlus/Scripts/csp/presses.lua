-- What Confirm and Back do on the vanilla Chapter Select, and which row each cell shows while a steps page is open.
-- Pure Lua: the DLL calls setup, highlight, press and back as the game runs those events (native/src/menu.cpp), and
-- main.lua acts on what they noted in its next tick (take()). Answers: a number is the cell the game goes on with,
-- true on press or back means the game doesn't get it, nil leaves it as it is.
local M = {}
M.__index = M
M.OPEN, M.CLOSING = 1, 2 -- the menu's state byte
-- The Confirm that opened a chapter's page can reach the menu a second time, after the page is built, as a press on the
-- cell with the chapter's number (2026-12-03, Evidence-20261202d s10010: a second later). Seconds it is dropped for.
M.OPEN_ECHO = 1.8

-- deps: page (csp/steps_page.lua), browse (csp/browse.lua), opens(chapter_no) -> whether Confirm opens that chapter's
-- steps, now() -> seconds, leave_waiting() (the player chose something else than a step waiting on the game's questions).
function M.new(deps)
    local self = setmetatable({}, M)
    for k, v in pairs(deps) do self[k] = v end
    return self
end

-- note: {kind = "open", chapter =} | {kind = "step", row =} | {kind = "back"}. Until main.lua has acted on it, further
-- presses are dropped: the cells are about to change.
local function noted(self, note) self.note = note; return true end
function M:take()
    local note = self.note
    self.note = nil
    return note
end

function M:setup(cell) return self.page:map(cell) end

function M:highlight(cell)
    if self.page.active then return self.page:map(cell) end
    self.browse:on_highlight(cell)
end

function M:press(cell, state)
    if self.passing or state == M.CLOSING then return nil end -- the core's or our own press, or one the game ignores
    if self.note then return true end
    if self.page.active then
        local opened = self.opened
        if opened and cell == opened.cell and self.now() - opened.at < M.OPEN_ECHO then
            self.opened = nil
            return true
        end
        self.leave_waiting()
        local row = self.page:step_at(cell)
        if row then return noted(self, {kind = "step", row = row}) end
        return self.page:map(cell) -- the chapter's own start, as vanilla
    end
    if cell >= self.browse.VANILLA_ROWS then return nil end
    self.leave_waiting()
    if state == M.OPEN and self.opens(cell + 1) then
        self.opened = {cell = cell, at = self.now()}
        return noted(self, {kind = "open", chapter = cell + 1})
    end
end

-- Back on the steps page returns to the chapters; the key's repeats while it is held go nowhere.
function M:back(is_repeat, state)
    if is_repeat == 1 then return self.holding_back end
    self.holding_back = nil
    if state ~= M.OPEN or not (self.note or self.page.active) then return nil end
    self.holding_back = true
    if not self.note then self.note = {kind = "back"} end
    return true
end

-- Run fn with presses going straight to the game.
function M:pass(fn)
    self.passing = true
    local ok, err = pcall(fn)
    self.passing = nil
    if not ok then error(err, 0) end
end

return M
