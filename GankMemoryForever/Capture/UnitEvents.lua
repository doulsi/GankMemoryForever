-- UnitEvents.lua — kill/death detection from UNIT_HEALTH unit events on
-- player/target/mouseover/focus/nameplate1..40 plus PLAYER_DEAD (the combat
-- log is unavailable to addons on Forever); transition-guarded per unit.
-- Kill/death capture for the WoW: Forever client.
-- The combat log is not exposed to addons on Forever: registering
-- COMBAT_LOG_EVENT_UNFILTERED is a Blizzard-UI-only action and gets the addon
-- blocked ("...has been blocked from an action only available to the Blizzard
-- UI"). Kills and deaths are therefore detected from UNIT_HEALTH unit events.
--
-- Kills: UNIT_HEALTH is watched on target/mouseover/focus AND on all nameplate
-- tokens (nameplate1..40), so a kill is caught even if the victim was not the
-- current target when they died -- as long as they had a nameplate (any
-- visible enemy). Only the dead/alive transition records, and only hostile
-- players count (PvP only; hostile = UnitCanAttack or enemy faction, since
-- UnitCanAttack can ignore players on the Forever client). The victim pseudo
-- comes from the dying unit token, falling back to the last name remembered
-- for that token (UnitName can return a Secret value at the death moment) and
-- then to the last enemy damaged in combat chat.
-- Deaths: UNIT_HEALTH on "player" plus PLAYER_DEAD, transition-guarded.
-- Attackers: UNIT_TARGET on the same units — a hostile player targeting us is
-- tracked as an attacker and, at the death moment, proves the death is PvP.
GMF.UnitEvents = {}

-- Per-unit dead/alive edge guard (the capture transition machine): one flag
-- per unit token, so repeated UNIT_HEALTH events for the same corpse do not
-- double-count — only the alive->dead edge records an event. PLAYER_DEAD and
-- UNIT_HEALTH on "player" share the "player" key, so the two death events
-- cannot double-record either. Nameplate entries are dropped on
-- NAME_PLATE_UNIT_REMOVED (clearUnit).
local deadGuard = {
  flags = {},
  -- observe one health reading: returns "dead-edge" (alive->dead: record
  -- now), "alive-edge" (dead->alive: guard resets), or "repeat"
  observe = function(self, unit, dead)
    local was = self.flags[unit] == true
    self.flags[unit] = dead
    if dead and not was then return "dead-edge" end
    if not dead and was then return "alive-edge" end
    return "repeat"
  end,
  forget = function(self, unit) self.flags[unit] = nil end,
}
GMF.UnitEvents.deadGuard = deadGuard -- exposed for tests

local function isDead(unit)
  if not UnitIsDeadOrGhost then return false end
  local d = UnitIsDeadOrGhost(unit)
  if GMF.isSecret(d) then return false end
  return d == true
end

-- hostile = a player UnitCanAttack reports as attackable OR an enemy-faction
-- player. UnitCanAttack answers for mobs but can return nil/false/secret for
-- players on the Forever client, so without the faction fallback no PvP player
-- is ever detected (kills missed, deaths lose their PvP evidence). Mobs stay
-- excluded through UnitIsPlayer.
-- player check: UnitIsPlayer can be Secret OR wrongly false for players on
-- this client. Fall back to race (players have one), then the GUID: a readable
-- "Player-" prefix means player, any other readable GUID (Creature-...) means
-- NOT a player. (No class fallback: some NPCs have a class and would be
-- misdetected as players - that recorded mob kills like "Hatefury Trickster")
local function unitIsPlayer(unit)
  if not UnitIsPlayer then return false end
  local p = UnitIsPlayer(unit)
  if GMF.isSecret(p) or p ~= true then
    if UnitRace then
      local r = UnitRace(unit)
      if not GMF.isSecret(r) and r then p = true end
    end
  end
  if (GMF.isSecret(p) or p ~= true) and UnitGUID then
    local g = UnitGUID(unit)
    if type(g) == "string" and not GMF.isSecret(g) then
      p = (g:sub(1, 7) == "Player-") and true or false
    end
  end
  if GMF.isSecret(p) or p ~= true then return false end
  return true
end

local function isHostilePlayer(unit)
  if not unitIsPlayer(unit) then return false end
  if UnitCanAttack then
    local c = UnitCanAttack("player", unit)
    if not GMF.isSecret(c) and c then return true end
  end
  if UnitFactionGroup then
    local myF = UnitFactionGroup("player")
    local f = UnitFactionGroup(unit)
    if not GMF.isSecret(myF) and myF and not GMF.isSecret(f) and f then
      return f ~= myF
    end
  end
  -- last resort: UnitReaction (1-4 = hostile) when faction/can-attack are
  -- unreadable or ignore players on this client
  if type(UnitReaction) == "function" then
    local ok, r = pcall(UnitReaction, unit, "player")
    if ok and not GMF.isSecret(r) and type(r) == "number" and r <= 4 then return true end
  end
  return false
end

-- units whose target we watch, to notice hostile players targeting us even
-- when the combat chat never surfaces their damage (pet/guardian damage,
-- refused chat event registrations, ...)
local TARGET_UNITS = { "target", "mouseover", "focus" }
for i = 1, 40 do TARGET_UNITS[#TARGET_UNITS + 1] = "nameplate" .. i end

-- name of a unit token: live read when readable, else the name remembered
-- from earlier sightings of the same token (nameplate added / targeted /
-- mouseover / UNIT_NAME_UPDATE) — UnitName can return a Secret value at the
-- death moment on the Forever client, which would otherwise blank the
-- kill/death pseudo; bare UnitName read if the cache module is missing
local function unitNameOf(unit)
  if GMF.EnemyCache and GMF.EnemyCache.unitName then return GMF.EnemyCache.unitName(unit) end
  return GMF.safeName(UnitName and UnitName(unit))
end

-- tri-state: true = provably targets the player, false = provably does not,
-- nil = unreadable (Secret UnitTarget and no can-attack proof either way)
local function targetsPlayer(unit)
  if not UnitTarget then return nil end
  local t = UnitTarget(unit)
  if GMF.isSecret(t) then
    -- Secret target: a hostile unit that can attack the player is still
    -- aggression evidence (melee range, opening strike); otherwise unknown
    if UnitCanAttack then
      local c = UnitCanAttack(unit, "player")
      if not GMF.isSecret(c) and c then return true end
      if GMF.isSecret(c) then return nil end
    end
    return nil
  end
  if not t then return false end -- readable "no target": provably not targeting
  if UnitIsUnit then return UnitIsUnit(t, "player") == true end
  return t == "player"
end

-- exposed for the nemesis radar (Core/Nemesis.lua), which reuses the same
-- hostile-player proof chain for its nameplate/target/mouseover checks
GMF.UnitEvents.isHostilePlayerUnit = isHostilePlayer

local function isCoreUnit(u)
  return u == "target" or u == "mouseover" or u == "focus"
end

-- Recent hostile players seen on CORE unit tokens (target/mouseover/focus)
-- while alive: name -> last sighting time. The victim is almost always the
-- target during a fight, but by honor time their token can be gone (target
-- cleared on death, nameplate removed, UnitIsDeadOrGhost Secret...), so the
-- honor-line kill fallback still names the victim from this memory.
-- Nameplates are deliberately excluded here: a nearby hostile nameplate is
-- not necessarily the victim (deadHostilePlayerName covers the dead case).
-- Module-level so tests and /gmf status can inspect/reset it.
GMF.UnitEvents.hostileSightings = {}
GMF.UnitEvents.SIGHTING_WINDOW = 30

local function noteHostileSighting(unit, t)
  if not isCoreUnit(unit) then return end
  if not (UnitExists and UnitExists(unit)) then return end
  if not isHostilePlayer(unit) then return end
  local name = unitNameOf(unit)
  if not name or name == "" then return end
  -- refresh the cache: class/level/race readable now land on the kill event
  -- later via the recorder's stageEnrich
  if GMF.EnemyCache and GMF.EnemyCache.snapshot then GMF.EnemyCache.snapshot(unit) end
  GMF.UnitEvents.hostileSightings[name] = t or GMF.now()
end

-- most recent hostile core-unit sighting within the window (nil if none);
-- entries older than the window are aged out
function GMF.UnitEvents.recentHostileName(window)
  window = window or GMF.UnitEvents.SIGHTING_WINDOW
  local now = GMF.now()
  local best, bestT = nil, -1
  for name, t in pairs(GMF.UnitEvents.hostileSightings) do
    if type(t) ~= "number" or now - t > window then
      GMF.UnitEvents.hostileSightings[name] = nil
    elseif t > bestT then
      best, bestT = name, t
    end
  end
  return best
end

-- ALL hostile players seen on core units within the window (aged out like
-- recentHostileName): the attacker of a one-shot gank is often gone from
-- every unit token by the death moment, but was seen seconds earlier
function GMF.UnitEvents.recentHostileNames(window)
  window = window or GMF.UnitEvents.SIGHTING_WINDOW
  local now = GMF.now()
  local out = {}
  for name, t in pairs(GMF.UnitEvents.hostileSightings) do
    if type(t) ~= "number" or now - t > window then
      GMF.UnitEvents.hostileSightings[name] = nil
    else
      out[#out + 1] = name
    end
  end
  return out
end

-- number of hostile sightings currently inside the window (for /gmf debug)
function GMF.UnitEvents.countSightings()
  local n = 0
  for _ in pairs(GMF.UnitEvents.recentHostileNames()) do n = n + 1 end
  return n
end

-- PLAYER_TARGET_CHANGED / UPDATE_MOUSEOVER_UNIT: note a hostile sighting on
-- the new target/mouseover (some events are refused on Forever, so the
-- UNIT_HEALTH path below notes sightings too)
function GMF.UnitEvents.onPlayerTargetChanged(t) noteHostileSighting("target", t) end
function GMF.UnitEvents.onMouseoverChanged(t) noteHostileSighting("mouseover", t) end

-- UNIT_TARGET: a hostile player targeting us is an attacker
function GMF.UnitEvents.onUnitTarget(unit)
  if unit == nil or GMF.isSecret(unit) then return end
  if unit == "player" then return end
  if not (UnitExists and UnitExists(unit)) then return end
  if not isHostilePlayer(unit) then return end
  noteHostileSighting(unit)
  if targetsPlayer(unit) ~= true then return end -- explicit proof only here
  local name = unitNameOf(unit)
  if not name or name == "" then return end
  if GMF.ChatCombat and GMF.ChatCombat.addAttacker then GMF.ChatCombat.addAttacker(name) end
  if GMF.EnemyCache and GMF.EnemyCache.snapshot then GMF.EnemyCache.snapshot(unit) end
end

-- at the death moment: hostile players still targeting us prove the death is
-- PvP even when no combat-chat attacker was tracked within the window, so a
-- gank by several players is always accounted (all of them go to hitters)
function GMF.UnitEvents.attackersTargetingPlayer()
  local out, seen = {}, {}
  if not (UnitExists and UnitName) then return out end
  for _, u in ipairs(TARGET_UNITS) do
    if UnitExists(u) and isHostilePlayer(u) then
      local tp = targetsPlayer(u)
      -- a hostile player sitting on target/mouseover/focus at the death moment
      -- is weak PvP evidence even when its target is unreadable (Secret
      -- UnitTarget); nameplates need explicit targeting proof
      if tp == true or (tp == nil and isCoreUnit(u)) then
        -- refresh the cache with the death-time identity: a value Secret at
        -- sighting time may be readable now, and stageEnrich then puts it on
        -- the death event
        if GMF.EnemyCache and GMF.EnemyCache.snapshot then GMF.EnemyCache.snapshot(u) end
        local name = unitNameOf(u)
        if name and name ~= "" and not seen[name] then
          seen[name] = true
          out[#out + 1] = name
        end
      end
    end
  end
  return out
end

-- last-resort evidence at the death moment: hostile players on visible unit
-- tokens whose targeting is UNREADABLE (Secret UnitTarget). A readable
-- "not targeting you" excludes them; nameplates are in range by definition.
function GMF.UnitEvents.nearbyHostilePlayers(limit)
  local out, seen = {}, {}
  if not (UnitExists and UnitName) then return out end
  limit = limit or 3
  for _, u in ipairs(TARGET_UNITS) do
    if UnitExists(u) and isHostilePlayer(u) and targetsPlayer(u) == nil then
      if GMF.EnemyCache and GMF.EnemyCache.snapshot then GMF.EnemyCache.snapshot(u) end
      local name = unitNameOf(u)
      if name and name ~= "" and not seen[name] then
        seen[name] = true
        out[#out + 1] = name
        if #out >= limit then break end
      end
    end
  end
  return out
end

-- a dead hostile player on any visible unit token right now (used by the
-- honor-gain kill fallback when no victim name was parsed from chat)
function GMF.UnitEvents.deadHostilePlayerName()
  if not (UnitExists and UnitName) then return nil end
  for _, u in ipairs(TARGET_UNITS) do
    if UnitExists(u) and isDead(u) and isHostilePlayer(u) then
      -- refresh the cache with the identity readable right now, so the
      -- recorder's stageEnrich can put class/level/race on the kill event
      -- even when the death-time UNIT_HEALTH snapshot never ran (e.g. the
      -- dead transition was already consumed or hostility only provable now)
      if GMF.EnemyCache and GMF.EnemyCache.snapshot then GMF.EnemyCache.snapshot(u) end
      local name = unitNameOf(u)
      if name and name ~= "" then return name end
    end
  end
  return nil
end

-- combat-log attribution is impossible on Forever, but the combat chat
-- messages tell us who damaged us last; the killer pseudo goes into name so
-- the death row, search, players and export all show who killed us. Class/
-- level/race of the killer are filled from the enemy cache in the recorder.
local scheduleRecap -- forward declaration: recordDeath schedules the recap read

-- ordered evidence sources for the death attribution: (1) combat-chat
-- attackers within the attribution window, (2) hostile players targeting us
-- at the death moment, (3) nearby hostiles with unreadable targeting (weak
-- evidence), (4) hostile players seen on core units within the sighting
-- window (last resort). When a chat attacker is ALSO targeting us at the
-- death moment, they win (current behavior). When the chat attacker is NOT
-- targeting us but other hostiles are, the last targeting player wins instead
-- (in a multi-gank the last chat attacker is often a healer or chip-damage
-- dealer, not the finisher). The death recap (C_DeathRecap) is authoritative
-- and overrides via Store.applyDeathRecap. Returns killer (may be nil) +
-- hitters.
local function resolveDeathAttackers(t)
  local chatKiller = GMF.ChatCombat and GMF.ChatCombat.lastAttacker() or nil
  local hitters = GMF.ChatCombat and GMF.ChatCombat.attackersWithin() or nil
  local targeting = GMF.UnitEvents.attackersTargetingPlayer()
  if #targeting == 0 then
    targeting = GMF.UnitEvents.nearbyHostilePlayers(3)
  end
  local killer = chatKiller
  if #targeting > 0 then
    hitters = hitters or {}
    local seen = {}
    for _, n in ipairs(hitters) do seen[n] = true end
    local chatIsTargeting = false
    for _, n in ipairs(targeting) do
      if not seen[n] then
        seen[n] = true
        hitters[#hitters + 1] = n
      end
      if n == chatKiller then chatIsTargeting = true end
      if GMF.ChatCombat and GMF.ChatCombat.addAttacker then GMF.ChatCombat.addAttacker(n, t) end
    end
    -- if the chat killer is NOT among the targeting players, the last
    -- targeting player is a better finisher candidate
    if chatKiller and not chatIsTargeting then
      killer = targeting[#targeting]
    elseif not killer then
      killer = targeting[#targeting]
    end
  end
  -- last resort, only when there is NO other evidence at all: hostile players
  -- seen on core units within the sighting window (a one-shot ganker is often
  -- gone from every token at the death moment). Never enriches an already
  -- attributed death, so existing attribution is unchanged.
  if not killer and not (hitters and #hitters > 0) then
    local recent = GMF.UnitEvents.recentHostileNames()
    if #recent > 0 then
      hitters = recent
      killer = GMF.UnitEvents.recentHostileName()
    end
  end
  return killer, hitters
end

local function recordDeath(t)
  local killer, hitters = resolveDeathAttackers(t)
  local name = killer or (hitters and hitters[1]) or nil
  local recorded = GMF.recordEvent({ type = "death", name = name, t = t, killer = killer, hitters = hitters })
  -- a world death dropped for lack of hostile-player evidence is remembered
  -- here: the death recap read moments later may still name Player- attackers,
  -- which is the missing PvP evidence (reported: one-shot gank by a priest in
  -- Tanaris with no target/mouseover and no parseable chat line was dropped)
  if recorded then
    GMF.UnitEvents.droppedDeath = nil
  else
    GMF.UnitEvents.droppedDeath = { t = t or GMF.now() }
  end
  scheduleRecap()
end

-- The combat log is closed on Forever, but the client's death recap
-- (C_DeathRecap) lists who hit us: read it (pcall'd, retried a few times with
-- growing delay because the recap populates a moment after the death) and
-- merge the attacker names into the last death event (killer pseudo + hitters
-- + players aggregate) via Store.applyDeathRecap. Only Player- GUIDs count;
-- Secret GUIDs/names are skipped. Everything degrades silently when the API
-- is missing or refuses.
function GMF.UnitEvents.readRecap()
  if not (C_DeathRecap and C_DeathRecap.HasRecapEvents and C_DeathRecap.GetRecapEvents) then return false end
  local ok, has = pcall(C_DeathRecap.HasRecapEvents)
  if not (ok and has) then return false end
  local ok2, events = pcall(C_DeathRecap.GetRecapEvents)
  if not ok2 or type(events) ~= "table" then return false end
  local names, done = {}, {}
  for _, ev in ipairs(events) do
    local guid = ev and ev.sourceGUID
    if type(guid) == "string" and not GMF.isSecret(guid) and guid:sub(1, 7) == "Player-" and not done[guid] then
      done[guid] = true
      local name, class, race
      if type(GetPlayerInfoByGUID) == "function" then
        local ok3, n, c, cf, r = pcall(GetPlayerInfoByGUID, guid)
        if ok3 then name, class, race = n, c, r end
      end
      if GMF.isSecret(name) then name = nil end
      if (not name or name == "") and ev.sourceName then name = GMF.safeName(ev.sourceName) end
      -- last resort: the readable Player- GUID itself is the pseudo — a proven
      -- hostile player must never leave the death row nameless (or the world
      -- death dropped) just because both name sources are Secret on this client
      if not name or name == "" then name = guid end
      if GMF.isSecret(class) then class = nil end
      if GMF.isSecret(race) then race = nil end
      names[#names + 1] = { name = name, class = class, race = race }
      -- also feed the chat attacker map and the enemy cache, so later events
      -- and the nemesis radar know this player
      if GMF.ChatCombat and GMF.ChatCombat.addAttacker then pcall(GMF.ChatCombat.addAttacker, name) end
      if GMF.EnemyCache then
        local e = GMF.EnemyCache.entries[name]
        if not e then e = {} GMF.EnemyCache.entries[name] = e end
        if class and not e.class then e.class = class end
        if race and not e.race then e.race = race end
        e.t = GMF.now()
      end
    end
  end
  if #names > 0 then
    -- the world death this recap belongs to was dropped as non-PvP at death
    -- time (no chat attacker, no unit token): Player- GUIDs in the recap are
    -- hostile-player evidence, so record the death now instead of merging
    -- into a possibly stale earlier death event
    local dropped = GMF.UnitEvents.droppedDeath
    if dropped and GMF.recordEvent and GMF.Recorder and GMF.Recorder.context
       and GMF.Recorder.context() == "world" then
      GMF.UnitEvents.droppedDeath = nil
      local hitters = {}
      for _, n in ipairs(names) do hitters[#hitters + 1] = n.name end
      GMF.recordEvent({ type = "death", name = names[1].name, t = dropped.t,
                        killer = names[1].name, hitters = hitters,
                        class = names[1].class, race = names[1].race })
    elseif GMF.Store and GMF.Store.applyDeathRecap then
      pcall(GMF.Store.applyDeathRecap, names)
    end
  end
  return true
end

-- death-recap retry machine: recapState goes idle -> pending -> done (recap
-- read, or gave up after 4 tries with growing delay: 0.3 s, then 0.5/1.0/1.5 s)
GMF.UnitEvents.recapState = "idle"

scheduleRecap = function()
  if not (C_Timer and C_Timer.After) then return end
  GMF.UnitEvents.recapState = "pending"
  local tries = 0
  local function try()
    tries = tries + 1
    if GMF.UnitEvents.readRecap() or tries >= 4 then
      GMF.UnitEvents.recapState = "done"
    else
      pcall(C_Timer.After, 0.5 * tries, try)
    end
  end
  pcall(C_Timer.After, 0.3, try)
end

-- UNIT_HEALTH handler: on the dead/alive TRANSITION of a watched unit, record
-- a kill (hostile player died on this token) or a death (the player died);
-- repeated health events while dead do not double-count. Alive core units also
-- feed the hostile-sighting memory used by the honor-kill fallback.
function GMF.UnitEvents.onUnitHealth(unit, t)
  if unit == nil or GMF.isSecret(unit) then return end
  t = t or GMF.now()
  local dead = isDead(unit)
  local edge = deadGuard:observe(unit, dead)
  -- alive hostile player on a core unit (usually the victim we are fighting):
  -- note the sighting even when PLAYER_TARGET_CHANGED is refused on this
  -- client, so the honor-line fallback can name the kill later
  if not dead and isCoreUnit(unit) then noteHostileSighting(unit, t) end
  if edge ~= "dead-edge" then return end
  if unit == "player" then
    recordDeath(t)
  else
    if isHostilePlayer(unit) then
      -- at the death transition the dying unit token (nameplate/target/...)
      -- still answers the unit API: snapshot it so the kill carries the
      -- pseudo, class, race, faction and level even if the enemy was never
      -- targeted/mouseovered before (no earlier cache entry)
      local snap = GMF.EnemyCache and GMF.EnemyCache.snapshot(unit) or nil
      -- live read, else token memory, else GUID-keyed memory (identityOf
      -- merges both), else the last enemy damaged in combat chat
      local id = GMF.EnemyCache and GMF.EnemyCache.identityOf(unit) or nil
      local name = (id and id.name) or unitNameOf(unit)
      if not name or name == "" then
        name = GMF.ChatCombat and GMF.ChatCombat.lastDamaged(10) or nil
      end
      local ev = { type = "kill", name = name, t = t }
      if snap then
        ev.class = snap.class
        ev.race = snap.race
        ev.faction = snap.faction
        ev.level = snap.level
      end
      GMF.recordEvent(ev)
    end
  end
end

-- PLAYER_DEAD complements UNIT_HEALTH for the player's own death
function GMF.UnitEvents.onPlayerDead(t)
  if deadGuard:observe("player", true) ~= "dead-edge" then return end
  recordDeath(t or GMF.now())
end

function GMF.UnitEvents.clearUnit(unit)
  deadGuard:forget(unit)
  if GMF.EnemyCache and GMF.EnemyCache.forgetUnit then GMF.EnemyCache.forgetUnit(unit) end
end
