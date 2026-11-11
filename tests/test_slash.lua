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
