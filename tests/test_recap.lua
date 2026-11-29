-- test_recap.lua — phase 9: C_DeathRecap as an extra killer source merged
-- into the last death event (killer pseudo + hitters + players aggregate),
-- non-player/Secret GUIDs ignored, missing recap API degrades safely, and the
-- nameplate-distance cvar setting (/gmf plates, applied on PLAYER_LOGIN).
dofile("tests/wow_stub.lua")
WOW.reset()
WOW.loadAddon()

-- BG death with no attacker parsed (chat hooks saw nothing): the recap fills it
WOW.inInstance, WOW.instanceType = true, "pvp"
WOW.recapEvents = {
  { sourceGUID = "Player-4242", sourceName = "Reaper" },
  { sourceGUID = "Creature-0001" },            -- mob: ignored
  { sourceGUID = { __secret = true } },        -- secret: ignored
  { sourceGUID = "Player-6666", sourceName = "Nameless" }, -- no guidInfo: sourceName fallback
}
WOW.guidInfo["Player-4242"] = { name = "Reaper", class = "Warlock", classFile = "WARLOCK", race = "Orc" }

GMF.UnitEvents.onPlayerDead(1000)
WOW.runTimers() -- run the scheduled recap reads (first succeeds)

local ev = GMF.Store.events()[#GMF.Store.events()]
eq(ev.type, "death", "the BG death was recorded")
eq(ev.name, "Reaper", "recap fills the killer pseudo on an unnamed death")
eq(ev.killer, "Reaper", "killer field set from the recap")
eq(ev.class, "Warlock", "recap fills the killer class on the event")
local has = {}
for _, h in ipairs(ev.hitters or {}) do has[h] = true end
ok(has.Reaper, "recap attacker in hitters")
ok(has.Nameless, "sourceName fallback attacker in hitters")
ok(not has["Creature-0001"], "mob GUID ignored")
eq(GMF.Store.players().Reaper.deaths, 1, "players aggregate updated for the recap killer")
eq(GMF.Store.players().Reaper.class, "Warlock", "players aggregate gets the killer class")
eq(GMF.Store.db().totals.deaths, 1, "death total counted exactly once")

-- recap merges into hitters when the death already has a killer (no double count)
GMF.UnitEvents.clearUnit("player")
WOW.inInstance, WOW.instanceType = false, nil
WOW.recapEvents = { { sourceGUID = "Player-5555", sourceName = "Petowner" } }
WOW.guidInfo["Player-5555"] = { name = "Petowner", class = "Hunter", classFile = "HUNTER" }
-- strictly-later timestamp so lastAttacker() deterministically picks Ganker
-- even when the recap attackers from the first death landed in the same second
GMF.ChatCombat.addAttacker("Ganker", GMF.now() + 10)
GMF.UnitEvents.onPlayerDead(2000)
WOW.runTimers()
local ev2 = GMF.Store.events()[#GMF.Store.events()]
eq(ev2.name, "Ganker", "existing killer name is kept")
local has2 = {}
for _, h in ipairs(ev2.hitters or {}) do has2[h] = true end
ok(has2.Ganker and has2.Petowner, "recap hitter merged into an existing hitters list")
eq(GMF.Store.players().Ganker.deaths, 1, "named killer not double-counted by the recap")

-- no recap API at all: death still recorded, retries scheduled, no errors
local savedRecap = C_DeathRecap
C_DeathRecap = nil
GMF.UnitEvents.clearUnit("player")
GMF.UnitEvents.onPlayerDead(3000)
WOW.runTimers()
WOW.runTimers()
local ev3 = GMF.Store.events()[#GMF.Store.events()]
eq(ev3.type, "death", "death recorded without the recap API")
ok(true, "missing C_DeathRecap degrades without errors")
C_DeathRecap = savedRecap

-- nameplate distance setting: /gmf plates on|off + applied on PLAYER_LOGIN
SlashCmdList.GMF("plates on")
eq(GMF.Store.settings().nameplateDistance, true, "plates on stored")
eq(WOW.cvars.nameplateMaxDistance, 100, "nameplateMaxDistance raised immediately")
eq(WOW.cvars.nameplateShowEnemies, 1, "nameplateShowEnemies enabled immediately")
SlashCmdList.GMF("plates off")
eq(GMF.Store.settings().nameplateDistance, false, "plates off stored")
WOW.cvars.nameplateMaxDistance = nil
SlashCmdList.GMF("plates on")
WOW.cvars.nameplateMaxDistance = nil
GMF.Events.frame:Fire("PLAYER_LOGIN")
eq(WOW.cvars.nameplateMaxDistance, 100, "PLAYER_LOGIN re-applies the cvar while the setting is on")
SlashCmdList.GMF("plates off")

-- resolveDeathAttackers: ordered evidence — a combat-chat attacker wins as
-- killer, unit-token targeting evidence merges into hitters exactly once
GMF.UnitEvents.clearUnit("player")
GMF.ChatCombat.attackers = {}
GMF.ChatCombat.damaged = {}
WOW.units.target = { name = "Targetdummy", isPlayer = true, faction = "Horde", guid = "Player-7777", attackPlayer = true, target = "player" }
WOW.units.nameplate1 = { name = "Plateguy", isPlayer = true, faction = "Horde", guid = "Player-8888", attackPlayer = true, target = "player" }
local now = GMF.now()
GMF.ChatCombat.addAttacker("Chatkiller", now)
GMF.UnitEvents.onPlayerDead(now)
local ev4 = GMF.Store.events()[#GMF.Store.events()]
eq(ev4.type, "death", "attribution test death recorded")
eq(ev4.killer, "Chatkiller", "chat attacker wins as killer over targeting evidence")
eq(ev4.name, "Chatkiller", "death name is the killer")
local count4 = {}
for _, h in ipairs(ev4.hitters or {}) do count4[h] = (count4[h] or 0) + 1 end
ok(count4.Chatkiller == 1 and count4.Targetdummy == 1 and count4.Plateguy == 1, "hitters = chat + targeting evidence, deduplicated")

-- no chat attacker: the last targeting enemy names the killer
GMF.UnitEvents.clearUnit("player")
GMF.ChatCombat.attackers = {}
GMF.UnitEvents.onPlayerDead(now + 100)
local ev5 = GMF.Store.events()[#GMF.Store.events()]
eq(ev5.killer, "Plateguy", "targeting evidence names the killer when chat saw nothing")
WOW.units.target = nil
WOW.units.nameplate1 = nil

-- recap retry machine: recapState idle -> pending -> done
WOW.recapEvents = { { sourceGUID = "Player-4242", sourceName = "Reaper" } }
GMF.UnitEvents.clearUnit("player")
GMF.UnitEvents.onPlayerDead(now + 200)
eq(GMF.UnitEvents.recapState, "pending", "recap machine pending right after the death")
WOW.runTimers()
eq(GMF.UnitEvents.recapState, "done", "recap machine done once the recap is read")
