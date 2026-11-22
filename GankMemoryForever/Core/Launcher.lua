-- Launcher.lua — addon icon, draggable minimap button and addon-compartment
-- entry; all toggle the /gmf window. On the Forever client (Mainline-family
-- UI) the compartment lives in the dropdown above the minimap (escape-menu
-- area); the client looks the callbacks up by name from the .toc
-- (AddonCompartmentFunc...), so they must be real globals.
GMF.Launcher = {}

-- toc AddonCompartmentFunc: click toggles the window
function GankMemoryForever_OnCompartmentClick(button, menuDescription)
  GMF.UI.toggle()
end

function GankMemoryForever_OnCompartmentEnter(button)
  if not GameTooltip then return end
  GameTooltip:SetOwner(button, "ANCHOR_LEFT")
  GameTooltip:SetText("GankMemoryForever", 1, 1, 1)
  GameTooltip:AddLine("Click to open/close the PvP kill/death window.", 1, 1, 1)
  GameTooltip:Show()
end

function GankMemoryForever_OnCompartmentLeave(button)
  if GameTooltip then GameTooltip:Hide() end
end

local button

-- math.atan2 is Lua 5.1 (the WoW client); Lua 5.4 has two-arg math.atan
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

-- Place the button on the minimap's edge at GMF.Launcher.angle (degrees,
-- 0 = right, counter-clockwise), slightly outside the ring.
local function place()
  if not button or not Minimap then return end
  -- a button-collector addon may have re-parented the button; then its
  -- position is theirs, not ours
  if button:GetParent() ~= Minimap then return end
  local angle = math.rad(GMF.Launcher.angle or 225)
  local x, y = math.cos(angle), math.sin(angle)
  local w = Minimap:GetWidth()
  if GMF.isSecret(w) or type(w) ~= "number" then w = 140 end
  local r = w / 2 + 5
  local shape = GetMinimapShape and GetMinimapShape()
  if GMF.isSecret(shape) then shape = nil end
  if shape == "SQUARE" then -- square minimap (UI packs): clamp to the edge
    local d = math.sqrt(2)
    x = math.max(-1, math.min(1, x * d))
    y = math.max(-1, math.min(1, y * d))
  end
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", x * r, y * r)
end

-- Angle from the minimap's centre to the cursor, in degrees.
local function cursorAngle()
  local fallback = GMF.Launcher.angle or 225
  local mx, my = Minimap:GetCenter()
  if GMF.isSecret(mx) or GMF.isSecret(my) or not mx or not my then return fallback end
  local px, py = GetCursorPosition()
  if GMF.isSecret(px) or GMF.isSecret(py) then return fallback end
  local scale = Minimap:GetEffectiveScale()
  if GMF.isSecret(scale) or type(scale) ~= "number" or scale == 0 then scale = 1 end
  return math.deg(atan2(py / scale - my, px / scale - mx)) % 360
end

function GMF.Launcher.init()
  if button then return end -- already built
  -- restore the dragged angle from the global saved variable
  if type(GankMemoryDB) == "table" and tonumber(GankMemoryDB.minimapAngle) then
    GMF.Launcher.angle = tonumber(GankMemoryDB.minimapAngle)
  end
  GMF.Launcher.angle = GMF.Launcher.angle or 225 -- default: bottom-left of the minimap
  local minimap = Minimap or (MinimapCluster and MinimapCluster.Minimap)
  if not minimap then return end
  button = CreateFrame("Button", "GankMemoryForeverMinimapButton", minimap)
  button:SetSize(31, 31)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel(8)
  button:RegisterForClicks("LeftButtonUp")
  button:RegisterForDrag("LeftButton")
  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  local bg = button:CreateTexture(nil, "BACKGROUND")
  bg:SetSize(20, 20)
  bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  bg:SetPoint("TOPLEFT", 7, -5)
  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetSize(17, 17)
  icon:SetTexture(GMF.ICON)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- SetTexCoord order: left, right, top, bottom
  icon:SetPoint("TOPLEFT", 7, -6)
  local border = button:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53)
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetPoint("TOPLEFT")

  button:SetScript("OnClick", function() GMF.UI.toggle() end)
  button:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("GankMemoryForever", 1, 1, 1)
    GameTooltip:AddLine("Left-click: open/close the window. Drag: move around the minimap.", 1, 1, 1)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  button:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      GMF.Launcher.angle = cursorAngle()
      place()
    end)
  end)
  button:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
    if type(GankMemoryDB) == "table" then GankMemoryDB.minimapAngle = GMF.Launcher.angle end
  end)
  place()
  button:Show()
  GMF.Launcher.button = button
end
