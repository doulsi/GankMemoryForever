-- Store.lua — saved variables: event log with dedupe/cap, aggregates
-- (totals/players/zones/classes), and the PvP-only prune that drops legacy
-- PvE-instance events and rebuilds the aggregates.
GMF.Store = {}

function GMF.Store.init()
  GankMemoryCharDB = GMF.Schema.migrate(GankMemoryCharDB)
  if type(GankMemoryDB) ~= "table" then GankMemoryDB = {} end
  GankMemoryDB.realm = GankMemoryDB.realm or (GetRealmName and GetRealmName()) or "Unknown"
  GMF.Store.prune()
  if GMF.Store._rebuildDedupeIndex then GMF.Store._rebuildDedupeIndex() end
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

-- the per-character settings table, with defaults filled for missing keys
function GMF.Store.settings()
  local db = GMF.Store.db()
  if type(db.settings) ~= "table" then db.settings = {} end
  for k, v in pairs(GMF.Schema.SETTING_DEFAULTS) do
    if db.settings[k] == nil then db.settings[k] = v end
  end
  return db.settings
end

-- dedupe index: (type|name) -> timestamp of the most recent event. Built from
-- the event log on init/prune/reset, updated on every insert. Makes the
-- duplicate check O(1) instead of scanning the last 20 events linearly.
local dedupeIndex = {}

local function dedupeKey(ev)
  return ev.type .. "|" .. (ev.name or "")
end

local function rebuildDedupeIndex()
  dedupeIndex = {}
  local db = GMF.Store.db()
  for _, e in ipairs(db.events) do
    if e.name and e.name ~= "" then
      local k = dedupeKey(e)
      if not dedupeIndex[k] or e.t > dedupeIndex[k] then
        dedupeIndex[k] = e.t
      end
    end
  end
end
GMF.Store._rebuildDedupeIndex = rebuildDedupeIndex -- exposed for tests

-- returns the earlier event when ev is a duplicate (same type+name within the
-- dedupe window), so the caller can merge richer fields into it instead of
-- dropping the newer capture (e.g. a chat "You killed X." kill recorded a
-- moment before the unit-token kill that carries class/level)
local function recentDuplicate(db, ev)
  if not ev.name or ev.name == "" then return nil end
  local k = dedupeKey(ev)
  local lastT = dedupeIndex[k]
  if lastT and ev.t >= lastT and ev.t - lastT <= GMF.Schema.DEDUPE_WINDOW then
    -- index hit: find the actual event (scan backwards from the end, but
    -- only within the dedupe window - typically 1-2 events)
    for i = #db.events, math.max(1, #db.events - 5), -1 do
      local e = db.events[i]
      if e.t < lastT then break end
      if e.type == ev.type and e.name == ev.name then return e end
    end
  end
  return nil
end

-- merge fields the stored duplicate lacks (identity fields from a later,
-- richer capture path); returns true when anything changed
local MERGE_FIELDS = { "class", "race", "faction", "level", "zone", "subzone", "x", "y", "context", "killer" }
local function mergeInto(db, dup, ev)
  local changed = false
  for _, f in ipairs(MERGE_FIELDS) do
    if dup[f] == nil and ev[f] ~= nil then dup[f] = ev[f] changed = true end
  end
  if type(ev.hitters) == "table" and type(dup.hitters) ~= "table" then
    dup.hitters = ev.hitters
    changed = true
  end
  if changed and ev.name and ev.name ~= "" then
    local p = db.players[ev.name]
    if p then
      for _, f in ipairs(MERGE_FIELDS) do
        if ev[f] ~= nil and p[f] == nil then p[f] = ev[f] end
      end
    end
  end
  return changed
end

-- repaint the window when it is open; pcall'd so a broken UI can never break
-- recording. Debounced: rapid successive events (fast PvP) trigger a single
-- refresh 0.3s after the last event instead of one per event.
local refreshPending = false
local function refreshUI()
  if not (GMF.UI and GMF.UI.state and GMF.UI.state.visible and GMF.UI.refresh) then return end
  if refreshPending then return end
  refreshPending = true
  if C_Timer and C_Timer.After then
    pcall(C_Timer.After, 0.3, function()
      refreshPending = false
      if GMF.UI and GMF.UI.state and GMF.UI.state.visible and GMF.UI.refresh then
        pcall(GMF.UI.refresh)
      end
    end)
  else
    -- no C_Timer: refresh immediately (fallback)
    refreshPending = false
    pcall(GMF.UI.refresh)
  end
end

-- retroactive enrichment: when /who answers for a name, fill the missing
-- identity fields of that name's recent events (a kill recorded before the
-- /who result arrived gets its class/race/level)
function GMF.Store.enrichRecent(name, fields)
  if not name or name == "" or type(fields) ~= "table" then return end
  local db = GMF.Store.db()
  local now = GMF.now()
  local changed = false
  for i = #db.events, math.max(1, #db.events - 50), -1 do
    local e = db.events[i]
    if now - (e.t or 0) > 300 then break end
    if e.name == name or e.killer == name then
      for f, v in pairs(fields) do
        if e[f] == nil and v ~= nil then e[f] = v changed = true end
      end
    end
  end
  if changed then
    local p = db.players[name]
    if p then
      for f, v in pairs(fields) do
        if p[f] == nil and v ~= nil then p[f] = v end
      end
    end
    refreshUI()
  end
  return changed
end

-- increment t[key].kills or .deaths (zones/classes aggregates)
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

-- fold one event into totals (kills/deaths/streak) and the players/zones/
-- classes aggregates; also used to rebuild them after a prune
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

-- append one event: when it duplicates a recent (type,name) event, merge the
-- fields the stored copy lacks instead of dropping the richer capture;
-- otherwise insert (capped), fold into the aggregates and refresh the open UI.
-- Returns true when a new event was actually stored.
function GMF.Store.addEvent(ev)
  local db = GMF.Store.db()
  local dup = recentDuplicate(db, ev)
  if dup then
    -- duplicate: merge whatever the earlier event lacks, keep the first copy
    if mergeInto(db, dup, ev) then refreshUI() end
    return false
  end
  table.insert(db.events, ev)
  -- update the dedupe index
  if ev.name and ev.name ~= "" then
    local k = dedupeKey(ev)
    if not dedupeIndex[k] or ev.t > dedupeIndex[k] then
      dedupeIndex[k] = ev.t
    end
  end
  while #db.events > GMF.Schema.MAX_EVENTS do table.remove(db.events, 1) end
  aggregate(db, ev)
  -- keep an open window in sync with new events (a broken UI must not
  -- break recording)
  refreshUI()
  return true
end

-- a misparsed name is a whole sentence (pre-v0.2.4 parser bug, e.g. a Drain
-- Soul system line stored as a death name): pseudos are at most 3 words
local function badName(name)
  if type(name) ~= "string" or name == "" then return false end
  local words = 0
  for _ in name:gmatch("%S+") do words = words + 1 end
  return words > 3 or #name > 40
end
GMF.Store.badName = badName

function GMF.Store.prune()
  local db = GMF.Store.db()
  -- PvP only: drop legacy PvE-instance events (recorded before the PvP-only
  -- filter existed) and misparsed-name events, then rebuild the aggregates
  local kept, dropped = {}, false
  for _, ev in ipairs(db.events) do
    if ev.context == "instance" or badName(ev.name) or badName(ev.killer) then
      dropped = true
    else
      kept[#kept + 1] = ev
    end
  end
  while #kept > GMF.Schema.MAX_EVENTS do table.remove(kept, 1) end
  db.events = kept
  if GMF.Store._rebuildDedupeIndex then GMF.Store._rebuildDedupeIndex() end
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

-- merge the death-recap attackers (array of { name, class }) into the most
-- recent death event: fills the killer pseudo when the death was recorded
-- without one (BG/arena deaths are kept even with no parsed attacker), merges
-- hitters, and folds a newly-named killer into the players aggregate without
-- double-counting the totals (the death itself was already counted).
function GMF.Store.applyDeathRecap(names)
  if type(names) ~= "table" or #names == 0 then return false end
  local db = GMF.Store.db()
  local ev
  for i = #db.events, math.max(1, #db.events - 20), -1 do
    if db.events[i].type == "death" then ev = db.events[i] break end
  end
  if not ev then return false end
  local changed = false
  local hadName = ev.name ~= nil and ev.name ~= ""
  ev.hitters = type(ev.hitters) == "table" and ev.hitters or {}
  local seen = {}
  for _, h in ipairs(ev.hitters) do seen[h] = true end
  for _, n in ipairs(names) do
    if type(n.name) == "string" and n.name ~= "" and not seen[n.name] then
      seen[n.name] = true
      ev.hitters[#ev.hitters + 1] = n.name
      changed = true
    end
  end
  if not hadName and names[1] and names[1].name and names[1].name ~= "" then
    ev.name = names[1].name
    ev.killer = ev.killer or names[1].name
    changed = true
  end
  if not ev.killer and names[1] and names[1].name and names[1].name ~= "" then
    ev.killer = names[1].name
    changed = true
  end
  local kname = ev.killer or ev.name
  if kname and kname ~= "" then
    local p = db.players[kname]
    if not p then
      p = { name = kname, kills = 0, deaths = 0, firstSeen = ev.t, lastSeen = ev.t, zones = {} }
      db.players[kname] = p
    end
    if not hadName then p.deaths = p.deaths + 1 end -- the death was counted under an empty name
    p.lastSeen = ev.t
    if ev.zone then p.zones[ev.zone] = (p.zones[ev.zone] or 0) + 1 end
    for _, n in ipairs(names) do
      if n.name == kname then
        if n.class and p.class == nil then p.class = n.class end
        if n.race and p.race == nil then p.race = n.race end
        if ev.class == nil and n.class then ev.class = n.class changed = true end
        if ev.race == nil and n.race then ev.race = n.race changed = true end
      end
    end
  end
  if changed then refreshUI() end
  return changed
end

-- wipe all recorded data (/gmf reset): replace the per-character DB with a
-- fresh schema DB (aggregates included)
function GMF.Store.reset()
  GankMemoryCharDB = GMF.Schema.newCharDB()
  if GMF.Store._rebuildDedupeIndex then GMF.Store._rebuildDedupeIndex() end
end
