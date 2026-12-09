-- ChatCombat.lua — PvP combat awareness from chat text. The combat log EVENT
-- (COMBAT_LOG_EVENT_UNFILTERED) is Blizzard-UI-only on the Forever client and
-- every CHAT_MSG_* registration is refused there, so the working source is
-- the AddMessage hooks on the chat frames (see Core/Events.lua): the combat
-- lines still reach the client's own chat widgets. Parsed here: who damaged
-- us (attackers), whom we damaged (victims), deaths ("You died."), honor gains
-- (kill fallback), and a ring buffer of raw combat-looking lines for /gmf
-- debug. Used for killer attribution on deaths, the honor-gain kill fallback,
-- and /who enrichment of names first seen in chat.
GMF.ChatCombat = { attackers = {}, damaged = {}, stats = { msgs = 0, secret = 0, attackers = 0, victims = 0, deaths = 0, unparsed = 0, frames = {}, framesSecret = {}, lastSecret = 0 }, rawLog = {}, captureAll = false }

-- strip WoW text formatting so the parsers see plain text: combat log lines
-- often wrap the player name in a hyperlink (|H...|hName|h), carry color codes
-- (|cAARRGGBB ... |r), an icon (|T...|t) and/or a leading [HH:MM:SS] timestamp
local function cleanChatText(text)
  if type(text) ~= "string" then return text end
  text = text:gsub("|H.-|h(.-)|h", "%1") -- unwrap links, keep the visible text
  text = text:gsub("|H.-|h", "")
  text = text:gsub("|c%x%x%x%x%x%x%x%x", "")
  text = text:gsub("|r", "")
  text = text:gsub("|T.-|t", "") -- icon textures
  text = text:gsub("^%[%d+:%d+:%d+%]%s*", "") -- leading [HH:MM:SS] timestamp
  text = text:gsub("^%[%d+:%d+%]%s*", "") -- leading [HH:MM] timestamp
  -- the combat log can wrap linked names/spells in square brackets
  -- ("[Levenn Bloodtusk] [Earth Shock] hit You ..."); drop them, then collapse
  -- whitespace so the parsers' single-space assumptions hold ("[You died.]"
  -- becomes "You died.", which the death pattern still matches)
  text = text:gsub("[%[%]]", "")
  text = text:gsub("%s+", " ")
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
  -- pseudos are at most a couple of words: never store a whole sentence that a
  -- parser misread as a name (e.g. a system message)
  local words = 0
  for _ in name:gmatch("%S+") do words = words + 1 end
  if words > 3 or #name > 40 then return end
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
  local vic = msg:match("^You%s+[Hh]its?%s+(.+) for")
      or msg:match("^You%s+[Hh]its?%s+(.+) %d")
      or msg:match("^You%s+[Cc]rits?%s+(.+) for")
      or msg:match("^You%s+[Cc]rits?%s+(.+) %d")
      or msg:match("^Your%s+.-%s+[Hh]its?%s+(.+) for")
      or msg:match("^Your%s+.-%s+[Hh]its?%s+(.+) %d")
      or msg:match("^Your%s+.-%s+[Cc]rits?%s+(.+) for")
      or msg:match("^Your%s+.-%s+[Cc]rits?%s+(.+) %d")
      or msg:match("^Your%s+.-%s+[Dd]amaged%s+(.+) %d")
      or msg:match("^(.+)%s+suffers%s+%d+%s+.-%s+from%s+[Yy]our")
  if vic then return vic end
  -- prefix-tolerant fallback (timestamp/tag before "You"/"Your ..."): locate
  -- the verb anywhere, but only when what precedes it is our own action
  local s = msg:find("%s+[Hh]its?%s+") or msg:find("%s+[Cc]rits?%s+") or msg:find("%s+[Dd]amaged%s+")
  if s then
    local head = msg:sub(1, s - 1)
    if head:find("[Yy]ou") then
      local rest = msg:sub(s)
      vic = rest:match("^%s+[Hh]its?%s+(.+) for")
          or rest:match("^%s+[Hh]its?%s+(.+) %d")
          or rest:match("^%s+[Cc]rits?%s+(.+) for")
          or rest:match("^%s+[Cc]rits?%s+(.+) %d")
          or rest:match("^%s+[Dd]amaged%s+(.+) %d")
    end
  end
  return vic
end

-- resolve a "<name> <spell...>" candidate parsed from a combat message to a
-- real pseudo: prefer the longest known enemy name that prefixes the candidate
-- (names seen on unit tokens or in earlier chat, so the spell word is never
-- kept), else strip a trailing "Melee" and take the first two words (Forever
-- pseudos are at most two words, e.g. "Quatre Fromag")
local function resolveAttackerName(cand)
  if type(cand) ~= "string" or cand == "" then return nil end
  cand = cand:gsub("%s+$", ""):gsub("%s+Melee$", "")
  cand = cand:gsub("^(%[[^%]]*%]%s*)+", "") -- leading timestamp/tag brackets
  cand = cand:gsub("[%[%]]", "") -- any brackets left around linked words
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
  return cand:match("^(%S+%s+%S+)") or cand:match("^(%S+)") or cand
end

-- verbs that make a combat line name the attacker (Lua patterns have no
-- alternation, so each verb is tried in turn)
local IN_VERBS = { "%s+[Hh]its?%s+[Yy]ou", "%s+[Cc]rits?%s+[Yy]ou", "%s+[Dd]amaged%s+[Yy]ou",
  "%s+[Mm]issed%s+[Yy]ou", "%s+[Dd]odged%s+[Yy]ou", "%s+[Pp]arried%s+[Yy]ou",
  "%s+[Bb]locked%s+[Yy]ou", "%s+[Ee]vaded%s+[Yy]ou" }

-- fallback when the sender arg is missing/secret. Possessive forms are
-- unambiguous ("Tror Racha's Aimed Shot hits you ...", "You suffer N ... from
-- X's Y."); the Forever combat-log format is "<Name> <Spell|Melee> hit You N
-- School." / "<Name> <Spell> damaged You N School." (optionally "(Critical)"),
-- where the name is resolved against known enemies so the spell word is dropped
local function parseIncomingAttacker(msg)
  if type(msg) ~= "string" then return nil end
  local poss = msg:match("^([^']+)'s%s+.-%s+[Hh]its?%s+[Yy]ou")
      or msg:match("^([^']+)'s%s+.-%s+[Cc]rits?%s+[Yy]ou")
      or msg:match("^([^']+)'s%s+.-%s+[Dd]amaged%s+[Yy]ou")
      or msg:match("^([^']+)'s%s+.-%s+[Mm]issed%s+[Yy]ou")
      or msg:match("^You%s+[Ss]uffers?%s+%d+%s+.-%s+from%s+([^']+)'s%s+.-%.$")
  if poss then return poss end
  -- a death message names the killer outright (anchored: "You ... slain/killed
  -- by X." — never a random mid-sentence match)
  local slain = msg:match("^[Yy]ou%s+have%s+been%s+slain%s+by%s+([^%.]+)%.?$")
      or msg:match("^[Yy]ou%s+were%s+slain%s+by%s+([^%.]+)%.?$")
      or msg:match("^[Yy]ou%s+have%s+been%s+killed%s+by%s+([^%.]+)%.?$")
      or msg:match("^[Yy]ou%s+were%s+killed%s+by%s+([^%.]+)%.?$")
  if slain then return resolveAttackerName(slain) end
  local cand
  for _, v in ipairs(IN_VERBS) do
    cand = msg:match("^(.+%S)" .. v) -- anchored: name is everything before the verb
    if cand then break end
  end
  if not cand then
    -- prefix-tolerant fallback (a leading timestamp/tag breaks the ^ anchor):
    -- locate the verb anywhere and take what precedes it
    for _, v in ipairs(IN_VERBS) do
      local s = msg:find(v)
      if s then cand = msg:sub(1, s - 1) break end
    end
  end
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
-- ring buffer of the last combat-looking lines seen by the hooks (parsed or
-- not), so /gmf chatlog shows exactly what the client emits when a parse
-- ever misses; raw text is kept pre-sanitization for diagnosis
local RAWLOG_MAX = 100

-- combat-looking = a real combat shape (verb + you, death, kill, honor), so
-- system noise (loot/xp/create/chat/says - many contain "you") stays out of
-- the debug buffer
local COMBATISH = {
  "hit you", "hits you", "hitting you", "damaged you", "damages you",
  "crit you", "crits you", "missed you", "you died", "you killed",
  "slain", "killed by", "honor", "awarded", "you suffer", "dodged", "parried",
  "blocked", "evaded",
}
local function looksCombatish(lower)
  for _, p in ipairs(COMBATISH) do
    if lower:find(p, 1, true) then return true end
  end
  return false
end

-- entry point for chat TEXT observed via a chat-frame AddMessage hook (and the
-- CHAT_MSG_* events where the client still fires them): classify the line
-- (attacker/victim/death/honor), update the attacker/damaged maps, and append
-- combat-looking lines to the rawLog debug buffer. Returns the tag or nil.
function GMF.ChatCombat.onChatText(text, label)
  local st = GMF.ChatCombat.stats
  if GMF.isSecret(text) then
    -- the client hands combat-log text to AddMessage as a Secret value on some
    -- widgets: unreadable, but count it (per frame + a timestamp) so /gmf
    -- status shows the channel is alive and a death during secret activity is
    -- still PvP evidence
    st.secret = (st.secret or 0) + 1
    st.lastSecret = GMF.now()
    if label then
      st.frames[label] = (st.frames[label] or 0) + 1
      st.framesSecret[label] = (st.framesSecret[label] or 0) + 1
    end
    return "secret"
  end
  if type(text) ~= "string" then return nil end
  if label then st.frames[label] = (st.frames[label] or 0) + 1 end
  st.msgs = (st.msgs or 0) + 1
  local raw = text
  text = cleanChatText(text)
  local tag
  -- "[You died.]" / "You have died." in the combat log: belt-and-braces death
  -- detection in case PLAYER_DEAD is ever refused (guarded against doubles)
  if text:match("[Yy]ou%s+[Dd]ied%.?%]?$") or text:match("[Yy]ou%s+[Hh]ave%s+[Dd]ied%.?%]?$") then
    st.deaths = (st.deaths or 0) + 1
    tag = "death"
    if GMF.UnitEvents and GMF.UnitEvents.onPlayerDead then GMF.UnitEvents.onPlayerDead() end
  else
    -- "You killed X." / "You have slain X." names the victim outright: track it
    -- and record the kill now (Store dedupes against the unit-token kill and
    -- merges class/level into it whichever arrives second)
    local killed = text:match("^[Yy]ou%s+killed%s+(.+)%.$")
        or text:match("^[Yy]ou%s+have%s+slain%s+(.+)%.$")
        or text:match("^[Yy]ou%s+slew%s+(.+)%.$")
    if killed then
      killed = killed:gsub("%s+$", "")
      st.victims = (st.victims or 0) + 1
      touch(GMF.ChatCombat.damaged, killed)
      tag = "victim"
      GMF.recordEvent({ type = "kill", name = killed, t = GMF.now() })
    else
      local atk = parseIncomingAttacker(text)
      if atk then
        st.attackers = (st.attackers or 0) + 1
        touch(GMF.ChatCombat.attackers, atk)
        tag = "attacker"
      else
        local vic = parseOutgoingTarget(text)
        if vic then
          st.victims = (st.victims or 0) + 1
          touch(GMF.ChatCombat.damaged, vic)
          tag = "victim"
        elseif text:match("^You%s+have%s+been%s+awarded%s+%d+%s+[Hh]onor")
           or text:match("^You%s+receive%s+currency:.*[Hh]onor") then
          GMF.ChatCombat.onHonor()
          tag = "honor"
        end
      end
    end
  end
  local low = text:lower()
  -- capture-all mode (/gmf debug all on) records every line, so the Debug tab
  -- shows exactly what each hooked widget receives even when nothing parses
  if tag or GMF.ChatCombat.captureAll or looksCombatish(low) then
    if not tag then st.unparsed = (st.unparsed or 0) + 1 end
    local log = GMF.ChatCombat.rawLog
    local cap = GMF.ChatCombat.captureAll and 300 or RAWLOG_MAX
    log[#log + 1] = { label = label or "?", raw = raw, clean = text, tag = tag or "-" }
    while #log > cap do table.remove(log, 1) end
  end
  return tag
end

-- empty the raw capture buffer (/gmf debug clear)
function GMF.ChatCombat.clearLog()
  GMF.ChatCombat.rawLog = {}
end

-- full diagnostic dump (Debug tab + /gmf debug): version, capture counters,
-- per-frame counts, hook/registration state, then every captured raw line
function GMF.ChatCombat.debugText()
  local st = GMF.ChatCombat.stats or {}
  local lines = {
    "GankMemoryForever v" .. tostring(GMF.VERSION),
    string.format("chat hook: %d msgs (%d secret), %d attackers, %d victims, %d 'You died', %d unparsed, captureAll=%s",
      st.msgs or 0, st.secret or 0, st.attackers or 0, st.victims or 0, st.deaths or 0, st.unparsed or 0, tostring(GMF.ChatCombat.captureAll)),
  }
  local frames = {}
  for k, v in pairs(st.frames or {}) do frames[#frames + 1] = tostring(k) .. "=" .. v end
  table.sort(frames)
  if #frames > 0 then lines[#lines + 1] = "chat frames: " .. table.concat(frames, " ") end
  local secFrames = {}
  for k, v in pairs(st.framesSecret or {}) do secFrames[#secFrames + 1] = tostring(k) .. "=" .. v end
  table.sort(secFrames)
  if #secFrames > 0 then lines[#lines + 1] = "secret lines per frame: " .. table.concat(secFrames, " ") end
  local hooks, failed = 0, 0
  if GMF.Events then
    for k in pairs(GMF.Events.registration or {}) do
      if type(k) == "string" and k:match("^hook ") then hooks = hooks + 1 end
    end
    for _, e in ipairs(GMF.Events.regErrors or {}) do
      if not tostring(e):match("^CHAT_MSG_") then failed = failed + 1 end
    end
  end
  lines[#lines + 1] = "hooks active: " .. hooks .. ", non-chat registration failures: " .. failed
  local rst = GMF.Recorder and GMF.Recorder.stats or {}
  lines[#lines + 1] = string.format("events: %d kills, %d deaths seen (%d dropped as non-PvP)",
    rst.kills or 0, rst.deaths or 0, rst.dropped or 0)
  if GMF.UnitEvents then
    lines[#lines + 1] = string.format("death recap: state=%s droppedDeath=%s C_DeathRecap=%s hostileSightings=%d",
      tostring(GMF.UnitEvents.recapState),
      GMF.UnitEvents.droppedDeath and "pending" or "none",
      tostring(C_DeathRecap ~= nil),
      GMF.UnitEvents.countSightings and GMF.UnitEvents.countSightings() or 0)
  end
  lines[#lines + 1] = "--- captured chat lines (oldest first) ---"
  for _, e in ipairs(GMF.ChatCombat.rawLog) do
    lines[#lines + 1] = string.format("[%s] (%s) %s", tostring(e.label), tostring(e.tag), tostring(e.raw))
  end
  if #GMF.ChatCombat.rawLog == 0 then lines[#lines + 1] = "(buffer empty - capture-all is on by default; /gmf debug all off records only combat-looking lines)" end
  return lines
end

-- formatted view of the raw-log ring buffer for /gmf chatlog: the sanitized
-- line the parsers saw, plus the raw pre-sanitization text when it differs
-- (shows the client's actual |c/|H/|T codes and brackets)
function GMF.ChatCombat.chatlog(n)
  n = tonumber(n) or 60
  local log = GMF.ChatCombat.rawLog
  local out = {}
  for i = math.max(1, #log - n + 1), #log do
    local e = log[i]
    local line = string.format("[%s] (%s) %s", tostring(e.label), tostring(e.tag), tostring(e.clean))
    if e.raw and e.raw ~= e.clean then line = line .. "  raw: " .. tostring(e.raw) end
    out[#out + 1] = line
  end
  return out
end

-- most recently touched name in a map within `within` seconds (nil if none)
local function latest(map, within)
  local best, bt = nil, -math.huge
  local now = GMF.now()
  for name, t in pairs(map) do
    if now - t <= (within or ATTACKER_WINDOW) and t > bt then best, bt = name, t end
  end
  return best
end

-- last enemy that damaged us (death killer candidate) / last enemy we damaged
-- (honor-kill victim candidate) within the window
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

-- ordered victim candidates for the honor-gain kill fallback, tried in turn:
-- (1) the enemy we damaged most recently in combat chat, (2) a dead hostile
-- player on a visible unit token right now (reported: honor kill of "brother
-- Nutz" recorded with no name), (3) the last hostile player seen on
-- target/mouseover/focus while alive — the victim's unit token can be gone by
-- honor time (reported: honor kills recorded with no name at all)
local HONOR_VICTIM_SOURCES = {
  function() return GMF.ChatCombat.lastDamaged(DAMAGE_WINDOW) end,
  function()
    if GMF.UnitEvents and GMF.UnitEvents.deadHostilePlayerName then
      return GMF.UnitEvents.deadHostilePlayerName()
    end
    return nil
  end,
  function()
    if GMF.UnitEvents and GMF.UnitEvents.recentHostileName then
      return GMF.UnitEvents.recentHostileName()
    end
    return nil
  end,
}

-- first non-empty honor-victim candidate (nil when every source is empty)
local function resolveHonorVictim()
  for _, src in ipairs(HONOR_VICTIM_SOURCES) do
    local name = src()
    if name and name ~= "" then return name end
  end
  return nil
end
GMF.ChatCombat.resolveHonorVictim = resolveHonorVictim -- exposed for tests

-- an honor gain means a PvP kill happened; if no kill was captured moments ago
-- (victim had no nameplate / was not targeted), record it now, attributed to
-- the resolved victim
function GMF.ChatCombat.onHonor(t)
  t = t or GMF.now()
  local evs = GMF.Store.events()
  local last = evs[#evs]
  if last and last.type == "kill" and t - last.t <= 3 then return end
  GMF.recordEvent({ type = "kill", name = resolveHonorVictim() or "", t = t })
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
