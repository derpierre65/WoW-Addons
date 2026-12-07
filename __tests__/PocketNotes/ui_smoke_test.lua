-- Loads the addon against a permissive frame stub and drives the UI. Catches Lua errors, not API mistakes.
-- Run from the workspace root: lua __tests__/PocketNotes/ui_smoke_test.lua
-- Capitalised child keys that real frames only have with certain templates.
local MISSING_FIELDS = { Text = true }
local createdFrames = {}

local function NewFrame(name, parent)
	local frame = { _scripts = {}, _shown = true, _children = {} }
	local overrides = {
		GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end,
		GetFrameLevel = function() return 2 end,
		GetWidth = function() return 300 end,
		GetHeight = function() return 100 end,
		GetStringWidth = function() return 50 end,
		GetVerticalScroll = function() return 0 end,
		GetNumLetters = function(self) return #(self._text or "") end,
		GetCenter = function() return 0, 0 end,
		GetTop = function() return 500 end,
		GetBottom = function() return 0 end,
		GetVerticalScrollRange = function() return 0 end,
		GetEffectiveScale = function() return 1 end,
		GetName = function() return name end,
		IsShown = function(self) return self._shown end,
		HasFocus = function() return false end,
		IsMouseOver = function() return false end,
		Show = function(self) self._shown = true; if self._scripts.OnShow then self._scripts.OnShow(self) end end,
		Hide = function(self) self._shown = false; if self._scripts.OnHide then self._scripts.OnHide(self) end end,
		SetShown = function(self, shown) if shown then self:Show() else self:Hide() end end,
		SetScript = function(self, event, handler) self._scripts[event] = handler end,
		HookScript = function(self, event, handler)
			local previous = self._scripts[event]
			self._scripts[event] = function(...)
				if previous then previous(...) end
				handler(...)
			end
		end,
		SetText = function(self, text) self._text = text end,
		GetText = function(self) return self._text or "" end,
		SetChecked = function(self, checked) self._checked = checked end,
		GetChecked = function(self) return self._checked end,
		SetScrollChild = function(self, child) self._scrollChild = child end,
		RegisterEvent = function(self, event) self._events = self._events or {}; self._events[event] = true end,
		CreateTexture = function() return NewFrame() end,
		CreateFontString = function() return NewFrame() end,
		GetHighlightTexture = function() return NewFrame() end,
	}
	setmetatable(frame, {
		__index = function(_, key)
			if overrides[key] then
				return overrides[key]
			end
			if type(key) == "string" and key:match("^%u") and not MISSING_FIELDS[key] then
				return function() end
			end
			return nil
		end,
	})
	if name then
		_G[name] = frame
	end
	if parent then
		table.insert(parent._children, frame)
	end
	createdFrames[#createdFrames + 1] = frame
	return frame
end

function CreateFrame(_, name, parent) return NewFrame(name, parent) end
function GetLocale() return "deDE" end
local cursorY = 0
function GetCursorPosition() return 0, cursorY end
function UnitName() return "Tester" end
UIParent = NewFrame()
Minimap = NewFrame()
GameTooltip = NewFrame()
UISpecialFrames = {}
BackdropTemplateMixin = true
SlashCmdList = {}
ACCEPT, CANCEL, YES, NO = "Accept", "Cancel", "Yes", "No"
ChatFontNormal = {}
Settings = { RegisterCanvasLayoutCategory = function() return {} end, RegisterAddOnCategory = function() end }
function PanelTemplates_SetNumTabs() end
function PanelTemplates_SetTab(frame, index) frame._selectedTab = index end
function PanelTemplates_TabResize() end

local dialog = NewFrame()
dialog._editBox = NewFrame()
function dialog:GetEditBox() return self._editBox end
StaticPopupDialogs = {}
function StaticPopup_Show(which, textArgument, _, data)
	dialog.which, dialog.textArgument, dialog.data = which, textArgument, data
	if StaticPopupDialogs[which].OnShow then
		StaticPopupDialogs[which].OnShow(dialog, data)
	end
end

-- The check button template creates this label on real clients.
PocketNotesHideMinimapCheckboxText = NewFrame()

local namespace = {}
for _, file in ipairs({ "Localization", "Data", "UI", "Minimap", "Options", "Main" }) do
	assert(loadfile("PocketNotes/" .. file .. ".lua"))("PocketNotes", namespace)
end

local failures = 0
local function Check(condition, message)
	if not condition then
		failures = failures + 1
		print("FAIL: " .. message)
	end
end

local eventFrame
for _, frame in ipairs(createdFrames) do
	if frame._events and frame._events.ADDON_LOADED then
		eventFrame = frame
	end
end
eventFrame._scripts.OnEvent(eventFrame, "ADDON_LOADED", "PocketNotes")
eventFrame._scripts.OnEvent(eventFrame, "PLAYER_LOGIN")
Check(PocketNotesDB and PocketNotesCharDB, "databases are initialised")
Check(PocketNotesMinimapButton ~= nil, "minimap button is created")

SlashCmdList.POCKETNOTES()
Check(PocketNotesWindow:IsShown(), "slash command opens the window")
Check(PocketNotesWindow._selectedTab == 1, "general tab is selected")

local function AcceptDialog(title)
	dialog._editBox._text = title
	return StaticPopupDialogs[dialog.which].OnAccept(dialog, dialog.data)
end

-- Note
StaticPopup_Show("POCKETNOTES_TITLE", "x", nil, { mode = "create", scope = "account", entryType = "note" })
Check(AcceptDialog("   ") == true, "blank title keeps the dialog open")
Check(not AcceptDialog("My note"), "valid title closes the dialog")
local note = PocketNotesDB.store.entries[1]
Check(note and note.title == "My note", "note is created")

local noteEditBox = PocketNotesNoteScrollFrame._scrollChild
noteEditBox._text = "typed text"
noteEditBox._scripts.OnTextChanged(noteEditBox, true)
Check(note.text == "typed text", "typing saves the note")
noteEditBox._text = "programmatic"
noteEditBox._scripts.OnTextChanged(noteEditBox, false)
Check(note.text == "typed text", "programmatic text does not save")
noteEditBox._scripts.OnCursorChanged(noteEditBox, 0, -200, 0, 14)

-- To-do list via the Enter key path
StaticPopup_Show("POCKETNOTES_TITLE", "x", nil, { mode = "create", scope = "account", entryType = "todo" })
dialog._editBox._text = "My list"
StaticPopupDialogs.POCKETNOTES_TITLE.EditBoxOnEnterPressed(dialog._editBox)
local list = PocketNotesDB.store.entries[2]
Check(list and list.type == "todo", "to-do list is created via Enter")

PocketNotesTodoInput._text = "first"
PocketNotesTodoInput._scripts.OnEnterPressed(PocketNotesTodoInput)
PocketNotesTodoInput._text = "second"
PocketNotesTodoInput._scripts.OnEnterPressed(PocketNotesTodoInput)
Check(#list.items == 2, "items are added")
Check(PocketNotesTodoInput._text == "", "input is cleared after adding")

local itemRows = {}
for _, child in ipairs(PocketNotesTodoScrollFrame._scrollChild._children) do
	if child.checkbox then
		itemRows[#itemRows + 1] = child
	end
end
local firstRow = itemRows[1]
firstRow.checkbox._checked = true
firstRow.checkbox._scripts.OnClick(firstRow.checkbox)
Check(list.items[2].text == "first" and list.items[2].done, "checked item moves to the end")

local secondRow = itemRows[2]
secondRow.checkbox._checked = false
secondRow.checkbox._scripts.OnClick(secondRow.checkbox)
Check(list.items[1].text == "second" and list.items[2].text == "first", "unchecked item returns to the open block")

-- Row tops are 24 px apart from the scroll child top at 500, so 452 is the gap below row 2.
local function DragRow(row, dropY)
	row.textButton._scripts.OnDragStart(row.textButton)
	cursorY = dropY
	row.textButton._scripts.OnDragStop(row.textButton)
end

DragRow(firstRow, 452)
Check(list.items[1].text == "first" and list.items[2].text == "second", "dragging the first item below the second swaps them")
Check(PocketNotesItemEditBox._shown == false, "dropping does not open the editor")
firstRow.textButton._scripts.OnClick(firstRow.textButton)
Check(PocketNotesItemEditBox._shown == false, "the click that ends a drag is ignored")

firstRow.checkbox._checked = true
firstRow.checkbox._scripts.OnClick(firstRow.checkbox)
DragRow(itemRows[2], 500)
Check(list.items[2].text == "first" and list.items[2].done, "done item cannot be dragged into the open block")

itemRows[2].checkbox._checked = false
itemRows[2].checkbox._scripts.OnClick(itemRows[2].checkbox)
DragRow(firstRow, 404)
Check(list.items[1].text == "first" and list.items[2].text == "second", "drag below the end is clamped to the last position")

firstRow.textButton._scripts.OnMouseDown(firstRow.textButton)
firstRow.textButton._scripts.OnClick(firstRow.textButton)
Check(PocketNotesItemEditBox._shown == true, "a normal click after a drag opens the editor")
PocketNotesItemEditBox._text = "edited"
PocketNotesItemEditBox._scripts.OnEnterPressed(PocketNotesItemEditBox)
Check(list.items[1].text == "edited", "inline edit saves the item text")

firstRow.textButton._scripts.OnClick(firstRow.textButton)
PocketNotesItemEditBox._text = "discarded"
PocketNotesItemEditBox._scripts.OnEscapePressed(PocketNotesItemEditBox)
Check(list.items[1].text == "edited", "escape discards the inline edit")

firstRow.textButton._scripts.OnClick(firstRow.textButton)
PocketNotesItemEditBox._text = "kept"
itemRows[2].checkbox._checked = true
itemRows[2].checkbox._scripts.OnClick(itemRows[2].checkbox)
Check(list.items[1].text == "kept", "an open edit is saved when another item changes")

firstRow.removeButton._scripts.OnClick(firstRow.removeButton)
Check(#list.items == 1, "item is removed")

-- Rename and delete
StaticPopup_Show("POCKETNOTES_TITLE", "x", nil, { mode = "rename", scope = "account", entryId = list.id, title = list.title })
Check(dialog._editBox._text == "My list", "rename dialog is prefilled")
AcceptDialog("Renamed")
Check(list.title == "Renamed", "entry is renamed")

StaticPopup_Show("POCKETNOTES_DELETE", list.title, nil, { scope = "account", entryId = list.id })
StaticPopupDialogs.POCKETNOTES_DELETE.OnAccept(dialog, dialog.data)
Check(#PocketNotesDB.store.entries == 1, "entry is deleted")

-- Character scope
namespace.UI.SelectScope("character")
Check(PocketNotesWindow._selectedTab == 2, "character tab is selected")
StaticPopup_Show("POCKETNOTES_TITLE", "x", nil, { mode = "create", scope = "character", entryType = "note" })
AcceptDialog("Char note")
Check(#PocketNotesCharDB.store.entries == 1, "character note goes to the character database")

-- Options and minimap
PocketNotesHideMinimapCheckbox._checked = true
PocketNotesHideMinimapCheckbox._scripts.OnClick(PocketNotesHideMinimapCheckbox)
Check(not PocketNotesMinimapButton:IsShown(), "minimap button can be hidden")

SlashCmdList.POCKETNOTES()
Check(not PocketNotesWindow:IsShown(), "slash command closes the window")

if failures > 0 then
	print(failures .. " check(s) failed")
	os.exit(1)
end
print("All PocketNotes UI smoke checks passed")
