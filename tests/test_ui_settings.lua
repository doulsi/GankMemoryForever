-- test_ui_settings.lua — in-window Settings tab with General and Theme submenus.
dofile("tests/wow_stub.lua")
WOW.reset()
WOW.loadAddon()

local function hasTab(id)
  for _, tab in ipairs(GMF.UI.TABS) do if tab == id then return true end end
  return false
end
ok(hasTab("settings"), "Settings tab is registered")
eq(GMF.UI.TABS[2], "settings", "Settings tab is easy to find next to Overview")

GMF.UI.set({ visible = true, tab = "settings" })
eq(GMF.UI.state.tab, "settings", "Settings tab can be opened")
eq(GMF.UI.state.settingsMenu, "general", "General submenu is the default")
local pane = GMF.UI._el and GMF.UI._el("settingsPane")
ok(pane and pane:IsShown(), "Settings pane is visible")
local settingsScroll = GMF.UI._el and GMF.UI._el("settingsScroll")
ok(settingsScroll ~= nil, "Settings content scrolls on smaller windows")
ok(GMF.UI._el and GMF.UI._el("settingsNav") ~= nil, "Settings has a dedicated sidebar")

local function control(key)
  if GMF.UI._settingControl then return GMF.UI._settingControl(key) end
  return nil
end

local opacitySlider = control("slider_themeBgAlpha")
ok(opacitySlider ~= nil, "Theme opacity has a live slider")
if opacitySlider then
  opacitySlider.scripts.OnValueChanged(opacitySlider, 0.7)
  eq(GMF.Store.settings().themeBgAlpha, 0.7, "Opacity slider applies changes live")
end

local alert = control("nemesisAlert")
ok(alert ~= nil, "General submenu has nemesis alert control")
if alert then
  alert:SetChecked(false)
  alert.scripts.OnClick(alert)
  eq(GMF.Store.settings().nemesisAlert, false, "UI toggles nemesis alerts")
  local status = GMF.UI._settingStatus and GMF.UI._settingStatus("nemesisAlert")
  ok(status ~= nil, "General submenu shows a text On/Off status")
  if status then eq(status:GetText(), GMF.L.SETTINGS_OFF, "Off status is visible to the user") end
end

local threshold = control("nemesisThreshold")
ok(threshold ~= nil, "General submenu has threshold input")
if threshold then
  threshold:SetText("5")
  threshold.scripts.OnEnterPressed(threshold)
  eq(GMF.Store.settings().nemesisThreshold, 5, "UI sets nemesis threshold")
  threshold:SetText("99")
  threshold.scripts.OnEnterPressed(threshold)
  eq(GMF.Store.settings().nemesisThreshold, 5, "UI rejects invalid threshold")
  local applyThreshold = control("apply_nemesisThreshold")
  ok(applyThreshold ~= nil, "Threshold has an explicit Apply button")
  if applyThreshold then
    threshold:SetText("7")
    applyThreshold.scripts.OnClick(applyThreshold)
    eq(GMF.Store.settings().nemesisThreshold, 7, "Apply button saves without requiring Enter")
  end
end

local thresholdSlider = control("slider_nemesisThreshold")
ok(thresholdSlider ~= nil, "Nemesis threshold has a live slider")
if thresholdSlider then
  thresholdSlider.scripts.OnValueChanged(thresholdSlider, 9)
  eq(GMF.Store.settings().nemesisThreshold, 9, "Threshold slider applies its value")
end

local suppress = control("suppressInInstances")
ok(suppress ~= nil, "General submenu has BG suppression control")
if suppress then
  suppress:SetChecked(false)
  suppress.scripts.OnClick(suppress)
  eq(GMF.Store.settings().suppressInInstances, false, "UI toggles BG suppression")
end

local plates = control("nameplateDistance")
ok(plates ~= nil, "General submenu has nameplate distance control")
if plates then
  plates:SetChecked(true)
  plates.scripts.OnClick(plates)
  eq(GMF.Store.settings().nameplateDistance, true, "UI toggles nameplate distance")
  eq(WOW.cvars.nameplateMaxDistance, 100, "UI applies nameplate distance cvar")
end

local share = control("shareSightings")
ok(share ~= nil, "General submenu has sighting sharing control")
if share then
  share:SetChecked(true)
  share.scripts.OnClick(share)
  eq(GMF.Store.settings().shareSightings, true, "UI toggles sighting sharing")
end

local debug = control("debugAll")
ok(debug ~= nil, "General submenu has debug capture control")
if debug then
  debug:SetChecked(false)
  debug.scripts.OnClick(debug)
  eq(GMF.Store.settings().debugAll, false, "UI toggles debug capture")
  eq(GMF.ChatCombat.captureAll, false, "UI applies debug capture setting")
end

GMF.UI.set({ settingsMenu = "theme" })
eq(GMF.UI.state.settingsMenu, "theme", "Theme submenu opens")
if alert then eq(alert:IsShown(), false, "General controls hide in Theme submenu") end

local accent = control("themeAccent")
local alpha = control("themeBgAlpha")
ok(accent ~= nil and alpha ~= nil, "Theme submenu has accent and opacity inputs")
if accent then
  accent:SetText("00ff00")
  accent.scripts.OnEnterPressed(accent)
  eq(GMF.Store.settings().themeAccent, "00ff00", "UI sets theme accent")
  eq(GMF.Store.settings().themePreset, "custom", "Custom accent leaves preset mode")
end
if alpha then
  alpha:SetText("0.35")
  alpha.scripts.OnEnterPressed(alpha)
  eq(GMF.Store.settings().themeBgAlpha, 0.35, "UI sets theme opacity")
  alpha:SetText("1.5")
  alpha.scripts.OnEnterPressed(alpha)
  eq(GMF.Store.settings().themeBgAlpha, 0.35, "UI rejects invalid opacity")
  local increaseAlpha = control("increase_themeBgAlpha")
  ok(increaseAlpha ~= nil, "Opacity has a plus button for easy adjustment")
  if increaseAlpha then
    increaseAlpha.scripts.OnClick(increaseAlpha)
    ok(math.abs(GMF.Store.settings().themeBgAlpha - 0.4) < 0.0001,
      "Opacity plus button adjusts in friendly increments")
  end
  if alpha then
    alpha:SetFocus()
    alpha:SetText("0.44")
    GMF.UI.refresh()
    eq(alpha:GetText(), "0.44", "Refresh preserves text while the input is focused")
    alpha:ClearFocus()
    GMF.UI.refresh()
    eq(alpha:GetText(), "0.4", "Refresh restores the saved value after focus loss")
  end
end

local presetOrder = GMF.UI.THEME_PRESET_ORDER or {}
eq(#presetOrder, 5, "Five complete color presets are available")
for _, id in ipairs(presetOrder) do
  ok(control("preset_" .. id) ~= nil, "Palette has a button for " .. id)
end
local ocean = control("preset_ocean")
local forest = control("preset_forest")
ok(ocean ~= nil and forest ~= nil, "Ocean and Forest palette buttons exist")
if ocean and forest then
  ocean.scripts.OnClick(ocean)
  eq(GMF.Store.settings().themePreset, "ocean", "Ocean preset is persisted")
  eq(GMF.Store.settings().themeAccent, "2080ff", "Ocean preset sets its accent")
  local oceanTheme = GMF.UI._theme and GMF.UI._theme()
  ok(oceanTheme ~= nil, "Theme colors are exposed for render verification")
  local oceanTitle = oceanTheme and oceanTheme.titleBg[1]
  local oceanText = oceanTheme and oceanTheme.text[1]
  forest.scripts.OnClick(forest)
  eq(GMF.Store.settings().themePreset, "forest", "Forest preset is persisted")
  local forestTheme = GMF.UI._theme and GMF.UI._theme()
  ok(oceanTheme and forestTheme and
    (oceanTitle ~= forestTheme.titleBg[1] or oceanText ~= forestTheme.text[1]),
    "Presets change the complete frame palette, not only the accent")
end

for _, id in ipairs(presetOrder) do
  local button = control("preset_" .. id)
  if button then
    button.scripts.OnClick(button)
    eq(GMF.Store.settings().themePreset, id, "Palette selects " .. id)
    local theme = GMF.UI._theme and GMF.UI._theme()
    ok(theme and theme.bg and theme.border and theme.titleBg and theme.buttonBg and theme.text,
      id .. " provides a complete frame palette")
  end
end

local reset = control("resetTheme")
ok(reset ~= nil, "Theme submenu has reset button")
if reset then
  reset.scripts.OnClick(reset)
  eq(GMF.Store.settings().themeAccent, "ff2010", "Reset restores previous accent")
  eq(GMF.Store.settings().themeBgAlpha, 0.94, "Reset restores previous opacity")
  eq(GMF.Store.settings().themePreset, "bloodred", "Reset restores the blood-red preset")
end

local quick = control("quickSettings")
ok(quick ~= nil, "Settings has a Quick settings button")
if quick then
  quick.scripts.OnClick(quick)
  local quickFrame = GMF.UI._el and GMF.UI._el("quickSettingsFrame")
  ok(quickFrame and quickFrame:IsShown(), "Quick settings opens as a compact popover")
  local quickOpacity = control("quickOpacity")
  ok(quickOpacity ~= nil, "Quick settings includes an opacity control")
  if quickOpacity then
    if quickOpacity.scripts.OnValueChanged then
      quickOpacity.scripts.OnValueChanged(quickOpacity, 0.65)
    else
      quickOpacity:SetText("0.65")
      quickOpacity.scripts.OnEnterPressed(quickOpacity)
    end
    eq(GMF.Store.settings().themeBgAlpha, 0.65, "Quick opacity applies live")
  end
  local quickAlert = control("quickNemesisAlert")
  ok(quickAlert ~= nil, "Quick settings includes nemesis alerts")
  if quickAlert then
    quickAlert:SetChecked(false)
    quickAlert.scripts.OnClick(quickAlert)
    eq(GMF.Store.settings().nemesisAlert, false, "Quick alert toggle persists")
  end
  local allSettings = control("quickAllSettings")
  ok(allSettings ~= nil, "Quick settings links to the full panel")
  if allSettings then
    allSettings.scripts.OnClick(allSettings)
    ok(quickFrame and not quickFrame:IsShown(), "All settings closes the popover")
  end
  quick.scripts.OnClick(quick)
  GMF.UI.set({ visible = false })
  ok(quickFrame and not quickFrame:IsShown(), "Closing the main window closes Quick settings")
  GMF.UI.set({ visible = true, tab = "settings" })
end

local done = control("doneSettings")
ok(done ~= nil, "Settings has a Done button")
if done then done.scripts.OnClick(done) end
eq(GMF.UI.state.tab, "overview", "Done returns to Overview")
ok(pane and not pane:IsShown(), "Settings pane hides after Done")
