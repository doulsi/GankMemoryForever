-- Pipeline.lua — record pipeline for one event: PLACE (zone/subzone/coords/
-- context) → PvP-only filter → ENRICH (enemy cache, /who fallback in the
-- world) → EVENT (schema) → STORE (dedupe + aggregates).
GMF.Pipeline = {}

function GMF.Pipeline.context()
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
  ctx.context = GMF.Pipeline.context()
  -- a secret name cannot be compared, printed or used as a table key
  ctx.name = GMF.safeName(ctx.name)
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
  -- no cache entry (or no class in it): in the world, ask the /who interface
  -- for this player's class/race/level; it needs no nameplate
  if ctx.name and ctx.name ~= "" and ctx.context == "world"
     and not (info and info.class) and GMF.EnemyCache.requestWho then
    GMF.EnemyCache.requestWho(ctx.name)
  end
  return ctx
end

function GMF.Pipeline.record(ctx)
  stagePlace(ctx)
  -- PvP only: PvE instances (dungeons/raids/scenarios) are ignored entirely,
  -- and in the world a death counts only when a hostile player damaged us
  -- recently -- otherwise it is a mob/environment death, not PvP
  if ctx.context == "instance" then return false end
  if ctx.type == "death" and ctx.context == "world"
     and not ctx.killer and not (ctx.hitters and #ctx.hitters > 0) then
    return false
  end
  stageEnrich(ctx)
  local ev = GMF.Schema.newEvent(ctx)
  return GMF.Store.addEvent(ev)
end
