-- Options.lua — registers GankMemoryForever in Options -> AddOns (Settings
-- API) with a button that opens the /gmf window.
-- Options panel entry: registers GankMemoryForever in the client's
-- Options -> AddOns list (the Settings API on the Forever client) with a
-- button that opens the /gmf window. Registration happens in ADDON_LOADED
-- because saved variables only exist by then.
GMF.Options = {}

function GMF.Options.init()
  if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
  if GMF.Options.category then return end
  local panel = CreateFrame("Frame")
  panel.name = GMF.ADDON_NAME

  local icon = panel:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(GMF.ICON)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  icon:SetSize(24, 24)
  icon:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -14)

  local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
  title:SetText("GankMemoryForever")

  local btn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  btn:SetSize(220, 22)
  btn:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -16)
  btn:SetText("Open the PvP kill/death window")
  btn:SetScript("OnClick", function()
    GMF.UI.toggle(true)
    -- close the Options/Settings window so ours is not hidden behind it
    local p = SettingsPanel or InterfaceOptionsFrame
    if p and p.IsShown and p:IsShown() then p:Hide() end
  end)

  local hint = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  hint:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 0, -10)
  hint:SetText("Same window as /gmf, the minimap button and the addon compartment.")

  local category = Settings.RegisterCanvasLayoutCategory(panel, GMF.ADDON_NAME)
  Settings.RegisterAddOnCategory(category)
  GMF.Options.category = category
end
