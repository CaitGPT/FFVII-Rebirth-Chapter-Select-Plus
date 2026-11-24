-- The steps Chapter Select Plus offers (steps.tsv beside the Scripts folder, built by tools/build_steps.py). Pure Lua.
local M = {}
M.__index = M

local function split(line)
    local out, start = {}, 1
    while true do
        local i = line:find("\t", start, true)
        if not i then out[#out + 1] = line:sub(start); return out end
        out[#out + 1] = line:sub(start, i - 1)
        start = i + 1
    end
end

-- text: the file's contents. opts.show_candidates: offer steps not yet checked in the game too (development).
function M.parse(text, opts)
    opts = opts or {}
    local self = setmetatable({by_chapter = {}, count = 0}, M)
    local header
    for line in (text .. "\n"):gmatch("(.-)\r?\n") do
        if line ~= "" and line:sub(1, 1) ~= "#" then
            local cells = split(line)
            if not header then header = cells
            else
                local r = {}
                for i, name in ipairs(header) do r[name] = cells[i] or "" end
                r.chapter_no, r.sort = tonumber(r.chapter_no), tonumber(r.sort)
                if r.status == "vetted" or (opts.show_candidates and r.status == "candidate") then
                    local list = self.by_chapter[r.chapter_no] or {}
                    list[#list + 1] = r
                    self.by_chapter[r.chapter_no] = list
                    self.count = self.count + 1
                end
            end
        end
    end
    for _, list in pairs(self.by_chapter) do table.sort(list, function(a, b) return a.sort < b.sort end) end
    return self
end

function M:of(chapter_no) return self.by_chapter[chapter_no] or {} end

return M
