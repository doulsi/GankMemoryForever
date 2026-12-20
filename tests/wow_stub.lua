-- wow_stub.lua — stub of the WoW client API for the wasmoon test
-- environment: units (name/class/level/faction/dead), frames with event
-- firing, chat frame, /who results, C_Map, secret values.
WOW = {
  playerName = "Testplayer",
  playerFaction = "Alliance",
  playerDead = false,
  unitCanAttackPlayers = true,
  zone = "Stranglethorn Vale",
  subzone = "Booty Bay",
  x = 0.35,
  y = 0.72,
  inInstance = false,
  instanceType = nil,
  units = {},
  frames = {},
  chat = {},
  raidNotices = {},
  sounds = {},
  tooltipLines = {},
  tooltipPostCalls = {},
  plates = {},
  timers = {},
  tickers = {},
  sentMessages = {},
  prefixes = {},
  cvars = {},
  recapEvents = nil,
  guidInfo = {},
  guildMembers = {},
  partyMembers = {},
  raidMembers = {},
  inGuild = false,
  inGroup = false,
  inRaid = false,
  failRegister = {}, -- events whose RegisterEvent/RegisterUnitEvent must throw ("unknown event")
}

function WOW.reset()
  WOW.playerName = "Testplayer"
  WOW.playerFaction = "Alliance"
  WOW.zone = "Stranglethorn Vale"
  WOW.subzone = "Booty Bay"
  WOW.x, WOW.y = 0.35, 0.72
  WOW.inInstance, WOW.instanceType = false, nil
  WOW.playerDead = false
  WOW.unitCanAttackPlayers = true
  WOW.failHooksecurefunc = false
  WOW.whoQuery = nil
  WOW.whoResults = {}
  WOW.units = {}
  WOW.frames = {}
  WOW.chat = {}
  WOW.raidNotices = {}
  WOW.sounds = {}
  WOW.tooltipLines = {}
  WOW.tooltipPostCalls = {}
  WOW.plates = {}
  WOW.timers = {}
  WOW.tickers = {}
  WOW.sentMessages = {}
  WOW.prefixes = {}
  WOW.cvars = {}
  WOW.recapEvents = nil
  WOW.guidInfo = {}
  WOW.guildMembers = {}
  WOW.partyMembers = {}
  WOW.raidMembers = {}
  WOW.inGuild = false
  WOW.inGroup = false
  WOW.inRaid = false
  WOW.failRegister = {}
  WOW.settingsCategories = nil
  GankMemoryDB = nil
  GankMemoryCharDB = nil
  SlashCmdList = {}
  if GMF and GMF.EnemyCache then
    GMF.EnemyCache.entries = {}
    GMF.EnemyCache.unitNames = {}
    GMF.EnemyCache.unitInfo = {}
    GMF.EnemyCache.guidInfo = {}
    GMF.EnemyCache.whoPending = {}
    GMF.EnemyCache.lastWho = 0
  end
  if GMF and GMF.ChatCombat then
    GMF.ChatCombat.attackers = {}
    GMF.ChatCombat.damaged = {}
    GMF.ChatCombat.stats = { msgs = 0, secret = 0, attackers = 0, victims = 0, deaths = 0, unparsed = 0, frames = {}, framesSecret = {}, lastSecret = 0 }
    GMF.ChatCombat.rawLog = {}
    GMF.ChatCombat.captureAll = false
  end
  if GMF and GMF.UI and GMF.UI.resetState then GMF.UI.resetState() end
  if GMF and GMF.Nemesis then
    GMF.Nemesis.lastAlert = {}
    GMF.Nemesis.alerts = 0
  end
  if GMF and GMF.UnitEvents then
    GMF.UnitEvents.recapState = "idle"
    GMF.UnitEvents.hostileSightings = {}
    GMF.UnitEvents.droppedDeath = nil
  end
  if GMF and GMF.Comms then
    GMF.Comms.queue = {}
    GMF.Comms.received = 0
    GMF.Comms.sent = 0
    GMF.Comms.registered = false
    GMF.Comms.status = "unregistered"
  end
  WOW.makeChatFrames() -- fresh chat-frame widgets (and WOW.frames entries)
end

WOW.addonFiles = {
  "Locales/enUS.lua",
  "Locales/frFR.lua",
  "Data/Schema.lua",
  "Data/Store.lua",
  "Data/Export.lua",
  "Capture/EnemyCache.lua",
  "Capture/ChatCombat.lua",
  "Capture/UnitEvents.lua",
  "Capture/Recorder.lua",
  "Core/Nemesis.lua",
  "Core/Events.lua",
  "Core/Comms.lua",
  "UI/State.lua",
  "UI/Frame.lua",
  "Core/Slash.lua",
  "Core/Launcher.lua",
  "Core/Options.lua",
  "Core/Init.lua",
}

function WOW.loadAddon()
  for _, f in ipairs(WOW.addonFiles) do dofile("GankMemoryForever/" .. f) end
  for _, fr in ipairs(WOW.frames) do fr:Fire("ADDON_LOADED", "GankMemoryForever") end
end

function UnitName(u)
  if u == "player" then return WOW.playerName end
  local e = WOW.units[u]
  return e and e.name or nil
end

function UnitClass(u)
  local e = WOW.units[u]
  if e then return e.class, e.class end
end

function UnitRace(u)
  local e = WOW.units[u]
  if e then return e.race, e.race end
end

function UnitFactionGroup(u)
  if u == "player" then return WOW.playerFaction end
  local e = WOW.units[u]
  return e and e.faction or nil
end

function UnitLevel(u)
  if u == "player" then return 60 end
  local e = WOW.units[u]
  return e and e.level or nil
end

function UnitExists(u)
  return u == "player" or WOW.units[u] ~= nil
end

function UnitIsPlayer(u)
  if u == "player" then return true end
  local e = WOW.units[u]
  if e == nil then return nil end
  return e.isPlayer -- may be a secret table (Forever quirk)
end

function UnitIsDeadOrGhost(u)
  if u == "player" then return WOW.playerDead end
  local e = WOW.units[u]
  return e ~= nil and e.dead == true
end

function UnitCanAttack(a, b)
  if b == "player" then
    local e = WOW.units[a]
    return e ~= nil and e.attackPlayer == true
  end
  local e = WOW.units[b]
  if not e then return false end
  -- Forever-client quirk: UnitCanAttack answers for mobs but can return false
  -- for players; tests simulate it with WOW.unitCanAttackPlayers = false
  if e.isPlayer and WOW.unitCanAttackPlayers == false then return false end
  return e.faction ~= WOW.playerFaction
end

function UnitTarget(u)
  local e = WOW.units[u]
  return e and e.target or nil
end

function UnitReaction(a, b)
  local e = WOW.units[a]
  return e and e.reaction or nil
end

function UnitGUID(u)
  if u == "player" then return "Player-0001" end
  local e = WOW.units[u]
  return e and e.guid or nil
end

function UnitIsUnit(a, b)
  return a ~= nil and a == b
end

-- /who interface stub: SendWho records the query, results are set by tests
WOW.whoQuery = nil
WOW.whoResults = {}
function SendWho(q) WOW.whoQuery = q end
function GetNumWhoResults() return #WOW.whoResults end
function GetWhoInfo(i) return (table.unpack or unpack)(WOW.whoResults[i]) end

-- secret values are plain tables flagged __secret in the stub
local realOsTime = os.time
function GetTime() return realOsTime() end

function issecretvalue(v)
  return type(v) == "table" and v.__secret == true
end

C_Map = {
  GetBestMapForUnit = function(u) return 1 end,
  GetPlayerMapPosition = function(mapID, u) return { x = WOW.x, y = WOW.y } end,
}

function GetZoneText() return WOW.zone end
function GetSubZoneText() return WOW.subzone end
function GetPlayerMapPosition(u) return WOW.x, WOW.y end
function IsInInstance() return WOW.inInstance, WOW.instanceType end
function GetRealmName() return "ForeverRealm" end
function GetAddOnMemoryUsage(addon) return 512.25 end
function GetAddOnMetadata(addon, field)
  if field == "Version" then return GMF and GMF.VERSION or "0.2.0" end
  return nil
end

UIParent = {}

local function newText(parent)
  local t = { text = "", parent = parent }
  function t:SetPoint() end
  function t:SetWidth() end
  function t:SetHeight() end
  function t:SetSize() end
  function t:SetTexture() end
  function t:SetTexCoord() end
  function t:SetAllPoints() end
  function t:SetColorTexture(...) self.color = { ... } end
  function t:SetTextColor(...) self.textColor = { ... } end
  function t:SetJustifyH() end
  function t:SetText(s) self.text = s end
  function t:GetText() return self.text or "" end
  function t:Show() self.shown = true end
  function t:Hide() self.shown = false end
  function t:SetShown(v) self.shown = v end
  function t:IsShown() return self.shown end
  return t
end

local frameMT = {
  __index = function(t, k)
    if k == "CreateFontString" or k == "CreateTexture" then
      return function(self, ...) return newText(self) end
    end
    if k == "GetObjectType" then return function(self) return self.kind end end
    if k == "GetName" then return function(self) return self.name end end
    if type(k) == "string" then
      local p = k:sub(1, 3)
      if p == "Set" or k:sub(1, 6) == "Enable" or k:sub(1, 8) == "Register"
        or k:sub(1, 4) == "Lock" or k:sub(1, 6) == "Unlock"
        or k:sub(1, 5) == "Start" or k:sub(1, 4) == "Stop" or k:sub(1, 5) == "Clear" then
        return function() end
      end
    end
    return nil
  end,
}

local function newFrame(kind, name, parent, template)
  local f = {
    kind = kind,
    name = name,
    parent = parent,
    template = template,
    events = {},
    scripts = {},
    shown = false,
  }
  function f:RegisterEvent(e)
    if WOW.failRegister[e] then error("unknown event: " .. tostring(e)) end
    self.events[e] = true
  end
  function f:RegisterUnitEvent(e, ...)
    if WOW.failRegister[e] then error("unknown event: " .. tostring(e)) end
    self.events[e] = true
  end
  function f:GetParent() return self.parent end
  function f:ClearAllPoints() end
  function f:Raise() end
  function f:IsShown() return self.shown end
  function f:SetWidth(v) self.w = v end
  function f:SetHeight(v) self.h = v end
  function f:SetSize(w, h) self.w = w self.h = h end
  function f:SetBackdropColor(...) self.backdropColor = { ... } end
  function f:SetBackdropBorderColor(...) self.backdropBorderColor = { ... } end
  function f:GetWidth() return self.w or 0 end
  function f:GetHeight() return self.h or 0 end
  function f:GetEffectiveScale() return 1 end
  function f:UnregisterEvent(e) self.events[e] = nil end
  function f:SetScript(n, fn) self.scripts[n] = fn end
  function f:SetChecked(v) self.checked = v end
  function f:GetChecked() return self.checked end
  function f:Fire(e, ...)
    if self.events[e] and self.scripts.OnEvent then self.scripts.OnEvent(self, e, ...) end
  end
  function f:Show() self.shown = true end
  function f:Hide() self.shown = false end
  if kind == "Slider" then
    f.value = 0
    function f:SetMinMaxValues(minValue, maxValue) self.minValue, self.maxValue = minValue, maxValue end
    function f:SetValueStep(step) self.valueStep = step end
    function f:SetValue(value) self.value = value end
    function f:GetValue() return self.value end
  end
  if kind == "EditBox" then
    f.text = ""
    f.focused = false
    f.highlighted = false
    f.cursor = 0
    function f:SetText(s) self.text = s end
    function f:GetText() return self.text or "" end
    function f:HighlightText() self.highlighted = true end
    function f:SetFocus() self.focused = true end
    function f:ClearFocus() self.focused = false end
    function f:IsKeyboardFocus() return self.focused end
    function f:SetCursorPosition(p) self.cursor = p or 0 end
  end
  setmetatable(f, frameMT)
  table.insert(WOW.frames, f)
  return f
end

function CreateFrame(kind, name, parent, template)
  return newFrame(kind, name, parent, template)
end

function EnumerateFrames(prev)
  local start = 1
  if prev ~= nil then
    for i, f in ipairs(WOW.frames) do
      if f == prev then start = i + 1 break end
    end
  end
  return WOW.frames[start]
end

GameTooltip = {
  SetOwner = function() end,
  SetText = function() end,
  AddLine = function() end,
  Show = function() end,
  Hide = function() end,
}

Minimap = CreateFrame("Frame", "Minimap", UIParent)

Settings = {
  RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
  RegisterAddOnCategory = function(cat)
    WOW.settingsCategories = WOW.settingsCategories or {}
    table.insert(WOW.settingsCategories, cat)
  end,
}
function Minimap:GetWidth() return 140 end
function Minimap:GetCenter() return 0, 0 end
function Minimap:GetEffectiveScale() return 1 end
function GetMinimapShape() return "CIRCLE" end
function GetCursorPosition() return WOW.cursorX or 0, WOW.cursorY or 0 end

-- chat frames as real ChatFrame widgets (ChatFrame2 stands in for the client's
-- Combat Log tab); recreated on WOW.reset so each test file starts clean
function WOW.makeChatFrames()
  local function newChatFrame(name)
    local f = newFrame("ChatFrame", name, UIParent)
    function f:AddMessage(msg) table.insert(WOW.chat, tostring(msg)) end
    return f
  end
  ChatFrame1 = newChatFrame("ChatFrame1")
  ChatFrame2 = newChatFrame("ChatFrame2")
  DEFAULT_CHAT_FRAME = ChatFrame1
  -- a dedicated combat-log panel that is NOT a ChatFrame widget (the Forever
  -- client can render the log in a plain Frame) ...
  CombatLogPanel = newFrame("Frame", "CombatLogPanel", UIParent)
  function CombatLogPanel:AddMessage(msg) table.insert(WOW.chat, tostring(msg)) end
  -- ... and a global helper some clients use to add log lines
function CombatLog_AddMessage(...)
  for i = 1, select("#", ...) do
    local a = select(i, ...)
    if type(a) == "string" then table.insert(WOW.chat, a) end
  end
end
end
WOW.makeChatFrames()

-- hooksecurefunc stub: wraps tbl[name]; the original runs first, the hook after.
-- The string form hooksecurefunc("GlobalName", hook) hooks a global function.
function hooksecurefunc(tbl, name, fn)
  if WOW.failHooksecurefunc then error("hooksecurefunc is blocked on this client") end
  if type(tbl) == "string" then
    fn = name
    name = tbl
    tbl = _G
  end
  local orig = tbl[name]
  if type(orig) ~= "function" then error("attempt to hook a non-function " .. tostring(name)) end
  tbl[name] = function(self, ...)
    local r = table.pack(orig(self, ...))
    fn(self, ...)
    return table.unpack(r, 1, r.n)
  end
end

SlashCmdList = {}

-- alert / notice / sound stubs (nemesis radar)
RaidWarningFrame = {}
ChatTypeInfo = { RAID_WARNING = { r = 1, g = 0.2, b = 0.2 } }
SOUNDKIT = { RAID_WARNING = 8959, TELL_MESSAGE = 8960 }
function RaidNotice_AddMessage(frame, msg, chatType) table.insert(WOW.raidNotices, tostring(msg)) end
function PlaySound(sound, channel) table.insert(WOW.sounds, tostring(sound)) end

-- nameplate stubs: one plate frame per unit token, created on demand
function WOW.makePlate(unit)
  local p = CreateFrame("Frame", "NamePlate_" .. tostring(unit), UIParent)
  WOW.plates[unit] = p
  return p
end
C_NamePlate = {
  GetNamePlateForUnit = function(unit)
    return WOW.plates[unit] or WOW.makePlate(unit)
  end,
  GetNamePlates = function()
    local out = {}
    for _, p in pairs(WOW.plates) do table.insert(out, p) end
    return out
  end,
}

-- tooltip hook stubs: modern TooltipDataProcessor preferred, GameTooltip hook else
Enum = { TooltipDataType = { Unit = 1 } }
TooltipDataProcessor = {
  AddTooltipPostCall = function(dataType, fn) table.insert(WOW.tooltipPostCalls, fn) end,
}
GameTooltip.HookScript = function(self, name, fn)
  self.hooks = self.hooks or {}
  self.hooks[name] = fn
end

-- timer stubs: queued, executed on demand by tests
C_Timer = {}
function C_Timer.After(delay, fn) table.insert(WOW.timers, { delay = delay, fn = fn }) end
function C_Timer.NewTicker(t, fn) table.insert(WOW.tickers, { interval = t, fn = fn }) end
function WOW.runTimers()
  local pending = WOW.timers
  WOW.timers = {}
  for _, t in ipairs(pending) do t.fn() end
end

-- addon-message (comms) stubs
C_ChatInfo = {
  RegisterAddonMessagePrefix = function(prefix)
    WOW.prefixes[prefix] = true
    return true
  end,
  SendAddonMessage = function(prefix, msg, channel, target)
    table.insert(WOW.sentMessages, { prefix = prefix, msg = msg, channel = channel, target = target })
    return 0 -- Enum.SendAddonMessageResult.Ok
  end,
}
function Ambiguate(name, style) return name end
function IsInGuild() return WOW.inGuild end
function IsInGroup() return WOW.inGroup end
function IsInRaid() return WOW.inRaid end
function GetNumGuildMembers() return #WOW.guildMembers end
function GetGuildRosterInfo(i) return WOW.guildMembers[i] end
function UnitInParty(name) return WOW.partyMembers[name] == true end
function UnitInRaid(name) return WOW.raidMembers[name] == true end
function SendChatMessage(msg, channel) table.insert(WOW.chat, tostring(msg)) end

-- death recap + player-info stubs (killer attribution)
C_DeathRecap = {
  HasRecapEvents = function() return WOW.recapEvents ~= nil end,
  GetRecapEvents = function() return WOW.recapEvents or {} end,
}
function GetPlayerInfoByGUID(guid)
  local r = WOW.guidInfo[guid]
  if r then return r.name, r.class, r.classFile, r.race end
  return nil
end

-- cvar stubs (nameplate distance setting)
function SetCVar(k, v) WOW.cvars[k] = v end
function InCombatLockdown() return false end

-- class colors / icons (UI graphics pass)
RAID_CLASS_COLORS = {
  WARRIOR = { colorStr = "ffc79c6e" }, PALADIN = { colorStr = "fff58cba" }, HUNTER = { colorStr = "ffabd473" },
  ROGUE = { colorStr = "fffff569" }, PRIEST = { colorStr = "ffffffff" }, SHAMAN = { colorStr = "ff0070de" },
  MAGE = { colorStr = "ff69ccf0" }, WARLOCK = { colorStr = "ff9482c9" }, DRUID = { colorStr = "ffff7d0a" },
  DEATHKNIGHT = { colorStr = "ffc41f3b" },
}
LOCALIZED_CLASS_NAMES_MALE = {
  WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest",
  SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid", DEATHKNIGHT = "Death Knight",
}
CLASS_ICON_TCOORDS = {
  WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.5, 0, 0.25 }, ROGUE = { 0.5, 0.75, 0, 0.25 },
}

