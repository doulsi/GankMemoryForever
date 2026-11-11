GMF.Events = { frame = nil }

local handlers = {
  COMBAT_LOG_EVENT_UNFILTERED = function(...) GMF.CombatLog.onCombatLog(...) end,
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
  for event in pairs(handlers) do frame:RegisterEvent(event) end
  frame:SetScript("OnEvent", function(self, event, ...)
    local h = handlers[event]
    if h then h(...) end
  end)
end
