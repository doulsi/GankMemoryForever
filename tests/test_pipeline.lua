dofile("tests/wow_stub.lua")
WOW.reset()
WOW.loadAddon()

local TP, HOST, MINE, OUT, CTRL = 0x400, 0x40, 0x1, 0x8, 0x100
local meFlags = MINE + TP + CTRL
local enemyFlags = OUT + HOST + TP + CTRL

local function fire(...)
  for _, fr in ipairs(WOW.frames) do fr:Fire("COMBAT_LOG_EVENT_UNFILTERED", ...) end
end

local function fireTarget()
  for _, fr in ipairs(WOW.frames) do fr:Fire("PLAYER_TARGET_CHANGED") end
end

WOW.units.target = { name = "Badguy", class = "Mage", race = "Human", faction = "Horde", level = 60, isPlayer = true }
fireTarget()

fire(1000.0, "UNIT_DIED", false, "g1", "Testplayer", meFlags, 0, "g2", "Badguy", enemyFlags, 0)
local evs = GMF.Store.events()
eq(#evs, 1, "kill recorded")
eq(evs[1].type, "kill", "kill type")
eq(evs[1].name, "Badguy", "victim name")
eq(evs[1].class, "Mage", "class enriched from enemy cache")
eq(evs[1].faction, "Horde", "faction from cache")
eq(evs[1].level, 60, "level from cache")
eq(evs[1].zone, "Stranglethorn Vale", "zone recorded")
eq(evs[1].subzone, "Booty Bay", "subzone recorded")
eq(evs[1].x, 0.35, "x coordinate")
eq(evs[1].context, "world", "world context")

fire(1000.5, "UNIT_DIED", false, "g1", "Testplayer", meFlags, 0, "g2", "Badguy", enemyFlags, 0)
eq(#GMF.Store.events(), 1, "duplicate UNIT_DIED within window ignored")

fire(1001.0, "UNIT_DIED", false, "g2", "Badguy", enemyFlags, 0, "g1", "Testplayer", meFlags, 0)
eq(#GMF.Store.events(), 2, "death recorded")
eq(GMF.Store.events()[2].type, "death", "death type")
eq(GMF.Store.events()[2].name, "Badguy", "killer recorded as name")

fire(1002.0, "UNIT_DIED", false, "g1", "Testplayer", meFlags, 0, "g3", "Raptor", HOST + 0x800, 0)
eq(#GMF.Store.events(), 2, "NPC death ignored (PvP only)")

fire(1003.0, "UNIT_DIED", false, "g1", "Testplayer", meFlags, 0, "g4", "Buddy", meFlags, 0)
eq(#GMF.Store.events(), 2, "friendly player death ignored")

WOW.inInstance, WOW.instanceType = true, "pvp"
fire(1004.0, "UNIT_DIED", false, "g1", "Testplayer", meFlags, 0, "g2", "Badguy", enemyFlags, 0)
eq(GMF.Store.events()[3].context, "bg", "battleground context")

WOW.inInstance, WOW.instanceType = true, "arena"
fire(1005.0, "UNIT_DIED", false, "g2", "Badguy", enemyFlags, 0, "g1", "Testplayer", meFlags, 0)
eq(GMF.Store.events()[4].type, "death", "arena death recorded")
eq(GMF.Store.events()[4].context, "arena", "arena context")

WOW.inInstance, WOW.instanceType = false, nil
fire(1010.0, "SPELL_DAMAGE", false, "g2", "Badguy", enemyFlags, 0, "g1", "Testplayer", meFlags, 0, 1234, 0, 0, 0, false, 0, 0, false, false)
fire(1010.5, "UNIT_DIED", false, "g2", "Badguy", enemyFlags, 0, "g1", "Testplayer", meFlags, 0)
local last = GMF.Store.events()[5]
eq(last.type, "death", "recap death recorded")
ok(last.hitters and #last.hitters == 1 and last.hitters[1].name == "Badguy" and last.hitters[1].amount == 1234, "last damager captured with amount")

fire(1011.0, "UNIT_DIED", false, "g1", "Testplayer", meFlags, 0, "g9", "Stranger", enemyFlags, 0)
local e = GMF.Store.events()[6]
eq(e.name, "Stranger", "uncached enemy still recorded")
eq(e.class, nil, "class stays unknown when enemy was never targeted")
