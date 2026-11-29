-- Comms.lua — opt-in nemesis-sighting sharing with guild/party members who
-- also run GankMemoryForever (differentiated from Deathnote's full list sync:
-- we send compact SIGHTINGS, not whole lists, and there is no manual list).
-- Two message types ride the same throttled queue: S (an automatic sighting,
-- opt-in via shareSightings) and N (one entry of your nemesis LIST, sent on
-- demand by the UI "Share nemeses" button / /gmf nemesis share).
-- When you spot one of YOUR nemeses, a one-line message goes to the guild and
-- the group:  S \t name \t deathsOnSender \t killsBySender \t zone \t map \t x \t y
-- Receivers print it to chat and, when that player is a nemesis for them too,
-- raise their own alert ("spotted by <author>"). Only guild/party members are
-- trusted as senders (strangers cannot write into your chat); received entries
-- are never re-shared. Everything pcall'd: on the Forever client the
-- CHAT_MSG_ADDON registration or SendAddonMessage can be refused, in which
-- case /gmf status shows the comms state and sharing simply stays inert.
GMF.Comms = { PREFIX = "GMFOREVER", queue = {}, sent = 0, received = 0, registered = false, status = "unregistered" }

-- Explicit queue-machine state, updated only in init()/pump() (the ticker):
-- "unregistered" (prefix registration refused: sharing stays inert),
-- "unavailable" (SendAddonMessage missing: the queue is drained),
-- "idle" (queue empty), "queued" (items waiting), "sending" (a message went
-- out on the last pump), "throttled" (last result throttled: the head message
-- stays queued and is retried on the next tick)

local MAX_QUEUE = 50
local THROTTLED = { [3] = true, [8] = true } -- Enum.SendAddonMessageResult throttle codes

-- byte-length cut that never splits a UTF-8 character
local function cut(s, n)
  if #s <= n then return s end
  while n > 0 and s:byte(n + 1) >= 0x80 and s:byte(n + 1) < 0xC0 do n = n - 1 end
  return s:sub(1, n)
end
GMF.Comms.cut = cut

-- strip characters that would break the tab-separated protocol
local function clean(s, n)
  return cut((tostring(s or ""):gsub("[\t|]", "")), n)
end

local function send(msg, channel, target)
  if #GMF.Comms.queue >= MAX_QUEUE then return end -- drop new rather than grow unbounded
  if #msg > 255 then msg = cut(msg, 255) end
  GMF.Comms.queue[#GMF.Comms.queue + 1] = { msg, channel, target }
end

-- one queued message per tick; throttled results are retried on the next tick
function GMF.Comms.pump()
  local m = GMF.Comms.queue[1]
  if not m then
    -- the gate states are sticky: only a live registration moves to idle
    if GMF.Comms.status ~= "unregistered" and GMF.Comms.status ~= "unavailable" then
      GMF.Comms.status = "idle"
    end
    return
  end
  if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then
    GMF.Comms.queue = {}
    GMF.Comms.status = "unavailable"
    return
  end
  local ok, r = pcall(C_ChatInfo.SendAddonMessage, GMF.Comms.PREFIX, m[1], m[2], m[3])
  if not ok then
    table.remove(GMF.Comms.queue, 1) -- hard error: drop, keep the pump alive
    GMF.Comms.status = #GMF.Comms.queue > 0 and "queued" or "idle"
    return
  end
  if THROTTLED[r] then
    GMF.Comms.status = "throttled"
    return
  end
  table.remove(GMF.Comms.queue, 1)
  GMF.Comms.sent = GMF.Comms.sent + 1
  GMF.Comms.status = "sending"
end

local function groupChannel()
  if type(IsInRaid) == "function" and IsInRaid() then return "RAID" end
  if type(IsInGroup) == "function" and IsInGroup() then return "PARTY" end
  return nil
end

-- report a sighting of one of OUR nemeses to guild + group (opt-in setting)
function GMF.Comms.sendSighting(name)
  local s = GMF.Store.settings and GMF.Store.settings() or {}
  if s.shareSightings ~= true then return end
  if not GMF.Comms.registered then return end
  name = GMF.safeName(name)
  if not name or name == "" then return end
  local p = GMF.Nemesis and GMF.Nemesis.entry(name) or nil
  local deaths = p and (p.deaths or 0) or 0 -- times this player killed US
  local kills = p and (p.kills or 0) or 0     -- times we killed them
  local zone = ""
  if type(GetRealZoneText) == "function" then
    local ok, z = pcall(GetRealZoneText)
    if ok and not GMF.isSecret(z) and z then zone = z end
  end
  if zone == "" and type(GetZoneText) == "function" then
    local z = GetZoneText()
    if not GMF.isSecret(z) and z then zone = z end
  end
  local mapID, x, y = "", "", ""
  if C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition then
    local okM, m = pcall(C_Map.GetBestMapForUnit, "player")
    if okM and m and not GMF.isSecret(m) then
      mapID = tostring(m)
      local okP, pos = pcall(C_Map.GetPlayerMapPosition, m, "player")
      if okP and pos and not GMF.isSecret(pos.x) and not GMF.isSecret(pos.y) then
        x = string.format("%.4f", pos.x)
        y = string.format("%.4f", pos.y)
      end
    end
  end
  local msg = table.concat({ "S", clean(name, 40), deaths, kills, clean(zone, 40), mapID, x, y }, "\t")
  if type(IsInGuild) == "function" and IsInGuild() then send(msg, "GUILD") end
  local g = groupChannel()
  if g then send(msg, g) end
end

-- share the whole nemesis list on demand (the UI "Share nemeses" button /
-- /gmf nemesis share): one compact N message per nemesis, queued to guild +
-- group exactly like a sighting.  N\tname\tdeathsOnSender\tkillsBySender\tlastZone
-- Unlike sendSighting this is NOT gated on the shareSightings setting: the
-- button is a manual action, so clicking it is explicit consent for this send.
-- Returns the number of nemeses queued (per channel) + a channel list, or
-- nil + "unregistered"/"nochannel" when the send cannot happen.
function GMF.Comms.sendNemesisList(limit)
  if not GMF.Comms.registered then return nil, "unregistered" end
  local list = GMF.Nemesis and GMF.Nemesis.list(limit) or {}
  local channels = {}
  if type(IsInGuild) == "function" and IsInGuild() then channels[#channels + 1] = "GUILD" end
  local g = groupChannel()
  if g then channels[#channels + 1] = g end
  if #channels == 0 then return nil, "nochannel" end
  local chans = table.concat(channels, "+")
  if #list == 0 then return 0, chans end
  for _, p in ipairs(list) do
    local zone = GMF.Nemesis.lastZoneOf and GMF.Nemesis.lastZoneOf(p) or ""
    local msg = table.concat({ "N", clean(p.name, 40), p.deaths or 0, p.kills or 0, clean(zone, 40) }, "\t")
    for _, ch in ipairs(channels) do send(msg, ch) end
  end
  return #list, chans
end

-- only guild and party members may send us sightings (never strangers, never ourselves)
function GMF.Comms.trusted(sender)
  if type(sender) ~= "string" or sender == "" or GMF.isSecret(sender) then return false end
  local amb = type(Ambiguate) == "function" and Ambiguate or function(n) return n end
  local short = amb(sender, "none")
  local me = GMF.safeName(UnitName and UnitName("player"))
  if me and amb(me, "none") == short then return false end
  if type(GetNumGuildMembers) == "function" and type(GetGuildRosterInfo) == "function" then
    local okN, n = pcall(GetNumGuildMembers)
    if okN and type(n) == "number" then
      for i = 1, n do
        local okR, name = pcall(GetGuildRosterInfo, i)
        if okR and name and amb(name, "none") == short then return true end
      end
    end
  end
  if type(UnitInParty) == "function" and UnitInParty(short) then return true end
  if type(UnitInRaid) == "function" and UnitInRaid(short) then return true end
  return false
end

-- CHAT_MSG_ADDON handler: parse a sighting (S) or a shared nemesis-list entry
-- (N), trust-check the sender, print it, and alert when the named player is
-- one of OUR nemeses too. Received entries are never re-shared.
function GMF.Comms.onMessage(prefix, msg, channel, sender)
  if prefix ~= GMF.Comms.PREFIX then return end
  if type(msg) ~= "string" or GMF.isSecret(msg) then return end
  local f = {}
  for part in (msg .. "\t"):gmatch("(.-)\t") do f[#f + 1] = part end
  if f[1] ~= "S" and f[1] ~= "N" then return end
  local name = (f[2] or ""):gsub("[|]", "")
  if name == "" then return end
  if not GMF.Comms.trusted(sender) then return end
  GMF.Comms.received = GMF.Comms.received + 1
  local deaths = tonumber(f[3]) or 0
  if f[1] == "S" then
    local zone = (f[5] and f[5] ~= "") and f[5] or "?"
    local coords = ""
    local cx, cy = tonumber(f[7]), tonumber(f[8])
    if cx and cy then coords = string.format(" %.1f, %.1f", cx * 100, cy * 100) end
    GMF.print(string.format(GMF.L.COMMS_SIGHTING, tostring(sender), name, zone, coords, tostring(sender), deaths))
  else
    local zone = (f[5] and f[5] ~= "") and f[5] or "?"
    GMF.print(string.format(GMF.L.COMMS_NEMESIS, tostring(sender), name, deaths, zone))
  end
  if GMF.Nemesis and GMF.Nemesis.isNemesis(name) then
    GMF.Nemesis.alert(name, "shared", sender)
  end
end

function GMF.Comms.init()
  if C_ChatInfo and type(C_ChatInfo.RegisterAddonMessagePrefix) == "function" then
    local ok = pcall(C_ChatInfo.RegisterAddonMessagePrefix, GMF.Comms.PREFIX)
    GMF.Comms.registered = (ok == true)
    GMF.Comms.status = GMF.Comms.registered and "idle" or "unregistered"
  end
  if C_Timer and type(C_Timer.NewTicker) == "function" then
    pcall(C_Timer.NewTicker, 0.3, GMF.Comms.pump)
  end
end
