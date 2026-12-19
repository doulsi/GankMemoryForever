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

-- resolveDeathAttackers: ordered evidence — when the chat attacker is NOT
-- among the players targeting us at the death moment, the last targeting
-- player wins as killer (in a multi-gank the last chat attacker is often a
-- healer or chip-damage dealer, not the finisher). Unit-token targeting
-- evidence merges into hitters exactly once.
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
eq(ev4.killer, "Plateguy", "targeting player wins when chat attacker is not targeting")
eq(ev4.name, "Plateguy", "death name is the targeting killer")
local count4 = {}
for _, h in ipairs(ev4.hitters or {}) do count4[h] = (count4[h] or 0) + 1 end
ok(count4.Chatkiller == 1 and count4.Targetdummy == 1 and count4.Plateguy == 1, "hitters = chat + targeting evidence, deduplicated")

-- chat attacker who IS also targeting us wins over other targeting players
GMF.UnitEvents.clearUnit("player")
GMF.ChatCombat.attackers = {}
GMF.ChatCombat.damaged = {}
WOW.units.target = { name = "Chatkiller", isPlayer = true, faction = "Horde", guid = "Player-7777", attackPlayer = true, target = "player" }
WOW.units.nameplate1 = { name = "Plateguy", isPlayer = true, faction = "Horde", guid = "Player-8888", attackPlayer = true, target = "player" }
GMF.ChatCombat.addAttacker("Chatkiller", now)
GMF.UnitEvents.onPlayerDead(now + 50)
local ev4b = GMF.Store.events()[#GMF.Store.events()]
eq(ev4b.killer, "Chatkiller", "chat attacker who is also targeting wins as killer")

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

-- regression (reported): one-shot world gank in Tanaris by a level 55 priest,
-- "Silas Hollowfaith" (Shadow Word: Death), with no target/mouseover/nameplate
-- and the red combat-log damage line never reaching the hooked chat widgets
-- (/gmf debug showed: 0 attackers, "1 deaths seen (1 dropped as non-PvP)").
-- The world death is dropped at death time for lack of evidence, so the
-- C_DeathRecap read must rescue it: Player- GUIDs in the recap ARE
-- hostile-player evidence.
GMF.UnitEvents.clearUnit("player")
GMF.ChatCombat.attackers = {}
GMF.ChatCombat.damaged = {}
WOW.units = {}
WOW.zone, WOW.subzone = "Tanaris", "Gadgetzan"
WOW.recapEvents = {
  { sourceGUID = "Player-9001", sourceName = "Silas Hollowfaith" },
  { sourceGUID = "Creature-0002" }, -- mob damager: must be ignored
}
WOW.guidInfo["Player-9001"] = { name = "Silas Hollowfaith", class = "Priest", classFile = "PRIEST", race = "Human" }
GankMemoryCharDB.events = {}
local droppedBefore = GMF.Recorder.stats.dropped or 0
local deathsBefore = GMF.Store.db().totals.deaths
ChatFrame2:AddMessage("[You died.]", 1, 0.2, 0.2) -- the only hooked line; parses to no attacker
eq(GMF.Recorder.stats.dropped, droppedBefore + 1, "world death without evidence dropped at death time (pre-recap)")
eq(#GMF.Store.events(), 0, "no event stored before the recap read")
WOW.runTimers() -- the scheduled recap read (first try succeeds)
local rev = GMF.Store.events()[#GMF.Store.events()] or {}
eq(rev.type, "death", "recap rescues the dropped world death as a new event")
eq(rev.name, "Silas Hollowfaith", "rescued death carries the recap killer pseudo")
eq(rev.killer, "Silas Hollowfaith", "killer field set from the recap")
eq(rev.class, "Priest", "rescued death class from the recap player info")
eq(rev.zone, "Tanaris", "zone recorded on the rescued death")
local rh = {}
for _, h in ipairs(rev.hitters or {}) do rh[h] = true end
ok(rh["Silas Hollowfaith"], "rescued death hitters contain the priest")
ok(not rh["Creature-0002"], "mob recap entry ignored")
eq(GMF.Store.players()["Silas Hollowfaith"].deaths, 1, "players aggregate counts the rescued death")
eq(GMF.Store.db().totals.deaths, deathsBefore + 1, "death total counted exactly once")

-- the recap of a dropped death must NOT merge into an earlier recorded death
GMF.UnitEvents.clearUnit("player")
GMF.ChatCombat.attackers = {}
local tOld = GMF.now() + 600
GMF.ChatCombat.addAttacker("Oldkiller", tOld)
GMF.UnitEvents.onPlayerDead(tOld) -- world death WITH chat evidence: recorded
local oldEv = GMF.Store.events()[#GMF.Store.events()]
eq(oldEv.type, "death", "earlier world death recorded via chat attacker")
eq(oldEv.name, "Oldkiller", "earlier death keeps its own killer")
GMF.UnitEvents.clearUnit("player")
GMF.ChatCombat.attackers = {}
WOW.recapEvents = { { sourceGUID = "Player-9002", sourceName = "Freshkiller" } }
WOW.guidInfo["Player-9002"] = { name = "Freshkiller", class = "Rogue", classFile = "ROGUE" }
GMF.UnitEvents.onPlayerDead(tOld + 10) -- no evidence at all: dropped
WOW.runTimers()
local newEv = GMF.Store.events()[#GMF.Store.events()]
eq(newEv.type, "death", "second dropped death rescued by its own recap")
eq(newEv.name, "Freshkiller", "recap of the dropped death names the fresh killer")
local oldHitters = {}
for _, h in ipairs(oldEv.hitters or {}) do oldHitters[h] = true end
ok(not oldHitters["Freshkiller"], "stale earlier death did not absorb the new recap attacker")
eq(oldEv.name, "Oldkiller", "earlier death unchanged")

-- a world death whose recap names NO player (pure mob/environment death) stays
-- dropped: the recap must not turn PvE deaths into PvP events
GMF.UnitEvents.clearUnit("player")
GMF.ChatCombat.attackers = {}
WOW.recapEvents = { { sourceGUID = "Creature-0003" } }
local droppedBefore2 = GMF.Recorder.stats.dropped or 0
local countBefore2 = #GMF.Store.events()
GMF.UnitEvents.onPlayerDead(GMF.now() + 700)
WOW.runTimers()
eq(GMF.Recorder.stats.dropped, droppedBefore2 + 1, "mob-only world death still dropped")
eq(#GMF.Store.events(), countBefore2, "mob-only recap does not record a PvP death")

-- v0.2.24 regression (reported: recap-rescued deaths lose name, then race/
-- faction/level): a one-shot world gank whose recap names a Player- GUID must
-- ALWAYS produce a named death row - when both name sources are Secret the
-- readable GUID itself becomes the pseudo - and the recap's race plus a /who
-- backfill must fill the identity fields.
GMF.UnitEvents.clearUnit("player")
GMF.ChatCombat.attackers = {}
GMF.ChatCombat.damaged = {}
WOW.units = {}
WOW.zone, WOW.subzone = "Tanaris", "Gadgetzan"
WOW.recapEvents = { { sourceGUID = "Player-9999", sourceName = { __secret = true } } }
WOW.guidInfo["Player-9999"] = { name = { __secret = true }, class = "Priest", classFile = "PRIEST", race = "Human" }
GankMemoryCharDB.events = {}
GMF.EnemyCache.lastWho = 0 -- bypass the /who rate limit set by earlier tests
GMF.UnitEvents.onPlayerDead(GMF.now() + 800)
WOW.runTimers() -- the scheduled recap read rescues the dropped death
local gdev = GMF.Store.events()[#GMF.Store.events()]
eq(gdev and gdev.type, "death", "death with unreadable recap names is still rescued")
eq(gdev and gdev.name, "Player-9999", "readable Player- GUID becomes the pseudo when both name sources are Secret")
eq(gdev and gdev.killer, "Player-9999", "killer pseudo set from the GUID fallback")
eq(gdev and gdev.race, "Human", "race read from GetPlayerInfoByGUID lands on the rescued death")
ok(gdev and GMF.EnemyCache.whoPending["Player-9999"] ~= nil, "/who requested for the rescued killer (level unknown despite cached class)")

-- the /who answer backfills level/race onto the already-stored death event
WOW.whoResults = { { "Player-9999", "", 55, "Human", "Priest", "Tanaris" } }
for _, fr in ipairs(WOW.frames) do fr:Fire("WHO_LIST_UPDATE") end
eq(gdev.level, 55, "/who result backfills the level onto the rescued death")
eq(gdev.race, "Human", "race kept after /who backfill")

-- a BG death whose recap names are unreadable is kept and gets the GUID pseudo
-- (never a nameless row)
GMF.UnitEvents.clearUnit("player")
GMF.ChatCombat.attackers = {}
WOW.inInstance, WOW.instanceType = true, "pvp"
WOW.recapEvents = { { sourceGUID = "Player-8888", sourceName = { __secret = true } } }
WOW.guidInfo["Player-8888"] = { name = { __secret = true } }
local bgBefore = #GMF.Store.events()
GMF.UnitEvents.onPlayerDead(GMF.now() + 900)
WOW.runTimers()
local bgev = GMF.Store.events()[#GMF.Store.events()]
eq(#GMF.Store.events(), bgBefore + 1, "BG death kept")
eq(bgev.type, "death", "BG death type")
eq(bgev.name, "Player-8888", "nameless BG death gets the GUID pseudo from the recap instead of staying empty")
WOW.inInstance, WOW.instanceType = false, nil

-- v0.2.25 regression (reported via /gmf debug: 0 attackers parsed because no
-- combat lines reach the hooked widgets on this client, deaths dropped as
-- non-PvP): a hostile player SEEN on a core unit within the sighting window
-- must count as death evidence even when gone from every token at the death
-- moment and never targeting us (one-shot gank from stealth)
GMF.UnitEvents.clearUnit("player")
GMF.ChatCombat.attackers = {}
GMF.ChatCombat.damaged = {}
WOW.units = {}
WOW.recapEvents = nil
WOW.zone, WOW.subzone = "Tanaris", "Gadgetzan"
WOW.inInstance, WOW.instanceType = false, nil
GankMemoryCharDB.events = {}
GMF.UnitEvents.hostileSightings = {}
-- hostile player on target but NOT targeting us (no chat attacker entry)
WOW.units.target = { name = "Stealthganker", isPlayer = true, faction = "Horde", guid = "Player-7000", attackPlayer = true, target = nil }
GMF.UnitEvents.onPlayerTargetChanged(GMF.now())
ok(GMF.UnitEvents.hostileSightings["Stealthganker"] ~= nil, "hostile sighting remembered")
eq(#GMF.ChatCombat.attackersWithin(), 0, "not-targeting hostile is not a chat attacker")
-- ... then the attacker is gone from every token at the death moment
WOW.units = {}
local droppedBefore3 = GMF.Recorder.stats.dropped or 0
GMF.UnitEvents.onPlayerDead(GMF.now() + 1000)
WOW.runTimers()
local sev = GMF.Store.events()[#GMF.Store.events()]
eq(sev and sev.type, "death", "world death rescued by the recent hostile sighting (no chat, no token, no recap)")
eq(GMF.Recorder.stats.dropped, droppedBefore3, "not dropped as non-PvP anymore")
eq(sev and sev.killer, "Stealthganker", "recent hostile sighting names the killer")
local sh = {}
for _, h in ipairs(sev and sev.hitters or {}) do sh[h] = true end
ok(sh["Stealthganker"], "recent hostile sighting in hitters")

-- but a sighting OUTSIDE the window is not evidence (mob-death safety)
GMF.UnitEvents.clearUnit("player")
GMF.ChatCombat.attackers = {}
GMF.ChatCombat.damaged = {}
GMF.UnitEvents.hostileSightings = { Oldtimer = GMF.now() - 120 }
GankMemoryCharDB.events = {}
local droppedBefore4 = GMF.Recorder.stats.dropped or 0
GMF.UnitEvents.onPlayerDead(GMF.now() + 1100)
WOW.runTimers()
eq(#GMF.Store.events(), 0, "stale sighting (>30s) does not record a death")
eq(GMF.Recorder.stats.dropped, droppedBefore4 + 1, "stale-sighting death still dropped as non-PvP")
GMF.UnitEvents.hostileSightings = {}
