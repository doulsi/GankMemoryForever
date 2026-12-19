-- Nemesis.lua — the automatic "nemesis radar". No manual list: a player
-- becomes a nemesis when the recorded ledger shows they killed YOU at least
-- `nemesisThreshold` times (players[name].deaths >= threshold). When a nemesis
-- shows up on a nameplate, your target or the mouseover you get a raid-warning
-- style on-screen notice + warning sound (re-alert throttled per name), a
-- skull marker over their nameplate, and a tooltip line when hovering them.
-- Every client call is pcall'd: on the Forever client some of these APIs can
-- be missing or refuse the call, and the radar must then degrade silently.
GMF.Nemesis = { lastAlert = {}, alerts = 0 }

GMF.Nemesis.REALERT = 60 -- seconds between two alerts for the same name
local SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"

-- skull icons per nameplate frame (weak keys: plates get reused by the client)
local plateIcons = setmetatable({}, { __mode = "k" })

function GMF.Nemesis.iconForPlate(plate)
  return plateIcons[plate]
end

function GMF.Nemesis.threshold()
  local s = GMF.Store.settings and GMF.Store.settings() or {}
  local t = tonumber(s.nemesisThreshold)
  if not t or t < 1 then t = 2 end
  return math.floor(t)
end

function GMF.Nemesis.enabled()
  local s = GMF.Store.settings and GMF.Store.settings() or {}
  if s.nemesisAlert == false then return false end
  -- suppress alerts in instanced PvP (BG/arena) to avoid warning spam
  if s.suppressInInstances ~= false then
    if IsInInstance then
      local inInstance, instanceType = IsInInstance()
      if not GMF.isSecret(inInstance) and inInstance then
        if not GMF.isSecret(instanceType) and (instanceType == "pvp" or instanceType == "arena") then
          return false
        end
      end
    end
  end
  return true
end

-- the players-map entry for a name (nil for empty/secret/unknown names)
function GMF.Nemesis.entry(name)
  if type(name) ~= "string" or name == "" or GMF.isSecret(name) then return nil end
  return GMF.Store.players()[name]
end

-- a nemesis = a recorded player who killed us at least `threshold` times
function GMF.Nemesis.isNemesis(name)
  local p = GMF.Nemesis.entry(name)
  if not p then return false end
  local d = p.deaths or 0
  return d > 0 and d >= GMF.Nemesis.threshold()
end

-- a zone where we have faced this player (any recorded zone, for the alert text)
local function lastZoneOf(p)
  if type(p.zones) ~= "table" then return nil end
  for z in pairs(p.zones) do return z end
  return nil
end
GMF.Nemesis.lastZoneOf = lastZoneOf

-- the nemesis list: players with deaths >= threshold, sorted by deaths desc,
-- capped at `limit` (nil = all)
function GMF.Nemesis.list(limit)
  local thr = GMF.Nemesis.threshold()
  local out = {}
  for _, p in pairs(GMF.Store.players()) do
    local d = p.deaths or 0
    if d > 0 and d >= thr then out[#out + 1] = p end
  end
  table.sort(out, function(a, b)
    local da, db = a.deaths or 0, b.deaths or 0
    if da == db then return tostring(a.name or "") < tostring(b.name or "") end
    return da > db
  end)
  if limit and #out > limit then
    local trimmed = {}
    for i = 1, limit do trimmed[i] = out[i] end
    out = trimmed
  end
  return out
end

local function notify(msg)
  if type(RaidNotice_AddMessage) == "function" and RaidWarningFrame
     and ChatTypeInfo and ChatTypeInfo.RAID_WARNING then
    pcall(RaidNotice_AddMessage, RaidWarningFrame, msg, ChatTypeInfo.RAID_WARNING)
  end
  if type(PlaySound) == "function" then
    local snd = SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959
    pcall(PlaySound, snd, "Master")
  end
end

-- raise the alert for a nemesis (throttled per name); returns true when fired
function GMF.Nemesis.alert(name, how, author)
  if not GMF.Nemesis.enabled() then return false end
  local p = GMF.Nemesis.entry(name)
  if not p or not GMF.Nemesis.isNemesis(name) then return false end
  local k = name:lower()
  local now = GMF.now()
  if now - (GMF.Nemesis.lastAlert[k] or -GMF.Nemesis.REALERT) < GMF.Nemesis.REALERT then return false end
  GMF.Nemesis.lastAlert[k] = now
  GMF.Nemesis.alerts = GMF.Nemesis.alerts + 1
  local zone = lastZoneOf(p)
  local msg = string.format("NEMESIS: %s killed you %dx%s", name, p.deaths or 0,
    zone and (" - last fought in " .. zone) or "")
  if author and author ~= "" then msg = msg .. " (spotted by " .. author .. ")" end
  notify(msg)
  GMF.print(msg .. "  |cffff8888[" .. tostring(how or "?") .. "]|r")
  return true
end

-- show/hide the skull over a unit's nameplate
function GMF.Nemesis.markPlate(unit, on)
  if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
  local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
  if not ok or not plate then return end
  local icon = plateIcons[plate]
  if on and not icon and type(plate.CreateTexture) == "function" then
    icon = plate:CreateTexture(nil, "OVERLAY")
    if icon then
      icon:SetTexture(SKULL)
      icon:SetSize(32, 32)
      icon:SetPoint("BOTTOM", plate, "TOP", 0, 0)
      plateIcons[plate] = icon
    end
  end
  if icon and type(icon.SetShown) == "function" then
    pcall(icon.SetShown, icon, on ~= false)
  end
end

function GMF.Nemesis.unmarkPlate(unit)
  GMF.Nemesis.markPlate(unit, false)
end

-- readable name of a unit token (live read, token memory, GUID memory)
local function unitNameOf(unit)
  if GMF.EnemyCache and GMF.EnemyCache.unitName then return GMF.EnemyCache.unitName(unit) end
  return GMF.safeName(UnitName and UnitName(unit))
end

-- check one unit token (nameplate/target/mouseover): alert + skull + share when
-- it is a hostile nemesis. Returns true when an alert fired.
function GMF.Nemesis.checkUnit(unit, how)
  if not GMF.Nemesis.enabled() then return false end
  if unit == nil or GMF.isSecret(unit) then return false end
  if UnitExists and not GMF.isSecret(UnitExists(unit)) and not UnitExists(unit) then return false end
  -- hostile player only (reuses the capture layer's proof chain)
  if GMF.UnitEvents and GMF.UnitEvents.isHostilePlayerUnit
     and not GMF.UnitEvents.isHostilePlayerUnit(unit) then
    return false
  end
  local name = unitNameOf(unit)
  if not name or name == "" then return false end
  if not GMF.Nemesis.isNemesis(name) then return false end
  local fired = GMF.Nemesis.alert(name, how)
  if how == "nameplate" then GMF.Nemesis.markPlate(unit, true) end
  -- opt-in sharing: report the sighting to guild/party members running GMF
  if GMF.Comms and GMF.Comms.sendSighting then pcall(GMF.Comms.sendSighting, name) end
  return fired
end

-- tooltip line when hovering a nemesis unit
function GMF.Nemesis.tooltipUnit(tooltip)
  if not tooltip or type(tooltip.GetUnit) ~= "function" then return end
  local ok, unit = pcall(tooltip.GetUnit, tooltip)
  if not ok or not unit or GMF.isSecret(unit) then return end
  if GMF.UnitEvents and GMF.UnitEvents.isHostilePlayerUnit
     and not GMF.UnitEvents.isHostilePlayerUnit(unit) then
    return
  end
  local name = unitNameOf(unit)
  local p = name and GMF.Nemesis.entry(name) or nil
  if p and GMF.Nemesis.isNemesis(name) then
    tooltip:AddLine(string.format("GankMemoryForever: NEMESIS - killed you %dx", p.deaths or 0), 1, 0.2, 0.2)
  end
end

-- register the tooltip hook (modern TooltipDataProcessor, else GameTooltip)
function GMF.Nemesis.init()
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
     and Enum and Enum.TooltipDataType then
    pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Unit, GMF.Nemesis.tooltipUnit)
  elseif GameTooltip and type(GameTooltip.HookScript) == "function" then
    pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetUnit", GMF.Nemesis.tooltipUnit)
  end
end
