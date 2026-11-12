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
-- players count (PvP only).
-- Deaths: UNIT_HEALTH on "player" plus PLAYER_DEAD, transition-guarded.
GMF.UnitEvents = {}

-- Per-unit "already recorded while dead" flags, so repeated UNIT_HEALTH events
-- for the same corpse do not double-count (only the dead/alive transition
-- records an event). Entries for nameplate tokens are dropped on
-- NAME_PLATE_UNIT_REMOVED.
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

-- combat-log attribution is impossible on Forever, but the combat chat
-- messages tell us who damaged us last; the killer pseudo goes into name so
-- the death row, search, players and export all show who killed us. Class/
-- level/race of the killer are filled from the enemy cache in the pipeline.
local function recordDeath(t)
  local killer = GMF.ChatCombat and GMF.ChatCombat.lastAttacker() or nil
  local hitters = GMF.ChatCombat and GMF.ChatCombat.attackersWithin() or nil
  local name = killer or (hitters and hitters[1]) or nil
  GMF.recordEvent({ type = "death", name = name, t = t, killer = killer, hitters = hitters })
end

function GMF.UnitEvents.onUnitHealth(unit, t)
  if unit == nil or GMF.isSecret(unit) then return end
  t = t or GMF.now()
  local dead = isDead(unit)
  local wasDead = unitDead[unit] == true
  unitDead[unit] = dead
  if not dead or wasDead then return end
  if unit == "player" then
    recordDeath(t)
  else
    if isHostilePlayer(unit) then
      -- at the death transition the dying unit token (nameplate/target/...)
      -- still answers the unit API: snapshot it so the kill carries the
      -- pseudo, class, race, faction and level even if the enemy was never
      -- targeted/mouseovered before (no earlier cache entry)
      local snap = GMF.EnemyCache and GMF.EnemyCache.snapshot(unit) or nil
      local name = GMF.safeName(UnitName and UnitName(unit))
      if not name or name == "" then
        -- secret or unavailable name at death time: use the enemy we damaged last
        name = GMF.ChatCombat and GMF.ChatCombat.lastDamaged(3) or nil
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
  if unitDead.player == true then return end
  unitDead.player = true
  recordDeath(t or GMF.now())
end

function GMF.UnitEvents.clearUnit(unit)
  unitDead[unit] = nil
end
