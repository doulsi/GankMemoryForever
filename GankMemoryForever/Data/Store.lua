-- Store.lua — saved variables: event log with dedupe/cap, aggregates
-- (totals/players/zones/classes), and the PvP-only prune that drops legacy
-- PvE-instance events and rebuilds the aggregates.
GMF.Store = {}

function GMF.Store.init()
  GankMemoryCharDB = GMF.Schema.migrate(GankMemoryCharDB)
  if type(GankMemoryDB) ~= "table" then GankMemoryDB = {} end
  GankMemoryDB.realm = GankMemoryDB.realm or (GetRealmName and GetRealmName()) or "Unknown"
  GMF.Store.prune()
end

function GMF.Store.db()
  return GankMemoryCharDB
end

function GMF.Store.totals()
  return GMF.Store.db().totals
end

function GMF.Store.events()
  return GMF.Store.db().events
end

function GMF.Store.players()
  return GMF.Store.db().players
end

local function recentDuplicate(db, ev)
  local n = #db.events
  for i = n, math.max(1, n - 20), -1 do
    local e = db.events[i]
    if e.t > ev.t or ev.t - e.t > GMF.Schema.DEDUPE_WINDOW then break end
    if e.type == ev.type and e.name == ev.name then return true end
  end
  return false
end

local function bump(t, key, field)
  local e = t[key]
  if not e then
    e = { kills = 0, deaths = 0 }
    t[key] = e
  end
  if field == "kill" then
    e.kills = e.kills + 1
  else
    e.deaths = e.deaths + 1
  end
end

local function aggregate(db, ev)
  local tot = db.totals
  if ev.type == "kill" then
    tot.kills = tot.kills + 1
    tot.streak = tot.streak + 1
    if tot.streak > tot.bestStreak then tot.bestStreak = tot.streak end
  elseif ev.type == "death" then
    tot.deaths = tot.deaths + 1
    tot.streak = 0
  end
  if ev.name and ev.name ~= "" then
    local p = db.players[ev.name]
    if not p then
      p = { name = ev.name, kills = 0, deaths = 0, firstSeen = ev.t, lastSeen = ev.t, zones = {} }
      db.players[ev.name] = p
    end
    if ev.type == "kill" then
      p.kills = p.kills + 1
    else
      p.deaths = p.deaths + 1
    end
    p.lastSeen = ev.t
    if ev.class then p.class = ev.class end
    if ev.race then p.race = ev.race end
    if ev.faction then p.faction = ev.faction end
    if ev.level then p.level = ev.level end
    if ev.zone then p.zones[ev.zone] = (p.zones[ev.zone] or 0) + 1 end
  end
  if ev.zone then bump(db.zones, ev.zone, ev.type) end
  if ev.class then bump(db.classes, ev.class, ev.type) end
end

function GMF.Store.addEvent(ev)
  local db = GMF.Store.db()
  if recentDuplicate(db, ev) then return false end
  table.insert(db.events, ev)
  while #db.events > GMF.Schema.MAX_EVENTS do table.remove(db.events, 1) end
  aggregate(db, ev)
  -- keep an open window in sync with new events (a broken UI must not
  -- break recording)
  if GMF.UI and GMF.UI.state and GMF.UI.state.visible and GMF.UI.refresh then
    pcall(GMF.UI.refresh)
  end
  return true
end

function GMF.Store.prune()
  local db = GMF.Store.db()
  -- PvP only: drop legacy PvE-instance events (recorded before the PvP-only
  -- filter existed) and rebuild the aggregates from what remains
  local kept, dropped = {}, false
  for _, ev in ipairs(db.events) do
    if ev.context == "instance" then dropped = true else kept[#kept + 1] = ev end
  end
  while #kept > GMF.Schema.MAX_EVENTS do table.remove(kept, 1) end
  db.events = kept
  if dropped then
    db.totals = { kills = 0, deaths = 0, streak = 0, bestStreak = 0 }
    db.players = {}
    db.zones = {}
    db.classes = {}
    for _, ev in ipairs(db.events) do aggregate(db, ev) end
  end
  local n = 0
  for _ in pairs(db.players) do n = n + 1 end
  if n > GMF.Schema.MAX_PLAYERS then
    local list = {}
    for name, p in pairs(db.players) do
      table.insert(list, { name = name, lastSeen = p.lastSeen or 0 })
    end
    table.sort(list, function(a, b) return a.lastSeen < b.lastSeen end)
    for i = 1, n - GMF.Schema.MAX_PLAYERS do db.players[list[i].name] = nil end
  end
end

function GMF.Store.reset()
  GankMemoryCharDB = GMF.Schema.newCharDB()
end
