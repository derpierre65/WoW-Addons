-- Run from the workspace root: lua __tests__/PassTheTime/minigames_test.lua
local PTT = {}
local initializeCallbacks = {}

function PTT.OnInitialize(callback)
	initializeCallbacks[#initializeCallbacks + 1] = callback
end

local function Load(path)
	assert(loadfile(path))("PassTheTime", PTT)
end

Load("PassTheTime/Minesweeper.lua")
Load("PassTheTime/Breakout.lua")
Load("PassTheTime/Snake.lua")
Load("PassTheTime/Blocks.lua")
Load("PassTheTime/Bubbles.lua")
Load("PassTheTime/Memory.lua")
Load("PassTheTime/Sudoku.lua")
Load("PassTheTime/Yahtzee.lua")
Load("PassTheTime/Gems.lua")

local function FreshDatabase()
	PTT.database = {
		minesweeper = { difficulty = "elwynn", played = 0, won = 0, streak = 0, bestStreak = 0, flaglessWins = 0, bestTimes = {}, wonBy = {} },
		breakout = { played = 0, highScore = 0, bestLevel = 0, bossesKilled = 0, raidsCleared = 0, flawlessClears = 0 },
		snake = { played = 0, highScore = 0, longest = 0, foodEaten = 0 },
		blocks = { played = 0, highScore = 0, mostLines = 0, linesCleared = 0, fourLineClears = 0, bestLevel = 0 },
		bubbles = { played = 0, highScore = 0, bestLevel = 0, bubblesPopped = 0, biggestDrop = 0 },
		memory = { difficulty = "easy", played = 0, won = 0, perfectWins = 0, bestTimes = {}, bestMoves = {}, wonBy = {} },
		sudoku = { difficulty = "easy", played = 0, won = 0, flawlessWins = 0, pureWins = 0, bestTimes = {}, wonBy = {} },
		yahtzee = { completed = 0, highScore = 0, yahtzees = 0, bonuses = 0, played = 0 },
		gems = { played = 0, highScore = 0, bestLevel = 0, bestCombo = 0, gemsCleared = 0, prismsCreated = 0 },
	}
end
FreshDatabase()
for _, callback in ipairs(initializeCallbacks) do
	callback()
end

local failures = 0
local function Check(condition, message)
	if not condition then
		failures = failures + 1
		print("FAIL: " .. message)
	end
end

---------------------------------------------------------------------------
-- Minesweeper
---------------------------------------------------------------------------

local Minesweeper = PTT.Minesweeper
-- Seeded generator, so the mine layout is spread out but the same on every run.
local seed = 12345
Minesweeper.random = function(range)
	seed = (seed * 1103515245 + 12345) % 2147483648
	return seed % range + 1
end

local function RevealAllSafeCells(game)
	for index = 1, game.width * game.height do
		if not game.mine[index] then
			Minesweeper.Reveal(index)
		end
	end
end

local game = Minesweeper.NewGame("elwynn")
Check(game.width == 9 and game.height == 9 and game.mines == 10 and game.state == "ready", "new game uses the zone size")
Check(#Minesweeper.GetNeighbors(game, 1) == 3 and #Minesweeper.GetNeighbors(game, 5) == 5 and #Minesweeper.GetNeighbors(game, 41) == 8, "neighbour counts at corner, edge and centre")

Check(Minesweeper.Reveal(81), "first reveal works")
local mineCount = 0
for index = 1, 81 do
	mineCount = mineCount + (game.mine[index] and 1 or 0)
end
Check(mineCount == 10, "exactly the configured number of mines")
Check(not game.mine[81] and not game.mine[80] and not game.mine[72] and not game.mine[71], "first click and its surroundings are safe")
Check(game.state == "playing" and PTT.database.minesweeper.played == 1, "game starts and is counted")
Check(game.revealed[81] and game.revealedCount > 1, "empty area opens up")

Check(Minesweeper.ToggleFlag(1) and game.flagged[1] and game.usedFlag and Minesweeper.GetMinesLeft() == 9, "flag placed")
Check(not Minesweeper.Reveal(1), "flagged cells cannot be revealed")
Check(Minesweeper.ToggleFlag(1) and not game.flagged[1] and Minesweeper.GetMinesLeft() == 10, "flag removed")

Minesweeper.Tick(12.4)
RevealAllSafeCells(game)
local settings = PTT.database.minesweeper
Check(game.state == "won" and settings.won == 1 and settings.streak == 1, "win detected")
Check(settings.bestTimes.elwynn == 12 and settings.wonBy.elwynn == 1, "best time and wins per zone stored")
Check(settings.flaglessWins == 0, "a win with a flag is not flagless")
Check(not Minesweeper.Reveal(1) and not Minesweeper.ToggleFlag(1), "no input after the game ended")

game = Minesweeper.NewGame()
Minesweeper.Reveal(81)
Minesweeper.Tick(30)
RevealAllSafeCells(game)
Check(settings.flaglessWins == 1 and settings.streak == 2 and settings.bestTimes.elwynn == 12, "flagless win counted, slower time keeps the record")

game = Minesweeper.NewGame()
Minesweeper.Reveal(81)
local mineIndex
for index = 1, 81 do
	if game.mine[index] then
		mineIndex = index
		break
	end
end
Minesweeper.Reveal(mineIndex)
Check(game.state == "lost" and game.hitIndex == mineIndex and settings.streak == 0 and settings.bestStreak == 2, "mine ends the game and resets the streak")

-- Chording on a hand-made board with one mine in the corner
game = Minesweeper.NewGame()
game.state = "playing"
game.mines = 1
game.mine[1] = true
for index = 1, 81 do
	game.adjacent[index] = 0
end
game.adjacent[2], game.adjacent[10], game.adjacent[11] = 1, 1, 1
game.revealed[2], game.revealedCount = true, 1
game.flagged[1], game.flagCount = true, 1
Check(Minesweeper.Reveal(2) and game.revealed[3] and game.state == "won", "chord opens the neighbours and can win")

game = Minesweeper.NewGame()
game.state = "playing"
game.mine[1] = true
for index = 1, 81 do
	game.adjacent[index] = 0
end
game.adjacent[2], game.adjacent[10], game.adjacent[11] = 1, 1, 1
game.revealed[2], game.revealedCount = true, 1
game.flagged[3], game.flagCount = true, 1
Check(Minesweeper.Reveal(2) and game.state == "lost", "chord with a wrong banner hits the mine")

game = Minesweeper.NewGame("ungoro")
Check(game.width * game.height - game.mines > 0 and Minesweeper.GetDifficulty("nothing").id == "elwynn", "zones resolve, unknown falls back")

---------------------------------------------------------------------------
-- Breakout
---------------------------------------------------------------------------

local Breakout = PTT.Breakout
Breakout.random = function() return 0.5 end
Breakout.NewGame()
local run = Breakout.game
local stats = PTT.database.breakout

Check(run.state == "ready" and run.lives == 3 and run.level == 1, "new run starts ready on level 1")
Check(#run.bricks == 34 and run.aliveBricks == 34, "level 1 brick layout")
local bosses = 0
for _, brick in ipairs(run.bricks) do
	if brick.boss then
		bosses = bosses + 1
		Check(brick.health == 6, "boss health grows with the level")
	end
end
Check(bosses == 1, "one boss per level")
Check(stats.bestLevel == 1, "level reached is recorded")

Breakout.MovePaddle(-50)
Check(run.paddleX == Breakout.PADDLE_WIDTH / 2, "paddle stops at the left wall")
Breakout.MovePaddle(9999)
Check(run.paddleX == Breakout.FIELD_WIDTH - Breakout.PADDLE_WIDTH / 2, "paddle stops at the right wall")
Breakout.MovePaddle(200)
Check(run.balls[1].x == 200, "ball rides on the paddle before launch")

Check(Breakout.Launch() and run.state == "playing" and stats.played == 1, "launch starts the round and counts the game")
Check(run.balls[1].velocityY < 0 and math.abs(run.balls[1].velocityX) < 1e-9, "straight launch with a neutral random value")
Check(not Breakout.Launch(), "cannot launch twice")

-- Ceiling and side walls
run.balls[1].x, run.balls[1].y, run.balls[1].velocityX, run.balls[1].velocityY = 200, 8, 0, -250
Breakout.Update(0.05)
Check(run.balls[1].velocityY > 0, "ball bounces off the ceiling")
run.balls[1].x, run.balls[1].y, run.balls[1].velocityX, run.balls[1].velocityY = 4, 200, -250, 100
Breakout.Update(0.02)
Check(run.balls[1].velocityX > 0, "ball bounces off the left wall")

-- Paddle
Breakout.MovePaddle(240)
run.balls[1].x, run.balls[1].y, run.balls[1].velocityX, run.balls[1].velocityY = 240, Breakout.PADDLE_TOP - Breakout.BALL_RADIUS - 1, 0, 200
Breakout.Update(0.02)
Check(run.balls[1].velocityY < 0 and math.abs(run.balls[1].velocityX) < 1, "centre of the paddle sends the ball straight up")
run.balls[1].x, run.balls[1].y, run.balls[1].velocityX, run.balls[1].velocityY = 240 + 34, Breakout.PADDLE_TOP - Breakout.BALL_RADIUS - 1, 0, 200
Breakout.Update(0.02)
Check(run.balls[1].velocityX > 100 and run.balls[1].velocityY < 0, "edge of the paddle sends the ball sideways")

-- Brick hit from below
local lowest = run.bricks[#run.bricks]
run.balls[1].x = lowest.x + lowest.width / 2
run.balls[1].y = lowest.y + lowest.height + Breakout.BALL_RADIUS + 1
run.balls[1].velocityX, run.balls[1].velocityY = 0, -250
local scoreBefore = run.score
Breakout.Update(0.02)
Check(lowest.health == 0 and run.aliveBricks == 33 and run.score == scoreBefore + Breakout.BRICK_SCORE, "brick destroyed and scored")
Check(run.balls[1].velocityY > 0, "ball bounces off the brick")

-- Multi-hit bricks survive the first hit
Breakout.NewGame()
run = Breakout.game
run.level = 2
Breakout.StartLevel(2)
local sturdy = run.bricks[2]
Check(sturdy.maxHealth == 2, "level 2 top rows have two hit points")
run.state = "playing"
run.balls[1].x, run.balls[1].y = sturdy.x + sturdy.width / 2, sturdy.y + sturdy.height + Breakout.BALL_RADIUS + 1
run.balls[1].velocityX, run.balls[1].velocityY = 0, -250
-- Remove the bricks below so the ball reaches this one
for _, brick in ipairs(run.bricks) do
	if brick.row > sturdy.row then
		brick.health = 0
	end
end
Breakout.Update(0.02)
Check(sturdy.health == 1 and run.aliveBricks == #run.bricks, "sturdy brick takes two hits")

-- Losing lives
Breakout.NewGame()
run = Breakout.game
Breakout.Launch()
run.balls[1].x, run.balls[1].y, run.balls[1].velocityX, run.balls[1].velocityY = 200, Breakout.FIELD_HEIGHT + 20, 0, 100
Breakout.Update(0.02)
Check(run.lives == 2 and run.state == "ready" and run.lostLife, "falling out costs a life and resets the ball")
run.score = 750
run.lives = 1
Breakout.Launch()
run.balls[1].x, run.balls[1].y, run.balls[1].velocityX, run.balls[1].velocityY = 200, Breakout.FIELD_HEIGHT + 20, 0, 100
Breakout.Update(0.02)
Check(run.state == "lost" and stats.highScore == 750, "last life ends the run and stores the high score")

-- Clearing a level
local function LeaveOneBrick(brickIndex)
	for index, brick in ipairs(run.bricks) do
		brick.health = index == brickIndex and 1 or 0
	end
	run.aliveBricks = 1
	local last = run.bricks[brickIndex]
	run.state = "playing"
	run.balls[1].x = last.x + last.width / 2
	run.balls[1].y = last.y + last.height + Breakout.BALL_RADIUS + 1
	run.balls[1].velocityX, run.balls[1].velocityY = 0, -250
	Breakout.Update(0.02)
end

Breakout.NewGame()
run = Breakout.game
LeaveOneBrick(#run.bricks)
Check(run.level == 2 and run.state == "ready", "next raid after clearing a level")
Check(run.score == Breakout.BRICK_SCORE + Breakout.LEVEL_BONUS + Breakout.FLAWLESS_BONUS, "level and flawless bonus added")
Check(stats.flawlessClears == 1 and stats.bestLevel == 2, "flawless clear and level reached stored")

run.lostLife = true
LeaveOneBrick(#run.bricks)
Check(run.level == 3 and stats.flawlessClears == 1, "no flawless bonus after losing a life")

-- Boss kill and final clear
Breakout.NewGame()
run = Breakout.game
Breakout.StartLevel(#Breakout.levels)
local bossBrick
for _, brick in ipairs(run.bricks) do
	if brick.boss then
		bossBrick = brick
	end
end
local bossIndex
for index, brick in ipairs(run.bricks) do
	if brick == bossBrick then
		bossIndex = index
	end
end
LeaveOneBrick(bossIndex)
Check(stats.bossesKilled == 1, "boss kill counted")
Check(run.state == "won" and stats.raidsCleared == 1, "last raid cleared wins the run")

-- Items
Breakout.NewGame()
run = Breakout.game
run.state = "playing"
run.balls[1].x, run.balls[1].y, run.balls[1].velocityX, run.balls[1].velocityY = 20, 100, 0, -50
Breakout.MovePaddle(240)
run.items = { { x = 240, y = Breakout.PADDLE_TOP - 4, kind = "shield" }, { x = 240, y = Breakout.PADDLE_TOP - 4, kind = "rage" } }
Breakout.Update(0.05)
Check(run.lives == 4 and #run.rageTimers == 1 and #run.items == 0, "shield gives a life, rage starts a stack")
local normalSpeed = Breakout.BASE_SPEED
Check(Breakout.GetSpeed() > normalSpeed, "battle rage speeds the ball up")
run.lives = Breakout.MAX_LIVES
run.items = { { x = 240, y = Breakout.PADDLE_TOP - 4, kind = "shield" } }
Breakout.Update(0.05)
Check(run.lives == Breakout.MAX_LIVES, "lives are capped")
run.items = { { x = 20, y = Breakout.FIELD_HEIGHT + 30, kind = "shield" } }
Breakout.Update(0.02)
Check(#run.items == 0, "missed items disappear")

run.rageTimers = { Breakout.RAGE_DURATION }
Breakout.Update(Breakout.RAGE_DURATION + 1)
Check(#run.rageTimers == 0, "rage ends")

-- Multi-shot and wide shield
Breakout.NewGame()
run = Breakout.game
Breakout.MovePaddle(240)
Breakout.Launch()
run.balls[1].x, run.balls[1].y, run.balls[1].velocityX, run.balls[1].velocityY = 100, 150, 0, -250
run.items = { { x = 240, y = Breakout.PADDLE_TOP - 4, kind = "multi" } }
Breakout.Update(0.05)
Check(#run.balls == 3, "multi-shot adds two balls")
local speeds = {}
for _, ball in ipairs(run.balls) do
	speeds[#speeds + 1] = math.sqrt(ball.velocityX ^ 2 + ball.velocityY ^ 2)
end
Check(math.abs(speeds[1] - speeds[2]) < 1e-6 and math.abs(speeds[1] - speeds[3]) < 1e-6, "extra balls keep the speed")
Check(run.balls[1].velocityX ~= run.balls[2].velocityX, "extra balls fan out")

run.items = { { x = 240, y = Breakout.PADDLE_TOP - 4, kind = "multi" } }
Breakout.Update(0.05)
Check(#run.balls == Breakout.MAX_BALLS, "ball count is capped")

run.balls[1].y = Breakout.FIELD_HEIGHT + 20
run.balls[1].velocityY = 100
Breakout.Update(0.02)
Check(#run.balls == Breakout.MAX_BALLS - 1 and run.lives == 3 and run.state == "playing", "losing one of several balls costs no life")
for _, ball in ipairs(run.balls) do
	ball.y, ball.velocityY = Breakout.FIELD_HEIGHT + 20, 100
end
Breakout.Update(0.02)
Check(#run.balls == 1 and run.lives == 2 and run.state == "ready", "losing the last ball costs a life and gives one new ball")

Breakout.NewGame()
run = Breakout.game
Breakout.MovePaddle(240)
Check(Breakout.GetPaddleWidth() == Breakout.PADDLE_WIDTH, "normal paddle width")
Breakout.Launch()
run.balls[1].x, run.balls[1].y, run.balls[1].velocityX, run.balls[1].velocityY = 100, 150, 0, -250
run.items = { { x = 240, y = Breakout.PADDLE_TOP - 4, kind = "wide" } }
Breakout.Update(0.05)
Check(Breakout.GetPaddleWidth() == Breakout.PADDLE_WIDTH * (1 + Breakout.WIDE_WIDTH_PER_STACK) and #run.wideTimers == 1, "wide shield")
Breakout.MovePaddle(0)
Check(run.paddleX == Breakout.GetPaddleWidth() / 2, "wide shield stops at the wall with its larger half width")
-- No ball movement from here on, so only the timers run
run.state = "ready"
Breakout.Update(Breakout.WIDE_DURATION + 1)
Check(#run.wideTimers == 0 and Breakout.GetPaddleWidth() == Breakout.PADDLE_WIDTH, "wide shield wears off")

-- Stacking: every pickup is a stack with its own timer, the effects add up
local function Near(actual, expected)
	return math.abs(actual - expected) < 1e-6
end

local function Pickup(kind)
	run.items = { { x = run.paddleX, y = Breakout.PADDLE_TOP - 4, kind = kind } }
	Breakout.Update(0.001)
end

Breakout.NewGame()
run = Breakout.game
run.state = "ready"
Breakout.MovePaddle(240)
local baseSpeed = Breakout.GetSpeed()
Pickup("rage")
Check(Near(Breakout.GetSpeed(), baseSpeed * 1.3), "one bloodlust stack: +30% speed")
Breakout.Update(5)
Pickup("rage")
Check(#run.rageTimers == 2 and Near(Breakout.GetSpeed(), baseSpeed * 1.6), "second pickup stacks on top")
Breakout.Update(5.1)
Check(#run.rageTimers == 1 and Near(Breakout.GetSpeed(), baseSpeed * 1.3), "the first stack expires on its own")
Breakout.Update(5)
Check(#run.rageTimers == 0 and Near(Breakout.GetSpeed(), baseSpeed), "the last stack expires, no boost left")

for _ = 1, Breakout.MAX_RAGE_STACKS + 2 do
	Pickup("rage")
	Breakout.Update(1)
end
Check(#run.rageTimers == Breakout.MAX_RAGE_STACKS, "bloodlust stacks are capped")
Check(Breakout.GetLongestTimer(run.rageTimers) > Breakout.RAGE_DURATION - 1.5, "a full list refreshes its oldest stack")

run.rageTimers = {}
Breakout.NewGame()
run = Breakout.game
run.state = "ready"
Breakout.MovePaddle(240)
Pickup("wide")
Pickup("wide")
Check(#run.wideTimers == 2 and Near(Breakout.GetPaddleWidth(), Breakout.PADDLE_WIDTH * 2), "wide shield stacks add up")
Breakout.Update(Breakout.WIDE_DURATION - 1)
Pickup("wide")
Check(#run.wideTimers == 3 and Near(Breakout.GetPaddleWidth(), Breakout.PADDLE_WIDTH * 2.5), "a later pickup joins the remaining stacks")
Breakout.Update(2)
Check(#run.wideTimers == 1 and Near(Breakout.GetPaddleWidth(), Breakout.PADDLE_WIDTH * 1.5), "older stacks expire first")

-- Every power-up kind can drop
local seen = {}
Breakout.random = (function()
	-- Pairs of chance roll (always a drop) and kind roll
	local values = { 0, 0, 0, 0.3, 0, 0.6, 0, 0.9 }
	local position = 0
	return function()
		position = position + 1
		return values[(position - 1) % #values + 1]
	end
end)()
Breakout.NewGame()
run = Breakout.game
for _ = 1, 4 do
	run.items = {}
	local brick = { x = 100, y = 100, width = 48, height = 20, health = 1, maxHealth = 1 }
	run.bricks[#run.bricks + 1] = brick
	run.aliveBricks = run.aliveBricks + 1
	run.balls[1].x, run.balls[1].y = brick.x + 24, brick.y + 20 + Breakout.BALL_RADIUS - 1
	run.balls[1].velocityX, run.balls[1].velocityY = 0, -250
	run.state = "playing"
	Breakout.Update(0.001)
	for _, item in ipairs(run.items) do
		seen[item.kind] = true
	end
end
Check(seen.shield and seen.rage and seen.multi and seen.wide, "all four power-ups can drop")
Breakout.random = function() return 0.5 end

---------------------------------------------------------------------------
-- Memory
---------------------------------------------------------------------------

local Memory = PTT.Memory
local seedMemory = 99
Memory.random = function(range)
	seedMemory = (seedMemory * 1103515245 + 12345) % 2147483648
	return seedMemory % range + 1
end
local memorySettings = PTT.database.memory

local function CountSymbols(cards)
	local counts, distinct = {}, 0
	for _, symbol in ipairs(cards.symbols) do
		if not counts[symbol] then
			distinct = distinct + 1
		end
		counts[symbol] = (counts[symbol] or 0) + 1
	end
	return counts, distinct
end

-- Every symbol appears on exactly one pair, never twice on a board
local function CheckUniquePairs(game, pairCount, cardCount, columns, label)
	local counts, distinct = CountSymbols(game)
	local everyPair = true
	for _, count in pairs(counts) do
		everyPair = everyPair and count == 2
	end
	Check(#game.symbols == cardCount and distinct == pairCount and everyPair and game.columns == columns, label)
end

local cardGame = Memory.NewGame("easy")
CheckUniquePairs(cardGame, 9, 18, 6, "easy board: nine pairs in six columns, all symbols different")
for _ = 1, 20 do
	CheckUniquePairs(Memory.NewGame("medium"), 16, 32, 8, "medium board: sixteen pairs in eight columns, all symbols different")
	CheckUniquePairs(Memory.NewGame("hard"), 24, 48, 8, "hard board: 24 pairs in eight columns, all symbols different")
end
Check(memorySettings.difficulty == "hard", "last difficulty is remembered")

local seen = {}
for _, icon in ipairs(Memory.symbols) do
	Check(icon:find("^Interface\\Icons\\") ~= nil, "icon path " .. icon)
	Check(not seen[icon], "symbol listed once: " .. icon)
	seen[icon] = true
end
Check(#Memory.symbols >= 24, "the symbol pool covers the biggest board")

-- Two file names for the same picture must never end up on one board
local aliased = { [Memory.symbols[1]] = 1000, [Memory.symbols[2]] = 1000, [Memory.symbols[20]] = 1001, [Memory.symbols[21]] = 1001 }
local loaded
Memory.probe = {
	SetTexture = function(_, path) loaded = path end,
	GetTexture = function() return aliased[loaded] or loaded end,
}
Memory.uniqueSymbols = nil
Check(#Memory.GetUniqueSymbols() == #Memory.symbols - 2, "aliased pictures are listed once")
for _ = 1, 20 do
	local board = Memory.NewGame("hard")
	local pictures, clash = {}, false
	for _, symbol in ipairs(board.symbols) do
		local picture = aliased[symbol] or symbol
		if pictures[picture] and pictures[picture] ~= symbol then
			clash = true
		end
		pictures[picture] = symbol
	end
	Check(not clash, "no two different file names show the same picture on a board")
end
Memory.probe, Memory.uniqueSymbols = nil, nil

cardGame = Memory.NewGame("easy")
local function FindPair()
	for first = 1, #cardGame.symbols do
		for second = first + 1, #cardGame.symbols do
			if cardGame.symbols[first] == cardGame.symbols[second] then
				return first, second
			end
		end
	end
end
local function FindMismatch(skip)
	for first = 1, #cardGame.symbols do
		for second = first + 1, #cardGame.symbols do
			if cardGame.symbols[first] ~= cardGame.symbols[second] and not cardGame.matched[first] and not cardGame.matched[second]
				and first ~= skip and second ~= skip then
				return first, second
			end
		end
	end
end

local playedBefore = memorySettings.played
local pairFirst, pairSecond = FindPair()
Check(Memory.Flip(pairFirst) and cardGame.state == "playing" and memorySettings.played == playedBefore + 1, "first flip starts and counts the game")
Check(not Memory.Flip(pairFirst), "a turned card cannot be turned again")
Check(Memory.Flip(pairSecond) and cardGame.matched[pairFirst] and cardGame.matched[pairSecond] and cardGame.pairsFound == 1 and cardGame.moves == 1, "a pair stays open")
Check(not Memory.Flip(pairFirst), "matched cards cannot be turned")

local wrongFirst, wrongSecond = FindMismatch()
Memory.Flip(wrongFirst)
Memory.Flip(wrongSecond)
Check(cardGame.pending and cardGame.faceUp[wrongFirst] and cardGame.faceUp[wrongSecond] and cardGame.mismatches == 1, "a wrong pair stays visible for a moment")
Memory.Tick(Memory.MISMATCH_DELAY / 2)
Check(cardGame.faceUp[wrongFirst], "still visible before the delay is over")
Memory.Tick(Memory.MISMATCH_DELAY)
Check(not cardGame.faceUp[wrongFirst] and not cardGame.faceUp[wrongSecond] and not cardGame.pending, "wrong pair turns back")

Memory.Flip(wrongFirst)
Memory.Flip(wrongSecond)
local thirdCard
for index = 1, #cardGame.symbols do
	if not cardGame.matched[index] and index ~= wrongFirst and index ~= wrongSecond then
		thirdCard = index
		break
	end
end
Memory.Flip(thirdCard)
Check(not cardGame.faceUp[wrongFirst] and not cardGame.faceUp[wrongSecond] and cardGame.faceUp[thirdCard] and not cardGame.pending, "turning another card hides the wrong pair at once")

-- Finish the board without any more mistakes
cardGame.faceUp = {}
cardGame.firstPick = nil
Memory.Tick(23)
for first = 1, #cardGame.symbols do
	if not cardGame.matched[first] then
		for second = first + 1, #cardGame.symbols do
			if not cardGame.matched[second] and cardGame.symbols[first] == cardGame.symbols[second] then
				Memory.Flip(first)
				Memory.Flip(second)
				break
			end
		end
	end
end
Check(cardGame.state == "won" and memorySettings.won == 1 and memorySettings.wonBy.easy == 1, "win detected")
Check(memorySettings.bestTimes.easy ~= nil and memorySettings.bestMoves.easy == cardGame.moves, "best time and moves stored")
Check(memorySettings.perfectWins == 0, "a game with a wrong pair is not perfect")
Check(not Memory.Flip(1), "no flips after the game ended")

cardGame = Memory.NewGame("easy")
for first = 1, #cardGame.symbols do
	if not cardGame.matched[first] then
		for second = first + 1, #cardGame.symbols do
			if not cardGame.matched[second] and cardGame.symbols[first] == cardGame.symbols[second] then
				Memory.Flip(first)
				Memory.Flip(second)
				break
			end
		end
	end
end
Check(cardGame.state == "won" and memorySettings.perfectWins == 1 and memorySettings.bestMoves.easy == 9, "perfect game counted, best moves is the pair count")

---------------------------------------------------------------------------
-- Sudoku
---------------------------------------------------------------------------

local Sudoku = PTT.Sudoku
local seedSudoku = 4711
Sudoku.random = function(range)
	seedSudoku = (seedSudoku * 1103515245 + 12345) % 2147483648
	return seedSudoku % range + 1
end
local sudokuSettings = PTT.database.sudoku

local function IsCompleteGrid(grid)
	for group = 1, 9 do
		local row, column, box = {}, {}, {}
		for position = 1, 9 do
			local rowDigit = grid[(group - 1) * 9 + position]
			local columnDigit = grid[(position - 1) * 9 + group]
			local boxRow = math.floor((group - 1) / 3) * 3 + math.floor((position - 1) / 3)
			local boxColumn = ((group - 1) % 3) * 3 + (position - 1) % 3
			local boxDigit = grid[boxRow * 9 + boxColumn + 1]
			row[rowDigit], column[columnDigit], box[boxDigit] = true, true, true
		end
		for digit = 1, 9 do
			if not (row[digit] and column[digit] and box[digit]) then
				return false
			end
		end
	end
	return true
end

local solved = Sudoku.GenerateSolution()
Check(#solved == 81 and IsCompleteGrid(solved), "generated solution is a valid grid")

for _, difficulty in ipairs(Sudoku.difficulties) do
	local puzzle, solution = Sudoku.GeneratePuzzle(difficulty.clues)
	local clues, matches = 0, true
	for index = 1, 81 do
		if puzzle[index] ~= 0 then
			clues = clues + 1
			matches = matches and puzzle[index] == solution[index]
		end
	end
	Check(IsCompleteGrid(solution) and matches, difficulty.id .. ": clues belong to the solution")
	Check(Sudoku.CountSolutions(puzzle, 2) == 1, difficulty.id .. ": exactly one solution")
	Check(clues >= difficulty.clues and clues <= difficulty.clues + 4, difficulty.id .. ": about the wanted number of clues (" .. clues .. ")")
end

-- An empty grid is not unique, a contradictory one has no solution
local blank = {}
for index = 1, 81 do
	blank[index] = 0
end
Check(Sudoku.CountSolutions(blank, 2) == 2, "an empty grid has many solutions")
blank[1], blank[2] = 5, 5
Check(Sudoku.CountSolutions(blank, 2) == 0, "a contradiction has none")

local sudoku = Sudoku.NewGame("medium")
Check(sudokuSettings.difficulty == "medium" and sudokuSettings.game == sudoku and sudoku.state == "ready", "new game is stored in the saved data")

local emptyCell, givenCell
for index = 1, 81 do
	if sudoku.givens[index] == 0 and not emptyCell then
		emptyCell = index
	elseif sudoku.givens[index] ~= 0 and not givenCell then
		givenCell = index
	end
end
local wrongDigit = sudoku.solution[emptyCell] % 9 + 1

Check(not Sudoku.SetNumber(givenCell, 1) and not Sudoku.ClearCell(givenCell) and not Sudoku.ToggleNote(givenCell, 1), "given cells are locked")
Check(Sudoku.SetNumber(emptyCell, wrongDigit) and sudoku.mistakes == 0 and not Sudoku.IsWrong(emptyCell), "a wrong number is neither counted nor marked while playing")
Check(sudokuSettings.played == 1 and sudoku.state == "playing", "first entry starts the game")
Check(not Sudoku.SetNumber(emptyCell, wrongDigit) and sudoku.mistakes == 0, "the same number again changes nothing")
Check(Sudoku.ClearCell(emptyCell) and Sudoku.GetValue(emptyCell) == 0, "a cell can be cleared")

Check(Sudoku.ToggleNote(emptyCell, 3) and Sudoku.GetNotes(emptyCell)[3], "note set")
Check(Sudoku.ToggleNote(emptyCell, 3) and Sudoku.GetNotes(emptyCell) == nil, "note removed, empty notes disappear")
Sudoku.ToggleNote(emptyCell, 3)
local neighbour = Sudoku.GetPeers(emptyCell)[1]
local neighbourOpen = sudoku.givens[neighbour] == 0
if neighbourOpen then
	Sudoku.ToggleNote(neighbour, sudoku.solution[emptyCell])
end
Check(Sudoku.SetNumber(emptyCell, sudoku.solution[emptyCell]) and sudoku.mistakes == 0 and not Sudoku.IsWrong(emptyCell), "entering numbers never counts a mistake")
Check(Sudoku.GetNotes(emptyCell) == nil, "notes of a filled cell are gone")
Check(not neighbourOpen or Sudoku.GetNotes(neighbour) == nil, "the same note disappears from the neighbours")
Check(not Sudoku.ToggleNote(emptyCell, 2), "no notes in a filled cell")
Check(Sudoku.CountDigit(sudoku.solution[emptyCell]) >= 1, "digits are counted")

Sudoku.Tick(65)
local hintCell
for index = 1, 81 do
	if sudoku.givens[index] == 0 and sudoku.entries[index] == 0 then
		hintCell = index
		break
	end
end
Check(Sudoku.Hint(hintCell) and sudoku.hints == 1 and Sudoku.GetValue(hintCell) == sudoku.solution[hintCell], "hint fills the right number")

-- Fill the board, one cell wrong on purpose
Check(select(2, Sudoku.Verify()) == "incomplete" and sudoku.mistakes == 0, "an unfinished board cannot be verified")
local openCells = {}
for index = 1, 81 do
	if sudoku.givens[index] == 0 then
		openCells[#openCells + 1] = index
		Sudoku.SetNumber(index, sudoku.solution[index])
	end
end
local mistakeCell = openCells[1]
Sudoku.SetNumber(mistakeCell, sudoku.solution[mistakeCell] % 9 + 1)
Check(Sudoku.IsComplete() and sudoku.state == "playing", "a full board is not a win by itself")

local solvedNow, reason, wrongCount = Sudoku.Verify()
Check(not solvedNow and reason == "wrong" and wrongCount == 1 and sudoku.mistakes == 1 and Sudoku.IsWrong(mistakeCell) and sudoku.state == "playing", "verify counts the wrong cell and marks it")
Check(not Sudoku.IsWrong(openCells[2]), "correct cells are not marked")
Sudoku.Verify()
Check(sudoku.mistakes == 2, "verifying a wrong board again counts again")

Sudoku.SetNumber(mistakeCell, sudoku.solution[mistakeCell])
Check(not Sudoku.IsWrong(mistakeCell), "changing a cell removes its mark")
Check(Sudoku.Verify() and sudoku.state == "won" and sudokuSettings.won == 1 and sudokuSettings.wonBy.medium == 1, "a correct board verifies as won")
Check(sudokuSettings.bestTimes.medium == 65 and sudokuSettings.flawlessWins == 0 and sudokuSettings.pureWins == 0, "best time stored, mistake and hint spoil the flawless counters")
Check(not Sudoku.SetNumber(emptyCell, 1) and not Sudoku.Hint(emptyCell) and not Sudoku.Verify(), "no input after the win")

sudoku = Sudoku.NewGame("easy")
Sudoku.Tick(100)
for index = 1, 81 do
	if sudoku.givens[index] == 0 then
		Sudoku.SetNumber(index, sudoku.solution[index])
	end
end
Check(sudoku.state == "playing", "filling in the right numbers does not finish the game by itself")
Check(Sudoku.Verify() and sudoku.state == "won" and sudokuSettings.flawlessWins == 1 and sudokuSettings.pureWins == 1, "a clean game counts as flawless and pure")

-- A saved game is picked up again after a reload
sudoku = Sudoku.NewGame("hard")
Sudoku.game = nil
Sudoku.Load()
Check(Sudoku.game == sudoku and Sudoku.game.difficulty == "hard", "saved game is restored")
sudokuSettings.game = { givens = {} }
Sudoku.Load()
Check(#Sudoku.game.givens == 81, "a broken save is replaced by a new puzzle")

---------------------------------------------------------------------------
-- Yahtzee
---------------------------------------------------------------------------

local Yahtzee = PTT.Yahtzee
local yahtzeeSettings = PTT.database.yahtzee

local function Points(categoryId, ...)
	return Yahtzee.Score(categoryId, { ... })
end

Check(Points("threes", 3, 3, 1, 3, 6) == 9, "upper category sums its face")
Check(Points("threeKind", 2, 2, 2, 5, 6) == 17 and Points("threeKind", 2, 2, 3, 5, 6) == 0, "three of a kind sums all dice")
Check(Points("fourKind", 4, 4, 4, 4, 1) == 17 and Points("fourKind", 4, 4, 4, 1, 1) == 0, "four of a kind sums all dice")
Check(Points("fullHouse", 2, 2, 5, 5, 5) == 25 and Points("fullHouse", 2, 2, 2, 2, 2) == 0 and Points("fullHouse", 2, 2, 5, 5, 6) == 0, "full house needs a pair and a triple")
Check(Points("smallStraight", 1, 2, 3, 4, 4) == 30 and Points("smallStraight", 2, 3, 4, 5, 5) == 30 and Points("smallStraight", 1, 2, 3, 5, 6) == 0, "small straight")
Check(Points("largeStraight", 2, 3, 4, 5, 6) == 40 and Points("largeStraight", 1, 2, 3, 4, 6) == 0, "large straight")
Check(Points("yahtzee", 6, 6, 6, 6, 6) == 50 and Points("yahtzee", 6, 6, 6, 6, 5) == 0, "yahtzee")
Check(Points("chance", 1, 2, 3, 4, 6) == 16, "chance sums all dice")

local seedYahtzee = 7
Yahtzee.random = function(range)
	seedYahtzee = (seedYahtzee * 1103515245 + 12345) % 2147483648
	return seedYahtzee % range + 1
end

local yahtzeeGame = Yahtzee.NewGame()
Check(not Yahtzee.Choose("chance") and not Yahtzee.ToggleHold(1), "nothing to score or hold before the first roll")
Check(Yahtzee.Roll() and yahtzeeGame.rollsLeft == 2 and yahtzeeSettings.played == 1, "first roll counts the game")
for index = 1, 5 do
	Check(yahtzeeGame.dice[index] >= 1 and yahtzeeGame.dice[index] <= 6, "die " .. index .. " shows a face")
end

local keptValue = yahtzeeGame.dice[1]
Check(Yahtzee.ToggleHold(1) and yahtzeeGame.held[1], "a die can be kept")
for _ = 1, 20 do
	yahtzeeGame.rollsLeft = 2
	Yahtzee.Roll()
	if yahtzeeGame.dice[1] ~= keptValue then
		Check(false, "a kept die stays")
		break
	end
end
yahtzeeGame.rollsLeft = 1
Yahtzee.Roll()
Check(yahtzeeGame.rollsLeft == 0 and not Yahtzee.Roll() and not Yahtzee.ToggleHold(2), "no more rolls or holds after the third roll")

yahtzeeGame.dice = { 5, 5, 5, 5, 5 }
Check(Yahtzee.Choose("yahtzee") and yahtzeeGame.scores.yahtzee == 50 and yahtzeeSettings.yahtzees == 1, "a yahtzee is written down and counted")
Check(yahtzeeGame.turn == 2 and yahtzeeGame.rollsLeft == 3 and next(yahtzeeGame.held) == nil and #yahtzeeGame.dice == 0, "the next turn starts fresh")
Yahtzee.Roll()
Check(not Yahtzee.Choose("yahtzee"), "a used category cannot be taken again")

-- Upper bonus and the end of the game
Yahtzee.NewGame()
local order = { "ones", "twos", "threes", "fours", "fives", "sixes", "threeKind", "fourKind", "fullHouse", "smallStraight", "largeStraight", "yahtzee", "chance" }
for turn, categoryId in ipairs(order) do
	Yahtzee.Roll()
	local face = turn <= 6 and turn or 1
	Yahtzee.game.dice = { face, face, face, face, face }
	if turn == 13 then
		Check(Yahtzee.Choose(categoryId) and Yahtzee.game.state == "over", "the last row ends the game")
	else
		Check(Yahtzee.Choose(categoryId), "row " .. categoryId .. " accepted")
	end
end
Check(Yahtzee.GetUpperSum() == 5 + 10 + 15 + 20 + 25 + 30 and Yahtzee.GetBonus() == 35, "upper sum 105 earns the bonus")
Check(Yahtzee.game.total == Yahtzee.GetTotal() and yahtzeeSettings.completed == 1 and yahtzeeSettings.bonuses == 1, "a finished game is counted")
Check(yahtzeeSettings.highScore == Yahtzee.GetTotal(), "high score stored")
Check(not Yahtzee.Roll() and not Yahtzee.Choose("chance"), "no input after the game")

Yahtzee.NewGame()
Yahtzee.Roll()
Yahtzee.game.dice = { 1, 1, 1, 1, 1 }
Yahtzee.Choose("ones")
Check(Yahtzee.GetBonus() == 0 and Yahtzee.GetTotal() == 5, "no bonus below the threshold")

-- Snake
local Snake = PTT.Snake
local snakeSettings = PTT.database.snake
Snake.random = function() return 0 end
Snake.NewGame()
local snake = Snake.game
local head = snake.segments[1]
Check(#snake.segments == Snake.START_LENGTH and snake.state == "ready", "snake waits for the first key")
Check(snake.food and not Snake.IsOccupied(snake.food.x, snake.food.y), "food lies on a free cell")
Check(not Snake.Update(1) and snake.segments[1] == head, "snake does not move before the start")
Check(not Snake.Steer("left"), "cannot start backwards into the body")
Check(Snake.Steer("right") and snake.state == "playing" and snakeSettings.played == 1, "a direction key starts and counts the game")
Check(#snake.queue == 0, "same direction is not queued")
Check(Snake.Update(Snake.START_INTERVAL) and snake.segments[1].x == head.x + 1 and #snake.segments == Snake.START_LENGTH, "snake moves one cell per interval")

Check(Snake.Steer("up") and Snake.Steer("left") and #snake.queue == 2, "two quick turns are queued")
Check(not Snake.Steer("right"), "turn back into the last queued direction is ignored")
Snake.Update(Snake.START_INTERVAL)
Snake.Update(Snake.START_INTERVAL)
Check(snake.direction == "left" and #snake.queue == 0, "queued turns are applied step by step")

-- Eating
Snake.NewGame()
snake = Snake.game
head = snake.segments[1]
snake.food = { x = head.x + 1, y = head.y }
Snake.Steer("up")
snake.queue = {}
snake.direction = "right"
Snake.Update(Snake.START_INTERVAL)
Check(#snake.segments == Snake.START_LENGTH + 1 and snake.score == Snake.FOOD_SCORE, "eating grows the snake and scores")
Check(snakeSettings.longest == Snake.START_LENGTH + 1 and snakeSettings.foodEaten == 1, "longest snake and food stored")
Check(not (snake.food.x == head.x + 1 and snake.food.y == head.y) and not Snake.IsOccupied(snake.food.x, snake.food.y), "new food on a free cell")
Check(Snake.GetInterval() < Snake.START_INTERVAL, "snake speeds up after eating")
snake.eaten = 1000
Check(Snake.GetInterval() == Snake.MIN_INTERVAL, "speed is capped")

-- Pause
Snake.NewGame()
snake = Snake.game
Check(not Snake.Pause(), "cannot pause before the start")
Snake.Steer("up")
Check(Snake.Pause() and snake.state == "paused", "pause")
head = snake.segments[1]
Check(not Snake.Update(1) and snake.segments[1] == head, "paused snake does not move")
Check(Snake.Steer("down") and snake.state == "playing" and #snake.queue == 1, "any direction resumes, a reverse turn is dropped")
Check(Snake.TogglePause() and snake.state == "paused" and Snake.TogglePause() and snake.state == "playing", "space toggles the pause")
Check(snakeSettings.played == 3, "a resumed game is not counted twice")

-- Wall
Snake.NewGame()
snake = Snake.game
snake.score = 70
snake.food = { x = 1, y = 1 }
Snake.Steer("right")
for _ = 1, Snake.COLUMNS do
	Snake.Update(Snake.START_INTERVAL)
end
Check(snake.state == "lost" and snake.segments[1].x == Snake.COLUMNS, "hitting the wall ends the game")
Check(snakeSettings.highScore == 70, "high score stored")
Check(not Snake.Steer("up") and not Snake.Update(1), "no input after the game")

-- Self
Snake.NewGame()
snake = Snake.game
snake.food = { x = 1, y = 1 }
snake.segments = { { x = 5, y = 5 }, { x = 6, y = 5 }, { x = 6, y = 6 }, { x = 5, y = 6 }, { x = 4, y = 6 } }
snake.direction = "up"
Snake.Steer("left")
snake.queue = { "down" }
snake.direction = "left"
Snake.Update(Snake.START_INTERVAL)
Check(snake.state == "lost", "biting itself ends the game")

-- Chasing the tail is allowed, the tail moves away in the same step
Snake.NewGame()
snake = Snake.game
snake.food = { x = 1, y = 1 }
snake.segments = { { x = 5, y = 5 }, { x = 6, y = 5 }, { x = 6, y = 6 }, { x = 5, y = 6 } }
Snake.Steer("up")
snake.queue = {}
snake.direction = "down"
Snake.Update(Snake.START_INTERVAL)
Check(snake.state == "playing" and snake.segments[1].x == 5 and snake.segments[1].y == 6, "snake may move into its tail cell")

-- Full field
Snake.NewGame()
snake = Snake.game
snake.segments = {}
for y = 1, Snake.ROWS do
	for x = 1, Snake.COLUMNS do
		if not (x == 1 and y == 1) and not (x == 2 and y == 1) then
			snake.segments[#snake.segments + 1] = { x = x, y = y }
		end
	end
end
table.insert(snake.segments, 1, { x = 2, y = 1 })
snake.food = { x = 1, y = 1 }
snake.direction = "left"
snake.state = "playing"
Snake.Update(Snake.START_INTERVAL)
Check(snake.state == "won" and snake.food == nil, "filling the field wins")

-- Blockfall
local Blocks = PTT.Blocks
local blocksSettings = PTT.database.blocks
Blocks.random = function() return 0 end

local function FillRow(game, y, gap)
	for x = 1, Blocks.COLUMNS do
		game.board[y][x] = x ~= gap and "O" or nil
	end
end

Blocks.NewGame()
local blocks = Blocks.game
Check(blocks.state == "ready" and blocks.piece and blocks.next, "new game has a piece and a next piece")
Check(#blocks.bag == #Blocks.KINDS - 2, "pieces come from a bag of all kinds")
local bagKinds = { [blocks.piece.kind] = true, [blocks.next] = true }
for _, kind in ipairs(blocks.bag) do
	bagKinds[kind] = true
end
local kindCount = 0
for _ in pairs(bagKinds) do
	kindCount = kindCount + 1
end
Check(kindCount == #Blocks.KINDS, "the bag holds every kind once")

-- Rotation
local rotated = Blocks.GetCells("T", 1, 0, 0)
Check(rotated[1].x == 2 and rotated[1].y == 1, "rotation turns cells clockwise")
local full = Blocks.GetCells("I", 4, 0, 0)
local base = Blocks.GetCells("I", 0, 0, 0)
Check(full[1].x == base[1].x and full[4].y == base[4].y, "four rotations return to the start")

-- Start
local startY = blocks.piece.y
Check(not Blocks.Update(5) and blocks.piece.y == startY, "piece does not fall before the start")
Check(Blocks.Input("left") and blocks.state == "playing" and blocksSettings.played == 1, "a key starts and counts the game")
Check(blocks.piece.y == startY, "the start key does not act")
Check(Blocks.Update(Blocks.START_INTERVAL) and blocks.piece.y == startY + 1, "piece falls one row per interval")

-- Moving against the wall
blocks.piece.kind, blocks.piece.rotation, blocks.piece.x = "O", 0, 1
Check(not Blocks.Input("left") and blocks.piece.x == 1, "wall blocks moving")
Check(Blocks.Input("right") and blocks.piece.x == 2, "moving right")

-- Rotation kick at the wall
blocks.piece.kind, blocks.piece.rotation, blocks.piece.x, blocks.piece.y = "I", 1, -1, 5
Check(Blocks.CanPlace("I", 1, -1, 5), "vertical I fits at the left wall")
Check(Blocks.Input("rotate") and blocks.piece.rotation == 2 and blocks.piece.x >= 1, "rotation kicks off the wall")

-- Hard drop and line clear
Blocks.NewGame()
blocks = Blocks.game
Blocks.Input("left")
FillRow(blocks, Blocks.ROWS, 5)
FillRow(blocks, Blocks.ROWS - 1, 5)
blocks.piece = { kind = "I", rotation = 1, x = 3, y = 1 }
Check(Blocks.GetDropY() == Blocks.ROWS - 3, "ghost lands on the floor")
local scoreBefore = blocks.score
Check(Blocks.Input("drop"), "hard drop")
Check(blocks.lines == 2 and blocks.score == scoreBefore + (Blocks.ROWS - 4) * Blocks.HARD_DROP_SCORE + Blocks.LINE_SCORES[2], "two rows cleared and scored")
Check(blocks.board[Blocks.ROWS][5] == "I" and blocks.board[Blocks.ROWS][4] == nil, "rows above move down")
Check(blocksSettings.linesCleared == 2 and blocksSettings.mostLines == 2, "lines stored")

-- Four rows at once and level up
Blocks.NewGame()
blocks = Blocks.game
Blocks.Input("left")
blocks.lines = 8
for y = Blocks.ROWS - 3, Blocks.ROWS do
	FillRow(blocks, y, 1)
end
blocks.piece = { kind = "I", rotation = 1, x = -1, y = 1 }
Blocks.Input("drop")
Check(blocks.lines == 12 and blocks.level == 2 and blocksSettings.fourLineClears == 1, "four rows level up")
Check(Blocks.GetInterval() < Blocks.START_INTERVAL, "higher level falls faster")
blocks.level = 1000
Check(Blocks.GetInterval() == Blocks.MIN_INTERVAL, "speed is capped")

-- Lock delay
Blocks.NewGame()
blocks = Blocks.game
Blocks.Input("left")
blocks.piece = { kind = "O", rotation = 0, x = 1, y = Blocks.ROWS - 1 }
Check(not Blocks.Update(Blocks.LOCK_DELAY / 2) and blocks.board[Blocks.ROWS][1] == nil, "grounded piece waits before locking")
Check(Blocks.Input("right") and blocks.lockTimer == 0, "moving on the ground resets the lock timer")
Check(Blocks.Update(Blocks.LOCK_DELAY) and blocks.board[Blocks.ROWS][2] == "O", "piece locks after the delay")
blocks.piece = { kind = "O", rotation = 0, x = 5, y = Blocks.ROWS - 1 }
Check(Blocks.Input("down") and blocks.board[Blocks.ROWS][5] == "O", "soft drop on the ground locks at once")

-- Pause
Blocks.NewGame()
blocks = Blocks.game
Check(not Blocks.Input("pause"), "cannot pause before the start")
Blocks.Input("rotate")
Check(Blocks.Input("pause") and blocks.state == "paused", "pause")
startY = blocks.piece.y
Check(not Blocks.Update(5) and blocks.piece.y == startY, "paused piece does not fall")
Check(Blocks.Input("left") and blocks.state == "playing", "a key resumes")
Check(blocksSettings.played == 5, "a resumed game is not counted twice")

-- Game over
Blocks.NewGame()
blocks = Blocks.game
Blocks.Input("left")
blocks.score = 1234
for y = 1, Blocks.ROWS do
	FillRow(blocks, y, (y % 2 == 0) and 1 or 10)
end
Blocks.Input("drop")
Check(blocks.state == "lost", "a blocked spawn ends the game")
Check(blocksSettings.highScore >= 1234, "high score stored")
Check(not Blocks.Input("left") and not Blocks.Update(1), "no input after the game")

-- Spell Orbs
local Bubbles = PTT.Bubbles
local bubblesSettings = PTT.database.bubbles
Bubbles.random = function() return 0 end

local function ClearGrid(game)
	for row = 1, Bubbles.MAX_ROWS + 1 do
		game.grid[row] = {}
	end
end

local function FireAt(row, column)
	local x, y = Bubbles.GetCellCenter(row, column)
	Bubbles.Aim(math.atan(x - Bubbles.SHOOTER_X, Bubbles.SHOOTER_Y - y))
	Bubbles.Shoot()
	for _ = 1, 200 do
		if not Bubbles.game.shot then
			break
		end
		Bubbles.Update(0.01)
	end
end

Bubbles.NewGame()
local orbs = Bubbles.game
Check(orbs.state == "ready" and orbs.current == 1 and orbs.next == 1, "new game has ammo")
Check(Bubbles.GetCell(1, 1) and Bubbles.GetCell(Bubbles.GetStartRows(1), 1) and not Bubbles.GetCell(Bubbles.GetStartRows(1) + 1, 1), "start rows filled")
Check(Bubbles.GetColumnCount(1) == Bubbles.COLUMNS and Bubbles.GetColumnCount(2) == Bubbles.COLUMNS - 1, "shifted rows hold one bubble less")
Check(#Bubbles.GetNeighbors(3, 5) == 6 and #Bubbles.GetNeighbors(1, 1) == 2, "hex neighbors")

-- Aim is clamped
Bubbles.Aim(math.rad(170))
Check(orbs.angle == Bubbles.MAX_ANGLE, "aim is clamped")

-- Shooting
Check(Bubbles.Shoot() and orbs.state == "playing" and bubblesSettings.played == 1, "first shot starts and counts the game")
Check(not Bubbles.Shoot() and not Bubbles.Swap(), "no second shot while one flies")
local startX = orbs.shot.x
Bubbles.Update(0.05)
Check(orbs.shot and orbs.shot.x > startX, "shot moves along the aim")

-- Wall bounce
Bubbles.NewGame()
orbs = Bubbles.game
ClearGrid(orbs)
orbs.grid[1][1] = 2
Bubbles.Aim(-Bubbles.MAX_ANGLE)
Bubbles.Shoot()
local bounced = false
for _ = 1, 100 do
	Bubbles.Update(0.01)
	if orbs.shot and orbs.shot.directionX > 0 then
		bounced = true
		break
	end
end
Check(bounced and orbs.shot.x >= Bubbles.RADIUS, "shot bounces off the wall")

-- Pop a group and drop floating bubbles
Bubbles.NewGame()
orbs = Bubbles.game
ClearGrid(orbs)
orbs.grid[1][6], orbs.grid[1][7] = 1, 1
orbs.grid[2][6] = 2
orbs.grid[3][6] = 3
orbs.grid[1][1] = 4
orbs.current = 1
FireAt(1, 8)
Check(not Bubbles.GetCell(1, 6) and not Bubbles.GetCell(1, 7) and not Bubbles.GetCell(1, 8), "three of a color pop")
Check(not Bubbles.GetCell(2, 6) and not Bubbles.GetCell(3, 6) and Bubbles.GetCell(1, 1) == 4, "unattached bubbles drop, attached stay")
Check(orbs.score == 3 * Bubbles.POP_SCORE + 2 * Bubbles.DROP_SCORE, "pop and drop scored")
Check(bubblesSettings.biggestDrop == 2 and bubblesSettings.bubblesPopped == 5, "stats stored")
Check(orbs.current == 4 and orbs.next == 4, "ammo only uses colors on the board")
local effectCounts = {}
for _, effect in ipairs(orbs.effects) do
	effectCounts[effect.kind] = (effectCounts[effect.kind] or 0) + 1
end
Check(effectCounts.pop == 3 and effectCounts.drop == 2 and effectCounts.score == 1, "pops, drops and points reported for the animations")

-- Miss adds rows
Bubbles.NewGame()
orbs = Bubbles.game
ClearGrid(orbs)
orbs.grid[1][1] = 2
-- Every shot a different color, so nothing matches.
local missColors = { 3, 4, 5, 6, 1 }
for index = 1, Bubbles.MISSES_PER_ROW - 1 do
	orbs.current = missColors[index]
	FireAt(1, 12)
end
Check(orbs.misses == Bubbles.MISSES_PER_ROW - 1 and Bubbles.GetCell(1, 12) == 3, "misses counted")
local parity = orbs.parity
orbs.current = 6
FireAt(1, 4)
Check(orbs.misses == 0 and orbs.parity ~= parity and Bubbles.GetCell(2, 1) == 2, "a new row pushes the board down")

-- Clearing the board
Bubbles.NewGame()
orbs = Bubbles.game
ClearGrid(orbs)
orbs.grid[1][5], orbs.grid[1][6] = 2, 2
orbs.current = 2
FireAt(1, 7)
Check(orbs.level == 2 and orbs.score == 3 * Bubbles.POP_SCORE + Bubbles.CLEAR_BONUS, "a clear board scores and levels up")
Check(Bubbles.GetCell(Bubbles.GetStartRows(2), 1) and bubblesSettings.bestLevel == 2, "next level gets a new board")

-- Crossing the line
Bubbles.NewGame()
orbs = Bubbles.game
ClearGrid(orbs)
for row = 1, Bubbles.MAX_ROWS do
	for column = 1, Bubbles.GetColumnCount(row) do
		orbs.grid[row][column] = (row % 2) + 1
	end
end
orbs.current = 3
orbs.score = 4321
Bubbles.Aim(0)
Bubbles.Shoot()
for _ = 1, 200 do
	if not orbs.shot then
		break
	end
	Bubbles.Update(0.01)
end
Check(orbs.state == "lost", "a bubble below the line ends the game")
Check(bubblesSettings.highScore >= 4321, "high score stored")
Check(not Bubbles.Shoot(), "no shot after the game")

---------------------------------------------------------------------------
-- Gem Swap
---------------------------------------------------------------------------

local Gems = PTT.Gems
local gemsSettings = PTT.database.gems
local gemSeed = 4242
Gems.random = function(range)
	gemSeed = (gemSeed * 1103515245 + 12345) % 2147483648
	return gemSeed % range + 1
end
local GemIndex = Gems.Index

-- Five colors without a match or a move; color 6 is free to build test moves with.
local function StuckBoard(game)
	game.board = {}
	for row = 1, Gems.SIZE do
		for column = 1, Gems.SIZE do
			game.nextId = game.nextId + 1
			game.board[GemIndex(row, column)] = { id = game.nextId, color = ((column - 1) * 2 + (row - 1) * 3) % 5 + 1 }
		end
	end
	return game.board
end

local function SetGem(board, row, column, color, special)
	board[GemIndex(row, column)].color = color
	board[GemIndex(row, column)].special = special
end

local function CountColor(board, color)
	local count = 0
	for index = 1, Gems.SIZE * Gems.SIZE do
		if board[index] and board[index].color == color then
			count = count + 1
		end
	end
	return count
end

local function IsFull(board)
	for index = 1, Gems.SIZE * Gems.SIZE do
		if not board[index] then
			return false
		end
	end
	return true
end

local function ResolveSteps()
	local steps = {}
	local step = Gems.ResolveStep()
	while step do
		steps[#steps + 1] = step
		step = Gems.ResolveStep()
	end
	return steps
end

local function FirstOfKind(steps, kind)
	for _, step in ipairs(steps) do
		if step.kind == kind then
			return step
		end
	end
end

-- New game
local gems = Gems.NewGame()
Check(IsFull(gems.board) and not Gems.HasAnyMatch(gems.board) and Gems.FindMove(gems.board), "new board is full, calm and playable")
Check(gems.level == 1 and gems.moves == Gems.GetMoves(1) and gems.target == Gems.GetTarget(1) and gems.state == "ready", "new game starts at level 1")
local tooManyColors = false
for index = 1, 64 do
	tooManyColors = tooManyColors or gems.board[index].color > gems.colors
end
Check(not tooManyColors, "only the colors of the level")

-- Swaps that do not count
local board = StuckBoard(gems)
Check(Gems.FindMove(board) == nil and not Gems.HasAnyMatch(board), "test board is stuck")
Check(Gems.Swap(GemIndex(1, 1), GemIndex(1, 3)) == false and Gems.Swap(GemIndex(1, 8), GemIndex(2, 1)) == false, "only neighbors swap")
local firstId = board[1].id
Check(Gems.Swap(1, 2) == "invalid" and board[1].id == firstId and gems.moves == Gems.GetMoves(1), "a swap without a match changes nothing")
Check(gemsSettings.played == 0 and gems.state == "ready", "an invalid swap does not start the game")

-- A plain match of three
SetGem(board, 4, 1, 6)
SetGem(board, 4, 2, 6)
SetGem(board, 5, 3, 6)
Check(Gems.Swap(GemIndex(5, 3), GemIndex(4, 3)) == "valid", "swap into a line of three")
Check(gems.state == "playing" and gemsSettings.played == 1 and gems.moves == Gems.GetMoves(1) - 1 and gems.busy, "a valid swap counts")
Check(Gems.Swap(1, 2) == false, "no swap while the move resolves")
local step = Gems.ResolveStep()
Check(step.kind == "cascade" and #step.cleared == 3 and step.points == 3 * Gems.GEM_POINTS and #step.created == 0, "three gems clear")
local spawned = 0
for _, fall in ipairs(step.falls) do
	spawned = spawned + (fall.spawned and 1 or 0)
end
Check(spawned == 3 and IsFull(gems.board), "gravity refills the holes")
ResolveSteps()
Check(not gems.busy and IsFull(gems.board) and not Gems.HasAnyMatch(gems.board), "the move ends on a calm board")
Check(gems.score >= 60 and gemsSettings.highScore == gems.score and gemsSettings.bestCombo >= 1 and gemsSettings.gemsCleared >= 3, "score and stats stored")

-- Four in a row makes a line gem on the swapped cell
gems = Gems.NewGame()
board = StuckBoard(gems)
SetGem(board, 4, 1, 6)
SetGem(board, 4, 2, 6)
SetGem(board, 4, 4, 6)
SetGem(board, 5, 3, 6)
Gems.Swap(GemIndex(5, 3), GemIndex(4, 3))
step = Gems.ResolveStep()
Check(#step.cleared == 3 and #step.created == 1 and step.created[1].special == "row" and step.created[1].index == GemIndex(4, 3), "four in a row makes a row gem")
Check(board[GemIndex(4, 3)].special == "row" and board[GemIndex(4, 3)].color == 6, "the row gem keeps its color")
Check(step.points == 3 * Gems.GEM_POINTS + Gems.CREATE_BONUS.row, "creating a special scores a bonus")

-- L shape makes a bomb
gems = Gems.NewGame()
board = StuckBoard(gems)
SetGem(board, 4, 1, 6)
SetGem(board, 4, 2, 6)
SetGem(board, 5, 3, 6)
SetGem(board, 6, 3, 6)
SetGem(board, 4, 4, 6)
Gems.Swap(GemIndex(4, 4), GemIndex(4, 3))
step = Gems.ResolveStep()
Check(#step.created == 1 and step.created[1].special == "bomb" and #step.cleared == 4, "L shape makes a bomb")

-- Five in a row makes a prism
gems = Gems.NewGame()
board = StuckBoard(gems)
SetGem(board, 4, 1, 6)
SetGem(board, 4, 2, 6)
SetGem(board, 4, 4, 6)
SetGem(board, 4, 5, 6)
SetGem(board, 5, 3, 6)
Gems.Swap(GemIndex(5, 3), GemIndex(4, 3))
step = Gems.ResolveStep()
Check(#step.created == 1 and step.created[1].special == "prism" and board[GemIndex(4, 3)].color == 0, "five in a row makes a prism")
Check(gemsSettings.prismsCreated == 1, "prism counted")

-- A matched row gem clears its whole row
gems = Gems.NewGame()
board = StuckBoard(gems)
SetGem(board, 4, 1, 6, "row")
SetGem(board, 4, 2, 6)
SetGem(board, 5, 3, 6)
Gems.Swap(GemIndex(5, 3), GemIndex(4, 3))
step = Gems.ResolveStep()
Check(#step.cleared == 8 and step.blasts[1].kind == "row", "a row gem clears its row")
local orderedByDistance = false
for _, cleared in ipairs(step.cleared) do
	if cleared.index == GemIndex(4, 8) then
		orderedByDistance = cleared.order > 1
	end
end
Check(orderedByDistance, "far cells of a blast clear later")

-- A column gem hit by a bomb fires too
gems = Gems.NewGame()
board = StuckBoard(gems)
SetGem(board, 4, 1, 6, "bomb")
SetGem(board, 4, 2, 6)
SetGem(board, 5, 3, 6)
SetGem(board, 3, 2, 1, "column")
Gems.Swap(GemIndex(5, 3), GemIndex(4, 3))
step = Gems.ResolveStep()
local kinds = {}
for _, blast in ipairs(step.blasts) do
	kinds[blast.kind] = blast.wave
end
Check(kinds.bomb == 1 and kinds.column == 2, "specials chain")
local clearedSet = {}
for _, cleared in ipairs(step.cleared) do
	clearedSet[cleared.index] = true
end
Check(clearedSet[GemIndex(8, 2)] and clearedSet[GemIndex(1, 2)] and clearedSet[GemIndex(5, 1)], "the chained column clears top to bottom")

-- Prism with a plain gem clears that color
gems = Gems.NewGame()
board = StuckBoard(gems)
SetGem(board, 4, 4, 0, "prism")
local partnerColor = board[GemIndex(4, 5)].color
local colorCount = CountColor(board, partnerColor)
Check(Gems.Swap(GemIndex(4, 4), GemIndex(4, 5)) == "valid", "a prism swaps with anything")
step = Gems.ResolveStep()
Check(#step.cleared == colorCount + 1 and step.blasts[1].kind == "prism", "prism clears every gem of the color")

-- Two prisms clear the board
gems = Gems.NewGame()
board = StuckBoard(gems)
SetGem(board, 4, 4, 0, "prism")
SetGem(board, 4, 5, 0, "prism")
Gems.Swap(GemIndex(4, 4), GemIndex(4, 5))
step = Gems.ResolveStep()
Check(#step.cleared == 64 and IsFull(gems.board), "two prisms clear the board")

-- Prism with a line gem turns the color into line gems
gems = Gems.NewGame()
board = StuckBoard(gems)
SetGem(board, 4, 4, 0, "prism")
SetGem(board, 4, 5, board[GemIndex(4, 5)].color, "column")
partnerColor = board[GemIndex(4, 5)].color
colorCount = CountColor(board, partnerColor)
Gems.Swap(GemIndex(4, 4), GemIndex(4, 5))
step = Gems.ResolveStep()
Check(#step.converted == colorCount - 1, "prism converts the color")
local lineBlasts = 0
for _, blast in ipairs(step.blasts) do
	if blast.kind == "row" or blast.kind == "column" then
		lineBlasts = lineBlasts + 1
	end
end
Check(lineBlasts == colorCount - 1 and IsFull(gems.board), "converted gems fire")

-- Two line gems make a cross, two bombs a big blast
gems = Gems.NewGame()
board = StuckBoard(gems)
SetGem(board, 4, 4, 1, "row")
SetGem(board, 4, 5, 2, "column")
Gems.Swap(GemIndex(4, 4), GemIndex(4, 5))
step = Gems.ResolveStep()
Check(#step.cleared == 15, "two line gems clear a row and a column")

gems = Gems.NewGame()
board = StuckBoard(gems)
SetGem(board, 4, 4, 1, "bomb")
SetGem(board, 4, 5, 2, "bomb")
Gems.Swap(GemIndex(4, 4), GemIndex(4, 5))
step = Gems.ResolveStep()
Check(#step.cleared == 25 and step.blasts[1].kind == "bigBomb", "two bombs clear five by five")

gems = Gems.NewGame()
board = StuckBoard(gems)
SetGem(board, 4, 4, 1, "bomb")
SetGem(board, 4, 5, 2, "row")
Gems.Swap(GemIndex(4, 4), GemIndex(4, 5))
step = Gems.ResolveStep()
Check(#step.cleared == 3 * 8 + 3 * 8 - 9 and step.blasts[1].kind == "cross", "bomb and line gem clear three rows and columns")

-- Reaching the goal levels up with a bonus for the moves left
gems = Gems.NewGame()
board = StuckBoard(gems)
SetGem(board, 4, 1, 6)
SetGem(board, 4, 2, 6)
SetGem(board, 5, 3, 6)
gems.levelScore = gems.target - 10
local movesBefore = gems.moves
Gems.Swap(GemIndex(5, 3), GemIndex(4, 3))
local levelStep = FirstOfKind(ResolveSteps(), "level")
Check(levelStep and levelStep.level == 2 and levelStep.bonus == (movesBefore - 1) * Gems.MOVE_BONUS, "goal reached levels up")
Check(gems.level == 2 and gems.levelScore == 0 and gems.moves == Gems.GetMoves(2) and gemsSettings.bestLevel == 2, "next level set up")

-- Running out of moves ends the game
gems = Gems.NewGame()
board = StuckBoard(gems)
SetGem(board, 4, 1, 6)
SetGem(board, 4, 2, 6)
SetGem(board, 5, 3, 6)
gems.moves = 1
Gems.Swap(GemIndex(5, 3), GemIndex(4, 3))
Check(FirstOfKind(ResolveSteps(), "lost") and gems.state == "lost", "no moves left loses")
Check(Gems.Swap(1, 2) == false, "no swaps after the game")

-- A stuck board is shuffled
gems = Gems.NewGame()
board = StuckBoard(gems)
local ids = {}
for index = 1, 64 do
	ids[board[index].id] = true
end
gems.busy = true
step = Gems.ResolveStep()
Check(step.kind == "shuffle" and #step.moves == 64, "stuck board shuffles")
local sameGems = true
for index = 1, 64 do
	sameGems = sameGems and ids[gems.board[index].id] == true
end
Check(sameGems and Gems.FindMove(gems.board) and not Gems.HasAnyMatch(gems.board), "shuffle keeps the gems and makes a move possible")
Check(Gems.ResolveStep() == nil, "shuffle ends the move")

-- Random play keeps the board consistent
gems = Gems.NewGame()
local consistent = true
for _ = 1, 400 do
	if gems.state == "lost" then
		gems = Gems.NewGame()
	end
	local first, second = Gems.FindMove()
	consistent = consistent and first ~= nil and Gems.Swap(first, second) == "valid"
	Gems.ResolveAll()
	local seen = {}
	for index = 1, 64 do
		local gem = gems.board[index]
		consistent = consistent and gem ~= nil and not seen[gem.id]
		if gem then
			seen[gem.id] = true
		end
	end
	consistent = consistent and not gems.busy and (gems.state == "lost" or (not Gems.HasAnyMatch(gems.board) and Gems.FindMove() ~= nil))
end
Check(consistent, "random play keeps a full, calm and playable board")

-- The running game is saved and comes back after a reload
local function DeepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, entry in pairs(value) do
		copy[key] = DeepCopy(entry)
	end
	return copy
end

gems = Gems.NewGame()
Check(gemsSettings.game == gems, "a new game is stored in the saved variables")
local first, second = Gems.FindMove()
Gems.Swap(first, second)
Gems.ResolveAll()
local savedScore, savedMoves, savedId = gems.score, gems.moves, gems.board[1].id
gemsSettings.game = DeepCopy(gems)
Gems.Load()
Check(Gems.game ~= gems and Gems.game.score == savedScore and Gems.game.moves == savedMoves and Gems.game.board[1].id == savedId, "reload restores the game")
Check(Gems.game.state == "playing" and Gems.FindMove() ~= nil, "restored game is playable")

-- A logout in the middle of a move finishes it on load
gems = Gems.NewGame()
board = StuckBoard(gems)
SetGem(board, 4, 1, 6)
SetGem(board, 4, 2, 6)
SetGem(board, 5, 3, 6)
Gems.Swap(GemIndex(5, 3), GemIndex(4, 3))
gemsSettings.game = DeepCopy(gems)
Gems.Load()
Check(not Gems.game.busy and #Gems.game.queue == 0 and IsFull(Gems.game.board) and Gems.game.score >= 60, "a saved half move is finished")
Check(not Gems.HasAnyMatch(Gems.game.board) and Gems.FindMove() ~= nil, "the finished move leaves a playable board")

-- A lost game stays lost
gems = Gems.NewGame()
gems.state = "lost"
gemsSettings.game = DeepCopy(gems)
Gems.Load()
Check(Gems.game.state == "lost", "a lost game stays lost after a reload")

-- Broken saves start a new game
for _, breakSave in ipairs({
	function(save) save.board[10] = nil end,
	function(save) save.board[3].color = 9 end,
	function(save) save.board[3].special = "laser" end,
	function(save) save.level = "two" end,
	function(save) save.state = "paused" end,
	function(save) save.queue = nil end,
}) do
	gems = Gems.NewGame()
	gems.score = 777
	local save = DeepCopy(gems)
	breakSave(save)
	gemsSettings.game = save
	Gems.Load()
	Check(Gems.game.score == 0 and Gems.game.state == "ready" and gemsSettings.game == Gems.game, "a broken save starts a new game")
end
gemsSettings.game = nil
Gems.Load()
Check(Gems.game and gemsSettings.game == Gems.game, "no save starts a new game")

do
---------------------------------------------------------------------------
-- Yahtzee save and restore
---------------------------------------------------------------------------

local function YahtzeeDeepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, inner in pairs(value) do
		copy[key] = YahtzeeDeepCopy(inner)
	end
	return copy
end

local yahtzeeSaveSettings = PTT.database.yahtzee

local function YahtzeeReload(save)
	yahtzeeSaveSettings.game = YahtzeeDeepCopy(save)
	PTT.Yahtzee.Load()
	return PTT.Yahtzee.game
end

local function YahtzeeCounters()
	return yahtzeeSaveSettings.played .. "/" .. yahtzeeSaveSettings.completed .. "/" .. yahtzeeSaveSettings.highScore
		.. "/" .. yahtzeeSaveSettings.yahtzees .. "/" .. yahtzeeSaveSettings.bonuses
end

local function YahtzeeIsFresh(game)
	return game.state == "ready" and game.turn == 1 and game.rollsLeft == PTT.Yahtzee.MAX_ROLLS
		and next(game.scores) == nil and next(game.dice) == nil and yahtzeeSaveSettings.game == game
end

-- Mid-turn round trip
local yahtzeeRunning = PTT.Yahtzee.NewGame()
Check(yahtzeeSaveSettings.game == yahtzeeRunning, "yahtzee new game is stored in the saved variables")
PTT.Yahtzee.Roll()
yahtzeeRunning.dice = { 2, 2, 2, 4, 5 }
PTT.Yahtzee.Choose("twos")
PTT.Yahtzee.Roll()
yahtzeeRunning.dice = { 6, 6, 3, 1, 6 }
PTT.Yahtzee.ToggleHold(1)
PTT.Yahtzee.ToggleHold(5)
local yahtzeeTotalBefore = PTT.Yahtzee.GetTotal()
local yahtzeeCountersBefore = YahtzeeCounters()
local yahtzeeRestored = YahtzeeReload(yahtzeeRunning)
Check(yahtzeeRestored.state == "playing" and yahtzeeRestored.turn == 2 and yahtzeeRestored.rollsLeft == 2, "yahtzee reload keeps state, turn and rolls left")
Check(table.concat(yahtzeeRestored.dice, ",") == "6,6,3,1,6", "yahtzee reload keeps the dice")
Check(yahtzeeRestored.held[1] and yahtzeeRestored.held[5] and not yahtzeeRestored.held[2], "yahtzee reload keeps held dice")
Check(yahtzeeRestored.scores.twos == 6 and PTT.Yahtzee.GetTotal() == yahtzeeTotalBefore, "yahtzee reload keeps the score sheet")
Check(YahtzeeCounters() == yahtzeeCountersBefore, "yahtzee reload changes no counters")
Check(PTT.Yahtzee.ToggleHold(2) and PTT.Yahtzee.Roll() and yahtzeeRestored.rollsLeft == 1, "yahtzee restored game keeps playing")
Check(yahtzeeSaveSettings.played == tonumber(yahtzeeCountersBefore:match("^(%d+)")), "yahtzee rolling a restored game does not count it again")

-- Finished game stays over
PTT.Yahtzee.NewGame()
for _, category in ipairs(PTT.Yahtzee.categories) do
	PTT.Yahtzee.Roll()
	PTT.Yahtzee.game.dice = { 3, 3, 3, 3, 3 }
	PTT.Yahtzee.Choose(category.id)
end
local yahtzeeFinished = PTT.Yahtzee.game
Check(yahtzeeFinished.state == "over", "yahtzee test game finished")
yahtzeeCountersBefore = YahtzeeCounters()
local yahtzeeOver = YahtzeeReload(yahtzeeFinished)
Check(yahtzeeOver.state == "over" and yahtzeeOver.total == yahtzeeFinished.total, "yahtzee finished game stays over after reload")
Check(YahtzeeCounters() == yahtzeeCountersBefore, "yahtzee reloading a finished game awards nothing")
Check(not PTT.Yahtzee.Roll() and not PTT.Yahtzee.Choose("chance"), "yahtzee restored finished game takes no input")

-- Broken saves fall back to a new game
local yahtzeeValid = { dice = { 1, 2, 3, 4, 5 }, held = { [2] = true }, scores = { ones = 3 }, rollsLeft = 1, turn = 2, state = "playing" }
Check(YahtzeeReload(yahtzeeValid).state == "playing", "yahtzee valid hand-made save is accepted")
local yahtzeeBroken = {
	{ name = "not a table", save = "game" },
	{ name = "missing dice", mutate = function(save) save.dice = nil end },
	{ name = "die out of range", mutate = function(save) save.dice[3] = 7 end },
	{ name = "fractional die", mutate = function(save) save.dice[3] = 2.5 end },
	{ name = "too few dice", mutate = function(save) save.dice[5] = nil end },
	{ name = "dice before the first throw", mutate = function(save) save.rollsLeft = 3 end },
	{ name = "held not boolean", mutate = function(save) save.held[2] = 1 end },
	{ name = "held out of range", mutate = function(save) save.held[9] = true end },
	{ name = "rolls left too high", mutate = function(save) save.rollsLeft = 4 end },
	{ name = "rolls left negative", mutate = function(save) save.rollsLeft = -1 end },
	{ name = "unknown category", mutate = function(save) save.scores.bogus = 5 end },
	{ name = "fractional score", mutate = function(save) save.scores.ones = 1.5 end },
	{ name = "string score", mutate = function(save) save.scores.ones = "3" end },
	{ name = "turn does not match sheet", mutate = function(save) save.turn = 5 end },
	{ name = "unknown state", mutate = function(save) save.state = "paused" end },
	{ name = "over with free rows", mutate = function(save) save.state = "over" end },
	{ name = "ready after scoring", mutate = function(save) save.state = "ready" end },
}
for _, broken in ipairs(yahtzeeBroken) do
	local save = broken.save or YahtzeeDeepCopy(yahtzeeValid)
	if broken.mutate then
		broken.mutate(save)
	end
	yahtzeeCountersBefore = YahtzeeCounters()
	local loaded, game = pcall(YahtzeeReload, save)
	Check(loaded and YahtzeeIsFresh(game), "yahtzee broken save falls back to a new game: " .. broken.name)
	Check(YahtzeeCounters() == yahtzeeCountersBefore, "yahtzee broken save changes no counters: " .. broken.name)
end

-- No save
yahtzeeSaveSettings.game = nil
PTT.Yahtzee.Load()
Check(YahtzeeIsFresh(PTT.Yahtzee.game), "yahtzee no save starts a new game")
end

do
---------------------------------------------------------------------------
-- Memory and Minesweeper saves
---------------------------------------------------------------------------

local function MemoryMinesDeepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, entry in pairs(value) do
		copy[MemoryMinesDeepCopy(key)] = MemoryMinesDeepCopy(entry)
	end
	return copy
end

local memorySaveSettings = PTT.database.memory
local minesSaveSettings = PTT.database.minesweeper

-- Memory: the running game is stored and survives a reload
local memorySaveGame = PTT.Memory.NewGame("medium")
Check(memorySaveSettings.game == memorySaveGame, "memory: new game is stored in the saved variables")

local function MemoryMinesFindPair(game, skipMatched)
	for first = 1, #game.symbols do
		for second = first + 1, #game.symbols do
			if game.symbols[first] == game.symbols[second] and not (skipMatched and (game.matched[first] or game.matched[second])) then
				return first, second
			end
		end
	end
end
local function MemoryMinesFindMismatch(game)
	for first = 1, #game.symbols do
		for second = first + 1, #game.symbols do
			if game.symbols[first] ~= game.symbols[second] and not game.matched[first] and not game.matched[second] then
				return first, second
			end
		end
	end
end

local memoryPairFirst, memoryPairSecond = MemoryMinesFindPair(memorySaveGame, true)
PTT.Memory.Flip(memoryPairFirst)
PTT.Memory.Flip(memoryPairSecond)
local memoryWrongFirst, memoryWrongSecond = MemoryMinesFindMismatch(memorySaveGame)
PTT.Memory.Flip(memoryWrongFirst)
PTT.Memory.Flip(memoryWrongSecond)
PTT.Memory.Tick(5)
PTT.Memory.Flip(memoryWrongFirst)
PTT.Memory.Flip(memoryWrongSecond)
Check(memorySaveGame.pending ~= nil, "memory: a wrong pair is showing before the reload")

local memoryPlayed, memoryWon = memorySaveSettings.played, memorySaveSettings.won
memorySaveSettings.game = MemoryMinesDeepCopy(memorySaveGame)
PTT.Memory.Load()
local memoryLoaded = PTT.Memory.game
Check(memoryLoaded ~= memorySaveGame and memoryLoaded == memorySaveSettings.game, "memory: load uses the saved game")
Check(memoryLoaded.difficulty == PTT.Memory.GetDifficulty("medium"), "memory: difficulty is the canonical table again")
Check(memoryLoaded.matched[memoryPairFirst] and memoryLoaded.matched[memoryPairSecond] and memoryLoaded.pairsFound == 1, "memory: matched cards are restored")
Check(memoryLoaded.moves == 3 and memoryLoaded.mismatches == 2 and memoryLoaded.state == "playing", "memory: moves and state are restored")
Check(memoryLoaded.elapsed == 5 and memoryLoaded.columns == 8, "memory: elapsed time and columns are restored")
Check(not memoryLoaded.pending and not memoryLoaded.faceUp[memoryWrongFirst] and not memoryLoaded.faceUp[memoryWrongSecond], "memory: a pending wrong pair is hidden on load")
for index = 1, #memorySaveGame.symbols do
	Check(memoryLoaded.symbols[index] == memorySaveGame.symbols[index], "memory: symbol " .. index .. " is restored")
end
Check(memorySaveSettings.played == memoryPlayed and memorySaveSettings.won == memoryWon, "memory: load does not count the game again")
PTT.Memory.Tick(2)
Check(memoryLoaded.elapsed == 7, "memory: time continues from the saved value")

-- A half picked first card stays up
local memoryHalfFirst = MemoryMinesFindPair(memoryLoaded, true)
PTT.Memory.Flip(memoryHalfFirst)
memorySaveSettings.game = MemoryMinesDeepCopy(memoryLoaded)
PTT.Memory.Load()
Check(PTT.Memory.game.firstPick == memoryHalfFirst and PTT.Memory.game.faceUp[memoryHalfFirst], "memory: a half picked card stays turned")

-- A won game stays won and is not counted again
local memoryWonGame = PTT.Memory.NewGame("easy")
while memoryWonGame.state ~= "won" do
	local first, second = MemoryMinesFindPair(memoryWonGame, true)
	PTT.Memory.Flip(first)
	PTT.Memory.Flip(second)
end
memoryPlayed, memoryWon = memorySaveSettings.played, memorySaveSettings.won
local memoryPerfect = memorySaveSettings.perfectWins
memorySaveSettings.game = MemoryMinesDeepCopy(memoryWonGame)
PTT.Memory.Load()
Check(PTT.Memory.game.state == "won" and PTT.Memory.game.pairsFound == 9, "memory: a won game stays won")
Check(memorySaveSettings.played == memoryPlayed and memorySaveSettings.won == memoryWon and memorySaveSettings.perfectWins == memoryPerfect, "memory: loading a won game does not award it again")
Check(not PTT.Memory.Flip(1), "memory: a loaded won game takes no input")

-- Broken saves fall back to a new game
local function MemoryBrokenSave(label, change)
	local broken = MemoryMinesDeepCopy(memoryLoaded)
	broken = change(broken) or broken
	memorySaveSettings.game = broken
	local ok = pcall(PTT.Memory.Load)
	local game = PTT.Memory.game
	Check(ok and game ~= broken and game.state == "ready" and game.moves == 0 and memorySaveSettings.game == game, "memory: broken save (" .. label .. ") starts a new game")
end
MemoryBrokenSave("not a table", function() return "broken" end)
MemoryBrokenSave("unknown difficulty", function(save) save.difficulty = { id = "nightmare" } end)
MemoryBrokenSave("difficulty as string", function(save) save.difficulty = "medium" end)
MemoryBrokenSave("symbol not a string", function(save) save.symbols[1] = 5 end)
MemoryBrokenSave("missing symbol", function(save) save.symbols[#save.symbols] = nil end)
MemoryBrokenSave("symbol three times", function(save) save.symbols[1] = save.symbols[2] == save.symbols[1] and save.symbols[3] or save.symbols[2] end)
MemoryBrokenSave("unknown state", function(save) save.state = "paused" end)
MemoryBrokenSave("fractional moves", function(save) save.moves = 1.5 end)
MemoryBrokenSave("matched without pair", function(save) save.matched[memoryWrongFirst] = true end)
MemoryBrokenSave("card index out of range", function(save) save.faceUp[999] = true end)
MemoryBrokenSave("won with pairs missing", function(save) save.state = "won" end)
MemoryBrokenSave("broken pending", function(save) save.pending = { 0, "x" } end)
MemoryBrokenSave("missing elapsed", function(save) save.elapsed = nil end)
memorySaveSettings.game = nil
PTT.Memory.Load()
Check(PTT.Memory.game and PTT.Memory.game.state == "ready" and memorySaveSettings.game == PTT.Memory.game, "memory: no save starts a new game")

-- Minesweeper: an untouched board stays without mines
local minesReady = PTT.Minesweeper.NewGame("dustwallow")
Check(minesSaveSettings.game == minesReady, "minesweeper: new game is stored in the saved variables")
PTT.Minesweeper.ToggleFlag(5)
minesSaveSettings.game = MemoryMinesDeepCopy(minesReady)
PTT.Minesweeper.Load()
local minesLoaded = PTT.Minesweeper.game
Check(minesLoaded.state == "ready" and next(minesLoaded.mine) == nil and minesLoaded.flagged[5] and minesLoaded.flagCount == 1, "minesweeper: a ready board loads without mines and keeps its banner")
Check(minesLoaded.difficulty == PTT.Minesweeper.GetDifficulty("dustwallow"), "minesweeper: difficulty is the canonical table again")
local minesPlayed = minesSaveSettings.played
Check(PTT.Minesweeper.Reveal(144) and minesLoaded.state == "playing" and not minesLoaded.mine[144], "minesweeper: the first click after a load places the mines")
Check(minesSaveSettings.played == minesPlayed + 1, "minesweeper: the first click after a load counts the game once")

-- A running game round trips
local minesFlagIndex
for index = 1, minesLoaded.width * minesLoaded.height do
	if minesLoaded.mine[index] and not minesLoaded.flagged[index] then
		minesFlagIndex = index
		break
	end
end
PTT.Minesweeper.ToggleFlag(minesFlagIndex)
PTT.Minesweeper.Tick(42.5)
minesPlayed = minesSaveSettings.played
local minesWon, minesStreak = minesSaveSettings.won, minesSaveSettings.streak
minesSaveSettings.game = MemoryMinesDeepCopy(minesLoaded)
PTT.Minesweeper.Load()
local minesRestored = PTT.Minesweeper.game
Check(minesRestored ~= minesLoaded and minesRestored.state == "playing" and minesRestored.elapsed == 42.5, "minesweeper: state and elapsed time are restored")
Check(minesRestored.flagged[minesFlagIndex] and minesRestored.flagCount == minesLoaded.flagCount and minesRestored.usedFlag, "minesweeper: banners are restored")
Check(minesRestored.revealedCount == minesLoaded.revealedCount, "minesweeper: revealed count is restored")
local minesSame = true
for index = 1, minesLoaded.width * minesLoaded.height do
	minesSame = minesSame and minesRestored.revealed[index] == minesLoaded.revealed[index] and minesRestored.mine[index] == minesLoaded.mine[index]
		and minesRestored.adjacent[index] == minesLoaded.adjacent[index]
end
Check(minesSame, "minesweeper: revealed cells, mines and numbers are restored")
Check(minesSaveSettings.played == minesPlayed and minesSaveSettings.won == minesWon and minesSaveSettings.streak == minesStreak, "minesweeper: load does not count the game again")
PTT.Minesweeper.Tick(1)
Check(minesRestored.elapsed == 43.5, "minesweeper: time continues from the saved value")

-- Numbers are rebuilt from the mines
local minesTampered = MemoryMinesDeepCopy(minesRestored)
minesTampered.adjacent = {}
minesSaveSettings.game = minesTampered
PTT.Minesweeper.Load()
Check(PTT.Minesweeper.game == minesTampered and PTT.Minesweeper.game.adjacent[1] == minesRestored.adjacent[1], "minesweeper: numbers are rebuilt on load")

-- Won and lost games stay that way
local minesWonGame = PTT.Minesweeper.NewGame("elwynn")
PTT.Minesweeper.Reveal(41)
for index = 1, minesWonGame.width * minesWonGame.height do
	if not minesWonGame.mine[index] then
		PTT.Minesweeper.Reveal(index)
	end
end
Check(minesWonGame.state == "won", "minesweeper: test game is won")
minesWon, minesStreak = minesSaveSettings.won, minesSaveSettings.streak
local minesFlagless = minesSaveSettings.flaglessWins
minesSaveSettings.game = MemoryMinesDeepCopy(minesWonGame)
PTT.Minesweeper.Load()
Check(PTT.Minesweeper.game.state == "won" and not PTT.Minesweeper.Reveal(1), "minesweeper: a won game stays won")
Check(minesSaveSettings.won == minesWon and minesSaveSettings.streak == minesStreak and minesSaveSettings.flaglessWins == minesFlagless, "minesweeper: loading a won game does not award it again")

local minesLostGame = PTT.Minesweeper.NewGame("elwynn")
PTT.Minesweeper.Reveal(41)
local minesHit
for index = 1, minesLostGame.width * minesLostGame.height do
	if minesLostGame.mine[index] then
		minesHit = index
		break
	end
end
PTT.Minesweeper.Reveal(minesHit)
minesSaveSettings.game = MemoryMinesDeepCopy(minesLostGame)
PTT.Minesweeper.Load()
Check(PTT.Minesweeper.game.state == "lost" and PTT.Minesweeper.game.hitIndex == minesHit and not PTT.Minesweeper.ToggleFlag(1), "minesweeper: a lost game stays lost")

-- Broken saves fall back to a new game
local function MinesBrokenSave(label, change)
	local broken = MemoryMinesDeepCopy(minesRestored)
	broken = change(broken) or broken
	minesSaveSettings.game = broken
	local ok = pcall(PTT.Minesweeper.Load)
	local game = PTT.Minesweeper.game
	Check(ok and game ~= broken and game.state == "ready" and next(game.mine) == nil and minesSaveSettings.game == game, "minesweeper: broken save (" .. label .. ") starts a new game")
end
MinesBrokenSave("not a table", function() return 42 end)
MinesBrokenSave("unknown zone", function(save) save.difficulty = { id = "nowhere" } end)
MinesBrokenSave("size does not match the zone", function(save) save.width = 20 end)
MinesBrokenSave("unknown state", function(save) save.state = "paused" end)
MinesBrokenSave("mines on a ready board", function(save) save.state = "ready" end)
MinesBrokenSave("mine missing", function(save) save.mine[next(save.mine)] = nil end)
MinesBrokenSave("revealed mine", function(save) local mine = next(save.mine); save.revealed[mine] = true; save.revealedCount = save.revealedCount + 1 end)
MinesBrokenSave("revealed count off", function(save) save.revealedCount = save.revealedCount + 1 end)
MinesBrokenSave("cell out of range", function(save) save.flagged[0] = true; save.flagCount = save.flagCount + 1 end)
MinesBrokenSave("won too early", function(save) save.state = "won" end)
MinesBrokenSave("lost without a hit mine", function(save) save.state = "lost" end)
MinesBrokenSave("elapsed not a number", function(save) save.elapsed = "soon" end)
MinesBrokenSave("missing flags table", function(save) save.flagged = nil end)
minesSaveSettings.game = nil
PTT.Minesweeper.Load()
Check(PTT.Minesweeper.game and PTT.Minesweeper.game.state == "ready" and minesSaveSettings.game == PTT.Minesweeper.game, "minesweeper: no save starts a new game")
end

do
---------------------------------------------------------------------------
-- Breakout and Spell Orbs saves
---------------------------------------------------------------------------

do
	local function BreakoutBubblesDeepCopy(value)
		if type(value) ~= "table" then
			return value
		end
		local copy = {}
		for key, entry in pairs(value) do
			copy[key] = BreakoutBubblesDeepCopy(entry)
		end
		return copy
	end

	local Breakout, Bubbles = PTT.Breakout, PTT.Bubbles
	local breakoutSettings, bubblesSaveSettings = PTT.database.breakout, PTT.database.bubbles
	Breakout.random = function() return 0.5 end
	Bubbles.random = function() return 0 end

	local function BreakoutBubblesReloadBreakout(save)
		breakoutSettings.game = save
		Breakout.Load()
		return Breakout.game
	end

	local function BreakoutBubblesReloadBubbles(save)
		bubblesSaveSettings.game = save
		Bubbles.Load()
		return Bubbles.game
	end

	-- Breakout: a ready game comes back unchanged
	Breakout.NewGame()
	local breakout = Breakout.game
	Check(breakoutSettings.game == breakout, "breakout new game is stored in the saved variables")
	breakout.score, breakout.lives = 120, 2
	breakout.bricks[3].health = 0
	breakout.bricks[5].health = 0
	local loaded = BreakoutBubblesReloadBreakout(BreakoutBubblesDeepCopy(breakout))
	Check(loaded ~= breakout and loaded == breakoutSettings.game and loaded.state == "ready", "breakout save is restored")
	Check(loaded.score == 120 and loaded.lives == 2 and loaded.level == 1, "breakout score, lives and level restored")
	Check(loaded.aliveBricks == #loaded.bricks - 2 and loaded.destroyed == 2 and loaded.bricks[3].health == 0 and loaded.bricks[4].health > 0, "breakout bricks restored")

	-- Breakout: a running game comes back waiting on the paddle
	Breakout.NewGame()
	breakout = Breakout.game
	Breakout.StartLevel(2)
	Breakout.MovePaddle(240)
	local playedBefore = breakoutSettings.played
	Breakout.Launch()
	Breakout.Update(0.05)
	breakout.items = { { x = 100, y = 100, kind = "shield" } }
	breakout.rageTimers = { 5 }
	breakout.wideTimers = { 7, 3 }
	breakout.balls[2] = { x = 50, y = 50, velocityX = 100, velocityY = -100 }
	breakout.bricks[1].health = 1
	breakout.score = 340
	breakout.effects = { "wall" }
	local playedAfterLaunch = breakoutSettings.played
	Check(playedAfterLaunch == playedBefore + 1, "breakout launch counts the game")
	loaded = BreakoutBubblesReloadBreakout(BreakoutBubblesDeepCopy(breakout))
	Check(loaded.state == "ready" and #loaded.balls == 1 and loaded.balls[1].velocityX == 0 and loaded.balls[1].velocityY == 0, "breakout running save comes back ready")
	Check(loaded.balls[1].x == loaded.paddleX and loaded.balls[1].y == Breakout.PADDLE_TOP - Breakout.BALL_RADIUS, "breakout ball waits on the paddle")
	Check(#loaded.items == 0 and #loaded.rageTimers == 0 and #loaded.wideTimers == 0 and #loaded.effects == 0, "breakout transient things are dropped")
	Check(loaded.level == 2 and loaded.score == 340 and loaded.lives == 3 and loaded.bricks[1].health == 1 and loaded.counted, "breakout progress kept")
	Check(Breakout.GetPaddleWidth() == Breakout.PADDLE_WIDTH, "breakout paddle back to normal width")
	Check(breakoutSettings.played == playedAfterLaunch, "breakout load does not count a game")
	Check(Breakout.Launch() and loaded.state == "playing" and breakoutSettings.played == playedAfterLaunch, "breakout relaunch after reload is not counted again")

	-- Breakout: finished games stay finished
	Breakout.NewGame()
	breakout = Breakout.game
	breakout.state, breakout.lives = "lost", 0
	loaded = BreakoutBubblesReloadBreakout(BreakoutBubblesDeepCopy(breakout))
	Check(loaded.state == "lost" and loaded.lives == 0 and #loaded.balls == 0, "breakout lost game stays lost")
	Breakout.NewGame()
	breakout = Breakout.game
	Breakout.StartLevel(#Breakout.levels)
	for _, brick in ipairs(breakout.bricks) do
		brick.health = 0
	end
	breakout.state = "won"
	loaded = BreakoutBubblesReloadBreakout(BreakoutBubblesDeepCopy(breakout))
	Check(loaded.state == "won" and loaded.aliveBricks == 0 and loaded.level == #Breakout.levels, "breakout won game stays won")

	-- Breakout: broken saves start a new game
	for _, breakSave in ipairs({
		function(save) save.level = 99 end,
		function(save) save.level = "two" end,
		function(save) save.state = "paused" end,
		function(save) save.lives = 0 end,
		function(save) save.lives = 1.5 end,
		function(save) save.score = -5 end,
		function(save) save.paddleX = 0 / 0 end,
		function(save) save.counted = nil end,
		function(save) save.bricks = nil end,
		function(save) save.bricks[4] = nil end,
		function(save) save.bricks[4].health = 99 end,
		function(save) save.bricks[4] = "brick" end,
		function(save) for _, brick in ipairs(save.bricks) do brick.health = 0 end end,
	}) do
		Breakout.NewGame()
		Breakout.game.score = 777
		local save = BreakoutBubblesDeepCopy(Breakout.game)
		breakSave(save)
		local played = breakoutSettings.played
		loaded = BreakoutBubblesReloadBreakout(save)
		Check(loaded.score == 0 and loaded.state == "ready" and loaded.level == 1 and breakoutSettings.game == loaded, "breakout broken save starts a new game")
		Check(breakoutSettings.played == played, "breakout fallback does not count a game")
	end
	loaded = BreakoutBubblesReloadBreakout(nil)
	Check(loaded and loaded.state == "ready" and breakoutSettings.game == loaded, "breakout no save starts a new game")
	loaded = BreakoutBubblesReloadBreakout("garbage")
	Check(type(loaded) == "table" and loaded.state == "ready", "breakout non-table save starts a new game")

	-- Spell Orbs: a ready game comes back unchanged
	Bubbles.NewGame()
	local orbs = Bubbles.game
	Check(bubblesSaveSettings.game == orbs, "orbs new game is stored in the saved variables")
	orbs.score, orbs.misses, orbs.angle = 90, 2, 0.3
	orbs.grid[2][3] = 4
	local loadedOrbs = BreakoutBubblesReloadBubbles(BreakoutBubblesDeepCopy(orbs))
	Check(loadedOrbs ~= orbs and loadedOrbs == bubblesSaveSettings.game and loadedOrbs.state == "ready", "orbs save is restored")
	Check(loadedOrbs.score == 90 and loadedOrbs.misses == 2 and loadedOrbs.angle == 0.3 and loadedOrbs.current == orbs.current and loadedOrbs.next == orbs.next, "orbs score, misses, aim and ammo restored")
	Check(Bubbles.GetCell(2, 3) == 4 and Bubbles.GetCell(1, 1) == orbs.grid[1][1] and loadedOrbs.parity == orbs.parity, "orbs grid restored")

	-- Spell Orbs: a shot in flight goes back to the shooter
	Bubbles.NewGame()
	orbs = Bubbles.game
	local orbsPlayed = bubblesSaveSettings.played
	Bubbles.Aim(0)
	Check(Bubbles.Shoot(), "orbs shot fired")
	Bubbles.Update(0.02)
	Check(orbs.shot ~= nil and orbs.current == nil, "orbs shot still in flight")
	local shotColor = orbs.shot.color
	orbs.effects = { { kind = "bounce" } }
	local revision = orbs.revision
	loadedOrbs = BreakoutBubblesReloadBubbles(BreakoutBubblesDeepCopy(orbs))
	Check(loadedOrbs.shot == nil and loadedOrbs.current == shotColor and #loadedOrbs.effects == 0, "orbs shot in flight returns as the current orb")
	Check(loadedOrbs.state == "playing" and loadedOrbs.revision == revision and loadedOrbs.misses == 0, "orbs shot discarded without landing")
	Check(not Bubbles.Update(0.05), "orbs nothing moves after a reload")
	Check(bubblesSaveSettings.played == orbsPlayed + 1, "orbs load does not count a game")
	Check(Bubbles.Shoot() and bubblesSaveSettings.played == orbsPlayed + 1, "orbs shot after reload is not counted again")

	-- Spell Orbs: a lost game stays lost
	Bubbles.NewGame()
	orbs = Bubbles.game
	orbs.state, orbs.current = "lost", nil
	orbs.grid[Bubbles.MAX_ROWS + 1][1] = 2
	loadedOrbs = BreakoutBubblesReloadBubbles(BreakoutBubblesDeepCopy(orbs))
	Check(loadedOrbs.state == "lost" and not Bubbles.Shoot(), "orbs lost game stays lost")

	-- Spell Orbs: broken saves start a new game
	for _, breakSave in ipairs({
		function(save) save.level = 0 end,
		function(save) save.state = "paused" end,
		function(save) save.score = "lots" end,
		function(save) save.parity = 2 end,
		function(save) save.misses = Bubbles.MISSES_PER_ROW end,
		function(save) save.counted = nil end,
		function(save) save.next = 9 end,
		function(save) save.current = nil end,
		function(save) save.current = 0 end,
		function(save) save.shot = { color = 1 } end,
		function(save) save.grid = nil end,
		function(save) save.grid[5] = nil end,
		function(save) save.grid[1][1] = 7 end,
		function(save) save.grid[2][Bubbles.COLUMNS] = 1 end,
		function(save) save.grid[1].extra = 1 end,
		function(save) save.grid[Bubbles.MAX_ROWS + 1][1] = 1 end,
		function(save) save.angle = nil end,
	}) do
		Bubbles.NewGame()
		Bubbles.game.score = 777
		local save = BreakoutBubblesDeepCopy(Bubbles.game)
		breakSave(save)
		local played = bubblesSaveSettings.played
		loadedOrbs = BreakoutBubblesReloadBubbles(save)
		Check(loadedOrbs.score == 0 and loadedOrbs.state == "ready" and loadedOrbs.level == 1 and bubblesSaveSettings.game == loadedOrbs, "orbs broken save starts a new game")
		Check(bubblesSaveSettings.played == played, "orbs fallback does not count a game")
	end
	loadedOrbs = BreakoutBubblesReloadBubbles(nil)
	Check(loadedOrbs and loadedOrbs.state == "ready" and bubblesSaveSettings.game == loadedOrbs, "orbs no save starts a new game")

	-- Aim from an edited save is clamped
	Bubbles.NewGame()
	local save = BreakoutBubblesDeepCopy(Bubbles.game)
	save.angle = 5
	loadedOrbs = BreakoutBubblesReloadBubbles(save)
	Check(loadedOrbs.angle == Bubbles.MAX_ANGLE, "orbs saved aim is clamped")
end
end

do
-- Blockfall and Snake saves; own function keeps the main chunk under the 200-local limit, the semicolon stops Lua from calling the previous line
;(function()
local function BlocksSnakeDeepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, entry in pairs(value) do
		copy[BlocksSnakeDeepCopy(key)] = BlocksSnakeDeepCopy(entry)
	end
	return copy
end

-- Simulates a reload: the saved variables come back as fresh copies.
local function BlocksSnakeReload(module, settings, game)
	settings.game = BlocksSnakeDeepCopy(game)
	module.game = nil
	module.Load()
	return module.game
end

local function BlocksSnakeSameBoard(first, second)
	for y = 1, PTT.Blocks.ROWS do
		for x = 1, PTT.Blocks.COLUMNS do
			if first[y][x] ~= second[y][x] then
				return false
			end
		end
	end
	return true
end

-- Blockfall
local blocksSaveModule = PTT.Blocks
local blocksSaveSettings = PTT.database.blocks
blocksSaveModule.random = function() return 0 end

blocksSaveSettings.game = nil
blocksSaveModule.Load()
Check(blocksSaveModule.game and blocksSaveSettings.game == blocksSaveModule.game and blocksSaveModule.game.state == "ready", "blocks: no save starts a new game")

blocksSaveModule.NewGame()
Check(blocksSaveSettings.game == blocksSaveModule.game, "blocks: a new game is stored in the settings")
local blocksSaveGame = blocksSaveModule.game
blocksSaveModule.Input("left")
blocksSaveGame.board[blocksSaveModule.ROWS][1] = "T"
blocksSaveGame.board[blocksSaveModule.ROWS][2] = "I"
blocksSaveModule.Input("right")
blocksSaveModule.Update(blocksSaveModule.START_INTERVAL)
blocksSaveGame.score, blocksSaveGame.lines, blocksSaveGame.level = 1234, 12, 2
local blocksPlayedBefore = blocksSaveSettings.played
Check(blocksSaveGame.state == "playing", "blocks: game is running before the reload")

local blocksLoaded = BlocksSnakeReload(blocksSaveModule, blocksSaveSettings, blocksSaveGame)
Check(blocksLoaded ~= blocksSaveGame and blocksLoaded == blocksSaveSettings.game, "blocks: the saved game is restored")
Check(blocksLoaded.state == "paused", "blocks: a running game comes back paused")
Check(blocksLoaded.score == 1234 and blocksLoaded.lines == 12 and blocksLoaded.level == 2 and blocksLoaded.counted == true, "blocks: score, lines and level restored")
Check(blocksLoaded.piece.kind == blocksSaveGame.piece.kind and blocksLoaded.piece.x == blocksSaveGame.piece.x
	and blocksLoaded.piece.y == blocksSaveGame.piece.y and blocksLoaded.piece.rotation == blocksSaveGame.piece.rotation, "blocks: piece restored")
Check(blocksLoaded.next == blocksSaveGame.next and #blocksLoaded.bag == #blocksSaveGame.bag, "blocks: next piece and bag restored")
Check(BlocksSnakeSameBoard(blocksLoaded.board, blocksSaveGame.board), "blocks: board restored")
Check(blocksSaveSettings.played == blocksPlayedBefore, "blocks: loading does not count a game")

-- Resuming continues the same game without counting it again.
local blocksPieceY = blocksLoaded.piece.y
Check(not blocksSaveModule.Update(5) and blocksLoaded.piece.y == blocksPieceY, "blocks: the paused piece does not fall")
Check(blocksSaveModule.Input("left") and blocksLoaded.state == "playing" and blocksSaveSettings.played == blocksPlayedBefore, "blocks: a key resumes without counting")
Check(blocksSaveModule.Update(blocksSaveModule.GetInterval()) and blocksLoaded.piece.y == blocksPieceY + 1, "blocks: the piece falls again after resuming")
Check(blocksSaveModule.HardDrop() and blocksLoaded.board[blocksSaveModule.ROWS - 1] ~= nil, "blocks: a loaded game can lock pieces")

-- A paused or ready game keeps its state.
blocksSaveModule.NewGame()
Check(BlocksSnakeReload(blocksSaveModule, blocksSaveSettings, blocksSaveModule.game).state == "ready", "blocks: ready stays ready")

-- Lost stays lost, even with the last piece overlapping the stack.
blocksSaveModule.NewGame()
blocksSaveGame = blocksSaveModule.game
blocksSaveModule.Input("left")
for y = 1, blocksSaveModule.ROWS do
	for x = 1, blocksSaveModule.COLUMNS - 1 do
		blocksSaveGame.board[y][x] = "O"
	end
end
blocksSaveModule.HardDrop()
Check(blocksSaveGame.state == "lost", "blocks: a full stack loses")
blocksPlayedBefore = blocksSaveSettings.played
blocksLoaded = BlocksSnakeReload(blocksSaveModule, blocksSaveSettings, blocksSaveGame)
Check(blocksLoaded.state == "lost" and blocksLoaded.score == blocksSaveGame.score, "blocks: lost stays lost")
Check(not blocksSaveModule.Input("left") and blocksSaveSettings.played == blocksPlayedBefore, "blocks: a lost game ignores keys after loading")

-- Broken saves fall back to a new game.
local function BlocksSnakeBrokenBlocks(label, breakGame)
	blocksSaveModule.NewGame()
	blocksSaveModule.Input("left")
	local broken = BlocksSnakeDeepCopy(blocksSaveModule.game)
	broken = breakGame(broken) or broken
	local playedBefore = blocksSaveSettings.played
	blocksSaveSettings.game = broken
	local ok, message = pcall(blocksSaveModule.Load)
	local game = blocksSaveModule.game
	Check(ok and game ~= broken and game.state == "ready" and game.score == 0 and blocksSaveSettings.game == game
		and blocksSaveSettings.played == playedBefore, "blocks: broken save (" .. label .. ") starts a new game" .. (ok and "" or ": " .. tostring(message)))
end
BlocksSnakeBrokenBlocks("not a table", function() return "x" end)
BlocksSnakeBrokenBlocks("missing board", function(game) game.board = nil end)
BlocksSnakeBrokenBlocks("missing row", function(game) game.board[5] = nil end)
BlocksSnakeBrokenBlocks("unknown cell", function(game) game.board[blocksSaveModule.ROWS][1] = "X" end)
BlocksSnakeBrokenBlocks("missing piece", function(game) game.piece = nil end)
BlocksSnakeBrokenBlocks("unknown piece kind", function(game) game.piece.kind = "Q" end)
BlocksSnakeBrokenBlocks("rotation out of range", function(game) game.piece.rotation = 4 end)
BlocksSnakeBrokenBlocks("fractional position", function(game) game.piece.x = 2.5 end)
BlocksSnakeBrokenBlocks("piece outside the field", function(game) game.piece.x = -1 end)
BlocksSnakeBrokenBlocks("piece inside the stack", function(game)
	for x = 1, blocksSaveModule.COLUMNS do
		game.board[game.piece.y + 1][x] = "O"
	end
end)
BlocksSnakeBrokenBlocks("unknown next", function(game) game.next = 3 end)
BlocksSnakeBrokenBlocks("bad bag entry", function(game) game.bag[1] = "W" end)
BlocksSnakeBrokenBlocks("unknown state", function(game) game.state = "won" end)
BlocksSnakeBrokenBlocks("negative score", function(game) game.score = -5 end)
BlocksSnakeBrokenBlocks("level zero", function(game) game.level = 0 end)
BlocksSnakeBrokenBlocks("string timer", function(game) game.timer = "1" end)
BlocksSnakeBrokenBlocks("NaN lock timer", function(game) game.lockTimer = 0 / 0 end)
BlocksSnakeBrokenBlocks("missing counted", function(game) game.counted = nil end)

-- Snake
local snakeSaveModule = PTT.Snake
local snakeSaveSettings = PTT.database.snake
snakeSaveModule.random = function() return 0 end

snakeSaveSettings.game = nil
snakeSaveModule.Load()
Check(snakeSaveModule.game and snakeSaveSettings.game == snakeSaveModule.game and snakeSaveModule.game.state == "ready", "snake: no save starts a new game")

snakeSaveModule.NewGame()
Check(snakeSaveSettings.game == snakeSaveModule.game, "snake: a new game is stored in the settings")
local snakeSaveGame = snakeSaveModule.game
local snakeSaveHead = snakeSaveGame.segments[1]
snakeSaveGame.food = { x = snakeSaveHead.x + 1, y = snakeSaveHead.y }
snakeSaveModule.Steer("right")
snakeSaveModule.Update(snakeSaveModule.START_INTERVAL)
snakeSaveModule.Steer("up")
local snakePlayedBefore = snakeSaveSettings.played
Check(snakeSaveGame.state == "playing" and snakeSaveGame.eaten == 1 and #snakeSaveGame.queue == 1, "snake: game is running before the reload")

local snakeLoaded = BlocksSnakeReload(snakeSaveModule, snakeSaveSettings, snakeSaveGame)
Check(snakeLoaded ~= snakeSaveGame and snakeLoaded == snakeSaveSettings.game, "snake: the saved game is restored")
Check(snakeLoaded.state == "paused", "snake: a running game comes back paused")
Check(snakeLoaded.score == snakeSaveGame.score and snakeLoaded.eaten == 1 and snakeLoaded.moves == snakeSaveGame.moves
	and snakeLoaded.direction == "right" and snakeLoaded.queue[1] == "up" and snakeLoaded.counted == true, "snake: score, direction and queue restored")
local snakeSameSegments = #snakeLoaded.segments == #snakeSaveGame.segments
for index, segment in ipairs(snakeSaveGame.segments) do
	local loadedSegment = snakeLoaded.segments[index]
	snakeSameSegments = snakeSameSegments and loadedSegment.x == segment.x and loadedSegment.y == segment.y
end
Check(snakeSameSegments, "snake: segments restored")
Check(snakeLoaded.food.x == snakeSaveGame.food.x and snakeLoaded.food.y == snakeSaveGame.food.y, "snake: food restored")
Check(snakeSaveSettings.played == snakePlayedBefore, "snake: loading does not count a game")

local snakeHeadX = snakeLoaded.segments[1].x
Check(not snakeSaveModule.Update(1) and snakeLoaded.segments[1].x == snakeHeadX, "snake: the paused snake does not move")
Check(snakeSaveModule.TogglePause() and snakeLoaded.state == "playing" and snakeSaveSettings.played == snakePlayedBefore, "snake: resuming does not count")
Check(snakeSaveModule.Update(snakeSaveModule.GetInterval()) and snakeLoaded.direction == "up", "snake: the loaded queue is applied")

-- Lost stays lost and won stays won.
snakeSaveModule.NewGame()
snakeSaveGame = snakeSaveModule.game
snakeSaveModule.Steer("right")
for _ = 1, snakeSaveModule.COLUMNS do
	snakeSaveModule.Update(snakeSaveModule.MIN_INTERVAL + snakeSaveModule.START_INTERVAL)
end
Check(snakeSaveGame.state == "lost", "snake: hitting the wall loses")
snakePlayedBefore = snakeSaveSettings.played
snakeLoaded = BlocksSnakeReload(snakeSaveModule, snakeSaveSettings, snakeSaveGame)
Check(snakeLoaded.state == "lost" and snakeLoaded.score == snakeSaveGame.score, "snake: lost stays lost")
Check(not snakeSaveModule.Steer("up") and snakeSaveSettings.played == snakePlayedBefore, "snake: a lost game ignores keys after loading")

snakeSaveModule.NewGame()
snakeSaveGame = snakeSaveModule.game
snakeSaveGame.state, snakeSaveGame.counted, snakeSaveGame.food = "won", true, nil
Check(BlocksSnakeReload(snakeSaveModule, snakeSaveSettings, snakeSaveGame).state == "won", "snake: won stays won")

-- Broken saves fall back to a new game.
local function BlocksSnakeBrokenSnake(label, breakGame)
	snakeSaveModule.NewGame()
	snakeSaveModule.Steer("up")
	local broken = BlocksSnakeDeepCopy(snakeSaveModule.game)
	broken = breakGame(broken) or broken
	local playedBefore = snakeSaveSettings.played
	snakeSaveSettings.game = broken
	local ok, message = pcall(snakeSaveModule.Load)
	local game = snakeSaveModule.game
	Check(ok and game ~= broken and game.state == "ready" and game.score == 0 and snakeSaveSettings.game == game
		and snakeSaveSettings.played == playedBefore, "snake: broken save (" .. label .. ") starts a new game" .. (ok and "" or ": " .. tostring(message)))
end
BlocksSnakeBrokenSnake("not a table", function() return 42 end)
BlocksSnakeBrokenSnake("missing segments", function(game) game.segments = nil end)
BlocksSnakeBrokenSnake("no segments", function(game) game.segments = {} end)
BlocksSnakeBrokenSnake("segment outside", function(game) game.segments[1].x = snakeSaveModule.COLUMNS + 1 end)
BlocksSnakeBrokenSnake("segment not a table", function(game) game.segments[2] = "x" end)
BlocksSnakeBrokenSnake("detached segment", function(game) game.segments[3] = { x = 1, y = 1 } end)
BlocksSnakeBrokenSnake("overlapping segments", function(game) game.segments[3] = { x = game.segments[1].x, y = game.segments[1].y } end)
BlocksSnakeBrokenSnake("food on the snake", function(game) game.food = { x = game.segments[2].x, y = game.segments[2].y } end)
BlocksSnakeBrokenSnake("food outside", function(game) game.food = { x = 0, y = 1 } end)
BlocksSnakeBrokenSnake("missing food while playing", function(game) game.food = nil end)
BlocksSnakeBrokenSnake("unknown direction", function(game) game.direction = "north" end)
BlocksSnakeBrokenSnake("bad queue entry", function(game) game.queue = { "sideways" } end)
BlocksSnakeBrokenSnake("queue too long", function(game) game.queue = { "up", "left", "down" } end)
BlocksSnakeBrokenSnake("unknown state", function(game) game.state = "dead" end)
BlocksSnakeBrokenSnake("fractional score", function(game) game.score = 1.5 end)
BlocksSnakeBrokenSnake("negative timer", function(game) game.timer = -1 end)
BlocksSnakeBrokenSnake("infinite timer", function(game) game.timer = math.huge end)
BlocksSnakeBrokenSnake("missing counted", function(game) game.counted = "yes" end)
end)()
end

print(failures == 0 and "MINIGAMES OK" or (failures .. " FAILURES"))
os.exit(failures == 0 and 0 or 1)
