-- Frame.lua — the /gmf window itself: Overview/Kills/Deaths/Players/Zones/
-- Classes/Export tabs, sortable/filterable lists, detail line, chat list and
-- export text; builds lazily on first open and auto-refreshes on new events.
GMF.UI = GMF.UI or {}

-- PvP "blood & war" theme: near-black blood-red window, red edge, dark metal
-- title bar with the addon icon, red hover highlights, parchment text.
-- Colors are read from settings (themeAccent RRGGBB, themeBgAlpha) with
-- blood-red defaults; GMF.UI.refreshTheme() rebuilds this table.
local unpack = unpack or table.unpack

local function hexToRGB(hex)
  if type(hex) ~= "string" or #hex ~= 6 then return nil end
  local r = tonumber(hex:sub(1, 2), 16)
  local g = tonumber(hex:sub(3, 4), 16)
  local b = tonumber(hex:sub(5, 6), 16)
  if not r or not g or not b then return nil end
  return r / 255, g / 255, b / 255
end

local THEME = {
  bg       = { 0.10, 0.01, 0.02, 0.94 },
  border   = { 0.85, 0.12, 0.08, 1.0 },
  titleBg  = { 0.30, 0.02, 0.03, 1.0 },
  accent   = { 0.85, 0.15, 0.10, 0.50 },
  buttonBg = { 0.20, 0.03, 0.04, 1.0 },
  text     = { 1.00, 0.82, 0.55 },
  dim      = { 0.80, 0.45, 0.35 },
  head     = { 1.00, 0.35, 0.25 },
  kill     = { 0.30, 0.95, 0.35 },
  death    = { 0.95, 0.25, 0.18 },
}

function GMF.UI.refreshTheme()
  local s = {}
  if GMF.Store and GMF.Store.settings then
    local ok, settings = pcall(GMF.Store.settings)
    if ok and type(settings) == "table" then s = settings end
  end
  local accent = hexToRGB(s.themeAccent) or { 0.85, 0.12, 0.08 }
  local alpha = tonumber(s.themeBgAlpha) or 0.94
  if alpha < 0 or alpha > 1 then alpha = 0.94 end
  THEME.bg       = { 0.10 * accent[1], 0.01 * accent[2], 0.02 * accent[3], alpha }
  THEME.border   = { accent[1], accent[2], accent[3], 1.0 }
  THEME.titleBg  = { 0.35 * accent[1], 0.02 * accent[2], 0.03 * accent[3], 1.0 }
  THEME.accent   = { accent[1], accent[2], accent[3], 0.50 }
  THEME.buttonBg = { 0.25 * accent[1], 0.03 * accent[2], 0.04 * accent[3], 1.0 }
  THEME.text     = { 1.00, 0.82, 0.55 }
  THEME.dim      = { 0.80, 0.45, 0.35 }
  THEME.head     = { accent[1], 0.35 * accent[2] + 0.25, 0.25 * accent[3] }
  THEME.kill     = { 0.30, 0.95, 0.35 }
  THEME.death    = { 0.95, 0.25, 0.18 }
end

local MIN_W, MIN_H = 460, 320
local MAX_W, MAX_H = 1100, 900
local FRAME_W, FRAME_H = 620, 480
local TITLE_H = 28
local ROW_H, MAX_ROWS, MAX_COLS = 18, 20, 8

local frame, titleBar, scrollFrame, scrollChild, popup, factionIconTex
local tabButtons = {}
local headerButtons = {}
local dropdowns = {}
local rows = {}
local els = {}
local scrollOffset, lastTotal, lastTab = 0, 0, nil
local popupKey = nil

local CHECK_UP = "Interface\\Buttons\\UI-CheckBox-Up"
local CHECK_ON = "Interface\\Buttons\\UI-CheckBox-Check"
local CHECK_HL = "Interface\\Buttons\\UI-CheckBox-Highlight"
local BG_TEX   = "Interface\\DialogFrame\\UI-DialogBox-Background"
local EDGE_TEX = "Interface\\Tooltips\\UI-Tooltip-Border"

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
    { "name", "Name", 120 }, { "class", "Class", 80 }, { "faction", "Faction", 70 },
    { "level", "Lvl", 40 }, { "kills", "Kills", 52 }, { "deaths", "Deaths", 58 }, { "kd", "K/D", 52 },
  },
  zones = {
    { "name", "Zone", 190 }, { "kills", "Kills", 90 }, { "deaths", "Deaths", 90 }, { "kd", "K/D", 80 },
  },
  classes = {
    { "name", "Class", 150 }, { "kills", "Kills", 90 }, { "deaths", "Deaths", 90 }, { "kd", "K/D", 80 },
  },
}

local function fmtKD(k, d)
  if (k or 0) + (d or 0) == 0 then return "-" end
  return string.format("%.2f", (k or 0) / math.max(1, d or 0))
end
GMF.UI.fmtKD = fmtKD

-- display name of an event row: the recorded name, else the killer/hitters of
-- a death (rows recorded before the killer-pseudo feature have an empty name)
local function eventDisplayName(e)
  if e.name and e.name ~= "" then return e.name end
  if e.killer and e.killer ~= "" then return e.killer end
  if e.hitters and type(e.hitters[1]) == "string" and e.hitters[1] ~= "" then return e.hitters[1] end
  return nil
end
GMF.UI.eventDisplayName = eventDisplayName

local function cellText(e, key, tab)
  if tab == "kills" or tab == "deaths" then
    if key == "t" then return GMF.date("%m-%d %H:%M", e.t or 0) end
    local v = key == "name" and eventDisplayName(e) or e[key]
    return tostring(v ~= nil and v ~= "" and v or "-")
  end
  if key == "kd" then return fmtKD(e.kills, e.deaths) end
  return tostring(e[key] ~= nil and e[key] ~= "" and e[key] or "-")
end
GMF.UI.cellText = cellText

-------------------------------------------------------------------------------
-- graphics helpers: class colors, faction banner icons, skull marker for
-- nemeses. Icons are embedded as |T texture tags in the text (FontStrings
-- honor them); every lookup is nil-safe so an unknown class/faction or a
-- missing RAID_CLASS_COLORS table just renders plain text.
-------------------------------------------------------------------------------

local SKULL_ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
local FACTION_ICON = {
  Alliance = "Interface\\Icons\\INV_BannerPVP_02",
  Horde = "Interface\\Icons\\INV_BannerPVP_01",
}

local CLASS_FILES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID", "DEATHKNIGHT" }
local CLASS_FILE_BY_NAME = {}
for _, cf in ipairs(CLASS_FILES) do
  CLASS_FILE_BY_NAME[cf] = cf
  local loc = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cf] or cf
  CLASS_FILE_BY_NAME[loc] = cf
end
-- enUS fallback names (the localized tables can be missing on the client)
CLASS_FILE_BY_NAME.Warrior = "WARRIOR"
CLASS_FILE_BY_NAME.Paladin = "PALADIN"
CLASS_FILE_BY_NAME.Hunter = "HUNTER"
CLASS_FILE_BY_NAME.Rogue = "ROGUE"
CLASS_FILE_BY_NAME.Priest = "PRIEST"
CLASS_FILE_BY_NAME.Shaman = "SHAMAN"
CLASS_FILE_BY_NAME.Mage = "MAGE"
CLASS_FILE_BY_NAME.Warlock = "WARLOCK"
CLASS_FILE_BY_NAME.Druid = "DRUID"
CLASS_FILE_BY_NAME["Death Knight"] = "DEATHKNIGHT"

-- class colorStr for a stored class name (localized or classFile), nil when unknown
function GMF.UI.classColor(className)
  if type(className) ~= "string" or className == "" or GMF.isSecret(className) then return nil end
  local cf = CLASS_FILE_BY_NAME[className] or CLASS_FILE_BY_NAME[className:upper()]
  local rc = cf and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cf] or nil
  if rc and type(rc.colorStr) == "string" then return rc.colorStr end
  return nil
end

-- banner icon path for a faction, nil when unknown/secret
function GMF.UI.factionIcon(faction)
  if type(faction) ~= "string" or GMF.isSecret(faction) then return nil end
  return FACTION_ICON[faction]
end

local function iconTag(path, size)
  return "|T" .. path .. ":" .. size .. ":" .. size .. ":0:0:64:64:0:0:64:64|t"
end

-- RGBA table -> "|cffRRGGBB" color tag for FontString text
function GMF.UI.colorTag(rgb)
  local function ch(v)
    local n = math.floor((v or 1) * 255 + 0.5)
    if n < 0 then n = 0 elseif n > 255 then n = 255 end
    return string.format("%02x", n)
  end
  return "|cff" .. ch(rgb and rgb[1]) .. ch(rgb and rgb[2]) .. ch(rgb and rgb[3])
end

-- decorated name cell: skull for nemeses + class color
function GMF.UI.nameDisplay(name, class, isNemesis)
  local s = tostring(name or "-")
  if isNemesis then s = iconTag(SKULL_ICON, 14) .. " " .. s end
  local c = GMF.UI.classColor(class)
  if c then s = "|c" .. c .. s .. "|r" end
  return s
end

-- cell text with icon/color decorations for the name and faction columns
function GMF.UI.cellDisplay(e, key, tab)
  local base = cellText(e, key, tab)
  if key == "name" then
    local dispName = (tab == "kills" or tab == "deaths") and eventDisplayName(e) or e.name
    if dispName and dispName ~= "" and dispName ~= "-" then
      local cls = (tab == "classes") and e.name or e.class
      local nem = false
      if GMF.Nemesis and (tab == "players" or tab == "deaths") then
        nem = GMF.Nemesis.isNemesis(dispName)
      end
      return GMF.UI.nameDisplay(dispName, cls, nem)
    end
    return base
  end
  if key == "faction" then
    local ic = GMF.UI.factionIcon(e.faction)
    if ic and base ~= "-" then return iconTag(ic, 14) .. " " .. base end
  end
  return base
end

-- filter dropdown option label: faction banner icon / class color
function GMF.UI.optionLabel(key, opt)
  if key == "factions" then
    local ic = GMF.UI.factionIcon(opt)
    if ic then return iconTag(ic, 14) .. " " .. opt end
  elseif key == "classes" then
    local c = GMF.UI.classColor(opt)
    if c then return "|c" .. c .. opt .. "|r" end
  end
  local f = GMF.UI.FILTERS[key]
  if f and f.labels and f.labels[opt] then return f.labels[opt] end
  return opt
end

-- sort key for a row of `tab` under column `col` (numbers for numeric columns,
-- strings otherwise; K/D is computed for aggregate tabs)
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

-- does an event row pass the current search + faction/class/where filters?
function GMF.UI.matchesEvent(e)
  local s = GMF.UI.state
  if not GMF.UI.setAllows(s.factions, e.faction) then return false end
  if not GMF.UI.setAllows(s.classes, e.class) then return false end
  if not GMF.UI.setAllows(s.contexts, e.context) then return false end
  if s.search ~= "" and not string.find(string.lower(eventDisplayName(e) or ""), string.lower(s.search), 1, true) then
    return false
  end
  return true
end

-- does a player row pass the current search + faction/class filters?
function GMF.UI.matchesPlayer(p)
  local s = GMF.UI.state
  if not GMF.UI.setAllows(s.factions, p.faction) then return false end
  if not GMF.UI.setAllows(s.classes, p.class) then return false end
  if s.search ~= "" and not string.find(string.lower(p.name or ""), string.lower(s.search), 1, true) then
    return false
  end
  return true
end

-- rows shown on a list tab: the matching events/players/zones/classes,
-- sorted by the current sort column/direction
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

-------------------------------------------------------------------------------
-- Overview dashboard: stat cards (Kills/Deaths/K/D/Best streak) across the
-- top, then decorated body sections — Nemeses (skull + class color), Top
-- zones, Recent activity (colored KILL/DEATH tags) — and one dimmed help
-- hint. The content is built by pure functions (overviewModel, eventLine,
-- overviewText, overviewCards) so tests assert it without a rendered frame;
-- the pane render below only feeds the widgets.
-------------------------------------------------------------------------------

local OV_NEMESES, OV_ZONES, OV_RECENT = 4, 3, 6

-- the overview's data: totals, top nemeses, top zones, most recent events
function GMF.UI.overviewModel()
  local t = GMF.Store.totals() or {}
  local db = GMF.Store.db()
  local evs = GMF.Store.events()
  local model = {
    kills = t.kills or 0,
    deaths = t.deaths or 0,
    kd = fmtKD(t.kills, t.deaths),
    streak = t.streak or 0,
    bestStreak = t.bestStreak or 0,
    nemeses = {},
    zones = {},
    recent = {},
    empty = #evs == 0,
  }
  if GMF.Nemesis and GMF.Nemesis.list then
    model.nemeses = GMF.Nemesis.list(OV_NEMESES)
  end
  local zl = {}
  for name, z in pairs(db.zones or {}) do
    zl[#zl + 1] = { name = name, kills = z.kills or 0, deaths = z.deaths or 0 }
  end
  table.sort(zl, function(a, b)
    local sa, sb = a.kills + a.deaths, b.kills + b.deaths
    if sa == sb then return tostring(a.name) < tostring(b.name) end
    return sa > sb
  end)
  for i = 1, math.min(OV_ZONES, #zl) do model.zones[i] = zl[i] end
  for i = math.max(1, #evs - OV_RECENT + 1), #evs do
    model.recent[#model.recent + 1] = evs[i]
  end
  return model
end

-- one recent-activity line: time, colored KILL/DEATH tag, class-colored name
-- (skull when the name is a nemesis), level, zone, context
function GMF.UI.eventLine(e)
  local name = eventDisplayName(e) or "?"
  local nem = GMF.Nemesis and GMF.Nemesis.isNemesis(name) or false
  local tag = e.type == "kill" and GMF.L.KILL_TAG or GMF.L.DEATH_TAG
  local tagColor = e.type == "kill" and THEME.kill or THEME.death
  return string.format("%s  %s  %s  L%s  %s  [%s]",
    GMF.date("%m-%d %H:%M", e.t or 0),
    GMF.UI.colorTag(tagColor) .. tag .. "|r",
    GMF.UI.nameDisplay(name, e.class, nem),
    tostring(e.level or "?"),
    tostring(e.zone or "?"),
    tostring(e.context or "?"))
end

local function section(title)
  return GMF.UI.colorTag(THEME.head) .. title .. "|r"
end

-- the overview body text: nemeses, top zones, recent activity, help hint
function GMF.UI.overviewText()
  local m = GMF.UI.overviewModel()
  local lines = {}
  if m.empty then
    lines[#lines + 1] = GMF.L.EMPTY
  else
    if #m.nemeses > 0 then
      lines[#lines + 1] = section(GMF.L.SEC_NEMESES)
      for _, n in ipairs(m.nemeses) do
        lines[#lines + 1] = GMF.UI.nameDisplay(n.name, n.class, true)
          .. "  " .. string.format(GMF.L.NEMESIS_COUNT, n.deaths or 0)
      end
      lines[#lines + 1] = ""
    end
    if #m.zones > 0 then
      lines[#lines + 1] = section(GMF.L.SEC_ZONES)
      for _, z in ipairs(m.zones) do
        lines[#lines + 1] = string.format(GMF.L.ZONE_LINE, z.name, z.kills, z.deaths, fmtKD(z.kills, z.deaths))
      end
      lines[#lines + 1] = ""
    end
    lines[#lines + 1] = section(GMF.L.SEC_RECENT)
    for _, e in ipairs(m.recent) do
      lines[#lines + 1] = GMF.UI.eventLine(e)
    end
  end
  lines[#lines + 1] = ""
  lines[#lines + 1] = GMF.UI.colorTag(THEME.dim) .. GMF.L.HELP_HINT .. "|r"
  return table.concat(lines, "\n")
end

-- the stat cards across the top of the overview: { label, value, color }
function GMF.UI.overviewCards()
  local t = GMF.Store.totals() or {}
  return {
    { label = GMF.L.STAT_KILLS,  value = tostring(t.kills or 0),      color = THEME.kill },
    { label = GMF.L.STAT_DEATHS, value = tostring(t.deaths or 0),     color = THEME.death },
    { label = GMF.L.STAT_KD,     value = fmtKD(t.kills, t.deaths),    color = THEME.text },
    { label = GMF.L.STAT_STREAK, value = tostring(t.bestStreak or 0), color = THEME.head },
  }
end

-- the export report (statistics + raw events) is built by GMF.Export
-- (Data/Export.lua); exposed here so /gmf export can print the same text to
-- chat so it can be copied straight from the chat log
GMF.UI.exportText = function() return GMF.Export.build() end

-- "Share nemeses" button handler (also used by /gmf nemesis share): send the
-- top nemeses to guild/party over addon comms and report the result in chat
function GMF.UI.shareNemeses(limit)
  limit = tonumber(limit) or 10
  if not (GMF.Comms and GMF.Comms.sendNemesisList) then
    GMF.print(GMF.L.SHARE_LIST_NO_COMMS)
    return
  end
  local n, info = GMF.Comms.sendNemesisList(math.floor(limit))
  if n == nil then
    if info == "unregistered" then
      GMF.print(GMF.L.SHARE_LIST_UNREGISTERED)
    else
      GMF.print(GMF.L.SHARE_LIST_NO_CHANNEL)
    end
  elseif n == 0 then
    GMF.print(string.format(GMF.L.SHARE_LIST_NONE, GMF.Nemesis.threshold()))
  else
    GMF.print(string.format(GMF.L.SHARE_LIST_SENT, tostring(info), n))
  end
end

function GMF.UI.showDetail(e)
  if not els.detail or not e then return end
  if e.type then
    els.detail:SetText(string.format(GMF.L.EVENT, e.type, eventDisplayName(e) or "?", e.class or GMF.L.UNKNOWN, e.level or "?", e.zone or "?", e.subzone or "", e.context))
  else
    els.detail:SetText(string.format(GMF.L.DETAIL_PLAYER, e.name or "?", e.faction or "?", e.class or GMF.L.UNKNOWN, e.level or "?", e.kills or 0, e.deaths or 0, fmtKD(e.kills, e.deaths)))
  end
end

-------------------------------------------------------------------------------
-- filter dropdowns: multi-select checkbox popups (empty set = "all")
-------------------------------------------------------------------------------

local closePopup, openPopup, toggleOption

local function classOptions()
  local list = {}
  for name in pairs(GMF.Store.db().classes) do table.insert(list, name) end
  table.sort(list)
  return list
end

local function displayLabel(key, opt)
  local f = GMF.UI.FILTERS[key]
  if f and f.labels and f.labels[opt] then return f.labels[opt] end
  return opt
end

local function summaryFor(key)
  local set = GMF.UI.state[key]
  local options = dropdowns[key] and dropdowns[key].options() or {}
  if type(set) ~= "table" or next(set) == nil then return "All" end
  local names, n = {}, 0
  for _, o in ipairs(options) do
    if set[o] then
      table.insert(names, displayLabel(key, o))
      n = n + 1
    end
  end
  if n == 0 then return "All" end
  if #names <= 2 then return table.concat(names, ", ") end
  return n .. " selected"
end

local function makePopupRow(parent, i)
  local row = CreateFrame("Button", nil, parent)
  row:SetSize(176, 20)
  row:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, -(i - 1) * 20 - 6)
  local bg = row:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(row)
  bg:SetColorTexture(unpack(THEME.buttonBg))
  local hl = row:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(row)
  hl:SetColorTexture(unpack(THEME.accent))
  local cb = CreateFrame("Button", nil, row)
  cb:SetSize(16, 16)
  cb:SetPoint("LEFT", row, "LEFT", 2, 0)
  cb:SetNormalTexture(CHECK_UP)
  cb:SetHighlightTexture(CHECK_HL)
  cb:EnableMouse(false)
  row.cb = cb
  local label = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  label:SetPoint("LEFT", cb, "RIGHT", 5, 0)
  label:SetTextColor(unpack(THEME.text))
  row.label = label
  return row
end

toggleOption = function(key, opt)
  local s = GMF.UI.state
  local old = s[key]
  if type(old) ~= "table" then old = {} end
  local newSet = {}
  for k, v in pairs(old) do newSet[k] = v end
  local options = dropdowns[key] and dropdowns[key].options() or {}
  if next(old) == nil then
    -- was "all": materialize every option, then drop the clicked one
    for _, o in ipairs(options) do newSet[o] = true end
    newSet[opt] = nil
  else
    if newSet[opt] then newSet[opt] = nil else newSet[opt] = true end
    local all = true
    for _, o in ipairs(options) do
      if not newSet[o] then all = false break end
    end
    if all then newSet = {} end
  end
  GMF.UI.set({ [key] = newSet })
  -- reopen the popup so the checkbox states refresh
  if popupKey == key and dropdowns[key] and dropdowns[key].anchor then
    closePopup()
    openPopup(key, dropdowns[key].anchor, dropdowns[key].options())
  end
end

GMF.UI._toggleOption = function(key, opt) toggleOption(key, opt) end

closePopup = function()
  if popup then popup:Hide() end
  popupKey = nil
end

openPopup = function(key, anchor, options)
  if popupKey == key and popup and popup:IsShown() then
    closePopup()
    return
  end
  popupKey = key
  if dropdowns[key] then dropdowns[key].anchor = anchor end
  for _, r in ipairs(popup.rows) do r:Hide() end
  popup:SetWidth(196)
  popup:SetHeight(#options * 20 + 14)
  popup:ClearAllPoints()
  popup:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  for i, opt in ipairs(options) do
    local row = popup.rows[i]
    if not row then
      row = makePopupRow(popup, i)
      popup.rows[i] = row
    end
    row:Show()
    row.key = key
    row.opt = opt
    row.label:SetText(GMF.UI.optionLabel(key, opt))
    local allowed = GMF.UI.setAllows(GMF.UI.state[key], opt)
    row.checked = allowed
    row.cb:SetNormalTexture(allowed and CHECK_ON or CHECK_UP)
    row:SetScript("OnClick", function() toggleOption(row.key, row.opt) end)
  end
  popup:Show()
end

-------------------------------------------------------------------------------
-- list rendering (pooled rows, mouse-wheel scroll)
-------------------------------------------------------------------------------

local function layoutHeaders(cols)
  local x = 14
  for i = 1, MAX_COLS do
    local b = headerButtons[i]
    if i <= #cols then
      local col = cols[i]
      b:Show()
      b:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -(TITLE_H + 58))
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
    fs:SetText(GMF.UI.cellDisplay(e, col[1], tab))
    x = x + col[3] + 4
  end
  for i = #cols + 1, MAX_COLS do row.texts[i]:SetText("") end
end

-- paint a list tab: headers + the pooled rows for the current scroll offset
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

-- the overview's stat-card widgets (label + value per card), created in init
local OV_CARDS = 4
local OV_CARD_KEYS = {}
for i = 1, OV_CARDS do
  OV_CARD_KEYS[#OV_CARD_KEYS + 1] = "ovCardL" .. i
  OV_CARD_KEYS[#OV_CARD_KEYS + 1] = "ovCardV" .. i
end

-- every widget a pane can show (scrollFrame + the column headers are handled
-- separately): the pane machine hides this whole set, then shows the current
-- pane's widgets
local PANE_ELS = {
  "overview", "exportBox", "debugBox", "exportHint", "exportStatus",
  "debugHint", "exportSaveBtn", "debugSaveBtn", "debugCopyBtn", "shareBtn",
}
for _, k in ipairs(OV_CARD_KEYS) do PANE_ELS[#PANE_ELS + 1] = k end

-- the pane table: the single tab -> visible-widgets mapping. The list tabs
-- (kills/deaths/players/zones/classes) are not listed here: they share the
-- list pane (scrollFrame + renderList; the "Share nemeses" button shows on
-- the Players tab only)
local OVERVIEW_SHOW = { "overview" }
for _, k in ipairs(OV_CARD_KEYS) do OVERVIEW_SHOW[#OVERVIEW_SHOW + 1] = k end

local PANES = {
  overview = {
    show = OVERVIEW_SHOW,
    render = function()
      local cards = GMF.UI.overviewCards()
      for i = 1, OV_CARDS do
        els["ovCardL" .. i]:SetText(cards[i].label)
        els["ovCardV" .. i]:SetText(GMF.UI.colorTag(cards[i].color) .. cards[i].value .. "|r")
      end
      els.overview:SetText(GMF.UI.overviewText())
    end,
  },
  export = {
    show = { "exportBox", "exportHint", "exportSaveBtn", "exportStatus" },
    render = function()
      els.exportBox:SetText(GMF.Export.build())
      els.exportStatus:SetText(GMF.Export.statusText("GMF_EXPORT"))
      if els.exportBox.SetCursorPosition then els.exportBox:SetCursorPosition(0) end
    end,
  },
  debug = {
    show = { "debugBox", "debugHint", "debugSaveBtn", "debugCopyBtn" },
    render = function() GMF.UI.fillDebugBox() end,
  },
}

-- repaint the whole window for the current tab: tab highlight + dropdown
-- labels, one hide pass over every pane widget (the reset transition), then
-- the current pane's widgets + content
function GMF.UI.refresh()
  if not frame then return end
  local s = GMF.UI.state
  -- title-bar faction banner (re-read: the faction can be Secret early at login)
  if factionIconTex then
    local f = UnitFactionGroup and UnitFactionGroup("player") or nil
    if GMF.isSecret(f) then f = nil end
    local ic = GMF.UI.factionIcon(f)
    if ic then
      factionIconTex:SetTexture(ic)
      factionIconTex:Show()
    else
      factionIconTex:Hide()
    end
  end
  for id, b in pairs(tabButtons) do
    if id == s.tab then b:LockHighlight() else b:UnlockHighlight() end
  end
  for key, d in pairs(dropdowns) do
    d.btn:SetText(d.label .. ": " .. summaryFor(key))
  end
  if els.detail then els.detail:SetText("") end
  for _, k in ipairs(PANE_ELS) do els[k]:Hide() end
  for i = 1, MAX_COLS do headerButtons[i]:Hide() end
  scrollFrame:Hide()
  local pane = PANES[s.tab]
  if pane then
    for _, k in ipairs(pane.show) do els[k]:Show() end
    if pane.render then pane.render() end
  else
    -- list pane: the "Share nemeses" button lives on the Players tab
    -- (top-right of the filter row, where the Export/Debug tabs put their
    -- "Save to file")
    if s.tab == "players" then els.shareBtn:Show() end
    scrollFrame:Show()
    renderList(s.tab)
  end
end

-- test hook: direct access to a pane widget by key
function GMF.UI._el(k) return els[k] end

-- test hook: which pane widgets the pane machine currently shows
function GMF.UI._shownPanes()
  local shown = {}
  for _, k in ipairs(PANE_ELS) do
    if els[k] and els[k]:IsShown() then shown[k] = true end
  end
  shown.scrollFrame = scrollFrame ~= nil and scrollFrame:IsShown() or false
  return shown
end

-- Debug tab content: the full diagnostic dump (version, capture counters,
-- per-frame counts, hook state, every captured raw chat line) — selectable and
-- copyable so it can be pasted to the developer
function GMF.UI.debugText()
  if GMF.ChatCombat and GMF.ChatCombat.debugText then
    return table.concat(GMF.ChatCombat.debugText(), "\n")
  end
  return "GMF.ChatCombat missing"
end

-- fill the Debug tab box with the dump, opening at the top. Guarded: if
-- building the dump throws (client quirk, secret value, ...), the error text
-- goes into the box instead — the box must never render empty, because it is
-- the thing the user copies when reporting an error
function GMF.UI.fillDebugBox()
  if not els.debugBox then return end
  local ok, text = pcall(GMF.UI.debugText)
  els.debugBox:SetText(ok and text or ("Failed to build the debug dump: " .. tostring(text)))
  if els.debugBox.SetCursorPosition then els.debugBox:SetCursorPosition(0) end
end

-- "Copy all" on the Debug tab: WoW addons cannot write the OS clipboard, so
-- the button refreshes the dump into the box, focuses it and selects all text
-- — a single Ctrl+C then copies the whole dump
function GMF.UI.copyDebug()
  GMF.UI.fillDebugBox()
  if not els.debugBox then return end
  els.debugBox:SetFocus()
  els.debugBox:HighlightText()
  GMF.print(GMF.L.DEBUG_COPIED)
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
  closePopup()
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
    GMF.print(string.format(GMF.L.EVENT, e.type, eventDisplayName(e) or "?", e.class or GMF.L.UNKNOWN, e.level or "?", e.zone or "?", e.subzone or "", e.context))
  end
end


-- the search box shows its hint inside the edit field itself: these helpers
-- own the hint <-> value mapping so the box scripts cannot desync from
-- state.search (typing the hint text literally still means "no filter")
local function isSearchHint(box)
  return (box:GetText() or "") == GMF.L.SEARCH_HINT
end
local function searchValue(box)
  local txt = box:GetText() or ""
  if txt == GMF.L.SEARCH_HINT then return "" end
  return txt
end

-------------------------------------------------------------------------------
-- window construction
-------------------------------------------------------------------------------

local function themedBackdrop()
  return {
    bgFile = BG_TEX,
    edgeFile = EDGE_TEX,
    tile = true, tileSize = 16, edgeSize = 16,
    insets = { left = 6, right = 6, top = 6, bottom = 6 },
  }
end

-- plain themed button (tabs, filter dropdowns): dark metal fill + red hover
local function themedButton(parent, w, h)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(b)
  bg:SetColorTexture(unpack(THEME.buttonBg))
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(b)
  hl:SetColorTexture(unpack(THEME.accent))
  b:SetNormalFontObject("GameFontNormalSmall")
  local fs = b.GetFontString and b:GetFontString()
  if fs and fs.SetTextColor then fs:SetTextColor(unpack(THEME.text)) end
  return b
end

local function makeRow(i)
  local row = CreateFrame("Button", nil, scrollChild)
  row:SetWidth(FRAME_W - 60)
  row:SetHeight(ROW_H)
  row:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, -(i - 1) * ROW_H)
  local hl = row:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(row)
  hl:SetColorTexture(unpack(THEME.accent))
  row.texts = {}
  for c = 1, MAX_COLS do
    local fs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", row, "TOPLEFT", 4, -3)
    fs:SetTextColor(unpack(THEME.text))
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
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(b)
  hl:SetColorTexture(unpack(THEME.accent))
  b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  b.label:SetPoint("LEFT", b, "LEFT", 2, 0)
  b.label:SetTextColor(unpack(THEME.head))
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

local function layoutTabs()
  local w = frame:GetWidth()
  if GMF.isSecret(w) or type(w) ~= "number" or w <= 0 then w = FRAME_W end
  local tabW = (w - 24) / #GMF.UI.TABS
  for i, id in ipairs(GMF.UI.TABS) do
    local b = tabButtons[id]
    b:SetPoint("TOPLEFT", frame, "TOPLEFT", 12 + (i - 1) * tabW, -(TITLE_H + 6))
    b:SetWidth(tabW - 4)
  end
end

local function makeFilterButton(x, w, key)
  local def = GMF.UI.FILTERS[key]
  local b = themedButton(frame, w, 20)
  b:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -(TITLE_H + 34))
  b:SetScript("OnClick", function() openPopup(key, b, def.options or classOptions()) end)
  dropdowns[key] = {
    btn = b,
    label = def.label,
    options = function() return def.options or classOptions() end,
    anchor = b,
  }
  return b
end

-- build the /gmf window (lazily on first open via GMF.UI.apply): title bar,
-- tabs, filter dropdowns, pooled list rows, overview/export/debug panes
function GMF.UI.init()
  if frame then return end
  frame = CreateFrame("Frame", "GankMemoryForeverFrame", UIParent, "BackdropTemplate")
  frame:SetFrameStrata("DIALOG")
  frame:SetWidth(FRAME_W)
  frame:SetHeight(FRAME_H)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  frame:SetBackdrop(themedBackdrop())
  frame:SetBackdropColor(unpack(THEME.bg))
  frame:SetBackdropBorderColor(unpack(THEME.border))
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function() frame:StartMoving() end)
  frame:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)
  frame:Hide()

  -- title bar: icon + title + close; dragging the bar moves the window
  titleBar = CreateFrame("Frame", nil, frame, "BackdropTemplate")
  titleBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  titleBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
  titleBar:SetHeight(TITLE_H)
  titleBar:SetBackdrop(themedBackdrop())
  titleBar:SetBackdropColor(unpack(THEME.titleBg))
  titleBar:SetBackdropBorderColor(unpack(THEME.border))
  titleBar:EnableMouse(true)
  titleBar:SetMovable(true)
  titleBar:RegisterForDrag("LeftButton")
  titleBar:SetScript("OnDragStart", function() frame:StartMoving() end)
  titleBar:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)

  local titleIcon = titleBar:CreateTexture(nil, "ARTWORK")
  titleIcon:SetTexture(GMF.ICON)
  titleIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  titleIcon:SetSize(18, 18)
  titleIcon:SetPoint("LEFT", titleBar, "LEFT", 6, 0)
  local title = titleBar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("LEFT", titleIcon, "RIGHT", 6, 0)
  title:SetText("GankMemoryForever")
  title:SetTextColor(unpack(THEME.text))
  -- the player's own faction banner next to the title
  factionIconTex = titleBar:CreateTexture(nil, "ARTWORK")
  factionIconTex:SetSize(16, 16)
  factionIconTex:SetPoint("LEFT", title, "RIGHT", 6, 0)
  local close = CreateFrame("Button", nil, titleBar, "UIPanelCloseButton")
  close:SetPoint("RIGHT", titleBar, "RIGHT", -2, -2)
  close:SetScript("OnClick", function() GMF.UI.toggle(false) end)

  -- tab strip
  local labels = {
    overview = GMF.L.TAB_OVERVIEW, kills = GMF.L.TAB_KILLS, deaths = GMF.L.TAB_DEATHS,
    players = GMF.L.TAB_PLAYERS, zones = GMF.L.TAB_ZONES, classes = GMF.L.TAB_CLASSES,
    export = GMF.L.TAB_EXPORT, debug = GMF.L.TAB_DEBUG,
  }
  for _, id in ipairs(GMF.UI.TABS) do
    local b = themedButton(frame, 80, 20)
    b:SetText(labels[id])
    b:SetScript("OnClick", function() GMF.UI.set({ tab = id }) end)
    tabButtons[id] = b
  end
  layoutTabs()

  -- filter row: search box + multi-select dropdowns
  local search = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
  search:SetSize(130, 20)
  search:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -(TITLE_H + 34))
  search:SetAutoFocus(false)
  search:SetText(GMF.L.SEARCH_HINT)
  search:SetScript("OnEditFocusGained", function(self)
    if isSearchHint(self) then self:SetText("") end
    self:HighlightText()
  end)
  search:SetScript("OnEditFocusLost", function(self)
    if self:GetText() == "" then self:SetText(GMF.L.SEARCH_HINT) end
  end)
  search:SetScript("OnTextChanged", function(self)
    GMF.UI.set({ search = searchValue(self) })
  end)
  GMF.UI._search = search -- test hook

  makeFilterButton(150, 104, "factions")
  makeFilterButton(260, 104, "classes")
  makeFilterButton(370, 104, "contexts")

  for i = 1, MAX_COLS do headerButtons[i] = makeHeaderButton(i) end

  scrollFrame = CreateFrame("ScrollFrame", nil, frame)
  scrollFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -(TITLE_H + 86))
  scrollFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -36, 44)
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

  -- overview stat cards: dim label over a colored value, one row of 4
  for i = 1, OV_CARDS do
    local x = 16 + (i - 1) * 128
    local lab = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lab:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -(TITLE_H + 90))
    lab:SetTextColor(unpack(THEME.dim))
    local val = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    val:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -(TITLE_H + 102))
    els["ovCardL" .. i] = lab
    els["ovCardV" .. i] = val
  end

  els.overview = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  els.overview:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -(TITLE_H + 124))
  els.overview:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -16, -(TITLE_H + 124))
  els.overview:SetJustifyH("LEFT")
  els.overview:SetTextColor(unpack(THEME.text))

  els.exportBox = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
  els.exportBox:SetMultiLine(true)
  els.exportBox:SetPoint("TOPLEFT", frame, "TOPLEFT", 20, -(TITLE_H + 92))
  els.exportBox:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -20, 46)
  els.exportBox:SetAutoFocus(false)
  els.exportBox:SetFontObject("ChatFontNormal")
  els.exportBox:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  els.exportHint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  els.exportHint:SetPoint("BOTTOMLEFT", els.exportBox, "TOPLEFT", 0, 4)
  els.exportHint:SetText(GMF.L.EXPORT_HINT)
  els.exportHint:SetTextColor(unpack(THEME.dim))
  -- where the last "Save to file" wrote the export (both SavedVariables files)
  els.exportStatus = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  els.exportStatus:SetPoint("BOTTOMRIGHT", els.exportBox, "TOPRIGHT", 0, 4)
  els.exportStatus:SetText(GMF.Export.statusText("GMF_EXPORT"))
  els.exportStatus:SetTextColor(unpack(THEME.dim))

  -- Debug tab: copyable diagnostic dump (same box pattern as Export)
  els.debugBox = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
  els.debugBox:SetMultiLine(true)
  els.debugBox:SetPoint("TOPLEFT", frame, "TOPLEFT", 20, -(TITLE_H + 92))
  els.debugBox:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -20, 46)
  els.debugBox:SetAutoFocus(false)
  els.debugBox:SetFontObject("ChatFontNormal")
  els.debugBox:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  els.debugHint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  els.debugHint:SetPoint("BOTTOMLEFT", els.debugBox, "TOPLEFT", 0, 4)
  els.debugHint:SetText(GMF.L.DEBUG_HINT)
  els.debugHint:SetTextColor(unpack(THEME.dim))
  els.debugBox:Hide()
  els.exportHint:Hide()
  els.debugHint:Hide()

  -- "Save to file" buttons on the Export/Debug tabs: write the text into the
  -- addon's SavedVariables, i.e. the on-disk WTF\SavedVariables file the user
  -- can open and share (the game offers no file picker to addons)
  els.exportSaveBtn = themedButton(frame, 130, 20)
  els.exportSaveBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -(TITLE_H + 34))
  els.exportSaveBtn:SetText("Save to file")
  els.exportSaveBtn:SetScript("OnClick", function()
    GMF.Export.save("GMF_EXPORT", GMF.Export.build())
    if frame then GMF.UI.refresh() end
  end)
  els.debugSaveBtn = themedButton(frame, 130, 20)
  els.debugSaveBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -(TITLE_H + 34))
  els.debugSaveBtn:SetText("Save to file")
  els.debugSaveBtn:SetScript("OnClick", function()
    GMF.Export.save("GMF_DEBUG", GMF.UI.debugText())
  end)
  -- "Copy all" sits left of "Save to file" on the Debug tab: selects the whole
  -- dump in the box so one Ctrl+C copies it (addons can't write the clipboard)
  els.debugCopyBtn = themedButton(frame, 90, 20)
  els.debugCopyBtn:SetPoint("TOPRIGHT", els.debugSaveBtn, "TOPLEFT", -6, 0)
  els.debugCopyBtn:SetText(GMF.L.DEBUG_COPY_BTN)
  els.debugCopyBtn:SetScript("OnClick", function() GMF.UI.copyDebug() end)
  els.exportSaveBtn:Hide()
  els.debugSaveBtn:Hide()
  els.debugCopyBtn:Hide()
  els.exportStatus:Hide()

  -- "Share nemeses" button (Players tab only, shown in refresh): sends the
  -- top nemeses to guild/party over addon comms - same top-right spot the
  -- Export/Debug tabs use for their "Save to file" button
  els.shareBtn = themedButton(frame, 130, 20)
  els.shareBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -(TITLE_H + 34))
  els.shareBtn:SetText(GMF.L.SHARE_LIST_BTN)
  els.shareBtn:SetScript("OnClick", function() GMF.UI.shareNemeses(10) end)
  els.shareBtn:Hide()

  els.detail = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  els.detail:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 22)
  els.detail:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 22)
  els.detail:SetTextColor(unpack(THEME.text))

  els.footer = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  els.footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 8)
  els.footer:SetTextColor(unpack(THEME.dim))

  -- resize grip (bottom-right corner)
  local grip = CreateFrame("Button", nil, frame)
  grip:SetSize(20, 20)
  grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-DownRight")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:RegisterForDrag("LeftButton")
  local rsW, rsH, rsX, rsY
  grip:SetScript("OnDragStart", function()
    rsW, rsH = frame:GetWidth(), frame:GetHeight()
    if GMF.isSecret(rsW) or type(rsW) ~= "number" then rsW = FRAME_W end
    if GMF.isSecret(rsH) or type(rsH) ~= "number" then rsH = FRAME_H end
    rsX, rsY = GetCursorPosition()
    grip:SetScript("OnUpdate", function()
      local cx, cy = GetCursorPosition()
      if GMF.isSecret(cx) or GMF.isSecret(cy) then return end
      local sc = frame:GetEffectiveScale()
      if GMF.isSecret(sc) or type(sc) ~= "number" or sc == 0 then sc = 1 end
      frame:SetWidth(math.max(MIN_W, math.min(MAX_W, rsW + (cx - rsX) / sc)))
      frame:SetHeight(math.max(MIN_H, math.min(MAX_H, rsH - (cy - rsY) / sc)))
      layoutTabs()
      GMF.UI.refresh()
    end)
  end)
  grip:SetScript("OnDragStop", function() grip:SetScript("OnUpdate", nil) end)

  -- shared filter popup, parented to UIParent so it floats above the window
  popup = CreateFrame("Frame", "GankMemoryForeverFilterPopup", UIParent, "BackdropTemplate")
  popup:SetFrameStrata("DIALOG")
  popup:SetFrameLevel(30)
  popup:SetBackdrop(themedBackdrop())
  popup:SetBackdropColor(unpack(THEME.bg))
  popup:SetBackdropBorderColor(unpack(THEME.border))
  popup.rows = {}
  popup:Hide()

  GMF.UI.refresh()
end
