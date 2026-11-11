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
  local info = ctx.name and GMF.EnemyCache.lookup(ctx.name) or nil
  if info then
    ctx.class = info.class
    ctx.race = info.race
    ctx.faction = info.faction
    ctx.level = info.level
  end
  return ctx
end

function GMF.Pipeline.record(ctx)
  stagePlace(ctx)
  stageEnrich(ctx)
  local ev = GMF.Schema.newEvent(ctx)
  return GMF.Store.addEvent(ev)
end
