-- test_events.lua — registration registry + circuit breaker: one regs[key]
-- record per registration (event or hook) with an explicit state —
-- "ok" (registered), "failed" (client refused), "erroring" (handler threw,
-- under the limit), "disabled" (circuit breaker opened: handler removed /
-- hook no-op'd). The legacy registration/regErrors views stay in sync, and
-- a disabled event surfaces as FAILED in /gmf status instead of "ok".
dofile("tests/wow_stub.lua")
WOW.reset()
WOW.loadAddon()

-- fresh init: unit events + chat hooks registered, one record per key
ok(GMF.Events.registration["UNIT_HEALTH"] == true, "UNIT_HEALTH registered")
eq(GMF.Events.state("UNIT_HEALTH"), "ok", "UNIT_HEALTH state ok")
eq(GMF.Events.state("PLAYER_DEAD"), "ok", "PLAYER_DEAD state ok")
ok(GMF.Events.registration["hook DEFAULT_CHAT_FRAME:AddMessage"] == true, "chat hook registered")
eq(GMF.Events.state("hook DEFAULT_CHAT_FRAME:AddMessage"), "ok", "chat hook state ok")

-- refused registration (CHAT_MSG_* are "unknown event" on Forever):
-- state "failed", legacy regErrors entry kept, other events untouched
WOW.failRegister = { CHAT_MSG_COMBAT_HONOR_GAIN = true, PLAYER_DEAD = true }
GMF.Events.init()
eq(GMF.Events.registration["CHAT_MSG_COMBAT_HONOR_GAIN"], nil, "refused event not in registration view")
eq(GMF.Events.state("CHAT_MSG_COMBAT_HONOR_GAIN"), "failed", "refused event state failed")
eq(GMF.Events.state("PLAYER_DEAD"), "failed", "refused plain event state failed (bulk+per-unit+bare all refused)")
local foundFailed = false
for _, e in ipairs(GMF.Events.regErrors) do
  if e:match("^CHAT_MSG_COMBAT_HONOR_GAIN: ") then foundFailed = true end
end
ok(foundFailed, "legacy regErrors keeps the refusal entry")
eq(GMF.Events.state("UNIT_HEALTH"), "ok", "other events still ok after re-init")
WOW.failRegister = {}

-- unhookable widget (fresh frame without an AddMessage method): state "failed", not "ok"
WOW.makeChatFrames() -- fresh widgets, so hookedFrames has no entry for them
ChatFrame3 = CreateFrame("Frame", "ChatFrame3", UIParent) -- a client widget without AddMessage
GMF.Events.init()
eq(GMF.Events.state("hook ChatFrame3:AddMessage"), "failed", "widget without AddMessage state failed")
local foundHookFail = false
for _, e in ipairs(GMF.Events.regErrors) do
  if e:match("^hook ChatFrame3:AddMessage: ") then foundHookFail = true end
end
ok(foundHookFail, "legacy regErrors keeps the hook failure entry")

-- clean re-init: hooks re-established as ok
WOW.makeChatFrames()
GMF.Events.init()
eq(GMF.Events.state("hook DEFAULT_CHAT_FRAME:AddMessage"), "ok", "chat hook re-established ok after clean re-init")

-- circuit breaker on an event handler: ERR_LIMIT throwing dispatches ->
-- state "disabled", handler removed, event unregistered, no more error spam
local origHealth = GMF.UnitEvents.onUnitHealth
GMF.UnitEvents.onUnitHealth = function() error("boom") end
for i = 1, 4 do GMF.Events.frame:Fire("UNIT_HEALTH", "player") end
eq(GMF.Events.state("UNIT_HEALTH"), "erroring", "handler under the limit is erroring, not disabled")
eq(GMF.Events.regs["UNIT_HEALTH"].errors, 4, "error count recorded")
GMF.Events.frame:Fire("UNIT_HEALTH", "player") -- 5th: ERR_LIMIT
eq(GMF.Events.state("UNIT_HEALTH"), "disabled", "handler disabled after ERR_LIMIT errors")
eq(GMF.Events.frame.events["UNIT_HEALTH"], nil, "disabled event unregistered from the frame")
local errsBefore = #GMF.errors
GMF.Events.frame:Fire("UNIT_HEALTH", "player")
eq(#GMF.errors, errsBefore, "no further errors after disable")
-- /gmf status surfaces the disabled registration as FAILED, not "ok"
local chatBefore = #WOW.chat
SlashCmdList.GMF("status")
local sawFailed, sawOk = false, false
for i = chatBefore + 1, #WOW.chat do
  local l = WOW.chat[i]
  if l:find("UNIT_HEALTH", 1, true) and l:find("FAILED", 1, true) then sawFailed = true end
  if l:find("UNIT_HEALTH", 1, true) and l:find(": ok", 1, true) then sawOk = true end
end
ok(sawFailed, "/gmf status shows the disabled event as FAILED")
ok(not sawOk, "/gmf status no longer shows the disabled event as ok")
GMF.UnitEvents.onUnitHealth = origHealth

-- circuit breaker on a chat hook: ERR_LIMIT throwing AddMessage calls ->
-- hook state "disabled", the hook becomes a no-op but stays installed
local origChatText = GMF.ChatCombat.onChatText
GMF.ChatCombat.onChatText = function() error("hook boom") end
for i = 1, 5 do DEFAULT_CHAT_FRAME:AddMessage("test line " .. i) end
eq(GMF.Events.state("hook DEFAULT_CHAT_FRAME:AddMessage"), "disabled", "chat hook disabled after ERR_LIMIT errors")
local statsBefore = GMF.ChatCombat.stats.msgs or 0
DEFAULT_CHAT_FRAME:AddMessage("after disable")
eq(GMF.ChatCombat.stats.msgs or 0, statsBefore, "disabled hook no longer processes lines")
GMF.ChatCombat.onChatText = origChatText
