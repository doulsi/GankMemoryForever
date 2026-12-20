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
  surface  = { 0.14, 0.02, 0.03, 1.0 },
  surfaceAlt = { 0.20, 0.03, 0.04, 1.0 },
  line     = { 0.85, 0.12, 0.08, 0.35 },
}

local THEME_PRESET_ORDER = { "bloodred", "ocean", "forest", "violet", "gold" }
local THEME_PRESETS = {
  bloodred = {
    label = "Blood red", accentHex = "ff2010", alpha = 0.94,
    bg = { 0.10, 0.0013, 0.0013, 0.94 },
    border = { 1.00, 0.1255, 0.0627, 1.0 },
    titleBg = { 0.35, 0.0025, 0.0019, 1.0 },
    accent = { 1.00, 0.1255, 0.0627, 0.50 },
    buttonBg = { 0.25, 0.0038, 0.0025, 1.0 },
    text = { 1.00, 0.82, 0.55, 1.0 }, dim = { 0.80, 0.45, 0.35, 1.0 },
    head = { 1.00, 0.2939, 0.0157, 1.0 },
    kill = { 0.30, 0.95, 0.35, 1.0 }, death = { 0.95, 0.25, 0.18, 1.0 },
  },
  ocean = {
    label = "Ocean blue", accentHex = "2080ff", alpha = 0.94,
    bg = { 0.01, 0.04, 0.10, 0.94 }, border = { 0.12, 0.50, 1.00, 1.0 },
    titleBg = { 0.02, 0.10, 0.22, 1.0 }, accent = { 0.12, 0.50, 1.00, 0.50 },
    buttonBg = { 0.03, 0.12, 0.25, 1.0 }, text = { 0.80, 0.92, 1.00, 1.0 },
    dim = { 0.45, 0.65, 0.80, 1.0 }, head = { 0.30, 0.75, 1.00, 1.0 },
    kill = { 0.30, 0.95, 0.65, 1.0 }, death = { 1.00, 0.35, 0.30, 1.0 },
  },
  forest = {
    label = "Forest green", accentHex = "20a040", alpha = 0.94,
    bg = { 0.01, 0.07, 0.03, 0.94 }, border = { 0.12, 0.63, 0.25, 1.0 },
    titleBg = { 0.02, 0.16, 0.07, 1.0 }, accent = { 0.12, 0.63, 0.25, 0.50 },
    buttonBg = { 0.03, 0.18, 0.08, 1.0 }, text = { 0.85, 1.00, 0.85, 1.0 },
    dim = { 0.55, 0.75, 0.55, 1.0 }, head = { 0.35, 0.90, 0.40, 1.0 },
    kill = { 0.40, 1.00, 0.45, 1.0 }, death = { 1.00, 0.45, 0.20, 1.0 },
  },
  violet = {
    label = "Violet", accentHex = "a040ff", alpha = 0.94,
    bg = { 0.06, 0.02, 0.10, 0.94 }, border = { 0.63, 0.25, 1.00, 1.0 },
    titleBg = { 0.14, 0.04, 0.22, 1.0 }, accent = { 0.63, 0.25, 1.00, 0.50 },
    buttonBg = { 0.18, 0.07, 0.28, 1.0 }, text = { 0.92, 0.85, 1.00, 1.0 },
    dim = { 0.70, 0.55, 0.80, 1.0 }, head = { 0.80, 0.45, 1.00, 1.0 },
    kill = { 0.40, 0.95, 0.65, 1.0 }, death = { 1.00, 0.30, 0.45, 1.0 },
  },
  gold = {
    label = "Gold", accentHex = "ffc020", alpha = 0.94,
    bg = { 0.08, 0.06, 0.02, 0.94 }, border = { 1.00, 0.75, 0.12, 1.0 },
    titleBg = { 0.20, 0.13, 0.03, 1.0 }, accent = { 1.00, 0.75, 0.12, 0.50 },
    buttonBg = { 0.25, 0.18, 0.05, 1.0 }, text = { 1.00, 0.92, 0.70, 1.0 },
    dim = { 0.80, 0.68, 0.45, 1.0 }, head = { 1.00, 0.82, 0.25, 1.0 },
    kill = { 0.45, 0.95, 0.40, 1.0 }, death = { 1.00, 0.35, 0.20, 1.0 },
  },
}

local THEME_COLOR_KEYS = { "border", "titleBg", "accent", "buttonBg", "text", "dim", "head", "kill", "death" }

local function copyThemeColor(color, alpha)
  return { color[1], color[2], color[3], alpha or color[4] or 1.0 }
end

local function deriveSurfaceColors()
  THEME.surface = copyThemeColor(THEME.buttonBg)
  THEME.surfaceAlt = copyThemeColor(THEME.titleBg)
  THEME.line = copyThemeColor(THEME.border, 0.35)
end

local function applyThemePreset(preset, alpha)
  THEME.bg = copyThemeColor(preset.bg, alpha)
  for _, key in ipairs(THEME_COLOR_KEYS) do
    THEME[key] = copyThemeColor(preset[key])
  end
  deriveSurfaceColors()
end

local function presetForAccent(hex)
  if type(hex) ~= "string" then return nil end
  hex = hex:gsub("^#", ""):lower()
  for _, id in ipairs(THEME_PRESET_ORDER) do
    if THEME_PRESETS[id].accentHex == hex then return id end
  end
  return nil
end

GMF.UI.THEME_PRESET_ORDER = THEME_PRESET_ORDER
GMF.UI.THEME_PRESETS = THEME_PRESETS
GMF.UI.presetForAccent = presetForAccent

function GMF.UI.selectThemePreset(id)
  local preset = THEME_PRESETS[id]
  if not preset or not GMF.Store or not GMF.Store.settings then return false end
  local s = GMF.Store.settings()
  s.themePreset = id
  s.themeAccent = preset.accentHex
  s.themeBgAlpha = preset.alpha
  GMF.UI.refreshTheme()
  if GMF.UI.refresh then GMF.UI.refresh() end
  return true
end

function GMF.UI.refreshTheme()
  local s = {}
  if GMF.Store and GMF.Store.settings then
    local ok, settings = pcall(GMF.Store.settings)
    if ok and type(settings) == "table" then s = settings end
  end
  local alpha = tonumber(s.themeBgAlpha) or 0.94
  if alpha < 0 or alpha > 1 then alpha = 0.94 end
  local presetId = s.themePreset
  if presetId == "auto" or presetId == nil then
    presetId = presetForAccent(s.themeAccent) or "custom"
  end
  local preset = THEME_PRESETS[presetId]
  if preset then
    applyThemePreset(preset, alpha)
    return
  end
  local r, g, b = hexToRGB(s.themeAccent)
  local accent = r and { r, g, b } or { 0.85, 0.12, 0.08 }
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
  deriveSurfaceColors()
end

local MIN_W, MIN_H = 700, 460
local MAX_W, MAX_H = 1400, 1000
local FRAME_W, FRAME_H = 920, 640
local TITLE_H = 36
local CONTENT_Y = TITLE_H + 104
local FILTER_Y = TITLE_H + 38
local ROW_H, MAX_ROWS, MAX_COLS = 24, 18, 8

local frame, titleBar, scrollFrame, scrollChild, popup, factionIconTex, settingsPane, settingsChild, settingsNav, quickSettings
local tabButtons = {}
local headerButtons = {}
local dropdowns = {}
local rows = {}
local els = {}
local settingsChecks, settingsInputs, settingsStatus = {}, {}, {}
local settingsSliders, settingsSliderValues = {}, {}
local settingsSliderUpdating = {}
local settingsPresetCards = {}
local quickControls = {}
local quickOpacityUpdating = false
local settingsButtons, settingsButtonsByKey = {}, {}
local settingsLabels = {}
local settingsGroupWidgets = { general = {}, theme = {} }
local uiLabels, uiPanels, filterWidgets = {}, {}, {}
local columnWidths
local selectedEntry = nil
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
  selectedEntry = e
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
  row.themeBg = bg
  local hl = row:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(row)
  hl:SetColorTexture(unpack(THEME.accent))
  row.themeHighlight = hl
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
  local widths = columnWidths(cols)
  local x = 6
  for i = 1, MAX_COLS do
    local b = headerButtons[i]
    if i <= #cols then
      local col = cols[i]
      b:Show()
      b:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -(CONTENT_Y - 26))
      b:SetWidth(widths[i])
      b.colWidth = widths[i]
      b.colKey = col[1]
      local s = GMF.UI.state
      local marker = s.sortCol == col[1] and (s.sortAsc and " ^" or " v") or ""
      b.label:SetText(col[2] .. marker)
      x = x + widths[i] + 4
    else
      b:Hide()
    end
  end
end

local function fillRow(row, cols, e, tab)
  local x = 6
  for i, col in ipairs(cols) do
    local fs = row.texts[i]
    local width = row.colWidths and row.colWidths[i] or col[3]
    fs:SetPoint("TOPLEFT", row, "TOPLEFT", x, -5)
    fs:SetWidth(width)
    fs:SetText(GMF.UI.cellDisplay(e, col[1], tab))
    x = x + width + 4
  end
  for i = #cols + 1, MAX_COLS do row.texts[i]:SetText("") end
end

-- paint a list tab: headers + the pooled rows for the current scroll offset
local function renderList(tab)
  local cols = COLUMNS[tab]
  local widths = columnWidths(cols)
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
      row.colWidths = widths
      if row.themeBg then
        row.themeBg:SetColorTexture(unpack(idx % 2 == 0 and THEME.surfaceAlt or THEME.surface))
      end
      fillRow(row, cols, data[idx], tab)
    else
      row:Hide()
      row.entry = nil
    end
  end
  if els.listEmpty then
    if total == 0 then
      els.listEmpty:SetText(GMF.L.NO_MATCHES or GMF.L.EMPTY)
      els.listEmpty:Show()
    else
      els.listEmpty:Hide()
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
  "debugHint", "exportSaveBtn", "debugSaveBtn", "debugCopyBtn", "shareBtn", "settingsPane",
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
        local bg = els["ovCardBg" .. i]
        if bg and bg.themeAccent then bg.themeAccent:SetColorTexture(unpack(cards[i].color)) end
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
  settings = {
    show = { "settingsPane" },
    render = function() GMF.UI.refreshSettings() end,
  },
}

local function layoutSettingsSliders()
  if not settingsChild then return end
  local width = settingsChild:GetWidth()
  if GMF.isSecret(width) or type(width) ~= "number" or width <= 0 then width = FRAME_W - 200 end
  for key, slider in pairs(settingsSliders) do
    slider:SetWidth(math.max(120, width - 80))
    local label = settingsSliderValues[key]
    if label then
      if label.ClearAllPoints then label:ClearAllPoints() end
      label:SetPoint("TOPLEFT", settingsChild, "TOPLEFT", math.max(0, width - 60), slider.gmfY - 62)
    end
  end
end

local function layoutPresetCards()
  if not settingsChild then return end
  local width = settingsChild:GetWidth()
  if GMF.isSecret(width) or type(width) ~= "number" or width <= 0 then width = FRAME_W - 200 end
  local cardWidth = math.max(90, math.floor((width - 44) / 2))
  local index = 0
  for _, id in ipairs(THEME_PRESET_ORDER) do
    local card = settingsPresetCards[id]
    if card then
      local column = index % 2
      local row = math.floor(index / 2)
      card.button:SetWidth(cardWidth)
      card.button:SetPoint("TOPLEFT", settingsChild, "TOPLEFT",
        16 + column * (cardWidth + 12), -82 - row * 72)
      if card.preview then card.preview:SetWidth(cardWidth - 12) end
      if card.accentStrip then card.accentStrip:SetWidth(cardWidth - 12) end
      index = index + 1
    end
  end
end

local function layoutFilters()
  if not frame then return end
  local function place(widget, ...)
    if not widget then return end
    if widget.ClearAllPoints then widget:ClearAllPoints() end
    widget:SetPoint(...)
  end
  local function track(widget)
    for _, existing in ipairs(filterWidgets) do if existing == widget then return end end
    filterWidgets[#filterWidgets + 1] = widget
  end
  local w = frame:GetWidth()
  if GMF.isSecret(w) or type(w) ~= "number" or w <= 0 then w = FRAME_W end
  if els.filterPanel then
    els.filterPanel:ClearAllPoints()
    els.filterPanel:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -FILTER_Y)
    els.filterPanel:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -FILTER_Y)
    els.filterPanel:SetHeight(28)
  end
  local available = math.max(420, w - 184)
  local searchW = math.max(110, math.min(180, math.floor(available * 0.25)))
  local dropW = math.max(90, math.min(140, math.floor((available - searchW - 24) / 3)))
  local x = 24
  if GMF.UI._search then
    place(GMF.UI._search, "TOPLEFT", frame, "TOPLEFT", x, -(FILTER_Y + 5))
    GMF.UI._search:SetSize(searchW, 22)
    track(GMF.UI._search)
    x = x + searchW + 12
  end
  for _, key in ipairs({ "factions", "classes", "contexts" }) do
    local d = dropdowns[key]
    if d then
      place(d.btn, "TOPLEFT", frame, "TOPLEFT", x, -(FILTER_Y + 5))
      d.btn:SetSize(dropW, 22)
      track(d.btn)
      x = x + dropW + 12
    end
  end
  for _, b in ipairs({ els.exportSaveBtn, els.debugSaveBtn, els.shareBtn }) do
    if b then
      place(b, "TOPRIGHT", frame, "TOPRIGHT", -14, -(FILTER_Y + 5))
      b:SetHeight(22)
    end
  end
  if els.debugCopyBtn then els.debugCopyBtn:SetHeight(22) end
end

local function layoutOverviewCards()
  if not frame then return end
  local w = frame:GetWidth()
  if GMF.isSecret(w) or type(w) ~= "number" or w <= 0 then w = FRAME_W end
  local gap = 12
  local cardW = math.max(120, math.floor((w - 32 - (OV_CARDS - 1) * gap) / OV_CARDS))
  for i = 1, OV_CARDS do
    local bg = els["ovCardBg" .. i]
    if bg then
      bg:ClearAllPoints()
      bg:SetPoint("TOPLEFT", frame, "TOPLEFT", 16 + (i - 1) * (cardW + gap), -(CONTENT_Y + 12))
      bg:SetSize(cardW, 76)
      local lab = els["ovCardL" .. i]
      if lab then
        if lab.ClearAllPoints then lab:ClearAllPoints() end
        lab:SetPoint("TOPLEFT", bg, "TOPLEFT", 12, -10)
      end
      local val = els["ovCardV" .. i]
      if val then
        if val.ClearAllPoints then val:ClearAllPoints() end
        val:SetPoint("TOPLEFT", bg, "TOPLEFT", 12, -34)
      end
    end
  end
end

columnWidths = function(cols)
  local total = 0
  for _, col in ipairs(cols) do total = total + col[3] end
  local available = 320
  if scrollChild then
    local w = scrollChild:GetWidth()
    if not GMF.isSecret(w) and type(w) == "number" and w > 0 then available = w - 12 end
  end
  local scale = math.max(1, available / math.max(1, total))
  local widths = {}
  for i, col in ipairs(cols) do widths[i] = math.floor(col[3] * scale) end
  return widths
end

function GMF.UI.refreshSettings()
  if not settingsPane then return end
  local s = GMF.Store.settings()
  local general = GMF.UI.state.settingsMenu ~= "theme"
  if settingsChild then settingsChild:SetHeight(general and 430 or 530) end
  for _, w in ipairs(settingsGroupWidgets.general) do
    if general then w:Show() else w:Hide() end
  end
  for _, w in ipairs(settingsGroupWidgets.theme) do
    if general then w:Hide() else w:Show() end
  end
  for key, cb in pairs(settingsChecks) do
    local value = s[key]
    if value == nil then value = GMF.Schema.SETTING_DEFAULTS[key] end
    local enabled = value == true
    cb:SetChecked(enabled)
    local status = settingsStatus[key]
    if status then
      status:SetText(enabled and GMF.L.SETTINGS_ON or GMF.L.SETTINGS_OFF)
      status:SetTextColor(unpack(enabled and THEME.kill or THEME.death))
    end
  end
  for key, box in pairs(settingsInputs) do
    local value = s[key]
    if key == "nemesisThreshold" then
      value = GMF.Nemesis.threshold()
    elseif key == "themeAccent" then
      value = value or GMF.Schema.SETTING_DEFAULTS.themeAccent
    elseif key == "themeBgAlpha" then
      value = tonumber(value) or GMF.Schema.SETTING_DEFAULTS.themeBgAlpha
    end
    if not (box.IsKeyboardFocus and box:IsKeyboardFocus()) then
      box:SetText(tostring(value))
    end
  end
  for key, slider in pairs(settingsSliders) do
    local value = s[key]
    if key == "nemesisThreshold" then
      value = GMF.Nemesis.threshold()
    else
      value = tonumber(value) or GMF.Schema.SETTING_DEFAULTS[key]
    end
    settingsSliderUpdating[key] = true
    slider:SetValue(value)
    settingsSliderUpdating[key] = false
    local label = settingsSliderValues[key]
    if label then
      if key == "themeBgAlpha" then
        label:SetText(string.format("%d%%", math.floor(value * 100 + 0.5)))
      else
        label:SetText(tostring(math.floor(value + 0.5)))
      end
    end
  end
  layoutSettingsSliders()
  layoutPresetCards()
  if quickControls.quickNemesisAlert then
    local enabled = s.nemesisAlert
    if enabled == nil then enabled = GMF.Schema.SETTING_DEFAULTS.nemesisAlert end
    quickControls.quickNemesisAlert:SetChecked(enabled == true)
  end
  if quickControls.quickOpacity then
    local value = tonumber(s.themeBgAlpha) or GMF.Schema.SETTING_DEFAULTS.themeBgAlpha
    if quickControls.quickOpacityIsBox then
      local box = quickControls.quickOpacity
      if not (box.IsKeyboardFocus and box:IsKeyboardFocus()) then box:SetText(tostring(value)) end
    else
      quickOpacityUpdating = true
      quickControls.quickOpacity:SetValue(value)
      quickOpacityUpdating = false
    end
    if quickControls.opacityLabel then
      quickControls.opacityLabel:SetText(string.format("%d%%", math.floor(value * 100 + 0.5)))
    end
  end
  if settingsButtonsByKey.general then
    if general then settingsButtonsByKey.general:LockHighlight()
    else settingsButtonsByKey.general:UnlockHighlight() end
  end
  if settingsButtonsByKey.theme then
    if general then settingsButtonsByKey.theme:UnlockHighlight()
    else settingsButtonsByKey.theme:LockHighlight() end
  end
  for _, id in ipairs(THEME_PRESET_ORDER) do
    local button = settingsButtonsByKey["preset_" .. id]
    if button then
      local selected = s.themePreset == id
      if not selected and (s.themePreset == "auto" or s.themePreset == nil) then
        selected = presetForAccent(s.themeAccent) == id
      end
      if selected then button:LockHighlight() else button:UnlockHighlight() end
    end
  end
end

GMF.UI._settingControl = function(key)
  return settingsChecks[key] or settingsInputs[key] or settingsButtonsByKey[key] or quickControls[key]
end

GMF.UI._settingStatus = function(key)
  return settingsStatus[key]
end

function GMF.UI.getTheme() return THEME end
GMF.UI._theme = function() return THEME end

local function paintButton(b)
  if not b then return end
  local bg = b.presetButtonBg or THEME.buttonBg
  local highlight = b.presetAccent or THEME.accent
  local text = b.presetText or THEME.text
  if b.themeBg then b.themeBg:SetColorTexture(unpack(bg)) end
  if b.themeHighlight then b.themeHighlight:SetColorTexture(unpack(highlight)) end
  if b.themeText then b.themeText:SetTextColor(unpack(text)) end
end

local function paintText(el, color)
  if el and el.SetTextColor then el:SetTextColor(unpack(color)) end
end

-- apply the current theme to widgets that already exist; refreshTheme only
-- rebuilds the color table, so this pass is what makes settings visible live.
local function paintTheme()
  if not frame then return end
  frame:SetBackdropColor(unpack(THEME.bg))
  frame:SetBackdropBorderColor(unpack(THEME.border))
  if titleBar then
    titleBar:SetBackdropColor(unpack(THEME.titleBg))
    titleBar:SetBackdropBorderColor(unpack(THEME.border))
    paintText(titleBar.themeText, THEME.text)
  end
  if popup then
    popup:SetBackdropColor(unpack(THEME.bg))
    popup:SetBackdropBorderColor(unpack(THEME.border))
  end
  if settingsNav and settingsNav.themeBg then
    settingsNav.themeBg:SetColorTexture(unpack(THEME.buttonBg))
  end
  if quickSettings then
    quickSettings:SetBackdropColor(unpack(THEME.bg))
    quickSettings:SetBackdropBorderColor(unpack(THEME.border))
  end
  if settingsPane then
    settingsPane:SetBackdropColor(unpack(THEME.bg))
    settingsPane:SetBackdropBorderColor(unpack(THEME.border))
  end
  for _, b in pairs(tabButtons) do
    paintButton(b)
    if b.themeAccentBar then b.themeAccentBar:SetColorTexture(unpack(THEME.accent)) end
  end
  for _, d in pairs(dropdowns) do paintButton(d.btn) end
  for _, b in ipairs(headerButtons) do
    if b.themeBg then b.themeBg:SetColorTexture(unpack(THEME.surfaceAlt or THEME.buttonBg)) end
    if b.themeHighlight then b.themeHighlight:SetColorTexture(unpack(THEME.accent)) end
    paintText(b.label, THEME.head)
  end
  for _, row in ipairs(rows) do
    if row.themeBg then row.themeBg:SetColorTexture(unpack(THEME.surface)) end
    if row.themeLine then row.themeLine:SetColorTexture(unpack(THEME.line)) end
    if row.themeHighlight then row.themeHighlight:SetColorTexture(unpack(THEME.accent)) end
    for _, fs in ipairs(row.texts or {}) do paintText(fs, THEME.text) end
  end
  if popup then
    for _, row in ipairs(popup.rows or {}) do
      if row.themeBg then row.themeBg:SetColorTexture(unpack(THEME.buttonBg)) end
      if row.themeHighlight then row.themeHighlight:SetColorTexture(unpack(THEME.accent)) end
      paintText(row.label, THEME.text)
    end
  end
  for _, b in ipairs(settingsButtons) do paintButton(b) end
  for _, label in ipairs(settingsLabels) do
    if label.themeRole ~= "status" then
      local color = label.themeRole == "dim" and THEME.dim
        or label.themeRole == "head" and THEME.head or THEME.text
      paintText(label, color)
    end
  end
  for _, p in pairs(uiPanels) do
    p:SetBackdropColor(unpack(THEME.surface or THEME.buttonBg))
    p:SetBackdropBorderColor(unpack(THEME.line or THEME.border))
  end
  for _, label in ipairs(uiLabels) do
    local color = label.themeRole == "dim" and THEME.dim
      or label.themeRole == "head" and THEME.head or THEME.text
    paintText(label, color)
  end
  paintText(titleBar and titleBar.themeSubtitle, THEME.dim)
  paintText(els.footerRight, THEME.dim)
  paintText(els.overview, THEME.text)
  paintText(els.detail, THEME.text)
  paintText(els.footer, THEME.dim)
  paintText(els.exportHint, THEME.dim)
  paintText(els.exportStatus, THEME.dim)
  paintText(els.debugHint, THEME.dim)
  for i = 1, OV_CARDS do
    paintText(els["ovCardL" .. i], THEME.dim)
    paintText(els["ovCardV" .. i], THEME.text)
  end
  if GMF.Options and GMF.Options.refreshTheme then GMF.Options.refreshTheme() end
end

-- repaint the whole window for the current tab: tab highlight + dropdown
-- labels, one hide pass over every pane widget (the reset transition), then
-- the current pane's widgets + content
function GMF.UI.refresh()
  if not frame then return end
  local w = frame:GetWidth()
  if GMF.isSecret(w) or type(w) ~= "number" or w <= 0 then w = FRAME_W end
  if settingsChild then
    settingsChild:SetWidth(math.max(240, w - 200))
    layoutSettingsSliders()
    layoutPresetCards()
  end
  if scrollChild then scrollChild:SetWidth(math.max(320, w - 64)) end
  layoutFilters()
  layoutOverviewCards()
  paintTheme()
  local s = GMF.UI.state
  if quickSettings and (s.tab ~= "settings" or not s.visible) then quickSettings:Hide() end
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
    if id == s.tab then
      b:LockHighlight()
      if b.themeAccentBar then b.themeAccentBar:Show() end
    else
      b:UnlockHighlight()
      if b.themeAccentBar then b.themeAccentBar:Hide() end
    end
  end
  for key, d in pairs(dropdowns) do
    d.btn:SetText(d.label .. ": " .. summaryFor(key))
  end
  local pane = PANES[s.tab]
  local isList = pane == nil
  if els.detail then
    if isList and selectedEntry then
      GMF.UI.showDetail(selectedEntry)
    elseif isList then
      els.detail:SetText(GMF.L.SELECT_ROW or "Select a row to inspect it.")
    else
      els.detail:SetText("")
    end
  end
  for _, k in ipairs(PANE_ELS) do els[k]:Hide() end
  for i = 1, MAX_COLS do headerButtons[i]:Hide() end
  scrollFrame:Hide()
  if pane then
    for _, k in ipairs(pane.show) do els[k]:Show() end
    if pane.render then pane.render() end
  else
    if els.filterPanel then els.filterPanel:Show() end
    for _, widget in ipairs(filterWidgets) do widget:Show() end
    if els.listPanel then els.listPanel:Show() end
    if els.detailPanel then els.detailPanel:Show() end
    if els.detail then els.detail:Show() end
    -- list pane: the "Share nemeses" button lives on the Players tab
    if s.tab == "players" then els.shareBtn:Show() end
    scrollFrame:Show()
    renderList(s.tab)
  end
  if not isList then
    for _, widget in ipairs(filterWidgets) do widget:Hide() end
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
    if quickSettings then quickSettings:Hide() end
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
local function makePanel(parent, key)
  local p = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  p:SetBackdrop(themedBackdrop())
  p:SetBackdropColor(unpack(THEME.surface or THEME.buttonBg))
  p:SetBackdropBorderColor(unpack(THEME.line or THEME.border))
  p:SetFrameLevel(1)
  if p.Lower then p:Lower() end
  if key then
    els[key] = p
    uiPanels[key] = p
  end
  return p
end

local function uiLabel(parent, text, x, y, role, font)
  local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormalSmall")
  label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  label:SetText(text)
  label:SetJustifyH("LEFT")
  label.themeRole = role or "text"
  local color = role == "dim" and THEME.dim or role == "head" and THEME.head or THEME.text
  label:SetTextColor(unpack(color))
  uiLabels[#uiLabels + 1] = label
  label:Show()
  return label
end

local function themedButton(parent, w, h)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(b)
  bg:SetColorTexture(unpack(THEME.buttonBg))
  b.themeBg = bg
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(b)
  hl:SetColorTexture(unpack(THEME.accent))
  b.themeHighlight = hl
  b:SetNormalFontObject("GameFontNormalSmall")
  local fs = b.GetFontString and b:GetFontString()
  b.themeText = fs
  if fs and fs.SetTextColor then fs:SetTextColor(unpack(THEME.text)) end
  return b
end

local function trackSettingsWidget(group, widget)
  settingsGroupWidgets[group][#settingsGroupWidgets[group] + 1] = widget
  widget:Show()
end

local function settingsLabel(parent, text, x, y, role, group)
  local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  label:SetText(text)
  label.themeRole = role
  local color = role == "dim" and THEME.dim or role == "head" and THEME.head or THEME.text
  label:SetTextColor(unpack(color))
  settingsLabels[#settingsLabels + 1] = label
  if group then trackSettingsWidget(group, label) else label:Show() end
  return label
end

local function settingsStatusLabel(parent, key, y, group)
  local status = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  status:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -16, y - 2)
  status:SetText(GMF.L.SETTINGS_OFF)
  status:SetTextColor(unpack(THEME.death))
  status.themeRole = "status"
  settingsLabels[#settingsLabels + 1] = status
  settingsStatus[key] = status
  trackSettingsWidget(group, status)
  return status
end

local function registerSettingsButton(key, button, group)
  settingsButtons[#settingsButtons + 1] = button
  settingsButtonsByKey[key] = button
  if group then trackSettingsWidget(group, button) else button:Show() end
  return button
end

local function settingsCheck(parent, key, text, y, group)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y)
  cb:SetScript("OnClick", function(self)
    GMF.Store.settings()[key] = self:GetChecked() and true or false
    if key == "nameplateDistance" and GMF.Events.applyPlateCVars then
      GMF.Events.applyPlateCVars()
    end
    if key == "debugAll" and GMF.Events.applyCaptureAll then
      GMF.Events.applyCaptureAll()
    end
    GMF.UI.refresh()
  end)
  settingsChecks[key] = cb
  trackSettingsWidget(group, cb)
  settingsLabel(parent, text, 44, y - 2, "text", group)
  settingsLabel(parent, GMF.L["SETTINGS_DESC_" .. key:upper()] or "", 44, y - 18, "dim", group)
  settingsStatusLabel(parent, key, y, group)
  return cb
end

local function createSettingsSlider(parent)
  local ok, slider = pcall(CreateFrame, "Slider", nil, parent, "OptionsSliderTemplate")
  if not ok or not slider then return nil end
  if not (slider.SetMinMaxValues and slider.SetValueStep and slider.SetValue) then return nil end
  return slider
end

local function settingsInput(parent, key, text, y, width, group, validate, step, minValue, maxValue)
  settingsLabel(parent, text, 16, y - 3, "text", group)
  settingsLabel(parent, GMF.L["SETTINGS_DESC_" .. key:upper()] or "", 16, y - 18, "dim", group)
  local controlY = y - 36
  local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  box:SetSize(width, 20)
  box:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, controlY)
  box:SetAutoFocus(false)
  local function apply()
    local value = validate(box:GetText())
    if value ~= nil then
      GMF.Store.settings()[key] = value
      if key == "themeAccent" then GMF.Store.settings().themePreset = "custom" end
      if (key == "themeAccent" or key == "themeBgAlpha") and GMF.UI.refreshTheme then
        GMF.UI.refreshTheme()
      end
    end
    box:ClearFocus()
    GMF.UI.refresh()
  end
  box:SetScript("OnEnterPressed", apply)
  settingsInputs[key] = box
  trackSettingsWidget(group, box)

  local nextX = 16 + width + 8
  if step then
    local function stepValue(direction)
      local current = tonumber(GMF.Store.settings()[key]) or GMF.Schema.SETTING_DEFAULTS[key]
      local value = current + direction * step
      if key == "nemesisThreshold" then
        value = math.floor(value)
      else
        value = math.floor(value * 100 + 0.5) / 100
      end
      value = math.max(minValue, math.min(maxValue, value))
      box:SetText(tostring(value))
      apply()
    end
    local decrease = themedButton(parent, 24, 20)
    decrease:SetPoint("TOPLEFT", parent, "TOPLEFT", nextX, controlY)
    decrease:SetText("-")
    decrease:SetScript("OnClick", function() stepValue(-1) end)
    registerSettingsButton("decrease_" .. key, decrease, group)
    local increase = themedButton(parent, 24, 20)
    increase:SetPoint("TOPLEFT", parent, "TOPLEFT", nextX + 28, controlY)
    increase:SetText("+")
    increase:SetScript("OnClick", function() stepValue(1) end)
    registerSettingsButton("increase_" .. key, increase, group)
    nextX = nextX + 64
  end

  local applyButton = themedButton(parent, 60, 20)
  applyButton:SetPoint("TOPLEFT", parent, "TOPLEFT", nextX, controlY)
  applyButton:SetText(GMF.L.SETTINGS_APPLY)
  applyButton:SetScript("OnClick", apply)
  registerSettingsButton("apply_" .. key, applyButton, group)

  if step then
    local slider = createSettingsSlider(parent)
    if slider then
      slider:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y - 62)
      slider:SetHeight(16)
      slider:SetWidth(180)
      slider:SetMinMaxValues(minValue, maxValue)
      slider:SetValueStep(step)
      slider:SetValue(tonumber(GMF.Store.settings()[key]) or GMF.Schema.SETTING_DEFAULTS[key])
      slider.gmfY = y
      slider.gmfStep = step
      slider:SetScript("OnValueChanged", function(self, value)
        if settingsSliderUpdating[key] then return end
        value = tonumber(value) or GMF.Store.settings()[key] or GMF.Schema.SETTING_DEFAULTS[key]
        if key == "nemesisThreshold" then
          value = math.floor(value + 0.5)
        else
          value = math.floor(value * 100 + 0.5) / 100
        end
        value = math.max(minValue, math.min(maxValue, value))
        GMF.Store.settings()[key] = value
        if (key == "themeAccent" or key == "themeBgAlpha") and GMF.UI.refreshTheme then
          GMF.UI.refreshTheme()
        end
        box:SetText(tostring(value))
        GMF.UI.refresh()
      end)
      settingsSliders[key] = slider
      settingsButtonsByKey["slider_" .. key] = slider
      trackSettingsWidget(group, slider)
      local valueLabel = settingsLabel(parent, "", 0, y - 62, "text", group)
      slider.gmfValueLabel = valueLabel
      settingsSliderValues[key] = valueLabel
    end
  end
  return box
end

local function validateThreshold(text)
  local n = tonumber(text)
  if n and n >= 1 and n <= 20 then return math.floor(n) end
  return nil
end

local function validateAccent(text)
  local hex = tostring(text or ""):gsub("^#", ""):lower()
  if #hex == 6 and hex:match("^%x%x%x%x%x%x$") then return hex end
  return nil
end

local function validateAlpha(text)
  local a = tonumber(text)
  if a and a >= 0 and a <= 1 then return a end
  return nil
end

local function buildSettingsUI()
  settingsPane = CreateFrame("Frame", nil, frame, "BackdropTemplate")
  settingsPane:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -CONTENT_Y)
  settingsPane:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 44)
  els.settingsPane = settingsPane

  settingsLabel(settingsPane, GMF.L.SETTINGS_TITLE or "Settings", 16, 2, "head")

  settingsNav = CreateFrame("Frame", nil, settingsPane)
  settingsNav:SetPoint("TOPLEFT", settingsPane, "TOPLEFT", 0, -42)
  settingsNav:SetPoint("BOTTOMLEFT", settingsPane, "BOTTOMLEFT", 0, 0)
  settingsNav:SetWidth(140)
  settingsNav:EnableMouse(true)
  settingsNav.themeBg = settingsNav:CreateTexture(nil, "BACKGROUND")
  settingsNav.themeBg:SetAllPoints(settingsNav)
  settingsNav.themeBg:SetColorTexture(unpack(THEME.buttonBg))
  els.settingsNav = settingsNav

  local settingsScroll = CreateFrame("ScrollFrame", nil, settingsPane)
  settingsScroll:SetPoint("TOPLEFT", settingsPane, "TOPLEFT", 152, -42)
  settingsScroll:SetPoint("BOTTOMRIGHT", settingsPane, "BOTTOMRIGHT", 0, 0)
  settingsScroll:EnableMouse(true)
  els.settingsScroll = settingsScroll
  settingsChild = CreateFrame("Frame", nil, settingsScroll)
  settingsChild:SetWidth(FRAME_W - 200)
  settingsChild:SetHeight(530)
  settingsScroll:SetScrollChild(settingsChild)
  settingsChild:Show()
  settingsScroll:SetScript("OnMouseWheel", function(self, delta)
    if self.GetVerticalScroll and self.SetVerticalScroll then
      self:SetVerticalScroll(self:GetVerticalScroll() - delta * 20)
    end
  end)

  local generalBtn = themedButton(settingsNav, 120, 22)
  generalBtn:SetPoint("TOPLEFT", settingsNav, "TOPLEFT", 8, 0)
  generalBtn:SetText(GMF.L.SETTINGS_GENERAL)
  generalBtn:SetScript("OnClick", function() GMF.UI.set({ settingsMenu = "general" }) end)
  registerSettingsButton("general", generalBtn)

  local themeBtn = themedButton(settingsNav, 120, 22)
  themeBtn:SetPoint("TOPLEFT", settingsNav, "TOPLEFT", 8, -32)
  themeBtn:SetText(GMF.L.SETTINGS_THEME)
  themeBtn:SetScript("OnClick", function() GMF.UI.set({ settingsMenu = "theme" }) end)
  registerSettingsButton("theme", themeBtn)

  settingsLabel(settingsNav, GMF.L.SETTINGS_NAV or "Sections", 10, -70, "dim")

  local doneBtn = themedButton(settingsPane, 80, 22)
  doneBtn:SetPoint("TOPRIGHT", settingsPane, "TOPRIGHT", 0, 0)
  doneBtn:SetText(GMF.L.SETTINGS_DONE)
  doneBtn:SetScript("OnClick", function()
    if quickSettings then quickSettings:Hide() end
    GMF.UI.set({ tab = "overview" })
  end)
  registerSettingsButton("doneSettings", doneBtn)

  local quickBtn = themedButton(settingsPane, 80, 22)
  quickBtn:SetPoint("TOPRIGHT", doneBtn, "TOPLEFT", -6, 0)
  quickBtn:SetText(GMF.L.SETTINGS_QUICK or "Quick")
  quickBtn:SetScript("OnClick", function()
    if not quickSettings then return end
    if quickSettings:IsShown() then quickSettings:Hide() else quickSettings:Show() end
  end)
  registerSettingsButton("quickSettings", quickBtn)

  settingsLabel(settingsChild, GMF.L.SETTINGS_GENERAL_TITLE, 16, -36, "head", "general")
  settingsCheck(settingsChild, "nemesisAlert", GMF.L.SETTINGS_ALERT, -68, "general")
  settingsInput(settingsChild, "nemesisThreshold", GMF.L.SETTINGS_THRESHOLD,
    -112, 40, "general", validateThreshold, 1, 1, 20)
  settingsCheck(settingsChild, "suppressInInstances", GMF.L.SETTINGS_SUPPRESS, -214, "general")
  settingsCheck(settingsChild, "nameplateDistance", GMF.L.SETTINGS_PLATES, -256, "general")
  settingsCheck(settingsChild, "shareSightings", GMF.L.SETTINGS_SHARE, -298, "general")
  settingsCheck(settingsChild, "debugAll", GMF.L.SETTINGS_DEBUG, -340, "general")
  settingsLabel(settingsChild, GMF.L.SETTINGS_HINT, 16, -388, "dim", "general")

  settingsLabel(settingsChild, GMF.L.SETTINGS_THEME_TITLE, 16, -36, "head", "theme")
  settingsLabel(settingsChild, GMF.L.SETTINGS_PRESETS, 16, -58, "dim", "theme")
  for _, id in ipairs(THEME_PRESET_ORDER) do
    local preset = THEME_PRESETS[id]
    local presetId = id
    local button = themedButton(settingsChild, 188, 64)
    button:SetText("")
    button.presetButtonBg = preset.buttonBg
    button.presetAccent = preset.accent
    button.presetText = preset.text
    local preview = button:CreateTexture(nil, "ARTWORK")
    preview:SetPoint("TOPLEFT", button, "TOPLEFT", 6, -6)
    preview:SetSize(176, 24)
    preview:SetColorTexture(unpack(preset.bg))
    local accentStrip = button:CreateTexture(nil, "ARTWORK")
    accentStrip:SetPoint("TOPLEFT", preview, "BOTTOMLEFT", 0, 0)
    accentStrip:SetSize(176, 4)
    accentStrip:SetColorTexture(unpack(preset.accent))
    local cardLabel = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    cardLabel:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 6, 6)
    cardLabel:SetText(GMF.L["THEME_" .. id:upper()] or preset.label)
    cardLabel:SetTextColor(unpack(preset.text))
    trackSettingsWidget("theme", cardLabel)
    settingsPresetCards[id] = { button = button, preview = preview, accentStrip = accentStrip, preset = preset }
    button:SetScript("OnClick", function() GMF.UI.selectThemePreset(presetId) end)
    registerSettingsButton("preset_" .. id, button, "theme")
  end
  settingsInput(settingsChild, "themeAccent", GMF.L.SETTINGS_ACCENT,
    -318, 80, "theme", validateAccent)
  settingsInput(settingsChild, "themeBgAlpha", GMF.L.SETTINGS_ALPHA,
    -374, 50, "theme", validateAlpha, 0.05, 0, 1)
  local reset = themedButton(settingsChild, 180, 20)
  reset:SetPoint("TOPLEFT", settingsChild, "TOPLEFT", 16, -474)
  reset:SetText(GMF.L.SETTINGS_RESET_THEME)
  reset:SetScript("OnClick", function()
    local defaults = GMF.Schema.SETTING_DEFAULTS
    local s = GMF.Store.settings()
    s.themePreset = "bloodred"
    s.themeAccent = defaults.themeAccent
    s.themeBgAlpha = defaults.themeBgAlpha
    GMF.UI.refreshTheme()
    GMF.UI.refresh()
  end)
  registerSettingsButton("resetTheme", reset, "theme")
  settingsLabel(settingsChild, GMF.L.SETTINGS_HINT, 16, -506, "dim", "theme")

  quickSettings = CreateFrame("Frame", "GankMemoryForeverQuickSettings", UIParent, "BackdropTemplate")
  quickSettings:SetSize(240, 150)
  quickSettings:SetPoint("TOPLEFT", quickBtn, "BOTTOMLEFT", 0, -4)
  quickSettings:SetFrameStrata("DIALOG")
  quickSettings:SetFrameLevel(40)
  quickSettings:SetBackdrop(themedBackdrop())
  quickSettings:SetBackdropColor(unpack(THEME.bg))
  quickSettings:SetBackdropBorderColor(unpack(THEME.border))
  quickSettings:EnableMouse(true)
  els.quickSettingsFrame = quickSettings
  settingsLabel(quickSettings, GMF.L.SETTINGS_QUICK_TITLE or "Quick settings", 12, 10, "head")

  local quickAlert = CreateFrame("CheckButton", nil, quickSettings, "UICheckButtonTemplate")
  quickAlert:SetPoint("TOPLEFT", quickSettings, "TOPLEFT", 12, -42)
  quickAlert:SetScript("OnClick", function(self)
    GMF.Store.settings().nemesisAlert = self:GetChecked() and true or false
    GMF.UI.refresh()
  end)
  quickControls.quickNemesisAlert = quickAlert
  settingsLabel(quickSettings, GMF.L.SETTINGS_ALERT, 40, -44, "text")

  local function setQuickOpacity(value)
    value = tonumber(value) or GMF.Schema.SETTING_DEFAULTS.themeBgAlpha
    value = math.floor(value * 100 + 0.5) / 100
    value = math.max(0, math.min(1, value))
    GMF.Store.settings().themeBgAlpha = value
    GMF.UI.refreshTheme()
    GMF.UI.refresh()
  end
  local quickOpacity = createSettingsSlider(quickSettings)
  if quickOpacity then
    quickOpacity:SetPoint("TOPLEFT", quickSettings, "TOPLEFT", 12, -76)
    quickOpacity:SetSize(200, 16)
    quickOpacity:SetMinMaxValues(0, 1)
    quickOpacity:SetValueStep(0.05)
    quickOpacity:SetValue(tonumber(GMF.Store.settings().themeBgAlpha) or GMF.Schema.SETTING_DEFAULTS.themeBgAlpha)
    quickOpacity:SetScript("OnValueChanged", function(self, value)
      if quickOpacityUpdating then return end
      setQuickOpacity(value)
    end)
    quickControls.quickOpacity = quickOpacity
  else
    local box = CreateFrame("EditBox", nil, quickSettings, "InputBoxTemplate")
    box:SetSize(80, 20)
    box:SetPoint("TOPLEFT", quickSettings, "TOPLEFT", 12, -76)
    box:SetAutoFocus(false)
    box:SetText(tostring(GMF.Store.settings().themeBgAlpha or GMF.Schema.SETTING_DEFAULTS.themeBgAlpha))
    box:SetScript("OnEnterPressed", function(self)
      local value = validateAlpha(self:GetText())
      if value ~= nil then setQuickOpacity(value) end
      self:ClearFocus()
      GMF.UI.refresh()
    end)
    quickControls.quickOpacity = box
    quickControls.quickOpacityIsBox = true
    local apply = themedButton(quickSettings, 60, 20)
    apply:SetPoint("TOPLEFT", quickSettings, "TOPLEFT", 100, -76)
    apply:SetText(GMF.L.SETTINGS_APPLY)
    apply:SetScript("OnClick", function()
      local value = validateAlpha(box:GetText())
      if value ~= nil then setQuickOpacity(value) end
      box:ClearFocus()
      GMF.UI.refresh()
    end)
    registerSettingsButton("quickApplyOpacity", apply)
  end
  quickControls.opacityLabel = settingsLabel(quickSettings, "", 12, -100, "dim")

  local allBtn = themedButton(quickSettings, 100, 20)
  allBtn:SetPoint("BOTTOMLEFT", quickSettings, "BOTTOMLEFT", 12, 10)
  allBtn:SetText(GMF.L.SETTINGS_ALL or "All settings")
  allBtn:SetScript("OnClick", function()
    quickSettings:Hide()
    GMF.UI.set({ tab = "settings" })
  end)
  registerSettingsButton("quickAllSettings", allBtn)

  local closeBtn = themedButton(quickSettings, 60, 20)
  closeBtn:SetPoint("BOTTOMRIGHT", quickSettings, "BOTTOMRIGHT", -12, 10)
  closeBtn:SetText(GMF.L.SETTINGS_CLOSE or "Close")
  closeBtn:SetScript("OnClick", function() quickSettings:Hide() end)
  registerSettingsButton("quickClose", closeBtn)
  quickSettings:Hide()

  layoutSettingsSliders()
  layoutPresetCards()
  settingsPane:Hide()
end

local function buildModernShell()
  local function repoint(widget, ...)
    if not widget then return end
    if widget.ClearAllPoints then widget:ClearAllPoints() end
    widget:SetPoint(...)
  end
  local function registerPane(key)
    PANE_ELS[#PANE_ELS + 1] = key
  end
  local function showInPane(name, key)
    PANES[name].show[#PANES[name].show + 1] = key
  end

  -- title bar subtitle and active-tab indicators
  local subtitle = uiLabel(titleBar, (GMF.L.UI_SUBTITLE or "PvP kill / death tracker") .. "  |  v" .. GMF.VERSION, 0, 0, "dim")
  repoint(subtitle, "TOPRIGHT", titleBar, "TOPRIGHT", -36, -10)
  subtitle:SetJustifyH("RIGHT")
  titleBar.themeSubtitle = subtitle
  for _, id in ipairs(GMF.UI.TABS) do
    local b = tabButtons[id]
    if b then
      els["tab_" .. id] = b
      b:SetHeight(26)
      local bar = b:CreateTexture(nil, "ARTWORK")
      bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 6, 2)
      bar:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -6, 2)
      bar:SetHeight(2)
      bar:SetColorTexture(unpack(THEME.accent))
      bar:Hide()
      b.themeAccentBar = bar
    end
  end

  -- contextual filter surface; filters are shown only on data tabs
  local filterPanel = makePanel(frame, "filterPanel")
  registerPane("filterPanel")
  layoutFilters()

  -- list surface and empty state
  local listPanel = makePanel(frame, "listPanel")
  listPanel:ClearAllPoints()
  listPanel:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -CONTENT_Y)
  listPanel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -36, 80)
  registerPane("listPanel")
  scrollFrame:ClearAllPoints()
  scrollFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -CONTENT_Y)
  scrollFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -36, 80)
  scrollFrame:SetFrameLevel(2)
  els.listEmpty = uiLabel(listPanel, GMF.L.EMPTY or "No records", 20, 60, "dim", "GameFontNormal")
  repoint(els.listEmpty, "CENTER", listPanel, "CENTER", 0, 0)
  els.listEmpty:SetJustifyH("CENTER")
  els.listEmpty:Hide()
  registerPane("listEmpty")

  -- selection detail card and footer
  local detailPanel = makePanel(frame, "detailPanel")
  detailPanel:ClearAllPoints()
  detailPanel:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 32)
  detailPanel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -36, 32)
  detailPanel:SetHeight(38)
  registerPane("detailPanel")
  repoint(els.detail, "BOTTOMLEFT", frame, "BOTTOMLEFT", 24, 40)
  els.detail:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -48, 40)
  registerPane("detail")
  local footerPanel = makePanel(frame, "footerPanel")
  footerPanel:ClearAllPoints()
  footerPanel:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 6)
  footerPanel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 6)
  footerPanel:SetHeight(20)
  footerPanel:Show()
  repoint(els.footer, "BOTTOMLEFT", frame, "BOTTOMLEFT", 24, 12)
  els.footerRight = uiLabel(frame, "v" .. GMF.VERSION, 0, 0, "dim")
  repoint(els.footerRight, "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -24, 12)

  -- overview dashboard cards and body surface
  local overviewPanel = makePanel(frame, "overviewPanel")
  overviewPanel:ClearAllPoints()
  overviewPanel:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -CONTENT_Y)
  overviewPanel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 44)
  registerPane("overviewPanel")
  showInPane("overview", "overviewPanel")
  for i = 1, OV_CARDS do
    local bg = makePanel(frame, "ovCardBg" .. i)
    local stripe = bg:CreateTexture(nil, "ARTWORK")
    stripe:SetPoint("TOPLEFT", bg, "TOPLEFT", 0, 0)
    stripe:SetPoint("TOPRIGHT", bg, "TOPRIGHT", 0, 0)
    stripe:SetHeight(3)
    stripe:SetColorTexture(unpack(THEME.accent))
    bg.themeAccent = stripe
    registerPane("ovCardBg" .. i)
    showInPane("overview", "ovCardBg" .. i)
  end
  layoutOverviewCards()
  repoint(els.overview, "TOPLEFT", overviewPanel, "TOPLEFT", 16, -104)
  els.overview:SetPoint("TOPRIGHT", overviewPanel, "TOPRIGHT", -16, -104)

  -- export and debug work surfaces
  local exportPanel = makePanel(frame, "exportPanel")
  exportPanel:ClearAllPoints()
  exportPanel:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -CONTENT_Y)
  exportPanel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 44)
  registerPane("exportPanel")
  showInPane("export", "exportPanel")
  els.exportTitle = uiLabel(exportPanel, GMF.L.TAB_EXPORT or "Export", 12, -12, "head", "GameFontNormalLarge")
  registerPane("exportTitle")
  showInPane("export", "exportTitle")
  repoint(els.exportHint, "TOPLEFT", exportPanel, "TOPLEFT", 12, -38)
  repoint(els.exportStatus, "TOPRIGHT", exportPanel, "TOPRIGHT", -12, -38)
  els.exportBox:ClearAllPoints()
  els.exportBox:SetPoint("TOPLEFT", exportPanel, "TOPLEFT", 12, -66)
  els.exportBox:SetPoint("BOTTOMRIGHT", exportPanel, "BOTTOMRIGHT", -12, -12)

  local debugPanel = makePanel(frame, "debugPanel")
  debugPanel:ClearAllPoints()
  debugPanel:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -CONTENT_Y)
  debugPanel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 44)
  registerPane("debugPanel")
  showInPane("debug", "debugPanel")
  els.debugTitle = uiLabel(debugPanel, GMF.L.TAB_DEBUG or "Debug", 12, -12, "head", "GameFontNormalLarge")
  registerPane("debugTitle")
  showInPane("debug", "debugTitle")
  repoint(els.debugHint, "TOPLEFT", debugPanel, "TOPLEFT", 12, -38)
  els.debugBox:ClearAllPoints()
  els.debugBox:SetPoint("TOPLEFT", debugPanel, "TOPLEFT", 12, -66)
  els.debugBox:SetPoint("BOTTOMRIGHT", debugPanel, "BOTTOMRIGHT", -12, -12)

  -- settings uses the same surface language while retaining its sidebar
  settingsPane:SetBackdrop(themedBackdrop())
  settingsPane:SetBackdropColor(unpack(THEME.bg))
  settingsPane:SetBackdropBorderColor(unpack(THEME.border))
  settingsPane:ClearAllPoints()
  settingsPane:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -CONTENT_Y)
  settingsPane:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 44)

  -- row and header surfaces are shared by every data tab
  for _, row in ipairs(rows) do
    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    bg:SetColorTexture(unpack(THEME.surface))
    row.themeBg = bg
    local line = row:CreateTexture(nil, "BORDER")
    line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    line:SetHeight(1)
    line:SetColorTexture(unpack(THEME.line))
    row.themeLine = line
  end
  for _, b in ipairs(headerButtons) do
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(b)
    bg:SetColorTexture(unpack(THEME.surfaceAlt))
    b.themeBg = bg
    b:SetHeight(22)
    b:SetFrameLevel(3)
  end
end

local function makeRow(i)
  local row = CreateFrame("Button", nil, scrollChild)
  row:SetWidth(FRAME_W - 60)
  row:SetHeight(ROW_H)
  row:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, -(i - 1) * ROW_H)
  local hl = row:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(row)
  hl:SetColorTexture(unpack(THEME.accent))
  row.themeHighlight = hl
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
  b.themeHighlight = hl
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
    b:SetPoint("TOPLEFT", frame, "TOPLEFT", 12 + (i - 1) * tabW, -(TITLE_H + 8))
    b:SetHeight(26)
    b:SetWidth(tabW - 6)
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
  GMF.UI.refreshTheme()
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
  titleBar.themeText = title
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
    export = GMF.L.TAB_EXPORT, debug = GMF.L.TAB_DEBUG, settings = GMF.L.TAB_SETTINGS,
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

  buildSettingsUI()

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

  buildModernShell()
  GMF.UI.refresh()
end
