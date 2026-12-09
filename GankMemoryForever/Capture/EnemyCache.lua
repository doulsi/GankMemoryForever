-- EnemyCache.lua — identifies enemy players: snapshots class/race/level/
-- faction from unit tokens (nameplates/target/mouseover) and resolves
-- uncached names via the /who interface; the recorder uses it to enrich
-- events by name. Also remembers the last readable identity (name, class,
-- race, faction, level) per unit token: unit API values can return Secret at
-- the death moment even though they were readable when the unit was first
-- seen, so the kill/death capture falls back to the remembered identity
-- instead of losing the pseudo or the class.
GMF.EnemyCache = { entries = {}, unitNames = {}, unitInfo = {}, guidInfo = {} }

-- live-readable identity of a unit token (Secret/nil values are left out)
local function readIdentity(unit)
  local id = {}
  if UnitName then
    local n = UnitName(unit)
    if not GMF.isSecret(n) and n and n ~= "" then id.name = n end
  end
  if UnitClass then
    local c = UnitClass(unit)
    if not GMF.isSecret(c) and c then id.class = c end
  end
  if UnitRace then
    local r = UnitRace(unit)
    if not GMF.isSecret(r) and r then id.race = r end
  end
  if UnitFactionGroup then
    local f = UnitFactionGroup(unit)
    if not GMF.isSecret(f) and f then id.faction = f end
  end
  if UnitLevel then
    local l = UnitLevel(unit)
    if not GMF.isSecret(l) and type(l) == "number" then id.level = l end
  end
  return id
end

-- The per-token / per-GUID identity memory behind unitInfo/unitNames/guidInfo,
-- bundled in one object so its invariants live in one place:
--  (1) a fresh live read refreshes the memory for the token,
--  (2) a token now holding a DIFFERENT unit (name mismatch) resets it,
--  (3) a known field is never clobbered by an unreadable (Secret/nil) read,
--  (4) GUID-keyed memory survives token removal: forgetToken clears only the
--      token keys, so a unit seen readable on any token is found again by GUID
--      at the death moment even when its token name is Secret then.
-- The tables stay on GMF.EnemyCache (read by /gmf status and tests), so every
-- access goes through GMF.EnemyCache.* and never a cached upvalue.
local tokenMemory = {}
GMF.EnemyCache.tokenMemory = tokenMemory

function tokenMemory.merge(unit, live)
  local mem = GMF.EnemyCache.unitInfo[unit]
  if mem and mem.name and live.name and mem.name ~= live.name then
    mem = nil -- a different unit now sits on this token: start fresh
  end
  local out = {}
  for k, v in pairs(mem or {}) do out[k] = v end
  for k, v in pairs(live) do out[k] = v end
  -- stable per-UNIT memory keyed by GUID: survives token reuse and Secret
  -- names (a unit seen readable on any token is found again by GUID at the
  -- death moment even when its token name is Secret then)
  if UnitGUID then
    local g = UnitGUID(unit)
    if not GMF.isSecret(g) and g then
      local old = GMF.EnemyCache.guidInfo[g]
      if old then
        for k, v in pairs(old) do if out[k] == nil then out[k] = v end end
      end
      GMF.EnemyCache.guidInfo[g] = out
    end
  end
  GMF.EnemyCache.unitInfo[unit] = out
  if out.name then GMF.EnemyCache.unitNames[unit] = out.name end
  return out
end

local mergeIdentity = tokenMemory.merge

-- identity of a unit by GUID (nil when never seen readable)
function GMF.EnemyCache.identityByGuid(guid)
  if guid == nil or GMF.isSecret(guid) then return nil end
  return GMF.EnemyCache.guidInfo[guid]
end

-- merged identity of a unit token: live reads where readable, otherwise the
-- values remembered from earlier sightings of the same token (a fresh live
-- read refreshes the memory)
function GMF.EnemyCache.identityOf(unit)
  if unit == nil or GMF.isSecret(unit) then return nil end
  local live = {}
  if UnitExists and UnitName then
    local exists = UnitExists(unit)
    if not GMF.isSecret(exists) and exists then live = readIdentity(unit) end
  end
  return mergeIdentity(unit, live)
end

-- live name with remembered fallback: token memory, then GUID-keyed memory
-- (a unit seen readable on ANY token is found again at the death moment even
-- when its token name is Secret then)
function GMF.EnemyCache.unitName(unit)
  if unit == nil or GMF.isSecret(unit) then return nil end
  local name = UnitName and GMF.safeName(UnitName(unit)) or nil
  if name and name ~= "" then
    return mergeIdentity(unit, { name = name }).name
  end
  local id = GMF.EnemyCache.identityOf(unit)
  return (id and id.name) or GMF.EnemyCache.unitNames[unit]
end

-- remember the identity of a unit token whenever it is readable (UNIT_NAME_UPDATE
-- fired: the client resolved a previously Secret name, ...)
function GMF.EnemyCache.rememberUnit(unit)
  if unit == nil or GMF.isSecret(unit) then return end
  if not (UnitExists and UnitName) then return end
  local exists = UnitExists(unit)
  if GMF.isSecret(exists) or not exists then return end
  local live = readIdentity(unit)
  if live.name then mergeIdentity(unit, live) end
  return GMF.EnemyCache.unitNames[unit]
end

-- token-change events (nameplate added, target/mouseover changed): refresh the
-- memory from the live reads; when the live name is Secret the token now holds
-- a different unit whose name is unknown, so the old memory is stale and
-- dropped (UNIT_NAME_UPDATE re-adds it once the client resolves the name)
function tokenMemory.refreshToken(unit)
  if unit == nil or GMF.isSecret(unit) then return end
  local exists = UnitExists and UnitExists(unit)
  if GMF.isSecret(exists) or not exists then
    GMF.EnemyCache.unitInfo[unit] = nil
    GMF.EnemyCache.unitNames[unit] = nil
    return
  end
  local live = readIdentity(unit)
  if not live.name then
    GMF.EnemyCache.unitInfo[unit] = nil
    GMF.EnemyCache.unitNames[unit] = nil
    return
  end
  return tokenMemory.merge(unit, live)
end

function GMF.EnemyCache.refreshUnit(unit)
  return tokenMemory.refreshToken(unit)
end

-- nameplate token removal: drop the TOKEN memory only; the GUID-keyed memory
-- deliberately survives (invariant 4 above)
function tokenMemory.forgetToken(unit)
  if unit == nil or GMF.isSecret(unit) then return end
  GMF.EnemyCache.unitInfo[unit] = nil
  GMF.EnemyCache.unitNames[unit] = nil
end

function GMF.EnemyCache.forgetUnit(unit)
  tokenMemory.forgetToken(unit)
end

function GMF.EnemyCache.snapshot(unit)
  if not (UnitExists and UnitIsPlayer and UnitFactionGroup and UnitName) then return end
  local exists = UnitExists(unit)
  if GMF.isSecret(exists) or not exists then return end
  -- UnitIsPlayer can be Secret OR wrongly false for players on this client:
  -- fall back to race, then the GUID ("Player-" prefix = player, any other
  -- readable GUID = NOT a player; no class fallback - NPCs can have a class)
  local isP = UnitIsPlayer(unit)
  if GMF.isSecret(isP) or isP ~= true then
    if UnitRace then
      local r = UnitRace(unit)
      if not GMF.isSecret(r) and r then isP = true end
    end
  end
  if (GMF.isSecret(isP) or isP ~= true) and UnitGUID then
    local g = UnitGUID(unit)
    if type(g) == "string" and not GMF.isSecret(g) then
      isP = (g:sub(1, 7) == "Player-") and true or false
    end
  end
  if GMF.isSecret(isP) or not isP then return end
  local myFaction = UnitFactionGroup("player")
  if GMF.isSecret(myFaction) then myFaction = nil end
  -- merge live reads with the identity remembered for this token: unit API
  -- values can be Secret at the death moment even though they were readable
  -- while the unit was alive
  local id = GMF.EnemyCache.identityOf(unit)
  local name = id and id.name or nil
  local me = GMF.safeName(UnitName("player"))
  if not name or name == "" or (me and name == me) then return end
  local f = id and id.faction or nil
  -- enemy proof: a readable opposing faction, OR (faction unreadable on this
  -- client) can-attack / hostile reaction
  local enemy = false
  if not GMF.isSecret(f) and f and myFaction and f ~= myFaction then
    enemy = true
  elseif GMF.isSecret(f) or not f then
    if UnitCanAttack then
      local c = UnitCanAttack("player", unit)
      if not GMF.isSecret(c) and c then enemy = true end
    end
    if not enemy and type(UnitReaction) == "function" then
      local ok, r = pcall(UnitReaction, unit, "player")
      if ok and not GMF.isSecret(r) and type(r) == "number" and r <= 4 then enemy = true end
    end
  end
  if not enemy then return end
  if GMF.isSecret(f) then f = nil end
  local e = GMF.EnemyCache.entries[name]
  if not e then
    if GMF.EnemyCache.count() >= GMF.Schema.MAX_CACHE then GMF.EnemyCache.prune() end
    e = {}
    GMF.EnemyCache.entries[name] = e
  end
  -- never clobber a known field with an unreadable (Secret/nil) read: a
  -- death-time snapshot must not wipe the class cached while the enemy lived
  if id.class then e.class = id.class end
  if id.race then e.race = id.race end
  e.faction = f
  if id.level then e.level = id.level end
  e.t = GMF.now()
  -- first sighting of this name without a class (world only): ask /who NOW,
  -- rate-limited, so the kill/death event that follows is already identified
  -- instead of waiting for the next event
  if not id.class and GMF.Recorder and GMF.Recorder.context
     and GMF.Recorder.context() == "world" then
    GMF.EnemyCache.requestWho(name)
  end
  return e
end

-- /who lookups: the only name -> class/race/level source that needs no unit
-- token, so it also identifies world-PvP enemies that never had a nameplate
-- (e.g. a stealth opener). The server throttles /who, so queries are
-- rate-limited and aged out.
GMF.EnemyCache.WHO_COOLDOWN = 5
GMF.EnemyCache.WHO_MAX_AGE = 60
-- module-level (not locals) so /gmf status and tests can inspect/reset them
GMF.EnemyCache.whoPending = {}
GMF.EnemyCache.lastWho = 0

local CLASS_NAMES = {
  Warrior = true, Paladin = true, Hunter = true, Rogue = true, Priest = true,
  Shaman = true, Mage = true, Warlock = true, Druid = true, ["Death Knight"] = true,
}
GMF.EnemyCache.CLASS_NAMES = CLASS_NAMES
local RACE_NAMES = {
  Human = true, Dwarf = true, ["Night Elf"] = true, Gnome = true,
  Orc = true, Troll = true, Undead = true, Tauren = true,
}

-- ask /who for a name (rate-limited, aged out); the answer arrives via
-- WHO_LIST_UPDATE -> onWhoList
function GMF.EnemyCache.requestWho(name)
  name = GMF.safeName(name)
  if not name or name == "" then return end
  if type(SendWho) ~= "function" then return end
  local cached = GMF.EnemyCache.lookup(name)
  if cached and cached.class and cached.level then return end -- already fully identified
  local now = GMF.now()
  local pending = GMF.EnemyCache.whoPending[name]
  if pending and now - pending < GMF.EnemyCache.WHO_MAX_AGE then return end
  if now - GMF.EnemyCache.lastWho < GMF.EnemyCache.WHO_COOLDOWN then return end
  GMF.EnemyCache.whoPending[name] = now
  GMF.EnemyCache.lastWho = now
  local ok, err = pcall(SendWho, name)
  if not ok then
    GMF.EnemyCache.whoPending[name] = nil
    if GMF.isSecret(err) then err = "<secret>" end
    if GMF.logError then GMF.logError("SendWho", err) end
  end
end

-- WHO_LIST_UPDATE handler: fold each /who answer (name/class/race/level/zone)
-- into the cache and retro-enrich that name's recent events (Store.enrichRecent)
function GMF.EnemyCache.onWhoList()
  local whoPending = GMF.EnemyCache.whoPending
  if next(whoPending) == nil then return end
  if not (GetNumWhoResults and GetWhoInfo) then return end
  local n = GetNumWhoResults()
  if GMF.isSecret(n) or type(n) ~= "number" then return end
  local now = GMF.now()
  for name, t in pairs(whoPending) do
    if now - t > GMF.EnemyCache.WHO_MAX_AGE then whoPending[name] = nil end
  end
  for i = 1, n do
    local info = { GetWhoInfo(i) }
    local wname = GMF.safeName(info[1])
    if wname and whoPending[wname] then
      whoPending[wname] = nil
      -- return order varies by client; pick class/race/level by shape
      local class, race, level
      for j = 2, #info do
        local v = info[j]
        if GMF.isSecret(v) then v = nil end
        if type(v) == "number" and not level then level = v
        elseif type(v) == "string" and CLASS_NAMES[v] and not class then class = v
        elseif type(v) == "string" and RACE_NAMES[v] and not race then race = v end
      end
      local e = GMF.EnemyCache.entries[wname]
      if not e then
        if GMF.EnemyCache.count() >= GMF.Schema.MAX_CACHE then GMF.EnemyCache.prune() end
        e = {}
        GMF.EnemyCache.entries[wname] = e
      end
      if class then e.class = class end
      if race then e.race = race end
      if level then e.level = level end
      e.t = now
      -- a kill/death recorded before this /who answer gets its class/race/
      -- level retroactively (the kill of an un-targeted enemy lands first,
      -- the identity second)
      if (class or race or level) and GMF.Store and GMF.Store.enrichRecent then
        GMF.Store.enrichRecent(wname, { class = class, race = race, level = level })
      end
    end
  end
end

function GMF.EnemyCache.lookup(name)
  local e = GMF.EnemyCache.entries[name]
  if not e then return nil end
  if GMF.now() - (e.t or 0) > GMF.Schema.CACHE_TTL then return nil end
  return e
end

-- number of cached enemy names (cap is Schema.MAX_CACHE)
function GMF.EnemyCache.count()
  local n = 0
  for _ in pairs(GMF.EnemyCache.entries) do n = n + 1 end
  return n
end

-- drop expired (CACHE_TTL) and over-cap cache entries; runs at PLAYER_LOGIN
function GMF.EnemyCache.prune()
  local cutoff = GMF.now() - GMF.Schema.CACHE_TTL
  for name, e in pairs(GMF.EnemyCache.entries) do
    if (e.t or 0) < cutoff then GMF.EnemyCache.entries[name] = nil end
  end
  while GMF.EnemyCache.count() > GMF.Schema.MAX_CACHE do
    local oldest, oldestT = nil, math.huge
    for name, e in pairs(GMF.EnemyCache.entries) do
      if (e.t or 0) < oldestT then
        oldest = name
        oldestT = e.t
      end
    end
    if not oldest then break end
    GMF.EnemyCache.entries[oldest] = nil
  end
end
