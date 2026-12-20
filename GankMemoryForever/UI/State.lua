-- State.lua — /gmf window state: current tab, sort column/direction, search
-- text and the multi-select filters, validated against whitelists with
-- defaults.
GMF.UI = GMF.UI or {}

GMF.UI.TABS = { "overview", "settings", "kills", "deaths", "players", "zones", "classes", "export", "debug" }

-- Multi-select filters are sets of allowed values. An EMPTY set means "no
-- filtering" (every value passes); otherwise only listed values pass.
-- "classes" options are dynamic (built from the recorded data).
GMF.UI.FILTERS = {
  factions = { label = "Faction", options = { "Alliance", "Horde" } },
  classes = { label = "Class", options = nil },
  contexts = {
    label = "Where",
    options = { "world", "bg", "arena" }, -- PvP only: PvE instances are never recorded
    labels = { world = "World", bg = "BG", arena = "Arena" },
  },
}

local VALID = {
  visible = true,
  search = true,
  sortAsc = true,
  factions = true,  -- table (set)
  classes = true,   -- table (set)
  contexts = true,  -- table (set)
  settingsMenu = {
    general = true, theme = true,
  },
  tab = {
    overview = true, kills = true, deaths = true, players = true,
    zones = true, classes = true, export = true, debug = true, settings = true,
  },
  sortCol = {
    t = true, name = true, class = true, faction = true, level = true,
    zone = true, context = true, kills = true, deaths = true, kd = true,
  },
}

local DEFAULTS = {
  visible = false,
  tab = "overview",
  settingsMenu = "general",
  sortCol = "t",
  sortAsc = false,
  search = "",
  factions = {},
  classes = {},
  contexts = {},
}

-- deep-ish copy of DEFAULTS (the filter sets are tables and must not be shared)
local function copyState()
  local s = {}
  for k, v in pairs(DEFAULTS) do
    if type(v) == "table" then
      local c = {}
      for kk, vv in pairs(v) do c[kk] = vv end
      s[k] = c
    else
      s[k] = v
    end
  end
  return s
end

GMF.UI.state = copyState()

-- the single mutator for window state: validates every key/value against
-- VALID (unknown keys and bad values are silently rejected, so a broken UI
-- can never put the state machine in an invalid state), then re-applies
function GMF.UI.set(patch)
  local s = GMF.UI.state
  for k, v in pairs(patch) do
    local rule = VALID[k]
    if rule == true then
      if (k == "factions" or k == "classes" or k == "contexts") and type(v) ~= "table" then
        -- filter keys only accept set tables
      else
        s[k] = v
      end
    elseif type(rule) == "table" and rule[v] then
      s[k] = v
    end
  end
  if GMF.UI.apply then GMF.UI.apply() end
  return s
end

-- true when the filter set imposes no restriction (empty = all) or lists v
function GMF.UI.setAllows(set, v)
  if type(set) ~= "table" or next(set) == nil then return true end
  return set[v or "?"] == true
end

-- back to DEFAULTS (used by tests and after /gmf reset-style flows)
function GMF.UI.resetState()
  GMF.UI.state = copyState()
end
