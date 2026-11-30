-- What the step menu's windows say and what each choice does. Pure Lua: no game calls.
--
-- Screens: "list" (the chapter's steps, a page at a time), "confirm" (one step), "message" (a result to read).
-- choose(index) takes the 0-based row the window returned (nil: closed with no choice) and returns an action:
--   {kind="show"}            show the model's current window
--   {kind="jump", step=...}  start the step
--   {kind="stay"}            "From the start of the chapter" (in the field: close; on Chapter Select: the chapter)
--   {kind="close"}           close the menu, nothing started
-- location: opened from the vanilla Chapter Select (the expand button); the step starts through the game's own
-- location jump, with Chapter Select's usual questions.
local M = {}
M.__index = M
M.PAGE = 10

M.TEXT = {
    list_body = "Chapter %d: where should the story continue?",
    list_body_paged = "Chapter %d: where should the story continue? (%d/%d)",
    stay = "From the start of the chapter",
    more = "Later steps...",
    earlier = "Earlier steps...",
    confirm_body = "Continue the story from:\n%s\n\nYour levels, gear and items stay as they are, as with Chapter Select.",
    confirm_body_location = "Continue the story from:\n%s\n\nChapter Select's usual questions come next. Your levels, "
        .. "gear and items stay as they are.",
    start = "Start here",
    back = "Back",
    ok = "OK",
    no_steps = "Chapter %d has no story steps to choose from yet.",
    locked = "Chapter %d's steps open once you hold all of its manuscripts (from its bosses on Hard).",
}

-- Messages for a jump that didn't happen or needs a word (reasons from the Story Steps core's jump).
M.REASONS = {
    return_pending = "A Boss Rematch is in progress. Return from it first.",
    pak_missing = "Story Steps data is missing (StoryStepsCore_P). Reinstall Chapter Select Plus.",
    game_paused = "The game is paused. Close the menu and try again.",
    in_battle = "Not during a battle.",
    not_stable = "The game is still busy. Try again in a moment.",
    no_field_control = "The game is still busy. Try again in a moment.",
    not_ready = "The game didn't settle after the step started. Check where you are before you save.",
    start_point_not_loaded = "That step is in another area. It can't be started from here.",
    wrong_chapter = "Pick this chapter in Chapter Select first.",
    already_at_step = "You are already at this step.",
    placed_far_from_start = "The step started, but you weren't placed at its start. Check where you are before you save.",
    setup_changed = "The step started, but something of yours changed. Please report it.",
    jump_stalled = "The step didn't finish starting. Check where you are before you save.",
    -- The party left behind (Story Steps core 0.1.6): saving in that state can crash the game.
    no_gather_route = "This step isn't ready yet: it can't bring your party along.",
    gather_failed = "Your party didn't join you, so the step wasn't started. Use Chapter Select before you save.",
    party_left_behind = "Your party was left behind. Don't save: use Chapter Select to start the chapter again.",
    -- From Chapter Select (the game's own location jump, Story Steps core 0.2.0).
    chapter_select_closed = "Open Chapter Select from the main menu first.",
    pak_without_location_rows = "Story Steps data is out of date. Reinstall Chapter Select Plus.",
    no_location_jump_row = "Story Steps data is out of date. Reinstall Chapter Select Plus.",
    location_jump_not_seen = "Chapter Select didn't start the step. Close the menu and try again.",
    wrong_row_jumped = "A different step started. Use Chapter Select again before you save.",
    apply_failed = "The step's story state wasn't set. Use Chapter Select again before you save.",
}
-- Reasons that need no message: the player backed out of Chapter Select's questions.
M.QUIET = {location_jump_cancelled = true}
M.FALLBACK = "Couldn't start that step (%s)."
M.MENU_LOCKED = "The main menu opens again once you walk on or the next scene or fight has started."

function M.new(chapter_no, steps, location)
    return setmetatable({chapter_no = chapter_no, steps = steps, location = location == true, page = 1, screen = "list",
        pick = nil, msg = nil}, M)
end

function M:pages() return math.max(1, math.ceil(#self.steps / M.PAGE)) end

-- The window to show now: {screen=, body=, options={...}}. On the list screen, rows map to self.rows.
function M:window()
    if self.screen == "confirm" then
        local text = self.location and M.TEXT.confirm_body_location or M.TEXT.confirm_body
        return {screen = "confirm", body = string.format(text, self.pick.label),
            options = {M.TEXT.start, M.TEXT.back}}
    end
    if self.screen == "message" then
        return {screen = "message", body = self.msg, options = {M.TEXT.ok}}
    end
    local pages = self:pages()
    local body = pages > 1 and string.format(M.TEXT.list_body_paged, self.chapter_no, self.page, pages)
        or string.format(M.TEXT.list_body, self.chapter_no)
    local options, rows = {}, {}
    local function add(text, action) options[#options + 1] = text; rows[#rows + 1] = action end
    if self.page == 1 then add(M.TEXT.stay, {kind = "stay"}) end
    local first = (self.page - 1) * M.PAGE + 1
    for i = first, math.min(#self.steps, first + M.PAGE - 1) do
        add(self.steps[i].label, {kind = "step", step = self.steps[i]})
    end
    if self.page < pages then add(M.TEXT.more, {kind = "page", to = self.page + 1}) end
    if self.page > 1 then add(M.TEXT.earlier, {kind = "page", to = self.page - 1}) end
    self.rows = rows
    return {screen = "list", body = body, options = options}
end

function M:choose(index)
    if self.screen == "message" then return {kind = "close"} end
    if self.screen == "confirm" then
        if index == 0 then return {kind = "jump", step = self.pick} end
        self.screen = "list"
        return {kind = "show"}
    end
    if index == nil then
        if self.page > 1 then self.page = self.page - 1; return {kind = "show"} end
        return {kind = "close"}
    end
    if not self.rows then self:window() end
    local row = self.rows[index + 1]
    if not row then return {kind = "close"} end
    if row.kind == "stay" then return {kind = "stay"} end
    if row.kind == "page" then self.page = row.to; return {kind = "show"} end
    self.pick, self.screen = row.step, "confirm"
    return {kind = "show"}
end

-- After the core's jump: a message to show, or nil when there is nothing to say.
function M:result(r)
    local parts = {}
    if not r.ok then
        if M.QUIET[r.reason] then return nil end
        parts[#parts + 1] = M.REASONS[r.reason] or string.format(M.FALLBACK, tostring(r.reason))
    else
        if r.main_menu == "locked" then parts[#parts + 1] = M.MENU_LOCKED end
    end
    if #parts == 0 then return nil end
    self.screen, self.msg = "message", table.concat(parts, "\n\n")
    return self.msg
end

-- A message on its own (a refusal before the jump).
function M:message(text)
    self.screen, self.msg = "message", text
end

return M
