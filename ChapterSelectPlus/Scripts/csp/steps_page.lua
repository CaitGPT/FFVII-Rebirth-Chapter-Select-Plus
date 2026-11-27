-- The steps page (owner, 2026-11-26): the vanilla Chapter Select list itself shows one chapter's steps. The pak's
-- per-step StoryJump rows carry each step's official name, summary and picture (Story tables), so the game draws
-- the cells and the right-hand panel; this module only says which row each cell shows. Pure Lua.
--
-- Cell 0 is the chapter's own row (its start, as vanilla); then one cell per offered step, in story order, one per
-- official name (rows the Story tables name alike are left out after the first). main.lua's hooks on the menu's
-- OnChapterListSetupItem / OnChapterListSelectedIndexChanged / OnChapterListPressedItem replace the cell index
-- with map(cell) while the page is active.
local M = {}
M.__index = M

function M.new() return setmetatable({active = false, rows = nil, chapter_no = nil}, M) end

-- The page's rows: the chapter's own row (cell), then one per offered step with an official name not seen before.
local function rows_for(chapter_cell, offered, catalogue)
    local rows, seen = {{cell = chapter_cell}}, {}
    for _, s in ipairs(offered or {}) do
        local c = catalogue:get(s.row)
        local title = c and c.title_id or ""
        if c and c.lj_index and title ~= "" and not seen[title] then
            seen[title] = true
            rows[#rows + 1] = {cell = c.lj_index, step = s.row}
        end
    end
    return rows
end

-- True when the chapter would get a page (at least one step besides its start): the native helper's Confirm opens
-- only those; the others keep vanilla Confirm.
function M.has_page(offered, catalogue) return #rows_for(0, offered, catalogue) >= 2 end

-- offered: the chapter's offered steps ({row=...}, in story order); catalogue: core.catalogue (get(row) ->
-- {lj_index=, title_id=}). Returns the number of cells, or nil, reason ("no_steps").
function M:enter(chapter_no, chapter_cell, offered, catalogue)
    local rows = rows_for(chapter_cell, offered, catalogue)
    if #rows < 2 then return nil, "no_steps" end
    self.active, self.rows, self.chapter_no = true, rows, chapter_no
    return #rows
end

function M:exit() self.active, self.rows, self.chapter_no = false, nil, nil end

-- The list row cell n draws (0-based), or nil when the page isn't active or n is past it.
function M:map(n)
    local r = self.active and self.rows[(tonumber(n) or -1) + 1]
    return r and r.cell or nil
end

-- The step row cell n starts, or nil (cell 0, the chapter's start, is vanilla).
function M:step_at(n)
    local r = self.active and self.rows[(tonumber(n) or -1) + 1]
    return r and r.step or nil
end

return M
