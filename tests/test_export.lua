-- test_export.lua — v0.2.13 export rework: the export report has a statistics
-- section (totals, victims, killers, zones, classes) plus the raw event log;
-- "Save to file" (/gmf export file, Export tab button) writes it CHUNKED into
-- BOTH SavedVariables tables (global GankMemoryDB -> WTF\SavedVariables file,
-- per-character GankMemoryCharDB -> WTF\Account\... file) with a KEY_META
-- record, clearing stale chunks from a previous larger export.
dofile("tests/wow_stub.lua")
WOW.reset()
WOW.loadAddon()

-- a couple of events so statistics have something to aggregate
GMF.recordEvent({ type = "kill", name = "Victim One", class = "Mage", race = "Gnome", faction = "Horde", level = 40, zone = "Stranglethorn Vale", context = "world", t = GMF.now() - 60 })
GMF.recordEvent({ type = "death", name = "Killer Two", class = "Rogue", level = 45, zone = "Stranglethorn Vale", context = "world", t = GMF.now() - 30, killer = "Killer Two" })

-- the full report: header + statistics + raw events
local full = GMF.Export.build()
ok(full:find("# GankMemoryForever export v" .. GMF.VERSION, 1, true) ~= nil, "export header has the addon version")
ok(full:find("# --- statistics ---", 1, true) ~= nil, "export has a statistics section")
ok(full:find("# --- events ---", 1, true) ~= nil, "export has an events section")
ok(full:find("totals|2|1|", 1, true) ~= nil or full:find("totals|1|1|", 1, true) ~= nil, "totals line present (dedupe may merge)")
ok(full:find("victim|Victim One|Mage", 1, true) ~= nil, "victims section lists Victim One with class")
ok(full:find("killer|Killer Two|Rogue", 1, true) ~= nil, "killers section lists Killer Two with class")
ok(full:find("zone|Stranglethorn Vale|", 1, true) ~= nil, "zones section lists the zone")
ok(full:find("class|Mage|", 1, true) ~= nil, "classes section lists the class")
ok(full:find("|kill|Victim One|Mage|", 1, true) ~= nil, "raw event row present in pipe format")

-- statistics-only report
local stats = GMF.Export.statsText()
ok(stats:find("# --- statistics ---", 1, true) ~= nil, "statsText has statistics")
ok(stats:find("# --- events ---", 1, true) == nil, "statsText has no raw events")

-- chunking splits on line boundaries and reassembles exactly
local big = {}
for i = 1, 5000 do big[#big + 1] = "line " .. i .. " some padding padding padding padding" end
big = table.concat(big, "\n")
GMF.Export.CHUNK = 1000
local chunks = GMF.Export.splitChunks(big)
ok(#chunks > 1, "large text is split into several chunks")
local rejoined = table.concat(chunks, "")
eq(rejoined, big, "chunks reassemble to the exact original text")
for _, c in ipairs(chunks) do
  ok(#c <= GMF.Export.CHUNK, "chunk within the size cap")
  ok(c:sub(-1) == "\n" or c == chunks[#chunks], "chunk ends on a line boundary")
end
GMF.Export.CHUNK = 100000

-- /gmf export file writes chunked into BOTH SavedVariables tables + META
GankMemoryDB = nil
GankMemoryCharDB = GMF.Schema.migrate(GankMemoryCharDB)
WOW.chat = {}
GMF.Slash.handle("export file")
ok(type(GankMemoryDB) == "table" and type(GankMemoryDB.GMF_EXPORT) == "string", "export file writes GMF_EXPORT into the global DB (global SavedVariables file)")
ok(type(GankMemoryCharDB.GMF_EXPORT) == "string", "export file writes GMF_EXPORT into the per-character DB (per-character file)")
eq(GankMemoryDB.GMF_EXPORT, GankMemoryCharDB.GMF_EXPORT, "both files get the same export text")
ok(GankMemoryDB.GMF_EXPORT:find("Victim One", 1, true) ~= nil, "export contains the events")
ok(GankMemoryDB.GMF_EXPORT:find("# --- statistics ---", 1, true) ~= nil, "file export contains the statistics section")
local meta = GankMemoryDB.GMF_EXPORT_META
ok(type(meta) == "table" and meta.chunks >= 1 and meta.size == #GankMemoryDB.GMF_EXPORT, "GMF_EXPORT_META records size/chunks")
ok(type(GankMemoryCharDB.GMF_EXPORT_META) == "table", "per-character DB also gets the META record")
local sawSaved = false
local sawReload = false
for _, m in ipairs(WOW.chat) do
  local s = tostring(m)
  if s:find("GMF_EXPORT", 1, true) and s:find("SavedVariables", 1, true) then sawSaved = true end
  if s:find("/reload", 1, true) then sawReload = true end
end
ok(sawSaved, "file export message names the SavedVariables file")
ok(sawReload, "file export message reminds /reload flushes to disk")

-- stale chunks from a previous larger export are cleared
GankMemoryDB.GMF_EXPORT_7 = "stale"
GankMemoryCharDB.GMF_EXPORT_7 = "stale"
GMF.Slash.handle("export file")
ok(GankMemoryDB.GMF_EXPORT_7 == nil and GankMemoryCharDB.GMF_EXPORT_7 == nil, "stale chunks are cleared on re-save")

-- /gmf export stats prints only the statistics to chat
WOW.chat = {}
GMF.Slash.handle("export stats")
local sawStats, sawEvents = false, false
for _, m in ipairs(WOW.chat) do
  local s = tostring(m)
  if s:find("# --- statistics ---", 1, true) then sawStats = true end
  if s:find("# --- events ---", 1, true) then sawEvents = true end
end
ok(sawStats, "/gmf export stats prints the statistics to chat")
ok(not sawEvents, "/gmf export stats does not print raw events")

-- /gmf export where prints the file locations + the last-save status
WOW.chat = {}
GMF.Slash.handle("export where")
local sawPath, sawStatus = false, false
for _, m in ipairs(WOW.chat) do
  local s = tostring(m)
  if s:find("WTF", 1, true) and s:find("SavedVariables", 1, true) then sawPath = true end
  if s:find("Last file save:", 1, true) then sawStatus = true end
end
ok(sawPath, "/gmf export where prints the SavedVariables locations")
ok(sawStatus, "/gmf export where shows the last file-save status")

-- /gmf export still prints the full report to chat and opens the Export tab
WOW.chat = {}
GMF.Slash.handle("export")
local sawFull = false
for _, m in ipairs(WOW.chat) do
  if tostring(m):find("# --- events ---", 1, true) then sawFull = true end
end
ok(sawFull, "/gmf export prints the full report (stats + events) to chat")
eq(GMF.UI.state.tab, "export", "/gmf export opens the Export tab")
ok(GMF.UI.exportText() == GMF.Export.build(), "GMF.UI.exportText matches GMF.Export.build")

-- statusText: none before any save, details after
GankMemoryDB.GMF_EXPORT_META = nil
GankMemoryCharDB.GMF_EXPORT_META = nil
eq(GMF.Export.statusText("GMF_EXPORT"), GMF.L.EXPORT_STATUS_NONE, "statusText reports 'not saved yet' before any save")
GMF.Slash.handle("export file")
ok(GMF.Export.statusText("GMF_EXPORT"):find("Last file save:", 1, true) ~= nil, "statusText shows the last save after /gmf export file")
