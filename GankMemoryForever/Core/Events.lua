-- Events.lua — event wiring: one frame registering the unit/chat/who events,
-- every handler pcall'd behind a per-event circuit breaker, every registration
-- result recorded for /gmf status (regErrors), with refusals logged to
-- /gmf errors too — except the expected-unknown CHAT_MSG_* events on Forever,
-- which would only flood that ring buffer.
GMF.Events = { frame = nil, registration = {}, regErrors = {} }

-- Single source of truth for every registration (event or hook): one record
-- per key with an explicit state — "ok" (registered), "failed" (the client
-- refused it), "erroring" (a handler threw, under the circuit-breaker limit),
-- "disabled" (circuit breaker opened: handler removed / hook no-op'd).
-- registration/regErrors stay as derived views for /gmf status: "ok" keys in
-- registration, everything else as a regErrors entry (a disabled event shows
-- up as FAILED there instead of a stale "ok").
local regs = {}
GMF.Events.regs = regs

local function regMark(key, state, err)
  local r = regs[key]
  if not r then r = { state = "unregistered", errors = 0 } regs[key] = r end
  r.state = state
  if state == "erroring" then r.errors = (r.errors or 0) + 1 end
  if err ~= nil then r.err = err end
  if state == "ok" then
    GMF.Events.registration[key] = true
  else
    GMF.Events.registration[key] = nil
    GMF.Events.regErrors[#GMF.Events.regErrors + 1] = key .. ": " .. tostring(err)
  end
  return r
end
GMF.Events.regMark = regMark

-- explicit state of one registration key ("unregistered" when never seen)
function GMF.Events.state(key)
  local r = regs[key]
  return r and r.state or "unregistered"
end

local unpack = unpack or table.unpack

-- watch health on the usual units plus every nameplate token, so kills are
-- caught even when the victim is not the current target
local HEALTH_UNITS = { "player", "target", "mouseover", "focus" }
for i = 1, 40 do HEALTH_UNITS[#HEALTH_UNITS + 1] = "nameplate" .. i end

-- combat chat messages (the combat log event itself is Blizzard-UI-only).
-- Each registration is pcall'd: on the Forever client every CHAT_MSG_* event is
-- "unknown event" and refused (shown FAILED by /gmf status) -- the working
-- combat-chat source there is the chat-frame AddMessage hook (hookChatFrames).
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
  UNIT_TARGET = function(unit) GMF.UnitEvents.onUnitTarget(unit) end,
  CHAT_MSG_COMBAT_SELF_DEATH = function() GMF.UnitEvents.onPlayerDead() end,
  PLAYER_DEAD = function() GMF.UnitEvents.onPlayerDead() end,
  NAME_PLATE_UNIT_ADDED = function(unit)
    GMF.EnemyCache.refreshUnit(unit) GMF.EnemyCache.snapshot(unit)
    if GMF.Nemesis and GMF.Nemesis.checkUnit then GMF.Nemesis.checkUnit(unit, "nameplate") end
  end,
  NAME_PLATE_UNIT_REMOVED = function(unit)
    GMF.UnitEvents.clearUnit(unit)
    if GMF.Nemesis and GMF.Nemesis.unmarkPlate then GMF.Nemesis.unmarkPlate(unit) end
  end,
  PLAYER_TARGET_CHANGED = function()
    GMF.EnemyCache.refreshUnit("target") GMF.EnemyCache.snapshot("target")
    if GMF.UnitEvents.onPlayerTargetChanged then GMF.UnitEvents.onPlayerTargetChanged() end
    if GMF.Nemesis and GMF.Nemesis.checkUnit then GMF.Nemesis.checkUnit("target", "target") end
  end,
  UPDATE_MOUSEOVER_UNIT = function()
    GMF.EnemyCache.refreshUnit("mouseover") GMF.EnemyCache.snapshot("mouseover")
    if GMF.UnitEvents.onMouseoverChanged then GMF.UnitEvents.onMouseoverChanged() end
    if GMF.Nemesis and GMF.Nemesis.checkUnit then GMF.Nemesis.checkUnit("mouseover", "mouseover") end
  end,
  -- fired when the client resolves a unit's name: UnitName can be a Secret
  -- value earlier and become readable here, so remember it for the unit token
  UNIT_NAME_UPDATE = function(unit) GMF.EnemyCache.rememberUnit(unit) end,
  WHO_LIST_UPDATE = function() GMF.EnemyCache.onWhoList() end,
  -- widgets can be created after ADDON_LOADED (e.g. a dedicated combat-log
  -- panel): re-run the hook scan on login and periodically from OnUpdate
  PLAYER_ENTERING_WORLD = function() pcall(GMF.Events.hookChatFrames) end,
  PLAYER_LOGIN = function()
    if GankMemoryCharDB then
      GMF.EnemyCache.prune()
      GMF.ChatCombat.prune()
      GMF.Store.prune()
    end
    GMF.Events.applyPlateCVars()
    GMF.Events.applyCaptureAll()
  end,
}

-- optional nameplate-distance boost (setting nameplateDistance): raise
-- nameplateMaxDistance/nameplateShowEnemies so the nemesis radar and the kill
-- capture see enemies as early as the game allows. Cvars can only be changed
-- out of combat; every call pcall'd (the client can refuse SetCVar).
function GMF.Events.applyPlateCVars()
  local s = GMF.Store.settings and GMF.Store.settings() or {}
  if s.nameplateDistance ~= true then return end
  if type(InCombatLockdown) == "function" and InCombatLockdown() then return end
  if type(SetCVar) == "function" then
    pcall(SetCVar, "nameplateMaxDistance", 100)
    pcall(SetCVar, "nameplateShowEnemies", 1)
  end
end

for _, e in ipairs(CHAT_EVENTS) do
  handlers[e] = function(msg, sender) GMF.ChatCombat.onChat(e, msg, sender) end
end

-- addon messages (nemesis sightings from guild/party members); on the Forever
-- client this registration can be refused like the other CHAT_MSG_* events -
-- then /gmf status shows it FAILED and sharing stays inert (Comms.registered
-- is only set when the prefix registration succeeded)
handlers.CHAT_MSG_ADDON = function(prefix, msg, channel, sender)
  if GMF.Comms and GMF.Comms.onMessage then GMF.Comms.onMessage(prefix, msg, channel, sender) end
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
  regMark(event, "erroring", err)
  if errCount[event] == 1 then
    GMF.logError(event .. " handler", err)
    GMF.print(event .. " handler error: " .. tostring(err))
  end
  if errCount[event] >= ERR_LIMIT then
    errCount[event] = nil
    handlers[event] = nil
    regMark(event, "disabled", "disabled after repeated errors")
    pcall(function() self:UnregisterEvent(event) end)
    GMF.logError(event .. " handler", "disabled after repeated errors")
    GMF.print(event .. " handler disabled after repeated errors")
  end
end

-- On the Forever client the CHAT_MSG_* events are "unknown event" (RegisterEvent
-- refuses them — see /gmf status), but the chat messages still reach the
-- client's own chat tabs, so combat chat is observed by hooking the chat
-- frames' AddMessage and classifying the text in GMF.ChatCombat.onChatText.
-- Every hook is pcall'd and logged like an event registration (shown by
-- /gmf status); a throwing hook is disabled after ERR_LIMIT errors so it can
-- never spam the client with Lua errors.
local hookedFrames = setmetatable({}, { __mode = "k" })
local hookedGlobals = {}
local hookErr = {}

local function hookFrame(f, label, method)
  method = method or "AddMessage"
  if not f then return end
  local regKey = "hook " .. label .. ":" .. method
  hookedFrames[f] = hookedFrames[f] or {}
  if hookedFrames[f][method] then
    -- already hooked (re-init): keep the registry accurate
    if hookErr[regKey] and hookErr[regKey] >= ERR_LIMIT then
      regMark(regKey, "disabled", "repeated hook errors")
    else
      regMark(regKey, "ok")
    end
    return
  end
  if type(hooksecurefunc) ~= "function" or type(f[method]) ~= "function" then
    regMark(regKey, "failed", "hooksecurefunc/" .. method .. " unavailable")
    return
  end
  hookedFrames[f][method] = true
  local hookFn = function(self, text)
    if hookErr[regKey] and hookErr[regKey] >= ERR_LIMIT then return end
    local ok2, err2 = pcall(GMF.ChatCombat.onChatText, text, regKey)
    if not ok2 then
      hookErr[regKey] = (hookErr[regKey] or 0) + 1
      if GMF.isSecret(err2) then err2 = "<secret>" end
      if hookErr[regKey] == 1 then GMF.logError(regKey .. " hook", err2) end
      if hookErr[regKey] == ERR_LIMIT then regMark(regKey, "disabled", "repeated hook errors") end
    end
  end
  local ok, err = pcall(hooksecurefunc, f, method, hookFn)
  if not ok and type(f[method]) == "function" then
    -- hooksecurefunc unavailable/blocked on the client: classic fallback,
    -- direct assignment with the original saved (may taint, so pcall'd)
    local orig = f[method]
    ok, err = pcall(function()
      f[method] = function(self, ...)
        orig(self, ...)
        hookFn(self, ...)
      end
    end)
  end
  if ok then
    regMark(regKey, "ok")
  else
    hookedFrames[f][method] = nil
    if GMF.isSecret(err) then err = "<secret>" end
    regMark(regKey, "failed", err)
    if GMF.logError then GMF.logError("hook " .. regKey, err) end
  end
end

-- hook AddMessage on every chat-frame-like widget (DEFAULT_CHAT_FRAME,
-- ChatFrame1..10, any EnumerateFrames widget with AddMessage, plus global
-- *AddMessage* functions) so combat lines are captured even though the
-- CHAT_MSG_* events are refused on Forever; re-run on login and every 15 s
-- (OnUpdate) to catch widgets created later. Tooltip widgets are excluded
-- for AddLine (they flood the buffer with item descriptions).
function GMF.Events.hookChatFrames()
  local frames, seen = {}, {}
  local function add(f, label, method)
    if not f then return end
    method = method or "AddMessage"
    seen[f] = seen[f] or {}
    if seen[f][method] then
      -- same widget+method under another name: already hooked, keep the registry accurate
      regMark("hook " .. label .. ":" .. method, "ok")
      return
    end
    seen[f][method] = true
    frames[#frames + 1] = { f, label, method }
  end
  add(DEFAULT_CHAT_FRAME, "DEFAULT_CHAT_FRAME")
  for i = 1, 10 do add(_G["ChatFrame" .. i], "ChatFrame" .. i) end
  -- any other widget with an AddMessage (or AddLine) method, whatever its
  -- object type: on the Forever client the combat log can be rendered by a
  -- frame that is not a "ChatFrame" (dedicated combat-log panel), and hooking
  -- only ChatFrame widgets made the addon miss every combat line (0 attackers
  -- in /gmf status while the log filled up)
  if type(EnumerateFrames) == "function" then
    local anon, f = 0, EnumerateFrames()
    while f and anon < 500 do
      local okName, nm = pcall(function() return f:GetName() end)
      local okKind, kind = pcall(function() return f:GetObjectType() end)
      local base = (okName and nm) and tostring(nm)
        or ("frame#" .. (anon + 1) .. (okKind and kind and ("(" .. tostring(kind) .. ")") or ""))
      if type(f.AddMessage) == "function" then
        anon = anon + 1
        add(f, base, "AddMessage")
      end
      -- AddLine too, but NOT on tooltips: GameTooltip/ShoppingTooltip flood
      -- thousands of item-description lines into the capture buffer
      if type(f.AddLine) == "function" and not base:find("[Tt]ooltip") then
        anon = anon + 1
        add(f, base, "AddLine")
      end
      local ok, nf = pcall(EnumerateFrames, f)
      f = ok and nf or nil
    end
  end
  for _, e in ipairs(frames) do hookFrame(e[1], e[2], e[3]) end
  -- some clients route log lines through a global helper instead of a widget
  -- method: hook any global function whose name mentions AddMessage
  if type(_G) == "table" and type(hooksecurefunc) == "function" then
    local names, scanned = {}, 0
    for k, v in pairs(_G) do
      scanned = scanned + 1
      if scanned > 20000 then break end
      if type(k) == "string" and type(v) == "function" and k:find("AddMessage") then
        names[#names + 1] = k
      end
    end
    table.sort(names)
    for _, nm in ipairs(names) do
      if not hookedGlobals[nm] then
        hookedGlobals[nm] = true
        local label = "hook global " .. nm
        local hookFn = function(...)
          for i = 1, select("#", ...) do
            local a = select(i, ...)
            if type(a) == "string" then pcall(GMF.ChatCombat.onChatText, a, label) end
          end
        end
        local ok, err = pcall(hooksecurefunc, nm, hookFn)
        if ok then
          regMark(label, "ok")
        else
          hookedGlobals[nm] = nil
          if GMF.isSecret(err) then err = "<secret>" end
          regMark(label, "failed", err)
        end
      end
    end
  end
end

-- create the event frame, register all events (unit events via
-- RegisterUnitEvent with per-unit fallback, plain events via RegisterEvent —
-- each pcall'd and recorded for /gmf status), wire OnEvent/OnUpdate and run
-- the first chat-frame hook scan
function GMF.Events.init()
  local frame = CreateFrame("Frame")
  GMF.Events.frame = frame
  GMF.Events.registration = {}
  GMF.Events.regErrors = {}
  for k in pairs(regs) do regs[k] = nil end
  -- every registration is pcall'd (some events throw on Forever) and every
  -- failure is logged, so /gmf errors + /gmf status show exactly what the
  -- client refused
  local function tryReg(fn, key, event, ...)
    local ok, err = pcall(fn, frame, event, ...)
    if ok then
      regMark(key, "ok")
    else
      if GMF.isSecret(err) then err = "<secret>" end
      regMark(key, "failed", err)
      -- CHAT_MSG_* events are "unknown event" on the Forever client: that
      -- refusal is expected and already shown FAILED by /gmf status, so it
      -- must not flood the /gmf errors ring buffer (reserved for real
      -- runtime errors); hook refusals and everything else stay logged
      if not tostring(event):match("^CHAT_MSG_") then
        if GMF.logError then GMF.logError("register " .. key, err) end
      end
    end
    return ok
  end
  -- COMBAT_LOG_EVENT_UNFILTERED is Blizzard-UI-only on the Forever client;
  -- kill/death detection goes through unit events instead. If the bulk
  -- unit registration is refused, fall back to per-unit, then to the bare
  -- event.
  local function registerUnitEvent(event, units)
    if tryReg(frame.RegisterUnitEvent, event, event, unpack(units)) then return end
    -- per-unit fallback: record successes, but keep failures quiet (one bulk
    -- failure is already logged; 43 per-unit lines would only flood the log)
    local any = false
    for _, u in ipairs(units) do
      local ok = pcall(frame.RegisterUnitEvent, frame, event, u)
      if ok then
        any = true
        regMark(event .. ":" .. u, "ok")
      end
    end
    if not any then tryReg(frame.RegisterEvent, event, event) end
  end
  registerUnitEvent("UNIT_HEALTH", HEALTH_UNITS)
  registerUnitEvent("UNIT_TARGET", HEALTH_UNITS)
  for event in pairs(handlers) do
    if event ~= "UNIT_HEALTH" and event ~= "UNIT_TARGET" then tryReg(frame.RegisterEvent, event, event) end
  end
  frame:SetScript("OnEvent", function(self, event, ...)
    dispatch(self, event, ...)
  end)
  -- periodic re-scan: hook any AddMessage widget created after this point
  local rescanAcc = 0
  frame:SetScript("OnUpdate", function(self, elapsed)
    if type(elapsed) ~= "number" or GMF.isSecret(elapsed) then return end
    rescanAcc = rescanAcc + elapsed
    if rescanAcc >= 15 then
      rescanAcc = 0
      pcall(GMF.Events.hookChatFrames)
    end
  end)
  -- chat-frame hooks are the working combat-chat source on the Forever client
  -- (the CHAT_MSG_* events are unknown there)
  GMF.Events.hookChatFrames()
  GMF.Events.applyCaptureAll()
end

-- capture-all debug mode (/gmf debug all) is a persisted setting, ON by
-- default so a capture bug is always diagnosable; applied here at startup
-- (and re-applied on PLAYER_LOGIN in case the setting changed meanwhile)
function GMF.Events.applyCaptureAll()
  if not GMF.ChatCombat then return end
  GMF.ChatCombat.captureAll = GMF.Store.settings().debugAll == true
end
