--!strict
-- Client half of the Mortal Kombat-style walkout: Scriptable camera framing
-- the garage door at a low dramatic angle, the comic title-card slam, the
-- [Skip Intro] button and the "FIGHT!" flash when control returns.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local EnemyConfigs = require(Modules:WaitForChild("EnemyConfigs"))
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local Remotes = require(Modules:WaitForChild("Remotes"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))
local FxController = require(script.Parent:WaitForChild("FxController"))

local player = Players.LocalPlayer

local IntroController = {}

local gui: ScreenGui
local banner: Frame
local bannerName: TextLabel
local bannerTagline: TextLabel
local bannerLevel: TextLabel
local bannerScale: UIScale
local flash: Frame
local skipButton: TextButton
local fightLabel: TextLabel
local fightScale: UIScale
local letterboxTop: Frame
local letterboxBottom: Frame

local cutsceneId = 0
local cameraTween: Tween? = nil
local depthOfField: DepthOfFieldEffect? = nil

----------------------------------------------------------------------------
-- Controls
----------------------------------------------------------------------------

local function getControls(): any?
	local ok, controls = pcall(function()
		local playerScripts = player:WaitForChild("PlayerScripts")
		local playerModule =
			require(playerScripts:WaitForChild("PlayerModule") :: ModuleScript) :: any
		return playerModule:GetControls()
	end)
	return if ok then controls else nil
end

local function setControlsEnabled(enabled: boolean)
	local controls = getControls()
	if controls then
		if enabled then
			controls:Enable()
		else
			controls:Disable()
		end
	end
end

----------------------------------------------------------------------------
-- UI
----------------------------------------------------------------------------

local function stroke(parent: Instance, thickness: number, color: Color3?)
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Color = color or Color3.new(0, 0, 0)
	s.Parent = parent
	return s
end

local function buildUi()
	gui = Instance.new("ScreenGui")
	gui.Name = "SmackyardIntro"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Cinematic letterbox bars
	letterboxTop = Instance.new("Frame")
	letterboxTop.BackgroundColor3 = Color3.new(0, 0, 0)
	letterboxTop.BorderSizePixel = 0
	letterboxTop.Size = UDim2.new(1, 0, 0.1, 0)
	letterboxTop.Position = UDim2.fromScale(0, -0.1)
	letterboxTop.Parent = gui
	letterboxBottom = letterboxTop:Clone()
	letterboxBottom.AnchorPoint = Vector2.new(0, 1)
	letterboxBottom.Position = UDim2.fromScale(0, 1.1)
	letterboxBottom.Parent = gui

	flash = Instance.new("Frame")
	flash.BackgroundColor3 = Color3.new(1, 1, 1)
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.Size = UDim2.fromScale(1, 1)
	flash.ZIndex = 5
	flash.Interactable = false
	flash.Parent = gui

	-- Title card banner (skewed comic panel)
	banner = Instance.new("Frame")
	banner.Name = "TitleCard"
	banner.AnchorPoint = Vector2.new(0.5, 0.5)
	banner.Position = UDim2.fromScale(0.5, 0.62)
	banner.Size = UDim2.new(1.2, 0, 0.26, 0)
	banner.Rotation = -4
	banner.BorderSizePixel = 0
	banner.Visible = false
	banner.ZIndex = 3
	banner.Parent = gui
	stroke(banner, 6)
	bannerScale = Instance.new("UIScale")
	bannerScale.Parent = banner
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(180, 180, 180))
	gradient.Rotation = 90
	gradient.Parent = banner

	bannerLevel = Instance.new("TextLabel")
	bannerLevel.BackgroundColor3 = Color3.fromRGB(255, 220, 40)
	bannerLevel.BorderSizePixel = 0
	bannerLevel.AnchorPoint = Vector2.new(0.5, 0.5)
	bannerLevel.Position = UDim2.fromScale(0.5, 0)
	bannerLevel.Size = UDim2.fromScale(0.16, 0.28)
	bannerLevel.Font = Enum.Font.LuckiestGuy
	bannerLevel.TextScaled = true
	bannerLevel.TextColor3 = Color3.new(0, 0, 0)
	bannerLevel.ZIndex = 4
	bannerLevel.Parent = banner
	stroke(bannerLevel, 4)

	bannerName = Instance.new("TextLabel")
	bannerName.BackgroundTransparency = 1
	bannerName.Position = UDim2.fromScale(0.1, 0.12)
	bannerName.Size = UDim2.fromScale(0.8, 0.55)
	bannerName.Font = Enum.Font.LuckiestGuy
	bannerName.TextScaled = true
	bannerName.TextColor3 = Color3.new(1, 1, 1)
	bannerName.ZIndex = 4
	bannerName.Parent = banner
	stroke(bannerName, 4)

	bannerTagline = Instance.new("TextLabel")
	bannerTagline.BackgroundTransparency = 1
	bannerTagline.Position = UDim2.fromScale(0.15, 0.66)
	bannerTagline.Size = UDim2.fromScale(0.7, 0.28)
	bannerTagline.Font = Enum.Font.Bangers
	bannerTagline.TextScaled = true
	bannerTagline.TextColor3 = Color3.fromRGB(255, 230, 60)
	bannerTagline.ZIndex = 4
	bannerTagline.Parent = banner
	stroke(bannerTagline, 3)

	-- FIGHT!
	fightLabel = Instance.new("TextLabel")
	fightLabel.BackgroundTransparency = 1
	fightLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	fightLabel.Position = UDim2.fromScale(0.5, 0.42)
	fightLabel.Size = UDim2.fromScale(0.7, 0.25)
	fightLabel.Font = Enum.Font.LuckiestGuy
	fightLabel.Text = "FIGHT!"
	fightLabel.TextScaled = true
	fightLabel.TextColor3 = Color3.fromRGB(255, 220, 40)
	fightLabel.Visible = false
	fightLabel.ZIndex = 6
	fightLabel.Parent = gui
	stroke(fightLabel, 6, Color3.fromRGB(180, 20, 20))
	fightScale = Instance.new("UIScale")
	fightScale.Parent = fightLabel

	-- [Skip Intro]
	skipButton = Instance.new("TextButton")
	skipButton.Name = "SkipIntro"
	skipButton.AnchorPoint = Vector2.new(1, 1)
	skipButton.Position = UDim2.new(1, -24, 1, -24)
	skipButton.Size = UDim2.fromOffset(170, 52)
	skipButton.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	skipButton.BackgroundTransparency = 0.2
	skipButton.Font = Enum.Font.LuckiestGuy
	skipButton.Text = "SKIP INTRO  >>"
	skipButton.TextColor3 = Color3.new(1, 1, 1)
	skipButton.TextSize = 22
	skipButton.ZIndex = 7
	skipButton.Visible = false
	skipButton.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = skipButton
	stroke(skipButton, 2, Color3.new(1, 1, 1))
end

local function setLetterbox(show: boolean)
	local info = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService
		:Create(letterboxTop, info, { Position = UDim2.fromScale(0, if show then 0 else -0.1) })
		:Play()
	TweenService
		:Create(letterboxBottom, info, { Position = UDim2.fromScale(0, if show then 1 else 1.1) })
		:Play()
end

local function showTitleCard(level: number)
	local config = EnemyConfigs.get(level)
	if not config then
		return
	end
	banner.BackgroundColor3 = config.bannerColor
	bannerName.Text = config.displayName
	bannerTagline.Text = '"' .. config.tagline .. '"'
	bannerLevel.Text = "LEVEL " .. level
	-- Darker text on light banners (milk carton)
	local light = config.bannerColor.R + config.bannerColor.G + config.bannerColor.B > 2.4
	bannerName.TextColor3 = if light then Color3.fromRGB(30, 60, 160) else Color3.new(1, 1, 1)

	banner.Visible = true
	bannerScale.Scale = 3
	banner.Rotation = -18
	TweenService
		:Create(bannerScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1,
		})
		:Play()
	TweenService
		:Create(banner, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Rotation = -4,
		})
		:Play()
	-- Freeze-frame flash
	flash.BackgroundTransparency = 0.1
	TweenService:Create(flash, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
	FxController.playSound("TitleSlam", nil, 1, 0.8)
	FxController.shake(0.8, 0.25)
end

local function showFight()
	fightLabel.Visible = true
	fightLabel.TextTransparency = 0
	fightScale.Scale = 0.2
	FxController.playSound("Fight", nil, 1)
	TweenService
		:Create(fightScale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1,
		})
		:Play()
	task.delay(0.7, function()
		local fade = TweenService:Create(fightLabel, TweenInfo.new(0.3), { TextTransparency = 1 })
		fade:Play()
		fade.Completed:Wait()
		fightLabel.Visible = false
	end)
end

----------------------------------------------------------------------------
-- Camera
----------------------------------------------------------------------------

local function tweenCamera(goal: CFrame, duration: number)
	if cameraTween then
		cameraTween:Cancel()
	end
	local tween = TweenService:Create(
		workspace.CurrentCamera,
		TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
		{ CFrame = goal }
	)
	cameraTween = tween
	tween:Play()
end

local function endCutscene()
	cutsceneId += 1
	ClientState.inCutscene = false
	if cameraTween then
		cameraTween:Cancel()
		cameraTween = nil
	end
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Custom
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
	setControlsEnabled(true)
	skipButton.Visible = false
	banner.Visible = false
	setLetterbox(false)
	if depthOfField then
		depthOfField.Enabled = false
	end
	local id = cutsceneId
	task.delay(1.2, function()
		-- Disable the cutscene UI entirely so it can never swallow clicks.
		if cutsceneId == id and not ClientState.inCutscene then
			gui.Enabled = false
		end
	end)
end

local function onIntroStart(level: number, _enemyModel: Model?, info: { [string]: any })
	cutsceneId += 1
	local id = cutsceneId
	FxController.clearKnockOut()
	ClientState.inCutscene = true
	gui.Enabled = true
	local character = player.Character
	if character and typeof(info.playerSpawn) == "CFrame" then
		character:PivotTo(info.playerSpawn)
	end
	if depthOfField then
		depthOfField.Enabled = true
	end
	banner.Visible = false
	fightLabel.Visible = false
	skipButton.Visible = true
	setLetterbox(true)
	setControlsEnabled(false)

	local center: Vector3 = info.center
	local door: Vector3 = info.doorPosition
	local side: Vector3 = info.playerSide
	local mark: Vector3 = info.enemyMark
	local right = side:Cross(Vector3.yAxis).Unit

	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	-- Shot 1: low angle from the yard, looking up at the garage door.
	local shot1Pos = center + side * 4 + right * 7 + Vector3.new(0, 1.8, 0)
	camera.CFrame = CFrame.lookAt(shot1Pos, door + Vector3.new(0, 4, 0))
	-- Shot 2: push in on the enemy at centre ring (slow creep, low angle).
	local shot2Pos = mark + side * 15 + right * 4 + Vector3.new(0, 2.2, 0)
	local shot2 = CFrame.lookAt(shot2Pos, mark + Vector3.new(0, 6, 0))
	local shot3Pos = mark + side * 11 + right * 2.5 + Vector3.new(0, 2.5, 0)
	local shot3 = CFrame.lookAt(shot3Pos, mark + Vector3.new(0, 6.5, 0))

	tweenCamera(
		CFrame.lookAt(shot1Pos + Vector3.new(0, 0.5, 0), door + Vector3.new(0, 5, 0)),
		GameConfig.INTRO_DOOR_OPEN
	)
	task.delay(GameConfig.INTRO_DOOR_OPEN, function()
		if cutsceneId == id then
			tweenCamera(shot2, GameConfig.INTRO_WALK_END - GameConfig.INTRO_DOOR_OPEN)
		end
	end)
	task.delay(GameConfig.INTRO_WALK_END, function()
		if cutsceneId == id then
			tweenCamera(shot3, GameConfig.INTRO_FIGHT - GameConfig.INTRO_WALK_END)
		end
	end)
	task.delay(GameConfig.INTRO_TITLE_CARD, function()
		if cutsceneId == id then
			showTitleCard(level)
		end
	end)
end

local function onFightStart()
	endCutscene()
	showFight()
end

function IntroController.init()
	buildUi()
	local dof = Instance.new("DepthOfFieldEffect")
	dof.Name = "SmackIntroDOF"
	dof.FarIntensity = 0.35
	dof.NearIntensity = 0
	dof.FocusDistance = 14
	dof.InFocusRadius = 12
	dof.Enabled = false
	dof.Parent = game:GetService("Lighting")
	depthOfField = dof
end

function IntroController.start()
	Remotes.IntroStart.OnClientEvent:Connect(onIntroStart)
	Remotes.FightStart.OnClientEvent:Connect(onFightStart)
	skipButton.Activated:Connect(function()
		if ClientState.inCutscene then
			FxController.playSound("Click")
			skipButton.Visible = false
			Remotes.SkipIntro:FireServer()
		end
	end)
	-- If a fight ends abnormally (respawn) make sure we never stay stuck.
	player:GetAttributeChangedSignal("FightState"):Connect(function()
		local state = player:GetAttribute("FightState")
		if state ~= "Intro" and ClientState.inCutscene then
			endCutscene()
		end
	end)
	player.CharacterAdded:Connect(function()
		if ClientState.inCutscene then
			endCutscene()
		end
	end)
end

return IntroController
