-- What the step menu's windows say and what each choice does. Pure Lua: no game calls of its own (the words come
-- through the game_lang object main.lua hands to M.use, which asks the game for its language and its own words).
--
-- Screens: "list" (the chapter's steps, a page at a time), "confirm" (one step), "message" (a result to read).
-- choose(index) takes the 0-based row the window returned (nil: closed with no choice) and returns an action:
--   {kind="show"}            show the model's current window
--   {kind="jump", step=...}  start the step
--   {kind="stay"}            "From the start of the chapter" (in the field: close; on Chapter Select: the chapter)
--   {kind="close"}           close the menu, nothing started
-- location: opened from the vanilla Chapter Select (the expand button); the step starts through the game's own
-- location jump, with Chapter Select's usual questions.
local game_lang = require("game_lang")

local M = {}
M.__index = M
M.PAGE = 10

-- The F8 field list (development only, field_list=1 in settings.txt): English, like its English step labels.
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
}

-- What players see, in the game's text language (Options > Language Text & Audio; game_lang.lua). `key`: the game's
-- own word, fetched in the player's language (never in English: English players see `en` as written). `ja` without a
-- key is our own translation (marked "ours" for a native speaker's check). In `ja`, {chapter}, {cs}, {main_menu} and
-- {manuscripts} are the game's own words (M.say).
M.WORDS = {
    -- The game's words.
    ok = {en = "OK", key = "$minigame_cardgame_cardbout_cannot_start_yes", ja = "ＯＫ"},
    back = {en = "Back", key = "$menu_button_guide_00_130_001", ja = "戻る"},  -- "<button=cancel> Back": the tag goes
    chapter_select = {en = "Chapter Select", key = "$menu_mainmenu_0001_0006", ja = "CHAPTER SELECT"},
    main_menu = {en = "main menu", key = "$tutorial_Fld_01_0070", ja = "メインメニュー"},
    manuscripts = {en = "manuscripts", key = "$menu_mainmenu_0003_0012", ja = "スキルブック"},
    chapter_n = {en = "Chapter {n}", ja = "CHAPTER {n}"}, -- the game's $chapter_number_%04d (M.say)
    -- Ours.
    no_steps = {en = "Chapter {n} has no story steps to choose from yet.",
        ja = "{chapter}には、まだ選べるステップがありません。"}, -- ours
    locked = {en = "Chapter {n}'s steps open once you hold all of its manuscripts.",
        ja = "{chapter}の{manuscripts}をすべて入手すると、ステップを選べるようになります。"}, -- ours
    menu_locked = {en = "The main menu opens again once you walk on or the next scene or fight has started.",
        ja = "少し歩くか、次のイベントやバトルが始まると、{main_menu}を開けるようになります。"}, -- ours
    -- Any other reason the core gives (its code goes to csp-log.txt, not on screen).
    failed = {en = "That step couldn't be started. Check where you are before you save.",
        ja = "ステップを開始できませんでした。セーブする前に現在地を確認してください。"}, -- ours
    return_pending = {en = "A Boss Rematch is in progress. Return from it first.",
        ja = "Boss Rematchの再戦中です。再戦から戻ってから選んでください。"}, -- ours
    pak_missing = {en = "Story Steps data is missing (StoryStepsCore_P). Reinstall Chapter Select Plus.",
        ja = "Story Stepsのデータ（StoryStepsCore_P）が見つかりません。Chapter Select Plusを再インストールしてください。"}, -- ours
    game_paused = {en = "The game is paused. Close the menu and try again.",
        ja = "ゲームが一時停止しています。メニューを閉じてから、もう一度お試しください。"}, -- ours
    in_battle = {en = "Not during a battle.", ja = "バトル中は使用できません。"}, -- ours
    busy = {en = "The game is still busy. Try again in a moment.",
        ja = "ゲームの処理中です。しばらくしてから、もう一度お試しください。"}, -- ours
    not_ready = {en = "The game didn't settle after the step started. Check where you are before you save.",
        ja = "ステップ開始後、ゲームの状態が安定しませんでした。セーブする前に現在地を確認してください。"}, -- ours
    start_point_not_loaded = {en = "That step is in another area. It can't be started from here.",
        ja = "このステップは別のエリアにあるため、ここからは開始できません。"}, -- ours
    wrong_chapter = {en = "Pick this chapter in Chapter Select first.",
        ja = "先に「{cs}」でこの章を選んでください。"}, -- ours
    already_at_step = {en = "You are already at this step.", ja = "すでにこのステップにいます。"}, -- ours
    placed_far_from_start = {
        en = "The step started, but you weren't placed at its start. Check where you are before you save.",
        ja = "ステップは開始しましたが、開始地点に移動できませんでした。セーブする前に現在地を確認してください。"}, -- ours
    setup_changed = {en = "The step started, but something of yours changed. Please report it.",
        ja = "ステップは開始しましたが、キャラクターやアイテムなどの状態が変わりました。お手数ですが、ご報告ください。"}, -- ours
    jump_stalled = {en = "The step didn't finish starting. Check where you are before you save.",
        ja = "ステップの開始が完了しませんでした。セーブする前に現在地を確認してください。"}, -- ours
    -- The party left behind (Story Steps core 0.1.6): saving in that state can crash the game.
    no_gather_route = {en = "This step isn't ready yet: it can't bring your party along.",
        ja = "このステップはまだ準備中です。パーティメンバーを連れて行くことができません。"}, -- ours
    gather_failed = {en = "Your party didn't join you, so the step wasn't started. Use Chapter Select before you save.",
        ja = "パーティメンバーが合流しなかったため、ステップを開始しませんでした。セーブする前に「{cs}」を使ってください。"}, -- ours
    party_left_behind = {en = "Your party was left behind. Don't save: use Chapter Select to start the chapter again.",
        ja = "パーティメンバーが置き去りになりました。セーブせずに、「{cs}」で章を始め直してください。"}, -- ours
    -- From Chapter Select (the game's own location jump, Story Steps core 0.2.0).
    chapter_select_closed = {en = "Open Chapter Select from the main menu first.",
        ja = "先に{main_menu}から「{cs}」を開いてください。"}, -- ours
    out_of_date = {en = "Story Steps data is out of date. Reinstall Chapter Select Plus.",
        ja = "Story Stepsのデータが古くなっています。Chapter Select Plusを再インストールしてください。"}, -- ours
    location_jump_not_seen = {en = "Chapter Select didn't start the step. Close the menu and try again.",
        ja = "「{cs}」からステップを開始できませんでした。メニューを閉じてから、もう一度お試しください。"}, -- ours
    wrong_row_jumped = {en = "A different step started. Use Chapter Select again before you save.",
        ja = "別のステップが開始されました。セーブする前に、もう一度「{cs}」を使ってください。"}, -- ours
    apply_failed = {en = "The step's story state wasn't set. Use Chapter Select again before you save.",
        ja = "ステップのストーリー進行を設定できませんでした。セーブする前に、もう一度「{cs}」を使ってください。"}, -- ours
    -- Chapter 8 and 12's date steps keep the save's date partner (core data/requires_flag.tsv) and can't run with none.
    -- "デートパートナー" is the game's word (CHAPTER 12：デートパートナー).
    requires_flag_unset = {
        en = "This step needs a date partner, and this save hasn't chosen one yet. Start the chapter from its beginning instead.",
        ja = "このステップにはデートパートナーが必要ですが、このセーブデータではまだ決まっていません。章の最初から始めてください。"}, -- ours
    cannot_start = {en = "This step can't be started yet.", ja = "このステップは、まだ開始できません。"}, -- ours
}

-- The core's reasons for a jump that didn't happen or needs a word, to the word shown. Any other reason: "failed".
M.REASONS = {
    return_pending = "return_pending",
    pak_missing = "pak_missing",
    game_paused = "game_paused",
    in_battle = "in_battle",
    not_stable = "busy",
    no_field_control = "busy",
    progress_unknown = "busy",
    no_pawn = "busy",
    not_ready = "not_ready",
    start_point_not_loaded = "start_point_not_loaded",
    wrong_chapter = "wrong_chapter",
    already_at_step = "already_at_step",
    placed_far_from_start = "placed_far_from_start",
    setup_changed = "setup_changed",
    jump_stalled = "jump_stalled",
    arrival_not_seen = "jump_stalled",
    not_settled = "jump_stalled",
    progress_changed = "jump_stalled",
    progress_not_set = "jump_stalled",
    post_flags_unset = "jump_stalled",
    post_flags_lost = "jump_stalled",
    change_chapter_failed = "jump_stalled",
    teleport_failed = "jump_stalled",
    no_gather_route = "no_gather_route",
    gather_failed = "gather_failed",
    party_left_behind = "party_left_behind",
    chapter_select_closed = "chapter_select_closed",
    pak_without_location_rows = "out_of_date",
    no_location_jump_row = "out_of_date",
    location_jump_not_seen = "location_jump_not_seen",
    press_failed = "location_jump_not_seen",
    wrong_row_jumped = "wrong_row_jumped",
    apply_failed = "apply_failed",
    requires_flag_unset = "requires_flag_unset",
    known_gap = "cannot_start",
    unknown_step = "cannot_start",
    not_a_step = "cannot_start",
    dev_step = "cannot_start",
    no_start_point = "cannot_start",
    gather_override_needs_vetting = "cannot_start",
}
-- Reasons that need no message: the player backed out of Chapter Select's questions.
M.QUIET = {location_jump_cancelled = true}

-- English until main.lua hands over the game-language object (offline tests: English, or a fake game's language).
M.L = game_lang.new({words = M.WORDS, lookup = function() return nil end})
function M.use(L) M.L = L end

-- A word in the player's language, values by name ({n}: the chapter number). Japanese sentences also get the game's own
-- words for the chapter, Chapter Select, the main menu and manuscripts. Call on the game thread (GetString).
function M.say(name, values)
    local L, v = M.L, {}
    for k, x in pairs(values or {}) do v[k] = x end
    if not L:english() then
        if v.n then
            v.chapter = L:game(string.format("$chapter_number_%04d", v.n), 40) or L:t("chapter_n", {n = v.n})
        end
        v.cs = L:t("chapter_select")
        v.main_menu = L:t("main_menu")
        v.manuscripts = L:t("manuscripts")
    end
    return L:t(name, v)
end

-- The message for a core reason (nil for the quiet ones).
function M.reason_text(reason)
    if M.QUIET[reason] then return nil end
    return M.say(M.REASONS[reason] or "failed")
end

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
            options = {M.TEXT.start, M.say("back")}}
    end
    if self.screen == "message" then
        return {screen = "message", body = self.msg, options = {M.say("ok")}}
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
        local text = M.reason_text(r.reason)
        if not text then return nil end
        parts[#parts + 1] = text
    else
        if r.main_menu == "locked" then parts[#parts + 1] = M.say("menu_locked") end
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
