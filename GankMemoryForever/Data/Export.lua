-- Export.lua — building and saving the data/statistics export.
--
-- The game offers addons no file picker and there is no io/os on this client,
-- so "export to file" means: write the text into the addon's own
-- SavedVariables, which ARE on-disk Lua files the user can open and share:
--   global        WTF\SavedVariables\GankMemoryForever.lua            (GankMemoryDB)
--   per-character WTF\Account\<ACC>\<REALM>\<CHAR>\SavedVariables\...  (GankMemoryCharDB)
-- SavedVariables are flushed to disk on /reload or logout only, so every save
-- reminds the user to /reload. The export is written into BOTH files (chunked
-- at CHUNK bytes on line boundaries, keys KEY, KEY_2, ... plus a KEY_META
-- record with size/chunk count/time) so it survives whichever file the user
-- finds first (/gmf path prints the exact locations).
--
-- The report has two parts: a statistics section (totals, top victims, top
-- killers, per-zone and per-class aggregates — same data as the Players/Zones/
-- Classes tabs) and the raw event log in pipe format. /gmf export prints it to
-- chat, /gmf export stats prints only the statistics, /gmf export file saves.
GMF.Export = {}

-- chunk cap per SavedVariables string: large enough to be few chunks, small
-- enough to stay well inside the client's saved-variable write limits
GMF.Export.CHUNK = 100000

local function fmtKD(k, d)
  if (k or 0) + (d or 0) == 0 then return "-" end
  return string.format("%.2f", (k or 0) / math.max(1, d or 0))
end

local function safe(v, default)
  if GMF.isSecret and GMF.isSecret(v) then return default end
  if v == nil then return default end
  return v
end

-- display name of an event row: the recorded name, else the killer/hitters of
-- a death (rows recorded before the killer-pseudo feature have an empty name)
local function eventDisplayName(e)
  if e.name and e.name ~= "" then return e.name end
  if e.killer and e.killer ~= "" then return e.killer end
  if e.hitters and type(e.hitters[1]) == "string" and e.hitters[1] ~= "" then return e.hitters[1] end
  return nil
end
GMF.Export.eventDisplayName = eventDisplayName

local function headerLines()
  local realm = type(GankMemoryDB) == "table" and GankMemoryDB.realm or nil
  local char = GMF.safeName and UnitName and GMF.safeName(UnitName("player")) or nil
  return {
    "# GankMemoryForever export v" .. tostring(GMF.VERSION),
    "# realm: " .. tostring(safe(realm, "?")) .. "  character: " .. tostring(safe(char, "?")),
    "# exported: " .. GMF.date("%Y-%m-%d %H:%M:%S"),
  }
end

-- players aggregate sorted by a field (kills/deaths) desc, capped at `limit`
local function sortedPlayers(db, field, limit)
  local list = {}
  for name, p in pairs(db.players) do
    table.insert(list, p)
  end
  table.sort(list, function(a, b)
    local fa, fb = a[field] or 0, b[field] or 0
    if fa == fb then return tostring(a.name or "") < tostring(b.name or "") end
    return fa > fb
  end)
  local out = {}
  for i = 1, math.min(limit or 25, #list) do out[#out + 1] = list[i] end
  return out
end

-- statistics section: totals + top victims (names you killed) + top killers
-- (names that killed you) + per-zone / per-class aggregates
local function statsLines()
  local db = GMF.Store.db()
  local t = db.totals
  local lines = {
    "# --- statistics ---",
    "# totals|kills|deaths|kd|bestStreak",
    table.concat({ "totals", t.kills or 0, t.deaths or 0, fmtKD(t.kills, t.deaths), t.bestStreak or 0 }, "|"),
    "# victims|name|class|race|faction|level|kills|deaths|kd|lastSeen",
  }
  for _, p in ipairs(sortedPlayers(db, "kills", 25)) do
    table.insert(lines, table.concat({
      "victim", p.name or "?", p.class or "", p.race or "", p.faction or "",
      p.level or "", p.kills or 0, p.deaths or 0, fmtKD(p.kills, p.deaths),
      GMF.date("%Y-%m-%d %H:%M", p.lastSeen or 0),
    }, "|"))
  end
  table.insert(lines, "# killers|name|class|race|faction|level|kills|deaths|kd|lastSeen")
  for _, p in ipairs(sortedPlayers(db, "deaths", 25)) do
    table.insert(lines, table.concat({
      "killer", p.name or "?", p.class or "", p.race or "", p.faction or "",
      p.level or "", p.kills or 0, p.deaths or 0, fmtKD(p.kills, p.deaths),
      GMF.date("%Y-%m-%d %H:%M", p.lastSeen or 0),
    }, "|"))
  end
  -- nemeses: the players flagged by the radar (deaths >= threshold)
  table.insert(lines, "# nemeses|name|class|race|faction|level|deaths|kills|lastZone|lastSeen")
  local thr = GMF.Nemesis and GMF.Nemesis.threshold and GMF.Nemesis.threshold() or 2
  for _, p in ipairs(sortedPlayers(db, "deaths", 25)) do
    if (p.deaths or 0) >= thr and (p.deaths or 0) > 0 then
      local zone = nil
      if type(p.zones) == "table" then for z in pairs(p.zones) do zone = z break end end
      table.insert(lines, table.concat({
        "nemesis", p.name or "?", p.class or "", p.race or "", p.faction or "",
        p.level or "", p.deaths or 0, p.kills or 0, zone or "",
        GMF.date("%Y-%m-%d %H:%M", p.lastSeen or 0),
      }, "|"))
    end
  end
  table.insert(lines, "# zones|zone|kills|deaths|kd")
  local zones = {}
  for z, e in pairs(db.zones) do table.insert(zones, { name = z, kills = e.kills or 0, deaths = e.deaths or 0 }) end
  table.sort(zones, function(a, b) return (a.kills + a.deaths) > (b.kills + b.deaths) end)
  for _, z in ipairs(zones) do
    table.insert(lines, table.concat({ "zone", z.name, z.kills, z.deaths, fmtKD(z.kills, z.deaths) }, "|"))
  end
  table.insert(lines, "# classes|class|kills|deaths|kd")
  local classes = {}
  for c, e in pairs(db.classes) do table.insert(classes, { name = c, kills = e.kills or 0, deaths = e.deaths or 0 }) end
  table.sort(classes, function(a, b) return (a.kills + a.deaths) > (b.kills + b.deaths) end)
  for _, c in ipairs(classes) do
    table.insert(lines, table.concat({ "class", c.name, c.kills, c.deaths, fmtKD(c.kills, c.deaths) }, "|"))
  end
  return lines
end
GMF.Export.statsLines = statsLines

-- statistics-only report (for /gmf export stats)
function GMF.Export.statsText()
  local lines = headerLines()
  for _, l in ipairs(statsLines()) do table.insert(lines, l) end
  return table.concat(lines, "\n")
end

-- full report: header + statistics + raw event log
-- # t|type|name|class|race|faction|level|zone|subzone|x|y|context|killer
function GMF.Export.build()
  local lines = headerLines()
  for _, l in ipairs(statsLines()) do table.insert(lines, l) end
  table.insert(lines, "# --- events ---")
  table.insert(lines, "# t|type|name|class|race|faction|level|zone|subzone|x|y|context|killer")
  for _, e in ipairs(GMF.Store.events()) do
    table.insert(lines, table.concat({
      e.t, e.type, eventDisplayName(e) or "", e.class or "", e.race or "",
      e.faction or "", e.level or "", e.zone or "", e.subzone or "",
      string.format("%.3f", e.x or 0), string.format("%.3f", e.y or 0),
      e.context or "", e.killer or "",
    }, "|"))
  end
  return table.concat(lines, "\n")
end

-- split on line boundaries so no chunk cuts a line in half
local function splitChunks(text)
  local chunks, rest = {}, text
  while #rest > GMF.Export.CHUNK do
    local head = rest:sub(1, GMF.Export.CHUNK)
    local cut = #(head:match("^.*\n") or "")
    if cut < 1 then cut = GMF.Export.CHUNK end
    chunks[#chunks + 1] = rest:sub(1, cut)
    rest = rest:sub(cut + 1)
  end
  chunks[#chunks + 1] = rest
  return chunks
end
GMF.Export.splitChunks = splitChunks

-- save `text` under `key` into BOTH SavedVariables tables (global + per-char
-- file), chunked; stale chunks from a previous larger export are cleared and a
-- KEY_META record is written. Returns the meta table.
function GMF.Export.save(key, text)
  if type(text) ~= "string" then text = tostring(text) end
  local chunks = splitChunks(text)
  if type(GankMemoryDB) ~= "table" then GankMemoryDB = {} end
  local targets = { GankMemoryDB }
  if type(GankMemoryCharDB) == "table" then targets[#targets + 1] = GankMemoryCharDB end
  for _, db in ipairs(targets) do
    for i, c in ipairs(chunks) do
      db[i == 1 and key or (key .. "_" .. i)] = c
    end
    for i = #chunks + 1, #chunks + 64 do
      local k = key .. "_" .. i
      if db[k] ~= nil then db[k] = nil end
    end
    db[key .. "_META"] = { at = GMF.now(), size = #text, chunks = #chunks, version = tostring(GMF.VERSION) }
  end
  local meta = GankMemoryDB[key .. "_META"]
  GMF.print(string.format(GMF.L.FILE_SAVED, key, key))
  GMF.print(string.format(GMF.L.EXPORT_SAVED, key, #text, #chunks, GMF.date("%Y-%m-%d %H:%M:%S", meta.at), key, key, key))
  return meta
end

-- kept for older callers/tests; the real implementation is GMF.Export.save
function GMF.saveToFile(key, text)
  return GMF.Export.save(key, text)
end

-- one-line status for the Export tab: when/where the last file save happened
function GMF.Export.statusText(key)
  key = key or "GMF_EXPORT"
  local meta = nil
  if type(GankMemoryDB) == "table" then meta = GankMemoryDB[key .. "_META"] end
  if not meta and type(GankMemoryCharDB) == "table" then meta = GankMemoryCharDB[key .. "_META"] end
  if type(meta) ~= "table" then return GMF.L.EXPORT_STATUS_NONE end
  return string.format(GMF.L.EXPORT_STATUS, GMF.date("%Y-%m-%d %H:%M:%S", meta.at or 0),
    meta.size or 0, meta.chunks or 1, key, key, key)
end
