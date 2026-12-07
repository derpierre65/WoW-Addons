local _, PocketNotes = ...

local Data = {}
PocketNotes.Data = Data

Data.SCOPE_ACCOUNT = "account"
Data.SCOPE_CHARACTER = "character"
Data.TYPE_NOTE = "note"
Data.TYPE_TODO = "todo"

local function EnsureStore(store)
	store = store or {}
	-- Ids only grow, so "newest first" stays stable even for entries created in the same second.
	store.nextId = store.nextId or 1
	store.entries = store.entries or {}
	return store
end

function Data.InitializeDatabase()
	PocketNotesDB = PocketNotesDB or {}
	PocketNotesDB.settings = PocketNotesDB.settings or {}
	PocketNotesDB.minimap = PocketNotesDB.minimap or {}
	PocketNotesDB.window = PocketNotesDB.window or {}
	PocketNotesDB.store = EnsureStore(PocketNotesDB.store)

	PocketNotesCharDB = PocketNotesCharDB or {}
	PocketNotesCharDB.store = EnsureStore(PocketNotesCharDB.store)
end

function Data.GetStore(scope)
	if scope == Data.SCOPE_CHARACTER then
		return PocketNotesCharDB.store
	end
	return PocketNotesDB.store
end

-- Returns the trimmed text, or nil when nothing is left.
local function NormalizeText(text)
	if type(text) ~= "string" then
		return nil
	end
	text = text:match("^%s*(.-)%s*$")
	if text == "" then
		return nil
	end
	return text
end

function Data.CreateEntry(store, entryType, title)
	title = NormalizeText(title)
	if not title then
		return nil
	end

	local entry = { id = store.nextId, type = entryType, title = title }
	if entryType == Data.TYPE_TODO then
		entry.items = {}
	else
		entry.text = ""
	end

	store.nextId = store.nextId + 1
	table.insert(store.entries, entry)
	return entry
end

-- store.entries is in ascending id order: entries are only appended with a growing id or removed.
function Data.GetEntries(store)
	local entries = {}
	for index = #store.entries, 1, -1 do
		entries[#entries + 1] = store.entries[index]
	end
	return entries
end

function Data.FindEntry(store, id)
	if not id then
		return nil
	end
	for _, entry in ipairs(store.entries) do
		if entry.id == id then
			return entry
		end
	end
	return nil
end

-- Returns the id of the entry that should be selected next (the next older one, else the next newer one).
function Data.DeleteEntry(store, id)
	local entries = store.entries
	for index, entry in ipairs(entries) do
		if entry.id == id then
			local neighbour = entries[index - 1] or entries[index + 1]
			table.remove(entries, index)
			return neighbour and neighbour.id
		end
	end
	return nil
end

function Data.RenameEntry(entry, title)
	title = NormalizeText(title)
	if not title then
		return false
	end
	entry.title = title
	return true
end

-- Items are kept with all open items before all done items.
local function CountOpenItems(items)
	local count = 0
	for _, item in ipairs(items) do
		if not item.done then
			count = count + 1
		end
	end
	return count
end

function Data.AddItem(entry, text)
	text = NormalizeText(text)
	if not text then
		return nil
	end
	local index = CountOpenItems(entry.items) + 1
	table.insert(entry.items, index, { text = text, done = false })
	return index
end

function Data.RemoveItem(entry, index)
	if entry.items[index] then
		table.remove(entry.items, index)
	end
end

-- Takes the item itself, so an edit stays valid while the list is reordered.
function Data.SetItemText(item, text)
	text = NormalizeText(text)
	if not text then
		return false
	end
	item.text = text
	return true
end

-- Done items go to the top of the done block, reopened items to the end of the open block.
function Data.SetItemDone(entry, index, done)
	done = done and true or false
	local item = entry.items[index]
	if not item or item.done == done then
		return index
	end

	table.remove(entry.items, index)
	item.done = done
	local newIndex = CountOpenItems(entry.items) + 1
	table.insert(entry.items, newIndex, item)
	return newIndex
end

-- First and last index of the block (open or done) the item belongs to.
function Data.GetItemBlockRange(entry, index)
	local item = entry.items[index]
	if not item then
		return nil
	end
	local openCount = CountOpenItems(entry.items)
	if item.done then
		return openCount + 1, #entry.items
	end
	return 1, openCount
end

local function ClampToBlock(entry, fromIndex, targetIndex)
	local first, last = Data.GetItemBlockRange(entry, fromIndex)
	return math.max(first, math.min(last, targetIndex))
end

-- Turns a gap between rows (0 = above the first row) into the dragged item's final index.
-- Also returns the gap where the item will land, for the drop marker.
function Data.GetDropTarget(entry, fromIndex, gap)
	if not entry.items[fromIndex] then
		return nil
	end
	gap = math.max(0, math.min(#entry.items, gap))
	-- Rows below the dragged one move up once it is taken out.
	local targetIndex = ClampToBlock(entry, fromIndex, gap < fromIndex and gap + 1 or gap)
	local markerGap = targetIndex < fromIndex and targetIndex - 1 or targetIndex
	return targetIndex, markerGap
end

-- Moves the item so it ends up at targetIndex, clamped to its own block. Returns the new index, or nil if nothing moved.
function Data.MoveItemTo(entry, fromIndex, targetIndex)
	if not entry.items[fromIndex] then
		return nil
	end
	targetIndex = ClampToBlock(entry, fromIndex, targetIndex)
	if targetIndex == fromIndex then
		return nil
	end
	local item = table.remove(entry.items, fromIndex)
	table.insert(entry.items, targetIndex, item)
	return targetIndex
end

function Data.CountItems(entry)
	local total = #entry.items
	return total - CountOpenItems(entry.items), total
end
