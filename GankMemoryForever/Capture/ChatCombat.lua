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
GMF.ChatCombat = { attackers = {}, damaged = {}, stats = { msgs = 0, attackers = 0, victims = 0, deaths = 0 } }

-- strip WoW text formatting so the anchored patterns see plain text: combat
-- log lines often wrap the player name in a hyperlink (|H...|hName|h) and
-- carry color codes (|cAARRGGBB ... |r)
local function cleanChatText(text)
  if type(text) ~= "string" then return text end
  text = text:gsub("|H.-|h(.-)|h", "%1") -- unwrap links, keep the visible text
  text = text:gsub("|H.-|h", "")
  text = text:gsub("|c%x%x%x%x%x%x%x%x", "")
  text = text:gsub("|r", "")
  return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end
GMF.ChatCombat.cleanChatText = cleanChatText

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
  local isNew = map[name] == nil
  map[name] = t or GMF.now()
  -- on Forever, chat (the AddMessage hook) is the only name source for enemies
  -- without a unit token: ask /who at first sighting (world, rate-limited) so
  -- the kill/death event that follows already carries class/race/level
  if isNew and GMF.EnemyCache and GMF.EnemyCache.requestWho
     and GMF.Recorder and GMF.Recorder.context and GMF.Recorder.context() == "world" then
    GMF.EnemyCache.requestWho(name)
  end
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
      or msg:match("^Your .- [Dd]amaged (.+) %d")
      or msg:match("^(.+) suffers %d+ .- from [Yy]our")
end

-- resolve a "<name> <spell...>" candidate parsed from a combat message to a
-- real pseudo: prefer the longest known enemy name that prefixes the candidate
-- (names seen on unit tokens or in earlier chat, so the spell word is never
-- kept), else strip a trailing "Melee" and take the first two words (Forever
-- pseudos are at most two words, e.g. "Quatre Fromag")
local function resolveAttackerName(cand)
  if type(cand) ~= "string" or cand == "" then return nil end
  cand = cand:gsub("%s+$", ""):gsub(" Melee$", "")
  local best, bestLen = nil, 0
  local function check(n)
    if type(n) == "string" and #n > bestLen
       and (cand == n or cand:sub(1, #n + 1) == n .. " ") then
      best, bestLen = n, #n
    end
  end
  if GMF.EnemyCache then
    if GMF.EnemyCache.entries then
      for n in pairs(GMF.EnemyCache.entries) do check(n) end
    end
    if GMF.EnemyCache.unitNames then
      for _, n in pairs(GMF.EnemyCache.unitNames) do check(n) end
    end
  end
  for n in pairs(GMF.ChatCombat.attackers) do check(n) end
  for n in pairs(GMF.ChatCombat.damaged) do check(n) end
  if best then return best end
  return cand:match("^(%S+%s+%S+)") or cand
end

-- fallback when the sender arg is missing/secret. Possessive forms are
-- unambiguous ("Tror Racha's Aimed Shot hits you ...", "You suffer N ... from
-- X's Y."); the Forever combat-log format is "<Name> <Spell|Melee> hit You N
-- School." / "<Name> <Spell> damaged You N School." (optionally "(Critical)"),
-- where the name is resolved against known enemies so the spell word is dropped
local function parseIncomingAttacker(msg)
  if type(msg) ~= "string" then return nil end
  local poss = msg:match("^([^']+)'s .-[Hh]its? [Yy]ou")
      or msg:match("^([^']+)'s .-[Cc]rits? [Yy]ou")
      or msg:match("^([^']+)'s .-[Dd]amaged [Yy]ou")
      or msg:match("^You [Ss]uffers? %d+ .- from ([^']+)'s .-%.$")
  if poss then return poss end
  local cand = msg:match("^(.+) [Hh]its? [Yy]ou")
      or msg:match("^(.+) [Cc]rits? [Yy]ou")
      or msg:match("^(.+) [Dd]amaged [Yy]ou")
  return resolveAttackerName(cand)
end

function GMF.ChatCombat.onChat(event, msg, sender)
  if GMF.isSecret(msg) then msg = nil else msg = cleanChatText(msg) end
  if INCOMING[event] then
    touch(GMF.ChatCombat.attackers, GMF.safeName(sender) or parseIncomingAttacker(msg))
  elseif OUTGOING[event] then
    touch(GMF.ChatCombat.damaged, parseOutgoingTarget(msg))
  elseif event == "CHAT_MSG_COMBAT_HONOR_GAIN" then
    GMF.ChatCombat.onHonor()
  end
end

-- entry point for chat TEXT observed via the chat-frame AddMessage hook: on the
-- Forever client the CHAT_MSG_* events are "unknown event" (RegisterEvent
-- refuses them, see /gmf status), but the messages still reach the client's own
-- chat tabs, so they are classified here by content -- incoming damage names
-- the attacker, outgoing damage names the victim, an honor award is a kill
function GMF.ChatCombat.onChatText(text)
  if type(text) ~= "string" or GMF.isSecret(text) then return end
  local st = GMF.ChatCombat.stats
  st.msgs = (st.msgs or 0) + 1
  text = cleanChatText(text)
  -- "[You died.]" in the combat log: belt-and-braces death detection in case
  -- PLAYER_DEAD is ever refused (guarded against double-record)
  if text:match("[Yy]ou [Dd]ied%.?%]?$") then
    st.deaths = (st.deaths or 0) + 1
    if GMF.UnitEvents and GMF.UnitEvents.onPlayerDead then GMF.UnitEvents.onPlayerDead() end
    return
  end
  local atk = parseIncomingAttacker(text)
  if atk then
    st.attackers = (st.attackers or 0) + 1
    touch(GMF.ChatCombat.attackers, atk)
    return
  end
  local vic = parseOutgoingTarget(text)
  if vic then
    st.victims = (st.victims or 0) + 1
    touch(GMF.ChatCombat.damaged, vic)
    return
  end
  if text:match("^You have been awarded %d+ honor") then GMF.ChatCombat.onHonor() end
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

-- attacker evidence from unit events (UNIT_TARGET: a hostile player targeting
-- us), not only from combat chat messages
function GMF.ChatCombat.addAttacker(name, t)
  touch(GMF.ChatCombat.attackers, name, t)
end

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
