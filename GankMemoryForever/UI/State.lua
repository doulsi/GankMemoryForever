GMF.UI = GMF.UI or {}

GMF.UI.TABS = { "overview", "kills", "deaths", "players", "zones", "classes", "export" }

local VALID = {
  visible = true,
  search = true,
  sortAsc = true,
  tab = {
    overview = true,
    kills = true,
    deaths = true,
    players = true,
    zones = true,
    classes = true,
    export = true,
  },
  faction = { all = true, Alliance = true, Horde = true },
  context = { all = true, world = true, bg = true, arena = true, instance = true },
  sortCol = {
    t = true,
    name = true,
    class = true,
    faction = true,
    level = true,
    zone = true,
    context = true,
    kills = true,
    deaths = true,
    kd = true,
  },
}

local DEFAULTS = {
  visible = false,
  tab = "overview",
  sortCol = "t",
  sortAsc = false,
  search = "",
  faction = "all",
  class = "all",
  context = "all",
}

GMF.UI.state = {}
for k, v in pairs(DEFAULTS) do GMF.UI.state[k] = v end

function GMF.UI.set(patch)
  local s = GMF.UI.state
  for k, v in pairs(patch) do
    local rule = VALID[k]
    if rule == true then
      s[k] = v
    elseif k == "class" then
      if type(v) == "string" and v ~= "" then s.class = v else s.class = "all" end
    elseif type(rule) == "table" and rule[v] then
      s[k] = v
    end
  end
  if GMF.UI.apply then GMF.UI.apply() end
  return s
end

function GMF.UI.resetState()
  for k, v in pairs(DEFAULTS) do GMF.UI.state[k] = v end
end
