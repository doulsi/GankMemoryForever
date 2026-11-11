GMF.CombatLog = {}

local bit = {}

local TYPE_PLAYER = 0x00000400
local AFF_MINE = 0x00000001
local AFF_PARTY = 0x00000002
local AFF_RAID = 0x00000004
local REACT_HOSTILE = 0x00000040

function bit.band(a, b)
  local r, p = 0, 1
  while a > 0 and b > 0 do
    if a % 2 == 1 and b % 2 == 1 then r = r + p end
    a = math.floor(a / 2)
    b = math.floor(b / 2)
    p = p * 2
  end
  return r
end
GMF.bit = bit

local function isPlayer(f) return f ~= nil and bit.band(f, TYPE_PLAYER) ~= 0 end
local function isMine(f) return f ~= nil and bit.band(f, AFF_MINE + AFF_PARTY + AFF_RAID) ~= 0 end
local function isHostile(f) return f ~= nil and bit.band(f, REACT_HOSTILE) ~= 0 end

GMF.CombatLog.isPlayer = isPlayer
GMF.CombatLog.isMine = isMine
GMF.CombatLog.isHostile = isHostile

GMF.RecentDamage = { list = {} }

function GMF.RecentDamage.note(sourceName, sourceFlags, amount, t)
  if not sourceName or not isPlayer(sourceFlags) or not isHostile(sourceFlags) then return end
  if sourceName == UnitName("player") then return end
  local now = t or os.time()
  for _, e in ipairs(GMF.RecentDamage.list) do
    if e.name == sourceName then
      e.amount = e.amount + (amount or 0)
      e.t = now
      return
    end
  end
  table.insert(GMF.RecentDamage.list, { name = sourceName, amount = amount or 0, t = now })
  while #GMF.RecentDamage.list > 5 do table.remove(GMF.RecentDamage.list, 1) end
end

function GMF.RecentDamage.collect(t)
  local cutoff = (t or os.time()) - 15
  local out = {}
  for i = #GMF.RecentDamage.list, 1, -1 do
    local e = GMF.RecentDamage.list[i]
    if e.t >= cutoff then
      table.insert(out, 1, { name = e.name, amount = e.amount })
    else
      table.remove(GMF.RecentDamage.list, i)
    end
  end
  return out
end

local DAMAGE_EVENTS = {
  SWING_DAMAGE = true,
  RANGE_DAMAGE = true,
  SPELL_DAMAGE = true,
  SPELL_PERIODIC_DAMAGE = true,
  ENVIRONMENTAL_DAMAGE = true,
}

function GMF.CombatLog.onUnitDied(timestamp, sourceName, sourceFlags, destName, destFlags)
  local me = UnitName("player")
  if not me then return end
  if destName == me or isMine(destFlags) then
    if sourceName and isPlayer(sourceFlags) and isHostile(sourceFlags) and sourceName ~= me then
      GMF.Pipeline.record({
        type = "death",
        name = sourceName,
        killer = sourceName,
        hitters = GMF.RecentDamage.collect(timestamp),
        t = timestamp,
      })
    end
    return
  end
  if destName and isPlayer(destFlags) and isHostile(destFlags) and isMine(sourceFlags) then
    GMF.Pipeline.record({
      type = "kill",
      name = destName,
      killer = sourceName or me,
      t = timestamp,
    })
  end
end

function GMF.CombatLog.onCombatLog(timestamp, event, hideCaster, sourceGUID, sourceName, sourceFlags, sourceFlags2, destGUID, destName, destFlags, destFlags2, arg12)
  if event == "UNIT_DIED" then
    GMF.CombatLog.onUnitDied(timestamp, sourceName, sourceFlags, destName, destFlags)
  elseif DAMAGE_EVENTS[event] then
    if destName == UnitName("player") then
      GMF.RecentDamage.note(sourceName, sourceFlags, tonumber(arg12) or 0, timestamp)
    end
  end
end
