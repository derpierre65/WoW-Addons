local _, PocketNotes = ...

local L = PocketNotes.L

local MinimapButton = {}
PocketNotes.Minimap = MinimapButton

local DEFAULT_ANGLE = 200

local function IsSquareMinimap()
	return GetMinimapShape and GetMinimapShape() == "SQUARE"
end

local function GetButtonOffset(angle)
	local radians = math.rad(angle)
	local cosine, sine = math.cos(radians), math.sin(radians)
	local radius = Minimap:GetWidth() / 2 + 6

	if IsSquareMinimap() then
		local halfHeight = Minimap:GetHeight() / 2 + 6
		local scale = math.min(radius / math.max(math.abs(cosine), 0.001), halfHeight / math.max(math.abs(sine), 0.001))
		return cosine * scale, sine * scale
	end

	return cosine * radius, sine * radius
end

local minimapButton

local function UpdatePosition(angle)
	local x, y = GetButtonOffset(angle)
	minimapButton:ClearAllPoints()
	minimapButton:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function CreateMinimapButton()
	minimapButton = CreateFrame("Button", "PocketNotesMinimapButton", Minimap)
	minimapButton:SetSize(33, 33)
	minimapButton:SetFrameStrata("MEDIUM")
	minimapButton:SetFrameLevel(8)
	minimapButton:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

	local overlay = minimapButton:CreateTexture(nil, "OVERLAY")
	overlay:SetSize(53, 53)
	overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	overlay:SetPoint("TOPLEFT")

	local icon = minimapButton:CreateTexture(nil, "BACKGROUND")
	icon:SetSize(21, 21)
	icon:SetTexture(PocketNotes.ICON_TEXTURE)
	icon:SetPoint("CENTER", 0, 1)

	minimapButton:RegisterForDrag("LeftButton")
	minimapButton:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", function()
			local minimapX, minimapY = Minimap:GetCenter()
			local cursorX, cursorY = GetCursorPosition()
			local scale = Minimap:GetEffectiveScale()
			cursorX, cursorY = cursorX / scale, cursorY / scale
			local angle = math.deg(math.atan2(cursorY - minimapY, cursorX - minimapX))
			PocketNotesDB.minimap.angle = angle
			UpdatePosition(angle)
		end)
	end)
	minimapButton:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
	end)

	minimapButton:SetScript("OnClick", function()
		PocketNotes.UI.Toggle()
	end)

	minimapButton:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine(L.addonTitle)
		GameTooltip:AddLine(L.minimapTooltipClick, 1, 1, 1)
		GameTooltip:AddLine(L.minimapTooltipDrag, 1, 1, 1)
		GameTooltip:Show()
	end)
	minimapButton:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)

	UpdatePosition(PocketNotesDB.minimap.angle or DEFAULT_ANGLE)
end

-- Button collectors find the button among the minimap children and hook Show and Hide,
-- so a hidden button is never created and visibility only changes via Show/Hide.
function MinimapButton.Update()
	local shown = not PocketNotesDB.settings.hideMinimapButton

	if not minimapButton then
		if not shown then
			return
		end
		CreateMinimapButton()
	end

	if shown then
		minimapButton:Show()
	else
		minimapButton:Hide()
	end
end
