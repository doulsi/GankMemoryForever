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
