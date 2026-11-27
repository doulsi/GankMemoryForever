-- test_ui_graphics.lua — UI graphics pass (phase 8): class-colored names,
-- faction banner icons in cells + filter dropdown options, skull marker on
-- nemesis rows, title-bar faction icon; the full render path must run clean.
dofile("tests/wow_stub.lua")
WOW.reset()
WOW.loadAddon()

-- two deaths on Ganker (nemesis at default threshold 2), one kill on a Mage
GMF.Recorder.record({ type = "death", name = "Ganker", killer = "Ganker", hitters = { "Ganker" }, t = 100 })
GMF.Recorder.record({ type = "death", name = "Ganker", killer = "Ganker", hitters = { "Ganker" }, t = 200 })
GMF.Recorder.record({ type = "kill", name = "Victim", class = "Mage", faction = "Horde", t = 300 })

-- class color resolution: localized name, classFile, unknown
eq(GMF.UI.classColor("Mage"), "ff69ccf0", "class color by localized name")
eq(GMF.UI.classColor("MAGE"), "ff69ccf0", "class color by classFile")
eq(GMF.UI.classColor("Nope"), nil, "unknown class has no color")
eq(GMF.UI.classColor(nil), nil, "nil class has no color")

-- faction banner icons
eq(GMF.UI.factionIcon("Horde"), "Interface\\Icons\\INV_BannerPVP_01", "horde banner")
eq(GMF.UI.factionIcon("Alliance"), "Interface\\Icons\\INV_BannerPVP_02", "alliance banner")
eq(GMF.UI.factionIcon(nil), nil, "unknown faction has no icon")

-- nameDisplay: skull + class color for a nemesis, plain otherwise
local nd = GMF.UI.nameDisplay("Ganker", "Rogue", true)
ok(nd:find("|T", 1, true) ~= nil and nd:find("UI-RaidTargetingIcon_8", 1, true) ~= nil,
  "nemesis name carries the skull icon tag")
ok(nd:find("|cfffff569", 1, true) ~= nil, "nemesis name carries the class color")
ok(nd:find("Ganker", 1, true) ~= nil, "name text present")
eq(GMF.UI.nameDisplay("Poker", nil, false), "Poker", "non-nemesis name is plain")

-- cellDisplay: players tab nemesis row gets the skull, kills tab name colored
local ganker = GMF.Store.players().Ganker
local cd = GMF.UI.cellDisplay(ganker, "name", "players")
ok(cd:find("UI-RaidTargetingIcon_8", 1, true) ~= nil, "players-tab nemesis row shows the skull")
local killEv = GMF.Store.events()[3]
eq(killEv.name, "Victim", "third event is the kill")
local cd2 = GMF.UI.cellDisplay(killEv, "name", "kills")
ok(cd2:find("|cff69ccf0", 1, true) ~= nil, "kills-tab name colored by the victim's class")
local cd3 = GMF.UI.cellDisplay({ name = "X", faction = "Horde" }, "faction", "players")
ok(cd3:find("INV_BannerPVP_01", 1, true) ~= nil, "faction cell carries the banner icon")
eq(GMF.UI.cellDisplay({ name = "Zone1", kills = 1 }, "name", "zones"), "Zone1", "zone rows stay plain")

-- filter dropdown option labels: faction icon / class color
ok(GMF.UI.optionLabel("factions", "Alliance"):find("INV_BannerPVP_02", 1, true) ~= nil,
  "faction filter option has the banner icon")
ok(GMF.UI.optionLabel("classes", "Mage"):find("|cff69ccf0", 1, true) ~= nil,
  "class filter option is class-colored")
eq(GMF.UI.optionLabel("contexts", "world"), "World", "context label still localized")

-- the full window render path (rows + popup labels + title faction icon) runs clean
GMF.UI.set({ visible = true, tab = "players" })
GMF.UI.set({ tab = "kills" })
GMF.UI.set({ tab = "deaths" })
GMF.UI.set({ tab = "zones" })
GMF.UI.set({ visible = false })
ok(true, "window render with icon decorations runs without errors")
