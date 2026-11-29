-- test_nemesis_share.lua — sharing the nemesis LIST (not just sightings) to
-- guild/party over addon comms: the UI "Share nemeses" button / /gmf nemesis
-- share queue one N\tname\tdeaths\tkills\tlastZone message per nemesis per
-- channel; the throttled pump delivers them; receivers trust-check the sender,
-- print a chat line, and raise their own alert when the named player is a
-- nemesis for them too.
dofile("tests/wow_stub.lua")
WOW.reset()
WOW.loadAddon()

eq(WOW.prefixes["GMFOREVER"], true, "addon message prefix registered at init")

-- Ganker x3 deaths, Poker x2 -> both nemeses at the default threshold 2
GMF.Recorder.record({ type = "death", name = "Ganker", killer = "Ganker", hitters = { "Ganker" }, t = 100 })
GMF.Recorder.record({ type = "death", name = "Ganker", killer = "Ganker", hitters = { "Ganker" }, t = 200 })
GMF.Recorder.record({ type = "death", name = "Ganker", killer = "Ganker", hitters = { "Ganker" }, t = 300 })
GMF.Recorder.record({ type = "death", name = "Poker", killer = "Poker", hitters = { "Poker" }, t = 400 })
GMF.Recorder.record({ type = "death", name = "Poker", killer = "Poker", hitters = { "Poker" }, t = 500 })
eq(#GMF.Nemesis.list(10), 2, "two nemeses at threshold 2")

-- no guild / no group -> cannot share
local n, info = GMF.Comms.sendNemesisList(10)
eq(n, nil, "no send without a channel")
eq(info, "nochannel", "reason is nochannel")
eq(#GMF.Comms.queue, 0, "nothing queued without a channel")

-- guild + party -> one N message per nemesis per channel
WOW.inGuild, WOW.inGroup = true, true
n, info = GMF.Comms.sendNemesisList(10)
eq(n, 2, "two nemeses queued per channel")
eq(info, "GUILD+PARTY", "channel list reported")
eq(#GMF.Comms.queue, 4, "one message per nemesis per channel")
local m = GMF.Comms.queue[1][1]
ok(m:sub(1, 2) == "N\t", "nemesis-list message type N")
local f = {}
for part in (m .. "\t"):gmatch("(.-)\t") do f[#f + 1] = part end
eq(f[2], "Ganker", "nemeses sorted by deaths desc: Ganker first")
eq(tonumber(f[3]), 3, "carries the deaths-on-sender count")
eq(tonumber(f[4]), 0, "carries the kills-by-sender count")
eq(f[5], "Stranglethorn Vale", "carries the last zone")
ok(#m <= 255, "message within the 255-byte addon cap")
eq(GMF.Comms.queue[1][2], "GUILD", "first channel is GUILD")
eq(GMF.Comms.queue[2][2], "PARTY", "second channel is PARTY")
ok(GMF.Comms.queue[3][1]:find("Poker", 1, true) ~= nil, "second nemesis is Poker")

-- limit respected
GMF.Comms.queue = {}
eq(GMF.Comms.sendNemesisList(1), 1, "limit caps the shared list")
eq(#GMF.Comms.queue, 2, "one nemesis x two channels")

-- the throttled pump delivers the queued N messages
GMF.Comms.queue = {}
GMF.Comms.sendNemesisList(10)
GMF.Comms.pump()
eq(#WOW.sentMessages, 1, "pump sent one message")
ok(WOW.sentMessages[1].msg:sub(1, 2) == "N\t", "sent message is a nemesis-list entry")
eq(WOW.sentMessages[1].prefix, "GMFOREVER", "sent on the GMFOREVER prefix")
GMF.Comms.pump() GMF.Comms.pump() GMF.Comms.pump()
eq(#WOW.sentMessages, 4, "all queued nemesis messages sent")
eq(GMF.Comms.sent, 4, "sent counter")

-- unregistered prefix -> inert
GMF.Comms.registered = false
GMF.Comms.queue = {}
n, info = GMF.Comms.sendNemesisList(10)
eq(n, nil, "unregistered comms: no send")
eq(info, "unregistered", "reason is unregistered")
eq(#GMF.Comms.queue, 0, "nothing queued when unregistered")
GMF.Comms.registered = true

-- empty ledger -> zero nemeses, channels still reported, nothing queued
GMF.Store.reset()
n, info = GMF.Comms.sendNemesisList(10)
eq(n, 0, "empty ledger shares zero nemeses")
eq(info, "GUILD+PARTY", "channels still reported for an empty list")
eq(#GMF.Comms.queue, 0, "nothing queued for an empty list")
-- rebuild one nemesis for the receive tests below
GMF.Recorder.record({ type = "death", name = "Ganker", killer = "Ganker", hitters = { "Ganker" }, t = 100 })
GMF.Recorder.record({ type = "death", name = "Ganker", killer = "Ganker", hitters = { "Ganker" }, t = 200 })

-- receive: trusted guild member shares a nemesis-list entry
WOW.guildMembers = { "Buddy" }
GMF.Nemesis.lastAlert = {}
local before = #WOW.chat
GMF.Comms.onMessage("GMFOREVER", "N\tGanker\t5\t1\tStranglethorn Vale", "GUILD", "Buddy")
eq(GMF.Comms.received, 1, "trusted N message accepted")
ok(#WOW.chat > before and WOW.chat[#WOW.chat]:find("Buddy", 1, true) ~= nil
  and WOW.chat[#WOW.chat]:find("Ganker", 1, true) ~= nil,
  "shared nemesis printed to chat with author and name")
ok(#WOW.raidNotices >= 1 and WOW.raidNotices[#WOW.raidNotices]:find("Buddy", 1, true) ~= nil,
  "a shared player who is also OUR nemesis raises our own alert naming the author")

-- untrusted sender / wrong prefix / unknown type / secret payload: all ignored
GMF.Comms.onMessage("GMFOREVER", "N\tGanker\t5\t1\tSTV", "GUILD", "Stranger")
eq(GMF.Comms.received, 1, "stranger N rejected (not guild/party)")
GMF.Comms.onMessage("OTHER", "N\tGanker\t5\t1\tSTV", "GUILD", "Buddy")
eq(GMF.Comms.received, 1, "wrong prefix ignored")
GMF.Comms.onMessage("GMFOREVER", "X\tGanker\t5\t1\tSTV", "GUILD", "Buddy")
eq(GMF.Comms.received, 1, "unknown message type ignored")
GMF.Comms.onMessage("GMFOREVER", { __secret = true }, "GUILD", "Buddy")
eq(GMF.Comms.received, 1, "secret payload ignored")

-- wiring through the real event frame
WOW.partyMembers = { Buddy = true }
GMF.Events.frame:Fire("CHAT_MSG_ADDON", "GMFOREVER", "N\tPoker\t2\t0\tSTV", "PARTY", "Buddy")
eq(GMF.Comms.received, 2, "CHAT_MSG_ADDON event wired to Comms.onMessage for N too")

-- /gmf nemesis share [n]: slash parity with the UI button
GMF.Comms.queue = {}
local bc = #WOW.chat
SlashCmdList.GMF("nemesis share")
eq(#GMF.Comms.queue, 2, "/gmf nemesis share queues one N per nemesis per channel")
ok(#WOW.chat > bc and WOW.chat[#WOW.chat]:find("nemesis", 1, true) ~= nil,
  "share result printed to chat")
GMF.Comms.queue = {}
SlashCmdList.GMF("nemesis share 1")
eq(#GMF.Comms.queue, 2, "/gmf nemesis share 1 -> 1 nemesis x 2 channels")

-- plain /gmf nemesis still prints the list to chat (regression)
local bc2 = #WOW.chat
SlashCmdList.GMF("nemesis")
ok(#WOW.chat > bc2 and WOW.chat[#WOW.chat]:find("Ganker", 1, true) ~= nil,
  "/gmf nemesis still prints the nemesis list")

-- the UI handler behind the "Share nemeses" button
GMF.Comms.queue = {}
local bc3 = #WOW.chat
GMF.UI.shareNemeses(10)
eq(#GMF.Comms.queue, 2, "GMF.UI.shareNemeses queues the list")
ok(#WOW.chat > bc3, "GMF.UI.shareNemeses reports to chat")

-- not in guild/group: nothing queued, chat explains why
WOW.inGuild, WOW.inGroup = false, false
GMF.Comms.queue = {}
local bc4 = #WOW.chat
GMF.UI.shareNemeses(10)
eq(#GMF.Comms.queue, 0, "no queue without guild/party")
ok(#WOW.chat > bc4 and WOW.chat[#WOW.chat]:find("Cannot share", 1, true) ~= nil,
  "chat explains the missing channel")

-- the full window render path with the Share nemeses button runs clean
GMF.UI.set({ visible = true, tab = "players" })
GMF.UI.set({ tab = "kills" })
GMF.UI.set({ tab = "export" })
GMF.UI.set({ tab = "debug" })
GMF.UI.set({ tab = "overview" })
ok(true, "window render with the Share nemeses button runs without errors")
