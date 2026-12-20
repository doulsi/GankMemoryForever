-- test_theme.lua — saved theme settings must be applied to the live window,
-- and both slash commands must repaint it without Lua errors.
dofile("tests/wow_stub.lua")
WOW.reset()
GankMemoryCharDB = { settings = { themeAccent = "2010ff", themeBgAlpha = 0.5 } }
WOW.loadAddon()

local frame
for _, f in ipairs(WOW.frames) do
  if f.name == "GankMemoryForeverFrame" then frame = f break end
end
ok(frame ~= nil, "main window exists")

if frame then
  eq(frame.backdropColor and frame.backdropColor[4], 0.5, "saved background opacity is applied at startup")
  ok(frame.backdropBorderColor and math.abs(frame.backdropBorderColor[1] - 32 / 255) < 0.0001,
    "saved accent color is applied at startup")
end

ok(GMF.L.USAGE:find("theme", 1, true) ~= nil, "usage text includes theme commands")
ok(GMF.L.USAGE:find("suppress", 1, true) ~= nil, "usage text includes suppression command")

local panel = WOW.settingsCategories and WOW.settingsCategories[1] and WOW.settingsCategories[1].frame
ok(panel ~= nil, "Options -> AddOns panel is registered")
local accentBox, alphaBox
if panel then
  for _, f in ipairs(WOW.frames) do
    if f.parent == panel and f.kind == "EditBox" then
      if f:GetText() == "2010ff" then accentBox = f end
      if f:GetText() == "0.5" then alphaBox = f end
    end
  end
end
ok(accentBox ~= nil and alphaBox ~= nil, "Options panel exposes accent and opacity inputs")
if accentBox and alphaBox and frame then
  accentBox:SetText("00ff00")
  accentBox.scripts.OnEnterPressed(accentBox)
  eq(GMF.Store.settings().themeAccent, "00ff00", "Options accent input persists the color")
  eq(GMF.Store.settings().themePreset, "custom", "Options custom accent leaves preset mode")
  ok(frame.backdropBorderColor and math.abs(frame.backdropBorderColor[2] - 1) < 0.0001,
    "Options accent input repaints the window")
  alphaBox:SetText("0.35")
  alphaBox.scripts.OnEnterPressed(alphaBox)
  eq(GMF.Store.settings().themeBgAlpha, 0.35, "Options opacity input persists opacity")
  eq(frame.backdropColor and frame.backdropColor[4], 0.35, "Options opacity input repaints the window")
end

local okAccent, accentErr = pcall(GMF.Slash.handle, "theme accent ff2010")
ok(okAccent, "theme accent command does not raise a Lua error: " .. tostring(accentErr))
eq(GMF.Store.settings().themeAccent, "ff2010", "theme accent command persists the color")
eq(GMF.Store.settings().themePreset, "bloodred", "Matching slash accent selects the complete preset")

local okAlpha, alphaErr = pcall(GMF.Slash.handle, "theme alpha 0.65")
ok(okAlpha, "theme alpha command does not raise a Lua error: " .. tostring(alphaErr))
eq(GMF.Store.settings().themeBgAlpha, 0.65, "theme alpha command persists opacity")
if frame then
  eq(frame.backdropColor and frame.backdropColor[4], 0.65, "opacity change repaints the existing window")
  ok(frame.backdropBorderColor and math.abs(frame.backdropBorderColor[1] - 255 / 255) < 0.0001,
    "accent change repaints the existing window border")
end

if alphaBox and frame then
  alphaBox:SetText("0")
  alphaBox.scripts.OnEnterPressed(alphaBox)
  eq(GMF.Store.settings().themeBgAlpha, 0, "Options accepts the documented fully transparent value")
  eq(frame.backdropColor and frame.backdropColor[4], 0, "fully transparent value is repainted")
end

GMF.Slash.handle("theme accent 2080ff")
eq(GMF.Store.settings().themePreset, "ocean", "Slash can select a matching complete preset")
GMF.Slash.handle("theme accent 00ff00")
eq(GMF.Store.settings().themePreset, "custom", "Slash custom accent remains custom")

GMF.Slash.handle("reset")
eq(GMF.Store.settings().themePreset, "auto", "Reset restores default theme settings")
eq(frame and frame.backdropColor and frame.backdropColor[4], 0.94,
  "Reset repaints the default theme opacity")
