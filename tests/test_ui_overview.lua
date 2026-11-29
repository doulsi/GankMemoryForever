-- test_ui_overview.lua — the redesigned Overview tab: a dashboard of stat
-- cards (Kills/Deaths/K/D/Best streak) plus decorated body sections (Nemeses
-- with skull + class color, Top zones, Recent activity with colored KILL/DEATH
-- tags) and one dimmed help hint. Pure builders (overviewModel/overviewText/
-- overviewCards/eventLine/colorTag) are asserted directly; the pane machine
-- must show the cards on the overview tab only.
dofile("tests/wow_stub.lua")
WOW.reset()
WOW.loadAddon()

-- colorTag: RGBA table -> |cffRRGGBB
eq(GMF.UI.colorTag({ 1, 0, 0 }), "|cffff0000", "colorTag red")
eq(GMF.UI.colorTag({ 0, 0, 0 }), "|cff000000", "colorTag black")
ok(GMF.UI.colorTag({ 0.30, 0.95, 0.35 }):match("^|cff%x%x%x%x%x%x$") ~= nil, "colorTag format")

-- empty database: model flags empty, text shows the empty line + help hint only
local m = GMF.UI.overviewModel()
eq(m.empty, true, "empty flag with no events")
eq(m.kills, 0, "empty kills")
eq(m.deaths, 0, "empty deaths")
eq(m.kd, "-", "empty K/D is dash")
eq(#m.nemeses, 0, "no nemeses when empty")
eq(#m.zones, 0, "no zones when empty")
eq(#m.recent, 0, "no recent when empty")
local txt = GMF.UI.overviewText()
ok(txt:find(GMF.L.EMPTY, 1, true) ~= nil, "empty state line shown")
ok(txt:find("/gmf export file", 1, true) ~= nil, "help hint mentions /gmf export file")
ok(txt:find("/gmf debug file", 1, true) ~= nil, "help hint mentions /gmf debug file")
ok(txt:find(GMF.L.SEC_RECENT, 1, true) == nil, "no sections when empty")

-- populated database: 2 kills on a Mage in STV, 2 deaths by a Rogue (nemesis),
-- 1 kill in Durotar
GMF.Recorder.record({ type = "kill", name = "Victim", class = "Mage", faction = "Horde", level = 60, t = 100 })
GMF.Recorder.record({ type = "kill", name = "Victim", class = "Mage", faction = "Horde", level = 60, t = 200 })
GMF.Recorder.record({ type = "death", name = "Ganker", killer = "Ganker", class = "Rogue", faction = "Horde", hitters = { "Ganker" }, t = 300 })
GMF.Recorder.record({ type = "death", name = "Ganker", killer = "Ganker", class = "Rogue", faction = "Horde", hitters = { "Ganker" }, t = 400 })
WOW.zone = "Durotar"
GMF.Recorder.record({ type = "kill", name = "Noob", t = 500 })
WOW.zone = "Stranglethorn Vale"

m = GMF.UI.overviewModel()
eq(m.empty, false, "not empty after events")
eq(m.kills, 3, "model kills")
eq(m.deaths, 2, "model deaths")
eq(m.kd, "1.50", "model K/D")
eq(m.bestStreak, 2, "model best streak")
eq(#m.nemeses, 1, "one nemesis")
eq(m.nemeses[1].name, "Ganker", "nemesis name")
eq(m.nemeses[1].deaths, 2, "nemesis death count")
eq(#m.zones, 2, "two zones")
eq(m.zones[1].name, "Stranglethorn Vale", "top zone by activity")
eq(m.zones[1].kills, 2, "top zone kills")
eq(m.zones[1].deaths, 2, "top zone deaths")
eq(m.zones[2].name, "Durotar", "second zone")
eq(#m.recent, 5, "all 5 events recent")
eq(m.recent[1].t, 100, "recent oldest first")
eq(m.recent[5].t, 500, "recent newest last")

-- body text: sections in order, decorated rows
txt = GMF.UI.overviewText()
local pNem, pZon, pRec, pHelp = txt:find(GMF.L.SEC_NEMESES, 1, true), txt:find(GMF.L.SEC_ZONES, 1, true),
  txt:find(GMF.L.SEC_RECENT, 1, true), txt:find(GMF.L.HELP_HINT, 1, true)
ok(pNem ~= nil and pZon ~= nil and pRec ~= nil, "all three section headers present")
ok(pNem < pZon and pZon < pRec, "sections in order: nemeses, zones, recent")
ok(pHelp ~= nil and pHelp > pRec, "help hint at the bottom")
ok(txt:find("UI-RaidTargetingIcon_8", 1, true) ~= nil, "nemesis line carries the skull icon")
ok(txt:find("|cfffff569", 1, true) ~= nil, "nemesis line class-colored (rogue)")
ok(txt:find("killed you 2x", 1, true) ~= nil, "nemesis kill count")
ok(txt:find("Stranglethorn Vale  K:2 D:2  K/D:1.00", 1, true) ~= nil, "top zone line")
ok(txt:find("Durotar  K:1 D:0  K/D:1.00", 1, true) ~= nil, "second zone line")
ok(txt:find("KILL", 1, true) ~= nil, "recent kill tag")
ok(txt:find("DEATH", 1, true) ~= nil, "recent death tag")
ok(txt:find("|cff69ccf0", 1, true) ~= nil, "recent kill name class-colored (mage)")

-- eventLine: one decorated line per event
local evs = GMF.Store.events()
local line1 = GMF.UI.eventLine(evs[1])
ok(line1:find("KILL", 1, true) ~= nil, "eventLine kill tag")
ok(line1:find("|cff", 1, true) ~= nil, "eventLine tag colored")
ok(line1:find("|cff69ccf0", 1, true) ~= nil, "eventLine victim class color")
ok(line1:find("Victim", 1, true) ~= nil, "eventLine name")
ok(line1:find("Stranglethorn Vale", 1, true) ~= nil, "eventLine zone")
ok(line1:find("[world]", 1, true) ~= nil, "eventLine context")
local line3 = GMF.UI.eventLine(evs[3])
ok(line3:find("DEATH", 1, true) ~= nil, "eventLine death tag")
ok(line3:find("UI-RaidTargetingIcon_8", 1, true) ~= nil, "eventLine nemesis skull on death row")
ok(line3:find("|cfffff569", 1, true) ~= nil, "eventLine killer class color")
ok(line3:find("Ganker", 1, true) ~= nil, "eventLine killer name")

-- stat cards: label/value/color per card
local cards = GMF.UI.overviewCards()
eq(#cards, 4, "four stat cards")
eq(cards[1].label, GMF.L.STAT_KILLS, "card 1 label")
eq(cards[1].value, "3", "card 1 value")
eq(cards[2].label, GMF.L.STAT_DEATHS, "card 2 label")
eq(cards[2].value, "2", "card 2 value")
eq(cards[3].label, GMF.L.STAT_KD, "card 3 label")
eq(cards[3].value, "1.50", "card 3 value")
eq(cards[4].label, GMF.L.STAT_STREAK, "card 4 label")
eq(cards[4].value, "2", "card 4 value")
ok(type(cards[1].color) == "table", "cards carry a color")

-- caps: recent 6, zones 3, nemeses 4
WOW.reset()
WOW.loadAddon()
for i = 1, 8 do
  WOW.zone = "Z" .. i
  GMF.Recorder.record({ type = "kill", name = "V" .. i, t = 100 + i * 10 })
end
WOW.zone = "Stranglethorn Vale"
m = GMF.UI.overviewModel()
eq(#m.recent, 6, "recent capped at 6")
eq(m.recent[1].name, "V3", "recent keeps the newest 6")
eq(#m.zones, 3, "zones capped at 3")
eq(m.zones[1].name, "Z1", "zones tie-broken by name")
for i = 1, 5 do
  GMF.Recorder.record({ type = "death", name = "N" .. i, killer = "N" .. i, hitters = { "N" .. i }, t = 1000 + i * 100 })
  GMF.Recorder.record({ type = "death", name = "N" .. i, killer = "N" .. i, hitters = { "N" .. i }, t = 2000 + i * 100 })
end
m = GMF.UI.overviewModel()
eq(#m.nemeses, 4, "nemeses capped at 4")
eq(m.nemeses[1].name, "N1", "nemeses sorted by deaths desc, name asc")
eq(m.nemeses[4].name, "N4", "fourth nemesis")

-- pane machine: the overview tab shows the body + all card widgets, list tabs
-- hide them; the render path runs clean and live-refreshes on new events
GMF.UI.set({ visible = true, tab = "overview" })
local p = GMF.UI._shownPanes()
eq(p.overview, true, "overview pane shows the body")
eq(p.ovCardL1, true, "overview pane shows card labels")
eq(p.ovCardV4, true, "overview pane shows card values")
eq(p.scrollFrame, false, "overview pane hides the list")
GMF.UI.set({ tab = "kills" })
p = GMF.UI._shownPanes()
eq(p.overview, nil, "list pane hides the overview body")
eq(p.ovCardL1, nil, "list pane hides card labels")
eq(p.ovCardV4, nil, "list pane hides card values")
eq(p.scrollFrame, true, "list pane shows the list")
GMF.UI.set({ tab = "overview" })
p = GMF.UI._shownPanes()
eq(p.ovCardV1, true, "cards back on the overview tab")
local killsBefore = GMF.UI.overviewModel().kills
GMF.Recorder.record({ type = "kill", name = "Late", t = 99999 })
eq(GMF.UI.overviewModel().kills, killsBefore + 1, "model updates after a live event")
GMF.UI.set({ visible = false })
ok(true, "overview dashboard render path runs without errors")
