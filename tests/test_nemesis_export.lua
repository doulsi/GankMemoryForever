-- test_nemesis_export.lua — phase 10: the export report gains a nemeses
-- section (players with deaths >= threshold) and /gmf nemesis [n] prints the
-- top nemeses to chat.
dofile("tests/wow_stub.lua")
WOW.reset()
WOW.loadAddon()

GMF.Recorder.record({ type = "death", name = "Ganker", killer = "Ganker", hitters = { "Ganker" }, t = 100 })
GMF.Recorder.record({ type = "death", name = "Ganker", killer = "Ganker", hitters = { "Ganker" }, t = 200 })
GMF.Recorder.record({ type = "death", name = "Ganker", killer = "Ganker", hitters = { "Ganker" }, t = 300 })
GMF.Recorder.record({ type = "death", name = "Poker", killer = "Poker", hitters = { "Poker" }, t = 400 })
GMF.Recorder.record({ type = "kill", name = "Victim", class = "Mage", t = 500 })

-- Nemesis.list: threshold-filtered, sorted by deaths desc, capped
local list = GMF.Nemesis.list(10)
eq(#list, 1, "one nemesis at the default threshold 2")
eq(list[1].name, "Ganker", "the nemesis is Ganker")
eq(list[1].deaths, 3, "Ganker has 3 deaths on us")
GMF.Store.settings().nemesisThreshold = 1
eq(#GMF.Nemesis.list(10), 2, "threshold 1 also flags Poker")
eq(#GMF.Nemesis.list(1), 1, "list respects the limit")
GMF.Store.settings().nemesisThreshold = 2

-- export report: nemeses section with the threshold-filtered players
local report = GMF.Export.build()
ok(report:find("# nemeses|name|class|race|faction|level|deaths|kills|", 1, true) ~= nil,
  "export report has a nemeses section header")
local nemLine = report:match("(nemesis|Ganker|[^\n]*)")
ok(nemLine ~= nil, "export has a nemesis line for Ganker")
ok(nemLine:find("|3|0|", 1, true) ~= nil, "nemesis line carries deaths|kills (3|0)")
ok(nemLine:find("Stranglethorn Vale", 1, true) ~= nil, "nemesis line carries the last zone")
ok(report:find("nemesis|Poker", 1, true) == nil, "Poker (below threshold) is not in the nemeses section")
ok(GMF.Export.statsText():find("# nemeses|", 1, true) ~= nil, "statistics-only export includes nemeses too")

-- /gmf nemesis [n] prints the nemeses to chat
local before = #WOW.chat
SlashCmdList.GMF("nemesis")
ok(#WOW.chat > before and WOW.chat[#WOW.chat]:find("Ganker", 1, true) ~= nil,
  "/gmf nemesis prints the nemesis to chat")
ok(WOW.chat[#WOW.chat]:find("3", 1, true) ~= nil, "nemesis line shows the death count")

-- empty ledger: friendly message, no error
GMF.Store.reset()
local before2 = #WOW.chat
SlashCmdList.GMF("nemesis")
ok(#WOW.chat > before2 and WOW.chat[#WOW.chat]:find("No nemeses", 1, true) ~= nil,
  "/gmf nemesis on an empty ledger prints the empty message")
