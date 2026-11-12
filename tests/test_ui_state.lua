-- test_ui_state.lua — UI state tests: tabs, sort, search, multi-select
-- filters, collect() per tab.
dofile("tests/wow_stub.lua")
WOW.reset()
WOW.loadAddon()

GMF.Pipeline.record({ type = "kill", name = "Alpha", t = 100 })
GMF.Pipeline.record({ type = "kill", name = "Beta", t = 101 })
GMF.Pipeline.record({ type = "kill", name = "Beta", t = 300 })
GMF.Pipeline.record({ type = "death", name = "Alpha", killer = "Alpha", t = 400 }) -- world PvP death (player attacker)

GMF.UI.set({ tab = "players" })
eq(GMF.UI.state.tab, "players", "tab set")
GMF.UI.set({ tab = "nope" })
eq(GMF.UI.state.tab, "players", "invalid tab rejected")

-- multi-select filters: empty set = all, non-table rejected
GMF.UI.set({ factions = { Horde = true } })
eq(GMF.UI.state.factions.Horde, true, "faction set stored")
eq(GMF.UI.setAllows(GMF.UI.state.factions, "Horde"), true, "listed faction allowed")
eq(GMF.UI.setAllows(GMF.UI.state.factions, "Alliance"), false, "unlisted faction blocked")
GMF.UI.set({ factions = "Horde" })
eq(type(GMF.UI.state.factions), "table", "non-table filter value rejected")
GMF.UI.set({ factions = {} })
eq(GMF.UI.setAllows(GMF.UI.state.factions, "Alliance"), true, "empty set means all")

GMF.UI.set({ sortCol = "kills", sortAsc = false })
local data = GMF.UI.collect("players")
eq(#data, 2, "players tab collects all players")
eq(data[1].name, "Beta", "sorted by kills desc")

GMF.UI.set({ sortAsc = true })
data = GMF.UI.collect("players")
eq(data[1].name, "Alpha", "sorted by kills asc")

GMF.UI.set({ search = "alp" })
data = GMF.UI.collect("players")
eq(#data, 1, "search filters players")
eq(data[1].name, "Alpha", "search match")
GMF.UI.set({ search = "" })

eq(#GMF.UI.collect("kills"), 3, "kills tab collects kills only")
eq(#GMF.UI.collect("deaths"), 1, "deaths tab collects deaths only")
eq(#GMF.UI.collect("zones"), 1, "zones tab collects zones")
eq(#GMF.UI.collect("classes"), 0, "no class recorded without cache")

eq(GMF.UI.matchesEvent(GMF.Store.events()[1]), true, "matchesEvent default passes")
GMF.UI.set({ contexts = { bg = true } })
eq(GMF.UI.matchesEvent(GMF.Store.events()[1]), false, "context set excludes world event")
GMF.UI.set({ contexts = { world = true, bg = true } })
eq(GMF.UI.matchesEvent(GMF.Store.events()[1]), true, "multi-select context includes world event")
GMF.UI.set({ contexts = {} })
GMF.UI.set({ visible = true })
eq(GMF.UI.state.visible, true, "visible flag set")

-- dropdown toggle: from "all", clicking one option keeps the others selected
GMF.UI._toggleOption("factions", "Horde")
eq(GMF.UI.setAllows(GMF.UI.state.factions, "Horde"), false, "unchecked option is filtered out")
eq(GMF.UI.setAllows(GMF.UI.state.factions, "Alliance"), true, "other option stays selected")
GMF.UI._toggleOption("factions", "Horde")
eq(next(GMF.UI.state.factions) == nil, true, "re-selecting everything collapses back to All")
