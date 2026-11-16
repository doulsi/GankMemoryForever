-- test_slash.lua — /gmf slash command tests (show/hide/stats/list/status/
-- errors/reset/test).
dofile("tests/wow_stub.lua")
WOW.reset()
WOW.loadAddon()

GMF.Slash.handle("test kill Dummy Warrior")
local evs = GMF.Store.events()
eq(#evs, 1, "test kill recorded one event")
eq(evs[1].type, "kill", "test kill type")
eq(evs[1].name, "Dummy", "test kill name")
eq(evs[1].class, "Warrior", "class seeded into enemy cache")

GMF.Slash.handle("test death Dummy")
eq(GMF.Store.events()[2].type, "death", "test death recorded")

GMF.Slash.handle("test bogus")
eq(#GMF.Store.events(), 2, "invalid test command ignored")

GMF.Slash.handle("stats")
local found = false
for _, m in ipairs(WOW.chat) do
  if tostring(m):find("kills: 1", 1, true) then found = true end
end
ok(found, "stats line printed to chat")

GMF.Slash.handle("reset")
eq(#GMF.Store.events(), 0, "reset clears events")

GMF.Slash.handle("nonsense-command")
ok(true, "unknown command handled without error")

-- /gmf errors dumps the internal error log; secret errors are masked
GMF.errors = {}
GMF.Slash.handle("errors")
local noErr = false
for _, m in ipairs(WOW.chat) do
  if tostring(m):find("No GankMemoryForever errors", 1, true) then noErr = true end
end
ok(noErr, "/gmf errors reports empty log")

GMF.logError("UNIT_HEALTH handler", "boom")
GMF.logError("Store init", { __secret = true })
GMF.Slash.handle("errors")
local sawBoom, sawSecret = false, false
for _, m in ipairs(WOW.chat) do
  local st = tostring(m)
  if st:find("UNIT_HEALTH handler: boom", 1, true) then sawBoom = true end
  if st:find("Store init: <secret>", 1, true) then sawSecret = true end
end
ok(sawBoom and sawSecret, "/gmf errors prints errors and masks secrets")

for i = 1, 25 do GMF.logError("flood", "e" .. i) end
eq(#GMF.errors, 20, "error log is capped at 20 entries")
GMF.Slash.handle("errors")
local sawHeader = false
for _, m in ipairs(WOW.chat) do
  if tostring(m):find("Last 20 GankMemoryForever errors", 1, true) then sawHeader = true end
end
ok(sawHeader, "/gmf errors prints the header with the log size")

-- /gmf status reports module and event registration state
GMF.Slash.handle("status")
local sawModules, sawEventLine = false, false
for _, m in ipairs(WOW.chat) do
  local st = tostring(m)
  if st:find("modules: all loaded", 1, true) then sawModules = true end
  if st:find("event PLAYER_DEAD: ok", 1, true) then sawEventLine = true end
end
ok(sawModules, "/gmf status reports modules loaded")
ok(sawEventLine, "/gmf status lists registered events")
local sawMem = false
for _, m in ipairs(WOW.chat) do
  if tostring(m):find("addon memory: 512.2 KB", 1, true) then sawMem = true end
end
ok(sawMem, "/gmf status prints addon memory usage (GetAddOnMemoryUsage)")

-- /gmf status capture self-check: active chat AddMessage hooks + live target probe
WOW.units.target = { name = "ProbeTarget", class = "Mage", faction = "Horde", level = 60, isPlayer = true, dead = false }
GMF.Slash.handle("status")
local sawHooks, sawProbe, sawSecret = false, false, false
for _, m in ipairs(WOW.chat) do
  local st = tostring(m)
  local n = st:match("chat AddMessage hooks active: (%d+)")
  if n and tonumber(n) >= 4 then sawHooks = true end -- chat frames + combat-log panel + global helper
  if st:find("target probe: name=ProbeTarget class=Mage lvl=60", 1, true) then sawProbe = true end
end
ok(sawHooks, "/gmf status reports the active chat AddMessage hooks")
ok(sawProbe, "/gmf status probes the current target name/class/level live")
WOW.units.target = { name = { __secret = true }, class = "Mage", faction = "Horde", isPlayer = true, dead = false }
GMF.Slash.handle("status")
for _, m in ipairs(WOW.chat) do
  if tostring(m):find("target probe: name=<secret> class=Mage", 1, true) then sawSecret = true end
end
ok(sawSecret, "/gmf status masks Secret probe values")
WOW.units.target = nil

-- /gmf status capture counters: chat-hook activity and PvP-filter drops
GMF.Slash.handle("status")
local sawChatStats, sawEventStats = false, false
for _, m in ipairs(WOW.chat) do
  local st = tostring(m)
  if st:find("chat hook: ", 1, true) and st:find("attackers", 1, true) then sawChatStats = true end
  if st:find("events: ", 1, true) and st:find("dropped as non-PvP", 1, true) then sawEventStats = true end
end
ok(sawChatStats, "/gmf status prints chat-hook counters")
ok(sawEventStats, "/gmf status prints kill/death/dropped counters")

-- /gmf test: multi-word pseudos stay whole; test death takes a killer list
GMF.Slash.handle("reset")
GMF.Slash.handle("test death Norman Yatoro, Melichorak Fury")
local evs = GMF.Store.events()
eq(#evs, 1, "test death with two killers records a single death")
eq(evs[1].type, "death", "test death type")
eq(evs[1].name, "Norman Yatoro", "first killer is the death name")
eq(evs[1].killer, "Norman Yatoro", "killer is the first listed name")
eq(#evs[1].hitters, 2, "both killers land in hitters")
eq(evs[1].hitters[2], "Melichorak Fury", "second killer in hitters")

GMF.Slash.handle("reset")
GMF.Slash.handle("test kill Someplayer Mage")
eq(GMF.Store.events()[1].name, "Someplayer", "single-word name parsed")
eq(GMF.Store.events()[1].class, "Mage", "trailing class word parsed as the class")

GMF.Slash.handle("reset")
GMF.Slash.handle("test kill Norman Yatoro")
eq(GMF.Store.events()[1].name, "Norman Yatoro", "two-word pseudo is not split into name + class")
eq(GMF.Store.events()[1].class, nil, "no class when the last word is not a class name")
