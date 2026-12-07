local _, PocketNotes = ...

local L = PocketNotes.L
local Data = PocketNotes.Data

local UI = {}
PocketNotes.UI = UI

PocketNotes.ICON_TEXTURE = "Interface\\Icons\\INV_Misc_Note_01"

local WINDOW_NAME = "PocketNotesWindow"
local WINDOW_WIDTH = 460
local WINDOW_HEIGHT = 620
local CONTENT_PADDING = 12
local CONTENT_TOP = 62
local LIST_HEIGHT = 172
local SCROLL_INSET = 6
local SCROLL_BAR_SPACE = 28
-- Width of every scroll child until its scroll frame reports its real size.
local SCROLL_CONTENT_WIDTH = WINDOW_WIDTH - CONTENT_PADDING * 2 - SCROLL_INSET - SCROLL_BAR_SPACE
local ENTRY_ROW_HEIGHT = 20
local ITEM_ROW_HEIGHT = 24
-- Width taken by the checkbox and the remove button of an item row.
local ITEM_RESERVED_WIDTH = 50
local DRAG_SCROLL_ZONE = 20
local DRAG_SCROLL_SPEED = 240
local BUTTON_GAP = 6

local TODO_ICON = "Interface\\RaidFrame\\ReadyCheck-Ready"
local HIGHLIGHT_TEXTURE = "Interface\\QuestFrame\\UI-QuestLogTitleHighlight"

local WINDOW_TEMPLATES = { "ButtonFrameTemplate", "BasicFrameTemplateWithInset" }
local TAB_TEMPLATES = { "PanelTopTabButtonTemplate", "TabButtonTemplate" }

local PANEL_BACKDROP = {
	bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	tile = true,
	tileSize = 16,
	edgeSize = 16,
	insets = { left = 4, right = 4, top = 4, bottom = 4 },
}

local SCOPES = { Data.SCOPE_ACCOUNT, Data.SCOPE_CHARACTER }

local window
local hasPanelTabs = false
local tabButtons = {}
local entryScrollFrame, entryScrollChild, entryEmptyLabel
local entryRows = {}
local detailTitle, detailEmptyLabel
local noteView, noteScrollFrame, noteEditBox
local todoView, todoScrollFrame, todoScrollChild, todoEmptyLabel, todoInput, todoInputPlaceholder
local itemRows = {}
local itemEditBox
local editingItem, editingRow
local dragGhost, dragGhostLabel, dropLine
local draggedRow, dragEntry, dropMarkerGap
local newButton, deleteButton, renameButton, newMenu
local titleDialog

local currentScope = Data.SCOPE_ACCOUNT
local selectedIds = {}

local function GetCurrentStore()
	return Data.GetStore(currentScope)
end

local function GetSelectedEntry()
	return Data.FindEntry(GetCurrentStore(), selectedIds[currentScope])
end

local function GetSelectedTodo()
	local entry = GetSelectedEntry()
	if entry and entry.type == Data.TYPE_TODO then
		return entry
	end
	return nil
end

local function CreatePanel(parent, name)
	local panel = CreateFrame("Frame", name, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	if panel.SetBackdrop then
		panel:SetBackdrop(PANEL_BACKDROP)
		panel:SetBackdropColor(0.02, 0.02, 0.08, 0.9)
		panel:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
	end
	return panel
end

local function CreateButton(parent, text, width, onClick)
	local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	button:SetSize(width, 22)
	button:SetText(text)
	button:SetScript("OnClick", onClick)
	return button
end

local function SetTooltip(frame, text)
	frame:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(text, 1, 1, 1)
		GameTooltip:Show()
	end)
	frame:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
end

local function SetWindowTitle(frame, text)
	if frame.SetTitle then
		frame:SetTitle(text)
	elseif frame.TitleText then
		frame.TitleText:SetText(text)
	elseif frame.TitleContainer and frame.TitleContainer.TitleText then
		frame.TitleContainer.TitleText:SetText(text)
	end
end

local function SetWindowPortrait(frame, texture)
	if frame.SetPortraitToAsset then
		frame:SetPortraitToAsset(texture)
		return
	end
	local portrait = frame.portrait or (frame.PortraitContainer and frame.PortraitContainer.portrait)
	if portrait and SetPortraitToTexture then
		SetPortraitToTexture(portrait, texture)
	end
end

-- Standard Blizzard frame when the client has one, otherwise a plain backdrop panel.
local function CreateWindowFrame()
	for _, template in ipairs(WINDOW_TEMPLATES) do
		local success, frame = pcall(CreateFrame, "Frame", WINDOW_NAME, UIParent, template)
		if success then
			if type(frame.Inset) == "table" then
				frame.Inset:Hide()
			end
			SetWindowTitle(frame, L.addonTitle)
			local hasPortrait = template == "ButtonFrameTemplate"
			if hasPortrait then
				SetWindowPortrait(frame, PocketNotes.ICON_TEXTURE)
			end
			return frame, hasPortrait
		end
	end

	local frame = CreatePanel(UIParent, WINDOW_NAME)
	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOP", 0, -10)
	title:SetText(L.addonTitle)
	local closeButton = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	closeButton:SetPoint("TOPRIGHT", -2, -2)
	return frame, false
end

local function SaveWindowPosition(frame)
	local point, _, relativePoint, x, y = frame:GetPoint()
	local saved = PocketNotesDB.window
	saved.point, saved.relativePoint, saved.x, saved.y = point, relativePoint, x, y
end

-- Scroll areas and row lists --------------------------------------------------

local function CreateScrollArea(parent, name, bottomInset, childType)
	local scrollFrame = CreateFrame("ScrollFrame", name, parent, "UIPanelScrollFrameTemplate")
	scrollFrame:SetPoint("TOPLEFT", SCROLL_INSET, -SCROLL_INSET)
	scrollFrame:SetPoint("BOTTOMRIGHT", -SCROLL_BAR_SPACE, bottomInset)

	local scrollChild = CreateFrame(childType or "Frame", nil, scrollFrame)
	scrollChild:SetSize(SCROLL_CONTENT_WIDTH, 1)
	scrollFrame:SetScrollChild(scrollChild)
	scrollFrame:SetScript("OnSizeChanged", function(_, width)
		if width and width > 0 then
			scrollChild:SetWidth(width)
		end
	end)
	return scrollFrame, scrollChild
end

local function ScrollRangeIntoView(scrollFrame, top, bottom)
	scrollFrame:UpdateScrollChildRect()
	local offset = scrollFrame:GetVerticalScroll()
	local visibleHeight = scrollFrame:GetHeight()
	if top < offset then
		scrollFrame:SetVerticalScroll(top)
	elseif bottom > offset + visibleHeight then
		scrollFrame:SetVerticalScroll(bottom - visibleHeight)
	end
end

local function AnchorRow(row, scrollChild, index, height)
	local offset = -(index - 1) * height
	row:SetHeight(height)
	row:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, offset)
	row:SetPoint("TOPRIGHT", scrollChild, "TOPRIGHT", 0, offset)
end

-- Hides the pooled rows past count and sizes the scroll child to the shown ones.
local function FinishRows(rows, count, scrollChild, height, emptyLabel)
	for index = count + 1, #rows do
		rows[index]:Hide()
	end
	scrollChild:SetHeight(math.max(count * height, 1))
	emptyLabel:SetShown(count == 0)
end

-- Entry list ------------------------------------------------------------------

local function CreateEntryRow(index)
	local row = CreateFrame("Button", nil, entryScrollChild)
	AnchorRow(row, entryScrollChild, index, ENTRY_ROW_HEIGHT)

	row.selectedTexture = row:CreateTexture(nil, "BACKGROUND")
	row.selectedTexture:SetTexture(HIGHLIGHT_TEXTURE)
	row.selectedTexture:SetBlendMode("ADD")
	row.selectedTexture:SetVertexColor(1, 0.82, 0)
	row.selectedTexture:SetAllPoints()
	row.selectedTexture:Hide()

	row:SetHighlightTexture(HIGHLIGHT_TEXTURE, "ADD")
	row:GetHighlightTexture():SetVertexColor(0.6, 0.6, 0.6)

	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(14, 14)
	row.icon:SetPoint("LEFT", 4, 0)

	row.countLabel = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	row.countLabel:SetPoint("RIGHT", -6, 0)

	row.titleLabel = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	row.titleLabel:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
	row.titleLabel:SetPoint("RIGHT", row.countLabel, "LEFT", -6, 0)
	row.titleLabel:SetJustifyH("LEFT")
	row.titleLabel:SetWordWrap(false)

	row:SetScript("OnClick", function(self)
		UI.SelectEntry(self.entryId)
	end)

	entryRows[index] = row
	return row
end

local function RefreshList(entries)
	local selectedId = selectedIds[currentScope]
	for index, entry in ipairs(entries) do
		local row = entryRows[index] or CreateEntryRow(index)
		row.entryId = entry.id
		row.icon:SetTexture(entry.type == Data.TYPE_TODO and TODO_ICON or PocketNotes.ICON_TEXTURE)
		row.titleLabel:SetText(entry.title)

		if entry.type == Data.TYPE_TODO then
			local done, total = Data.CountItems(entry)
			row.countLabel:SetText(done .. "/" .. total)
		else
			row.countLabel:SetText("")
		end

		local isSelected = entry.id == selectedId
		row.selectedTexture:SetShown(isSelected)
		row.titleLabel:SetFontObject(isSelected and "GameFontHighlight" or "GameFontNormal")
		row:Show()
	end

	FinishRows(entryRows, #entries, entryScrollChild, ENTRY_ROW_HEIGHT, entryEmptyLabel)
end

-- To-do items -----------------------------------------------------------------

local RefreshTodo

local function RenderItemRow(row, item)
	row.checkbox:SetChecked(item.done)
	row.textLabel:SetText(item.text)
	row.textButton:Show()

	if item.done then
		local availableWidth = todoScrollChild:GetWidth() - ITEM_RESERVED_WIDTH
		row.textLabel:SetTextColor(0.5, 0.5, 0.5)
		row.strikeLine:SetWidth(math.max(math.min(row.textLabel:GetStringWidth(), availableWidth), 1))
		row.strikeLine:Show()
	else
		row.textLabel:SetTextColor(1, 1, 1)
		row.strikeLine:Hide()
	end
end

-- The edit state is cleared before ClearFocus, whose focus-lost hook calls back in here.
local function EndItemEdit(save)
	local item, row = editingItem, editingRow
	if not item then
		return
	end
	editingItem, editingRow = nil, nil

	if save then
		Data.SetItemText(item, itemEditBox:GetText())
	end
	itemEditBox:ClearFocus()
	itemEditBox:Hide()
	RenderItemRow(row, item)
end

local function StartItemEdit(row)
	EndItemEdit(true)
	editingItem, editingRow = row.item, row
	row.textButton:Hide()
	itemEditBox:ClearAllPoints()
	itemEditBox:SetPoint("TOPLEFT", row.textButton, "TOPLEFT", 6, -2)
	itemEditBox:SetPoint("BOTTOMRIGHT", row.textButton, "BOTTOMRIGHT", 0, 2)
	itemEditBox:SetText(row.item.text)
	itemEditBox:Show()
	itemEditBox:SetFocus()
	itemEditBox:HighlightText()
end

-- Runs action on the selected to-do list and redraws it. Returns what the action returned.
local function ChangeSelectedTodo(action)
	local entry = GetSelectedTodo()
	if not entry then
		return nil
	end
	local result = action(entry)
	RefreshTodo(entry)
	RefreshList(Data.GetEntries(GetCurrentStore()))
	return result
end

-- Drag and drop ---------------------------------------------------------------

local function GetScaledCursorY()
	local _, cursorY = GetCursorPosition()
	return cursorY / todoScrollFrame:GetEffectiveScale()
end

local function GetDropTarget(cursorY)
	local gap = math.floor((todoScrollChild:GetTop() - cursorY) / ITEM_ROW_HEIGHT + 0.5)
	return Data.GetDropTarget(dragEntry, draggedRow.itemIndex, gap)
end

local function UpdateItemDrag(_, elapsed)
	if not draggedRow then
		return
	end
	local cursorY = GetScaledCursorY()

	local scrollStep = 0
	if cursorY > todoScrollFrame:GetTop() - DRAG_SCROLL_ZONE then
		scrollStep = -DRAG_SCROLL_SPEED * elapsed
	elseif cursorY < todoScrollFrame:GetBottom() + DRAG_SCROLL_ZONE then
		scrollStep = DRAG_SCROLL_SPEED * elapsed
	end
	if scrollStep ~= 0 then
		local maximum = todoScrollFrame:GetVerticalScrollRange()
		todoScrollFrame:SetVerticalScroll(math.max(0, math.min(maximum, todoScrollFrame:GetVerticalScroll() + scrollStep)))
	end

	dragGhost:ClearAllPoints()
	dragGhost:SetPoint("LEFT", todoScrollFrame, "BOTTOMLEFT", 0, cursorY - todoScrollFrame:GetBottom())

	local targetIndex, markerGap = GetDropTarget(cursorY)
	if targetIndex == draggedRow.itemIndex then
		markerGap = nil
	end
	if markerGap == dropMarkerGap then
		return
	end
	dropMarkerGap = markerGap
	if not markerGap then
		dropLine:Hide()
		return
	end
	local offset = -markerGap * ITEM_ROW_HEIGHT + 1
	dropLine:ClearAllPoints()
	dropLine:SetPoint("TOPLEFT", todoScrollChild, "TOPLEFT", 0, offset)
	dropLine:SetPoint("TOPRIGHT", todoScrollChild, "TOPRIGHT", 0, offset)
	dropLine:Show()
end

local function StopItemDrag()
	if not draggedRow then
		return
	end
	draggedRow:SetAlpha(1)
	draggedRow, dragEntry, dropMarkerGap = nil, nil, nil
	dragGhost:Hide()
	dropLine:Hide()
end

local function StartItemDrag(row)
	local entry = GetSelectedTodo()
	if not entry then
		return
	end
	EndItemEdit(true)
	GameTooltip:Hide()
	draggedRow, dragEntry = row, entry
	row:SetAlpha(0.4)
	dragGhostLabel:SetText(row.item.text)
	dragGhost:SetWidth(todoScrollFrame:GetWidth())
	dragGhost:Show()
	UpdateItemDrag(dragGhost, 0)
end

local function FinishItemDrag()
	if not draggedRow then
		return
	end
	local fromIndex = draggedRow.itemIndex
	local targetIndex = GetDropTarget(GetScaledCursorY())
	StopItemDrag()
	ChangeSelectedTodo(function(entry)
		Data.MoveItemTo(entry, fromIndex, targetIndex)
	end)
end

local function CreateItemRow(index)
	local row = CreateFrame("Frame", nil, todoScrollChild)
	AnchorRow(row, todoScrollChild, index, ITEM_ROW_HEIGHT)

	row.checkbox = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
	row.checkbox:SetSize(22, 22)
	row.checkbox:SetPoint("LEFT", 0, 0)
	row.checkbox:SetScript("OnClick", function(self)
		ChangeSelectedTodo(function(entry)
			Data.SetItemDone(entry, row.itemIndex, self:GetChecked())
		end)
	end)

	row.removeButton = CreateFrame("Button", nil, row)
	row.removeButton:SetSize(16, 16)
	row.removeButton:SetPoint("RIGHT", -2, 0)
	row.removeButton:SetNormalTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
	row.removeButton:SetPushedTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Down")
	row.removeButton:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	row.removeButton:SetScript("OnClick", function()
		ChangeSelectedTodo(function(entry)
			Data.RemoveItem(entry, row.itemIndex)
		end)
	end)
	SetTooltip(row.removeButton, L.tooltipRemove)

	row.textButton = CreateFrame("Button", nil, row)
	row.textButton:SetPoint("TOPLEFT", row.checkbox, "TOPRIGHT", 2, 0)
	row.textButton:SetPoint("BOTTOMRIGHT", row.removeButton, "BOTTOMLEFT", -6, -4)
	row.textButton:RegisterForDrag("LeftButton")
	-- Reset on mouse down, because a release outside the button never reaches OnClick.
	row.textButton:SetScript("OnMouseDown", function(self)
		self.wasDragged = nil
	end)
	row.textButton:SetScript("OnDragStart", function(self)
		self.wasDragged = true
		StartItemDrag(row)
	end)
	row.textButton:SetScript("OnDragStop", FinishItemDrag)
	row.textButton:SetScript("OnClick", function(self)
		if not self.wasDragged then
			StartItemEdit(row)
		end
	end)
	SetTooltip(row.textButton, L.tooltipEditItem)

	row.textLabel = row.textButton:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	row.textLabel:SetPoint("LEFT", 0, 0)
	row.textLabel:SetPoint("RIGHT", 0, 0)
	row.textLabel:SetJustifyH("LEFT")
	row.textLabel:SetWordWrap(false)

	-- FontStrings have no strikethrough style.
	row.strikeLine = row.textButton:CreateTexture(nil, "OVERLAY")
	row.strikeLine:SetColorTexture(0.6, 0.6, 0.6, 1)
	row.strikeLine:SetHeight(1)
	row.strikeLine:SetPoint("LEFT", row.textLabel, "LEFT", 0, 0)

	itemRows[index] = row
	return row
end

RefreshTodo = function(entry)
	-- Rows are rebound by position below, so an open edit has to end first.
	EndItemEdit(true)

	for index, item in ipairs(entry.items) do
		local row = itemRows[index] or CreateItemRow(index)
		row.itemIndex, row.item = index, item
		RenderItemRow(row, item)
		row:Show()
	end

	FinishRows(itemRows, #entry.items, todoScrollChild, ITEM_ROW_HEIGHT, todoEmptyLabel)
end

local function AddTodoItem()
	local index = ChangeSelectedTodo(function(entry)
		return Data.AddItem(entry, todoInput:GetText())
	end)
	if index then
		todoInput:SetText("")
		ScrollRangeIntoView(todoScrollFrame, (index - 1) * ITEM_ROW_HEIGHT, index * ITEM_ROW_HEIGHT)
	end
end

local function UpdateTodoPlaceholder()
	todoInputPlaceholder:SetShown(todoInput:GetText() == "" and not todoInput:HasFocus())
end

-- Detail area -----------------------------------------------------------------

local function RefreshDetail()
	EndItemEdit(true)
	noteEditBox:ClearFocus()

	local entry = GetSelectedEntry()
	deleteButton:SetEnabled(entry ~= nil)
	renameButton:SetEnabled(entry ~= nil)

	if not entry then
		detailTitle:SetText("")
		detailEmptyLabel:Show()
		noteView:Hide()
		todoView:Hide()
		return
	end

	detailTitle:SetText(entry.title)
	detailEmptyLabel:Hide()

	if entry.type == Data.TYPE_TODO then
		noteView:Hide()
		todoView:Show()
		todoInput:SetText("")
		UpdateTodoPlaceholder()
		todoScrollFrame:SetVerticalScroll(0)
		RefreshTodo(entry)
	else
		todoView:Hide()
		noteView:Show()
		noteEditBox:SetText(entry.text or "")
		noteEditBox:SetCursorPosition(0)
		noteScrollFrame:SetVerticalScroll(0)
	end
end

function UI.Refresh()
	if not window then
		return
	end

	for index, scope in ipairs(SCOPES) do
		if scope == currentScope then
			if hasPanelTabs then
				PanelTemplates_SetTab(window, index)
			else
				tabButtons[index]:LockHighlight()
			end
		elseif not hasPanelTabs then
			tabButtons[index]:UnlockHighlight()
		end
	end

	local store = GetCurrentStore()
	local entries = Data.GetEntries(store)
	if not Data.FindEntry(store, selectedIds[currentScope]) then
		selectedIds[currentScope] = entries[1] and entries[1].id
	end

	RefreshList(entries)
	RefreshDetail()
end

function UI.SelectEntry(id)
	selectedIds[currentScope] = id
	UI.Refresh()
end

function UI.SelectScope(scope)
	if scope == currentScope then
		return
	end
	currentScope = scope
	entryScrollFrame:SetVerticalScroll(0)
	UI.Refresh()
end

local function DeleteEntry(scope, id)
	local neighbourId = Data.DeleteEntry(Data.GetStore(scope), id)
	if selectedIds[scope] == id then
		selectedIds[scope] = neighbourId
	end
	UI.Refresh()
end

-- Dialogs ---------------------------------------------------------------------

local function GetDialogEditBox(dialog)
	if dialog.GetEditBox then
		return dialog:GetEditBox()
	end
	return dialog.editBox or dialog.EditBox or (dialog:GetName() and _G[dialog:GetName() .. "EditBox"])
end

local function ApplyTitleDialog(dialog, data)
	if not data then
		return false
	end
	local title = GetDialogEditBox(dialog):GetText()
	local store = Data.GetStore(data.scope)

	if data.mode == "create" then
		local entry = Data.CreateEntry(store, data.entryType, title)
		if not entry then
			return false
		end
		currentScope = data.scope
		selectedIds[data.scope] = entry.id
		entryScrollFrame:SetVerticalScroll(0)
		UI.Refresh()
		if entry.type == Data.TYPE_TODO then
			todoInput:SetFocus()
		else
			noteEditBox:SetFocus()
		end
		return true
	end

	local entry = Data.FindEntry(store, data.entryId)
	if not entry or not Data.RenameEntry(entry, title) then
		return false
	end
	UI.Refresh()
	return true
end

StaticPopupDialogs["POCKETNOTES_TITLE"] = {
	text = "%s",
	button1 = ACCEPT,
	button2 = CANCEL,
	hasEditBox = true,
	maxLetters = 100,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
	OnShow = function(self, data)
		-- Edit box callbacks don't get the dialog on every client.
		titleDialog = self
		local editBox = GetDialogEditBox(self)
		editBox:SetText(data and data.title or "")
		editBox:HighlightText()
		editBox:SetFocus()
	end,
	OnHide = function(self)
		if titleDialog == self then
			titleDialog = nil
		end
	end,
	-- Returning true keeps the dialog open.
	OnAccept = function(self, data)
		return not ApplyTitleDialog(self, data)
	end,
	EditBoxOnEnterPressed = function()
		local dialog = titleDialog
		if dialog and ApplyTitleDialog(dialog, dialog.data) then
			dialog:Hide()
		end
	end,
	EditBoxOnEscapePressed = function()
		if titleDialog then
			titleDialog:Hide()
		end
	end,
}

StaticPopupDialogs["POCKETNOTES_DELETE"] = {
	text = L.confirmDelete,
	button1 = YES,
	button2 = NO,
	showAlert = true,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
	OnAccept = function(_, data)
		if data then
			DeleteEntry(data.scope, data.entryId)
		end
	end,
}

local function ShowCreateDialog(entryType)
	local prompt = entryType == Data.TYPE_TODO and L.promptNewTodo or L.promptNewNote
	StaticPopup_Show("POCKETNOTES_TITLE", prompt, nil, { mode = "create", scope = currentScope, entryType = entryType })
end

local function ShowRenameDialog()
	local entry = GetSelectedEntry()
	if entry then
		StaticPopup_Show("POCKETNOTES_TITLE", L.promptRename, nil, { mode = "rename", scope = currentScope, entryId = entry.id, title = entry.title })
	end
end

local function ShowDeleteDialog()
	local entry = GetSelectedEntry()
	if entry then
		StaticPopup_Show("POCKETNOTES_DELETE", entry.title, nil, { scope = currentScope, entryId = entry.id })
	end
end

-- Window construction ---------------------------------------------------------

local function CreateScopeTab(index, text)
	for _, template in ipairs(TAB_TEMPLATES) do
		local success, tab = pcall(CreateFrame, "Button", WINDOW_NAME .. "Tab" .. index, window, template)
		if success then
			tab:SetID(index)
			tab:SetText(text)
			if PanelTemplates_TabResize then
				pcall(PanelTemplates_TabResize, tab, 0, nil, 90)
			end
			return tab, true
		end
	end

	return CreateButton(window, text, 120), false
end

local function CreateTabs(tabStartX)
	local labels = { L.tabGeneral, UnitName("player") }
	local isPanelTab
	for index, scope in ipairs(SCOPES) do
		local tab
		tab, isPanelTab = CreateScopeTab(index, labels[index])
		tab:SetScript("OnClick", function()
			if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB then
				PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
			end
			UI.SelectScope(scope)
		end)
		if index == 1 then
			tab:SetPoint("BOTTOMLEFT", window, "TOPLEFT", tabStartX, -CONTENT_TOP + 2)
		else
			tab:SetPoint("LEFT", tabButtons[index - 1], "RIGHT", 2, 0)
		end
		tabButtons[index] = tab
	end

	window.Tabs = tabButtons
	hasPanelTabs = isPanelTab and PanelTemplates_SetNumTabs ~= nil
	if hasPanelTabs then
		PanelTemplates_SetNumTabs(window, #SCOPES)
	end
end

local function CreateEntryList()
	local listPanel = CreatePanel(window)
	listPanel:SetPoint("TOPLEFT", CONTENT_PADDING, -CONTENT_TOP)
	listPanel:SetPoint("TOPRIGHT", -CONTENT_PADDING, -CONTENT_TOP)
	listPanel:SetHeight(LIST_HEIGHT)

	entryScrollFrame, entryScrollChild = CreateScrollArea(listPanel, "PocketNotesEntryScrollFrame", SCROLL_INSET)

	entryEmptyLabel = listPanel:CreateFontString(nil, "ARTWORK", "GameFontDisable")
	entryEmptyLabel:SetPoint("CENTER")
	entryEmptyLabel:SetText(L.emptyList)

	return listPanel
end

local function CreateNoteView(detailPanel)
	noteView = CreateFrame("Frame", nil, detailPanel)
	noteView:SetAllPoints()

	noteScrollFrame, noteEditBox = CreateScrollArea(noteView, "PocketNotesNoteScrollFrame", SCROLL_INSET, "EditBox")
	noteEditBox:SetMultiLine(true)
	noteEditBox:SetAutoFocus(false)
	noteEditBox:SetMaxLetters(0)
	noteEditBox:SetFontObject(ChatFontNormal)
	noteEditBox:SetTextInsets(4, 4, 4, 4)

	-- Only typing saves: SetText while switching entries must not write into the newly selected entry.
	noteEditBox:SetScript("OnTextChanged", function(self, userInput)
		if not userInput then
			return
		end
		local entry = GetSelectedEntry()
		if entry and entry.type == Data.TYPE_NOTE then
			entry.text = self:GetText()
		end
	end)
	noteEditBox:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
	end)
	noteEditBox:SetScript("OnCursorChanged", function(_, _, y, _, height)
		ScrollRangeIntoView(noteScrollFrame, -y, -y + height)
	end)

	-- The edit box is only as tall as its text, so clicks below it still have to focus it.
	local clickCatcher = CreateFrame("Button", nil, noteView)
	clickCatcher:SetAllPoints(noteScrollFrame)
	clickCatcher:SetFrameLevel(noteScrollFrame:GetFrameLevel() - 1)
	clickCatcher:SetScript("OnClick", function()
		noteEditBox:SetFocus()
		noteEditBox:SetCursorPosition(noteEditBox:GetNumLetters())
	end)
end

local function CreateTodoView(detailPanel)
	todoView = CreateFrame("Frame", nil, detailPanel)
	todoView:SetAllPoints()

	local addButton = CreateButton(todoView, L.buttonAdd, 96, AddTodoItem)
	addButton:SetPoint("BOTTOMRIGHT", -8, 8)

	todoInput = CreateFrame("EditBox", "PocketNotesTodoInput", todoView, "InputBoxTemplate")
	todoInput:SetAutoFocus(false)
	todoInput:SetHeight(20)
	todoInput:SetPoint("BOTTOMLEFT", 14, 9)
	todoInput:SetPoint("RIGHT", addButton, "LEFT", -8, 0)
	todoInput:SetScript("OnEnterPressed", AddTodoItem)
	todoInput:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
	end)
	todoInput:HookScript("OnTextChanged", UpdateTodoPlaceholder)
	todoInput:HookScript("OnEditFocusGained", UpdateTodoPlaceholder)
	todoInput:HookScript("OnEditFocusLost", UpdateTodoPlaceholder)

	todoInputPlaceholder = todoInput:CreateFontString(nil, "ARTWORK", "GameFontDisable")
	todoInputPlaceholder:SetPoint("LEFT", 2, 0)
	todoInputPlaceholder:SetText(L.newItemPlaceholder)

	todoScrollFrame, todoScrollChild = CreateScrollArea(todoView, "PocketNotesTodoScrollFrame", 36)

	todoEmptyLabel = todoView:CreateFontString(nil, "ARTWORK", "GameFontDisable")
	todoEmptyLabel:SetPoint("CENTER", todoScrollFrame, "CENTER")
	todoEmptyLabel:SetText(L.emptyTodo)

	itemEditBox = CreateFrame("EditBox", "PocketNotesItemEditBox", todoScrollChild, "InputBoxTemplate")
	itemEditBox:SetAutoFocus(false)
	itemEditBox:SetFrameLevel(todoScrollChild:GetFrameLevel() + 10)
	itemEditBox:Hide()
	itemEditBox:SetScript("OnEnterPressed", function()
		EndItemEdit(true)
	end)
	itemEditBox:SetScript("OnEscapePressed", function()
		EndItemEdit(false)
	end)
	itemEditBox:HookScript("OnEditFocusLost", function()
		EndItemEdit(true)
	end)

	dropLine = CreateFrame("Frame", nil, todoScrollChild)
	dropLine:SetHeight(2)
	dropLine:SetFrameLevel(todoScrollChild:GetFrameLevel() + 20)
	dropLine:Hide()
	local dropLineTexture = dropLine:CreateTexture(nil, "OVERLAY")
	dropLineTexture:SetColorTexture(1, 0.82, 0, 1)
	dropLineTexture:SetAllPoints()

	dragGhost = CreatePanel(todoView)
	dragGhost:SetHeight(ITEM_ROW_HEIGHT + 6)
	dragGhost:SetFrameStrata("DIALOG")
	dragGhost:SetAlpha(0.85)
	dragGhost:Hide()
	dragGhost:SetScript("OnUpdate", UpdateItemDrag)

	dragGhostLabel = dragGhost:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	dragGhostLabel:SetPoint("LEFT", 30, 0)
	dragGhostLabel:SetPoint("RIGHT", -8, 0)
	dragGhostLabel:SetJustifyH("LEFT")
	dragGhostLabel:SetWordWrap(false)
end

local function CreateNewMenu()
	newMenu = CreatePanel(window)
	newMenu:SetSize(150, 66)
	newMenu:SetPoint("BOTTOMLEFT", newButton, "TOPLEFT", 0, 2)
	newMenu:SetFrameStrata("DIALOG")
	newMenu:Hide()

	local noteOption = CreateButton(newMenu, L.menuNote, 134, function()
		newMenu:Hide()
		ShowCreateDialog(Data.TYPE_NOTE)
	end)
	noteOption:SetPoint("TOP", 0, -9)

	local todoOption = CreateButton(newMenu, L.menuTodo, 134, function()
		newMenu:Hide()
		ShowCreateDialog(Data.TYPE_TODO)
	end)
	todoOption:SetPoint("TOP", noteOption, "BOTTOM", 0, -4)

	-- GLOBAL_MOUSE_DOWN is missing on some clients; the menu then only closes via its buttons.
	newMenu:SetScript("OnShow", function(self)
		pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN")
	end)
	newMenu:SetScript("OnHide", function(self)
		pcall(self.UnregisterEvent, self, "GLOBAL_MOUSE_DOWN")
	end)
	newMenu:SetScript("OnEvent", function(self)
		if not self:IsMouseOver() and not newButton:IsMouseOver() then
			self:Hide()
		end
	end)
end

local function CreateBottomButtons()
	local buttonWidth = math.floor((WINDOW_WIDTH - CONTENT_PADDING * 2 - BUTTON_GAP * 2) / 3)

	newButton = CreateButton(window, L.buttonNew, buttonWidth, function()
		newMenu:SetShown(not newMenu:IsShown())
	end)
	newButton:SetPoint("BOTTOMLEFT", CONTENT_PADDING, 4)

	deleteButton = CreateButton(window, L.buttonDelete, buttonWidth, ShowDeleteDialog)
	deleteButton:SetPoint("LEFT", newButton, "RIGHT", BUTTON_GAP, 0)

	renameButton = CreateButton(window, L.buttonRename, buttonWidth, ShowRenameDialog)
	renameButton:SetPoint("LEFT", deleteButton, "RIGHT", BUTTON_GAP, 0)
end

local function CreateWindow()
	local hasPortrait
	window, hasPortrait = CreateWindowFrame()
	window:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
	window:SetFrameStrata("MEDIUM")
	window:SetToplevel(true)
	window:SetClampedToScreen(true)
	window:SetMovable(true)
	window:EnableMouse(true)
	window:RegisterForDrag("LeftButton")
	window:SetScript("OnDragStart", window.StartMoving)
	window:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		SaveWindowPosition(self)
	end)

	local saved = PocketNotesDB.window
	if saved.point then
		window:SetPoint(saved.point, UIParent, saved.relativePoint or saved.point, saved.x, saved.y)
	else
		window:SetPoint("CENTER")
	end

	CreateTabs(hasPortrait and 64 or CONTENT_PADDING)
	local listPanel = CreateEntryList()

	detailTitle = window:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	detailTitle:SetPoint("TOPLEFT", listPanel, "BOTTOMLEFT", 4, -10)
	detailTitle:SetPoint("RIGHT", listPanel, "RIGHT", -4, 0)
	detailTitle:SetJustifyH("LEFT")
	detailTitle:SetWordWrap(false)

	local detailPanel = CreatePanel(window)
	detailPanel:SetPoint("TOPLEFT", listPanel, "BOTTOMLEFT", 0, -34)
	detailPanel:SetPoint("BOTTOMRIGHT", -CONTENT_PADDING, 30)

	detailEmptyLabel = detailPanel:CreateFontString(nil, "ARTWORK", "GameFontDisable")
	detailEmptyLabel:SetPoint("CENTER")
	detailEmptyLabel:SetText(L.emptyDetail)

	CreateNoteView(detailPanel)
	CreateTodoView(detailPanel)
	CreateBottomButtons()
	CreateNewMenu()

	window:SetScript("OnShow", UI.Refresh)
	window:SetScript("OnHide", function()
		StopItemDrag()
		EndItemEdit(true)
		noteEditBox:ClearFocus()
		todoInput:ClearFocus()
		newMenu:Hide()
	end)

	window:Hide()
	table.insert(UISpecialFrames, WINDOW_NAME)
end

function UI.Toggle()
	if not window then
		CreateWindow()
	end
	window:SetShown(not window:IsShown())
end
