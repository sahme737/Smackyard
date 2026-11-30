--!strict
-- Builds and drives the HUD: arcade fight bars (player / level / enemy),
-- weapon hotbar with Heavy (E) and Dodge (Q) cooldowns, Plastic Caps counter,
-- the backyard level-select panel and the Victory / Defeat modal.
-- Reads replicated player attributes set by the server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local EnemyConfigs = require(Modules:WaitForChild("EnemyConfigs"))
local Remotes = require(Modules:WaitForChild("Remotes"))
local WeaponConfigs = require(Modules:WaitForChild("WeaponConfigs"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))
local FxController = require(script.Parent:WaitForChild("FxController"))
local GameConfig = require(Modules:WaitForChild("GameConfig"))

local player = Players.LocalPlayer

local HudController = {}

local FONT = Enum.Font.LuckiestGuy
local YELLOW = Color3.fromRGB(255, 220, 40)
local DARK = Color3.fromRGB(25, 25, 35)

local gui: ScreenGui
local fightHud: Frame
local playerFill: Frame
local playerHpText: TextLabel
local enemyFill: Frame
local enemyName: TextLabel
local enemyHpText: TextLabel
local levelLabel: TextLabel
local capsLabel: TextLabel
local hotbar: Frame
local slotFrames: { [string]: { frame: TextButton, lock: TextLabel, stroke: UIStroke } } = {}
local heavyCooldown: Frame
local uppercutCooldown: Frame
local dodgeCooldown: Frame
local levelSelect: Frame
local levelCards: { { button: TextButton, status: TextLabel, card: Frame } } = {}
local modal: Frame
local modalTitle: TextLabel
local modalBody: TextLabel
local modalButtons: Frame
local lastModalResult: { [string]: any }? = nil

----------------------------------------------------------------------------
-- Small UI helpers
----------------------------------------------------------------------------

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function stroke(parent: Instance, thickness: number, color: Color3?): UIStroke
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Color = color or Color3.new(0, 0, 0)
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local function frame(parent: Instance, props: { [string]: any }): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	for k, v in props do
		(f :: any)[k] = v
	end
	f.Parent = parent
	return f
end

local function label(parent: Instance, text: string, props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = FONT
	l.Text = text
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextScaled = true
	for k, v in props do
		(l :: any)[k] = v
	end
	local s = Instance.new("UIStroke")
	s.Thickness = 2
	s.Parent = l
	l.Parent = parent
	return l
end

local function button(
	parent: Instance,
	text: string,
	color: Color3,
	props: { [string]: any }
): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = true
	b.BackgroundColor3 = color
	b.Font = FONT
	b.Text = text
	b.TextColor3 = Color3.new(1, 1, 1)
	b.TextScaled = true
	for k, v in props do
		(b :: any)[k] = v
	end
	corner(b, 10)
	stroke(b, 3)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.Parent = b
	local textStroke = Instance.new("UIStroke")
	textStroke.Thickness = 2
	textStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	textStroke.Parent = b
	b.Parent = parent
	return b
end

local function numberAttr(name: string, default: number): number
	local v = player:GetAttribute(name)
	return if typeof(v) == "number" then v else default
end

----------------------------------------------------------------------------
-- Build
----------------------------------------------------------------------------

local function buildHpBar(
	parent: Instance,
	alignRight: boolean,
	color: Color3
): (Frame, TextLabel, TextLabel)
	local container = frame(parent, {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(0.42, 1),
		Position = if alignRight then UDim2.fromScale(1, 0) else UDim2.fromScale(0, 0),
		AnchorPoint = if alignRight then Vector2.new(1, 0) else Vector2.new(0, 0),
	})
	local name = label(container, "", {
		Size = UDim2.fromScale(1, 0.38),
		TextXAlignment = if alignRight then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left,
	})
	local back = frame(container, {
		BackgroundColor3 = DARK,
		Position = UDim2.fromScale(0, 0.42),
		Size = UDim2.fromScale(1, 0.5),
		ClipsDescendants = true,
	})
	corner(back, 6)
	stroke(back, 3)
	local fill = frame(back, {
		BackgroundColor3 = color,
		Size = UDim2.fromScale(1, 1),
		AnchorPoint = if alignRight then Vector2.new(1, 0) else Vector2.new(0, 0),
		Position = if alignRight then UDim2.fromScale(1, 0) else UDim2.fromScale(0, 0),
	})
	corner(fill, 6)
	local shine = Instance.new("UIGradient")
	shine.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(170, 170, 170))
	shine.Rotation = 90
	shine.Parent = fill
	local hpText = label(back, "", {
		Size = UDim2.fromScale(1, 0.8),
		Position = UDim2.fromScale(0, 0.1),
		ZIndex = 3,
	})
	return fill, name, hpText
end

local function buildFightHud()
	fightHud = frame(gui, {
		Name = "FightHud",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.new(0.62, 0, 0, 74),
		Visible = false,
	})
	local nameLabel
	playerFill, nameLabel, playerHpText = buildHpBar(fightHud, false, Color3.fromRGB(70, 220, 90))
	nameLabel.Text = string.upper(player.DisplayName)
	enemyFill, enemyName, enemyHpText = buildHpBar(fightHud, true, Color3.fromRGB(240, 60, 60))

	local levelBox = frame(fightHud, {
		BackgroundColor3 = YELLOW,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.1),
		Size = UDim2.fromScale(0.13, 0.85),
	})
	corner(levelBox, 8)
	stroke(levelBox, 3)
	levelLabel = label(levelBox, "LV 1", {
		Size = UDim2.fromScale(0.9, 0.8),
		Position = UDim2.fromScale(0.05, 0.1),
		TextColor3 = DARK,
	})
end

local function buildCaps()
	local capsFrame = frame(gui, {
		Name = "Caps",
		BackgroundColor3 = DARK,
		BackgroundTransparency = 0.15,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 8),
		Size = UDim2.fromOffset(170, 48),
	})
	corner(capsFrame, 12)
	stroke(capsFrame, 3)
	-- bottle-cap icon
	local cap = frame(capsFrame, {
		BackgroundColor3 = Color3.fromRGB(40, 140, 255),
		Position = UDim2.fromOffset(8, 7),
		Size = UDim2.fromOffset(34, 34),
	})
	corner(cap, 17)
	stroke(cap, 3, Color3.fromRGB(20, 70, 160))
	local inner = frame(cap, {
		BackgroundColor3 = Color3.fromRGB(110, 190, 255),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.5, 0.5),
	})
	corner(inner, 9)
	capsLabel = label(capsFrame, "0", {
		Position = UDim2.fromOffset(50, 6),
		Size = UDim2.new(1, -60, 1, -12),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = YELLOW,
	})
end

local function buildCooldown(parent: Instance, key: string, title: string, order: number): Frame
	local box = frame(parent, {
		BackgroundColor3 = Color3.fromRGB(60, 60, 75),
		Size = UDim2.fromOffset(58, 58),
		LayoutOrder = order,
		ClipsDescendants = true,
	})
	corner(box, 10)
	stroke(box, 3)
	label(
		box,
		key,
		{ Size = UDim2.fromScale(1, 0.6), Position = UDim2.fromScale(0, 0.05), ZIndex = 3 }
	)
	label(box, title, {
		Size = UDim2.fromScale(1, 0.28),
		Position = UDim2.fromScale(0, 0.66),
		TextColor3 = YELLOW,
		ZIndex = 3,
	})
	local overlay = frame(box, {
		Name = "Overlay",
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.35,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		ZIndex = 2,
	})
	return overlay
end

local function buildHotbar()
	hotbar = frame(gui, {
		Name = "Hotbar",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -16),
		Size = UDim2.fromOffset(500, 80),
	})
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.Parent = hotbar

	for i, id in WeaponConfigs.Order do
		local weapon = WeaponConfigs.Weapons[id]
		local slot = Instance.new("TextButton")
		slot.Name = id
		slot.Text = ""
		slot.AutoButtonColor = true
		slot.BackgroundColor3 = Color3.fromRGB(45, 45, 60)
		slot.Size = UDim2.fromOffset(74, 74)
		slot.LayoutOrder = i
		slot.Parent = hotbar
		corner(slot, 12)
		local slotStroke = stroke(slot, 3)
		label(slot, tostring(i), {
			Size = UDim2.fromOffset(20, 20),
			Position = UDim2.fromOffset(5, 3),
			TextColor3 = YELLOW,
		})
		label(slot, weapon.icon, {
			Size = UDim2.new(1, -10, 0.4, 0),
			Position = UDim2.new(0, 5, 0.32, 0),
		})
		local lock = label(slot, "LV " .. weapon.unlockLevel, {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 0.35,
			BackgroundColor3 = Color3.new(0, 0, 0),
			TextColor3 = Color3.fromRGB(200, 200, 200),
			Visible = false,
			ZIndex = 3,
		})
		lock.Text = "BEAT\nLV " .. weapon.unlockLevel
		corner(lock, 12)
		slotFrames[id] = { frame = slot, lock = lock, stroke = slotStroke }
		slot.Activated:Connect(function()
			if lock.Visible then
				return
			end
			FxController.playSound("Click")
			Remotes.Equip:FireServer(id)
		end)
	end

	local spacer = frame(
		hotbar,
		{ BackgroundTransparency = 1, Size = UDim2.fromOffset(10, 10), LayoutOrder = 10 }
	)
	spacer.Name = "Spacer"
	heavyCooldown = buildCooldown(hotbar, "E", "HEAVY", 11)
	uppercutCooldown = buildCooldown(hotbar, "R", "UPPER", 12)
	dodgeCooldown = buildCooldown(hotbar, "Q", "DODGE", 13)
end

local function buildLevelSelect()
	levelSelect = frame(gui, {
		Name = "LevelSelect",
		BackgroundColor3 = DARK,
		BackgroundTransparency = 0.1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -112),
		Size = UDim2.fromOffset(660, 270),
	})
	corner(levelSelect, 16)
	stroke(levelSelect, 4)
	local scale = Instance.new("UIScale")
	scale.Parent = levelSelect
	local function rescale()
		local viewport = workspace.CurrentCamera.ViewportSize
		scale.Scale = math.clamp(math.min(viewport.X / 720, viewport.Y / 620), 0.45, 1)
	end
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	rescale()

	label(levelSelect, "SMACKYARD", {
		Size = UDim2.new(1, 0, 0, 44),
		Position = UDim2.fromOffset(0, 8),
		TextColor3 = YELLOW,
	})
	label(levelSelect, "CLICK SMACK  -  E HEAVY  -  R UPPERCUT  -  Q DODGE  -  1-3 WEAPONS", {
		Size = UDim2.new(1, -40, 0, 18),
		Position = UDim2.fromOffset(20, 52),
		TextColor3 = Color3.fromRGB(200, 200, 210),
	})

	local row = frame(levelSelect, {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(16, 80),
		Size = UDim2.new(1, -32, 1, -96),
	})
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 12)
	layout.Parent = row

	for _, config in EnemyConfigs.Levels do
		local card = frame(row, {
			BackgroundColor3 = config.bannerColor,
			Size = UDim2.new(1 / 3, -8, 1, 0),
		})
		corner(card, 12)
		stroke(card, 3)
		local light = config.bannerColor.R + config.bannerColor.G + config.bannerColor.B > 2.4
		local textColor = if light then DARK else Color3.new(1, 1, 1)
		label(card, "LEVEL " .. config.level, {
			Size = UDim2.new(1, -16, 0, 22),
			Position = UDim2.fromOffset(8, 8),
			TextColor3 = YELLOW,
		})
		local nameLabel = label(card, config.displayName, {
			Size = UDim2.new(1, -16, 0, 40),
			Position = UDim2.fromOffset(8, 32),
			TextColor3 = textColor,
		})
		nameLabel.TextWrapped = true
		local status = label(card, "", {
			Size = UDim2.new(1, -16, 0, 20),
			Position = UDim2.fromOffset(8, 78),
		})
		local startButton =
			button(card, "START LEVEL " .. config.level, Color3.fromRGB(230, 60, 50), {
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -8),
				Size = UDim2.new(1, -16, 0, 44),
			})
		startButton.Activated:Connect(function()
			local cleared = numberAttr("HighestCleared", 0)
			if config.level > cleared + 1 then
				return
			end
			FxController.playSound("Click")
			Remotes.StartLevel:FireServer(config.level)
		end)
		table.insert(levelCards, { button = startButton, status = status, card = card })
	end
end

local function buildModal()
	modal = frame(gui, {
		Name = "ResultModal",
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 10,
	})
	local panel = frame(modal, {
		BackgroundColor3 = DARK,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(520, 330),
		ZIndex = 11,
	})
	corner(panel, 18)
	stroke(panel, 5, YELLOW)
	local scale = Instance.new("UIScale")
	scale.Parent = panel
	local function rescale()
		local viewport = workspace.CurrentCamera.ViewportSize
		scale.Scale = math.clamp(math.min(viewport.X / 580, viewport.Y / 420), 0.45, 1)
	end
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	rescale()

	modalTitle = label(panel, "VICTORY!", {
		Size = UDim2.new(1, -40, 0, 70),
		Position = UDim2.fromOffset(20, 16),
		TextColor3 = YELLOW,
		ZIndex = 12,
	})
	modalBody = label(panel, "", {
		Size = UDim2.new(1, -60, 0, 120),
		Position = UDim2.fromOffset(30, 96),
		ZIndex = 12,
		TextScaled = false,
		TextSize = 26,
		TextWrapped = true,
	})
	modalButtons = frame(panel, {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -20),
		Size = UDim2.new(1, -40, 0, 60),
		ZIndex = 12,
	})
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 12)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = modalButtons
end

----------------------------------------------------------------------------
-- Updates
----------------------------------------------------------------------------

local function setBar(fill: Frame, text: TextLabel, hp: number, maxHp: number)
	local fraction = if maxHp > 0 then math.clamp(hp / maxHp, 0, 1) else 0
	TweenService
		:Create(fill, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = UDim2.fromScale(fraction, 1),
		})
		:Play()
	text.Text = string.format("%d / %d", math.ceil(hp), maxHp)
end

local function refreshBars()
	setBar(playerFill, playerHpText, numberAttr("PlayerHP", 100), numberAttr("PlayerMaxHP", 100))
	setBar(enemyFill, enemyHpText, numberAttr("EnemyHP", 0), numberAttr("EnemyMaxHP", 0))
	local name = player:GetAttribute("EnemyName")
	enemyName.Text = if typeof(name) == "string" then name else ""
	levelLabel.Text = "LV " .. numberAttr("Level", 1)
end

local function refreshCaps()
	capsLabel.Text = tostring(numberAttr("Caps", 0))
end

local function refreshHotbar()
	local cleared = numberAttr("HighestCleared", 0)
	local equipped = player:GetAttribute("Equipped")
	for id, slot in slotFrames do
		local weapon = WeaponConfigs.Weapons[id]
		slot.lock.Visible = weapon.unlockLevel > cleared
		local isEquipped = equipped == id
		slot.stroke.Color = if isEquipped then YELLOW else Color3.new(0, 0, 0)
		slot.stroke.Thickness = if isEquipped then 4 else 3
		slot.frame.BackgroundColor3 = if isEquipped
			then Color3.fromRGB(90, 70, 30)
			else Color3.fromRGB(45, 45, 60)
	end
end

local function refreshLevelSelect()
	local cleared = numberAttr("HighestCleared", 0)
	for i, entry in levelCards do
		if i <= cleared then
			entry.status.Text = "CLEARED!"
			entry.status.TextColor3 = Color3.fromRGB(120, 255, 140)
			entry.button.Text = "REPLAY LV " .. i
			entry.button.BackgroundColor3 = Color3.fromRGB(60, 140, 220)
			entry.button.AutoButtonColor = true
		elseif i == cleared + 1 then
			entry.status.Text = "NEXT FIGHT"
			entry.status.TextColor3 = YELLOW
			entry.button.Text = "START LEVEL " .. i
			entry.button.BackgroundColor3 = Color3.fromRGB(230, 60, 50)
			entry.button.AutoButtonColor = true
		else
			entry.status.Text = "LOCKED"
			entry.status.TextColor3 = Color3.fromRGB(190, 190, 190)
			entry.button.Text = "LOCKED"
			entry.button.BackgroundColor3 = Color3.fromRGB(90, 90, 90)
			entry.button.AutoButtonColor = false
		end
	end
end

local function refreshVisibility()
	local state = player:GetAttribute("FightState")
	local loaded = player:GetAttribute("DataLoaded") == true
	levelSelect.Visible = state == "Idle" and loaded
	fightHud.Visible = state == "Fighting" or state == "Victory" or state == "Defeat"
	hotbar.Visible = state ~= "Intro"
	if state == "Intro" or state == "Fighting" or state == "Idle" then
		modal.Visible = false
	end
end

----------------------------------------------------------------------------
-- Result modal
----------------------------------------------------------------------------

local function hideModalAndWatch()
	modal.Visible = false
	-- If the server ignored the request, bring the modal back.
	task.delay(1.5, function()
		local state = player:GetAttribute("FightState")
		if (state == "Victory" or state == "Defeat") and lastModalResult then
			modal.Visible = true
		end
	end)
end

local function showResult(result: { [string]: any })
	lastModalResult = result
	for _, child in modalButtons:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	local level: number = result.level or 1

	local function addButton(text: string, color: Color3, order: number, onClick: () -> ())
		local b = button(modalButtons, text, color, {
			Size = UDim2.new(0, 150, 1, 0),
			LayoutOrder = order,
			ZIndex = 13,
		})
		b.Activated:Connect(function()
			FxController.playSound("Click")
			onClick()
		end)
	end

	if result.result == "Victory" then
		FxController.playSound("Victory", nil, 1)
		local lines = { string.format("+%d PLASTIC CAPS", result.caps or 0) }
		if result.unlockedWeapon then
			table.insert(lines, "UNLOCKED: " .. string.upper(result.unlockedWeapon) .. "!")
			table.insert(lines, "(auto-equipped - swap on the hotbar)")
		end
		if result.isFinal then
			modalTitle.Text = "MVP COMPLETE!"
			table.insert(lines, "MORE YARDS COMING SOON")
		else
			modalTitle.Text = "VICTORY!"
		end
		modalTitle.TextColor3 = YELLOW
		modalBody.Text = table.concat(lines, "\n")
		if not result.isFinal then
			addButton("NEXT LEVEL", Color3.fromRGB(230, 60, 50), 1, function()
				hideModalAndWatch()
				Remotes.StartLevel:FireServer(level + 1)
			end)
		end
		addButton("REPLAY", Color3.fromRGB(60, 140, 220), 2, function()
			hideModalAndWatch()
			Remotes.StartLevel:FireServer(level)
		end)
	else
		FxController.playSound("Defeat", nil, 1)
		modalTitle.Text = "SMACKED DOWN!"
		modalTitle.TextColor3 = Color3.fromRGB(255, 80, 80)
		modalBody.Text = "The trash talked back.\nShake it off and go again."
		addButton("RETRY LEVEL", Color3.fromRGB(230, 60, 50), 1, function()
			hideModalAndWatch()
			Remotes.StartLevel:FireServer(level)
		end)
	end
	addButton("BACK TO YARD", Color3.fromRGB(90, 90, 100), 3, function()
		lastModalResult = nil
		modal.Visible = false
		Remotes.ReturnToYard:FireServer()
	end)

	modal.Visible = true
	local panel = modalTitle.Parent :: Frame
	local pop = panel:FindFirstChildOfClass("UIScale")
	if pop then
		local target = pop.Scale
		pop.Scale = target * 0.6
		TweenService
			:Create(pop, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Scale = target,
			})
			:Play()
	end
end

----------------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------------

function HudController.init()
	gui = Instance.new("ScreenGui")
	gui.Name = "SmackyardHUD"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 10
	gui.Parent = player:WaitForChild("PlayerGui")

	buildFightHud()
	buildCaps()
	buildHotbar()
	buildLevelSelect()
	buildModal()
end

function HudController.start()
	for _, name in { "PlayerHP", "PlayerMaxHP", "EnemyHP", "EnemyMaxHP", "EnemyName", "Level" } do
		player:GetAttributeChangedSignal(name):Connect(refreshBars)
	end
	player:GetAttributeChangedSignal("Caps"):Connect(function()
		refreshCaps()
		local pop = Instance.new("UIScale")
		pop.Scale = 1.4
		pop.Parent = capsLabel
		TweenService:Create(pop, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		task.delay(0.35, function()
			pop:Destroy()
		end)
	end)
	player:GetAttributeChangedSignal("HighestCleared"):Connect(function()
		refreshHotbar()
		refreshLevelSelect()
	end)
	player:GetAttributeChangedSignal("Equipped"):Connect(refreshHotbar)
	player:GetAttributeChangedSignal("FightState"):Connect(refreshVisibility)
	player:GetAttributeChangedSignal("DataLoaded"):Connect(refreshVisibility)

	Remotes.FightResult.OnClientEvent:Connect(function(result)
		if typeof(result) == "table" then
			showResult(result)
		end
	end)

	-- Cooldown overlays (local prediction of the server's cooldowns).
	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		local heavyLeft = math.max(ClientState.heavyReadyAt - now, 0) / GameConfig.HEAVY_COOLDOWN
		local dodgeLeft = math.max(ClientState.dodgeReadyAt - now, 0) / GameConfig.DODGE_COOLDOWN
		local upperLeft = math.max(ClientState.uppercutReadyAt - now, 0)
			/ GameConfig.UPPERCUT_COOLDOWN
		uppercutCooldown.Size = UDim2.fromScale(1, upperLeft)
		heavyCooldown.Size = UDim2.fromScale(1, heavyLeft)
		dodgeCooldown.Size = UDim2.fromScale(1, dodgeLeft)
	end)

	refreshBars()
	refreshCaps()
	refreshHotbar()
	refreshLevelSelect()
	refreshVisibility()
end

return HudController
