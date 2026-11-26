-- The expand button on the vanilla Chapter Select list (owner, 2026-11-25): highlight a chapter, press the button,
-- and that chapter's steps open on a page of their own (the step menu, csp/menu.lua, in location mode). Confirm on a
-- chapter stays vanilla. Pure Lua: the caller feeds it the menu's highlight hook and its reads.
--
-- The list also holds one hidden cell per story step (the Story Steps core's location rows, after the 14 chapters).
-- want_hide() asks the caller to hide them (core:hide_location_rows()) once the menu has been open HIDE_AFTER
-- seconds: hiding while the list was still drawing its cells crashed the game (2026-11-26, 0.5 s after it opened),
-- while hiding a settled list never did (2026-11-25, 12 times).
local M = {}
M.__index = M
M.VANILLA_ROWS = 14
M.HIDE_AFTER = 1.0

function M.new()
    return setmetatable({cell = nil, active = false, was_down = nil, opened_at = nil, hidden = false}, M)
end

-- UEndChapterSelectMenu:OnChapterListSelectedIndexChanged(CellIndex): the highlighted cell (0 = Chapter 1). It also
-- fires as the menu opens, which starts the caller's reads.
function M:on_highlight(cell)
    self.cell = tonumber(cell)
    self.active = true
end

-- menu_open: the vanilla Chapter Select is open (read by the caller); down: an expand key is held (the pad, by
-- polling); tapped: a keyboard expand key was pressed since the last tick (a key bind); now: seconds.
-- Returns the chapter number to expand, once per press; nil otherwise. A key already held when the list is first
-- seen is not a press.
function M:tick(menu_open, down, now, tapped)
    if not menu_open then
        self.cell, self.active, self.was_down, self.opened_at, self.hidden = nil, false, nil, nil, false
        return nil
    end
    self.opened_at = self.opened_at or now
    local pressed = (down and self.was_down == false) or tapped == true
    self.was_down = down and true or false
    if pressed and self.cell and self.cell >= 0 and self.cell < M.VANILLA_ROWS then return self.cell + 1 end
    return nil
end

-- True once per opening of the menu, HIDE_AFTER seconds after it was first seen open.
function M:want_hide(now)
    if self.hidden or not self.opened_at or not now or now - self.opened_at < M.HIDE_AFTER then return false end
    self.hidden = true
    return true
end

return M
