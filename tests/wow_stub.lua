WOW = {
  playerName = "Testplayer",
  playerFaction = "Alliance",
  zone = "Stranglethorn Vale",
  subzone = "Booty Bay",
  x = 0.35,
  y = 0.72,
  inInstance = false,
  instanceType = nil,
  units = {},
  frames = {},
  chat = {},
}

function WOW.reset()
  WOW.playerName = "Testplayer"
  WOW.playerFaction = "Alliance"
  WOW.zone = "Stranglethorn Vale"
  WOW.subzone = "Booty Bay"
  WOW.x, WOW.y = 0.35, 0.72
  WOW.inInstance, WOW.instanceType = false, nil
  WOW.units = {}
  WOW.frames = {}
  WOW.chat = {}
  GankMemoryDB = nil
  GankMemoryCharDB = nil
  SlashCmdList = {}
  if GMF and GMF.EnemyCache then GMF.EnemyCache.entries = {} end
  if GMF and GMF.RecentDamage then GMF.RecentDamage.list = {} end
  if GMF and GMF.UI and GMF.UI.resetState then GMF.UI.resetState() end
end

WOW.addonFiles = {
  "Locales/enUS.lua",
  "Data/Schema.lua",
  "Data/Store.lua",
  "Capture/EnemyCache.lua",
  "Capture/CombatLog.lua",
  "Capture/Pipeline.lua",
  "Core/Events.lua",
  "UI/State.lua",
  "UI/Frame.lua",
  "Core/Slash.lua",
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
  return e ~= nil and e.isPlayer == true
end

function GetZoneText() return WOW.zone end
function GetSubZoneText() return WOW.subzone end
function GetPlayerMapPosition(u) return WOW.x, WOW.y end
function IsInInstance() return WOW.inInstance, WOW.instanceType end
function GetRealmName() return "ForeverRealm" end

UIParent = {}

local function newText(parent)
  local t = { text = "", parent = parent }
  function t:SetPoint() end
  function t:SetWidth() end
  function t:SetJustifyH() end
  function t:SetText(s) self.text = s end
  function t:GetText() return self.text or "" end
  function t:Show() self.shown = true end
  function t:Hide() self.shown = false end
  return t
end

local frameMT = {
  __index = function(t, k)
    if k == "CreateFontString" or k == "CreateTexture" then
      return function(self, ...) return newText(self) end
    end
    if type(k) == "string" then
      local p = k:sub(1, 3)
      if p == "Set" or k:sub(1, 6) == "Enable" or k:sub(1, 8) == "Register"
        or k:sub(1, 4) == "Lock" or k:sub(1, 6) == "Unlock"
        or k:sub(1, 5) == "Start" or k:sub(1, 4) == "Stop" then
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
  function f:RegisterEvent(e) self.events[e] = true end
  function f:UnregisterEvent(e) self.events[e] = nil end
  function f:SetScript(n, fn) self.scripts[n] = fn end
  function f:Fire(e, ...)
    if self.events[e] and self.scripts.OnEvent then self.scripts.OnEvent(self, e, ...) end
  end
  function f:Show() self.shown = true end
  function f:Hide() self.shown = false end
  setmetatable(f, frameMT)
  table.insert(WOW.frames, f)
  return f
end

function CreateFrame(kind, name, parent, template)
  return newFrame(kind, name, parent, template)
end

DEFAULT_CHAT_FRAME = {
  AddMessage = function(self, msg) table.insert(WOW.chat, tostring(msg)) end,
}

SlashCmdList = {}

FauxScrollFrame_Update = function() end
FauxScrollFrame_GetOffset = function() return 0 end
FauxScrollFrame_OnVerticalScroll = function() end
