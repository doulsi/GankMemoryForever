-- test_ui_panes.lua — the pane machine: one PANES table maps state.tab to the
-- visible widgets; refresh() does a single hide pass then shows the pane.
-- List tabs share the list pane (scrollFrame; shareBtn only on players).
-- Also covers the search box hint<->value mapping.
dofile("tests/wow_stub.lua")
WOW.reset()
WOW.loadAddon()

GMF.Recorder.record({ type = "kill", name = "Alpha", t = 100 })

-- build the window on first visible set
GMF.UI.set({ visible = true, tab = "overview" })
local p = GMF.UI._shownPanes()
eq(p.overview, true, "overview pane shows the overview widget")
eq(p.scrollFrame, false, "overview pane hides the list")
eq(p.exportBox, nil, "overview pane hides export box")
eq(p.debugBox, nil, "overview pane hides debug box")
eq(p.shareBtn, nil, "overview pane hides share button")

-- export pane: exactly its widgets, no list
GMF.UI.set({ tab = "export" })
p = GMF.UI._shownPanes()
eq(p.exportBox, true, "export pane shows the export box")
eq(p.exportHint, true, "export pane shows the hint")
eq(p.exportSaveBtn, true, "export pane shows Save to file")
eq(p.exportStatus, true, "export pane shows the status line")
eq(p.overview, nil, "export pane hides the overview")
eq(p.scrollFrame, false, "export pane hides the list")
eq(p.shareBtn, nil, "export pane hides share button")

-- debug pane
GMF.UI.set({ tab = "debug" })
p = GMF.UI._shownPanes()
eq(p.debugBox, true, "debug pane shows the debug box")
eq(p.debugHint, true, "debug pane shows the debug hint")
eq(p.debugSaveBtn, true, "debug pane shows Save to file")
eq(p.exportBox, nil, "debug pane hides the export box")
eq(p.scrollFrame, false, "debug pane hides the list")

-- list panes: scrollFrame shown, pane widgets hidden; shareBtn only on players
GMF.UI.set({ tab = "kills" })
p = GMF.UI._shownPanes()
eq(p.scrollFrame, true, "kills tab shows the list")
eq(p.overview, nil, "kills tab hides the overview")
eq(p.shareBtn, nil, "kills tab hides share button")
GMF.UI.set({ tab = "players" })
p = GMF.UI._shownPanes()
eq(p.scrollFrame, true, "players tab shows the list")
eq(p.shareBtn, true, "players tab shows the Share nemeses button")
GMF.UI.set({ tab = "deaths" })
p = GMF.UI._shownPanes()
eq(p.shareBtn, nil, "deaths tab hides share button again")
eq(p.scrollFrame, true, "deaths tab still shows the list")

-- invalid tab is rejected by the validated mutator, pane unchanged
GMF.UI.set({ tab = "nope" })
eq(GMF.UI.state.tab, "deaths", "invalid tab rejected")
p = GMF.UI._shownPanes()
eq(p.scrollFrame, true, "pane unchanged after rejected tab")

-- search box: hint text maps to empty filter, real text maps through,
-- typing the hint literally still means "no filter"
local box = GMF.UI._search
ok(box ~= nil, "search box exposed for tests")
eq(box:GetText(), GMF.L.SEARCH_HINT, "search box starts with the hint")
box.scripts.OnTextChanged(box)
eq(GMF.UI.state.search, "", "hint text means empty search")
box:SetText("alp")
box.scripts.OnTextChanged(box)
eq(GMF.UI.state.search, "alp", "real text stored as search")
box:SetText(GMF.L.SEARCH_HINT)
box.scripts.OnTextChanged(box)
eq(GMF.UI.state.search, "", "hint typed literally still means empty search")
box.scripts.OnEditFocusLost(box)
eq(box:GetText(), GMF.L.SEARCH_HINT, "focus loss restores the hint")
