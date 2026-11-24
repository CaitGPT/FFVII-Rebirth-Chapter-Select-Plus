-- When to offer the step list. Pure Lua.
--
-- The vanilla Chapter Select calls UEndChapterSelectMenu.OnChapterListPressedItem(CellIndex) when the player picks a
-- chapter (cell 0 = Chapter 1). The pick is remembered; the step list opens once the progress counter reads that
-- chapter's start and the game has been ready (not paused, field control, a pawn) for READY_S seconds. A pick that
-- never leads there (the player backed out) expires after EXPIRE_S.
local M = {}
M.__index = M
M.READY_S = 3
M.EXPIRE_S = 600

-- chapter_start(chapter_no) -> the progress value at that chapter's start (the Type 0 row's SortValue).
function M.new(chapter_start)
    return setmetatable({chapter_start = chapter_start, pending = nil, ready_since = nil}, M)
end

function M:on_pressed(cell, now)
    self.pending = {chapter_no = (tonumber(cell) or -1) + 1, at = now}
    self.ready_since = nil
end

-- read: {progress=, ready=bool}. Returns the chapter number to offer, once, or nil.
function M:tick(now, read)
    local p = self.pending
    if not p then return nil end
    if now - p.at > M.EXPIRE_S then self.pending = nil; return nil end
    local start = self.chapter_start(p.chapter_no)
    if not start or read.progress ~= start or not read.ready then self.ready_since = nil; return nil end
    self.ready_since = self.ready_since or now
    if now - self.ready_since < M.READY_S then return nil end
    self.pending, self.ready_since = nil, nil
    return p.chapter_no
end

return M
