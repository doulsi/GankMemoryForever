-- Options.lua — registers GankMemoryForever in the client's Options -> AddOns
-- list (the Settings API on the Forever client) with a button that opens the
-- /gmf window. init() runs from ADDON_LOADED (Core/Init.lua), when the Settings
-- API and the saved variables already exist; it is idempotent.
GMF.Options = {}

function GMF.Options.init()
  -- Settings API absent (older client)? then there is simply no Options entry
  if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
  if GMF.Options.category then return end -- already registered
  local panel = CreateFrame("Frame")
  panel.name = GMF.ADDON_NAME -- shown in the Options -> AddOns list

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

  -- RegisterCanvasLayoutCategory makes the panel a top-level category page;
  -- RegisterAddOnCategory actually lists it under Options -> AddOns
  local category = Settings.RegisterCanvasLayoutCategory(panel, GMF.ADDON_NAME)
  Settings.RegisterAddOnCategory(category)
  GMF.Options.category = category -- remember so a second init() is a no-op
end
