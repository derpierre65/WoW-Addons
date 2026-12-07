-- Run from the workspace root: lua __tests__/PocketNotes/data_test.lua
local PocketNotes = {}
assert(loadfile("PocketNotes/Data.lua"))("PocketNotes", PocketNotes)
local Data = PocketNotes.Data

local failures = 0
local function Check(condition, message)
	if not condition then
		failures = failures + 1
		print("FAIL: " .. message)
	end
end

local function ItemTexts(entry)
	local texts = {}
	for index, item in ipairs(entry.items) do
		texts[index] = item.text .. (item.done and "+" or "")
	end
	return table.concat(texts, ",")
end

-- Database initialisation
PocketNotesDB = nil
PocketNotesCharDB = nil
Data.InitializeDatabase()
Check(PocketNotesDB.store.nextId == 1, "account store starts at id 1")
Check(PocketNotesCharDB.store.nextId == 1, "character store starts at id 1")
Check(Data.GetStore(Data.SCOPE_ACCOUNT) == PocketNotesDB.store, "account scope maps to PocketNotesDB")
Check(Data.GetStore(Data.SCOPE_CHARACTER) == PocketNotesCharDB.store, "character scope maps to PocketNotesCharDB")

PocketNotesDB.store.entries[1] = { id = 7, type = "note", title = "Kept", text = "" }
PocketNotesDB.store.nextId = 8
Data.InitializeDatabase()
Check(#PocketNotesDB.store.entries == 1 and PocketNotesDB.store.nextId == 8, "existing data survives initialisation")

-- Entries
local store = { nextId = 1, entries = {} }
Check(Data.CreateEntry(store, Data.TYPE_NOTE, "   ") == nil, "blank title is rejected")
Check(Data.CreateEntry(store, Data.TYPE_NOTE, nil) == nil, "missing title is rejected")
local first = Data.CreateEntry(store, Data.TYPE_NOTE, "  First  ")
Check(first.title == "First", "title is trimmed")
Check(first.text == "" and first.items == nil, "note has text and no items")
local second = Data.CreateEntry(store, Data.TYPE_TODO, "Second")
Check(type(second.items) == "table" and second.text == nil, "to-do list has items and no text")
local third = Data.CreateEntry(store, Data.TYPE_NOTE, "Third")

local sorted = Data.GetEntries(store)
Check(sorted[1] == third and sorted[2] == second and sorted[3] == first, "entries are sorted newest first")
Check(Data.FindEntry(store, second.id) == second, "entry is found by id")
Check(Data.FindEntry(store, 99) == nil and Data.FindEntry(store, nil) == nil, "unknown id finds nothing")

Check(not Data.RenameEntry(first, ""), "blank rename is rejected")
Check(first.title == "First", "blank rename keeps the title")
Check(Data.RenameEntry(first, " Renamed "), "rename succeeds")
Check(first.title == "Renamed", "rename trims the title")

Check(Data.DeleteEntry(store, second.id) == first.id, "deleting a middle entry selects the older neighbour")
Check(Data.FindEntry(store, second.id) == nil, "deleted entry is gone")
Check(Data.DeleteEntry(store, first.id) == third.id, "deleting the oldest entry selects the newer neighbour")
Check(Data.DeleteEntry(store, third.id) == nil, "deleting the last entry selects nothing")
Check(#store.entries == 0, "store is empty")
local fourth = Data.CreateEntry(store, Data.TYPE_NOTE, "Fourth")
Check(fourth.id == 4, "ids are never reused")

-- Items
local list = Data.CreateEntry(store, Data.TYPE_TODO, "List")
Check(Data.AddItem(list, "  ") == nil, "blank item is rejected")
Data.AddItem(list, "a")
Data.AddItem(list, "b")
Data.AddItem(list, "c")
Check(ItemTexts(list) == "a,b,c", "items are appended")

Check(Data.SetItemDone(list, 1, true) == 3, "done item moves to the end")
Check(ItemTexts(list) == "b,c,a+", "order after checking a")
Check(Data.SetItemDone(list, 1, true) == 2, "next done item goes to the top of the done block")
Check(ItemTexts(list) == "c,b+,a+", "order after checking b")
Check(Data.AddItem(list, "d") == 2, "new item goes to the end of the open block")
Check(ItemTexts(list) == "c,d,b+,a+", "order after adding d")
Check(Data.SetItemDone(list, 4, false) == 3, "reopened item goes to the end of the open block")
Check(ItemTexts(list) == "c,d,a,b+", "order after reopening a")
Check(Data.SetItemDone(list, 1, false) == 1, "reopening an open item changes nothing")

local first, last = Data.GetItemBlockRange(list, 2)
Check(first == 1 and last == 3, "open block range")
first, last = Data.GetItemBlockRange(list, 4)
Check(first == 4 and last == 4, "done block range")
Check(Data.GetItemBlockRange(list, 9) == nil, "unknown index has no range")

Check(Data.MoveItemTo(list, 3, 1) == 1, "move to the top returns the new index")
Check(ItemTexts(list) == "a,c,d,b+", "order after moving a to the top")
Check(Data.MoveItemTo(list, 1, 3) == 3, "move down returns the new index")
Check(ItemTexts(list) == "c,d,a,b+", "order after moving a down")
Check(Data.MoveItemTo(list, 1, 4) == 3, "open item is clamped to the open block")
Check(ItemTexts(list) == "d,a,c,b+", "order after clamped move")
Check(Data.MoveItemTo(list, 4, 1) == nil, "done item cannot leave the done block")
Check(Data.MoveItemTo(list, 2, 2) == nil, "move to the same index does nothing")
Check(Data.MoveItemTo(list, 9, 1) == nil, "unknown index does nothing")
Data.MoveItemTo(list, 3, 1)
Data.MoveItemTo(list, 3, 2)
Check(ItemTexts(list) == "c,a,d,b+", "order restored for the following checks")

local target, markerGap = Data.GetDropTarget(list, 1, 2)
Check(target == 2 and markerGap == 2, "gap below the next row moves the item down by one")
target, markerGap = Data.GetDropTarget(list, 3, 0)
Check(target == 1 and markerGap == 0, "gap above the first row moves the item to the top")
target = Data.GetDropTarget(list, 1, 1)
Check(target == 1, "gap directly below the dragged row keeps it in place")
target, markerGap = Data.GetDropTarget(list, 1, 9)
Check(target == 3 and markerGap == 3, "gap past the end is clamped to the end of the open block")
target = Data.GetDropTarget(list, 4, 0)
Check(target == 4, "done item stays in the done block")
Check(Data.GetDropTarget(list, 9, 0) == nil, "unknown item has no drop target")

Check(not Data.SetItemText(list.items[1], " "), "blank item text is rejected")
Check(Data.SetItemText(list.items[1], " C "), "item text can be changed")
Check(list.items[1].text == "C", "item text is trimmed")

local done, total = Data.CountItems(list)
Check(done == 1 and total == 4, "counts done and total items")

Data.RemoveItem(list, 2)
Check(ItemTexts(list) == "C,d,b+", "item is removed")
Data.RemoveItem(list, 10)
Check(#list.items == 3, "removing an unknown index changes nothing")

if failures > 0 then
	print(failures .. " check(s) failed")
	os.exit(1)
end
print("All PocketNotes data checks passed")
