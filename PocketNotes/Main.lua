local addonName, PocketNotes = ...

SLASH_POCKETNOTES1 = "/pocketnotes"
SLASH_POCKETNOTES2 = "/pnotes"
SlashCmdList["POCKETNOTES"] = function()
	PocketNotes.UI.Toggle()
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:SetScript("OnEvent", function(self, event, loadedAddonName)
	if event == "ADDON_LOADED" and loadedAddonName == addonName then
		PocketNotes.Data.InitializeDatabase()
		self:UnregisterEvent("ADDON_LOADED")
	elseif event == "PLAYER_LOGIN" then
		PocketNotes.Minimap.Update()
		self:UnregisterEvent("PLAYER_LOGIN")
	end
end)
