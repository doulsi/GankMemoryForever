GMF.Pipeline = {}

function GMF.Pipeline.context()
  if IsInInstance then
    local inInstance, instanceType = IsInInstance()
    if inInstance then
      if instanceType == "arena" then return "arena" end
      if instanceType == "pvp" then return "bg" end
      return "instance"
    end
  end
  return "world"
end

local function stagePlace(ctx)
  local x, y = 0, 0
  if GetPlayerMapPosition then x, y = GetPlayerMapPosition("player") end
  if GetZoneText then ctx.zone = GetZoneText() end
  if GetSubZoneText then ctx.subzone = GetSubZoneText() end
  ctx.x = x
  ctx.y = y
  ctx.context = GMF.Pipeline.context()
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
