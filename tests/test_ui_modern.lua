-- test_ui_modern.lua — the complete /gmf window uses one visual shell while
-- retaining the top-tab navigation and every existing pane action.
dofile("tests/wow_stub.lua")
WOW.reset()
WOW.loadAddon()

local function el(key)
  return GMF.UI._el and GMF.UI._el(key)
end

GMF.UI.set({ visible = true, tab = "overview" })
for _, id in ipairs(GMF.UI.TABS) do
  ok(el("tab_" .. id) ~= nil, "top tab remains available: " .. id)
end
ok(el("tab_overview") and el("tab_overview").themeAccentBar
  and el("tab_overview").themeAccentBar:IsShown(), "active top tab has an accent indicator")
ok(el("overviewPanel") and el("overviewPanel"):IsShown(), "Overview has a dashboard surface")
ok(el("overviewPanel") and type(el("overviewPanel").backdropColor) == "table",
  "Overview surface is themed")
for i = 1, 4 do
  ok(el("ovCardBg" .. i) and el("ovCardBg" .. i):IsShown(), "Overview stat card " .. i .. " has a panel")
  ok(el("ovCardBg" .. i) and el("ovCardBg" .. i).themeAccent ~= nil,
    "Overview stat card " .. i .. " has a color accent")
end
ok(el("filterPanel") and not el("filterPanel"):IsShown(), "filters are hidden on Overview")
ok(el("listPanel") and not el("listPanel"):IsShown(), "list surface is hidden on Overview")

GMF.UI.set({ tab = "kills" })
ok(el("listPanel") and el("listPanel"):IsShown(), "data tabs have a list surface")
ok(el("filterPanel") and el("filterPanel"):IsShown(), "data tabs have contextual filters")
ok(el("detailPanel") and el("detailPanel"):IsShown(), "data tabs have a detail card")
ok(el("listEmpty") and el("listEmpty"):IsShown(), "empty data has a useful empty state")
for _, id in ipairs({ "deaths", "players", "zones", "classes" }) do
  GMF.UI.set({ tab = id })
  ok(el("listPanel") and el("listPanel"):IsShown(), "list surface follows " .. id)
end

GMF.Recorder.record({ type = "kill", name = "Alpha", t = 100 })
GMF.UI.set({ tab = "kills" })
ok(el("listEmpty") and not el("listEmpty"):IsShown(), "empty state disappears when data exists")

GMF.UI.set({ tab = "export" })
ok(el("exportPanel") and el("exportPanel"):IsShown(), "Export has a work surface")
ok(el("exportTitle") and el("exportTitle"):IsShown(), "Export has a clear panel header")
ok(el("exportBox") and el("exportBox"):IsShown(), "Export controls remain available")
ok(el("listPanel") and not el("listPanel"):IsShown(), "Export hides the list surface")
ok(el("filterPanel") and not el("filterPanel"):IsShown(), "Export hides irrelevant filters")

GMF.UI.set({ tab = "debug" })
ok(el("debugPanel") and el("debugPanel"):IsShown(), "Debug has a work surface")
ok(el("debugTitle") and el("debugTitle"):IsShown(), "Debug has a clear panel header")
ok(el("debugBox") and el("debugBox"):IsShown(), "Debug controls remain available")
ok(el("exportPanel") and not el("exportPanel"):IsShown(), "Debug hides the Export surface")

GMF.UI.set({ tab = "settings" })
ok(el("settingsPane") and el("settingsPane"):IsShown(), "Settings remains in the shared shell")
ok(el("settingsNav") ~= nil, "Settings retains its section navigation")
ok(el("filterPanel") and not el("filterPanel"):IsShown(), "Settings hides data filters")

local mainFrame
for _, f in ipairs(WOW.frames) do
  if f.name == "GankMemoryForeverFrame" then mainFrame = f break end
end
ok(mainFrame ~= nil, "main window is available for resize smoke coverage")
if mainFrame then
  mainFrame:SetWidth(700)
  mainFrame:SetHeight(460)
end
GMF.UI.set({ tab = "kills" })
ok(el("listPanel") and el("listPanel"):IsShown(), "minimum-size layout keeps the list usable")

GMF.UI.set({ tab = "overview" })
ok(el("overviewPanel") and el("overviewPanel"):IsShown(), "Overview returns with its dashboard")
ok(el("tab_overview") and el("tab_overview").themeAccentBar:IsShown(),
  "top-tab indicator follows navigation")
