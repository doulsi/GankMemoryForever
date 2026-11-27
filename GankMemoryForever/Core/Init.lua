-- Init.lua — entry point: the GMF.print chat helper and ADDON_LOADED startup
-- with fault-isolated (pcall'd) module init.
function GMF.print(msg)
  -- printing a Secret value throws on the Forever client
  if GMF.isSecret and GMF.isSecret(msg) then msg = "<secret>" end
  if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
    DEFAULT_CHAT_FRAME:AddMessage("|cff66ccff[GMF]|r " .. tostring(msg))
  end
end

local initFrame = CreateFrame("Frame")
initFrame:RegisterEvent("ADDON_LOADED")
initFrame:SetScript("OnEvent", function(self, event, addon)
  if event ~= "ADDON_LOADED" or addon ~= GMF.ADDON_NAME then return end
  -- one failing module must not block the others (e.g. the launcher)
  local function safe(name, fn)
    local ok, err = pcall(fn)
    if not ok then
      GMF.logError(name .. " init", err)
      GMF.print(name .. " init failed: " .. (GMF.isSecret(err) and "<secret>" or tostring(err)))
    end
  end
  safe("Store", GMF.Store.init)
  safe("Events", GMF.Events.init)
  safe("Nemesis", GMF.Nemesis.init)
  safe("Comms", GMF.Comms.init)
  safe("UI", GMF.UI.init)
  safe("Slash", GMF.Slash.init)
  safe("Launcher", GMF.Launcher.init)
  safe("Options", GMF.Options.init)
  -- if any file failed to load its GMF.* table is missing: log it so
  -- /gmf errors names the culprit
  local expected = { "Store", "Export", "Recorder", "EnemyCache", "ChatCombat", "UnitEvents", "Events", "Nemesis", "Comms", "UI", "Slash", "Launcher", "Options" }
  for _, m in ipairs(expected) do
    if GMF[m] == nil then GMF.logError("init", "module missing: GMF." .. m) end
  end
  GMF.print(string.format(GMF.L.LOADED, GMF.VERSION))
end)
