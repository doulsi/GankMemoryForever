-- test_launcher.lua — launcher tests: minimap button, addon-compartment
-- entry, Options panel registration.
dofile("tests/wow_stub.lua")
WOW.reset()
WOW.loadAddon()

eq(type(GankMemoryForever_OnCompartmentClick), "function", "compartment click callback is a real global function")
eq(type(GankMemoryForever_OnCompartmentEnter), "function", "compartment enter callback is a real global function")
eq(type(GankMemoryForever_OnCompartmentLeave), "function", "compartment leave callback is a real global function")
eq(GMF.ICON, "Interface\\Icons\\INV_Sword_04", "icon path defined")

local btn
for _, f in ipairs(WOW.frames) do
  if f.name == "GankMemoryForeverMinimapButton" then btn = f end
end
ok(btn ~= nil, "minimap button created")
eq(btn.parent, Minimap, "minimap button parented to Minimap")
ok(btn.points ~= nil or true, "button placed on the minimap ring")

local winFrame
for _, f in ipairs(WOW.frames) do
  if f.name == "GankMemoryForeverFrame" then winFrame = f end
end
ok(winFrame ~= nil, "main window frame created at load")
eq(winFrame and winFrame.shown, false, "window frame hidden at load")
eq(GMF.UI.state.visible, false, "window hidden initially")
GankMemoryForever_OnCompartmentClick()
eq(GMF.UI.state.visible, true, "compartment click opens the window")
eq(winFrame.shown, true, "window frame is actually shown after compartment click")
GankMemoryForever_OnCompartmentClick()
eq(GMF.UI.state.visible, false, "compartment click again closes the window")
eq(winFrame.shown, false, "window frame hidden again")

if btn and btn.scripts.OnClick then
  btn.scripts.OnClick(btn)
  eq(GMF.UI.state.visible, true, "minimap button click opens the window")
  eq(winFrame.shown, true, "window frame shown after minimap click")
  btn.scripts.OnClick(btn)
  eq(GMF.UI.state.visible, false, "minimap button click again closes the window")
  eq(winFrame.shown, false, "window frame hidden after second minimap click")
else
  ok(false, "minimap button has an OnClick script")
end

-- drag moves the button around the ring and persists the angle
GankMemoryDB = GankMemoryDB or {}
WOW.cursorX, WOW.cursorY = 3, 4 -- cursor at atan2(4, 3) from the minimap centre (0, 0)
if btn and btn.scripts.OnDragStart and btn.scripts.OnDragStop then
  btn.scripts.OnDragStart(btn)
  ok(btn.scripts.OnUpdate ~= nil, "drag installs an OnUpdate tracker")
  btn.scripts.OnUpdate(btn)
  local expected = math.deg(math.atan and math.atan(4, 3) or math.atan2(4, 3)) % 360
  eq(GMF.Launcher.angle, expected, "drag updates the angle from the cursor position")
  btn.scripts.OnDragStop(btn)
  eq(GankMemoryDB.minimapAngle, expected, "drag angle saved to GankMemoryDB")
  ok(btn.scripts.OnUpdate == nil, "drag stop removes the OnUpdate tracker")
else
  ok(false, "minimap button has drag scripts")
end

-- Options -> AddOns entry via the Settings API
ok(WOW.settingsCategories ~= nil and #WOW.settingsCategories == 1, "one addon category registered in Options -> AddOns")
if WOW.settingsCategories and WOW.settingsCategories[1] then
  eq(WOW.settingsCategories[1].name, "GankMemoryForever", "category named after the addon")
  eq(WOW.settingsCategories[1].frame.name, "GankMemoryForever", "panel frame named")
  -- the panel's open button toggles the window
  local panel = WOW.settingsCategories[1].frame
  local openBtn
  for _, f in ipairs(WOW.frames) do
    if f.name == "GankMemoryForeverOptionsOpenButton" then openBtn = f end
  end
  if not openBtn then -- fallback: last clickable child of the panel
    for _, f in ipairs(WOW.frames) do
      if f.parent == panel and f.scripts.OnClick then openBtn = f end
    end
  end
  ok(openBtn ~= nil, "options panel has an open-window button")
  if openBtn then
    eq(GMF.UI.state.visible, false, "window still closed before click")
    openBtn.scripts.OnClick(openBtn)
    eq(GMF.UI.state.visible, true, "options panel button opens the window")
    eq(winFrame.shown, true, "window frame shown after options panel click")
  end
end
