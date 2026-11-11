GMF.Events = { frame = nil }

local unpack = unpack or table.unpack

-- watch health on the usual units plus every nameplate token, so kills are
-- caught even when the victim is not the current target
local HEALTH_UNITS = { "player", "target", "mouseover", "focus" }
for i = 1, 40 do HEALTH_UNITS[#HEALTH_UNITS + 1] = "nameplate" .. i end

-- combat chat messages (the combat log event itself is Blizzard-UI-only).
-- Each registration is pcall'd: some CHAT_MSG_* events throw on Forever.
local CHAT_EVENTS = {
  "CHAT_MSG_COMBAT_HOSTILEPLAYER_HIT",
  "CHAT_MSG_SPELL_HOSTILEPLAYER_DAMAGE",
  "CHAT_MSG_SPELL_PERIODIC_HOSTILEPLAYER_DAMAGE",
  "CHAT_MSG_COMBAT_SELF_HIT",
  "CHAT_MSG_SPELL_SELF_DAMAGE",
  "CHAT_MSG_SPELL_PERIODIC_SELF_DAMAGE",
  "CHAT_MSG_COMBAT_HONOR_GAIN",
}

local handlers = {
  UNIT_HEALTH = function(unit) GMF.UnitEvents.onUnitHealth(unit) end,
  CHAT_MSG_COMBAT_SELF_DEATH = function() GMF.UnitEvents.onPlayerDead() end,
  PLAYER_DEAD = function() GMF.UnitEvents.onPlayerDead() end,
  NAME_PLATE_UNIT_ADDED = function(unit) GMF.EnemyCache.snapshot(unit) end,
  NAME_PLATE_UNIT_REMOVED = function(unit) GMF.UnitEvents.clearUnit(unit) end,
  PLAYER_TARGET_CHANGED = function() GMF.EnemyCache.snapshot("target") end,
  UPDATE_MOUSEOVER_UNIT = function() GMF.EnemyCache.snapshot("mouseover") end,
  PLAYER_LOGIN = function()
    if GankMemoryCharDB then
      GMF.EnemyCache.prune()
      GMF.ChatCombat.prune()
      GMF.Store.prune()
    end
  end,
}

for _, e in ipairs(CHAT_EVENTS) do
  handlers[e] = function(msg, sender) GMF.ChatCombat.onChat(e, msg, sender) end
end

-- Circuit breaker: a throwing handler must never spam the client with Lua
-- errors (the "large number of errors" popup). Each handler call is pcall'd;
-- the first error is printed once, and after ERR_LIMIT failures the event is
-- unregistered so the addon stays silent (capture for that event is lost,
-- the rest of the addon keeps working).
local ERR_LIMIT = 5
local errCount = {}

local function dispatch(self, event, ...)
  local h = handlers[event]
  if not h then return end
  local ok, err = pcall(h, ...)
  if ok then return end
  if GMF.isSecret(err) then err = "<secret>" end
  errCount[event] = (errCount[event] or 0) + 1
  if errCount[event] == 1 then
    GMF.logError(event .. " handler", err)
    GMF.print(event .. " handler error: " .. tostring(err))
  end
  if errCount[event] >= ERR_LIMIT then
    errCount[event] = nil
    handlers[event] = nil
    pcall(function() self:UnregisterEvent(event) end)
    GMF.logError(event .. " handler", "disabled after repeated errors")
    GMF.print(event .. " handler disabled after repeated errors")
  end
end

function GMF.Events.init()
  local frame = CreateFrame("Frame")
  GMF.Events.frame = frame
  -- COMBAT_LOG_EVENT_UNFILTERED is Blizzard-UI-only on the Forever client;
  -- kill/death detection goes through unit events instead.
  frame:RegisterUnitEvent("UNIT_HEALTH", unpack(HEALTH_UNITS))
  for event in pairs(handlers) do
    if event ~= "UNIT_HEALTH" then pcall(function() frame:RegisterEvent(event) end) end
  end
  frame:SetScript("OnEvent", function(self, event, ...)
    dispatch(self, event, ...)
  end)
end
