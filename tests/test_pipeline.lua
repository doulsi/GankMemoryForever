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

-- death: player dies (killer cannot be attributed without the combat log)
unitHealth("player", true, T + 2)
eq(#GMF.Store.events(), 3, "death recorded")
eq(GMF.Store.events()[3].type, "death", "death type")
eq(GMF.Store.events()[3].name, "", "killer unknown without combat log")
unitHealth("player", true, T + 2.5)
eq(#GMF.Store.events(), 3, "repeated UNIT_HEALTH while player stays dead ignored")
unitHealth("player", false, T + 3)

-- NPC target death ignored (PvP only)
setTarget({ name = "Raptor", faction = "Horde", isPlayer = false, dead = true })
unitHealth("target", true, T + 4)
eq(#GMF.Store.events(), 3, "NPC death ignored (PvP only)")

-- friendly player death ignored
setTarget({ name = "Buddy", faction = "Alliance", isPlayer = true, dead = true })
unitHealth("target", false, T + 5)
unitHealth("target", true, T + 6)
eq(#GMF.Store.events(), 3, "friendly player death ignored")

-- battleground context
WOW.inInstance, WOW.instanceType = true, "pvp"
setTarget({ name = "Badguy", class = "Mage", race = "Human", faction = "Horde", level = 60, isPlayer = true, dead = true })
unitHealth("target", false, T + 7)
unitHealth("target", true, T + 8)
eq(GMF.Store.events()[4].context, "bg", "battleground context")

-- arena context
WOW.inInstance, WOW.instanceType = true, "arena"
unitHealth("player", true, T + 9)
eq(GMF.Store.events()[5].type, "death", "arena death recorded")
eq(GMF.Store.events()[5].context, "arena", "arena context")
unitHealth("player", false, T + 10)
WOW.inInstance, WOW.instanceType = false, nil

-- enemy with a secret name: kill still counted, secret never stored
setTarget({ name = { __secret = true }, faction = "Horde", isPlayer = true, dead = true })
unitHealth("target", false, T + 11)
unitHealth("target", true, T + 12)
local e = GMF.Store.events()[6]
eq(e.type, "kill", "secret-named enemy kill still recorded")
eq(e.name, "", "secret name is not stored")

-- uncached enemy: recorded, class unknown
setTarget({ name = "Stranger", faction = "Horde", isPlayer = true, dead = true })
unitHealth("target", false, T + 13)
unitHealth("target", true, T + 14)
e = GMF.Store.events()[7]
eq(e.name, "Stranger", "uncached enemy still recorded")
eq(e.class, nil, "class stays unknown when enemy was never targeted")

-- store-level dedupe: same type+name within the window is dropped
GMF.Pipeline.record({ type = "kill", name = "Stranger", t = T + 14.5 })
eq(#GMF.Store.events(), 7, "duplicate within dedupe window ignored")
