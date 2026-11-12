-- Schema.lua — data shapes and limits: event/character-DB schema, version,
-- caps (events/players/cache), migration.
GMF.Schema = {}

GMF.Schema.VERSION = 2
GMF.Schema.MAX_EVENTS = 5000
GMF.Schema.MAX_PLAYERS = 2000
GMF.Schema.MAX_CACHE = 500
GMF.Schema.DEDUPE_WINDOW = 2
GMF.Schema.CACHE_TTL = 3600

function GMF.Schema.newEvent(o)
  return {
    t = o.t or GMF.now(),
    type = o.type,
    name = o.name or "",
    class = o.class,
    race = o.race,
    faction = o.faction,
    level = o.level,
    zone = o.zone,
    subzone = o.subzone,
    x = o.x,
    y = o.y,
    context = o.context or "world",
    killer = o.killer,
    hitters = o.hitters,
  }
end

function GMF.Schema.newCharDB()
  return {
    version = GMF.Schema.VERSION,
    events = {},
    players = {},
    zones = {},
    classes = {},
    totals = { kills = 0, deaths = 0, streak = 0, bestStreak = 0 },
  }
end

local function ensureTable(db, key)
  if type(db[key]) ~= "table" then db[key] = {} end
  return db[key]
end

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
  return db
end
