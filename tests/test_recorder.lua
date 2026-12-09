-- test_recorder.lua — end-to-end capture tests: UNIT_HEALTH/nameplate kills,
-- deaths with killer attribution, PvP-only filter, enrichment (enemy cache,
-- /who), honor-gain fallback, circuit breaker, Forever quirks (no os
-- global, secret values).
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
-- (no recent hostile sighting either: the memory must stay empty here)
GMF.UnitEvents.hostileSightings = {}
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
GMF.Recorder.record({ type = "kill", name = "Stranger", t = T + 14.5 })
eq(#GMF.Store.events(), 6, "duplicate within dedupe window ignored")

-- regression: UnitName returns a Secret value at the death moment even though
-- the name was readable when the unit was first seen (nameplate added): the
-- kill must still carry the pseudo, recovered from the remembered unit->name
WOW.units["nameplate3"] = { name = "SecretAtDeath", class = "Rogue", race = "Troll", faction = "Horde", level = 30, isPlayer = true, dead = false }
for _, fr in ipairs(WOW.frames) do fr:Fire("NAME_PLATE_UNIT_ADDED", "nameplate3") end
eq(GMF.EnemyCache.unitNames["nameplate3"], "SecretAtDeath", "name remembered when the nameplate was added")
WOW.units["nameplate3"].name = { __secret = true } -- Forever quirk: secret at the death moment
unitHealth("nameplate3", true, T + 14.6)
e = GMF.Store.events()[7]
eq(e.type, "kill", "secret-at-death nameplate kill still recorded")
eq(e.name, "SecretAtDeath", "kill keeps the pseudo remembered before the name went secret")
eq(e.class, "Rogue", "death-time snapshot enriches under the remembered name")

-- same for deaths: an attacker whose name was readable while targeting us but
-- Secret at the death moment is still attributed via the remembered name, even
-- when the combat-chat attacker map is empty (chat events refused)
WOW.units["nameplate4"] = { name = "SneakyGanker", faction = "Horde", isPlayer = true, dead = false, target = "player" }
for _, fr in ipairs(WOW.frames) do fr:Fire("UNIT_TARGET", "nameplate4") end
ok(GMF.ChatCombat.attackers["SneakyGanker"] ~= nil, "UNIT_TARGET tracks the attacker name")
WOW.units["nameplate4"].name = { __secret = true }
GMF.ChatCombat.attackers = {} -- chat refused: only the targeting scan can prove PvP
unitHealth("player", false, T + 14.7) -- reset the death transition guard
unitHealth("player", true, T + 14.8)
local d2 = GMF.Store.events()[8]
eq(d2.type, "death", "death recorded from targeting evidence alone")
eq(d2.name, "SneakyGanker", "death carries the remembered attacker pseudo despite the secret live name")
unitHealth("player", false, T + 14.85) -- revive resets the death transition guard
WOW.units["nameplate4"].target = nil -- stop targeting so later tests are unaffected
GMF.ChatCombat.attackers = {}

-- UNIT_NAME_UPDATE: the client resolves a Secret name later; the unit->name
-- memory picks it up and the next kill uses it
WOW.units["nameplate5"] = { name = { __secret = true }, faction = "Horde", isPlayer = true, dead = false }
for _, fr in ipairs(WOW.frames) do fr:Fire("NAME_PLATE_UNIT_ADDED", "nameplate5") end
eq(GMF.EnemyCache.unitNames["nameplate5"], nil, "secret name is not remembered at nameplate-add time (stale name dropped)")
WOW.units["nameplate5"].name = "ResolvedLater"
for _, fr in ipairs(WOW.frames) do fr:Fire("UNIT_NAME_UPDATE", "nameplate5") end
eq(GMF.EnemyCache.unitNames["nameplate5"], "ResolvedLater", "UNIT_NAME_UPDATE remembers the resolved name")
unitHealth("nameplate5", true, T + 14.9)
eq(GMF.Store.events()[9].name, "ResolvedLater", "kill uses the name resolved via UNIT_NAME_UPDATE")

-- a re-targeted unit with a secret name drops the previous token's name, so a
-- kill cannot be mis-attributed to the old target
setTarget({ name = { __secret = true }, faction = "Horde", isPlayer = true, dead = false })
eq(GMF.EnemyCache.unitNames["target"], nil, "secret live name on target change clears the stale remembered name")
local ti = GMF.EnemyCache.unitInfo["target"]
ok(ti == nil or ti.name == nil, "secret live name on target change drops the stale remembered identity")
unitHealth("target", false, T + 14.95) -- revive resets the transition guard
unitHealth("target", true, T + 15.0)
eq(GMF.Store.events()[10].name, "", "kill on a never-readably-named target has no name (not the old target's)")

-- regression: unit API values (class/race/level here) can be Secret at the
-- death moment even though they were readable when the unit was first seen:
-- the kill must still carry the full identity, from the token memory, and the
-- death-time snapshot must not wipe the cached entry
WOW.units["nameplate6"] = { name = "SecretClass", class = "Mage", race = "Human", faction = "Horde", level = 55, isPlayer = true, dead = false }
for _, fr in ipairs(WOW.frames) do fr:Fire("NAME_PLATE_UNIT_ADDED", "nameplate6") end
eq(GMF.EnemyCache.entries["SecretClass"].class, "Mage", "class cached while the enemy was visible")
WOW.units["nameplate6"].class = { __secret = true } -- Secret at the death moment
WOW.units["nameplate6"].race = { __secret = true }
WOW.units["nameplate6"].level = { __secret = true }
unitHealth("nameplate6", true, T + 15.1)
e = GMF.Store.events()[11]
eq(e.type, "kill", "secret-at-death identity kill still recorded")
eq(e.name, "SecretClass", "kill keeps the remembered name")
eq(e.class, "Mage", "kill keeps the class remembered before the value went secret")
eq(e.race, "Human", "kill keeps the race remembered before the value went secret")
eq(e.level, 55, "kill keeps the level remembered before the value went secret")
eq(GMF.EnemyCache.entries["SecretClass"].class, "Mage", "death-time snapshot does not wipe the cached class")

-- a death attributed to that killer gets the class from the (unwiped) cache
GMF.ChatCombat.attackers["SecretClass"] = GMF.now()
unitHealth("player", false, T + 15.2) -- reset the death transition guard
unitHealth("player", true, T + 15.3)
local d3 = GMF.Store.events()[12]
eq(d3.type, "death", "death recorded")
eq(d3.name, "SecretClass", "death name is the attacker")
eq(d3.class, "Mage", "death class comes from the enemy cache, not wiped at kill time")
unitHealth("player", false, T + 15.4) -- revive resets the death transition guard
GMF.ChatCombat.attackers = {}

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
GMF.Recorder.record({ type = "kill", name = "UiBoom", t = T + 30 })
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
  fr:Fire("CHAT_MSG_COMBAT_HOSTILEPLAYER_HIT", "Kulte Reka hits you for 68.", "Kulte Reka")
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
eq(#d.hitters, 2, "death carries all recent attackers")
GMF.UnitEvents.onUnitHealth("player", false, T + 40) -- revive resets the guard

-- periodic damage with no sender arg: the attacker is parsed from the text
for _, fr in ipairs(WOW.frames) do
  fr:Fire("CHAT_MSG_SPELL_PERIODIC_HOSTILEPLAYER_DAMAGE", "You suffer 12 Shadow damage from Periodiconly's Corruption.", nil)
  fr:Fire("CHAT_MSG_COMBAT_HOSTILEPLAYER_HIT", "Meleeman hits you for 5.", "Meleeman")
end
ok(GMF.ChatCombat.attackers["Periodiconly"] ~= nil, "attacker parsed from a periodic-damage message")
ok(GMF.ChatCombat.attackers["Meleeman"] ~= nil, "attacker still tracked from a spell-less message")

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
eq(ac, 4, "secret attacker names are dropped (Tror Racha, Kulte Reka, Periodiconly, Meleeman remain)")

-- Forever combat-log message formats with a Secret sender arg (from the
-- in-game screenshot): "Quatre Fromag Sinister Strike hit You 161 Physical.
-- (Critical)" / "Quatre Fromag Melee hit You 55 Physical." / "Miss Tanza Rake
-- damaged You 35 Physical." -- the pseudo must be parsed without the spell word
GMF.ChatCombat.attackers = {}
GMF.EnemyCache.entries["Quatre Fromag"] = { class = "Rogue", t = GMF.now() }
GMF.EnemyCache.entries["Miss Tanza"] = { class = "Druid", t = GMF.now() }
for _, fr in ipairs(WOW.frames) do
  fr:Fire("CHAT_MSG_SPELL_HOSTILEPLAYER_DAMAGE", "Miss Tanza Rake damaged You 35 Physical.", { __secret = true })
  fr:Fire("CHAT_MSG_SPELL_HOSTILEPLAYER_DAMAGE", "Quatre Fromag Sinister Strike hit You 161 Physical. (Critical)", { __secret = true })
  fr:Fire("CHAT_MSG_COMBAT_HOSTILEPLAYER_HIT", "Quatre Fromag Melee hit You 55 Physical.", { __secret = true })
end
ok(GMF.ChatCombat.attackers["Miss Tanza"] ~= nil, "attacker parsed from '<Name> <Spell> damaged You' with no spell word")
ok(GMF.ChatCombat.attackers["Quatre Fromag"] ~= nil, "attacker parsed from '<Name> <Spell> hit You ... (Critical)' via known-name match")
local ac2 = 0
for _ in pairs(GMF.ChatCombat.attackers) do ac2 = ac2 + 1 end
eq(ac2, 2, "only the 2 real pseudos stored, no 'Sinister Strike'/'Melee' garbage")

-- unknown attacker (never seen on a unit token): first-two-words fallback
for _, fr in ipairs(WOW.frames) do
  fr:Fire("CHAT_MSG_COMBAT_HOSTILEPLAYER_HIT", "New Ganker Backstab hit You 90 Physical.", { __secret = true })
end
ok(GMF.ChatCombat.attackers["New Ganker"] ~= nil, "unknown attacker parsed as the first two words")

-- the gank is now attributed: the death carries the parsed killers
unitHealth("player", false, T + 60) -- reset the death transition guard
unitHealth("player", true, T + 60.5)
local d4 = GMF.Store.events()[#GMF.Store.events()]
eq(d4.type, "death", "death recorded after the parsed gank")
ok(d4.name == "New Ganker" or d4.name == "Quatre Fromag" or d4.name == "Miss Tanza", "death name is one of the parsed gankers (got " .. tostring(d4.name) .. ")")
ok(#d4.hitters >= 3, "death carries all parsed attackers as hitters")
unitHealth("player", false, T + 61) -- revive resets the death transition guard
GMF.ChatCombat.attackers = {}
GMF.EnemyCache.entries["Quatre Fromag"] = nil
GMF.EnemyCache.entries["Miss Tanza"] = nil

-- regression: on the Forever client every CHAT_MSG_* event is "unknown event"
-- (RegisterEvent refuses it -- /gmf status shows it FAILED), so combat chat is
-- observed through the chat-frame AddMessage hook instead; the screenshot
-- formats must attribute the gankers through that path too
eq(GMF.Events.registration["hook ChatFrame2:AddMessage"], true, "combat-log chat frame AddMessage hooked")
GMF.ChatCombat.attackers = {}
GMF.ChatCombat.damaged = {}
ChatFrame2:AddMessage("Miss Tanza Rake damaged You 35 Physical.", 1, 0.82, 0)
ChatFrame2:AddMessage("Quatre Fromag Sinister Strike hit You 161 Physical. (Critical)", 1, 0.82, 0)
ChatFrame2:AddMessage("Quatre Fromag Melee hit You 55 Physical.", 1, 0.82, 0)
ChatFrame2:AddMessage("Your Fireball hits Zugzug for 115.", 1, 0.82, 0)
ok(GMF.ChatCombat.attackers["Miss Tanza"] ~= nil, "hooked '<Name> <Spell> damaged You' tracked")
ok(GMF.ChatCombat.attackers["Quatre Fromag"] ~= nil, "hooked '<Name> <Spell> hit You ... (Critical)' tracked without the spell word")
eq(GMF.ChatCombat.lastDamaged(10), "Zugzug", "hooked outgoing damage parses the victim")
-- an honor award through the hook is the kill fallback
GankMemoryCharDB.events = {}
ChatFrame2:AddMessage("You have been awarded 25 honor points.", 1, 0.82, 0)
local hk = GMF.Store.events()[#GMF.Store.events()]
eq(hk.type, "kill", "hooked honor award records the kill fallback")
eq(hk.name, "Zugzug", "hooked honor-gain kill attributed to the last damaged enemy")
GMF.ChatCombat.attackers = {}
GMF.ChatCombat.damaged = {}

-- regression: combat-log lines carry formatting codes -- color (|cffff2020..|r)
-- and a hyperlink around the player name (|Hplayer:..|hCarol Jr|h) -- the
-- anchored parsers must still extract the pseudo (reported: death by
-- "Carol Jr" in Stranglethorn Vale was not logged)
GMF.EnemyCache.entries["Carol Jr"] = { class = "Rogue", t = GMF.now() }
ChatFrame2:AddMessage("|cffff2020|Hplayer:Carol Jr|hCarol Jr|h Sinister Strike hit You|r 136 Physical.", 1, 0.2, 0.2)
ChatFrame2:AddMessage("|cffff2020Carol Jr Melee hit You 98 Physical.|r", 1, 0.2, 0.2)
ok(GMF.ChatCombat.attackers["Carol Jr"] ~= nil, "attacker parsed from a link+color coded combat-log line")
local ac3 = 0
for _ in pairs(GMF.ChatCombat.attackers) do ac3 = ac3 + 1 end
eq(ac3, 1, "no link/color garbage stored as a pseudo")

-- "[You died.]" seen through the hook is death detection too (PLAYER_DEAD may
-- be refused on some clients); the death is attributed to the parsed attacker
GankMemoryCharDB.events = {}
unitHealth("player", false, T + 70) -- reset the death transition guard
ChatFrame2:AddMessage("[You died.]", 1, 0.2, 0.2)
local dy = GMF.Store.events()[#GMF.Store.events()]
eq(dy.type, "death", "'[You died.]' via the chat hook records the death")
eq(dy.name, "Carol Jr", "hooked death attributed to the parsed attacker")
eq(dy.class, "Rogue", "hooked death class from the enemy cache")
unitHealth("player", false, T + 71) -- revive resets the guard
GMF.ChatCombat.attackers = {}
GMF.EnemyCache.entries["Carol Jr"] = nil

-- regression: Secret UnitTarget on the attacker's token -- the targeting scan
-- falls back to UnitCanAttack(unit, "player") as aggression evidence
GankMemoryCharDB.events = {}
GMF.ChatCombat.attackers = {}
WOW.units = {}
WOW.playerDead = false
unitHealth("player", false, T + 72)
WOW.units["nameplate12"] = { name = "SecretTargeter", class = "Warlock", faction = "Horde", isPlayer = true, dead = false, target = { __secret = true }, attackPlayer = true }
for _, fr in ipairs(WOW.frames) do fr:Fire("UNIT_TARGET", "nameplate12") end
ok(GMF.ChatCombat.attackers["SecretTargeter"] ~= nil, "attacker tracked despite Secret UnitTarget (can-attack fallback)")
unitHealth("player", true, T + 73)
local ds = GMF.Store.events()[#GMF.Store.events()]
eq(ds.type, "death", "death recorded via can-attack evidence")
eq(ds.name, "SecretTargeter", "death name from the targeting scan fallback")
eq(ds.class, "Warlock", "death class from the refreshed snapshot")
unitHealth("player", false, T + 74)

-- regression: Secret UnitIsPlayer on a nameplate -- players have a race, NPCs
-- do not, so the race is the fallback player test and the kill is still logged
GankMemoryCharDB.events = {}
WOW.units = {}
WOW.units["nameplate13"] = { name = "SecretPlayer", race = "Orc", faction = "Horde", isPlayer = { __secret = true }, dead = false }
for _, fr in ipairs(WOW.frames) do fr:Fire("NAME_PLATE_UNIT_ADDED", "nameplate13") end
unitHealth("nameplate13", true, T + 75)
local sk = GMF.Store.events()[#GMF.Store.events()]
eq(sk.type, "kill", "kill recorded despite Secret UnitIsPlayer (race fallback)")
eq(sk.name, "SecretPlayer", "kill name kept via the race-fallback path")
eq(sk.race, "Orc", "kill race from the token identity")



-- a missing Recorder module degrades to a logged error, not a crash
-- (root cause of the reported "UnitEvents.lua:58: attempt to index a nil value"
-- on PLAYER_DEAD: GMF.Recorder was nil at runtime)
local realRecorder = GMF.Recorder
GMF.Recorder = nil
local n0 = #GMF.Store.events()
local okRec = pcall(GMF.recordEvent, { type = "kill", name = "NoPipe", t = T + 50 })
eq(okRec, true, "recordEvent with missing Recorder does not throw")
eq(#GMF.Store.events(), n0, "event is dropped when Recorder is missing")
local sawMissing = false
for _, l in ipairs(GMF.errors) do
  if tostring(l):find("GMF.Recorder missing", 1, true) then sawMissing = true end
end
ok(sawMissing, "missing Recorder is logged for /gmf errors")
GMF.Recorder = realRecorder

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

-- on the Forever client every CHAT_MSG_* event is "unknown event": the refusal
-- is expected, so it must show in /gmf status (regErrors) but NOT flood the
-- /gmf errors ring buffer (that one is for real runtime errors)
local realCF2 = CreateFrame
CreateFrame = function(kind, ...)
  local f = realCF2(kind, ...)
  local realReg = f.RegisterEvent
  f.RegisterEvent = function(self, e, ...)
    if type(e) == "string" and e:match("^CHAT_MSG_") then
      error('Frame:RegisterEvent(): Attempt to register unknown event "' .. e .. '"')
    end
    return realReg(self, e, ...)
  end
  return f
end
local errBefore = #GMF.errors
GMF.Events.init()
CreateFrame = realCF2
local sawChatRegErr, chatInErrors = false, false
for _, l in ipairs(GMF.Events.regErrors) do
  if tostring(l):find("CHAT_MSG_", 1, true) then sawChatRegErr = true end
end
for i = errBefore + 1, #GMF.errors do
  if tostring(GMF.errors[i]):find("CHAT_MSG_", 1, true) then chatInErrors = true end
end
ok(sawChatRegErr, "refused CHAT_MSG_* registration recorded for /gmf status (regErrors)")
ok(not chatInErrors, "refused CHAT_MSG_* registration does not enter /gmf errors")
local sawUnitErr = false
for i = errBefore + 1, #GMF.errors do
  if tostring(GMF.errors[i]):find("register UNIT_HEALTH", 1, true) then sawUnitErr = true end
end
eq(GMF.Events.frame.events["UNIT_HEALTH"], true, "UNIT_HEALTH still registered after re-init")
ok(not sawUnitErr, "successful re-registration writes no error")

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
GMF.Recorder.record({ type = "kill", name = "NoSnap", class = "Warrior", t = T + 110 })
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
GMF.Recorder.record({ type = "kill", name = "InstanceKill", t = T + 120 })
GMF.Recorder.record({ type = "death", name = "InstanceDeath", killer = "InstanceDeath", t = T + 121 })
WOW.inInstance, WOW.instanceType = false, nil
eq(#GMF.Store.events(), 1, "PvE instance events are ignored (PvP only)")
GMF.Recorder.record({ type = "death", t = T + 122 })
eq(#GMF.Store.events(), 1, "world death without a player attacker is ignored (PvE)")
GMF.Recorder.record({ type = "death", killer = "Ganker", t = T + 123 })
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
GMF.Recorder.record({ type = "kill", name = "WhoTarget", t = T + 300 })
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
GMF.Recorder.record({ type = "kill", name = "NoSnap", t = T + 310 })
eq(WOW.whoQuery, nil, "no /who query for an already cached enemy")

-- a name learned via /who gets its class on later events from the cache
GMF.Recorder.record({ type = "kill", name = "WhoTarget2", t = T + 320 })
WOW.whoResults = { { "WhoTarget2", "", 30, "Human", "Mage", "STV" } }
for _, fr in ipairs(WOW.frames) do fr:Fire("WHO_LIST_UPDATE") end
GMF.Recorder.record({ type = "kill", name = "WhoTarget2", t = T + 400 })
local we2
for _, e in ipairs(GMF.Store.events()) do
  if e.name == "WhoTarget2" and e.t == T + 400 then we2 = e end
end
eq(we2.class, "Mage", "later events for the same name get the /who class from the cache")

-- proactive /who at first sighting: a name learned from combat chat (the
-- AddMessage hook path on Forever) triggers /who immediately in the world, so
-- the NEXT kill/death event for that player already carries class/race/level
WOW.whoQuery = nil
GMF.ChatCombat.attackers = {}
GMF.ChatCombat.damaged = {}
for _, fr in ipairs(WOW.frames) do
  fr:Fire("CHAT_MSG_COMBAT_SELF_HIT", "You hit ChatOnly for 42.", nil)
end
eq(WOW.whoQuery, "ChatOnly", "/who queried at the first chat sighting of a name (world)")
WOW.whoQuery = nil
GMF.Recorder.record({ type = "kill", name = "WhoTarget", t = T + 410 }) -- cached WITH class above
eq(WOW.whoQuery, nil, "no /who re-query for a name already identified (class cached)")

-- death-time identity refresh: a class Secret at sighting time but readable at
-- the death moment is picked up by the targeting scan and lands on the death
GankMemoryCharDB.events = {}
GMF.ChatCombat.attackers = {}
WOW.units = {}
WOW.playerDead = false
GMF.UnitEvents.onUnitHealth("player", false, T + 420) -- reset the death transition guard
WOW.units["nameplate11"] = { name = "LateClass", faction = "Horde", isPlayer = true, dead = false, target = "player", class = { __secret = true } }
for _, fr in ipairs(WOW.frames) do fr:Fire("UNIT_TARGET", "nameplate11") end
ok(GMF.ChatCombat.attackers["LateClass"] ~= nil, "attacker tracked at sighting time")
eq(GMF.EnemyCache.lookup("LateClass").class, nil, "class unknown at sighting (Secret value)")
WOW.units["nameplate11"].class = "Priest" -- readable by the death moment
WOW.units["nameplate11"].level = 33
WOW.playerDead = true
for _, fr in ipairs(WOW.frames) do fr:Fire("PLAYER_DEAD") end
local dd = GMF.Store.events()[#GMF.Store.events()]
eq(dd.type, "death", "death recorded")
eq(dd.name, "LateClass", "death name from the targeting scan")
eq(dd.class, "Priest", "death class refreshed at the death moment from the unit token")
eq(dd.level, 33, "death level refreshed at the death moment from the unit token")
WOW.playerDead = false
GMF.UnitEvents.onUnitHealth("player", false, T + 421) -- revive resets the guard

-- regression: a world death to players whose damage never reached the combat
-- chat (pet damage, refused chat events, a gap in the window) is still
-- accounted when they target us -- the reported Hillsbrad gank by 2 players
GankMemoryCharDB.events = {}
GMF.ChatCombat.attackers = {}
GMF.ChatCombat.damaged = {}
WOW.units = {}
WOW.zone, WOW.subzone = "Hillsbrad Foothills", "The Uplands"
WOW.playerDead = false
GMF.UnitEvents.onUnitHealth("player", false, T + 500) -- reset transition guard
WOW.units["nameplate3"] = { name = "Norman Yatoro", class = "Hunter", race = "Human", faction = "Horde", level = 38, isPlayer = true, dead = false, target = "player" }
WOW.units["nameplate4"] = { name = "Melichorak Fury", class = "Warlock", race = "Orc", faction = "Horde", level = 40, isPlayer = true, dead = false, target = "player" }
WOW.units["nameplate5"] = { name = "Bystander", faction = "Horde", isPlayer = true, dead = false, target = "nameplate3" }

-- UNIT_TARGET tracks the attackers (and ignores units not targeting us)
for _, fr in ipairs(WOW.frames) do
  fr:Fire("UNIT_TARGET", "nameplate3")
  fr:Fire("UNIT_TARGET", "nameplate4")
  fr:Fire("UNIT_TARGET", "nameplate5")
  fr:Fire("UNIT_TARGET", "player")
end
ok(GMF.ChatCombat.attackers["Norman Yatoro"] ~= nil, "UNIT_TARGET tracks attacker 1")
ok(GMF.ChatCombat.attackers["Melichorak Fury"] ~= nil, "UNIT_TARGET tracks attacker 2")
ok(GMF.ChatCombat.attackers["Bystander"] == nil, "enemy not targeting the player is not an attacker")
eq(GMF.EnemyCache.lookup("Norman Yatoro").class, "Hunter", "UNIT_TARGET snapshots the enemy cache")

-- the chat attackers are gone (window expired): the death-time targeting scan
-- is what saves the death
GMF.ChatCombat.attackers = {}
WOW.playerDead = true
for _, fr in ipairs(WOW.frames) do fr:Fire("PLAYER_DEAD") end
local hd = GMF.Store.events()[1]
eq(hd.type, "death", "Hillsbrad gank death recorded without combat-chat attackers")
eq(hd.zone, "Hillsbrad Foothills", "death zone is Hillsbrad Foothills")
eq(#hd.hitters, 2, "both gankers are on the death (hitters)")
eq(hd.hitters[1], "Norman Yatoro", "hitters[1] is Norman Yatoro")
eq(hd.hitters[2], "Melichorak Fury", "hitters[2] is Melichorak Fury")
eq(hd.killer, "Melichorak Fury", "killer is the last targeting enemy")
eq(hd.name, hd.killer, "death name is the killer pseudo")
eq(hd.class, "Warlock", "killer class enriched from the enemy cache")
ok(GMF.ChatCombat.attackers["Norman Yatoro"] ~= nil and GMF.ChatCombat.attackers["Melichorak Fury"] ~= nil, "targeting attackers re-enter the attacker map")
WOW.playerDead = false
GMF.UnitEvents.onUnitHealth("player", false, T + 501)

-- regression: a world death with no attacker and nobody targeting us is still
-- dropped (mob/environment death)
GankMemoryCharDB.events = {}
GMF.ChatCombat.attackers = {}
GMF.UnitEvents.hostileSightings = {}
WOW.units = {}
WOW.playerDead = true
for _, fr in ipairs(WOW.frames) do fr:Fire("PLAYER_DEAD") end
eq(#GMF.Store.events(), 0, "world death with no attacker and no targeting enemy still ignored")
WOW.playerDead = false
GMF.UnitEvents.onUnitHealth("player", false, T + 502)

-- UNIT_TARGET via the frame wiring on the plain "target" unit
WOW.units.target = { name = "Targeted Ganker", faction = "Horde", isPlayer = true, dead = false, target = "player" }
for _, fr in ipairs(WOW.frames) do fr:Fire("UNIT_TARGET", "target") end
ok(GMF.ChatCombat.attackers["Targeted Ganker"] ~= nil, "UNIT_TARGET on the target unit tracks the attacker")
WOW.units.target = nil

-- regression: when UnitCanAttack does not answer for players (Forever-client
-- quirk: it works for mobs but returns false/nil/secret for players), hostile
-- PLAYER detection must fall back to the faction check -- kills of PvP players
-- are still recorded and a PvP death still gets its targeting evidence, while
-- mobs stay excluded through UnitIsPlayer
WOW.unitCanAttackPlayers = false
GankMemoryCharDB.events = {}
GMF.ChatCombat.attackers = {}
GMF.ChatCombat.damaged = {}
WOW.units = {}
WOW.playerDead = false
GMF.UnitEvents.onUnitHealth("player", false, T + 600) -- reset the transition guard

-- kill: an enemy player nameplate dies (direct handler call: the circuit-
-- breaker test above unregistered the frame's UNIT_HEALTH handler)
WOW.units["nameplate7"] = { name = "FactionKill", class = "Hunter", race = "Orc", faction = "Horde", level = 40, isPlayer = true, dead = false }
for _, fr in ipairs(WOW.frames) do fr:Fire("NAME_PLATE_UNIT_ADDED", "nameplate7") end
unitHealth("nameplate7", true, T + 601)
eq(#GMF.Store.events(), 1, "kill of a PvP player recorded even when UnitCanAttack ignores players")
eq(GMF.Store.events()[1].type, "kill", "faction-fallback event is a kill")
eq(GMF.Store.events()[1].name, "FactionKill", "faction-fallback kill keeps the victim name")
eq(GMF.Store.events()[1].class, "Hunter", "faction-fallback kill keeps the kill-time class")

-- mob death still ignored (UnitIsPlayer excludes NPCs)
WOW.units["nameplate8"] = { name = "YoungStranglethorn", faction = "Horde", isPlayer = false, dead = false }
unitHealth("nameplate8", true, T + 602)
eq(#GMF.Store.events(), 1, "mob death still ignored when UnitCanAttack ignores players")

-- friendly player death still ignored
WOW.units["nameplate9"] = { name = "Buddy", faction = "Alliance", isPlayer = true, dead = false }
unitHealth("nameplate9", true, T + 603)
eq(#GMF.Store.events(), 1, "friendly player death still ignored when UnitCanAttack ignores players")

-- PvP death with only targeting evidence (combat chat refused) still recorded
WOW.units["nameplate10"] = { name = "FactionGanker", class = "Mage", race = "Human", faction = "Horde", level = 41, isPlayer = true, dead = false, target = "player" }
for _, fr in ipairs(WOW.frames) do fr:Fire("UNIT_TARGET", "nameplate10") end
ok(GMF.ChatCombat.attackers["FactionGanker"] ~= nil, "UNIT_TARGET tracks the attacker even when UnitCanAttack ignores players")
WOW.playerDead = true
for _, fr in ipairs(WOW.frames) do fr:Fire("PLAYER_DEAD") end
eq(#GMF.Store.events(), 2, "PvP death recorded via targeting evidence even when UnitCanAttack ignores players")
local fd = GMF.Store.events()[2]
eq(fd.type, "death", "faction-fallback death type")
eq(fd.name, "FactionGanker", "faction-fallback death carries the killer pseudo")
eq(fd.class, "Mage", "faction-fallback death enriched from the enemy cache")
WOW.playerDead = false
GMF.UnitEvents.onUnitHealth("player", false, T + 603)
WOW.unitCanAttackPlayers = true

-- regression: the victim was seen readable on ANOTHER token (target) with a
-- GUID, and its nameplate name is Secret at the death moment -- the kill must
-- still get name+class+level via the GUID-keyed identity memory
GankMemoryCharDB.events = {}
WOW.units = {}
setTarget({ guid = "Enemy-0014", name = "GuidKill", class = "Mage", race = "Troll", faction = "Horde", level = 44, isPlayer = true, dead = false })
eq(GMF.EnemyCache.identityByGuid("Enemy-0014").name, "GuidKill", "identity remembered by GUID at sighting")
WOW.units.target = nil
WOW.units["nameplate14"] = { guid = "Enemy-0014", name = { __secret = true }, faction = "Horde", isPlayer = true, dead = false }
unitHealth("nameplate14", true, T + 80)
local gk = GMF.Store.events()[#GMF.Store.events()]
eq(gk.type, "kill", "guid-fallback kill recorded")
eq(gk.name, "GuidKill", "kill name recovered via UnitGUID -> remembered identity")
eq(gk.class, "Mage", "kill class recovered via GUID")
eq(gk.level, 44, "kill level recovered via GUID")

-- regression: victim name unreadable everywhere; the kill falls back to the
-- last damaged enemy from combat chat (10 s window, same as honor fallback)
GankMemoryCharDB.events = {}
GMF.ChatCombat.damaged = {}
WOW.units = {}
WOW.units["nameplate15"] = { name = { __secret = true }, faction = "Horde", isPlayer = true, dead = false }
GMF.ChatCombat.damaged["ChatVictim"] = GMF.now() - 8 -- damaged 8 s ago
unitHealth("nameplate15", true, T + 81)
local ck = GMF.Store.events()[#GMF.Store.events()]
eq(ck.type, "kill", "chat-fallback kill recorded")
eq(ck.name, "ChatVictim", "kill name falls back to the last damaged enemy (10 s window)")
GMF.ChatCombat.damaged = {}

-- regression: hooksecurefunc blocked on the client -> direct-assignment
-- fallback still observes the chat frame (reported: kill of Kazaka Kazaka
-- logged with no name/class/level)
ChatFrame3 = CreateFrame("ChatFrame", "ChatFrame3", UIParent)
function ChatFrame3:AddMessage(msg) table.insert(WOW.chat, tostring(msg)) end
WOW.failHooksecurefunc = true
GMF.Events.init()
WOW.failHooksecurefunc = false
eq(GMF.Events.registration["hook ChatFrame3:AddMessage"], true, "hook fell back to direct assignment when hooksecurefunc is blocked")
GMF.ChatCombat.attackers = {}
ChatFrame3:AddMessage("Kazaka Kazaka Fireball hit You 120 Fire.", 1, 0.8, 0)
ok(GMF.ChatCombat.attackers["Kazaka Kazaka"] ~= nil, "chat observed via the direct-assignment hook fallback")
GMF.ChatCombat.attackers = {}
ChatFrame3 = nil

-- deadGuard edge semantics (the per-unit transition machine behind
-- onUnitHealth/onPlayerDead/clearUnit)
local g = GMF.UnitEvents.deadGuard
g:forget("nameplate9")
eq(g:observe("nameplate9", false), "repeat", "first alive reading is a repeat")
eq(g:observe("nameplate9", true), "dead-edge", "alive->dead is the recording edge")
eq(g:observe("nameplate9", true), "repeat", "still dead is a repeat (no double count)")
eq(g:observe("nameplate9", false), "alive-edge", "dead->alive resets the guard")
eq(g:observe("nameplate9", true), "dead-edge", "a new death records again after revive")
g:forget("nameplate9")
eq(g:observe("nameplate9", true), "dead-edge", "forgotten token (nameplate removed) records on dead")
eq(g:observe("player", true), "dead-edge", "player death edge")
eq(g:observe("player", true), "repeat", "PLAYER_DEAD + UNIT_HEALTH player cannot double-record")

-- tokenMemory invariants: token reuse resets the token memory, the GUID-keyed
-- memory survives token removal (death-moment recovery by GUID)
local tm = GMF.EnemyCache.tokenMemory
WOW.units.nameplate7 = { name = "First Guy", isPlayer = true, faction = "Horde", guid = "Player-7001", class = "Mage", race = "Gnome", level = 30 }
tm.refreshToken("nameplate7")
eq(GMF.EnemyCache.unitNames["nameplate7"], "First Guy", "token name remembered")
eq(GMF.EnemyCache.guidInfo["Player-7001"].class, "Mage", "GUID memory stores the class")
WOW.units.nameplate7 = { name = "Second Guy", isPlayer = true, faction = "Horde", guid = "Player-7002" }
tm.refreshToken("nameplate7")
eq(GMF.EnemyCache.unitNames["nameplate7"], "Second Guy", "token reuse (name mismatch) resets the token memory")
tm.forgetToken("nameplate7")
eq(GMF.EnemyCache.unitNames["nameplate7"], nil, "forgetToken clears the token name")
ok(GMF.EnemyCache.guidInfo["Player-7001"] ~= nil, "GUID memory survives token removal")
ok(GMF.EnemyCache.identityByGuid("Player-7001").class == "Mage", "identity recovered by GUID after the token is gone")
WOW.units.nameplate7 = nil
