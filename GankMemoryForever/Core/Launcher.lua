-- Launcher: addon icon, minimap button and addon-compartment entry.
-- On the Forever client (Mainline-family UI) the compartment lives next to the
-- minimap and in the escape menu; the client looks the callback up by name from
-- ## AddonCompartmentFunc in the .toc, so it must be a real global.
GMF.Launcher = {}

function GankMemoryForever_OnCompartmentClick(button, menuDescription)
  GMF.UI.toggle()
end

local button

-- math.atan2 is Lua 5.1 (the WoW client); Lua 5.4 has two-arg math.atan
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

local function updatePosition()
  if not button or not Minimap then return end
  local angle = math.rad(GMF.Launcher.angle)
  local r = (Minimap:GetWidth() or 140) / 2
  button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * r, math.sin(angle) * r)
end

function GMF.Launcher.init()
  if button then return end
  if type(GankMemoryDB) == "table" and tonumber(GankMemoryDB.minimapAngle) then
    GMF.Launcher.angle = tonumber(GankMemoryDB.minimapAngle)
  end
  GMF.Launcher.angle = GMF.Launcher.angle or 210
  if not Minimap then return end
  button = CreateFrame("Button", "GankMemoryForeverMinimapButton", Minimap)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel(8)
  button:SetWidth(32)
  button:SetHeight(32)
  button:RegisterForClicks("LeftButtonUp")
  local tex = button:CreateTexture(nil, "BACKGROUND")
  tex:SetTexture(GMF.ICON)
  tex:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- SetTexCoord order: left, right, top, bottom
  tex:SetAllPoints(button)
  local border = button:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetWidth(54)
  border:SetHeight(54)
  border:SetPoint("CENTER", button, "CENTER")
  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  button:SetScript("OnClick", function() GMF.UI.toggle() end)
  button:SetScript("OnEnter", function(self)
    if GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:SetText("GankMemoryForever")
      GameTooltip:AddLine("Click to open/close the PvP kill/death window.", 1, 1, 1)
      GameTooltip:Show()
    end
  end)
  button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  button:SetMovable(true)
  button:RegisterForDrag("LeftButton")
  button:SetScript("OnDragStart", function(self) self:StartMoving() end)
  button:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if Minimap.GetCenter and button.GetCenter then
      local cx, cy = Minimap:GetCenter()
      local bx, by = button:GetCenter()
      if cx and cy and bx and by then
        GMF.Launcher.angle = math.deg(atan2(by - cy, bx - cx))
        if type(GankMemoryDB) == "table" then GankMemoryDB.minimapAngle = GMF.Launcher.angle end
        updatePosition()
      end
    end
  end)
  updatePosition()
  GMF.Launcher.button = button
end
