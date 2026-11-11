GMF.Events = { frame = nil }

local handlers = {
  UNIT_HEALTH = function(unit) GMF.UnitEvents.onUnitHealth(unit) end,
  PLAYER_TARGET_CHANGED = function() GMF.EnemyCache.snapshot("target") end,
  UPDATE_MOUSEOVER_UNIT = function() GMF.EnemyCache.snapshot("mouseover") end,
  PLAYER_LOGIN = function()
    if GankMemoryCharDB then
      GMF.EnemyCache.prune()
      GMF.Store.prune()
    end
  end,
}

function GMF.Events.init()
  local frame = CreateFrame("Frame")
  GMF.Events.frame = frame
  -- COMBAT_LOG_EVENT_UNFILTERED is Blizzard-UI-only on the Forever client;
  -- kill/death detection goes through unit events instead.
  frame:RegisterUnitEvent("UNIT_HEALTH", "player", "target", "mouseover")
  for event in pairs(handlers) do
    if event ~= "UNIT_HEALTH" then frame:RegisterEvent(event) end
  end
  frame:SetScript("OnEvent", function(self, event, ...)
    local h = handlers[event]
    if h then h(...) end
  end)
end
