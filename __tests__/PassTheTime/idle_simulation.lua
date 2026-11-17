-- Plays the idle game with the real Idle.lua and compares buying strategies.
-- Run from the workspace root: lua __tests__/PassTheTime/idle_simulation.lua [hours] [strategy|all] [clicksPerSecond] [verbose] [CONSTANT=value ...]
-- Strategies: efficient, greedy, spread, newest, idle, single:<heroId or click> (e.g. single:recruit).
-- CONSTANT=value overrides a number in Idle, e.g. MILESTONE_FACTOR=4 to compare balance changes.
local PTT = {}
assert(loadfile("PassTheTime/Localization.lua"))("PassTheTime", PTT)
assert(loadfile("PassTheTime/Idle.lua"))("PassTheTime", PTT)

local Idle = PTT.Idle
Idle.random = function() return 0.5 end

local positional = {}
local verbose = false
for _, argument in ipairs(arg) do
	local constant, value = argument:match("^([%u_]+)=(.+)$")
	if constant then
		assert(type(Idle[constant]) == "number", "Idle." .. constant .. " is not a number constant")
		Idle[constant] = assert(tonumber(value), "not a number: " .. value)
	elseif argument == "verbose" then
		verbose = true
	else
		positional[#positional + 1] = argument
	end
end

local hours = tonumber(positional[1]) or 24
local strategyArgument = positional[2] or "all"
local defaultClicksPerSecond = tonumber(positional[3]) or 5

-- Give up when the highest enemy has not changed for this long.
local STALL_SECONDS = 6 * 3600
-- Recheck the purchase target at least this often, income and unlocks change the ranking.
local REPLAN_SECONDS = 30
local TIER_MARKS = { 25, 50, 75, Idle.PRESTIGE_UNLOCK_LEVEL }

local simulatedTime = 0
Idle.clock = function()
	return simulatedTime
end

local state
local clicksPerSecond

local function FreshDatabase()
	PTT.database = {
		idle = {
			gold = 0, runGold = 0, lifetimeGold = 0, runTime = 0, totalTime = 0,
			clicks = 0, renown = 0, renownEarned = 0, prestiges = 0,
			unlocked = 1, tierKills = {}, kills = 0, bossKills = 0, groupBossKills = 0, guildBossKills = 0, monsterIndex = 1, monsterDamage = 0,
			allies = {}, upgrades = {}, professions = {}, buffs = {},
			buyAmount = 1, lifetimeKills = 0, eventsClaimed = 0,
		},
		achievements = {},
		hangman = { won = 0, played = 0 },
	}
	state = PTT.database.idle
	Idle.groupBonus = 0
	Idle.bossTimer = nil
	Idle.ResetClickLimit()
	simulatedTime = 0
end

-- Only purchases change these sums, so they are cached between purchases for speed; results stay identical.
local cacheVersion = 0
local function Invalidate()
	cacheVersion = cacheVersion + 1
end

for _, functionName in ipairs({ "GetBaseDamagePerSecond", "GetAllHeroesSpellBonus", "GetClickSpellBonus", "GetClickShareSpellBonus", "GetGoldSpellBonus", "GetProfessionBonus" }) do
	local original = Idle[functionName]
	local cache, cachedVersion = {}, -1
	Idle[functionName] = function(key)
		if cachedVersion ~= cacheVersion then
			cache, cachedVersion = {}, cacheVersion
		end
		local cacheKey = key or "-"
		local value = cache[cacheKey]
		if value == nil then
			value = original(key)
			cache[cacheKey] = value
		end
		return value
	end
end

for _, functionName in ipairs({ "Buy", "BuySpell", "Prestige" }) do
	local original = Idle[functionName]
	Idle[functionName] = function(...)
		Invalidate()
		return original(...)
	end
end

local clickDefinition = Idle.definitions.upgrade[1]
local heroById = {}
for _, definition in ipairs(Idle.definitions.ally) do
	heroById[definition.id] = definition
end

---------------------------------------------------------------------------
-- Purchase candidates
---------------------------------------------------------------------------

local function EffectiveDamagePerSecond()
	return Idle.GetDamagePerSecond() + Idle.GetClickDamage() * clicksPerSecond
end

-- Gold per second while farming the current enemy.
local function Income()
	local monster = Idle.GetMonster(state.monsterIndex)
	return EffectiveDamagePerSecond() * monster.gold / monster.health * Idle.GetGoldMultiplier()
end

local function OwnedTable(kind)
	return kind == "ally" and state.allies or state.upgrades
end

local function CandidateCost(candidate)
	if candidate.spell then
		return candidate.spell.cost
	end
	return Idle.GetCost(candidate.kind, candidate.definition, candidate.amount)
end

-- Applies (direction 1) or reverts (direction -1) a candidate without paying, to measure its value.
local function ApplyTemporarily(candidate, direction)
	Invalidate()
	if candidate.spell then
		local spell = candidate.spell
		state.spells = state.spells or {}
		state.spells[spell.id] = state.spells[spell.id] or {}
		state.spells[spell.id][spell.index] = direction == 1 and true or nil
		return
	end
	local owned = OwnedTable(candidate.kind)
	owned[candidate.definition.id] = (owned[candidate.definition.id] or 0) + direction * candidate.amount
end

local function IncomeGain(candidate)
	local before = Income()
	ApplyTemporarily(candidate, 1)
	local after = Income()
	ApplyTemporarily(candidate, -1)
	return after - before
end

-- Payback time plus the time still needed to save up, so far-off targets do not freeze all gold.
local function Score(candidate)
	local gain = IncomeGain(candidate)
	if gain <= 0 then
		return math.huge
	end
	local cost = CandidateCost(candidate)
	local income = math.max(Income(), 1e-9)
	return cost / gain + math.max(0, cost - state.gold) / income
end

local function LevelsToNextMilestone(level)
	if level < Idle.MILESTONE_START then
		return Idle.MILESTONE_START - level
	end
	return Idle.MILESTONE_STEP - (level - Idle.MILESTONE_START) % Idle.MILESTONE_STEP
end

-- Single levels, and with lookahead also the levels up to the next milestone as one package.
local function AddLevelCandidates(list, kind, definition, lookahead)
	list[#list + 1] = { kind = kind, definition = definition, amount = 1 }
	if lookahead then
		local toMilestone = LevelsToNextMilestone(Idle.GetOwned(kind, definition.id))
		if toMilestone > 1 then
			list[#list + 1] = { kind = kind, definition = definition, amount = toMilestone }
		end
	end
end

local function AddSpellCandidates(list, id)
	for _, spell in ipairs(Idle.spells[id]) do
		if Idle.IsSpellVisible(spell) and not Idle.IsSpellBought(spell) then
			list[#list + 1] = { spell = spell }
		end
	end
end

local function RevealedHeroes()
	local revealed = Idle.UpdateRevealedHeroes()
	local heroes = {}
	for index = 1, revealed do
		heroes[index] = Idle.definitions.ally[index]
	end
	return heroes
end

local function BestByScore(list)
	local best, bestScore
	for _, candidate in ipairs(list) do
		local score = Score(candidate)
		if not bestScore or score < bestScore then
			best, bestScore = candidate, score
		end
	end
	return best
end

local function CheapestAffordableSpell()
	local best
	for id in pairs(Idle.spells) do
		for _, spell in ipairs(Idle.spells[id]) do
			if Idle.CanBuySpell(spell) and (not best or spell.cost < best.spell.cost) then
				best = { spell = spell }
			end
		end
	end
	return best
end

local function Cheapest(list)
	local best, bestCost
	for _, candidate in ipairs(list) do
		local cost = CandidateCost(candidate)
		if not bestCost or cost < bestCost then
			best, bestCost = candidate, cost
		end
	end
	return best
end

local function EfficientPlanner(lookahead)
	return function()
		local list = {}
		AddLevelCandidates(list, "upgrade", clickDefinition, lookahead)
		AddSpellCandidates(list, "click")
		for _, definition in ipairs(RevealedHeroes()) do
			AddLevelCandidates(list, "ally", definition, lookahead)
			AddSpellCandidates(list, definition.id)
		end
		return BestByScore(list)
	end
end

local strategies = {
	efficient = {
		description = "best payback incl. spells, saves up for milestones",
		plan = EfficientPlanner(true),
	},
	greedy = {
		description = "best payback incl. spells, one level at a time",
		plan = EfficientPlanner(false),
	},
	idle = {
		description = "like efficient, but stops clicking after the first minute",
		-- Plans as if never clicking, otherwise it buys weapon training it will not use.
		plan = function()
			local clicking = clicksPerSecond
			clicksPerSecond = 0
			local candidate = EfficientPlanner(true)()
			clicksPerSecond = clicking
			return candidate
		end,
		clickSeconds = 60,
	},
	spread = {
		description = "affordable spells first, then the cheapest next level of any hero or weapon training",
		plan = function()
			local spell = CheapestAffordableSpell()
			if spell then
				return spell
			end
			local list = { { kind = "upgrade", definition = clickDefinition, amount = 1 } }
			for _, definition in ipairs(RevealedHeroes()) do
				list[#list + 1] = { kind = "ally", definition = definition, amount = 1 }
			end
			return Cheapest(list)
		end,
	},
	newest = {
		description = "affordable spells first, then the newest affordable hero, no weapon training",
		plan = function()
			local spell = CheapestAffordableSpell()
			if spell then
				return spell
			end
			local list = {}
			for _, definition in ipairs(RevealedHeroes()) do
				list[#list + 1] = { kind = "ally", definition = definition, amount = 1 }
			end
			for index = #list, 1, -1 do
				if CandidateCost(list[index]) <= state.gold then
					return list[index]
				end
			end
			return Cheapest(list)
		end,
	},
}

-- Plays efficient until the focus is owned, then puts all gold into it and its spells.
local function SingleStrategy(id)
	local kind = id == "click" and "upgrade" or "ally"
	local definition = id == "click" and clickDefinition or heroById[id]
	if not definition then
		return nil
	end
	local start = EfficientPlanner(true)
	return {
		description = "only " .. id .. " and its spells once owned",
		plan = function()
			if Idle.GetOwned(kind, definition.id) < 1 then
				return start()
			end
			local list = {}
			AddLevelCandidates(list, kind, definition, true)
			AddSpellCandidates(list, id)
			return BestByScore(list)
		end,
	}
end

---------------------------------------------------------------------------
-- Playing
---------------------------------------------------------------------------

-- Push the highest unlocked enemy; a boss only when it dies in time, otherwise farm the one before it.
local function ChooseMonster()
	local target = math.min(state.unlocked, Idle.GetMonsterCount())
	local monster = Idle.GetMonster(target)
	if monster.boss and monster.health > EffectiveDamagePerSecond() * Idle.GetBossTimeLimit() * 0.9 then
		target = math.max(1, target - 1)
	end
	Idle.SelectMonster(target)
end

local function Buy(candidate)
	if candidate.spell then
		return Idle.BuySpell(candidate.spell)
	end
	return Idle.Buy(candidate.kind, candidate.definition, candidate.amount) > 0
end

local function TopHero()
	local top, topLevel = "-", 0
	for _, definition in ipairs(Idle.definitions.ally) do
		local level = Idle.GetOwned("ally", definition.id)
		if level > topLevel then
			top, topLevel = definition.id, level
		end
	end
	return top .. " " .. topLevel
end

local function SpellsBought()
	local count = 0
	for id in pairs(Idle.spells) do
		count = count + Idle.GetSpellCount(id)
	end
	return count
end

local function Run(name, strategy)
	FreshDatabase()
	clicksPerSecond = defaultClicksPerSecond

	local result = { name = name, marks = {} }
	local target, plannedAt
	local lastUnlocked, lastUnlockTime = state.unlocked, 0
	local seconds = hours * 3600

	for second = 1, seconds do
		if strategy.clickSeconds and second > strategy.clickSeconds then
			clicksPerSecond = 0
		end
		ChooseMonster()

		for click = 1, clicksPerSecond do
			simulatedTime = second - 1 + click / (clicksPerSecond + 1)
			Idle.Click()
		end
		simulatedTime = second
		Idle.Tick(1)

		-- Buy the planned target as soon as it is affordable, then plan the next one.
		while true do
			if not target or second - plannedAt >= REPLAN_SECONDS then
				target, plannedAt = strategy.plan(), second
			end
			if not target or state.gold < CandidateCost(target) or not Buy(target) then
				break
			end
			target = nil
		end

		if state.unlocked ~= lastUnlocked then
			lastUnlocked, lastUnlockTime = state.unlocked, second
		end
		for _, mark in ipairs(TIER_MARKS) do
			if not result.marks[mark] and state.unlocked >= mark then
				result.marks[mark] = second
				if mark == Idle.PRESTIGE_UNLOCK_LEVEL then
					result.gainAtPrestige = Idle.GetPrestigeGain()
				end
			end
		end
		if not result.firstSoul and Idle.CanPrestige() and Idle.GetPrestigeGain() >= 1 then
			result.firstSoul = second
		end

		if verbose and second % 1800 == 0 then
			print(string.format("  %-16s %6.1fh  tier %3d  dps %-9s  hero levels %-5d  top %-14s  spells %2d",
				name, second / 3600, state.unlocked, PTT.FormatNumber(EffectiveDamagePerSecond()), Idle.GetHeroLevels(), TopHero(), SpellsBought()))
		end

		result.seconds = second
		if second - lastUnlockTime >= STALL_SECONDS then
			result.stalled = true
			break
		end
	end

	result.tier = state.unlocked
	result.damagePerSecond = EffectiveDamagePerSecond()
	result.heroLevels = Idle.GetHeroLevels()
	result.topHero = TopHero()
	result.clickLevel = Idle.GetOwned("upgrade", "click")
	result.spells = SpellsBought()
	result.gain = Idle.GetPrestigeGain()
	return result
end

local function FormatTime(seconds)
	if not seconds then
		return "-"
	end
	return string.format("%d:%02d", math.floor(seconds / 3600), math.floor(seconds % 3600 / 60))
end

---------------------------------------------------------------------------
-- Report
---------------------------------------------------------------------------

local names = {}
if strategyArgument == "all" then
	names = { "efficient", "greedy", "spread", "newest", "idle", "single:click", "single:recruit", "single:footman", "single:mage" }
else
	names = { strategyArgument }
end

print(string.format("Simulation: up to %gh, %d clicks/s, hero milestone x%g every %d levels from %d, click milestone x%g",
	hours, defaultClicksPerSecond, Idle.MILESTONE_FACTOR, Idle.MILESTONE_STEP, Idle.MILESTONE_START, Idle.CLICK_MILESTONE_FACTOR))
print("Times are h:mm. Prestige = enemy " .. Idle.PRESTIGE_UNLOCK_LEVEL .. " unlocked, souls = hero levels / " .. Idle.LEVELS_PER_SOUL .. ".")
print("")

local results = {}
for _, name in ipairs(names) do
	local strategy = strategies[name] or SingleStrategy(name:match("^single:(.+)$") or "")
	if not strategy then
		print("Unknown strategy: " .. name)
		os.exit(1)
	end
	if verbose then
		print(name .. ": " .. strategy.description)
	end
	results[#results + 1] = Run(name, strategy)
end

print(string.format("%-16s %6s %6s %6s %8s %6s %7s %6s %5s %-9s %6s %6s %-14s %5s %6s",
	"strategy", "t25", "t50", "t75", "prestige", "souls", "1.soul", "end", "tier", "dps", "levels", "click", "top hero", "spells", "souls"))
for _, result in ipairs(results) do
	print(string.format("%-16s %6s %6s %6s %8s %6s %7s %6s %5d %-9s %6d %6d %-14s %5d %6d%s",
		result.name,
		FormatTime(result.marks[25]), FormatTime(result.marks[50]), FormatTime(result.marks[75]),
		FormatTime(result.marks[Idle.PRESTIGE_UNLOCK_LEVEL]), result.gainAtPrestige and tostring(result.gainAtPrestige) or "-",
		FormatTime(result.firstSoul), FormatTime(result.seconds),
		result.tier, PTT.FormatNumber(result.damagePerSecond), result.heroLevels, result.clickLevel, result.topHero, result.spells, result.gain,
		result.stalled and "  (stalled)" or ""))
end
