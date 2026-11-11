dofile("tests/wow_stub.lua")
WOW.reset()
WOW.loadAddon()

eq(type(GankMemoryForever_OnCompartmentClick), "function", "compartment callback is a real global function")
eq(GMF.ICON, "Interface\\Icons\\INV_Sword_04", "icon path defined")

local btn
for _, f in ipairs(WOW.frames) do
  if f.name == "GankMemoryForeverMinimapButton" then btn = f end
end
ok(btn ~= nil, "minimap button created")
eq(btn.parent, Minimap, "minimap button parented to Minimap")

eq(GMF.UI.state.visible, false, "window hidden initially")
GankMemoryForever_OnCompartmentClick()
eq(GMF.UI.state.visible, true, "compartment click opens the window")
GankMemoryForever_OnCompartmentClick()
eq(GMF.UI.state.visible, false, "compartment click again closes the window")

if btn and btn.scripts.OnClick then
  btn.scripts.OnClick(btn)
  eq(GMF.UI.state.visible, true, "minimap button click opens the window")
  btn.scripts.OnClick(btn)
  eq(GMF.UI.state.visible, false, "minimap button click again closes the window")
else
  ok(false, "minimap button has an OnClick script")
end

-- drag persists the angle into the account saved variable
GMF.Launcher.angle = 123
GankMemoryDB = GankMemoryDB or {}
if btn and btn.scripts.OnDragStop then
  Minimap.GetCenter = function() return 0, 0 end
  btn.GetCenter = function() return 3, 4 end
  btn.scripts.OnDragStop(btn)
  eq(GankMemoryDB.minimapAngle, math.deg(math.atan and math.atan(4, 3) or math.atan2(4, 3)), "drag angle saved to GankMemoryDB")
end
