-- test_comms.lua — phase 7: opt-in nemesis-sighting sharing over addon comms.
-- S	name	deathsOnSender	killsBySender	zone	map	x	y messages, throttled
-- queue, trusted-sender check (guild/party only), receive -> chat line + own
-- nemesis alert, CHAT_MSG_ADDON wiring, 255-byte UTF-8-safe cap.
dofile("tests/wow_stub.lua")
WOW.reset()
WOW.loadAddon()

-- two deaths on Ganker -> nemesis; comms prefix registered at init
eq(WOW.prefixes["GMFOREVER"], true, "addon message prefix registered at init")
eq(#WOW.tickers, 1, "comms pump ticker scheduled")
GMF.Recorder.record({ type = "death", name = "Ganker", killer = "Ganker", hitters = { "Ganker" }, t = 100 })
GMF.Recorder.record({ type = "death", name = "Ganker", killer = "Ganker", hitters = { "Ganker" }, t = 200 })
ok(GMF.Nemesis.isNemesis("Ganker"), "Ganker is a nemesis")

-- sharing off by default: nothing queued
eq(GMF.Store.settings().shareSightings, false, "sharing off by default")
GMF.Comms.sendSighting("Ganker")
eq(#GMF.Comms.queue, 0, "no sighting queued while sharing is off")

-- enable sharing + guild/group membership -> one sighting per channel
SlashCmdList.GMF("share on")
eq(GMF.Store.settings().shareSightings, true, "share on stored")
WOW.inGuild, WOW.inGroup = true, true
WOW.units.nameplate1 = { name = "Ganker", isPlayer = true, faction = "Horde", guid = "Player-9999", attackPlayer = true }
GMF.Nemesis.lastAlert = {}
GMF.Nemesis.checkUnit("nameplate1", "nameplate") -- alerts AND shares the sighting
eq(#GMF.Comms.queue, 2, "sighting queued for GUILD and PARTY")
local m = GMF.Comms.queue[1][1]
ok(m:sub(1, 2) == "S\t", "sighting message type S")
local f = {}
for part in (m .. "\t"):gmatch("(.-)\t") do f[#f + 1] = part end
eq(f[2], "Ganker", "sighting carries the nemesis name")
eq(tonumber(f[3]), 2, "sighting carries the deaths-on-sender count")
eq(f[5], "Stranglethorn Vale", "sighting carries the zone")
ok(#m <= 255, "sighting message within the 255-byte addon message cap")

-- pump sends queued messages; throttle result keeps the message queued
GMF.Comms.pump()
eq(#WOW.sentMessages, 1, "pump sent one message")
eq(#GMF.Comms.queue, 1, "one message left in queue")
eq(WOW.sentMessages[1].channel, "GUILD", "first channel is GUILD")
local savedSend = C_ChatInfo.SendAddonMessage
C_ChatInfo.SendAddonMessage = function() return 3 end -- throttled
GMF.Comms.pump()
eq(#WOW.sentMessages, 1, "throttled send is retried, not sent")
eq(#GMF.Comms.queue, 1, "throttled message stays queued")
C_ChatInfo.SendAddonMessage = savedSend
GMF.Comms.pump()
eq(#WOW.sentMessages, 2, "retry after throttle succeeds")
eq(#GMF.Comms.queue, 0, "queue drained")
eq(GMF.Comms.sent, 2, "sent counter")

-- receiving: trusted guild member -> chat line + own nemesis alert
-- (clear the throttle first: the checkUnit alert above already fired for Ganker)
GMF.Nemesis.lastAlert = {}
WOW.guildMembers = { "Buddy" }
local before = #WOW.chat
GMF.Comms.onMessage("GMFOREVER", "S\tGanker\t2\t0\tStranglethorn Vale\t1\t0.3500\t0.7200", "GUILD", "Buddy")
eq(GMF.Comms.received, 1, "trusted sighting accepted")
ok(#WOW.chat > before and WOW.chat[#WOW.chat]:find("Buddy", 1, true) ~= nil
  and WOW.chat[#WOW.chat]:find("Ganker", 1, true) ~= nil, "sighting printed to chat with author and name")
eq(#WOW.raidNotices, 2, "shared nemesis also raises our own raid alert") -- 1 from checkUnit + 1 shared
ok(WOW.raidNotices[#WOW.raidNotices]:find("Buddy", 1, true) ~= nil, "alert names the reporting player")

-- untrusted sender, wrong prefix, secret payload: all ignored
GMF.Comms.onMessage("GMFOREVER", "S\tGanker\t2\t0\tSTV", "GUILD", "Stranger")
eq(GMF.Comms.received, 1, "stranger sighting rejected (not guild/party)")
GMF.Comms.onMessage("OTHER", "S\tGanker\t2\t0\tSTV", "GUILD", "Buddy")
eq(GMF.Comms.received, 1, "wrong prefix ignored")
GMF.Comms.onMessage("GMFOREVER", { __secret = true }, "GUILD", "Buddy")
eq(GMF.Comms.received, 1, "secret payload ignored")

-- wiring: CHAT_MSG_ADDON through the real event frame
WOW.partyMembers = { Buddy = true }
GMF.Events.frame:Fire("CHAT_MSG_ADDON", "GMFOREVER", "S\tGanker\t2\t0\tSTV", "PARTY", "Buddy")
eq(GMF.Comms.received, 2, "CHAT_MSG_ADDON event wired to Comms.onMessage")

-- UTF-8 safe 255-byte cut: never splits a multi-byte character
local s = string.rep("é", 200) -- 2 bytes each in UTF-8
local c = GMF.Comms.cut(s, 255)
ok(#c <= 255, "cut respects the byte cap")
ok(#c % 2 == 0, "cut never splits a 2-byte UTF-8 char (even byte count for é)")

-- share off again stops queueing
SlashCmdList.GMF("share off")
GMF.Comms.sendSighting("Ganker")
eq(#GMF.Comms.queue, 0, "no sighting queued after share off")

-- comms queue machine: explicit status transitions, set only in init()/pump()
GMF.Comms.status = "idle"
SlashCmdList.GMF("share on")
GMF.Comms.sendSighting("Ganker")
ok(#GMF.Comms.queue > 0, "sighting queued")
GMF.Comms.pump()
eq(GMF.Comms.status, "sending", "successful pump is sending")
local savedSend2 = C_ChatInfo.SendAddonMessage
C_ChatInfo.SendAddonMessage = function() return 3 end -- throttled
GMF.Comms.pump()
eq(GMF.Comms.status, "throttled", "throttled pump keeps the head message queued for retry")
C_ChatInfo.SendAddonMessage = savedSend2
GMF.Comms.pump()
eq(GMF.Comms.status, "sending", "retry after throttle sends")
GMF.Comms.pump() -- queue drained by the previous pump
eq(GMF.Comms.status, "idle", "empty queue at pump is idle")
-- refused prefix registration -> unregistered gate (sticky)
local savedReg = C_ChatInfo.RegisterAddonMessagePrefix
C_ChatInfo.RegisterAddonMessagePrefix = function() error("refused on this client") end
GMF.Comms.init()
eq(GMF.Comms.registered, false, "refused prefix -> not registered")
eq(GMF.Comms.status, "unregistered", "refused prefix -> status unregistered")
C_ChatInfo.RegisterAddonMessagePrefix = savedReg
GMF.Comms.registered = true
GMF.Comms.status = "idle"
-- SendAddonMessage missing -> unavailable, queue drained, stays sticky
GMF.Comms.sendSighting("Ganker")
ok(#GMF.Comms.queue > 0, "queued before the API disappears")
local savedSAM = C_ChatInfo.SendAddonMessage
C_ChatInfo.SendAddonMessage = nil
GMF.Comms.pump()
eq(#GMF.Comms.queue, 0, "missing SendAddonMessage drains the queue")
eq(GMF.Comms.status, "unavailable", "missing SendAddonMessage -> unavailable")
GMF.Comms.pump()
eq(GMF.Comms.status, "unavailable", "unavailable is sticky on an empty queue")
C_ChatInfo.SendAddonMessage = savedSAM
SlashCmdList.GMF("share off")
