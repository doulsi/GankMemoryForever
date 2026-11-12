dofile("tests/wow_stub.lua")
WOW.reset()
WOW.loadAddon()

-- Regression: on the WoW: Forever client registering COMBAT_LOG_EVENT_UNFILTERED
-- is a Blizzard-UI-only action and gets the addon blocked. No frame may register it.
for _, fr in ipairs(WOW.frames) do
  eq(fr.events["COMBAT_LOG_EVENT_UNFILTERED"], nil, "no frame registers COMBAT_LOG_EVENT_UNFILTERED")
end

-- frame wiring: UNIT_HEALTH on target reaches GMF.UnitEvents.onUnitHealth
local function fireUnitEvent(unit)
  for _, fr in ipairs(WOW.frames) do fr:Fire("UNIT_HEALTH", unit) end
end

local function fireTarget()
  for _, fr in ipairs(WOW.frames) do fr:Fire("PLAYER_TARGET_CHANGED") end
end

local function setTarget(t)
  WOW.units.target = t
  fireTarget()
end

-- direct classifier call with an explicit timestamp (the event has none)
local function unitHealth(unit, dead, t)
  if unit == "player" then WOW.playerDead = dead else WOW.units[unit].dead = dead end
  GMF.UnitEvents.onUnitHealth(unit, t)
end

setTarget({ name = "Badguy", class = "Mage", race = "Human", faction = "Horde", level = 60, isPlayer = true, dead = true })
fireUnitEvent("target")
local evs = GMF.Store.events()
eq(#evs, 1, "kill recorded via UNIT_HEALTH wiring")
eq(evs[1].type, "kill", "kill type")
eq(evs[1].name, "Badguy", "victim name")
eq(evs[1].class, "Mage", "class enriched from enemy cache")
eq(evs[1].faction, "Horde", "faction from cache")
eq(evs[1].level, 60, "level from cache")
eq(evs[1].zone, "Stranglethorn Vale", "zone recorded")
eq(evs[1].subzone, "Booty Bay", "subzone recorded")
eq(evs[1].x, 0.35, "x coordinate via C_Map")
eq(evs[1].context, "world", "world context")

fireUnitEvent("target")
eq(#GMF.Store.events(), 1, "repeated UNIT_HEALTH while target stays dead ignored")

local T = evs[1].t + 100

-- target revives and dies again -> second kill
unitHealth("target", false, T)
unitHealth("target", true, T + 1)
eq(#GMF.Store.events(), 2, "second kill after revive recorded")

-- world death without a hostile-player attacker = PvE (mob/environment): ignored
unitHealth("player", true, T + 2)
eq(#GMF.Store.events(), 2, "world death without player attacker ignored (PvP only)")
unitHealth("player", true, T + 2.5)
eq(#GMF.Store.events(), 2, "repeated UNIT_HEALTH while player stays dead ignored")
unitHealth("player", false, T + 3)

-- NPC target death ignored (PvP only)
setTarget({ name = "Raptor", faction = "Horde", isPlayer = false, dead = true })
unitHealth("target", true, T + 4)
eq(#GMF.Store.events(), 2, "NPC death ignored (PvP only)")

-- friendly player death ignored
setTarget({ name = "Buddy", faction = "Alliance", isPlayer = true, dead = true })
unitHealth("target", false, T + 5)
unitHealth("target", true, T + 6)
eq(#GMF.Store.events(), 2, "friendly player death ignored")

-- battleground context
WOW.inInstance, WOW.instanceType = true, "pvp"
setTarget({ name = "Badguy", class = "Mage", race = "Human", faction = "Horde", level = 60, isPlayer = true, dead = true })
unitHealth("target", false, T + 7)
unitHealth("target", true, T + 8)
eq(GMF.Store.events()[3].context, "bg", "battleground context")

-- arena context
WOW.inInstance, WOW.instanceType = true, "arena"
unitHealth("player", true, T + 9)
eq(GMF.Store.events()[4].type, "death", "arena death recorded")
eq(GMF.Store.events()[4].context, "arena", "arena context")
unitHealth("player", false, T + 10)
WOW.inInstance, WOW.instanceType = false, nil

-- PvE instance context: even a hostile-player kill and a death are dropped
WOW.inInstance, WOW.instanceType = true, "party"
setTarget({ name = "Duelist", faction = "Horde", isPlayer = true, dead = true })
unitHealth("target", false, T + 10.5)
unitHealth("target", true, T + 10.6)
unitHealth("player", true, T + 10.7)
eq(#GMF.Store.events(), 4, "PvE instance events ignored (PvP only)")
unitHealth("player", false, T + 10.8)
WOW.inInstance, WOW.instanceType = false, nil

-- enemy with a secret name: kill still counted, secret never stored
setTarget({ name = { __secret = true }, faction = "Horde", isPlayer = true, dead = true })
unitHealth("target", false, T + 11)
unitHealth("target", true, T + 12)
local e = GMF.Store.events()[5]
eq(e.type, "kill", "secret-named enemy kill still recorded")
eq(e.name, "", "secret name is not stored")

-- uncached enemy: recorded, class unknown
setTarget({ name = "Stranger", faction = "Horde", isPlayer = true, dead = true })
unitHealth("target", false, T + 13)
unitHealth("target", true, T + 14)
e = GMF.Store.events()[6]
eq(e.name, "Stranger", "uncached enemy still recorded")
eq(e.class, nil, "class stays unknown when enemy was never targeted")

-- store-level dedupe: same type+name within the window is dropped
GMF.Pipeline.record({ type = "kill", name = "Stranger", t = T + 14.5 })
eq(#GMF.Store.events(), 6, "duplicate within dedupe window ignored")

-- kill caught through a nameplate even when the victim is not the target
-- (the reported bug: killing an untargeted player did not show up).
-- Start from a clean event list so the counts below are exact (the frame
-- event path stamps os.time(), while the earlier cases used synthetic T+..).
GankMemoryCharDB.events = {}

WOW.units["nameplate1"] = { name = "Zugzug", faction = "Horde", isPlayer = true, dead = true }
for _, fr in ipairs(WOW.frames) do fr:Fire("NAME_PLATE_UNIT_ADDED", "nameplate1") end
for _, fr in ipairs(WOW.frames) do fr:Fire("UNIT_HEALTH", "nameplate1") end
eq(#GMF.Store.events(), 1, "nameplate kill recorded without targeting")
eq(GMF.Store.events()[1].type, "kill", "nameplate event is a kill")
eq(GMF.Store.events()[1].name, "Zugzug", "nameplate kill keeps the victim name")

-- nameplate token cleanup: after REMOVED the transition guard is dropped,
-- so a re-added unit that dies again is a fresh kill
for _, fr in ipairs(WOW.frames) do fr:Fire("NAME_PLATE_UNIT_REMOVED", "nameplate1") end
GMF.UnitEvents.onUnitHealth("nameplate1", T + 15)
eq(#GMF.Store.events(), 2, "kill after nameplate re-add is fresh")
eq(GMF.Store.events()[2].name, "Zugzug", "re-added nameplate kill keeps name")

-- PLAYER_DEAD records the player's own death once (deduped vs UNIT_HEALTH);
-- in the world the death is PvP only because a hostile player attacked first
WOW.playerDead = true
GMF.ChatCombat.attackers["Kulte Reka"] = GMF.now()
for _, fr in ipairs(WOW.frames) do fr:Fire("PLAYER_DEAD") end
eq(#GMF.Store.events(), 3, "PLAYER_DEAD records death")
eq(GMF.Store.events()[3].type, "death", "PLAYER_DEAD event is a death")
eq(GMF.Store.events()[3].name, "Kulte Reka", "death row carries the killer pseudo as name")
for _, fr in ipairs(WOW.frames) do fr:Fire("PLAYER_DEAD") end
eq(#GMF.Store.events(), 3, "repeated PLAYER_DEAD is deduped")
GMF.UnitEvents.onUnitHealth("player", false, T + 16) -- revive resets the guard

-- recording while the window is open refreshes it without error
GMF.UI.set({ visible = true })
setTarget({ name = "Zugzug", class = "Shaman", faction = "Horde", isPlayer = true, dead = true })
unitHealth("target", false, T + 17)
unitHealth("target", true, T + 18)
eq(GMF.Store.events()[4].name, "Zugzug", "kill recorded with window open")
eq(#GMF.UI.collect("kills"), 3, "open window auto-refreshed on new kill")
GMF.UI.set({ visible = false })

-- circuit breaker: a throwing event handler must never propagate to the
-- client (that is what triggers the "large number of errors" popup), and
-- after repeated failures the event is unregistered on the events frame
local realHealth = GMF.UnitEvents.onUnitHealth
GMF.UnitEvents.onUnitHealth = function() error("boom") end
local propagated = false
for i = 1, 5 do
  for _, fr in ipairs(WOW.frames) do
    local ok = pcall(function() fr:Fire("UNIT_HEALTH", "target") end)
    if not ok then propagated = true end
  end
end
eq(propagated, false, "throwing handler never propagates an error")
eq(GMF.Events.frame.events["UNIT_HEALTH"], nil, "broken event unregistered after error limit")
GMF.UnitEvents.onUnitHealth = realHealth

-- a broken UI refresh must not break event recording
GMF.UI.set({ visible = true })
local realRefresh = GMF.UI.refresh
GMF.UI.refresh = function() error("ui boom") end
local nBefore = #GMF.Store.events()
GMF.Pipeline.record({ type = "kill", name = "UiBoom", t = T + 30 })
eq(#GMF.Store.events(), nBefore + 1, "recording works even if UI refresh throws")
GMF.UI.refresh = realRefresh
GMF.UI.set({ visible = false })

-- the circuit breaker also records the failure in /gmf errors
local logged = false
for _, l in ipairs(GMF.errors) do
  if tostring(l):find("UNIT_HEALTH", 1, true) then logged = true end
end
ok(logged, "circuit breaker writes to the /gmf errors log")

-- combat chat messages: the gank from the screenshot (Tror Racha + Kulte Reka)
GankMemoryCharDB.events = {}
GMF.ChatCombat.attackers = {}
GMF.ChatCombat.damaged = {}
for _, fr in ipairs(WOW.frames) do
  fr:Fire("CHAT_MSG_SPELL_HOSTILEPLAYER_DAMAGE", "Tror Racha's Aimed Shot hits you for 112.", "Tror Racha")
  fr:Fire("CHAT_MSG_SPELL_HOSTILEPLAYER_DAMAGE", "Kulte Reka's Shadow Bolt crits you for 68.", "Kulte Reka")
end
GMF.ChatCombat.attackers["Kulte Reka"] = os.time() + 1 -- deterministic recency
eq(GMF.ChatCombat.lastAttacker(), "Kulte Reka", "last attacker tracked from combat chat")
local hitters = GMF.ChatCombat.attackersWithin()
eq(#hitters, 2, "both attackers listed")

-- my death is now attributed to the attackers
WOW.playerDead = false
GMF.UnitEvents.onUnitHealth("player", false, T + 39) -- reset the transition guard
WOW.playerDead = true
for _, fr in ipairs(WOW.frames) do fr:Fire("PLAYER_DEAD") end
local d = GMF.Store.events()[1]
eq(d.type, "death", "death recorded via PLAYER_DEAD")
eq(d.killer, "Kulte Reka", "death attributed to the most recent attacker")
eq(d.name, "Kulte Reka", "death name is the most recent attacker (shown in the list)")
eq(d.class, "Warlock", "death class guessed from the killer's spell (Shadow Bolt)")
eq(#d.hitters, 2, "death carries all recent attackers")
GMF.UnitEvents.onUnitHealth("player", false, T + 40) -- revive resets the guard

-- class identification from the spells an attacker used on us
eq(GMF.ChatCombat.classOf("Tror Racha"), "Hunter", "class guessed from Aimed Shot")
eq(GMF.ChatCombat.classOf("Kulte Reka"), "Warlock", "class guessed from Shadow Bolt")
for _, fr in ipairs(WOW.frames) do
  fr:Fire("CHAT_MSG_SPELL_PERIODIC_HOSTILEPLAYER_DAMAGE", "You suffer 12 Shadow damage from Tror Racha's Corruption.", nil)
  fr:Fire("CHAT_MSG_COMBAT_HOSTILEPLAYER_HIT", "Meleeman hits you for 5.", "Meleeman")
end
eq(GMF.ChatCombat.classOf("Tror Racha"), "Warlock", "periodic damage spell also maps (Corruption, last seen wins)")
eq(GMF.ChatCombat.classOf("Meleeman"), nil, "plain melee hit gives no class")
ok(GMF.ChatCombat.attackers["Meleeman"] ~= nil, "attacker still tracked from a spell-less message")
eq(GMF.ChatCombat.classOf("Nobody"), nil, "unknown attacker has no class")
eq(GMF.ChatCombat.classOfSpell("Fireball"), "Mage", "spell map lookup is case-insensitive-safe")
eq(GMF.ChatCombat.classOfSpell("Whirlwind"), "Warrior", "spell map: Whirlwind")
eq(GMF.ChatCombat.classOfSpell("Some Unknown Spell"), nil, "unmapped spell gives no class")

-- outgoing damage: victim parsed from my combat message
for _, fr in ipairs(WOW.frames) do
  fr:Fire("CHAT_MSG_SPELL_SELF_DAMAGE", "Your Fireball hits Zugzug for 115.", nil)
  fr:Fire("CHAT_MSG_COMBAT_SELF_HIT", "You hit Zugzug for 42.", nil)
end
eq(GMF.ChatCombat.lastDamaged(10), "Zugzug", "damaged enemy parsed from my combat chat")

-- honor gain = a PvP kill happened even if no nameplate death was seen
for _, fr in ipairs(WOW.frames) do fr:Fire("CHAT_MSG_COMBAT_HONOR_GAIN", "You have been awarded 25 honor points.") end
local evs = GMF.Store.events()
eq(evs[#evs].type, "kill", "honor gain records a kill fallback")
eq(evs[#evs].name, "Zugzug", "honor-gain kill attributed to the last damaged enemy")
for _, fr in ipairs(WOW.frames) do fr:Fire("CHAT_MSG_COMBAT_HONOR_GAIN", "You have been awarded 25 honor points.") end
eq(#GMF.Store.events(), #evs, "honor gain right after a recorded kill is deduped")

-- secret sender names are never stored
for _, fr in ipairs(WOW.frames) do
  fr:Fire("CHAT_MSG_COMBAT_HOSTILEPLAYER_HIT", { __secret = true }, { __secret = true })
end
local ac = 0
for _ in pairs(GMF.ChatCombat.attackers) do ac = ac + 1 end
eq(ac, 3, "secret attacker names are dropped (Tror Racha, Kulte Reka, Meleeman remain)")

-- a missing Pipeline module degrades to a logged error, not a crash
-- (root cause of the reported "UnitEvents.lua:58: attempt to index a nil value"
-- on PLAYER_DEAD: GMF.Pipeline was nil at runtime)
local realPipeline = GMF.Pipeline
GMF.Pipeline = nil
local n0 = #GMF.Store.events()
local okRec = pcall(GMF.recordEvent, { type = "kill", name = "NoPipe", t = T + 50 })
eq(okRec, true, "recordEvent with missing Pipeline does not throw")
eq(#GMF.Store.events(), n0, "event is dropped when Pipeline is missing")
local sawMissing = false
for _, l in ipairs(GMF.errors) do
  if tostring(l):find("GMF.Pipeline missing", 1, true) then sawMissing = true end
end
ok(sawMissing, "missing Pipeline is logged for /gmf errors")
GMF.Pipeline = realPipeline

-- all modules load in a healthy environment: no "module missing" logged
local sawModuleMissing = false
for _, l in ipairs(GMF.errors) do
  if tostring(l):find("module missing", 1, true) then sawModuleMissing = true end
end
ok(not sawModuleMissing, "no missing modules after load")

-- registration fallback: if the bulk RegisterUnitEvent is refused (throws on
-- some clients), UNIT_HEALTH falls back to per-unit then to plain RegisterEvent,
-- and the failure is logged for /gmf errors and /gmf status
local realCF = CreateFrame
CreateFrame = function(kind, ...)
  local f = realCF(kind, ...)
  f.RegisterUnitEvent = function() error("unit events refused") end
  return f
end
GMF.Events.init()
CreateFrame = realCF
eq(GMF.Events.frame.events["UNIT_HEALTH"], true, "UNIT_HEALTH falls back to plain RegisterEvent")
local sawRegErr = false
for _, l in ipairs(GMF.errors) do
  if tostring(l):find("register UNIT_HEALTH", 1, true) then sawRegErr = true end
end
ok(sawRegErr, "refused registration is logged to /gmf errors")
ok(#GMF.Events.regErrors > 0, "refused registration recorded in regErrors")

-- regression: the Forever client's sandbox has NO `os` global
-- ("attempt to index global 'os' (a nil value)") — nothing may touch os.*
local realOs = os
os = nil
local okH = pcall(GMF.UnitEvents.onUnitHealth, "target", nil)
eq(okH, true, "onUnitHealth works with os = nil (GetTime fallback)")
local okL = pcall(function()
  for _, fr in ipairs(WOW.frames) do fr:Fire("PLAYER_LOGIN") end
end)
eq(okL, true, "PLAYER_LOGIN/prune works with os = nil")
local okC = pcall(GMF.ChatCombat.onChat, "CHAT_MSG_COMBAT_HOSTILEPLAYER_HIT", "X hits you for 1.", "X")
eq(okC, true, "chat combat tracking works with os = nil")
local okR = pcall(GMF.recordEvent, { type = "kill", name = "NoOs", t = GMF.now() })
eq(okR, true, "recordEvent works with os = nil")
eq(type(GMF.date("%Y", GMF.now())), "string", "GMF.date works with os = nil")
os = realOs

-- kill-time enrichment: a nameplate enemy that dies without ever having been
-- snapshotted while alive still gets pseudo/class/race/faction/level, read
-- from the dying unit token at the death transition
GankMemoryCharDB.events = {}
GMF.ChatCombat.damaged = {}
WOW.units["nameplate2"] = { name = "NoSnap", class = "Priest", race = "Undead", faction = "Horde", level = 42, isPlayer = true, dead = true }
GMF.UnitEvents.onUnitHealth("nameplate2", T + 100)
local ke = GMF.Store.events()[1]
eq(ke.type, "kill", "never-snapshotted nameplate kill recorded")
eq(ke.name, "NoSnap", "pseudo read at death time")
eq(ke.class, "Priest", "class read at death time")
eq(ke.race, "Undead", "race read at death time")
eq(ke.faction, "Horde", "faction read at death time")
eq(ke.level, 42, "level read at death time")
ok(GMF.EnemyCache.lookup("NoSnap") ~= nil, "death-time snapshot also fills the enemy cache")

-- stageEnrich must not clobber fields captured at kill time, and must fill
-- the missing ones from the cache
GMF.Pipeline.record({ type = "kill", name = "NoSnap", class = "Warrior", t = T + 110 })
local ce = GMF.Store.events()[2]
eq(ce.class, "Warrior", "cache does not overwrite the class captured at kill time")
eq(ce.level, 42, "cache fills the level the event did not carry")

-- honor-gain fallback kill: the name comes from combat chat, class/level are
-- enriched from the enemy cache when that enemy was seen before
GankMemoryCharDB.events = {}
for _, fr in ipairs(WOW.frames) do
  fr:Fire("CHAT_MSG_COMBAT_SELF_HIT", "You hit NoSnap for 42.", nil)
  fr:Fire("CHAT_MSG_COMBAT_HONOR_GAIN", "You have been awarded 25 honor points.", nil)
end
local he = GMF.Store.events()[1]
eq(he.type, "kill", "honor-gain kill recorded")
eq(he.name, "NoSnap", "honor-gain kill attributed to the last damaged enemy")
eq(he.class, "Priest", "honor-gain kill enriched with the class from the cache")
eq(he.level, 42, "honor-gain kill enriched with the level from the cache")

-- PvP only at record time: PvE-instance events are dropped, and world deaths
-- without a player attacker are dropped too
WOW.inInstance, WOW.instanceType = true, "party"
GMF.Pipeline.record({ type = "kill", name = "InstanceKill", t = T + 120 })
GMF.Pipeline.record({ type = "death", name = "InstanceDeath", killer = "InstanceDeath", t = T + 121 })
WOW.inInstance, WOW.instanceType = false, nil
eq(#GMF.Store.events(), 1, "PvE instance events are ignored (PvP only)")
GMF.Pipeline.record({ type = "death", t = T + 122 })
eq(#GMF.Store.events(), 1, "world death without a player attacker is ignored (PvE)")
GMF.Pipeline.record({ type = "death", killer = "Ganker", t = T + 123 })
local wd = GMF.Store.events()[2]
eq(wd.type, "death", "world PvP death with a player attacker is kept")
eq(wd.killer, "Ganker", "kept death carries the killer")

-- legacy prune: PvE-instance events already in the DB are dropped and the
-- aggregates are rebuilt without them
GankMemoryCharDB.events = {
  { t = T + 200, type = "kill", name = "WorldKill", zone = "Wetlands", context = "world" },
  { t = T + 201, type = "death", name = "WorldDeath", killer = "WorldDeath", zone = "Wetlands", context = "world" },
  { t = T + 202, type = "death", name = "", zone = "Excavation Site: Wetlands", context = "instance" },
  { t = T + 203, type = "kill", name = "DungeonVictim", zone = "Excavation Site: Wetlands", context = "instance" },
}
GankMemoryCharDB.totals = { kills = 2, deaths = 2, streak = 0, bestStreak = 1 }
GankMemoryCharDB.players = { WorldKill = { name = "WorldKill", kills = 1, deaths = 0, firstSeen = T + 200, lastSeen = T + 200, zones = {} } }
GankMemoryCharDB.zones = { Wetlands = { kills = 1, deaths = 1 }, ["Excavation Site: Wetlands"] = { kills = 1, deaths = 1 } }
GankMemoryCharDB.classes = {}
GMF.Store.prune()
eq(#GMF.Store.events(), 2, "prune drops legacy PvE-instance events")
eq(GMF.Store.totals().kills, 1, "aggregates rebuilt without PvE: kills")
eq(GMF.Store.totals().deaths, 1, "aggregates rebuilt without PvE: deaths")
eq(GMF.Store.totals().bestStreak, 1, "aggregates rebuilt without PvE: best streak")
eq(GMF.Store.db().zones["Excavation Site: Wetlands"], nil, "PvE zone aggregate removed")
ok(GMF.Store.players().WorldKill ~= nil, "world player aggregate kept after rebuild")

-- /who interface fallback: name -> class/race/level with no nameplate needed
GMF.EnemyCache.WHO_COOLDOWN = 0 -- tests run faster than the real cooldown
GankMemoryCharDB.events = {}
WOW.whoQuery = nil
GMF.Pipeline.record({ type = "kill", name = "WhoTarget", t = T + 300 })
eq(WOW.whoQuery, "WhoTarget", "/who queried for an uncached enemy in the world")
WOW.whoResults = { { "WhoTarget", "SomeGuild", 42, "Orc", "Shaman", "Stranglethorn Vale" } }
for _, fr in ipairs(WOW.frames) do fr:Fire("WHO_LIST_UPDATE") end
local we = GMF.EnemyCache.lookup("WhoTarget")
ok(we ~= nil, "/who result stored in the enemy cache")
eq(we.class, "Shaman", "/who gives the class")
eq(we.race, "Orc", "/who gives the race")
eq(we.level, 42, "/who gives the level")

-- cached enemies are not re-queried
WOW.whoQuery = nil
GMF.Pipeline.record({ type = "kill", name = "NoSnap", t = T + 310 })
eq(WOW.whoQuery, nil, "no /who query for an already cached enemy")

-- a name learned via /who gets its class on later events from the cache
GMF.Pipeline.record({ type = "kill", name = "WhoTarget2", t = T + 320 })
WOW.whoResults = { { "WhoTarget2", "", 30, "Human", "Mage", "STV" } }
for _, fr in ipairs(WOW.frames) do fr:Fire("WHO_LIST_UPDATE") end
GMF.Pipeline.record({ type = "kill", name = "WhoTarget2", t = T + 400 })
local we2
for _, e in ipairs(GMF.Store.events()) do
  if e.name == "WhoTarget2" and e.t == T + 400 then we2 = e end
end
eq(we2.class, "Mage", "later events for the same name get the /who class from the cache")
