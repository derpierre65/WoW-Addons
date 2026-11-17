local _, PTT = ...

local Gems = {}
PTT.Gems = Gems

Gems.SIZE = 8
Gems.MAX_COLORS = 6
Gems.GEM_POINTS = 20
Gems.MOVE_BONUS = 100
Gems.CREATE_BONUS = { row = 60, column = 60, bomb = 90, prism = 150 }
Gems.MAX_SHUFFLE_TRIES = 100
-- Visual ordering of a cleared cell: one unit per chain reaction, a fraction per cell away from the blast.
Gems.DISTANCE_ORDER = 0.2

local SIZE = Gems.SIZE
local PRISM_COLOR = 0

-- Replaced in tests. Takes the size of the range and returns an index in it.
Gems.random = math.random

local function GetSettings()
	return PTT.database.gems
end

function Gems.GetTarget(level)
	return 1200 + (level - 1) * 900
end

function Gems.GetMoves(level)
	return math.max(15, 22 - level)
end

-- Fewer colors make early levels cascade more often.
function Gems.GetColorCount(level)
	return level <= 2 and 5 or Gems.MAX_COLORS
end

function Gems.Index(row, column)
	return (row - 1) * SIZE + column
end

function Gems.Position(index)
	return math.floor((index - 1) / SIZE) + 1, (index - 1) % SIZE + 1
end

local Index, Position = Gems.Index, Gems.Position

function Gems.IsAdjacent(first, second)
	local firstRow, firstColumn = Position(first)
	local secondRow, secondColumn = Position(second)
	return math.abs(firstRow - secondRow) + math.abs(firstColumn - secondColumn) == 1
end

local function NewGem(game, color, special)
	game.nextId = game.nextId + 1
	return { id = game.nextId, color = color, special = special }
end

local function ColorAt(board, row, column)
	if row < 1 or row > SIZE or column < 1 or column > SIZE then
		return nil
	end
	local gem = board[Index(row, column)]
	if gem and gem.color ~= PRISM_COLOR then
		return gem.color
	end
	return nil
end

local function RunLength(board, row, column, color, rowStep, columnStep)
	local length = 0
	row, column = row + rowStep, column + columnStep
	while ColorAt(board, row, column) == color do
		length = length + 1
		row, column = row + rowStep, column + columnStep
	end
	return length
end

local function HasMatchAt(board, index)
	local row, column = Position(index)
	local color = ColorAt(board, row, column)
	if not color then
		return false
	end
	local horizontal = 1 + RunLength(board, row, column, color, 0, -1) + RunLength(board, row, column, color, 0, 1)
	local vertical = 1 + RunLength(board, row, column, color, -1, 0) + RunLength(board, row, column, color, 1, 0)
	return horizontal >= 3 or vertical >= 3
end

-- Specials react to each other, and a prism takes any gem.
local function IsComboSwap(firstGem, secondGem)
	return firstGem.special == "prism" or secondGem.special == "prism" or (firstGem.special ~= nil and secondGem.special ~= nil)
end

local function IsValidSwap(board, first, second)
	local firstGem, secondGem = board[first], board[second]
	if not firstGem or not secondGem then
		return false
	end
	if IsComboSwap(firstGem, secondGem) then
		return true
	end
	board[first], board[second] = secondGem, firstGem
	local valid = HasMatchAt(board, first) or HasMatchAt(board, second)
	board[first], board[second] = firstGem, secondGem
	return valid
end

-- Returns the two cells of a swap that matches, or nil when the board is stuck.
function Gems.FindMove(board)
	board = board or Gems.game.board
	for index = 1, SIZE * SIZE do
		local row, column = Position(index)
		if column < SIZE and IsValidSwap(board, index, index + 1) then
			return index, index + 1
		end
		if row < SIZE and IsValidSwap(board, index, index + SIZE) then
			return index, index + SIZE
		end
	end
	return nil
end

local function HasAnyMatch(board)
	for index = 1, SIZE * SIZE do
		if HasMatchAt(board, index) then
			return true
		end
	end
	return false
end

Gems.HasAnyMatch = HasAnyMatch

-- Random colors that never line up three, so the board starts calm.
local function FillCalm(game, board)
	for index = 1, SIZE * SIZE do
		local row, column = Position(index)
		local gem = board[index]
		if not gem or not gem.special then
			local blocked = {}
			if column > 2 and ColorAt(board, row, column - 1) and ColorAt(board, row, column - 1) == ColorAt(board, row, column - 2) then
				blocked[ColorAt(board, row, column - 1)] = true
			end
			if row > 2 and ColorAt(board, row - 1, column) and ColorAt(board, row - 1, column) == ColorAt(board, row - 2, column) then
				blocked[ColorAt(board, row - 1, column)] = true
			end
			local choices = {}
			for color = 1, game.colors do
				if not blocked[color] then
					choices[#choices + 1] = color
				end
			end
			local color = choices[Gems.random(#choices)]
			if gem then
				gem.color = color
			else
				board[index] = NewGem(game, color)
			end
		end
	end
end

local function Shuffle(list)
	for index = #list, 2, -1 do
		local other = Gems.random(index)
		list[index], list[other] = list[other], list[index]
	end
end

-- Moves the gems around until there is a move and nothing lines up on its own. Returns the moves made.
local function ShuffleBoard(game)
	local board = game.board
	local cells = {}
	for index = 1, SIZE * SIZE do
		cells[index] = index
	end

	local original = {}
	for index = 1, SIZE * SIZE do
		original[index] = board[index]
	end

	local found = false
	for _ = 1, Gems.MAX_SHUFFLE_TRIES do
		Shuffle(cells)
		for index = 1, SIZE * SIZE do
			board[index] = original[cells[index]]
		end
		if not HasAnyMatch(board) and Gems.FindMove(board) then
			found = true
			break
		end
	end
	if not found then
		-- Rare: keep the order and repaint the plain gems instead.
		repeat
			FillCalm(game, board)
		until Gems.FindMove(board)
	end

	local moves = {}
	for index = 1, SIZE * SIZE do
		local from = found and cells[index] or index
		moves[#moves + 1] = { gem = board[index], from = from, to = index }
	end
	return moves
end

local function SetupLevel(game)
	game.target = Gems.GetTarget(game.level)
	game.moves = Gems.GetMoves(game.level)
	game.colors = Gems.GetColorCount(game.level)
	game.levelScore = 0
end

function Gems.NewGame()
	local game = {
		board = {},
		nextId = 0,
		level = 1,
		score = 0,
		state = "ready",
		busy = false,
		combo = 0,
		bestCombo = 0,
		queue = {},
		revision = 0,
	}
	SetupLevel(game)
	repeat
		game.board = {}
		FillCalm(game, game.board)
	until Gems.FindMove(game.board)
	Gems.game = game
	-- The running game lives in the saved variables, so it survives a reload.
	GetSettings().game = game
	return game
end

local function IsWhole(value, minimum)
	return type(value) == "number" and value == math.floor(value) and value >= minimum
end

-- Saved data may come from an older version or be edited by hand.
local function IsValidSave(game)
	if type(game) ~= "table" or type(game.board) ~= "table" or type(game.queue) ~= "table" then
		return false
	end
	if not (IsWhole(game.level, 1) and IsWhole(game.score, 0) and IsWhole(game.levelScore, 0) and IsWhole(game.moves, 0)
		and IsWhole(game.nextId, 0) and IsWhole(game.combo, 0) and IsWhole(game.revision, 0)) then
		return false
	end
	if game.state ~= "ready" and game.state ~= "playing" and game.state ~= "lost" then
		return false
	end
	for index = 1, SIZE * SIZE do
		local gem = game.board[index]
		if type(gem) ~= "table" or not IsWhole(gem.id, 1) or not IsWhole(gem.color, 0) or gem.color > Gems.MAX_COLORS then
			return false
		end
		local special = gem.special
		if special ~= nil and special ~= "row" and special ~= "column" and special ~= "bomb" and special ~= "prism" then
			return false
		end
		if (gem.color == PRISM_COLOR) ~= (special == "prism") then
			return false
		end
	end
	return true
end

function Gems.Load()
	local saved = GetSettings().game
	if not IsValidSave(saved) then
		Gems.NewGame()
		return
	end
	Gems.game = saved
	-- Derived from the level, so a balance change applies to saved games too.
	saved.target = Gems.GetTarget(saved.level)
	saved.colors = Gems.GetColorCount(saved.level)
	-- A logout in the middle of a move finishes it now.
	Gems.ResolveAll()
	saved.queue = {}
	if saved.state ~= "lost" and not Gems.FindMove(saved.board) then
		ShuffleBoard(saved)
	end
end

local function AddScore(game, points)
	game.score = game.score + points
	game.levelScore = game.levelScore + points
	local settings = GetSettings()
	if game.score > settings.highScore then
		settings.highScore = game.score
	end
end

-- Returns "invalid" when nothing would match (the board stays as it was), "valid" when the move counts,
-- or false when no swap is possible right now.
function Gems.Swap(first, second)
	local game = Gems.game
	if game.state == "lost" or game.busy or #game.queue > 0 or not Gems.IsAdjacent(first, second) then
		return false
	end
	local board = game.board
	if not board[first] or not board[second] then
		return false
	end
	if not IsValidSwap(board, first, second) then
		return "invalid"
	end

	if game.state == "ready" then
		game.state = "playing"
		GetSettings().played = GetSettings().played + 1
	end

	local firstGem, secondGem = board[first], board[second]
	board[first], board[second] = secondGem, firstGem
	game.moves = game.moves - 1
	game.busy = true
	game.combo = 0
	game.swapCells = { [first] = true, [second] = true }
	if IsComboSwap(firstGem, secondGem) then
		-- After the swap the dragged gem sits on the second cell.
		game.comboSwap = { origin = second, other = first }
	end
	game.revision = game.revision + 1
	return "valid"
end

---------------------------------------------------------------------------
-- Resolving
---------------------------------------------------------------------------

local function FindRuns(board)
	local runs = {}
	for _, horizontal in ipairs({ true, false }) do
		for line = 1, SIZE do
			local start = 1
			while start <= SIZE do
				local row, column
				if horizontal then
					row, column = line, start
				else
					row, column = start, line
				end
				local color = ColorAt(board, row, column)
				local length = 1
				if color then
					while start + length <= SIZE do
						local nextColor
						if horizontal then
							nextColor = ColorAt(board, line, start + length)
						else
							nextColor = ColorAt(board, start + length, line)
						end
						if nextColor ~= color then
							break
						end
						length = length + 1
					end
				end
				if color and length >= 3 then
					local cells = {}
					for offset = 0, length - 1 do
						if horizontal then
							cells[#cells + 1] = Index(line, start + offset)
						else
							cells[#cells + 1] = Index(start + offset, line)
						end
					end
					runs[#runs + 1] = { cells = cells, horizontal = horizontal, color = color }
				end
				start = start + length
			end
		end
	end
	return runs
end

-- Runs of one color that share a cell form a group. Each group may turn one gem into a special.
local function FindGroups(game)
	local board = game.board
	local runs = FindRuns(board)
	local parent = {}
	for index = 1, #runs do
		parent[index] = index
	end
	local function Root(index)
		while parent[index] ~= index do
			index = parent[index]
		end
		return index
	end

	local runAt = {}
	for runIndex, run in ipairs(runs) do
		for _, cell in ipairs(run.cells) do
			if runAt[cell] then
				parent[Root(runIndex)] = Root(runAt[cell])
			else
				runAt[cell] = runIndex
			end
		end
	end

	local groupsByRoot, groups = {}, {}
	for runIndex, run in ipairs(runs) do
		local root = Root(runIndex)
		local group = groupsByRoot[root]
		if not group then
			group = { runs = {}, cells = {}, cellSet = {}, color = run.color }
			groupsByRoot[root] = group
			groups[#groups + 1] = group
		end
		group.runs[#group.runs + 1] = run
		for _, cell in ipairs(run.cells) do
			if not group.cellSet[cell] then
				group.cellSet[cell] = true
				group.cells[#group.cells + 1] = cell
			end
		end
	end

	for _, group in ipairs(groups) do
		local longest, hasHorizontal, hasVertical = group.runs[1], false, false
		local seenIn = {}
		local crossing
		for _, run in ipairs(group.runs) do
			if #run.cells > #longest.cells then
				longest = run
			end
			if run.horizontal then
				hasHorizontal = true
			else
				hasVertical = true
			end
			for _, cell in ipairs(run.cells) do
				if seenIn[cell] and seenIn[cell] ~= run.horizontal then
					crossing = crossing or cell
				end
				seenIn[cell] = run.horizontal
			end
		end

		if #longest.cells >= 5 then
			group.special = "prism"
		elseif hasHorizontal and hasVertical then
			group.special = "bomb"
		elseif #longest.cells == 4 then
			group.special = longest.horizontal and "row" or "column"
		end

		local preferred = crossing or longest.cells[math.floor((#longest.cells + 1) / 2)]
		for _, cell in ipairs(group.cells) do
			if game.swapCells and game.swapCells[cell] then
				preferred = cell
			end
		end
		-- A gem that is already special fires instead of being upgraded.
		if group.special then
			if board[preferred].special then
				preferred = nil
				for _, cell in ipairs(group.cells) do
					if not board[cell].special then
						preferred = cell
						break
					end
				end
			end
			group.anchor = preferred
			if not preferred then
				group.special = nil
			end
		end
		group.center = preferred or longest.cells[math.floor((#longest.cells + 1) / 2)]
	end
	return groups
end

local function MostCommonColor(game)
	local counts, best, bestCount = {}, nil, 0
	for index = 1, SIZE * SIZE do
		local gem = game.board[index]
		if gem and gem.color ~= PRISM_COLOR then
			counts[gem.color] = (counts[gem.color] or 0) + 1
			if counts[gem.color] > bestCount then
				best, bestCount = gem.color, counts[gem.color]
			end
		end
	end
	return best
end

local function Distance(first, second)
	local firstRow, firstColumn = Position(first)
	local secondRow, secondColumn = Position(second)
	return math.max(math.abs(firstRow - secondRow), math.abs(firstColumn - secondColumn))
end

-- Collects every cell a clear reaches, following specials that get hit.
local function NewClearer(game, step)
	local board = game.board
	local clearer = { order = {}, source = {}, protected = {}, consumed = {} }
	local triggers = {}

	function clearer.Mark(index, order, source)
		if clearer.order[index] or clearer.protected[index] or not board[index] then
			return
		end
		clearer.order[index] = order
		clearer.source[index] = source
		local gem = board[index]
		if gem.special and not clearer.consumed[index] then
			triggers[#triggers + 1] = { index = index, gem = gem, wave = math.floor(order) + 1 }
		end
	end

	function clearer.MarkArea(origin, cells, wave, source)
		for _, index in ipairs(cells) do
			clearer.Mark(index, wave + Distance(origin, index) * Gems.DISTANCE_ORDER, source)
		end
	end

	local function LineCells(index, horizontal)
		local row, column = Position(index)
		local cells = {}
		for offset = 1, SIZE do
			cells[#cells + 1] = horizontal and Index(row, offset) or Index(offset, column)
		end
		return cells
	end

	local function SquareCells(index, radius)
		local row, column = Position(index)
		local cells = {}
		for cellRow = math.max(1, row - radius), math.min(SIZE, row + radius) do
			for cellColumn = math.max(1, column - radius), math.min(SIZE, column + radius) do
				cells[#cells + 1] = Index(cellRow, cellColumn)
			end
		end
		return cells
	end

	local function ColorCells(color)
		local cells = {}
		for index = 1, SIZE * SIZE do
			local gem = board[index]
			if gem and gem.color == color then
				cells[#cells + 1] = index
			end
		end
		return cells
	end

	clearer.LineCells, clearer.SquareCells, clearer.ColorCells = LineCells, SquareCells, ColorCells

	function clearer.AddBlast(index, kind, wave, color)
		step.blasts[#step.blasts + 1] = { index = index, kind = kind, wave = wave, color = color }
	end

	local function Fire(trigger)
		local index, gem, wave = trigger.index, trigger.gem, trigger.wave
		local special = gem.special
		clearer.AddBlast(index, special, wave, gem.color)
		if special == "row" or special == "column" then
			clearer.MarkArea(index, LineCells(index, special == "row"), wave, index)
		elseif special == "bomb" then
			clearer.MarkArea(index, SquareCells(index, 1), wave, index)
		elseif special == "prism" then
			local color = MostCommonColor(game)
			if color then
				clearer.MarkArea(index, ColorCells(color), wave, index)
			end
		end
	end

	function clearer.Run()
		local position = 1
		while triggers[position] do
			Fire(triggers[position])
			position = position + 1
		end
	end

	return clearer
end

-- The swap of two specials, or of a prism with anything.
local function StartComboSwap(game, clearer, step)
	local board = game.board
	local origin, other = game.comboSwap.origin, game.comboSwap.other
	local originGem, otherGem = board[origin], board[other]
	game.comboSwap = nil

	clearer.consumed[origin], clearer.consumed[other] = true, true
	clearer.Mark(origin, 0, origin)
	clearer.Mark(other, 0, origin)

	local prismGem, partnerGem, prismIndex
	if originGem.special == "prism" then
		prismGem, partnerGem, prismIndex = originGem, otherGem, origin
	elseif otherGem.special == "prism" then
		prismGem, partnerGem, prismIndex = otherGem, originGem, other
	end

	if prismGem and partnerGem.special == "prism" then
		local everything = {}
		for index = 1, SIZE * SIZE do
			everything[#everything + 1] = index
		end
		clearer.AddBlast(origin, "prismBoth", 0)
		clearer.MarkArea(origin, everything, 1, origin)
	elseif prismGem and partnerGem.special then
		-- Every gem of the partner's color becomes the same kind of special and fires.
		clearer.AddBlast(prismIndex, "prism", 0, partnerGem.color)
		local isLine = partnerGem.special == "row" or partnerGem.special == "column"
		for count, index in ipairs(clearer.ColorCells(partnerGem.color)) do
			local gem = board[index]
			if not gem.special then
				gem.special = isLine and (count % 2 == 0 and "row" or "column") or partnerGem.special
				step.converted[#step.converted + 1] = { index = index, gem = gem, special = gem.special }
			end
		end
		-- Two waves later, so the conversion shows before they fire.
		for _, index in ipairs(clearer.ColorCells(partnerGem.color)) do
			clearer.Mark(index, 2, index)
		end
	elseif prismGem then
		clearer.AddBlast(prismIndex, "prism", 0, partnerGem.color)
		clearer.MarkArea(prismIndex, clearer.ColorCells(partnerGem.color), 1, prismIndex)
	else
		local kinds = { [originGem.special] = true, [otherGem.special] = true }
		local isLine = function(kind) return kind == "row" or kind == "column" end
		local lines = (isLine(originGem.special) and 1 or 0) + (isLine(otherGem.special) and 1 or 0)
		if lines == 2 then
			clearer.AddBlast(origin, "row", 0, originGem.color)
			clearer.AddBlast(origin, "column", 0, originGem.color)
			clearer.MarkArea(origin, clearer.LineCells(origin, true), 1, origin)
			clearer.MarkArea(origin, clearer.LineCells(origin, false), 1, origin)
		elseif lines == 1 and kinds.bomb then
			local row, column = Position(origin)
			clearer.AddBlast(origin, "cross", 0, originGem.color)
			for offset = -1, 1 do
				if row + offset >= 1 and row + offset <= SIZE then
					clearer.MarkArea(origin, clearer.LineCells(Index(row + offset, column), true), 1, origin)
				end
				if column + offset >= 1 and column + offset <= SIZE then
					clearer.MarkArea(origin, clearer.LineCells(Index(row, column + offset), false), 1, origin)
				end
			end
		else
			clearer.AddBlast(origin, "bigBomb", 0, originGem.color)
			clearer.MarkArea(origin, clearer.SquareCells(origin, 2), 1, origin)
		end
	end
end

-- Drops the gems into the holes and fills the board from the top.
local function ApplyGravity(game, step)
	local board = game.board
	for column = 1, SIZE do
		local target = SIZE
		for row = SIZE, 1, -1 do
			local gem = board[Index(row, column)]
			if gem then
				if row ~= target then
					board[Index(target, column)] = gem
					board[Index(row, column)] = nil
					step.falls[#step.falls + 1] = { gem = gem, column = column, fromRow = row, toRow = target }
				end
				target = target - 1
			end
		end
		local missing = target
		for row = target, 1, -1 do
			local gem = NewGem(game, Gems.random(game.colors))
			board[Index(row, column)] = gem
			step.falls[#step.falls + 1] = { gem = gem, column = column, fromRow = row - missing, toRow = row, spawned = true }
		end
	end
end

local function FinishMove(game)
	game.busy = false
	game.swapCells = nil
	local settings = GetSettings()
	if game.combo > settings.bestCombo then
		settings.bestCombo = game.combo
	end

	if game.levelScore >= game.target then
		local bonus = game.moves * Gems.MOVE_BONUS
		AddScore(game, bonus)
		game.level = game.level + 1
		SetupLevel(game)
		if game.level > settings.bestLevel then
			settings.bestLevel = game.level
		end
		game.queue[#game.queue + 1] = { kind = "level", level = game.level, bonus = bonus }
	elseif game.moves <= 0 then
		game.state = "lost"
		game.queue[#game.queue + 1] = { kind = "lost" }
		return
	end

	if not Gems.FindMove(game.board) then
		game.queue[#game.queue + 1] = { kind = "shuffle", moves = ShuffleBoard(game) }
		game.revision = game.revision + 1
	end
end

-- Resolves one cascade: matches and specials clear, then gems fall. Returns the step for the animation,
-- the follow-ups of the move (level, lost, shuffle) one at a time, and nil once the move is over.
function Gems.ResolveStep()
	local game = Gems.game
	if #game.queue > 0 then
		return table.remove(game.queue, 1)
	end
	if not game.busy then
		return nil
	end

	local board = game.board
	local step = { kind = "cascade", cleared = {}, blasts = {}, created = {}, converted = {}, falls = {}, scores = {} }
	local clearer = NewClearer(game, step)
	local groups = {}

	if game.comboSwap then
		StartComboSwap(game, clearer, step)
	else
		groups = FindGroups(game)
		if #groups == 0 then
			FinishMove(game)
			return Gems.ResolveStep()
		end
		for _, group in ipairs(groups) do
			if group.anchor then
				clearer.protected[group.anchor] = true
			end
		end
		for _, group in ipairs(groups) do
			for _, cell in ipairs(group.cells) do
				clearer.Mark(cell, 0, group.center)
			end
		end
	end
	clearer.Run()
	game.swapCells = nil

	game.combo = game.combo + 1
	step.combo = game.combo

	local pointsBySource, sources = {}, {}
	local settings = GetSettings()
	for index = 1, SIZE * SIZE do
		local order = clearer.order[index]
		if order then
			step.cleared[#step.cleared + 1] = { index = index, gem = board[index], order = order, source = clearer.source[index] }
			local source = clearer.source[index]
			if not pointsBySource[source] then
				pointsBySource[source] = 0
				sources[#sources + 1] = source
			end
			pointsBySource[source] = pointsBySource[source] + Gems.GEM_POINTS * game.combo
			board[index] = nil
		end
	end
	settings.gemsCleared = settings.gemsCleared + #step.cleared

	for _, group in ipairs(groups) do
		if group.special then
			local gem = board[group.anchor]
			gem.special = group.special
			if group.special == "prism" then
				gem.color = PRISM_COLOR
				settings.prismsCreated = settings.prismsCreated + 1
			end
			step.created[#step.created + 1] = { index = group.anchor, gem = gem, special = group.special }
			local source = group.center
			if not pointsBySource[source] then
				pointsBySource[source] = 0
				sources[#sources + 1] = source
			end
			pointsBySource[source] = pointsBySource[source] + Gems.CREATE_BONUS[group.special]
		end
	end

	local total = 0
	for _, source in ipairs(sources) do
		step.scores[#step.scores + 1] = { index = source, points = pointsBySource[source] }
		total = total + pointsBySource[source]
	end
	step.points = total
	AddScore(game, total)

	ApplyGravity(game, step)
	game.revision = game.revision + 1
	return step
end

-- Plays the rest of the move without animations, e.g. when the window closes mid-cascade.
function Gems.ResolveAll()
	while Gems.ResolveStep() do
	end
end

PTT.OnInitialize(Gems.Load)
