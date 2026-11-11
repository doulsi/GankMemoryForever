-- Kill/death capture for the WoW: Forever client.
-- The combat log is not exposed to addons on Forever: registering
-- COMBAT_LOG_EVENT_UNFILTERED is a Blizzard-UI-only action and gets the addon
-- blocked ("...has been blocked from an action only available to the Blizzard
-- UI"). Kills and deaths are therefore detected from UNIT_HEALTH unit events.
GMF.UnitEvents = {}

-- Per-unit "already recorded while dead" flags, so repeated UNIT_HEALTH
-- events for the same corpse do not double-count (only the dead/alive
-- transition records an event).
local unitDead = {}

local function isDead(unit)
  if not UnitIsDeadOrGhost then return false end
  local d = UnitIsDeadOrGhost(unit)
  if GMF.isSecret(d) then return false end
  return d == true
end

local function isHostilePlayer(unit)
  if not (UnitIsPlayer and UnitCanAttack) then return false end
  local p = UnitIsPlayer(unit)
  if GMF.isSecret(p) or not p then return false end
  local c = UnitCanAttack("player", unit)
  if GMF.isSecret(c) or not c then return false end
  return true
end

function GMF.UnitEvents.onUnitHealth(unit, t)
  t = t or os.time()
  if unit == nil or GMF.isSecret(unit) then return end
  local dead = isDead(unit)
  local wasDead = unitDead[unit] == true
  unitDead[unit] = dead
  if not dead or wasDead then return end
  if unit == "player" then
    -- No combat log on Forever, so the killer cannot be attributed.
    GMF.Pipeline.record({ type = "death", t = t })
  elseif unit == "target" or unit == "mouseover" then
    if isHostilePlayer(unit) then
      GMF.Pipeline.record({ type = "kill", name = GMF.safeName(UnitName and UnitName(unit)), t = t })
    end
  end
end
