-- test_ui_debug.lua — the Debug tab box must never be empty and must offer a
-- one-click "Copy all": regression for "debug window is empty, can't copy-paste
-- when I have an error" — if building the dump throws, the error text itself
-- lands in the copyable box instead of the render blowing up and leaving the
-- box empty.
dofile("tests/wow_stub.lua")
WOW.reset()
WOW.loadAddon()

-- debug pane shows the box, hint, Save to file and Copy all
GMF.UI.set({ visible = true, tab = "debug" })
local p = GMF.UI._shownPanes()
eq(p.debugBox, true, "debug pane shows the debug box")
eq(p.debugHint, true, "debug pane shows the debug hint")
eq(p.debugSaveBtn, true, "debug pane shows Save to file")
eq(p.debugCopyBtn, true, "debug pane shows Copy all")

local box = GMF.UI._el("debugBox")
ok(box ~= nil, "debug box reachable via test hook")

-- the box is filled on render and opens at the top (cursor 0), never empty
local t = box:GetText()
ok(#t > 0, "debug box is filled when the pane renders")
ok(string.find(t, "GankMemoryForever v", 1, true) ~= nil, "debug box holds the dump header")
eq(box.cursor, 0, "debug box cursor reset to the top on render")

-- Copy all: refreshes the dump, focuses the box and selects everything so a
-- single Ctrl+C copies it all (addons cannot write the OS clipboard directly)
local btn = GMF.UI._el("debugCopyBtn")
ok(btn ~= nil, "copy button reachable via test hook")
box.focused = false
box.highlighted = false
btn.scripts.OnClick(btn)
eq(box.focused, true, "Copy all focuses the debug box")
eq(box.highlighted, true, "Copy all selects the whole dump")
ok(#box:GetText() > 0, "Copy all leaves the dump in the box")
ok(string.find(box:GetText(), "GankMemoryForever v", 1, true) ~= nil, "Copy all keeps the dump header")

-- regression: a throwing dump must not blow up the render nor leave the box
-- empty — the error text goes into the box so it stays copy-paste-able
local real = GMF.ChatCombat.debugText
GMF.ChatCombat.debugText = function() error("boom") end
GMF.UI.set({ tab = "overview" })
local okRender, renderErr = pcall(GMF.UI.set, { tab = "debug" })
eq(okRender, true, "debug render survives a throwing dump (err: " .. tostring(renderErr) .. ")")
local t2 = box:GetText()
ok(#t2 > 0, "debug box not empty after a throwing dump")
ok(string.find(t2, "boom", 1, true) ~= nil, "the dump error itself lands in the copyable box")
GMF.ChatCombat.debugText = real
GMF.UI.set({ tab = "debug" })
ok(string.find(box:GetText(), "GankMemoryForever v", 1, true) ~= nil, "dump renders normally again after the error")
