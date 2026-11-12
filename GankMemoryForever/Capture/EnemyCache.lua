-- EnemyCache.lua — identifies enemy players: snapshots class/race/level/
-- faction from unit tokens (nameplates/target/mouseover) and resolves
-- uncached names via the /who interface; the pipeline uses it to enrich
-- events by name.
GMF.EnemyCache = { entries = {} }

function GMF.EnemyCache.snapshot(unit)
  if not (UnitExists and UnitIsPlayer and UnitFactionGroup and UnitName) then return end
  local exists = UnitExists(unit)
  if GMF.isSecret(exists) or not exists then return end
  local isP = UnitIsPlayer(unit)
  if GMF.isSecret(isP) or not isP then return end
  local myFaction = UnitFactionGroup("player")
  if GMF.isSecret(myFaction) then return end
  local f = UnitFactionGroup(unit)
  if GMF.isSecret(f) or not f or f == myFaction then return end
  local name = GMF.safeName(UnitName(unit))
  local me = GMF.safeName(UnitName("player"))
  if not name or name == "" or (me and name == me) then return end
  local e = GMF.EnemyCache.entries[name]
  if not e then
    if GMF.EnemyCache.count() >= GMF.Schema.MAX_CACHE then GMF.EnemyCache.prune() end
    e = {}
    GMF.EnemyCache.entries[name] = e
  end
  local class = UnitClass and UnitClass(unit) or nil
  local race = UnitRace and UnitRace(unit) or nil
  local level = UnitLevel and UnitLevel(unit)
  if GMF.isSecret(class) then class = nil end
  if GMF.isSecret(race) then race = nil end
  if GMF.isSecret(level) then level = nil end
  e.class = class
  e.race = race
  e.faction = f
  e.level = level
  e.t = GMF.now()
  return e
end

-- /who lookups: the only name -> class/race/level source that needs no unit
-- token, so it also identifies world-PvP enemies that never had a nameplate
-- (e.g. a stealth opener). The server throttles /who, so queries are
-- rate-limited and aged out.
GMF.EnemyCache.WHO_COOLDOWN = 5
GMF.EnemyCache.WHO_MAX_AGE = 60
local whoPending = {}
local lastWho = 0

local CLASS_NAMES = {
  Warrior = true, Paladin = true, Hunter = true, Rogue = true, Priest = true,
  Shaman = true, Mage = true, Warlock = true, Druid = true, ["Death Knight"] = true,
}
local RACE_NAMES = {
  Human = true, Dwarf = true, ["Night Elf"] = true, Gnome = true,
  Orc = true, Troll = true, Undead = true, Tauren = true,
}

function GMF.EnemyCache.requestWho(name)
  name = GMF.safeName(name)
  if not name or name == "" then return end
  if type(SendWho) ~= "function" then return end
  if GMF.EnemyCache.lookup(name) then return end -- already cached
  local now = GMF.now()
  local pending = whoPending[name]
  if pending and now - pending < GMF.EnemyCache.WHO_MAX_AGE then return end
  if now - lastWho < GMF.EnemyCache.WHO_COOLDOWN then return end
  whoPending[name] = now
  lastWho = now
  local ok, err = pcall(SendWho, name)
  if not ok then
    whoPending[name] = nil
    if GMF.isSecret(err) then err = "<secret>" end
    if GMF.logError then GMF.logError("SendWho", err) end
  end
end

function GMF.EnemyCache.onWhoList()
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
    end
  end
end

function GMF.EnemyCache.lookup(name)
  local e = GMF.EnemyCache.entries[name]
  if not e then return nil end
  if GMF.now() - (e.t or 0) > GMF.Schema.CACHE_TTL then return nil end
  return e
end

function GMF.EnemyCache.count()
  local n = 0
  for _ in pairs(GMF.EnemyCache.entries) do n = n + 1 end
  return n
end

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
