function GMF.print(msg)
  if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
    DEFAULT_CHAT_FRAME:AddMessage("|cff66ccff[GMF]|r " .. tostring(msg))
  end
end

local initFrame = CreateFrame("Frame")
initFrame:RegisterEvent("ADDON_LOADED")
initFrame:SetScript("OnEvent", function(self, event, addon)
  if event ~= "ADDON_LOADED" or addon ~= GMF.ADDON_NAME then return end
  GMF.Store.init()
  GMF.Events.init()
  GMF.UI.init()
  GMF.Slash.init()
  GMF.print(string.format(GMF.L.LOADED, GMF.VERSION))
end)
