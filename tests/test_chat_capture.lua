-- test_chat_capture.lua — v0.2.0 capture hardening: the chat net is wider
-- (any AddMessage widget, not only ChatFrame objects; global AddMessage-like
-- helpers), the parsers tolerate timestamps/icons/misses/"slain by", Secret
-- chat text is counted, a raw-line debug log feeds /gmf chatlog, and a fully
-- Secret UnitIsPlayer still proves playerhood via the UnitGUID "Player-"
-- prefix (so a priest-39 ganker on a nameplate is caught at death time).
dofile("tests/wow_stub.lua")
WOW.reset()
WOW.loadAddon()

-- /gmf version prints the addon and toc versions
WOW.chat = {}
GMF.Slash.handle("version")
local sawVer = false
for _, m in ipairs(WOW.chat) do
  if tostring(m):find("GankMemoryForever v" .. GMF.VERSION .. " (toc: " .. GMF.VERSION .. ")", 1, true) then sawVer = true end
end
ok(sawVer, "/gmf version prints GMF.VERSION and the toc version")
ok(GMF.VERSION:match("^%d+%.%d+%.%d+$") ~= nil, "GMF.VERSION is a semver string")

-- cleanChatText strips timestamps, icons, colors and hyperlinks
eq(GMF.ChatCombat.cleanChatText("[14:22:01] |cffff2020Carol Jr|r Melee hit You 98 Physical.|r"),
  "Carol Jr Melee hit You 98 Physical.", "timestamp + color codes stripped")
eq(GMF.ChatCombat.cleanChatText("|TInterface\\Icons\\spell:0|t |Hplayer:Carol Jr|h|cffff2020Carol Jr|r|h Sinister Strike hit You 136 Physical."),
  "Carol Jr Sinister Strike hit You 136 Physical.", "icon + link + nested color stripped")
eq(GMF.ChatCombat.cleanChatText("[You died.]"), "You died.", "brackets stripped; the death pattern still matches 'You died.'")
eq(GMF.ChatCombat.cleanChatText("Levenn  Bloodtusk   hit  You  503 Nature."), "Levenn Bloodtusk hit You 503 Nature.", "irregular whitespace collapsed")

-- the combat log can be a plain (non-ChatFrame) panel: its AddMessage is hooked too
eq(GMF.Events.registration["hook CombatLogPanel:AddMessage"], true, "non-ChatFrame panel with AddMessage is hooked")
eq(GMF.Events.registration["hook global CombatLog_AddMessage"], true, "global AddMessage-like helper is hooked")

GMF.ChatCombat.attackers = {}
GMF.ChatCombat.damaged = {}

-- timestamp-prefixed combat-log line still names the attacker
ChatFrame2:AddMessage("[14:22:01] Goatfish Shadoweave Shadow Word: Pain hit You 50 Shadow.", 1, 0.82, 0)
ok(GMF.ChatCombat.attackers["Goatfish Shadoweave"] ~= nil, "attacker parsed from a timestamp-prefixed line")

-- the same line through the non-ChatFrame panel and through the global helper
CombatLogPanel:AddMessage("[14:22:02] Kazaka Kazaka Fireball hit You 88 Fire.", 1, 0.82, 0)
ok(GMF.ChatCombat.attackers["Kazaka Kazaka"] ~= nil, "attacker parsed from the combat-log panel widget")
CombatLog_AddMessage("[14:22:03] Carol Jr Sinister Strike hit You 136 Physical.")
ok(GMF.ChatCombat.attackers["Carol Jr"] ~= nil, "attacker parsed from the global AddMessage helper")

-- misses still count as attacker evidence
ChatFrame2:AddMessage("Goatfish Shadoweave missed You.", 1, 0.82, 0)
ok(GMF.ChatCombat.attackers["Goatfish Shadoweave"] ~= nil, "miss parsed as attacker evidence")

-- a death message naming the killer
GMF.ChatCombat.attackers = {}
ChatFrame2:AddMessage("You have been slain by Goatfish Shadoweave.", 1, 0.2, 0.2)
ok(GMF.ChatCombat.attackers["Goatfish Shadoweave"] ~= nil, "'slain by X' parsed as attacker")

-- outgoing damage with a prefix parses the victim
ChatFrame2:AddMessage("[14:22:04] Your Fireball hit Kazaka Kazaka 120 Fire.", 1, 0.82, 0)
eq(GMF.ChatCombat.lastDamaged(10), "Kazaka Kazaka", "victim parsed from a timestamp-prefixed outgoing line")

-- per-frame counters and the raw debug log
local st = GMF.ChatCombat.stats
ok((st.frames["hook ChatFrame2:AddMessage"] or 0) > 0, "per-frame message counter incremented")
ok(#GMF.ChatCombat.rawLog > 0, "raw log captured combat-looking lines")
local tagged = false
for _, e in ipairs(GMF.ChatCombat.rawLog) do
  if e.tag == "attacker" and e.clean:find("Goatfish Shadoweave", 1, true) then tagged = true end
end
ok(tagged, "raw log keeps the sanitized line with its parse tag")

-- a combat-looking line that parses to nothing is counted as unparsed
local unparsedBefore = st.unparsed or 0
ChatFrame2:AddMessage("The wyrmhunter's attack was dodged.", 1, 1, 1)
eq(st.unparsed, unparsedBefore + 1, "unparsed combat-like line counted")
eq(GMF.ChatCombat.rawLog[#GMF.ChatCombat.rawLog].tag, "-", "unparsed line stored with tag '-'")

-- Secret chat text is counted, not parsed
local msgsBefore, secretBefore = st.msgs, st.secret
ChatFrame2:AddMessage({ __secret = true }, 1, 0, 0)
eq(st.secret, secretBefore + 1, "Secret chat text counted as secret")
eq(st.msgs, msgsBefore, "Secret chat text not counted as a readable message")

-- /gmf chatlog dumps the buffer
WOW.chat = {}
GMF.Slash.handle("chatlog 5")
local sawHeader, sawLine = false, false
for _, m in ipairs(WOW.chat) do
  local s = tostring(m)
  if s:find("chat lines seen by the AddMessage hooks", 1, true) then sawHeader = true end
  if s:find("(attacker)", 1, true) and s:find("Goatfish Shadoweave", 1, true) then sawLine = true end
end
ok(sawHeader and sawLine, "/gmf chatlog prints the raw captured lines with tags")

-- fully-Secret unit checks: playerhood proven via the UnitGUID "Player-" prefix
GankMemoryCharDB.events = {}
GMF.ChatCombat.attackers = {}
WOW.units = {}
WOW.playerDead = false
WOW.units["nameplate3"] = {
  name = "Goatfish Shadoweave", class = "Priest", race = { __secret = true },
  faction = "Horde", level = 39, isPlayer = { __secret = true },
  guid = "Player-0ABC123", dead = false, target = "player", attackPlayer = true,
}
for _, fr in ipairs(WOW.frames) do fr:Fire("UNIT_TARGET", "nameplate3") end
ok(GMF.ChatCombat.attackers["Goatfish Shadoweave"] ~= nil, "attacker tracked with Secret UnitIsPlayer/UnitRace via GUID prefix")
-- death: the targeting scan at the death moment finds the priest and enriches
for _, fr in ipairs(WOW.frames) do fr:Fire("UNIT_HEALTH", "player") end -- alive transition first
WOW.playerDead = true
for _, fr in ipairs(WOW.frames) do fr:Fire("UNIT_HEALTH", "player") end
local evs = GMF.Store.events()
local d = evs[#evs]
eq(d.type, "death", "death recorded with GUID-fallback evidence")
eq(d.name, "Goatfish Shadoweave", "death name is the nameplate priest")
eq(d.class, "Priest", "death class from the death-time snapshot")
eq(d.level, 39, "death level from the death-time snapshot")

-- "[You died.]" with a timestamp prefix is still death detection
GankMemoryCharDB.events = {}
GMF.ChatCombat.attackers = {}
WOW.units = {}
WOW.playerDead = false
GMF.UnitEvents.onUnitHealth("player", GMF.now()) -- reset the transition guard
ChatFrame2:AddMessage("Carol Jr Sinister Strike hit You 200 Physical.", 1, 0.82, 0)
ChatFrame2:AddMessage("[14:22:05] [You died.]", 1, 0.2, 0.2)
local d2 = GMF.Store.events()[#GMF.Store.events()]
eq(d2.type, "death", "timestamp-prefixed '[You died.]' records the death")
eq(d2.name, "Carol Jr", "death attributed to the parsed attacker")

-- v0.2.1: linked name+spell wrapped in square brackets, as the Forever combat
-- log emits them, must still parse (reported: death by shaman "Levenn
-- Bloodtusk" left 0 attackers / 37 unparsed lines)
GMF.ChatCombat.attackers = {}
GMF.ChatCombat.damaged = {}
ChatFrame2:AddMessage("|cffff2020|Hplayer:Levenn Bloodtusk|h[|cffff2020Levenn Bloodtusk|r]|h |Hspell:403|h[|cffffff00Earth Shock|r]|h hit You 503 Nature. (Critical)", 1, 0.82, 0)
ok(GMF.ChatCombat.attackers["Levenn Bloodtusk"] ~= nil, "attacker parsed from bracketed link-wrapped name+spell")
ChatFrame2:AddMessage("[Levenn Bloodtusk] [Flame Shock] damaged You 31 Fire.", 1, 0.82, 0)
ok(GMF.ChatCombat.attackers["Levenn Bloodtusk"] ~= nil, "'damaged You' parsed with bracketed words")
ChatFrame2:AddMessage("Levenn  Bloodtusk  Stormstrike  hit  You  108  Physical.", 1, 0.82, 0)
ok(GMF.ChatCombat.attackers["Levenn Bloodtusk"] ~= nil, "attacker parsed despite irregular spacing")
ChatFrame2:AddMessage("[Your] Fireball hit [Kazaka Kazaka] 120 Fire.", 1, 0.82, 0)
eq(GMF.ChatCombat.lastDamaged(10), "Kazaka Kazaka", "victim parsed from a bracketed outgoing line")

-- /gmf chatlog shows the raw pre-sanitization text when it differs
WOW.chat = {}
GMF.Slash.handle("chatlog 60")
local sawRaw = false
for _, m in ipairs(WOW.chat) do
  if tostring(m):find("raw: |cffff2020|Hplayer:Levenn Bloodtusk|h", 1, true) then sawRaw = true end
end
ok(sawRaw, "/gmf chatlog prints the raw client codes when they differ from the sanitized line")

-- v0.2.2: /gmf debug prints the full diagnostic dump (version + captured lines)
WOW.chat = {}
GMF.Slash.handle("debug")
local sawDumpVer, sawDumpLine = false, false
for _, m in ipairs(WOW.chat) do
  local s = tostring(m)
  if s:find("GankMemoryForever v" .. GMF.VERSION, 1, true) then sawDumpVer = true end
  if s:find("captured chat lines", 1, true) then sawDumpLine = true end
end
ok(sawDumpVer and sawDumpLine, "/gmf debug prints version + capture dump to chat")

-- v0.2.23: capture-all is ON by default (persisted setting debugAll=true,
-- applied at startup from the settings)
eq(GMF.Store.settings().debugAll, true, "debugAll setting defaults to true")
eq(GMF.ChatCombat.captureAll, true, "capture-all is ON by default after addon load")

-- capture-all mode records non-combat lines too; clear empties the buffer
GMF.Slash.handle("debug all on")
eq(GMF.ChatCombat.captureAll, true, "/gmf debug all on enables capture-all")
local logN = #GMF.ChatCombat.rawLog
ChatFrame2:AddMessage("Hello guild, anyone around?", 1, 1, 1)
eq(#GMF.ChatCombat.rawLog, logN + 1, "capture-all records a plain chat line")
GMF.Slash.handle("debug all off")
eq(GMF.ChatCombat.captureAll, false, "/gmf debug all off disables capture-all")
eq(GMF.Store.settings().debugAll, false, "/gmf debug all off persists the setting")
logN = #GMF.ChatCombat.rawLog
ChatFrame2:AddMessage("Another plain line.", 1, 1, 1)
eq(#GMF.ChatCombat.rawLog, logN, "non-combat line not recorded when capture-all is off")
GMF.Slash.handle("debug clear")
eq(#GMF.ChatCombat.rawLog, 0, "/gmf debug clear empties the buffer")

-- the toggle survives a reload: the setting is read back at startup
local function reload() -- simulated /reload: re-fire ADDON_LOADED, SavedVariables kept
  for _, fr in ipairs(WOW.frames) do fr:Fire("ADDON_LOADED", "GankMemoryForever") end
end
reload()
eq(GMF.ChatCombat.captureAll, false, "capture-all stays off after reload (setting persisted)")
GMF.Slash.handle("debug all on")
reload()
eq(GMF.ChatCombat.captureAll, true, "capture-all back on after reload")
eq(GMF.Store.settings().debugAll, true, "debugAll persisted as on")

-- the Debug tab exists and renders the dump
ok(GMF.UI.set({ tab = "debug" }).tab == "debug", "debug tab is a valid UI tab")
local dt = GMF.UI.debugText()
ok(dt:find("GankMemoryForever v" .. GMF.VERSION, 1, true) ~= nil, "Debug tab text starts with the version")
ok(dt:find("captured chat lines", 1, true) ~= nil, "Debug tab text contains the capture dump")
GMF.UI.set({ tab = "overview" })

-- a widget created AFTER addon load (e.g. a late combat-log panel) is hooked
-- by the periodic rescan (hookChatFrames is what the rescan calls)
local late = CreateFrame("Frame", "LateCombatPanel", UIParent) -- stub auto-inserts into WOW.frames
function late:AddMessage(msg) table.insert(WOW.chat, tostring(msg)) end
GMF.Events.hookChatFrames()
eq(GMF.Events.registration["hook LateCombatPanel:AddMessage"], true, "late-created AddMessage widget is hooked on rescan")
GMF.ChatCombat.attackers = {}
late:AddMessage("Finance Public Arcane Wrath hit You 463 Arcane.", 1, 0.82, 0)
ok(GMF.ChatCombat.attackers["Finance Public"] ~= nil, "combat line from the late panel parses the attacker")

-- tri-state targeting: a hostile player on target with a SECRET UnitTarget and
-- no can-attack proof is still weak death evidence (core unit), while a
-- nameplate in the same state is not
GankMemoryCharDB.events = {}
GMF.ChatCombat.attackers = {}
WOW.units = {}
WOW.playerDead = false
GMF.UnitEvents.onUnitHealth("player", GMF.now()) -- reset the transition guard
WOW.units.target = {
  name = "Finance Public", class = "Mage", race = "Human", faction = "Horde",
  level = 40, isPlayer = true, guid = "Player-0F1N", dead = false,
  target = { __secret = true }, -- attackPlayer unset: no can-attack proof
}
WOW.units["nameplate7"] = {
  name = "Bystander", class = "Warrior", faction = "Horde", level = 30,
  isPlayer = true, guid = "Player-0BYS", dead = false, target = { __secret = true },
}
WOW.playerDead = true
GMF.UnitEvents.onUnitHealth("player", GMF.now())
local d3 = GMF.Store.events()[#GMF.Store.events()]
eq(d3.type, "death", "death recorded via weak core-unit evidence despite Secret UnitTarget")
eq(d3.name, "Finance Public", "death attributed to the hostile player on target")
eq(d3.class, "Mage", "death class from the death-time snapshot")
local hittersHasBystander = false
for _, h in ipairs(d3.hitters or {}) do if h == "Bystander" then hittersHasBystander = true end end
ok(not hittersHasBystander, "nameplate with unreadable target is NOT counted as evidence")

-- v0.2.3: "You killed X." names the victim outright and records the kill
GankMemoryCharDB.events = {}
GMF.ChatCombat.attackers = {}
GMF.ChatCombat.damaged = {}
WOW.units = {}
WOW.playerDead = false
ChatFrame2:AddMessage("You killed Benten Net.", 1, 0.82, 0)
local k1 = GMF.Store.events()[#GMF.Store.events()]
eq(k1.type, "kill", "'You killed X.' records the kill")
eq(k1.name, "Benten Net", "'You killed X.' gives the victim name")
eq(GMF.ChatCombat.lastDamaged(10), "Benten Net", "'You killed X.' also feeds the damaged map (unit-path fallback)")

-- the unit-token kill arriving a moment later merges class/level into the
-- chat-recorded kill instead of being dropped by the dedupe
GMF.recordEvent({ type = "kill", name = "Benten Net", class = "Warlock", level = 41, t = GMF.now() + 1 })
eq(#GMF.Store.events(), 1, "same-name kill within the dedupe window is not duplicated")
eq(GMF.Store.events()[1].class, "Warlock", "class merged into the earlier chat kill")
eq(GMF.Store.events()[1].level, 41, "level merged into the earlier chat kill")

-- "You receive currency: [Honor Points]xN" is an honor award too (kill fallback)
GankMemoryCharDB.events = {}
GMF.ChatCombat.damaged = {}
ChatFrame2:AddMessage("Your Drain Life damaged Benten Net 17 Shadow.", 1, 0.82, 0)
ChatFrame2:AddMessage("You receive currency: [Honor Points]x1", 1, 0.82, 0)
local hk2 = GMF.Store.events()[#GMF.Store.events()]
eq(hk2.type, "kill", "currency honor line triggers the kill fallback")
eq(hk2.name, "Benten Net", "honor-fallback kill attributed to the last damaged enemy")

-- /who answers retroactively fill class/race/level on the recent event
GankMemoryCharDB.events = {}
GMF.EnemyCache.lastWho = 0 -- reset the rate limit (tests run within one real second)
GMF.EnemyCache.whoPending = {}
GMF.recordEvent({ type = "kill", name = "Latecomer", t = GMF.now() })
eq(GMF.Store.events()[1].class, nil, "kill recorded before /who has no class yet")
WOW.whoQuery = "Latecomer"
WOW.whoResults = { { "Latecomer", "Mage", "Human", "", 40, "Stranglethorn Vale", "" } }
GMF.EnemyCache.requestWho("Latecomer")
for _, fr in ipairs(WOW.frames) do fr:Fire("WHO_LIST_UPDATE") end
eq(GMF.Store.events()[1].name, "Latecomer", "the /who test event")
eq(GMF.Store.events()[1].class, "Mage", "/who result retroactively fills the event class")
eq(GMF.Store.events()[1].level, 40, "/who result retroactively fills the event level")

-- a widget exposing AddLine (not AddMessage) is hooked too
local linePanel = CreateFrame("Frame", "LinePanel", UIParent) -- stub auto-inserts into WOW.frames
function linePanel:AddLine(msg) table.insert(WOW.chat, tostring(msg)) end
GMF.Events.hookChatFrames()
eq(GMF.Events.registration["hook LinePanel:AddLine"], true, "AddLine-only widget is hooked")
GMF.ChatCombat.attackers = {}
linePanel:AddLine("Finance Public Fire Blast hit You 7 Fire. (211 Overkill)")
ok(GMF.ChatCombat.attackers["Finance Public"] ~= nil, "combat line arriving via AddLine parses the attacker")

-- v0.2.4: capital-H honor award ("You have been awarded 1 Honor.") is an honor
-- gain too (reported: the line was captured but not parsed)
GankMemoryCharDB.events = {}
GMF.ChatCombat.damaged = {}
ChatFrame2:AddMessage("Your Drain Life damaged Benten Net 17 Shadow.", 1, 0.82, 0)
ChatFrame2:AddMessage("You have been awarded 1 Honor.", 1, 0.82, 0)
local hk3 = GMF.Store.events()[#GMF.Store.events()]
eq(hk3.type, "kill", "capital-H 'awarded 1 Honor.' triggers the kill fallback")
eq(hk3.name, "Benten Net", "honor-fallback kill attributed to the last damaged enemy")

-- v0.2.4: a system sentence is never stored as a name (word-count guard) -
-- reported: a death was recorded with the name of a Drain Soul system line
GMF.ChatCombat.attackers = {}
GMF.ChatCombat.addAttacker("Drain Soul will always grant you a Soul shard")
eq(GMF.ChatCombat.lastAttacker(60), nil, "whole-sentence 'name' rejected by the word guard")
GMF.ChatCombat.addAttacker("Sysstem Bolag")
eq(GMF.ChatCombat.lastAttacker(60), "Sysstem Bolag", "two-word pseudo still accepted")
ChatFrame2:AddMessage("Your Drain Soul will always grant you a Soul shard.", 1, 1, 0.8)
eq(GMF.ChatCombat.lastAttacker(60), "Sysstem Bolag", "system line does not touch the attacker map")

-- slain/killed-by must be anchored death messages, not mid-sentence matches
GMF.ChatCombat.attackers = {}
ChatFrame2:AddMessage("He muttered 'slain by nobody' in chat.", 1, 1, 1)
eq(GMF.ChatCombat.lastAttacker(60), nil, "mid-sentence 'slain by' is not an attacker")
ChatFrame2:AddMessage("You have been slain by Sysstem Bolag.", 1, 0.2, 0.2)
eq(GMF.ChatCombat.lastAttacker(60), "Sysstem Bolag", "anchored 'You have been slain by X.' parses the killer")

-- /gmf export prints the export lines to chat for easy copying
GMF.Slash.handle("test kill Exportme Mage")
WOW.chat = {}
GMF.Slash.handle("export")
local sawExport = false
for _, m in ipairs(WOW.chat) do
  if tostring(m):find("Exportme", 1, true) and tostring(m):find("|kill|", 1, true) then sawExport = true end
end
ok(sawExport, "/gmf export prints the export lines to chat")
ok(GMF.UI.exportText ~= nil, "GMF.UI.exportText exposed")

-- v0.2.5: legacy misparsed-name events are pruned on login; record-time guard
GankMemoryCharDB.events = {
  { type = "death", name = "Drain Soul will always grant you a Soul shard", killer = "Drain Soul will always grant you a Soul shard", t = GMF.now(), context = "world", zone = "Swamp of Sorrows" },
  { type = "kill", name = "Benten Net", class = "Warlock", t = GMF.now(), context = "world", zone = "Stranglethorn Vale" },
}
GankMemoryCharDB.totals = { kills = 1, deaths = 1, streak = 0, bestStreak = 1 }
GankMemoryCharDB.players = { ["Drain Soul will always grant you a Soul shard"] = { name = "x", kills = 0, deaths = 1 }, ["Benten Net"] = { name = "Benten Net", kills = 1, deaths = 0 } }
GankMemoryCharDB.zones = {}
GankMemoryCharDB.classes = {}
GMF.Store.prune()
eq(#GMF.Store.events(), 1, "legacy misparsed-name death pruned on login")
eq(GMF.Store.events()[1].name, "Benten Net", "good event kept")
eq(GMF.Store.totals().deaths, 0, "aggregates rebuilt after prune")
GMF.recordEvent({ type = "death", name = "Some whole sentence got parsed", killer = "Some whole sentence got parsed", hitters = { "Some whole sentence got parsed", "Sysstem Bolag" } })
local lastEv = GMF.Store.events()[#GMF.Store.events()]
ok(lastEv.name == nil or lastEv.name == "", "record-time guard blanks a misparsed name")
ok(lastEv.hitters and #lastEv.hitters == 1 and lastEv.hitters[1] == "Sysstem Bolag", "bad hitters filtered, real name kept")

-- overview tab carries plain usage help (locale strings present and wired)
ok(type(GMF.L.HELP_EXPORT) == "string" and GMF.L.HELP_EXPORT:find("/gmf export", 1, true) ~= nil, "overview help mentions /gmf export")
ok(type(GMF.L.HELP_DEBUG) == "string" and GMF.L.HELP_DEBUG:find("Debug", 1, true) ~= nil, "overview help mentions the Debug tab")
GMF.UI.set({ tab = "overview" })
eq(GMF.UI.state.tab, "overview", "overview tab selectable")

-- v0.2.6: file export via SavedVariables (/gmf export file, /gmf debug file)
GankMemoryDB = nil
GMF.Slash.handle("test kill Filetest Priest")
GMF.Slash.handle("export file")
ok(type(GankMemoryDB) == "table" and type(GankMemoryDB.GMF_EXPORT) == "string", "/gmf export file writes GMF_EXPORT into SavedVariables")
ok(GankMemoryDB.GMF_EXPORT:find("Filetest", 1, true) ~= nil, "GMF_EXPORT contains the events")
GMF.Slash.handle("debug file")
ok(type(GankMemoryDB.GMF_DEBUG) == "string" and GankMemoryDB.GMF_DEBUG:find("GankMemoryForever v" .. GMF.VERSION, 1, true) ~= nil, "/gmf debug file writes GMF_DEBUG with the version header")
local savedMsg = false
for _, m in ipairs(WOW.chat) do
  if tostring(m):find("SavedVariables", 1, true) then savedMsg = true end
end
ok(savedMsg, "file export prints the SavedVariables path hint to chat")

-- v0.2.6: tooltip widgets are not hooked for AddLine (they flooded the buffer)
local tip = CreateFrame("Frame", "SomeTooltip", UIParent)
function tip:AddLine(msg) end
function tip:AddMessage(msg) end
GMF.Events.hookChatFrames()
eq(GMF.Events.registration["hook SomeTooltip:AddLine"], nil, "tooltip AddLine is NOT hooked")
eq(GMF.Events.registration["hook SomeTooltip:AddMessage"], true, "tooltip AddMessage is still hooked")

-- v0.2.6: Secret combat lines are counted per frame and timestamped
GMF.ChatCombat.stats = { msgs = 0, secret = 0, attackers = 0, victims = 0, deaths = 0, unparsed = 0, frames = {}, framesSecret = {}, lastSecret = 0 }
ChatFrame2:AddMessage({ __secret = true }, 1, 0, 0)
eq(GMF.ChatCombat.stats.secret, 1, "secret line counted")
eq(GMF.ChatCombat.stats.framesSecret["hook ChatFrame2:AddMessage"], 1, "secret counted per frame")
ok(GMF.ChatCombat.stats.lastSecret > 0, "lastSecret timestamp set")

-- v0.2.9: a death with ONLY secret-chat evidence (no hostile player unit, no
-- chat attackers) is dropped again - secret lines arrive constantly, so they
-- must not record mob deaths (reported: deaths to Dustbelcher Wyrmhunters)
GankMemoryCharDB.events = {}
GMF.ChatCombat.attackers = {}
WOW.units = {}
WOW.playerDead = false
GMF.UnitEvents.onUnitHealth("player", GMF.now())
GMF.ChatCombat.stats.lastSecret = GMF.now() -- secret combat lines just seen
WOW.playerDead = true
GMF.UnitEvents.onUnitHealth("player", GMF.now())
eq(#GMF.Store.events(), 0, "mob death (secret chat alone, no hostile player unit) dropped as non-PvP")
eq(GMF.Recorder.stats.dropped >= 1, true, "drop counted in /gmf status")
GMF.ChatCombat.stats.lastSecret = 0

-- loot/xp/create system lines no longer flood the debug buffer (with
-- capture-all off - it is on by default since v0.2.23)
GMF.Slash.handle("debug all off")
local logBefore = #GMF.ChatCombat.rawLog
ChatFrame2:AddMessage("Dustbelcher Wyrmhunter dies, you gain 263 experience.", 1, 0.82, 0)
ChatFrame2:AddMessage("You loot 78 Copper", 1, 1, 0.8)
ChatFrame2:AddMessage("You create: [Soul Shard].", 1, 1, 0.8)
eq(#GMF.ChatCombat.rawLog, logBefore, "loot/xp/create lines stay out of the debug buffer")
ChatFrame2:AddMessage("Arthuur Feral Charge hit You 120 Physical.", 1, 0.82, 0)
ok(#GMF.ChatCombat.rawLog > logBefore, "a real combat line is still captured")

-- v0.2.9: a mob kill is NOT recorded - NPCs can carry a class, so the player
-- check must rely on race/GUID, not class (reported: "Hatefury Trickster",
-- a mob, appeared as a kill)
GankMemoryCharDB.events = {}
WOW.units = {}
WOW.playerDead = false
WOW.units.target = { name = "Hatefury Trickster", class = "Warrior", race = nil, faction = "Horde", level = 10, isPlayer = false, guid = "Creature-0-3-123", dead = false }
GMF.UnitEvents.onUnitHealth("target", GMF.now()) -- alive transition
WOW.units.target.dead = true
GMF.UnitEvents.onUnitHealth("target", GMF.now())
eq(#GMF.Store.events(), 0, "mob (Creature GUID, class present) death is not a PvP kill")
-- same mob but with a readable player GUID would be a player... sanity: player kill still works
WOW.units.target = { name = "Real Player", class = "Warrior", race = "Orc", faction = "Horde", level = 60, isPlayer = true, guid = "Player-0RR", dead = false }
GMF.UnitEvents.onUnitHealth("target", GMF.now())
WOW.units.target.dead = true
GMF.UnitEvents.onUnitHealth("target", GMF.now())
local kMob = GMF.Store.events()[#GMF.Store.events()]
eq(kMob.type, "kill", "player kill still recorded")
eq(kMob.name, "Real Player", "player kill named")

-- v0.2.11: honor kill with no parsed victim names the DEAD hostile player on a
-- unit token (reported: kill of "brother Nutz" recorded with no name/level/class)
GankMemoryCharDB.events = {}
GMF.ChatCombat.damaged = {}
WOW.units = {}
WOW.playerDead = false
WOW.units.target = { name = "Brother Nutz", class = "Priest", race = "Human", faction = { __secret = true }, level = 44, isPlayer = true, guid = "Player-0BN", dead = true, reaction = 2, attackPlayer = false }
GMF.UnitEvents.onUnitHealth("target", GMF.now()) -- dead transition, but isHostilePlayer must still pass via reaction
local evs = GMF.Store.events()
-- (the UNIT_HEALTH kill may or may not have fired depending on hostility; force the honor path)
GankMemoryCharDB.events = {}
ChatFrame2:AddMessage("You have been awarded 5 Honor.", 1, 0.82, 0)
local hk4 = GMF.Store.events()[#GMF.Store.events()]
eq(hk4.type, "kill", "honor line records the kill")
eq(hk4.name, "Brother Nutz", "honor kill falls back to the dead hostile player's name")
eq(hk4.class, "Priest", "kill class from the death-time snapshot (faction Secret, reaction-proven)")
eq(hk4.level, 44, "kill level from the death-time snapshot")

-- v0.2.12: honor kill with no dead unit token at honor time falls back to the
-- last hostile player SEEN on target/mouseover/focus while alive (reported:
-- honor kills recorded with no name because the victim's token was already
-- gone when the honor line arrived)
GankMemoryCharDB.events = {}
GMF.ChatCombat.damaged = {}
GMF.ChatCombat.attackers = {}
GMF.UnitEvents.hostileSightings = {}
WOW.units = {}
WOW.playerDead = false
WOW.units.target = { name = "Sighted Rogue", class = "Rogue", race = "Undead", faction = "Horde", level = 31, isPlayer = true, guid = "Player-0SR", dead = false, attackPlayer = true }
for _, fr in ipairs(WOW.frames) do fr:Fire("PLAYER_TARGET_CHANGED") end -- snapshot + sighting
GMF.UnitEvents.onUnitHealth("target", GMF.now()) -- alive UNIT_HEALTH also notes the sighting
-- victim dies and the token is gone before the honor line arrives
WOW.units.target = nil
ChatFrame2:AddMessage("You have been awarded 5 Honor.", 1, 0.82, 0)
local hk5 = GMF.Store.events()[#GMF.Store.events()]
eq(hk5.type, "kill", "honor line still records the kill with the token gone")
eq(hk5.name, "Sighted Rogue", "honor kill named from the last hostile target sighting")
eq(hk5.class, "Rogue", "kill class from the sighting-time snapshot")
eq(hk5.level, 31, "kill level from the sighting-time snapshot")
-- an old sighting outside the window is not used
GMF.UnitEvents.hostileSightings = { ["Old Timer"] = GMF.now() - 120 }
GankMemoryCharDB.events = {}
GMF.ChatCombat.damaged = {}
ChatFrame2:AddMessage("You have been awarded 5 Honor.", 1, 0.82, 0)
local hk6 = GMF.Store.events()[#GMF.Store.events()]
ok(hk6.name == nil or hk6.name == "", "sighting older than the window is ignored")

-- UnitReaction fallback: hostile via reaction when faction Secret and can-attack ignores players
GMF.ChatCombat.attackers = {}
WOW.units = {}
WOW.units["nameplate4"] = { name = "Reactive Rogue", class = "Rogue", faction = { __secret = true }, level = 20, isPlayer = true, guid = "Player-0RX", dead = false, target = "player", reaction = 3, attackPlayer = false }
for _, fr in ipairs(WOW.frames) do fr:Fire("UNIT_TARGET", "nameplate4") end
ok(GMF.ChatCombat.attackers["Reactive Rogue"] ~= nil, "hostile player detected via UnitReaction despite Secret faction")

-- nearby hostile players with UNREADABLE targeting are last-resort evidence;
-- a readable 'not targeting you' is not
GankMemoryCharDB.events = {}
GMF.ChatCombat.stats.lastSecret = 0
GMF.ChatCombat.attackers = {}
WOW.units = {}
WOW.playerDead = false
GMF.UnitEvents.onUnitHealth("player", GMF.now())
WOW.units["nameplate2"] = { name = "Unreadable Ganker", class = "Rogue", faction = "Horde", level = 30, isPlayer = true, guid = "Player-0XX", dead = false, target = { __secret = true } }
WOW.units["nameplate5"] = { name = "Innocent Bystander", class = "Mage", faction = "Horde", level = 30, isPlayer = true, guid = "Player-0YY", dead = false, target = "someoneelse" }
WOW.playerDead = true
GMF.UnitEvents.onUnitHealth("player", GMF.now())
local dNb = GMF.Store.events()[#GMF.Store.events()]
eq(dNb.type, "death", "death kept via unreadable-targeting nameplate")
local nbNames = {}
for _, h in ipairs(dNb.hitters or {}) do nbNames[h] = true end
ok(nbNames["Unreadable Ganker"] == true, "unreadable-target nameplate counted as hitter")
ok(nbNames["Innocent Bystander"] == nil, "readable not-targeting nameplate excluded")

-- v0.2.7: UnitIsPlayer wrongly returning FALSE for a player is recovered via
-- the GUID "Player-" prefix, and a kill whose live name is Secret at the death
-- moment still gets its name+class from the GUID-keyed identity memory (the
-- unit was seen readable on another token earlier)
GankMemoryCharDB.events = {}
GMF.ChatCombat.attackers = {}
GMF.ChatCombat.damaged = {}
WOW.units = {}
-- readable sighting on nameplate1 (remembers identity under the GUID)
WOW.units["nameplate1"] = { name = "Kill Target", class = "Druid", race = "Night Elf", faction = "Horde", level = 33, isPlayer = true, guid = "Player-0KK", dead = false }
GMF.EnemyCache.snapshot("nameplate1")
-- at the kill moment the name moved to nameplate2 and is Secret there, and
-- UnitIsPlayer lies (false): GUID prefix + GUID memory must recover it
WOW.units["nameplate1"] = nil
WOW.units["nameplate9"] = { name = { __secret = true }, class = "Druid", race = { __secret = true }, faction = "Horde", level = 33, isPlayer = false, guid = "Player-0KK", dead = true }
GMF.UnitEvents.onUnitHealth("nameplate9", GMF.now())
local k9 = GMF.Store.events()[#GMF.Store.events()]
eq(k9.type, "kill", "kill recorded despite UnitIsPlayer=false (GUID fallback)")
eq(k9.name, "Kill Target", "kill name recovered from the GUID identity memory")
eq(k9.class, "Druid", "kill class from the GUID identity memory")
eq(k9.level, 33, "kill level from the GUID identity memory")

-- v0.2.8: /gmf path prints where the SavedVariables files live (realm+char)
WOW.chat = {}
GMF.Slash.handle("path")
local sawPath = false
for _, m in ipairs(WOW.chat) do
  local s = tostring(m)
  if s:find("SavedVariables\\GankMemoryForever.lua", 1, true) and s:find("ForeverRealm", 1, true) and s:find("Testplayer", 1, true) then
    sawPath = true
  end
end
ok(sawPath, "/gmf path prints the SavedVariables paths with realm and character")
-- and the file-export message reminds about /reload
WOW.chat = {}
GMF.Slash.handle("export file")
local sawReload = false
for _, m in ipairs(WOW.chat) do
  if tostring(m):find("/reload", 1, true) then sawReload = true end
end
ok(sawReload, "/gmf export file reminds to /reload so the file hits disk")

-- resolveHonorVictim: the ordered fallback chain as one function — chat-damaged
-- victim first, then dead hostile on a token, then last core-unit sighting
GMF.ChatCombat.damaged = {}
GMF.UnitEvents.hostileSightings = {}
WOW.units = {} -- no unit tokens: only the chat/sighting evidence remains
eq(GMF.ChatCombat.resolveHonorVictim(), nil, "no evidence at all -> nil victim")
GMF.UnitEvents.hostileSightings["Sighted Rogue"] = GMF.now()
eq(GMF.ChatCombat.resolveHonorVictim(), "Sighted Rogue", "last sighting is the fallback victim")
WOW.units.nameplate1 = { name = "Brother Nutz", isPlayer = true, faction = "Horde", guid = "Player-5150", attackPlayer = true, dead = true }
eq(GMF.ChatCombat.resolveHonorVictim(), "Brother Nutz", "dead hostile on a token beats the sighting")
GMF.ChatCombat.damaged["Benten Net"] = GMF.now()
eq(GMF.ChatCombat.resolveHonorVictim(), "Benten Net", "last damaged enemy wins over both")
WOW.units = {}
GMF.ChatCombat.damaged = {}
