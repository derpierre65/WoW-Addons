local _, PocketNotes = ...

local LOCALES = {
	enUS = {
		addonTitle = "PocketNotes",
		tabGeneral = "General",
		buttonNew = "New",
		buttonDelete = "Delete",
		buttonRename = "Rename",
		buttonAdd = "Add",
		menuNote = "Note",
		menuTodo = "To-do list",
		promptNewNote = "Title of the new note:",
		promptNewTodo = "Title of the new to-do list:",
		promptRename = "New title:",
		confirmDelete = "Really delete \"%s\"?",
		emptyList = "No entries yet. Click \"New\" to add one.",
		emptyDetail = "Select a note or to-do list.",
		emptyTodo = "No items yet.",
		newItemPlaceholder = "New item...",
		tooltipRemove = "Remove",
		tooltipEditItem = "Click to edit, drag to move",
		settingHideMinimapButton = "Hide minimap button",
		minimapTooltipClick = "Click to toggle window",
		minimapTooltipDrag = "Drag to move",
	},
	deDE = {
		tabGeneral = "Allgemein",
		buttonNew = "Neu",
		buttonDelete = "Löschen",
		buttonRename = "Umbenennen",
		buttonAdd = "Hinzufügen",
		menuNote = "Notiz",
		menuTodo = "To-Do-Liste",
		promptNewNote = "Titel der neuen Notiz:",
		promptNewTodo = "Titel der neuen To-Do-Liste:",
		promptRename = "Neuer Titel:",
		confirmDelete = "„%s“ wirklich löschen?",
		emptyList = "Noch keine Einträge. Klicke auf „Neu“.",
		emptyDetail = "Wähle eine Notiz oder To-Do-Liste aus.",
		emptyTodo = "Noch keine Punkte.",
		newItemPlaceholder = "Neuer Punkt...",
		tooltipRemove = "Entfernen",
		tooltipEditItem = "Klicken zum Bearbeiten, ziehen zum Verschieben",
		settingHideMinimapButton = "Minimap-Button ausblenden",
		minimapTooltipClick = "Klicken zum Ein-/Ausblenden",
		minimapTooltipDrag = "Ziehen zum Verschieben",
	},
}

local locale = LOCALES[GetLocale()]
if locale and locale ~= LOCALES.enUS then
	setmetatable(locale, { __index = LOCALES.enUS })
end

PocketNotes.L = locale or LOCALES.enUS
