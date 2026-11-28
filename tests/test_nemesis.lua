-- test_nemesis.lua — nemesis radar (phase 5): players who killed you >= the
-- threshold are flagged from the recorded deaths; seeing one on a nameplate /
-- target / mouseover raises a raid warning + sound (60 s re-alert throttle),
-- puts a skull over their nameplate and adds a tooltip line. Settings defaults
-- + migration, /gmf alert + /gmf threshold, event wiring.
dofile("tests/wow_stub.lua")
WOW.reset()
-- legacy v2 DB without a settings table: migration must add the defaults
GankMemoryCharDB = { version = 2, events = {}, players = {}, zones = {}, classes = {},
  totals = { kills = 0, deaths = 0, streak = 0, bestStreak = 0 } }
WOW.loadAddon()

-- legacy DB migrated: settings defaults present, schema version stamped
eq(GankMemoryCharDB.version, GMF.Schema.VERSION, "schema version stamped on migrate")
eq(GMF.Store.settings().nemesisAlert, true, "nemesis alert default on")
eq(GMF.Store.settings().nemesisThreshold, 2, "nemesis threshold default 2")

-- two deaths by the same player -> nemesis at the default threshold 2
GMF.Recorder.record({ type = "death", name = "Ganker", killer = "Ganker", hitters = { "Ganker" }, t = 100 })
GMF.Recorder.record({ type = "death", name = "Ganker", killer = "Ganker", hitters = { "Ganker" }, t = 200 })
eq(GMF.Store.players().Ganker.deaths, 2, "two deaths recorded for Ganker")
ok(GMF.Nemesis.isNemesis("Ganker"), "Ganker is a nemesis at threshold 2")
GMF.Recorder.record({ type = "death", name = "Poker", killer = "Poker", hitters = { "Poker" }, t = 300 })
ok(not GMF.Nemesis.isNemesis("Poker"), "one death is below the nemesis threshold")

WOW.units.nameplate1 = { name = "Ganker", isPlayer = true, faction = "Horde", class = "Rogue",
  race = "Orc", level = 60, guid = "Player-9999", attackPlayer = true, dead = false }

-- direct check: raid warning + sound + chat line, returns true
local fired = GMF.Nemesis.checkUnit("nameplate1", "nameplate")
eq(fired, true, "checkUnit alerts on a nemesis")
eq(#WOW.raidNotices, 1, "raid warning raised for the nemesis")
eq(#WOW.sounds, 1, "warning sound played")
ok(WOW.chat[#WOW.chat]:find("Ganker", 1, true) ~= nil, "chat line names the nemesis")
ok(WOW.raidNotices[1]:find("nemesis", 1, true) or WOW.raidNotices[1]:find("NEMESIS", 1, true), "raid warning says nemesis")

-- re-alert throttle (60 s window per name)
GMF.Nemesis.checkUnit("nameplate1", "nameplate")
eq(#WOW.raidNotices, 1, "re-alert throttled within 60 s")
GMF.Nemesis.lastAlert["ganker"] = GMF.now() - 61
GMF.Nemesis.checkUnit("nameplate1", "nameplate")
eq(#WOW.raidNotices, 2, "alert fires again after the re-alert window")

-- nameplate skull icon
local plate = C_NamePlate.GetNamePlateForUnit("nameplate1")
local icon = GMF.Nemesis.iconForPlate(plate)
ok(icon ~= nil, "skull icon created on the nemesis nameplate")
eq(icon.shown, true, "skull icon shown while the nemesis plate is up")
GMF.Nemesis.unmarkPlate("nameplate1")
eq(icon.shown, false, "skull hidden when the nameplate is removed")

-- below the threshold: no alert
WOW.units.nameplate2 = { name = "Poker", isPlayer = true, faction = "Horde", guid = "Player-8888", attackPlayer = true }
eq(GMF.Nemesis.checkUnit("nameplate2", "nameplate"), false, "no alert below the nemesis threshold")
eq(#WOW.raidNotices, 2, "still only the Ganker alerts")

-- a Secret unit name must not error and must not alert
WOW.units.nameplate3 = { name = { __secret = true }, isPlayer = true, faction = "Horde", guid = "Player-7777", attackPlayer = true }
eq(GMF.Nemesis.checkUnit("nameplate3", "nameplate"), false, "secret name ignored safely")
eq(#WOW.raidNotices, 2, "no alert for a secret-named unit")

-- a friendly player is not a nemesis even with a record (hostility check)
WOW.units.target = { name = "Ganker", isPlayer = true, faction = "Alliance", guid = "Player-9999", attackPlayer = false }
eq(GMF.Nemesis.checkUnit("target", "target"), false, "same-faction unit is not alerted")
WOW.units.target = nil

-- tooltip line on the nemesis unit
local tooltip = {
  GetUnit = function() return "nameplate1" end,
  AddLine = function(self, txt) table.insert(WOW.tooltipLines, tostring(txt)) end,
}
GMF.Nemesis.tooltipUnit(tooltip)
ok(#WOW.tooltipLines > 0 and WOW.tooltipLines[#WOW.tooltipLines]:find("killed you", 1, true) ~= nil,
  "tooltip shows the nemesis line")
-- tooltip registered through TooltipDataProcessor at init
eq(#WOW.tooltipPostCalls, 1, "tooltip post-call registered at init")

-- event wiring: NAME_PLATE_UNIT_ADDED through the real event frame
GMF.Nemesis.lastAlert = {}
GMF.Events.frame:Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
eq(#WOW.raidNotices, 3, "NAME_PLATE_UNIT_ADDED triggers the nemesis alert")
GMF.Events.frame:Fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
eq(icon.shown, false, "NAME_PLATE_UNIT_REMOVED hides the skull")

-- radar off: no alert even for a nemesis
SlashCmdList.GMF("alert off")
eq(GMF.Store.settings().nemesisAlert, false, "alert off stored in settings")
GMF.Nemesis.lastAlert = {}
GMF.Events.frame:Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
eq(#WOW.raidNotices, 3, "no alert while the radar is off")
SlashCmdList.GMF("alert on")
eq(GMF.Store.settings().nemesisAlert, true, "alert on stored")

-- threshold command
SlashCmdList.GMF("threshold 5")
eq(GMF.Store.settings().nemesisThreshold, 5, "threshold set via slash")
ok(not GMF.Nemesis.isNemesis("Ganker"), "Ganker below the raised threshold")
SlashCmdList.GMF("threshold 2")
ok(GMF.Nemesis.isNemesis("Ganker"), "Ganker a nemesis again at threshold 2")
SlashCmdList.GMF("threshold banana")
eq(GMF.Store.settings().nemesisThreshold, 2, "invalid threshold rejected")
