-- The native helper's channel (dlls/main.dll beside Scripts/; native/src/logic.hpp has the other side). With the
-- helper, Confirm on a chapter opens its steps page and Back on the steps page returns to the chapters; without it,
-- or if it refused to start, everything stays as before (Y / Tab). Pure Lua: call(a) is the caller's
--   KismetMathLibrary:Abs_Int(a)   (game thread only)
-- The helper answers a tagged a by overwriting the return value; with no helper Abs_Int returns a itself.
local M = {}
M.__index = M
M.PROTO = 2 -- 2: the Steps flag and the step event (the helper must match: logic.hpp Proto)
M.TAG, M.REPLY = 0x43000000, 0x48000000
M.HELLO, M.MASK, M.SET, M.POLL, M.MENU = 1, 2, 3, 4, 5
M.CONFIRM, M.PAGE, M.STEPS = 1, 2, 4   -- set flags: CSP wants Confirm on a chapter; the steps page is showing;
                                       -- swallow Confirm on the page's step cells (CSP checks, then presses)
M.CAN_CONFIRM, M.CAN_BACK, M.CAN_MENU = 1, 2, 4 -- what the helper's checks proved (menu: helper 0.3.0, CSP 1.0.5)
M.CONFIRM_EVENT, M.BACK_EVENT, M.STEP_EVENT = 0x100, 0x200, 0x400

function M.encode(cmd, arg) return M.TAG | (cmd << 20) | ((arg or 0) & 0xFFFFF) end

-- call: function(a) -> integer (may raise); log: function(message).
function M.new(call, log)
    return setmetatable({call = call, log = log or function() end, tried = false, available = false, caps = 0,
        flags = nil}, M)
end

-- One command; the helper's value, or nil (no helper, a refusal, an error).
function M:request(cmd, arg)
    local a = M.encode(cmd, arg)
    local ok, r = pcall(self.call, a)
    r = ok and math.tointeger(r) or nil
    if not r or r == a or (r & 0xFF000000) ~= M.REPLY or ((r >> 20) & 0xF) ~= cmd then return nil end
    return r & 0xFFFFF
end

-- Once per Lua state: is the helper there and ready? mask: the chapters (bit 0 = Chapter 1) whose Confirm should
-- open a steps page; the others keep vanilla Confirm. Returns available.
function M:hello(mask)
    if self.tried then return self.available end
    self.tried = true
    local v = self:request(M.HELLO, M.PROTO)
    if not v then self.log("native\tno helper: Y / Tab only"); return false end
    if (v >> 8) ~= M.PROTO or (v & 3) == 0 then
        self.log(string.format("native\thelper not ready (protocol %d, capabilities %d): Y / Tab only", v >> 8, v & 3))
        return false
    end
    if self:request(M.MASK, mask) ~= mask then self.log("native\tmask refused: Y / Tab only"); return false end
    self.caps, self.available = v & 7, true
    self.log(string.format("native\thelper ready: Confirm %s, Back %s, open check %s, chapters 0x%04x",
        self:can_confirm() and "opens the steps page" or "vanilla", self:can_back() and "returns to the chapters" or "vanilla",
        self:can_menu() and "by the helper" or "by a look-up", mask))
    return true
end

function M:can_confirm() return self.available and (self.caps & M.CAN_CONFIRM) ~= 0 end
function M:can_back() return self.available and (self.caps & M.CAN_BACK) ~= 0 end
function M:can_menu() return self.available and (self.caps & M.CAN_MENU) ~= 0 end

-- Is Chapter Select open? true or false from the helper, which reads the menu the game last called (microseconds);
-- nil when it can't say (no helper, an older one, no menu seen yet, no answer), and the caller looks itself (the
-- core's cs_menu_open, 26-49 ms on the game thread). An unanswered question doesn't turn the helper off.
function M:menu_open()
    if not self:can_menu() then return nil end
    local v = self:request(M.MENU, 0)
    if v == 1 then return true end
    if v == 2 then return false end
    return nil
end
-- Whether the helper was last told to swallow step presses.
function M:swallows_steps() return self.available and self.flags ~= nil and (self.flags & M.STEPS) ~= 0 end

-- The helper stopped answering: back to Y / Tab only (its lease runs out within 1.5 s).
function M:lost(what)
    self.available = false
    self.log("native\t" .. what .. " not answered: Y / Tab only from now")
end

-- Tell the helper what to do: confirm (CSP wants Confirm on a chapter to open its page), page (the steps page shows),
-- steps (swallow Confirm on a step cell: CSP checks the step and presses its row itself). Sent when it changes, or
-- always with force (after every event, which the helper waits for).
function M:sync(confirm, page, force, steps)
    if not self.available then return false end
    local f = (confirm and M.CONFIRM or 0) | (page and M.PAGE or 0) | (steps and M.STEPS or 0)
    if f == self.flags and not force then return true end
    if self:request(M.SET, f) ~= f then self:lost("set"); return false end
    self.flags = f
    return true
end

-- Each tick while Chapter Select is open (it also keeps the helper's lease). Returns nil, or
-- {kind = "confirm", cell = n} (Confirm on chapter cell n was swallowed), {kind = "step", cell = n} (Confirm on step
-- cell n of the page was swallowed), or {kind = "back"}.
function M:poll()
    if not self.available then return nil end
    local v = self:request(M.POLL, 0)
    if not v then self:lost("poll"); return nil end
    if v & M.STEP_EVENT ~= 0 then return {kind = "step", cell = v & 0xFF} end
    if v & M.CONFIRM_EVENT ~= 0 then return {kind = "confirm", cell = v & 0xFF} end
    if v & M.BACK_EVENT ~= 0 then return {kind = "back"} end
    return nil
end

-- What CSP does with an event: "open" (that chapter's steps page, as Y / Tab on it), "back" (the chapters, as Y / Tab
-- on the page), or nil (nothing: the page already changed).
function M.action(ev, page_active)
    if not ev then return nil end
    if ev.kind == "confirm" and not page_active then return "open" end
    if ev.kind == "back" and page_active then return "back" end
    return nil
end

-- The Confirm that opened a chapter's page can also reach the list's pressed-item hook after the page is built, as a
-- press on the cell with the chapter's index (2026-12-03, Evidence-20261202d s10010: Chapter 10 opened from cell 9, a
-- second later "pressed Chapt_0010_290" (page cell 9), no step event, so it was watched as a vanilla press while the
-- player chose 10_010). The page opens with the highlight on cell 1, so a real press on that cell this soon isn't
-- plausible. opened = {cell = the chapter's cell, at = when CSP took the Confirm, before building the page (0.7-0.9 s)}.
M.OPEN_ECHO = 2.5 -- seconds
function M.is_open_echo(opened, cell, now)
    return opened ~= nil and cell == opened.cell and now - opened.at >= 0 and now - opened.at < M.OPEN_ECHO
end

return M
