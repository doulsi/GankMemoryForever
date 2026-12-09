-- scratchpad repro 7: when does a rescued/recap-filled death lose its NAME?
dofile("tests/wow_stub.lua")

local function reset()
  WOW.reset()
  WOW.loadAddon()
  GankMemoryCharDB.events = {}
  GMF.ChatCombat.attackers = {}
  GMF.ChatCombat.damaged = {}
  WOW.units = {}
  WOW.zone, WOW.subzone = "Tanaris", "Gadgetzan"
  WOW.inInstance, WOW.instanceType = false, nil
end

local function worldDeathDroppedThenRecap()
  WOW.playerDead = true
  GMF.Events.frame:Fire("UNIT_HEALTH", "player")
  GMF.Events.frame:Fire("PLAYER_DEAD")
  GMF.UnitEvents.clearUnit("player")
  WOW.playerDead = false
  GMF.Events.frame:Fire("UNIT_HEALTH", "player")
  WOW.runTimers()
  WOW.runTimers()
  local ev = GMF.Store.events()[#GMF.Store.events()]
  return ev
end

local function report(tag)
  local ev = worldDeathDroppedThenRecap()
  if not ev then print(tag .. ": NO EVENT (dropped)")
  else print(string.format("%s: type=%s name=%q killer=%s class=%s race=%s faction=%s level=%s",
    tag, tostring(ev.type), tostring(ev.name), tostring(ev.killer), tostring(ev.class),
    tostring(ev.race), tostring(ev.faction), tostring(ev.level))) end
end

-- 1: normal recap (guidInfo full) - baseline
reset()
WOW.recapEvents = { { sourceGUID = "Player-1", sourceName = "Silas Hollowfaith" } }
WOW.guidInfo["Player-1"] = { name = "Silas Hollowfaith", class = "Priest", classFile = "PRIEST", race = "Human" }
report("1 guidInfo full")

-- 2: GetPlayerInfoByGUID missing entirely, sourceName readable
reset()
local savedGPIBG = GetPlayerInfoByGUID
GetPlayerInfoByGUID = nil
WOW.recapEvents = { { sourceGUID = "Player-2", sourceName = "Noapi Guy" } }
report("2 no GetPlayerInfoByGUID, sourceName ok")
GetPlayerInfoByGUID = savedGPIBG

-- 3: GetPlayerInfoByGUID returns a SECRET name, sourceName readable
reset()
GetPlayerInfoByGUID = function(g) return { __secret = true }, "Priest" end
WOW.recapEvents = { { sourceGUID = "Player-3", sourceName = "Secretname Guy" } }
report("3 secret name from guidInfo, sourceName ok")
GetPlayerInfoByGUID = savedGPIBG

-- 4: guidInfo name secret AND sourceName secret
reset()
GetPlayerInfoByGUID = function(g) return { __secret = true }, nil end
WOW.recapEvents = { { sourceGUID = "Player-4", sourceName = { __secret = true } } }
report("4 both names secret")
GetPlayerInfoByGUID = savedGPIBG

-- 5: guidInfo missing for the guid (returns nil), sourceName readable
reset()
WOW.recapEvents = { { sourceGUID = "Player-5", sourceName = "Fallbackonly" } }
report("5 no guidInfo, sourceName ok")

-- 6: recap event carries NO sourceName at all but guidInfo has the name
reset()
WOW.recapEvents = { { sourceGUID = "Player-6" } }
WOW.guidInfo["Player-6"] = { name = "Guidonly", class = "Rogue", classFile = "ROGUE", race = "Undead" }
report("6 no sourceName, guidInfo ok")

-- 7: BG death, recap names unreadable -> row kept but nameless?
reset()
WOW.inInstance, WOW.instanceType = true, "pvp"
GetPlayerInfoByGUID = function(g) return { __secret = true }, nil end
WOW.recapEvents = { { sourceGUID = "Player-7", sourceName = { __secret = true } } }
WOW.playerDead = true
GMF.Events.frame:Fire("UNIT_HEALTH", "player")
GMF.Events.frame:Fire("PLAYER_DEAD")
GMF.UnitEvents.clearUnit("player")
WOW.playerDead = false
WOW.runTimers(); WOW.runTimers()
local ev = GMF.Store.events()[#GMF.Store.events()]
if not ev then print("7 BG unreadable recap: NO EVENT")
else print(string.format("7 BG unreadable recap: name=%q killer=%s", tostring(ev.name), tostring(ev.killer))) end
GetPlayerInfoByGUID = savedGPIBG
