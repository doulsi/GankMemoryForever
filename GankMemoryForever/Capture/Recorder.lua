-- Recorder.lua — stores one detected kill/death as a complete event.
-- Every capture path (UnitEvents kill/death, ChatCombat honor-gain fallback)
-- calls GMF.recordEvent(), which funnels into GMF.Recorder.record(ctx) here.
-- The rough event { type, name, ... } is completed in four steps:
--   1. stagePlace  — add WHERE: zone, subzone, x/y coords, context
--                    (world / bg / arena / instance) and a secret-safe name
--   2. PvP-only    — drop PvE-instance events, and world deaths with no
--                    hostile-player attacker (mob/environment deaths)
--   3. stageEnrich — add WHO: class/race/faction/level from the enemy cache
--                    (nameplate/target/mouseover snapshots, or read off the
--                    dying unit at kill time); in the world, an uncached name
--                    triggers a rate-limited /who query so the NEXT event
--                    for that player is identified
--   4. store       — Schema.newEvent() + Store.addEvent() (dedupe, caps,
--                    aggregates, live UI refresh)
GMF.Recorder = { stats = { kills = 0, deaths = 0, dropped = 0 } }

function GMF.Recorder.context()
  if IsInInstance then
    local inInstance, instanceType = IsInInstance()
    if not GMF.isSecret(inInstance) and inInstance then
      if GMF.isSecret(instanceType) then return "instance" end
      if instanceType == "arena" then return "arena" end
      if instanceType == "pvp" then return "bg" end
      return "instance"
    end
  end
  return "world"
end

local function stagePlace(ctx)
  local x, y = 0, 0
  -- GetPlayerMapPosition is gone on the Mainline-family API; use C_Map.
  if C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition then
    local mapID = C_Map.GetBestMapForUnit("player")
    if mapID and not GMF.isSecret(mapID) then
      local pos = C_Map.GetPlayerMapPosition(mapID, "player")
      if pos and not GMF.isSecret(pos.x) and not GMF.isSecret(pos.y) then
        x, y = pos.x, pos.y
      end
    end
  elseif GetPlayerMapPosition then
    local px, py = GetPlayerMapPosition("player")
    if not GMF.isSecret(px) and not GMF.isSecret(py) then x, y = px, py end
  end
  if GetZoneText then
    local z = GetZoneText()
    if not GMF.isSecret(z) then ctx.zone = z end
  end
  if GetSubZoneText then
    local sz = GetSubZoneText()
    if not GMF.isSecret(sz) then ctx.subzone = sz end
  end
  ctx.x = x
  ctx.y = y
  ctx.context = GMF.Recorder.context()
  -- a secret name cannot be compared, printed or used as a table key
  ctx.name = GMF.safeName(ctx.name)
  -- defense in depth: a misparsed sentence must never become an event name
  if GMF.Store and GMF.Store.badName then
    if GMF.Store.badName(ctx.name) then ctx.name = nil end
    if GMF.Store.badName(ctx.killer) then ctx.killer = nil end
    if type(ctx.hitters) == "table" then
      local clean = {}
      for _, h in ipairs(ctx.hitters) do
        if not GMF.Store.badName(h) then clean[#clean + 1] = h end
      end
      ctx.hitters = clean
    end
  end
  return ctx
end

local function stageEnrich(ctx)
  -- fill only what the event does not already carry (e.g. read directly off
  -- the dying unit token at kill time); the cache also enriches kills that
  -- have only a chat-parsed name (honor-gain fallback)
  local info = ctx.name and ctx.name ~= "" and GMF.EnemyCache.lookup(ctx.name) or nil
  if info then
    if ctx.class == nil then ctx.class = info.class end
    if ctx.race == nil then ctx.race = info.race end
    if ctx.faction == nil then ctx.faction = info.faction end
    if ctx.level == nil then ctx.level = info.level end
  end
  -- no cache entry (or no class/level in it): in the world, ask the /who
  -- interface for this player's class/race/level; it needs no nameplate.
  -- level included: a recap-rescued killer has a class but no level yet
  if ctx.name and ctx.name ~= "" and ctx.context == "world"
     and not (info and info.class and info.level) and GMF.EnemyCache.requestWho then
    GMF.EnemyCache.requestWho(ctx.name)
  end
  return ctx
end

function GMF.Recorder.record(ctx)
  stagePlace(ctx)
  -- PvP only: PvE instances (dungeons/raids/scenarios) are ignored entirely,
  -- and in the world a death counts only when a hostile player damaged us
  -- recently -- otherwise it is a mob/environment death, not PvP
  local st = GMF.Recorder.stats
  if ctx.type == "kill" then st.kills = (st.kills or 0) + 1
  elseif ctx.type == "death" then st.deaths = (st.deaths or 0) + 1 end
  if ctx.context == "instance" then return false end
  -- a world death counts only with hostile-PLAYER evidence (chat attackers or
  -- a hostile player on a unit token at the death moment); secret chat lines
  -- alone are NOT enough - they arrive constantly and would record mob deaths
  if ctx.type == "death" and ctx.context == "world"
     and not ctx.killer and not (ctx.hitters and #ctx.hitters > 0) then
    st.dropped = (st.dropped or 0) + 1 -- visible in /gmf status for debugging
    return false
  end
  stageEnrich(ctx)
  local ev = GMF.Schema.newEvent(ctx)
  return GMF.Store.addEvent(ev)
end
