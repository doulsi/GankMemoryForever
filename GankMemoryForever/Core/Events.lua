-- Events.lua — event wiring: one frame registering the unit/chat/who events,
-- every handler pcall'd behind a per-event circuit breaker, every
-- registration result logged for /gmf status and /gmf errors.
GMF.Events = { frame = nil, registration = {}, regErrors = {} }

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
  WHO_LIST_UPDATE = function() GMF.EnemyCache.onWhoList() end,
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
  GMF.Events.registration = {}
  GMF.Events.regErrors = {}
  -- every registration is pcall'd (some events throw on Forever) and every
  -- failure is logged, so /gmf errors + /gmf status show exactly what the
  -- client refused
  local function tryReg(fn, key, event, ...)
    local ok, err = pcall(fn, frame, event, ...)
    if ok then
      GMF.Events.registration[key] = true
    else
      if GMF.isSecret(err) then err = "<secret>" end
      GMF.Events.regErrors[#GMF.Events.regErrors + 1] = key .. ": " .. tostring(err)
      if GMF.logError then GMF.logError("register " .. key, err) end
    end
    return ok
  end
  -- COMBAT_LOG_EVENT_UNFILTERED is Blizzard-UI-only on the Forever client;
  -- kill/death detection goes through unit events instead. If the bulk
  -- unit registration is refused, fall back to per-unit, then to the bare
  -- event.
  if not tryReg(frame.RegisterUnitEvent, "UNIT_HEALTH", "UNIT_HEALTH", unpack(HEALTH_UNITS)) then
    local any = false
    for _, u in ipairs(HEALTH_UNITS) do
      if tryReg(frame.RegisterUnitEvent, "UNIT_HEALTH:" .. u, "UNIT_HEALTH", u) then any = true end
    end
    if not any then tryReg(frame.RegisterEvent, "UNIT_HEALTH", "UNIT_HEALTH") end
  end
  for event in pairs(handlers) do
    if event ~= "UNIT_HEALTH" then tryReg(frame.RegisterEvent, event, event) end
  end
  frame:SetScript("OnEvent", function(self, event, ...)
    dispatch(self, event, ...)
  end)
end
