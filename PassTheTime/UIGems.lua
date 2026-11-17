local _, PTT = ...
local L = PTT.L
local UI = PTT.UI

---------------------------------------------------------------------------
-- Gem Swap
---------------------------------------------------------------------------

local SIDE_WIDTH = 190
local CELL = 50
local GEM_SIZE = 44
local TEXTURE_PATH = "Interface\\AddOns\\PassTheTime\\Textures\\"
local GEM_TEXTURES = { "jewelRed", "jewelBlue", "jewelGreen", "jewelYellow", "jewelPurple", "jewelOrange" }
-- Tints for effects, index 0 is the prism.
local GEM_COLORS = {
	[0] = { 1, 1, 1 },
	{ 1, 0.32, 0.36 },
	{ 0.4, 0.62, 1 },
	{ 0.4, 1, 0.5 },
	{ 1, 0.9, 0.35 },
	{ 0.8, 0.5, 1 },
	{ 1, 0.65, 0.3 },
}

-- Above this a lag spike would skip whole animations.
local MAX_FRAME_TIME = 0.1
local SWAP_DURATION = 0.16
local INVALID_DURATION = 0.3
local WAVE_DELAY = 0.09
local POP_DURATION = 0.22
local POP_GROWTH = 0.4
local SPARKS_PER_GEM = 4
local SPARK_DURATION = 0.45
local SPARK_SIZE = 14
local SPARK_MIN_SPEED = 40
local SPARK_MAX_SPEED = 110
local CREATE_DURATION = 0.35
-- Shorter than the two waves before converted gems pop.
local CONVERT_DURATION = 0.16
local FALL_TIME_PER_CELL = 0.11
local FALL_COLUMN_STAGGER = 0.012
local BOUNCE_DURATION = 0.14
local BOUNCE_HEIGHT = 4
local SHUFFLE_DURATION = 0.5
local SCORE_DURATION = 0.9
local SCORE_RISE = 30
local COMBO_DURATION = 0.9
local BANNER_DURATION = 1.4
local LEVEL_PAUSE = 1.2
local SHAKE_DURATION = 0.3
local HINT_DELAY = 6
local TWINKLE_INTERVAL = 2.2
local DRAG_DISTANCE = CELL * 0.4
local SOUND_GAP = 0.05
local BLAST_SOUNDS = { row = "gemLine", column = "gemLine", cross = "gemLine", bomb = "gemBomb", bigBomb = "gemBomb", prism = "gemPrism", prismBoth = "gemPrism" }
local SHAKES = { bomb = 3, bigBomb = 6, cross = 4, prismBoth = 7 }

local function EaseOutQuad(progress)
	return 1 - (1 - progress) * (1 - progress)
end

local function EaseInQuad(progress)
	return progress * progress
end

local function EaseInOutQuad(progress)
	if progress < 0.5 then
		return 2 * progress * progress
	end
	return 1 - 2 * (1 - progress) * (1 - progress)
end

local function EaseOutBack(progress)
	local overshoot = 1.70158
	local shifted = progress - 1
	return 1 + (overshoot + 1) * shifted * shifted * shifted + overshoot * shifted * shifted
end

local function Lerp(from, to, progress)
	return from + (to - from) * progress
end

local function BuildGems(parent)
	local Gems = PTT.Gems
	local colors = UI.gameColors
	local size = Gems.SIZE
	local boardPixels = size * CELL
	local view = CreateFrame("Frame", nil, parent)

	-- Header
	local titleLabel = UI.CreateLabel(view, "GameFontNormalHuge", L.gems)
	titleLabel:SetPoint("TOPLEFT", 2, 0)
	titleLabel:SetTextColor(colors.gold[1], colors.gold[2], colors.gold[3])

	local subtitleLabel = UI.CreateLabel(view, "GameFontDisableSmall", L.gemsSubtitle)
	subtitleLabel:SetPoint("TOPLEFT", 2, -30)

	local StartNewGame
	local newGameButton = UI.CreateButton(view, L.newGame, 110, 50, function()
		local state = Gems.game.state
		UI.ConfirmNewGame(StartNewGame, state == "ready" or state == "lost")
	end)
	newGameButton:SetPoint("TOPRIGHT", 0, 0)

	local movesTile, movesValue = UI.CreateStatTile(view, 80, L.movesTitle)
	movesTile:SetPoint("RIGHT", newGameButton, "LEFT", -8, 0)
	local levelTile, levelValue = UI.CreateStatTile(view, 80, L.levelTitle)
	levelTile:SetPoint("RIGHT", movesTile, "LEFT", -8, 0)
	levelValue:SetTextColor(colors.gold[1], colors.gold[2], colors.gold[3])
	local scoreTile, scoreValue = UI.CreateStatTile(view, 100, L.scoreTitle)
	scoreTile:SetPoint("RIGHT", levelTile, "LEFT", -8, 0)
	scoreValue:SetTextColor(1, 1, 1)

	-- Side column
	local side = CreateFrame("Frame", nil, view)
	side:SetSize(SIDE_WIDTH, boardPixels + 8)
	side:SetPoint("TOPRIGHT", 0, -62)

	local goalBox = UI.CreateBox(side, SIDE_WIDTH, 58)
	goalBox:SetPoint("TOPLEFT", 0, 0)
	UI.CreateBoxHeader(goalBox, L.gemsGoal)
	local goalBar = UI.CreateSkillBar(goalBox, 14, { 0.25, 0.55, 0.9 })
	goalBar:SetPoint("TOPLEFT", 14, -30)
	goalBar:SetPoint("TOPRIGHT", -14, -30)

	local statsBox = UI.CreateBox(side, SIDE_WIDTH, 116)
	statsBox:SetPoint("TOPLEFT", goalBox, "BOTTOMLEFT", 0, -8)
	UI.CreateBoxHeader(statsBox, L.gemsStats)
	local highScoreValue = UI.CreateStatRow(statsBox, 1, L.highScore)
	highScoreValue:SetTextColor(colors.gold[1], colors.gold[2], colors.gold[3])
	local bestLevelValue = UI.CreateStatRow(statsBox, 2, L.bestLevel)
	local bestComboValue = UI.CreateStatRow(statsBox, 3, L.gemsBestCombo)
	local playedValue = UI.CreateStatRow(statsBox, 4, L.gamesPlayed)

	local controlLines = { L.gemsControlSwap, L.gemsControlLine, L.gemsControlBomb, L.gemsControlPrism, L.gemsControlCombine }
	local controlsBox = UI.CreateBox(side, SIDE_WIDTH, 38 + #controlLines * 14)
	controlsBox:SetPoint("TOPLEFT", statsBox, "BOTTOMLEFT", 0, -8)
	UI.CreateBoxHeader(controlsBox, L.controls)
	for index, text in ipairs(controlLines) do
		local line = UI.CreateLabel(controlsBox, "GameFontHighlightSmall", text)
		line:SetPoint("TOPLEFT", 12, -28 - (index - 1) * 14)
		line:SetWidth(SIDE_WIDTH - 24)
		line:SetJustifyH("LEFT")
		line:SetWordWrap(false)
		line:SetTextColor(colors.text[1], colors.text[2], colors.text[3])
	end

	-- Board, centered in the space left of the side column
	local area = CreateFrame("Frame", nil, view)
	area:SetPoint("TOPLEFT", 0, -62)
	area:SetPoint("BOTTOMRIGHT", side, "BOTTOMLEFT", -8, 0)

	local frame = UI.CreatePanel(area)
	frame:SetSize(boardPixels + 8, boardPixels + 8)
	frame:SetPoint("TOP", 0, 0)
	frame:SetBackdropColor(0.04, 0.04, 0.07, 0.95)
	frame:SetBackdropBorderColor(0.3, 0.24, 0.15, 1)

	local field = CreateFrame("Frame", nil, frame)
	field:SetSize(boardPixels, boardPixels)
	field:SetPoint("TOPLEFT", 4, -4)
	field:EnableMouse(true)
	-- New gems drop in from above the board.
	field:SetClipsChildren(true)

	local function CellCenter(index)
		local row, column = Gems.Position(index)
		return (column - 0.5) * CELL, (row - 0.5) * CELL
	end

	for index = 1, size * size do
		local row, column = Gems.Position(index)
		local cell = field:CreateTexture(nil, "BACKGROUND")
		cell:SetTexture(TEXTURE_PATH .. "cell")
		cell:SetSize(CELL - 2, CELL - 2)
		cell:SetPoint("CENTER", field, "TOPLEFT", CellCenter(index))
		local shade = (row + column) % 2 == 0 and 0.15 or 0.11
		cell:SetVertexColor(shade, shade * 0.85, shade * 0.7, 0.9)
	end

	local hoverTexture = field:CreateTexture(nil, "BORDER")
	hoverTexture:SetTexture(TEXTURE_PATH .. "cell")
	hoverTexture:SetSize(CELL - 2, CELL - 2)
	hoverTexture:SetVertexColor(1, 0.9, 0.6, 0.12)
	hoverTexture:Hide()

	local gemLayer = CreateFrame("Frame", nil, field)
	gemLayer:SetAllPoints()
	gemLayer:SetFrameLevel(field:GetFrameLevel() + 1)

	local selectTexture = gemLayer:CreateTexture(nil, "ARTWORK", nil, 0)
	selectTexture:SetTexture(TEXTURE_PATH .. "select")
	selectTexture:SetSize(CELL + 2, CELL + 2)
	selectTexture:SetVertexColor(1, 0.85, 0.3, 1)
	selectTexture:SetBlendMode("ADD")
	selectTexture:Hide()

	local effectsFrame = CreateFrame("Frame", nil, field)
	effectsFrame:SetAllPoints()
	effectsFrame:SetFrameLevel(field:GetFrameLevel() + 3)

	local overlayFrame = CreateFrame("Frame", nil, field)
	overlayFrame:SetAllPoints()
	overlayFrame:SetFrameLevel(field:GetFrameLevel() + 5)
	local dimTexture = overlayFrame:CreateTexture(nil, "BACKGROUND")
	dimTexture:SetAllPoints()
	dimTexture:SetColorTexture(0, 0, 0, 0.55)
	dimTexture:Hide()

	local messageFrame = CreateFrame("Frame", nil, overlayFrame)
	messageFrame:SetSize(boardPixels, 56)
	messageFrame:SetPoint("CENTER")
	local messageBackground = messageFrame:CreateTexture(nil, "BACKGROUND")
	messageBackground:SetAllPoints()
	messageBackground:SetColorTexture(0, 0, 0, 0.75)
	local messageLabel = UI.CreateLabel(messageFrame, "GameFontNormalLarge")
	messageLabel:SetPoint("CENTER")
	messageLabel:SetWidth(boardPixels - 16)
	messageLabel:SetWordWrap(true)
	messageFrame:Hide()

	-- Scaled as a whole, font strings cannot be scaled on every client. The holder keeps the
	-- offset out of the scaling.
	local comboHolder = CreateFrame("Frame", nil, overlayFrame)
	comboHolder:SetSize(boardPixels, 60)
	comboHolder:SetPoint("CENTER", overlayFrame, "CENTER", 0, 70)
	local comboFrame = CreateFrame("Frame", nil, comboHolder)
	comboFrame:SetSize(boardPixels, 60)
	comboFrame:SetPoint("CENTER")
	local comboLabel = UI.CreateLabel(comboFrame, "GameFontNormalHuge")
	comboLabel:SetPoint("CENTER")
	comboFrame:Hide()

	---------------------------------------------------------------------------
	-- Sounds
	---------------------------------------------------------------------------

	local clock = 0
	local lastSound = {}
	local function PlaySound(name)
		if lastSound[name] and clock - lastSound[name] < SOUND_GAP then
			return
		end
		lastSound[name] = clock
		UI.PlayGameSound(name)
	end

	---------------------------------------------------------------------------
	-- Gem sprites
	---------------------------------------------------------------------------

	local spritesById = {}
	local freeSprites = {}

	local function ApplySprite(sprite)
		local spriteSize = GEM_SIZE * sprite.scale * sprite.pulse
		local x, y = sprite.x, -sprite.y
		for _, texture in ipairs(sprite.textures) do
			texture:ClearAllPoints()
			texture:SetPoint("CENTER", gemLayer, "TOPLEFT", x, y)
			texture:SetAlpha(sprite.alpha * (texture.alphaFactor or 1))
		end
		sprite.gem:SetSize(spriteSize, spriteSize)
		sprite.overlay:SetSize(spriteSize, spriteSize)
		sprite.glow:SetSize(spriteSize * 1.7, spriteSize * 1.7)
	end

	local function SetSpriteGem(sprite, color, special)
		sprite.color, sprite.special = color, special
		if special == "prism" then
			sprite.gem:SetTexture(TEXTURE_PATH .. "jewelPrism")
		else
			sprite.gem:SetTexture(TEXTURE_PATH .. GEM_TEXTURES[color])
		end
		if sprite.gem.SetRotation then
			sprite.gem:SetRotation(0)
			sprite.overlay:SetRotation(0)
		end

		local tint = GEM_COLORS[special == "prism" and 0 or color]
		sprite.overlay:SetShown(special == "row" or special == "column" or special == "bomb")
		if special == "row" then
			sprite.overlay:SetTexture(TEXTURE_PATH .. "stripesRow")
			sprite.overlay:SetVertexColor(1, 1, 1)
		elseif special == "column" then
			sprite.overlay:SetTexture(TEXTURE_PATH .. "stripesColumn")
			sprite.overlay:SetVertexColor(1, 1, 1)
		elseif special == "bomb" then
			sprite.overlay:SetTexture(TEXTURE_PATH .. "bombRing")
			sprite.overlay:SetVertexColor(Lerp(tint[1], 1, 0.4), Lerp(tint[2], 1, 0.4), Lerp(tint[3], 1, 0.4))
		end
		sprite.glow:SetVertexColor(tint[1], tint[2], tint[3])
		sprite.glow:SetShown(special ~= nil)
		sprite.glow.alphaFactor = 0.6
	end

	local function AcquireSprite(gem)
		local sprite = table.remove(freeSprites)
		if not sprite then
			sprite = {}
			sprite.glow = gemLayer:CreateTexture(nil, "ARTWORK", nil, 1)
			sprite.glow:SetTexture(TEXTURE_PATH .. "glow")
			sprite.glow:SetBlendMode("ADD")
			sprite.gem = gemLayer:CreateTexture(nil, "ARTWORK", nil, 2)
			sprite.overlay = gemLayer:CreateTexture(nil, "ARTWORK", nil, 3)
			sprite.overlay:SetBlendMode("ADD")
			sprite.textures = { sprite.glow, sprite.gem, sprite.overlay }
		end
		sprite.x, sprite.y, sprite.scale, sprite.alpha, sprite.pulse = 0, 0, 1, 1, 1
		sprite.gem:Show()
		SetSpriteGem(sprite, gem.color, gem.special)
		return sprite
	end

	local function ReleaseSprite(sprite)
		for _, texture in ipairs(sprite.textures) do
			texture:Hide()
		end
		freeSprites[#freeSprites + 1] = sprite
	end

	---------------------------------------------------------------------------
	-- Animation runner
	---------------------------------------------------------------------------

	local animations = {}
	local phase
	local freeTextures = {}
	local freeLabels = {}

	-- onUpdate gets the progress from 0 to 1; release runs when the animation ends or is cut short.
	local function Animate(delay, duration, onUpdate, release, onStart)
		local animation = { delay = delay or 0, duration = duration, elapsed = 0, onUpdate = onUpdate, release = release, onStart = onStart }
		animations[#animations + 1] = animation
		return animation
	end

	local function StepAnimations(delta)
		local running = animations
		animations = {}
		local keep = {}
		for _, animation in ipairs(running) do
			animation.elapsed = animation.elapsed + delta
			local time = animation.elapsed - animation.delay
			local finished = false
			if time >= 0 then
				if not animation.started then
					animation.started = true
					if animation.onStart then
						animation.onStart()
					end
				end
				local progress = animation.duration > 0 and math.min(1, time / animation.duration) or 1
				if animation.onUpdate then
					animation.onUpdate(progress)
				end
				finished = progress >= 1
			end
			if finished then
				if animation.release then
					animation.release()
				end
			else
				keep[#keep + 1] = animation
			end
		end
		-- Animations started by callbacks this frame.
		for _, animation in ipairs(animations) do
			keep[#keep + 1] = animation
		end
		animations = keep
	end

	local function ClearAnimations()
		local running = animations
		animations = {}
		for _, animation in ipairs(running) do
			if animation.release then
				animation.release()
			end
		end
		phase = nil
	end

	-- Runs the callback once the time is up. Input stays locked until then.
	local function Wait(duration, callback)
		phase = { time = duration, callback = callback }
	end

	local function AcquireTexture(name, layer)
		local pool = freeTextures[name]
		local texture = pool and table.remove(pool)
		if not texture then
			texture = effectsFrame:CreateTexture(nil, layer or "ARTWORK")
			texture:SetTexture(TEXTURE_PATH .. name)
			texture:SetBlendMode("ADD")
			texture.poolName = name
		end
		texture:SetAlpha(1)
		texture:Show()
		return texture
	end

	local function ReleaseTexture(texture)
		texture:Hide()
		freeTextures[texture.poolName] = freeTextures[texture.poolName] or {}
		table.insert(freeTextures[texture.poolName], texture)
	end

	local function PlaceTexture(texture, x, y, width, height)
		texture:SetSize(width, height or width)
		texture:ClearAllPoints()
		texture:SetPoint("CENTER", effectsFrame, "TOPLEFT", x, -y)
	end

	local function Tint(texture, color, alpha)
		texture:SetVertexColor(color[1], color[2], color[3], alpha or 1)
	end

	---------------------------------------------------------------------------
	-- Effects
	---------------------------------------------------------------------------

	local function Sparks(x, y, color, count, delay)
		for _ = 1, count do
			local angle = math.random() * 2 * math.pi
			local speed = SPARK_MIN_SPEED + math.random() * (SPARK_MAX_SPEED - SPARK_MIN_SPEED)
			local texture
			Animate(delay, SPARK_DURATION, function(progress)
				local travel = speed * SPARK_DURATION * EaseOutQuad(progress)
				local sparkSize = SPARK_SIZE * (1 - progress * 0.6)
				PlaceTexture(texture, x + math.cos(angle) * travel, y + math.sin(angle) * travel, sparkSize)
				texture:SetAlpha(1 - progress)
			end, function()
				if texture then
					ReleaseTexture(texture)
				end
			end, function()
				texture = AcquireTexture("sparkle", "OVERLAY")
				Tint(texture, color)
			end)
		end
	end

	local function Flash(x, y, color, fromSize, toSize, duration, delay, textureName)
		local texture
		Animate(delay, duration, function(progress)
			PlaceTexture(texture, x, y, Lerp(fromSize, toSize, EaseOutQuad(progress)))
			texture:SetAlpha(1 - progress)
		end, function()
			if texture then
				ReleaseTexture(texture)
			end
		end, function()
			texture = AcquireTexture(textureName or "glow")
			Tint(texture, color)
		end)
	end

	local function Beam(index, horizontal, color, delay)
		local x, y = CellCenter(index)
		local texture
		Animate(delay, 0.4, function(progress)
			local thickness = CELL * (0.3 + 0.9 * math.sin(math.pi * math.min(1, progress * 1.4)))
			if horizontal then
				PlaceTexture(texture, boardPixels / 2, y, boardPixels * 1.15, thickness)
			else
				PlaceTexture(texture, x, boardPixels / 2, thickness, boardPixels * 1.15)
			end
			texture:SetAlpha(1 - EaseInQuad(progress))
		end, function()
			if texture then
				ReleaseTexture(texture)
			end
		end, function()
			texture = AcquireTexture(horizontal and "beam" or "beamColumn", "OVERLAY")
			Tint(texture, { Lerp(color[1], 1, 0.5), Lerp(color[2], 1, 0.5), Lerp(color[3], 1, 0.5) })
		end)
	end

	-- Travels from one point to another, used for the prism reaching its targets.
	local function Bolt(fromX, fromY, toX, toY, color, delay, duration)
		local texture
		Animate(delay, duration, function(progress)
			local eased = EaseInOutQuad(progress)
			PlaceTexture(texture, Lerp(fromX, toX, eased), Lerp(fromY, toY, eased), 18)
			texture:SetAlpha(1 - progress * 0.3)
		end, function()
			if texture then
				ReleaseTexture(texture)
			end
		end, function()
			texture = AcquireTexture("sparkle", "OVERLAY")
			Tint(texture, color)
		end)
	end

	local shakeStrength, shakeTime = 0, 0
	local function Shake(strength)
		if strength > shakeStrength * (shakeTime / SHAKE_DURATION) then
			shakeStrength, shakeTime = strength, SHAKE_DURATION
		end
	end

	local function UpdateShake(delta)
		if shakeTime <= 0 then
			return
		end
		shakeTime = math.max(0, shakeTime - delta)
		local amount = shakeStrength * shakeTime / SHAKE_DURATION
		field:ClearAllPoints()
		field:SetPoint("TOPLEFT", 4 + (math.random() * 2 - 1) * amount, -4 + (math.random() * 2 - 1) * amount)
	end

	local function ScorePopup(x, y, points, delay, large)
		local label
		Animate(delay, SCORE_DURATION, function(progress)
			label:ClearAllPoints()
			label:SetPoint("CENTER", effectsFrame, "TOPLEFT", x, -(y - SCORE_RISE * EaseOutQuad(progress)))
			label:SetAlpha(1 - math.max(0, (progress - 0.6) / 0.4))
		end, function()
			if label then
				label:Hide()
				freeLabels[#freeLabels + 1] = label
			end
		end, function()
			label = table.remove(freeLabels) or UI.CreateLabel(effectsFrame, "GameFontNormalLarge")
			label:SetFontObject(large and "GameFontNormalHuge" or "GameFontNormalLarge")
			label:SetText("+" .. PTT.FormatNumber(points))
			label:SetTextColor(colors.gold[1], colors.gold[2], colors.gold[3])
			label:Show()
		end)
	end

	local comboAnimation
	local function ShowCombo(text, color)
		if comboAnimation then
			comboAnimation.duration = 0
		end
		comboLabel:SetText(text)
		comboLabel:SetTextColor(color[1], color[2], color[3])
		comboFrame:Show()
		local animation
		animation = Animate(0, COMBO_DURATION, function(progress)
			comboFrame:SetScale(math.max(0.01, 0.6 + 0.4 * EaseOutBack(math.min(1, progress * 3))))
			comboFrame:SetAlpha(1 - math.max(0, (progress - 0.65) / 0.35))
		end, function()
			-- A newer combo text may already own the frame.
			if comboAnimation == animation then
				comboAnimation = nil
				comboFrame:Hide()
			end
		end)
		comboAnimation = animation
	end

	local bannerText, bannerTime = nil, 0
	local function ShowBanner(text)
		bannerText, bannerTime = text, BANNER_DURATION
	end

	---------------------------------------------------------------------------
	-- Board state
	---------------------------------------------------------------------------

	local selected, pressCell, pressX, pressY
	local hintFirst, hintSecond
	local idleTime, twinkleTime = 0, 0
	local displayedScore = 0
	local Refresh, RunNextStep

	-- Puts a sprite on every gem of the board, exactly where the logic has it.
	local function SyncSprites()
		local board = Gems.game.board
		local seen = {}
		for index = 1, size * size do
			local gem = board[index]
			if gem then
				local sprite = spritesById[gem.id]
				if not sprite then
					sprite = AcquireSprite(gem)
					spritesById[gem.id] = sprite
				elseif sprite.color ~= gem.color or sprite.special ~= gem.special then
					SetSpriteGem(sprite, gem.color, gem.special)
				end
				sprite.x, sprite.y = CellCenter(index)
				sprite.scale, sprite.alpha, sprite.pulse = 1, 1, 1
				ApplySprite(sprite)
				seen[gem.id] = true
			end
		end
		for id, sprite in pairs(spritesById) do
			if not seen[id] then
				ReleaseSprite(sprite)
				spritesById[id] = nil
			end
		end
	end

	local function MoveSprite(sprite, toX, toY, delay, duration, ease, release)
		local fromX, fromY
		Animate(delay, duration, function(progress)
			local eased = ease(progress)
			sprite.x, sprite.y = Lerp(fromX, toX, eased), Lerp(fromY, toY, eased)
			ApplySprite(sprite)
		end, release, function()
			fromX, fromY = sprite.x, sprite.y
		end)
	end

	local function ResetIdle()
		idleTime = 0
		hintFirst, hintSecond = nil, nil
	end

	local function IsLocked()
		return phase ~= nil or Gems.game.state == "lost"
	end

	---------------------------------------------------------------------------
	-- Playing the steps of a move
	---------------------------------------------------------------------------

	local function PlayFalls(step)
		local longest = 0
		for _, fall in ipairs(step.falls) do
			local sprite = spritesById[fall.gem.id]
			local toX, toY = CellCenter(Gems.Index(fall.toRow, fall.column))
			if not sprite then
				sprite = AcquireSprite(fall.gem)
				spritesById[fall.gem.id] = sprite
				sprite.x, sprite.y = toX, (fall.fromRow - 0.5) * CELL
				ApplySprite(sprite)
			end
			local distance = fall.toRow - fall.fromRow
			local duration = math.sqrt(distance) * FALL_TIME_PER_CELL * 1.6
			local delay = (fall.column - 1) * FALL_COLUMN_STAGGER
			MoveSprite(sprite, toX, toY, delay, duration, EaseInQuad)
			Animate(delay + duration, BOUNCE_DURATION, function(progress)
				sprite.y = toY - math.sin(math.pi * progress) * BOUNCE_HEIGHT * math.min(1, distance / 3)
				ApplySprite(sprite)
			end)
			longest = math.max(longest, delay + duration + BOUNCE_DURATION)
		end
		Wait(longest, RunNextStep)
	end

	local function PlayBlast(blast)
		local x, y = CellCenter(blast.index)
		local color = GEM_COLORS[blast.color or 0] or GEM_COLORS[0]
		local delay = blast.wave * WAVE_DELAY
		local kind = blast.kind
		Animate(delay, 0, nil, nil, function()
			PlaySound(BLAST_SOUNDS[kind])
			if SHAKES[kind] then
				Shake(SHAKES[kind])
			end
		end)
		if kind == "row" or kind == "column" then
			Beam(blast.index, kind == "row", color, delay)
		elseif kind == "cross" then
			local row, column = Gems.Position(blast.index)
			for offset = -1, 1 do
				if row + offset >= 1 and row + offset <= size then
					Beam(Gems.Index(row + offset, column), true, color, delay)
				end
				if column + offset >= 1 and column + offset <= size then
					Beam(Gems.Index(row, column + offset), false, color, delay)
				end
			end
		elseif kind == "bomb" or kind == "bigBomb" then
			local reach = kind == "bomb" and 3.5 or 5.5
			Flash(x, y, color, CELL, CELL * reach, 0.45, delay, "ring")
			Flash(x, y, { 1, 0.85, 0.6 }, CELL, CELL * reach * 0.8, 0.3, delay)
		elseif kind == "prism" then
			Flash(x, y, { 1, 1, 1 }, CELL, CELL * 3, 0.5, delay, "ring")
			Flash(x, y, color, CELL * 0.5, CELL * 2.5, 0.4, delay)
		elseif kind == "prismBoth" then
			Flash(boardPixels / 2, boardPixels / 2, { 1, 1, 1 }, CELL, boardPixels * 1.4, 0.7, delay, "ring")
			Flash(boardPixels / 2, boardPixels / 2, { 1, 1, 1 }, CELL * 2, boardPixels * 1.2, 0.6, delay)
		end
	end

	local function PlayCascade(step)
		local game = Gems.game
		PlaySound("gemMatch" .. math.min(5, step.combo))

		local prismSources = {}
		for _, blast in ipairs(step.blasts) do
			PlayBlast(blast)
			if blast.kind == "prism" then
				prismSources[blast.index] = blast
			end
		end

		-- Before the pops: converted gems are cleared later in the same step.
		for _, converted in ipairs(step.converted) do
			local sprite = spritesById[converted.gem.id]
			if sprite then
				SetSpriteGem(sprite, converted.gem.color, converted.special)
				Animate(0, CONVERT_DURATION, function(progress)
					sprite.scale = 1.4 - 0.4 * EaseOutBack(progress)
					ApplySprite(sprite)
				end)
			end
		end

		local lastPop = 0
		for _, cleared in ipairs(step.cleared) do
			local sprite = spritesById[cleared.gem.id]
			spritesById[cleared.gem.id] = nil
			if sprite then
				local delay = cleared.order * WAVE_DELAY
				local x, y = CellCenter(cleared.index)
				local color = GEM_COLORS[sprite.special == "prism" and 0 or sprite.color]
				local prism = prismSources[cleared.source]
				if prism and cleared.source ~= cleared.index then
					local fromX, fromY = CellCenter(prism.index)
					Bolt(fromX, fromY, x, y, GEM_COLORS[prism.color or 0] or GEM_COLORS[0], prism.wave * WAVE_DELAY, math.max(0.05, delay - prism.wave * WAVE_DELAY))
				end
				Animate(delay, POP_DURATION, function(progress)
					sprite.scale = 1 + POP_GROWTH * EaseOutQuad(progress)
					sprite.alpha = 1 - progress
					ApplySprite(sprite)
				end, function()
					ReleaseSprite(sprite)
				end, function()
					Sparks(x, y, color, SPARKS_PER_GEM, 0)
					Flash(x, y, color, CELL * 0.6, CELL * 1.4, 0.25, 0)
				end)
				lastPop = math.max(lastPop, delay + POP_DURATION)
			end
		end

		for _, created in ipairs(step.created) do
			local sprite = spritesById[created.gem.id]
			if sprite then
				local x, y = CellCenter(created.index)
				Animate(0.05, CREATE_DURATION, function(progress)
					sprite.scale = 1.5 - 0.5 * EaseOutBack(progress)
					ApplySprite(sprite)
				end, nil, function()
					SetSpriteGem(sprite, created.gem.color, created.special)
					PlaySound("gemCreate")
					Flash(x, y, { 1, 1, 1 }, CELL * 0.5, CELL * 2.2, 0.4, 0, "ring")
					Sparks(x, y, GEM_COLORS[created.special == "prism" and 0 or created.gem.color], 8, 0)
				end)
				lastPop = math.max(lastPop, 0.05 + CREATE_DURATION)
			end
		end

		for _, score in ipairs(step.scores) do
			local x, y = CellCenter(score.index)
			ScorePopup(x, y, score.points, 0.1, score.points >= 300)
		end

		if step.combo >= 2 then
			local tier = math.min(4, step.combo - 1)
			local comboTexts = { L.gemsCombo1, L.gemsCombo2, L.gemsCombo3, L.gemsCombo4 }
			local comboColors = { { 0.6, 1, 0.6 }, { 0.5, 0.8, 1 }, { 1, 0.6, 1 }, { 1, 0.85, 0.2 } }
			ShowCombo(comboTexts[tier], comboColors[tier])
		end

		Refresh()
		Wait(lastPop, function()
			PlayFalls(step)
		end)
	end

	local function PlayShuffle(step)
		PlaySound("gemShuffle")
		ShowBanner(L.gemsShuffle)
		for _, move in ipairs(step.moves) do
			local sprite = spritesById[move.gem.id]
			if sprite then
				if sprite.color ~= move.gem.color or sprite.special ~= move.gem.special then
					SetSpriteGem(sprite, move.gem.color, move.gem.special)
				end
				local toX, toY = CellCenter(move.to)
				MoveSprite(sprite, toX, toY, 0.15, SHUFFLE_DURATION, EaseInOutQuad)
			end
		end
		Refresh()
		Wait(SHUFFLE_DURATION + 0.25, RunNextStep)
	end

	local function PlayLevel(step)
		PlaySound("gemLevel")
		ShowBanner(string.format(L.level, step.level))
		if step.bonus > 0 then
			ScorePopup(boardPixels / 2, boardPixels / 2 + 40, step.bonus, 0.2, true)
		end
		for index = 1, 24 do
			local x, y = math.random() * boardPixels, math.random() * boardPixels
			Sparks(x, y, GEM_COLORS[math.random(#GEM_TEXTURES)], 2, index * 0.03)
		end
		Refresh()
		Wait(LEVEL_PAUSE, RunNextStep)
	end

	RunNextStep = function()
		phase = nil
		local step = Gems.ResolveStep()
		if not step then
			SyncSprites()
			Refresh()
			return
		end
		if step.kind == "cascade" then
			PlayCascade(step)
		elseif step.kind == "shuffle" then
			PlayShuffle(step)
		elseif step.kind == "level" then
			PlayLevel(step)
		elseif step.kind == "lost" then
			PlaySound("gemLost")
			Refresh()
			Wait(0.2, RunNextStep)
		else
			RunNextStep()
		end
	end

	local function TrySwap(first, second)
		selected = nil
		ResetIdle()
		local result = Gems.Swap(first, second)
		local board = Gems.game.board
		if result == "invalid" then
			PlaySound("gemInvalid")
			local firstSprite, secondSprite = spritesById[board[first].id], spritesById[board[second].id]
			local firstX, firstY = CellCenter(first)
			local secondX, secondY = CellCenter(second)
			local half = INVALID_DURATION / 2
			MoveSprite(firstSprite, secondX, secondY, 0, half, EaseOutQuad)
			MoveSprite(secondSprite, firstX, firstY, 0, half, EaseOutQuad)
			MoveSprite(firstSprite, firstX, firstY, half, half, EaseInOutQuad)
			MoveSprite(secondSprite, secondX, secondY, half, half, EaseInOutQuad)
			Wait(INVALID_DURATION, RunNextStep)
		elseif result == "valid" then
			PlaySound("gemSwap")
			for _, index in ipairs({ first, second }) do
				local sprite = spritesById[board[index].id]
				local x, y = CellCenter(index)
				MoveSprite(sprite, x, y, 0, SWAP_DURATION, EaseInOutQuad)
			end
			Wait(SWAP_DURATION, RunNextStep)
		end
		Refresh()
	end

	local function PlayIntro()
		local longest = 0
		for index = 1, size * size do
			local gem = Gems.game.board[index]
			local sprite = gem and spritesById[gem.id]
			if sprite then
				local row, column = Gems.Position(index)
				local toX, toY = sprite.x, sprite.y
				sprite.y = toY - boardPixels - CELL
				ApplySprite(sprite)
				local delay = (size - row) * 0.05 + column * 0.015
				local duration = 0.45
				MoveSprite(sprite, toX, toY, delay, duration, EaseInQuad)
				Animate(delay + duration, BOUNCE_DURATION, function(progress)
					sprite.y = toY - math.sin(math.pi * progress) * BOUNCE_HEIGHT
					ApplySprite(sprite)
				end)
				longest = math.max(longest, delay + duration + BOUNCE_DURATION)
			end
		end
		PlaySound("gemShuffle")
		Wait(longest, RunNextStep)
	end

	StartNewGame = function()
		ClearAnimations()
		Gems.NewGame()
		selected, pressCell = nil, nil
		ResetIdle()
		bannerText = nil
		comboFrame:Hide()
		displayedScore = 0
		SyncSprites()
		PlayIntro()
		Refresh()
	end

	---------------------------------------------------------------------------
	-- Drawing
	---------------------------------------------------------------------------

	Refresh = function()
		local game = Gems.game
		local settings = PTT.database.gems

		levelValue:SetText(game.level)
		movesValue:SetText(game.moves)
		if game.moves <= 3 then
			movesValue:SetTextColor(1, 0.35, 0.3)
		else
			movesValue:SetTextColor(1, 1, 1)
		end

		goalBar:SetMinMaxValues(0, game.target)
		goalBar:SetValue(math.min(game.target, game.levelScore))
		goalBar.text:SetText(PTT.FormatNumber(math.min(game.target, game.levelScore)) .. " / " .. PTT.FormatNumber(game.target))
		if game.levelScore >= game.target then
			goalBar:SetStatusBarColor(0.9, 0.7, 0.1)
		else
			goalBar:SetStatusBarColor(0.25, 0.55, 0.9)
		end

		highScoreValue:SetText(PTT.FormatNumber(settings.highScore))
		bestLevelValue:SetText(PTT.FormatNumber(settings.bestLevel))
		bestComboValue:SetText(settings.bestCombo > 0 and ("x" .. settings.bestCombo) or "-")
		playedValue:SetText(PTT.FormatNumber(settings.played))

		local lost = game.state == "lost" and phase == nil
		dimTexture:SetShown(lost)
		local message
		if lost then
			message = "|cffdd5555" .. L.gemsLost .. "|r"
		elseif bannerText then
			message = "|cffffd100" .. bannerText .. "|r"
		end
		messageLabel:SetText(message or "")
		messageFrame:SetShown(message ~= nil)

		if selected and Gems.game.board[selected] then
			local x, y = CellCenter(selected)
			selectTexture:ClearAllPoints()
			selectTexture:SetPoint("CENTER", gemLayer, "TOPLEFT", x, -y)
			selectTexture:Show()
		else
			selectTexture:Hide()
		end
	end

	-- Specials shimmer, the selected gem and the hint breathe.
	local function UpdateLiveSprites()
		local board = Gems.game.board
		local hinted = {}
		if hintFirst then
			hinted[hintFirst], hinted[hintSecond] = true, true
		end
		for index = 1, size * size do
			local gem = board[index]
			local sprite = gem and spritesById[gem.id]
			if sprite then
				local live = false
				local pulse = 1
				if index == selected and not phase then
					pulse = 1 + 0.07 * math.sin(clock * 8)
					live = true
				elseif hinted[index] and not phase then
					pulse = 1 + 0.09 * math.abs(math.sin(clock * 5))
					live = true
				end
				sprite.pulse = pulse
				if sprite.special then
					live = true
					local wave = math.sin(clock * 4 + index)
					sprite.glow.alphaFactor = 0.45 + 0.25 * wave
					if sprite.special == "row" or sprite.special == "column" then
						sprite.overlay.alphaFactor = 0.65 + 0.35 * wave
					elseif sprite.special == "bomb" then
						sprite.overlay.alphaFactor = 0.75 + 0.25 * wave
						if sprite.overlay.SetRotation then
							sprite.overlay:SetRotation(clock * 1.5)
						end
					elseif sprite.special == "prism" and sprite.gem.SetRotation then
						sprite.gem:SetRotation(clock * 0.8)
					end
				elseif hinted[index] and not phase then
					sprite.glow:Show()
					sprite.glow:SetVertexColor(1, 1, 0.8)
					sprite.glow.alphaFactor = 0.35 + 0.3 * math.abs(math.sin(clock * 5))
				elseif sprite.glow:IsShown() then
					sprite.glow:Hide()
					live = true
				end
				if live or sprite.wasLive then
					ApplySprite(sprite)
				end
				sprite.wasLive = live
			end
		end
	end

	local function Twinkle()
		local board = Gems.game.board
		local index = math.random(size * size)
		if not board[index] then
			return
		end
		local x, y = CellCenter(index)
		local texture
		local offsetX, offsetY = (math.random() - 0.5) * GEM_SIZE * 0.5, (math.random() - 0.5) * GEM_SIZE * 0.5
		Animate(0, 0.6, function(progress)
			PlaceTexture(texture, x + offsetX, y + offsetY, 18 * math.sin(math.pi * progress))
		end, function()
			if texture then
				ReleaseTexture(texture)
			end
		end, function()
			texture = AcquireTexture("sparkle", "OVERLAY")
			Tint(texture, { 1, 1, 1 })
		end)
	end

	---------------------------------------------------------------------------
	-- Input
	---------------------------------------------------------------------------

	local function CursorPosition()
		local left, top = field:GetLeft(), field:GetTop()
		if not left or not top then
			return nil
		end
		local cursorX, cursorY = GetCursorPosition()
		local scale = field:GetEffectiveScale()
		return cursorX / scale - left, top - cursorY / scale
	end

	local function CellAt(x, y)
		if not x or x < 0 or y < 0 or x >= boardPixels or y >= boardPixels then
			return nil
		end
		return Gems.Index(math.floor(y / CELL) + 1, math.floor(x / CELL) + 1)
	end

	field:SetScript("OnMouseDown", function(_, button)
		if button ~= "LeftButton" then
			selected = nil
			Refresh()
			return
		end
		if IsLocked() then
			return
		end
		local x, y = CursorPosition()
		local cell = CellAt(x, y)
		if not cell then
			return
		end
		if selected and selected ~= cell and Gems.IsAdjacent(selected, cell) then
			TrySwap(selected, cell)
			return
		end
		if selected == cell then
			selected = nil
		else
			selected = cell
			PlaySound("gemSelect")
		end
		pressCell, pressX, pressY = cell, x, y
		ResetIdle()
		Refresh()
	end)

	field:SetScript("OnMouseUp", function()
		pressCell = nil
	end)

	-- Dragging a gem towards a neighbor swaps them without a second click.
	local function FollowDrag()
		if not pressCell or IsLocked() then
			pressCell = nil
			return
		end
		if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
			pressCell = nil
			return
		end
		local x, y = CursorPosition()
		if not x then
			return
		end
		local deltaX, deltaY = x - pressX, y - pressY
		if math.max(math.abs(deltaX), math.abs(deltaY)) < DRAG_DISTANCE then
			return
		end
		local row, column = Gems.Position(pressCell)
		if math.abs(deltaX) > math.abs(deltaY) then
			column = column + (deltaX > 0 and 1 or -1)
		else
			row = row + (deltaY > 0 and 1 or -1)
		end
		local from = pressCell
		pressCell = nil
		if row >= 1 and row <= size and column >= 1 and column <= size then
			TrySwap(from, Gems.Index(row, column))
		end
	end

	local function UpdateHover()
		local cell = UI.IsMouseOver(field) and not IsLocked() and CellAt(CursorPosition())
		if cell then
			local x, y = CellCenter(cell)
			hoverTexture:ClearAllPoints()
			hoverTexture:SetPoint("CENTER", field, "TOPLEFT", x, -y)
		end
		hoverTexture:SetShown(cell and true or false)
	end

	field:SetScript("OnUpdate", function(_, delta)
		delta = math.min(delta, MAX_FRAME_TIME)
		clock = clock + delta

		StepAnimations(delta)
		if phase then
			phase.time = phase.time - delta
			if phase.time <= 0 then
				local callback = phase.callback
				phase = nil
				callback()
			end
		end

		FollowDrag()
		UpdateHover()
		UpdateShake(delta)

		if bannerText then
			bannerTime = bannerTime - delta
			if bannerTime <= 0 then
				bannerText = nil
				Refresh()
			end
		end

		if not IsLocked() then
			idleTime = idleTime + delta
			if idleTime >= HINT_DELAY and not hintFirst then
				hintFirst, hintSecond = Gems.FindMove()
			end
			twinkleTime = twinkleTime + delta
			if twinkleTime >= TWINKLE_INTERVAL then
				twinkleTime = 0
				Twinkle()
			end
		end
		UpdateLiveSprites()

		local score = Gems.game.score
		if displayedScore ~= score then
			displayedScore = displayedScore + math.max(1, math.floor((score - displayedScore) * math.min(1, delta * 8)))
			if displayedScore > score then
				displayedScore = score
			end
			scoreValue:SetText(PTT.FormatNumber(displayedScore))
		end
	end)

	-- A move cut short by closing the window is finished without its animations.
	view:HookScript("OnHide", function()
		ClearAnimations()
		Gems.ResolveAll()
		selected, pressCell = nil, nil
		bannerText = nil
		comboFrame:Hide()
		shakeTime = 0
		field:ClearAllPoints()
		field:SetPoint("TOPLEFT", 4, -4)
	end)

	view:HookScript("OnShow", function()
		SyncSprites()
		displayedScore = Gems.game.score
		scoreValue:SetText(PTT.FormatNumber(displayedScore))
		Refresh()
	end)

	SyncSprites()
	displayedScore = Gems.game.score
	scoreValue:SetText(PTT.FormatNumber(displayedScore))
	Refresh()
	return view
end

PTT.RegisterView({ id = "gems", label = "gems", build = BuildGems })
