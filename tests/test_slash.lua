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
