local _, PocketNotes = ...

local L = PocketNotes.L

local panel = CreateFrame("Frame", "PocketNotesOptionsPanel")
panel.name = L.addonTitle

local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 16, -16)
title:SetText(L.addonTitle)

local hideMinimapCheckbox = CreateFrame("CheckButton", "PocketNotesHideMinimapCheckbox", panel, "UICheckButtonTemplate")
hideMinimapCheckbox:SetSize(26, 26)
hideMinimapCheckbox:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -16)

local hideMinimapLabel = hideMinimapCheckbox.Text or hideMinimapCheckbox.text or _G["PocketNotesHideMinimapCheckboxText"]
hideMinimapLabel:SetText(L.settingHideMinimapButton)
hideMinimapLabel:SetFontObject("GameFontHighlight")

hideMinimapCheckbox:SetScript("OnClick", function(self)
	PocketNotesDB.settings.hideMinimapButton = self:GetChecked() and true or false
	PocketNotes.Minimap.Update()
end)

panel:SetScript("OnShow", function()
	hideMinimapCheckbox:SetChecked(PocketNotesDB.settings.hideMinimapButton)
end)

if Settings and Settings.RegisterCanvasLayoutCategory then
	local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
	Settings.RegisterAddOnCategory(category)
else
	InterfaceOptions_AddCategory(panel)
end
