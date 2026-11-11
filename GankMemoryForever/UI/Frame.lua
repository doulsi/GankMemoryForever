GMF.UI = GMF.UI or {}

local FRAME_W, FRAME_H = 580, 460
local ROW_H, MAX_ROWS, MAX_COLS = 18, 20, 8

local frame, scrollFrame, scrollChild
local tabButtons = {}
local headerButtons = {}
local rows = {}
local els = {}
local scrollOffset, lastTotal, lastTab = 0, 0, nil

local EVENT_COLS = {
  { "t", "Time", 76 },
  { "name", "Name", 110 },
  { "class", "Class", 70 },
  { "faction", "Faction", 62 },
  { "level", "Lvl", 34 },
  { "zone", "Zone", 120 },
  { "context", "Where", 52 },
}

local COLUMNS = {
  kills = EVENT_COLS,
  deaths = EVENT_COLS,
  players = {
    { "name", "Name", 120 },
    { "class", "Class", 80 },
    { "faction", "Faction", 70 },
    { "level", "Lvl", 40 },
    { "kills", "Kills", 52 },
    { "deaths", "Deaths", 58 },
    { "kd", "K/D", 52 },
  },
  zones = {
    { "name", "Zone", 190 },
    { "kills", "Kills", 90 },
    { "deaths", "Deaths", 90 },
    { "kd", "K/D", 80 },
  },
  classes = {
    { "name", "Class", 150 },
    { "kills", "Kills", 90 },
    { "deaths", "Deaths", 90 },
    { "kd", "K/D", 80 },
  },
}

local function fmtKD(k, d)
  if (k or 0) + (d or 0) == 0 then return "-" end
  return string.format("%.2f", (k or 0) / math.max(1, d or 0))
end
GMF.UI.fmtKD = fmtKD

local function cellText(e, key, tab)
  if tab == "kills" or tab == "deaths" then
    if key == "t" then return os.date("%m-%d %H:%M", e.t or 0) end
    return tostring(e[key] ~= nil and e[key] or "-")
  end
  if key == "kd" then return fmtKD(e.kills, e.deaths) end
  return tostring(e[key] ~= nil and e[key] or "-")
end
GMF.UI.cellText = cellText

function GMF.UI.sortValue(e, col, tab)
  if tab == "kills" or tab == "deaths" then
    if col == "t" then return e.t or 0 end
    local v = e[col]
    if type(v) == "number" then return v end
    return tostring(v or "")
  end
  if col == "kd" then return (e.kills or 0) / math.max(1, e.deaths or 0) end
  if col == "kills" or col == "deaths" or col == "level" then return e[col] or 0 end
  return tostring(e[col] ~= nil and e[col] or e.name or "")
end

function GMF.UI.matchesEvent(e)
  local s = GMF.UI.state
  if s.faction ~= "all" and (e.faction or "?") ~= s.faction then return false end
  if s.class ~= "all" and (e.class or "?") ~= s.class then return false end
  if s.context ~= "all" and (e.context or "?") ~= s.context then return false end
  if s.search ~= "" and not string.find(string.lower(e.name or ""), string.lower(s.search), 1, true) then
    return false
  end
  return true
end

function GMF.UI.matchesPlayer(p)
  local s = GMF.UI.state
  if s.faction ~= "all" and (p.faction or "?") ~= s.faction then return false end
  if s.class ~= "all" and (p.class or "?") ~= s.class then return false end
  if s.search ~= "" and not string.find(string.lower(p.name or ""), string.lower(s.search), 1, true) then
    return false
  end
  return true
end

function GMF.UI.collect(tab)
  local s = GMF.UI.state
  local out = {}
  if tab == "kills" or tab == "deaths" then
    local want = tab == "kills" and "kill" or "death"
    for _, e in ipairs(GMF.Store.events()) do
      if e.type == want and GMF.UI.matchesEvent(e) then table.insert(out, e) end
    end
  elseif tab == "players" then
    for _, p in pairs(GMF.Store.players()) do
      if GMF.UI.matchesPlayer(p) then table.insert(out, p) end
    end
  elseif tab == "zones" then
    for name, z in pairs(GMF.Store.db().zones) do
      table.insert(out, { name = name, kills = z.kills, deaths = z.deaths })
    end
  elseif tab == "classes" then
    for name, c in pairs(GMF.Store.db().classes) do
      table.insert(out, { name = name, kills = c.kills, deaths = c.deaths })
    end
  end
  local col = s.sortCol
  table.sort(out, function(a, b)
    local va, vb = GMF.UI.sortValue(a, col, tab), GMF.UI.sortValue(b, col, tab)
    if va == vb then return tostring(a.name or "") < tostring(b.name or "") end
    if s.sortAsc then return va < vb end
    return va > vb
  end)
  return out
end

local function overviewText()
  local t = GMF.Store.totals()
  local lines = {
    string.format(GMF.L.STATS, t.kills, t.deaths, fmtKD(t.kills, t.deaths), t.bestStreak),
    "",
    "Recent:",
  }
  local evs = GMF.Store.events()
  if #evs == 0 then
    table.insert(lines, GMF.L.EMPTY)
  else
    for i = math.max(1, #evs - 8), #evs do
      local e = evs[i]
      table.insert(lines, string.format(GMF.L.EVENT, e.type, e.name or "?", e.class or GMF.L.UNKNOWN, e.level or "?", e.zone or "?", e.subzone or "", e.context))
    end
  end
  return table.concat(lines, "\n")
end

local function exportText()
  local lines = {
    "# GankMemoryForever export " .. os.date("%Y-%m-%d %H:%M"),
    "# t|type|name|class|race|faction|level|zone|subzone|x|y|context|killer",
  }
  for _, e in ipairs(GMF.Store.events()) do
    table.insert(lines, table.concat({
      e.t,
      e.type,
      e.name or "",
      e.class or "",
      e.race or "",
      e.faction or "",
      e.level or "",
      e.zone or "",
      e.subzone or "",
      string.format("%.3f", e.x or 0),
      string.format("%.3f", e.y or 0),
      e.context or "",
      e.killer or "",
    }, "|"))
  end
  return table.concat(lines, "\n")
end

function GMF.UI.showDetail(e)
  if not els.detail or not e then return end
  if e.type then
    local extra = ""
    if e.type == "death" and e.hitters and #e.hitters > 0 then
      local names = {}
      for _, h in ipairs(e.hitters) do
        table.insert(names, h.name .. " (" .. tostring(h.amount) .. ")")
      end
      extra = string.format(GMF.L.DETAIL_HITTERS, table.concat(names, ", "))
    end
    els.detail:SetText(string.format(GMF.L.EVENT, e.type, e.name or "?", e.class or GMF.L.UNKNOWN, e.level or "?", e.zone or "?", e.subzone or "", e.context) .. extra)
  else
    els.detail:SetText(string.format(GMF.L.DETAIL_PLAYER, e.name or "?", e.faction or "?", e.class or GMF.L.UNKNOWN, e.level or "?", e.kills or 0, e.deaths or 0, fmtKD(e.kills, e.deaths)))
  end
end

local function layoutHeaders(cols)
  local x = 14
  for i = 1, MAX_COLS do
    local b = headerButtons[i]
    if i <= #cols then
      local col = cols[i]
      b:Show()
      b:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -58)
      b:SetWidth(col[3])
      b.label:SetText(col[2])
      b.colKey = col[1]
      x = x + col[3] + 4
    else
      b:Hide()
    end
  end
end

local function fillRow(row, cols, e, tab)
  local x = 4
  for i, col in ipairs(cols) do
    local fs = row.texts[i]
    fs:SetPoint("TOPLEFT", row, "TOPLEFT", x, -3)
    fs:SetWidth(col[3])
    fs:SetText(cellText(e, col[1], tab))
    x = x + col[3] + 4
  end
  for i = #cols + 1, MAX_COLS do row.texts[i]:SetText("") end
end

local function renderList(tab)
  local cols = COLUMNS[tab]
  layoutHeaders(cols)
  local data = GMF.UI.collect(tab)
  local total = #data
  lastTotal = total
  if tab ~= lastTab then scrollOffset = 0 lastTab = tab end
  local maxOffset = math.max(0, total - MAX_ROWS)
  if scrollOffset > maxOffset then scrollOffset = maxOffset end
  local offset = scrollOffset
  scrollChild:SetHeight(math.max(ROW_H * MAX_ROWS, total * ROW_H))
  local shown = math.max(0, math.min(total - offset, MAX_ROWS))
  for i = 1, MAX_ROWS do
    local row = rows[i]
    local idx = offset + i
    if idx <= total then
      row:Show()
      row.entry = data[idx]
      fillRow(row, cols, data[idx], tab)
    else
      row:Hide()
      row.entry = nil
    end
  end
  els.footer:SetText(string.format(GMF.L.SHOWING, shown, total))
end

function GMF.UI.refresh()
  if not frame then return end
  local s = GMF.UI.state
  for id, b in pairs(tabButtons) do
    if id == s.tab then b:LockHighlight() else b:UnlockHighlight() end
  end
  els.factionBtn:SetText(string.format(GMF.L.FILTER_FACTION, s.faction))
  els.classBtn:SetText(string.format(GMF.L.FILTER_CLASS, s.class))
  els.contextBtn:SetText(string.format(GMF.L.FILTER_CONTEXT, s.context))
  if els.detail then els.detail:SetText("") end
  if s.tab == "overview" then
    els.overview:Show()
    els.overview:SetText(overviewText())
    scrollFrame:Hide()
    els.exportBox:Hide()
    for i = 1, MAX_COLS do headerButtons[i]:Hide() end
  elseif s.tab == "export" then
    els.overview:Hide()
    scrollFrame:Hide()
    for i = 1, MAX_COLS do headerButtons[i]:Hide() end
    els.exportBox:Show()
    els.exportBox:SetText(exportText())
  else
    els.overview:Hide()
    els.exportBox:Hide()
    scrollFrame:Show()
    renderList(s.tab)
  end
end

function GMF.UI.apply()
  if not frame then
    -- build on first use: a click must never be a silent no-op
    local ok, err = pcall(GMF.UI.init)
    if not ok then
      GMF.print("UI init failed: " .. tostring(err))
      return
    end
  end
  if not frame then return end
  if GMF.UI.state.visible then
    frame:Raise()
    frame:Show()
    GMF.UI.refresh()
  else
    frame:Hide()
  end
end

function GMF.UI.toggle(force)
  local show = force
  if show == nil then show = not GMF.UI.state.visible end
  GMF.UI.set({ visible = show })
end

function GMF.UI.printSummary()
  local t = GMF.Store.totals()
  GMF.print(string.format(GMF.L.STATS, t.kills, t.deaths, fmtKD(t.kills, t.deaths), t.bestStreak))
end

function GMF.UI.printList(n)
  local evs = GMF.Store.events()
  if #evs == 0 then
    GMF.print(GMF.L.EMPTY)
    return
  end
  for i = math.max(1, #evs - (n or 10) + 1), #evs do
    local e = evs[i]
    GMF.print(string.format(GMF.L.EVENT, e.type, e.name or "?", e.class or GMF.L.UNKNOWN, e.level or "?", e.zone or "?", e.subzone or "", e.context))
  end
end

local function cycleButton(options, key)
  return function()
    local s = GMF.UI.state
    local idx = 1
    for i, v in ipairs(options) do
      if v == s[key] then idx = i break end
    end
    GMF.UI.set({ [key] = options[idx % #options + 1] })
  end
end

local function classOptions()
  local list = { "all" }
  for name in pairs(GMF.Store.db().classes) do table.insert(list, name) end
  table.sort(list, function(a, b)
    if a == "all" then return true end
    if b == "all" then return false end
    return a < b
  end)
  return list
end

local function makeRow(i)
  local row = CreateFrame("Button", nil, scrollChild)
  row:SetWidth(FRAME_W - 60)
  row:SetHeight(ROW_H)
  row:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, -(i - 1) * ROW_H)
  row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
  row.texts = {}
  for c = 1, MAX_COLS do
    local fs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", row, "TOPLEFT", 4, -3)
    row.texts[c] = fs
  end
  row:SetScript("OnClick", function(self)
    if self.entry then GMF.UI.showDetail(self.entry) end
  end)
  return row
end

local function makeHeaderButton(i)
  local b = CreateFrame("Button", nil, frame)
  b:SetHeight(16)
  b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  b.label:SetPoint("LEFT", b, "LEFT", 2, 0)
  b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
  b:SetScript("OnClick", function(self)
    local s = GMF.UI.state
    if s.sortCol == self.colKey then
      GMF.UI.set({ sortAsc = not s.sortAsc })
    else
      GMF.UI.set({ sortCol = self.colKey, sortAsc = self.colKey ~= "t" })
    end
  end)
  return b
end

function GMF.UI.init()
  if frame then return end
  frame = CreateFrame("Frame", "GankMemoryForeverFrame", UIParent, "BackdropTemplate")
  frame:SetFrameStrata("DIALOG")
  frame:SetWidth(FRAME_W)
  frame:SetHeight(FRAME_H)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  frame:SetBackdrop({
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true,
    tileSize = 32,
    edgeSize = 24,
    insets = { left = 8, right = 8, top = 8, bottom = 8 },
  })
  frame:SetBackdropColor(0, 0, 0, 0.85)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
  frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  frame:Hide()

  local titleIcon = frame:CreateTexture(nil, "ARTWORK")
  titleIcon:SetTexture(GMF.ICON)
  titleIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  titleIcon:SetWidth(16)
  titleIcon:SetHeight(16)
  titleIcon:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -8)
  local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("LEFT", titleIcon, "RIGHT", 4, 0)
  title:SetText("GankMemoryForever")

  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -4)
  close:SetScript("OnClick", function() GMF.UI.toggle(false) end)

  local labels = {
    overview = GMF.L.TAB_OVERVIEW,
    kills = GMF.L.TAB_KILLS,
    deaths = GMF.L.TAB_DEATHS,
    players = GMF.L.TAB_PLAYERS,
    zones = GMF.L.TAB_ZONES,
    classes = GMF.L.TAB_CLASSES,
    export = GMF.L.TAB_EXPORT,
  }
  local tabW = (FRAME_W - 24) / #GMF.UI.TABS
  for i, id in ipairs(GMF.UI.TABS) do
    local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    b:SetWidth(tabW - 4)
    b:SetHeight(20)
    b:SetPoint("TOPLEFT", frame, "TOPLEFT", 12 + (i - 1) * tabW, -32)
    b:SetText(labels[id])
    b:SetScript("OnClick", function() GMF.UI.set({ tab = id }) end)
    tabButtons[id] = b
  end

  local search = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
  search:SetWidth(130)
  search:SetHeight(20)
  search:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -56)
  search:SetAutoFocus(false)
  search:SetText(GMF.L.SEARCH_HINT)
  search:SetScript("OnEditFocusGained", function(self)
    if self:GetText() == GMF.L.SEARCH_HINT then
      self:SetText("")
    end
    self:HighlightText()
  end)
  search:SetScript("OnEditFocusLost", function(self)
    if self:GetText() == "" then self:SetText(GMF.L.SEARCH_HINT) end
  end)
  search:SetScript("OnTextChanged", function(self)
    local txt = self:GetText() or ""
    if txt == GMF.L.SEARCH_HINT then txt = "" end
    GMF.UI.set({ search = txt })
  end)

  local function filterButton(x, w)
    local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    b:SetWidth(w)
    b:SetHeight(20)
    b:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -56)
    return b
  end
  els.factionBtn = filterButton(150, 100)
  els.factionBtn:SetScript("OnClick", cycleButton({ "all", "Alliance", "Horde" }, "faction"))
  els.classBtn = filterButton(256, 100)
  els.classBtn:SetScript("OnClick", function()
    local list = classOptions()
    local s = GMF.UI.state
    local idx = 1
    for i, v in ipairs(list) do
      if v == s.class then idx = i break end
    end
    GMF.UI.set({ class = list[idx % #list + 1] })
  end)
  els.contextBtn = filterButton(362, 100)
  els.contextBtn:SetScript("OnClick", cycleButton({ "all", "world", "bg", "arena", "instance" }, "context"))

  for i = 1, MAX_COLS do headerButtons[i] = makeHeaderButton(i) end

  scrollFrame = CreateFrame("ScrollFrame", nil, frame)
  scrollFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -78)
  scrollFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -34, 40)
  scrollChild = CreateFrame("Frame", nil, scrollFrame)
  scrollChild:SetWidth(FRAME_W - 60)
  scrollChild:SetHeight(ROW_H * MAX_ROWS)
  scrollFrame:SetScrollChild(scrollChild)
  scrollFrame:SetScript("OnMouseWheel", function(self, delta)
    local maxOffset = math.max(0, lastTotal - MAX_ROWS)
    scrollOffset = math.max(0, math.min(maxOffset, scrollOffset - delta * 3))
    GMF.UI.refresh()
  end)
  for i = 1, MAX_ROWS do rows[i] = makeRow(i) end

  els.overview = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  els.overview:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -82)
  els.overview:SetWidth(FRAME_W - 40)
  els.overview:SetJustifyH("LEFT")

  els.exportBox = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
  els.exportBox:SetMultiLine(true)
  els.exportBox:SetWidth(FRAME_W - 44)
  els.exportBox:SetHeight(FRAME_H - 140)
  els.exportBox:SetPoint("TOPLEFT", frame, "TOPLEFT", 20, -84)
  els.exportBox:SetAutoFocus(false)
  els.exportBox:SetFontObject("ChatFontNormal")
  els.exportBox:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  local exportHint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  exportHint:SetPoint("BOTTOMLEFT", els.exportBox, "TOPLEFT", 0, 4)
  exportHint:SetText(GMF.L.EXPORT_HINT)

  els.detail = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  els.detail:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 22)
  els.detail:SetWidth(FRAME_W - 40)

  els.footer = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  els.footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 8)

  GMF.UI.refresh()
end
