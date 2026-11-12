-- test_store.lua — Store/Schema tests: event cap, aggregates, dedupe,
-- prune, reset.
dofile("tests/wow_stub.lua")
WOW.reset()
WOW.loadAddon()

GMF.Schema.MAX_EVENTS = 5
GMF.Schema.MAX_PLAYERS = 3

local function ev(type, name, t)
  return GMF.Schema.newEvent({ type = type, name = name, zone = "STV", class = "Mage", t = t })
end

for i = 1, 7 do GMF.Store.addEvent(ev("kill", "Enemy" .. i, 1000 + i)) end
GMF.Store.addEvent(ev("death", "Enemy1", 2000))

local db = GMF.Store.db()
eq(#db.events, 5, "event log capped at MAX_EVENTS")

local t = GMF.Store.totals()
eq(t.kills, 7, "kill total")
eq(t.deaths, 1, "death total")
eq(t.streak, 0, "streak reset by death")
eq(t.bestStreak, 7, "best streak kept")

eq(db.players.Enemy1.kills, 1, "player kill count")
eq(db.players.Enemy1.deaths, 1, "player death count")
eq(db.zones.STV.kills, 7, "zone kills")
eq(db.classes.Mage.deaths, 1, "class deaths")

GMF.Store.prune()
local n = 0
for _ in pairs(db.players) do n = n + 1 end
eq(n, 3, "player map pruned to MAX_PLAYERS")
ok(db.players.Enemy1 ~= nil, "most recently seen player kept after prune")

GMF.Store.reset()
eq(#GMF.Store.events(), 0, "reset clears events")
eq(GMF.Store.totals().kills, 0, "reset clears totals")
