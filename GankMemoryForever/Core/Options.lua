-- Options.lua — registers GankMemoryForever in the client's Options -> AddOns
-- list (the Settings API on the Forever client) with a button that opens the
-- /gmf window. init() runs from ADDON_LOADED (Core/Init.lua), when the Settings
-- API and the saved variables already exist; it is idempotent.
GMF.Options = {}
GMF.Options._widgets = { panels = {}, labels = {}, buttons = {}, textures = {} }
local unpack = unpack or table.unpack

local function optionsTheme()
  if GMF.UI and GMF.UI.getTheme then return GMF.UI.getTheme() end
  return {
    surface = { 0.14, 0.02, 0.03, 1 }, surfaceAlt = { 0.20, 0.03, 0.04, 1 },
    text = { 1, 0.82, 0.55 }, dim = { 0.8, 0.45, 0.35 },
    head = { 1, 0.35, 0.25 }, border = { 0.85, 0.12, 0.08, 1 },
  }
end

local function optionBackdrop()
  return {
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 16,
    insets = { left = 6, right = 6, top = 6, bottom = 6 },
  }
end

local function trackOptionLabel(label, role)
  label.themeRole = role or "text"
  GMF.Options._widgets.labels[#GMF.Options._widgets.labels + 1] = label
  return label
end

local function optionPanel(parent)
  local p = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  p:SetBackdrop(optionBackdrop())
  if p.Lower then p:Lower() end
  GMF.Options._widgets.panels[#GMF.Options._widgets.panels + 1] = p
  return p
end

local function trackOptionInput(box)
  local bg = box:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(box)
  bg:SetColorTexture(unpack(optionsTheme().surfaceAlt))
  GMF.Options._widgets.textures[#GMF.Options._widgets.textures + 1] = bg
  return box
end

function GMF.Options.refreshTheme()
  local t = optionsTheme()
  for _, p in ipairs(GMF.Options._widgets.panels) do
    if p.SetBackdropColor then p:SetBackdropColor(unpack(t.surface or t.buttonBg)) end
    if p.SetBackdropBorderColor then p:SetBackdropBorderColor(unpack(t.line or t.border)) end
  end
  for _, label in ipairs(GMF.Options._widgets.labels) do
    local color = label.themeRole == "dim" and t.dim
      or label.themeRole == "head" and t.head or t.text
    if label.SetTextColor then label:SetTextColor(unpack(color)) end
  end
  for _, button in ipairs(GMF.Options._widgets.buttons) do
    local font = button.GetFontString and button:GetFontString()
    if font and font.SetTextColor then font:SetTextColor(unpack(t.text)) end
  end
  for _, texture in ipairs(GMF.Options._widgets.textures) do
    texture:SetColorTexture(unpack(t.surfaceAlt or t.buttonBg))
  end
end

function GMF.Options.init()
  -- Settings API absent (older client)? then there is simply no Options entry
  if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
  if GMF.Options.category then return end -- already registered
  local panel = CreateFrame("Frame")
  panel.name = GMF.ADDON_NAME -- shown in the Options -> AddOns list
  local background = optionPanel(panel)
  background:SetAllPoints(panel)

  local icon = panel:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(GMF.ICON)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  icon:SetSize(24, 24)
  icon:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -14)

  local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
  title:SetText("GankMemoryForever")
  trackOptionLabel(title, "head")

  local btn = CreateFrame("Button", "GankMemoryForeverOptionsOpenButton", panel, "UIPanelButtonTemplate")
  GMF.Options._widgets.buttons[#GMF.Options._widgets.buttons + 1] = btn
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
  trackOptionLabel(hint, "dim")

  -- nemesis radar settings (stored in the per-character DB settings table)
  local s = GMF.Store.settings()
  local alertCb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
  alertCb:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 0, -40)
  alertCb:SetChecked(s.nemesisAlert ~= false)
  alertCb:SetScript("OnClick", function(self)
    GMF.Store.settings().nemesisAlert = self:GetChecked() and true or false
  end)
  local alertText = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  alertText:SetPoint("LEFT", alertCb, "RIGHT", 4, 0)
  alertText:SetText("Warn (raid warning + sound + nameplate skull) when a nemesis is nearby")
  trackOptionLabel(alertText, "text")

  local thLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  thLabel:SetPoint("TOPLEFT", alertCb, "BOTTOMLEFT", 0, -12)
  thLabel:SetText("Nemesis threshold (deaths on you before a player is flagged):")
  trackOptionLabel(thLabel, "text")
  local thBox = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
  trackOptionInput(thBox)
  thBox:SetSize(50, 20)
  thBox:SetPoint("LEFT", thLabel, "RIGHT", 8, 0)
  thBox:SetAutoFocus(false)
  thBox:SetText(tostring(GMF.Nemesis.threshold()))
  thBox:SetScript("OnEnterPressed", function(self)
    local n = tonumber(self:GetText())
    if n and n >= 1 and n <= 20 then
      GMF.Store.settings().nemesisThreshold = math.floor(n)
      self:SetText(tostring(math.floor(n)))
    end
    self:ClearFocus()
  end)

  -- one checkbox per remaining toggle (plates boost, sighting sharing)
  local function toggleRow(y, label, key, onChange)
    local cb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, y)
    cb:SetChecked(GMF.Store.settings()[key] == true)
    cb:SetScript("OnClick", function(self)
      GMF.Store.settings()[key] = self:GetChecked() and true or false
      if onChange then onChange() end
    end)
    local txt = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    txt:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    txt:SetText(label)
    trackOptionLabel(txt, "text")
    return cb
  end
  toggleRow(-150, "Raise enemy nameplate distance (nameplateMaxDistance=100)", "nameplateDistance",
    function() if GMF.Events.applyPlateCVars then GMF.Events.applyPlateCVars() end end)
  toggleRow(-176, "Share nemesis sightings with guild/party members running GankMemoryForever", "shareSightings")
  toggleRow(-202, "Suppress nemesis alerts in BG/arena (mass PvP)", "suppressInInstances")
  toggleRow(-228, "Capture-all debug mode: record every hooked chat line (Debug tab, /gmf debug)", "debugAll",
    function() if GMF.Events.applyCaptureAll then GMF.Events.applyCaptureAll() end end)

  -- theme controls: accent color (hex) + background alpha
  local themeLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  themeLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -260)
  themeLabel:SetText("Appearance")
  trackOptionLabel(themeLabel, "head")

  local accentLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  accentLabel:SetPoint("TOPLEFT", themeLabel, "BOTTOMLEFT", 0, -8)
  accentLabel:SetText("Custom accent (RRGGBB):")
  trackOptionLabel(accentLabel, "text")
  local accentBox = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
  trackOptionInput(accentBox)
  accentBox:SetSize(80, 20)
  accentBox:SetPoint("LEFT", accentLabel, "RIGHT", 8, 0)
  accentBox:SetAutoFocus(false)
  accentBox:SetText(tostring(GMF.Store.settings().themeAccent or "ff2010"))
  accentBox:SetScript("OnEnterPressed", function(self)
    local hex = self:GetText():gsub("^#", ""):lower()
    if #hex == 6 and hex:match("^%x%x%x%x%x%x$") then
      GMF.Store.settings().themeAccent = hex
      GMF.Store.settings().themePreset = "custom"
      if GMF.UI.refreshTheme then GMF.UI.refreshTheme() end
      if GMF.UI.refresh then GMF.UI.refresh() end
    else
      self:SetText(tostring(GMF.Store.settings().themeAccent or "ff2010"))
    end
    self:ClearFocus()
  end)

  local alphaLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  alphaLabel:SetPoint("TOPLEFT", accentLabel, "BOTTOMLEFT", 0, -8)
  alphaLabel:SetText("Window opacity (0.0-1.0):")
  trackOptionLabel(alphaLabel, "text")
  local alphaBox = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
  trackOptionInput(alphaBox)
  alphaBox:SetSize(50, 20)
  alphaBox:SetPoint("LEFT", alphaLabel, "RIGHT", 8, 0)
  alphaBox:SetAutoFocus(false)
  alphaBox:SetText(tostring(GMF.Store.settings().themeBgAlpha or 0.94))
  alphaBox:SetScript("OnEnterPressed", function(self)
    local a = tonumber(self:GetText())
    if a and a >= 0 and a <= 1.0 then
      GMF.Store.settings().themeBgAlpha = a
      if GMF.UI.refreshTheme then GMF.UI.refreshTheme() end
      if GMF.UI.refresh then GMF.UI.refresh() end
      self:SetText(tostring(a))
    else
      self:SetText(tostring(GMF.Store.settings().themeBgAlpha or 0.94))
    end
    self:ClearFocus()
  end)

  -- RegisterCanvasLayoutCategory makes the panel a top-level category page;
  -- RegisterAddOnCategory actually lists it under Options -> AddOns
  local category = Settings.RegisterCanvasLayoutCategory(panel, GMF.ADDON_NAME)
  Settings.RegisterAddOnCategory(category)
  GMF.Options.category = category -- remember so a second init() is a no-op
  GMF.Options.refreshTheme()
end
