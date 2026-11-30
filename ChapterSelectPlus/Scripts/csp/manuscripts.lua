-- Each chapter's Hard manuscripts (manuscripts.tsv, tools/build_manuscripts.py). Owner, 2026-11-30: a chapter's steps
-- page opens only once the player holds every manuscript its bosses give on Hard; the counts show on the vanilla
-- chapter list only, never on the steps. Pure Lua.
local M = {}
M.__index = M

function M.parse(text)
    local self = setmetatable({by_chapter = {}}, M)
    for line in ((text or "") .. "\n"):gmatch("(.-)\r?\n") do
        if line ~= "" and line:sub(1, 1) ~= "#" and not line:find("^chapter_no\t") then
            local ch, ids = line:match("^(%d+)\t([^\t]*)")
            if ch then
                local list = {}
                for id in ids:gmatch("%d+") do list[#list + 1] = tonumber(id) end
                self.by_chapter[tonumber(ch)] = list
            end
        end
    end
    return self
end

-- How many of chapter_no's manuscripts the player doesn't hold. owned(id) -> true when held.
function M:missing(chapter_no, owned)
    local n = 0
    for _, id in ipairs(self.by_chapter[chapter_no] or {}) do
        if not owned(id) then n = n + 1 end
    end
    return n
end

return M
