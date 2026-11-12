-- ChatCombat.lua — PvP combat awareness from combat chat messages (the
-- combat log itself is Blizzard-UI-only on the Forever client): tracks who
-- damaged us / whom we damaged, attributes deaths, honor-gain kill fallback.
-- PvP combat awareness from chat messages.
-- The combat log EVENT is Blizzard-UI-only on the Forever client, but the
-- combat CHAT MESSAGES still reach addons through CHAT_MSG_* events. They tell
-- us which enemy player damaged us (sender name in arg 2) and which enemy we
-- damaged (parsed from the message text), and honor gains signal PvP kills.
-- Used for: killer attribution on deaths, a kill fallback when the victim's
-- nameplate is gone (honor gain), and name enrichment when UnitName is secret.
GMF.ChatCombat = { attackers = {}, damaged = {} }

local ATTACKER_WINDOW = 30 -- a death is attributed to attackers within this window
local DAMAGE_WINDOW = 10   -- honor-gain kill fallback looks back this far
local PRUNE_AFTER = 300

-- incoming damage from enemy players: arg2 carries the attacker's name
local INCOMING = {
  CHAT_MSG_COMBAT_HOSTILEPLAYER_HIT = true,
  CHAT_MSG_SPELL_HOSTILEPLAYER_DAMAGE = true,
  CHAT_MSG_SPELL_PERIODIC_HOSTILEPLAYER_DAMAGE = true,
}
-- outgoing damage by the player: the victim is parsed from the message text
local OUTGOING = {
  CHAT_MSG_COMBAT_SELF_HIT = true,
  CHAT_MSG_SPELL_SELF_DAMAGE = true,
  CHAT_MSG_SPELL_PERIODIC_SELF_DAMAGE = true,
}

local function touch(map, name, t)
  name = GMF.safeName(name)
  if not name or name == "" then return end
  local me = GMF.safeName(UnitName and UnitName("player"))
  if me and name == me then return end
  map[name] = t or GMF.now()
end

-- enUS combat text, tolerant about "hit/hits" and "for N"/"N Type" styles
local function parseOutgoingTarget(msg)
  if type(msg) ~= "string" then return nil end
  return msg:match("^You [Hh]its? (.+) for")
      or msg:match("^You [Hh]its? (.+) %d")
      or msg:match("^You [Cc]rits? (.+) for")
      or msg:match("^Your .- [Hh]its? (.+) for")
      or msg:match("^Your .- [Hh]its? (.+) %d")
      or msg:match("^Your .- [Cc]rits? (.+) for")
      or msg:match("^(.+) suffers %d+ .- from [Yy]our")
end

-- fallback when the sender arg is missing/secret: "Tror Racha's Aimed Shot
-- hits you ..." / "Tror Racha hits you ..." / "You suffer N ... from X's Y."
local function parseIncomingAttacker(msg)
  if type(msg) ~= "string" then return nil end
  return msg:match("^([^']+)'s .-[Hh]its? [Yy]ou")
      or msg:match("^([^']+)'s .-[Cc]rits? [Yy]ou")
      or msg:match("^(.-) [Hh]its? [Yy]ou")
      or msg:match("^(.-) [Cc]rits? [Yy]ou")
      or msg:match("^You [Ss]uffers? %d+ .- from ([^']+)'s .-%.$")
end

function GMF.ChatCombat.onChat(event, msg, sender)
  if GMF.isSecret(msg) then msg = nil end
  if INCOMING[event] then
    touch(GMF.ChatCombat.attackers, GMF.safeName(sender) or parseIncomingAttacker(msg))
  elseif OUTGOING[event] then
    touch(GMF.ChatCombat.damaged, parseOutgoingTarget(msg))
  elseif event == "CHAT_MSG_COMBAT_HONOR_GAIN" then
    GMF.ChatCombat.onHonor()
  end
end

local function latest(map, within)
  local best, bt = nil, -math.huge
  local now = GMF.now()
  for name, t in pairs(map) do
    if now - t <= (within or ATTACKER_WINDOW) and t > bt then best, bt = name, t end
  end
  return best
end

function GMF.ChatCombat.lastAttacker(within) return latest(GMF.ChatCombat.attackers, within) end
function GMF.ChatCombat.lastDamaged(within) return latest(GMF.ChatCombat.damaged, within) end

function GMF.ChatCombat.attackersWithin(within)
  local out, now = {}, GMF.now()
  for name, t in pairs(GMF.ChatCombat.attackers) do
    if now - t <= (within or ATTACKER_WINDOW) then out[#out + 1] = name end
  end
  return out
end

-- an honor gain means a PvP kill happened; if no kill was captured moments ago
-- (victim had no nameplate / was not targeted), record it now, attributed to
-- the enemy we damaged most recently
function GMF.ChatCombat.onHonor(t)
  t = t or GMF.now()
  local evs = GMF.Store.events()
  local last = evs[#evs]
  if last and last.type == "kill" and t - last.t <= 3 then return end
  GMF.recordEvent({ type = "kill", name = GMF.ChatCombat.lastDamaged(DAMAGE_WINDOW) or "", t = t })
end

function GMF.ChatCombat.prune()
  local now = GMF.now()
  for name, t in pairs(GMF.ChatCombat.attackers) do
    if now - t > PRUNE_AFTER then GMF.ChatCombat.attackers[name] = nil end
  end
  for name, t in pairs(GMF.ChatCombat.damaged) do
    if now - t > PRUNE_AFTER then GMF.ChatCombat.damaged[name] = nil end
  end
end
