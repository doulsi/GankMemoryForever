-- Schema.lua — data shapes and limits: the event record, the per-character DB
-- (GankMemoryCharDB), the schema version, the growth caps, and migration.
-- Saved variables are the ONLY persistent storage (no io/os on the client),
-- so every field here lands verbatim in WTF\...\SavedVariables.
GMF.Schema = {}

GMF.Schema.VERSION = 4        -- bump when the DB shape changes; migrate() adapts old DBs
GMF.Schema.MAX_EVENTS = 5000  -- event log cap (oldest dropped first)
GMF.Schema.MAX_PLAYERS = 2000 -- players-map cap (LRU-pruned by lastSeen in Store.prune)
GMF.Schema.MAX_CACHE = 500    -- enemy-cache cap (identity snapshots per name)
GMF.Schema.DEDUPE_WINDOW = 2  -- seconds: same (type,name) within this window = one event
GMF.Schema.CACHE_TTL = 3600   -- seconds: enemy-cache entry expiry

-- per-character settings (nemesis radar, sharing, nameplate distance);
-- defaults are filled into the saved settings table on migrate
GMF.Schema.SETTING_DEFAULTS = {
  nemesisAlert = true,      -- raid warning + sound + nameplate skull for nemeses
  nemesisThreshold = 2,     -- deaths by a player before they count as a nemesis
  suppressInInstances = true, -- suppress nemesis alerts in BG/arena (mass PvP)
  shareSightings = false,   -- report nemesis sightings to guild/party via addon comms
  nameplateDistance = false,-- raise nameplateMaxDistance/nameplateShowEnemies cvars
  debugAll = true,          -- capture-all: record every hooked chat line (debug buffer)
  themeAccent = "ff2010",   -- accent/border color RRGGBB (blood-red default)
  themeBgAlpha = 0.94,      -- window background opacity 0.0-1.0
  themePreset = "auto",     -- auto matches the accent to a complete preset; custom uses derived colors
}

-- one recorded kill/death. `type` is "kill" (name = victim) or "death"
-- (name/killer = the player who killed us, hitters = all attackers seen).
-- Identity fields (class/race/faction/level) stay nil when unknown and are
-- filled later by cache / /who enrichment (Store.enrichRecent).
function GMF.Schema.newEvent(o)
  return {
    t = o.t or GMF.now(),   -- epoch seconds of the event
    type = o.type,          -- "kill" | "death"
    name = o.name or "",    -- victim (kill) / killer (death)
    class = o.class,
    race = o.race,
    faction = o.faction,
    level = o.level,
    zone = o.zone,
    subzone = o.subzone,
    x = o.x,                -- map coordinates 0..1
    y = o.y,
    context = o.context or "world", -- "world" | "bg" | "arena" ("instance" is dropped as PvE)
    killer = o.killer,      -- death only: the killing player's name
    hitters = o.hitters,    -- death only: array of all attacker names seen
  }
end

-- a fresh per-character DB: the raw event log plus the aggregates the
-- Players/Zones/Classes tabs and the export statistics are computed from
function GMF.Schema.newCharDB()
  return {
    version = GMF.Schema.VERSION,
    events = {},     -- array of event records, oldest first
    players = {},    -- name -> { name, kills, deaths, class, race, faction, level, firstSeen, lastSeen, zones }
    zones = {},      -- zone  -> { kills, deaths }
    classes = {},    -- class -> { kills, deaths }
    totals = { kills = 0, deaths = 0, streak = 0, bestStreak = 0 },
    settings = {
      nemesisAlert = GMF.Schema.SETTING_DEFAULTS.nemesisAlert,
      nemesisThreshold = GMF.Schema.SETTING_DEFAULTS.nemesisThreshold,
      suppressInInstances = GMF.Schema.SETTING_DEFAULTS.suppressInInstances,
      shareSightings = GMF.Schema.SETTING_DEFAULTS.shareSightings,
      nameplateDistance = GMF.Schema.SETTING_DEFAULTS.nameplateDistance,
      debugAll = GMF.Schema.SETTING_DEFAULTS.debugAll,
      themeAccent = GMF.Schema.SETTING_DEFAULTS.themeAccent,
      themeBgAlpha = GMF.Schema.SETTING_DEFAULTS.themeBgAlpha,
      themePreset = GMF.Schema.SETTING_DEFAULTS.themePreset,
    },
  }
end

-- force db[key] to be a table (corrupt/legacy saved vars must not crash pairs)
local function ensureTable(db, key)
  if type(db[key]) ~= "table" then db[key] = {} end
  return db[key]
end

-- adapt whatever is in the saved variable to the current schema; a nil or
-- non-table DB (first login) becomes a fresh one. Called once at ADDON_LOADED.
function GMF.Schema.migrate(db)
  if type(db) ~= "table" then return GMF.Schema.newCharDB() end
  db.version = GMF.Schema.VERSION
  ensureTable(db, "events")
  ensureTable(db, "players")
  ensureTable(db, "zones")
  ensureTable(db, "classes")
  if type(db.totals) ~= "table" then
    db.totals = { kills = 0, deaths = 0, streak = 0, bestStreak = 0 }
  end
  ensureTable(db, "settings")
  for k, v in pairs(GMF.Schema.SETTING_DEFAULTS) do
    if db.settings[k] == nil then db.settings[k] = v end
  end
  return db
end
