-- The expand button on the vanilla Chapter Select list (owner, 2026-11-25): highlight a chapter, press the button,
-- and that chapter's steps open on a page of their own (the step menu, csp/menu.lua, in location mode). Confirm on a
-- chapter stays vanilla. Pure Lua: the caller feeds it the menu's hooks and reads.
--
-- The list also holds one hidden cell per story step (the Story Steps core's location rows, after the 14 chapters).
-- When a cell past the chapters is set up, they are showing: need_hide asks the caller to hide them
-- (core:hide_location_rows()).
local M = {}
M.__index = M
M.VANILLA_ROWS = 14

function M.new()
    return setmetatable({cell = nil, active = false, was_down = nil, need_hide = false}, M)
end

-- UEndChapterSelectMenu:OnChapterListSelectedIndexChanged(CellIndex): the highlighted cell (0 = Chapter 1).
function M:on_highlight(cell)
    self.cell = tonumber(cell)
    self.active = true
end

-- UEndChapterSelectMenu:OnChapterListSetupItem(ItemWidget, CellIndex): a cell is being drawn.
function M:on_setup(cell)
    self.active = true
    if (tonumber(cell) or 0) >= M.VANILLA_ROWS then self.need_hide = true end
end

-- menu_open: the vanilla Chapter Select is open (read by the caller); down: an expand key is held.
-- Returns the chapter number to expand, once per press; nil otherwise. A key already held when the list is first
-- seen is not a press.
function M:tick(menu_open, down)
    if not menu_open then
        self.cell, self.active, self.was_down, self.need_hide = nil, false, nil, false
        return nil
    end
    local pressed = down and self.was_down == false
    self.was_down = down and true or false
    if pressed and self.cell and self.cell >= 0 and self.cell < M.VANILLA_ROWS then return self.cell + 1 end
    return nil
end

return M
