-- When the browse loop (main.lua) asks for the game thread, and when it looks whether Chapter Select is still open.
-- Pure Lua: the caller passes its state and the clock (seconds).
--
-- Every ExecuteInGameThread makes a Lua thread that UE4SS never frees (lua_instances: 5,748 eight minutes after start,
-- 2026-12-01) and runs inside the game's next ProcessEvent, so the loop queues nothing while there is nothing to do:
-- before 1.0.1 it queued an empty call every 200 ms in every map.
--
-- Whether Chapter Select is open is a look-up by path (the core's cs_menu_open), 26-49 ms on the game thread
-- (csp-log.txt, 2026-12-01: every 2 s while the menu was open). Moving the highlight can't close the menu; Back
-- (pad B, Esc, Backspace), Confirm (pad A) and a press can. So the loop looks every MENU_CHECK_S for MENU_WATCH_S after
-- one of those, every JUMP_CHECK_S while a step's jump waits on the vanilla questions, and otherwise every
-- MENU_IDLE_CHECK_S (a close it can't see, such as the mouse).
local M = {}
M.MENU_CHECK_S = 1
M.MENU_WATCH_S = 3
M.JUMP_CHECK_S = 2
M.MENU_IDLE_CHECK_S = 6

-- s: {menu_open = the F8 step menu or a message is up, requested = F8 pressed, browsing = Chapter Select is being
-- followed, pending_step = a step row was pressed}. True when the loop has game-thread work.
function M.needs_game_thread(s)
    return (s.menu_open or s.requested or s.browsing or s.pending_step) and true or false
end

-- now: seconds; last_check: the last look (nil: none yet); input_at: the latest Back, Confirm or press (nil: none);
-- force: a look now (a highlight while not browsing: a menu has opened); jumping: a step's jump is waiting.
function M.menu_check_due(now, last_check, input_at, force, jumping)
    if force or not last_check then return true end
    local since = now - last_check
    if input_at and now - input_at <= M.MENU_WATCH_S + M.MENU_CHECK_S and since >= M.MENU_CHECK_S then return true end
    if jumping and since >= M.JUMP_CHECK_S then return true end
    return since >= M.MENU_IDLE_CHECK_S
end

return M
