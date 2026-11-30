--!strict
-- Client-side juice: positional SFX, particle bursts, screen shake, hit-stop,
-- damage numbers, attack telegraphs, hurt flashes and enemy defeat effects.
-- Driven by the server's "Fx" remote and called directly by other controllers.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Remotes = require(Modules:WaitForChild("Remotes"))
local SoundIds = require(Modules:WaitForChild("SoundIds"))

local player = Players.LocalPlayer

local FxController = {}

local effectsFolder: Folder
local shakeIntensity = 0
local shakeUntil = 0
local hurtFrame: Frame? = nil

----------------------------------------------------------------------------
-- Sound
----------------------------------------------------------------------------

local function anchorAt(position: Vector3): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.CFrame = CFrame.new(position)
	p.Parent = effectsFolder
	return p
end

function FxController.playSound(name: string, position: Vector3?, volume: number?, pitch: number?)
	local id = (SoundIds :: any)[name]
	if typeof(id) ~= "string" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume or 0.8
	sound.PlaybackSpeed = (pitch or 1) * (0.92 + math.random() * 0.16)
	if position then
		local holder = anchorAt(position)
		sound.RollOffMaxDistance = 250
		sound.Parent = holder
		Debris:AddItem(holder, 4)
	else
		sound.Parent = effectsFolder
		Debris:AddItem(sound, 4)
	end
	sound:Play()
end

----------------------------------------------------------------------------
-- Camera shake + hit-stop
----------------------------------------------------------------------------

function FxController.shake(intensity: number, duration: number)
	shakeIntensity = math.max(shakeIntensity, intensity)
	shakeUntil = math.max(shakeUntil, os.clock() + duration)
end

-- Freezes the local character's animations for a beat to sell big impacts.
function FxController.hitStop(duration: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return
	end
	local tracks = animator:GetPlayingAnimationTracks()
	for _, track in tracks do
		track:AdjustSpeed(0)
	end
	task.delay(duration, function()
		for _, track in tracks do
			track:AdjustSpeed(1)
		end
	end)
end

----------------------------------------------------------------------------
-- Particles
----------------------------------------------------------------------------

type BurstOptions = {
	color: Color3,
	count: number,
	speed: NumberRange?,
	size: number?,
	lifetime: number?,
	texture: string?,
	gravity: number?,
}

function FxController.burst(position: Vector3, options: BurstOptions)
	local holder = anchorAt(position)
	local attachment = Instance.new("Attachment")
	attachment.Parent = holder
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = options.texture or "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(options.color)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, options.size or 0.6),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	local life = options.lifetime or 0.5
	emitter.Lifetime = NumberRange.new(life * 0.6, life)
	emitter.Speed = options.speed or NumberRange.new(15, 30)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0, -(options.gravity or 40), 0)
	emitter.Drag = 2
	emitter.Rate = 0
	emitter.LightEmission = 0.3
	emitter.Parent = attachment
	emitter:Emit(options.count)
	Debris:AddItem(holder, life + 0.5)
end

local MATERIAL_COLORS: { [string]: Color3 } = {
	Plastic = Color3.fromRGB(140, 210, 255),
	Carton = Color3.fromRGB(255, 255, 245),
	Metal = Color3.fromRGB(255, 220, 120),
}

-- Expanding ring on the ground.
function FxController.shockwave(position: Vector3, radius: number, color: Color3?)
	local ring = Instance.new("Part")
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.Material = Enum.Material.Neon
	ring.Color = color or Color3.fromRGB(255, 255, 255)
	ring.Transparency = 0.3
	ring.Size = Vector3.new(0.2, 1, 1)
	ring.CFrame = CFrame.new(position.X, position.Y - 3.5, position.Z)
		* CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = effectsFolder
	TweenService
		:Create(ring, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.2, radius * 2, radius * 2),
			Transparency = 1,
		})
		:Play()
	Debris:AddItem(ring, 0.5)
end

-- Big white sphere splash (milk carton bursting).
local function splash(position: Vector3, color: Color3, size: number)
	local ball = Instance.new("Part")
	ball.Shape = Enum.PartType.Ball
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.Color = color
	ball.Material = Enum.Material.SmoothPlastic
	ball.Size = Vector3.new(2, 2, 2)
	ball.CFrame = CFrame.new(position)
	ball.Parent = effectsFolder
	TweenService
		:Create(ball, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(size, size * 0.6, size),
			Transparency = 1,
		})
		:Play()
	Debris:AddItem(ball, 0.5)
end

----------------------------------------------------------------------------
-- Floating text
----------------------------------------------------------------------------

function FxController.popText(position: Vector3, text: string, color: Color3, scale: number?)
	local holder = anchorAt(position + Vector3.new(math.random() * 2 - 1, 1, math.random() * 2 - 1))
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(160, 60)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Parent = holder
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.LuckiestGuy
	label.Text = text
	label.TextColor3 = color
	label.TextScaled = true
	label.TextStrokeTransparency = 0
	label.Parent = gui
	local s = scale or 1
	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 0.2
	uiScale.Parent = label
	TweenService
		:Create(uiScale, TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = s,
		})
		:Play()
	TweenService:Create(gui, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		StudsOffset = Vector3.new(0, 3, 0),
	}):Play()
	task.delay(0.45, function()
		TweenService
			:Create(
				label,
				TweenInfo.new(0.35),
				{ TextTransparency = 1, TextStrokeTransparency = 1 }
			)
			:Play()
	end)
	Debris:AddItem(holder, 0.9)
end

----------------------------------------------------------------------------
-- Telegraph highlight
----------------------------------------------------------------------------

function FxController.telegraph(model: Instance, duration: number, strong: boolean)
	if not model or not model.Parent then
		return
	end
	local highlight = Instance.new("Highlight")
	highlight.FillColor = if strong
		then Color3.fromRGB(255, 40, 40)
		else Color3.fromRGB(255, 200, 60)
	highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
	highlight.FillTransparency = 1
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = model
	TweenService
		:Create(highlight, TweenInfo.new(math.max(duration, 0.1), Enum.EasingStyle.Linear), {
			FillTransparency = if strong then 0.25 else 0.55,
		})
		:Play()
	Debris:AddItem(highlight, duration + 0.08)
	if strong then
		local root = model:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			FxController.popText(
				root.Position + Vector3.new(0, 7, 0),
				"!",
				Color3.fromRGB(255, 60, 60),
				1.3
			)
		end
	end
end

----------------------------------------------------------------------------
-- Hurt flash
----------------------------------------------------------------------------

function FxController.hurtFlash()
	local frame = hurtFrame
	if not frame then
		return
	end
	frame.BackgroundTransparency = 0.55
	TweenService:Create(frame, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
end

----------------------------------------------------------------------------
-- Server Fx dispatch
----------------------------------------------------------------------------

local HANDLERS: { [string]: (data: { [string]: any }) -> () } = {
	Sound = function(data)
		FxController.playSound(data.sound, data.position)
	end,

	Hit = function(data)
		local position: Vector3 = data.position
		if data.blocked then
			FxController.playSound("MetalClang", position, 1, 1.3)
			FxController.burst(position, {
				color = Color3.fromRGB(255, 240, 150),
				count = 18,
				speed = NumberRange.new(20, 40),
			})
			FxController.popText(position, "CLANG!", Color3.fromRGB(200, 200, 210), 1.1)
			FxController.shake(0.25, 0.12)
			return
		end
		local heavy = data.heavy == true
		FxController.playSound(
			data.sound,
			position,
			if heavy then 1 else 0.8,
			if heavy then 0.85 else 1
		)
		if data.weaponSound then
			FxController.playSound(data.weaponSound, position, 0.6)
		end
		local color = MATERIAL_COLORS[data.material or ""] or Color3.new(1, 1, 1)
		FxController.burst(position, {
			color = color,
			count = if heavy then 40 else 12,
			speed = if heavy then NumberRange.new(30, 60) else NumberRange.new(15, 30),
			size = if heavy then 0.9 else 0.5,
		})
		if typeof(data.damage) == "number" then
			FxController.popText(
				position + Vector3.new(0, 2, 0),
				tostring(data.damage),
				if heavy then Color3.fromRGB(255, 80, 40) else Color3.fromRGB(255, 240, 90),
				if heavy then 1.4 else 1
			)
		end
		if heavy then
			FxController.popText(
				position + Vector3.new(0, 4, 0),
				"SMACK!",
				Color3.fromRGB(255, 255, 255),
				1.6
			)
			FxController.shake(1, 0.3)
			FxController.hitStop(0.09)
		else
			FxController.shake(0.15, 0.08)
		end
	end,

	GuardBreak = function(data)
		FxController.playSound("MetalClang", data.position, 1, 0.7)
		FxController.popText(
			data.position + Vector3.new(0, 6, 0),
			"GUARD BREAK!",
			Color3.fromRGB(255, 120, 40),
			1.5
		)
		FxController.shake(0.6, 0.2)
	end,

	PlayerHurt = function(data)
		FxController.playSound("PlayerHurt", data.position, 0.7)
		FxController.hurtFlash()
		FxController.shake(math.clamp((data.damage or 5) / 20, 0.2, 0.8), 0.18)
		FxController.burst(data.position, { color = Color3.fromRGB(255, 90, 90), count = 10 })
	end,

	Dodged = function(data)
		FxController.popText(
			data.position + Vector3.new(0, 3, 0),
			"DODGED!",
			Color3.fromRGB(120, 255, 200),
			1
		)
	end,

	Telegraph = function(data)
		FxController.telegraph(data.model, data.duration or 0.3, data.strong == true)
	end,

	Shockwave = function(data)
		FxController.shockwave(data.position, data.radius or 6)
		FxController.shake(0.35, 0.15)
	end,

	Defeat = function(data)
		local position: Vector3 = data.position
		FxController.playSound(data.sound, position, 1)
		FxController.shake(1.2, 0.4)
		FxController.hitStop(0.12)
		if data.enemyId == "WaterBottle" then
			FxController.burst(position, {
				color = Color3.fromRGB(120, 200, 255),
				count = 60,
				speed = NumberRange.new(25, 55),
			})
			FxController.popText(
				position + Vector3.new(0, 5, 0),
				"CRUSHED!",
				Color3.fromRGB(120, 200, 255),
				1.8
			)
		elseif data.enemyId == "MilkCarton" then
			splash(position, Color3.fromRGB(255, 255, 250), 16)
			FxController.burst(position, {
				color = Color3.fromRGB(255, 255, 250),
				count = 90,
				speed = NumberRange.new(20, 50),
				size = 1.2,
				lifetime = 0.9,
				gravity = 80,
			})
			FxController.popText(
				position + Vector3.new(0, 5, 0),
				"SPLAT!",
				Color3.fromRGB(255, 255, 255),
				1.8
			)
		else
			FxController.burst(position, {
				color = Color3.fromRGB(255, 210, 100),
				count = 70,
				speed = NumberRange.new(30, 60),
			})
			FxController.burst(position, {
				color = Color3.fromRGB(120, 120, 120),
				count = 25,
				texture = "rbxasset://textures/particles/smoke_main.dds",
				size = 3,
				lifetime = 1.2,
				gravity = -5,
				speed = NumberRange.new(4, 10),
			})
			FxController.popText(
				position + Vector3.new(0, 5, 0),
				"TAKEN OUT!",
				Color3.fromRGB(255, 80, 80),
				1.8
			)
		end
	end,
}

function FxController.init()
	effectsFolder = Instance.new("Folder")
	effectsFolder.Name = "SmackyardEffects"
	effectsFolder.Parent = workspace

	local gui = Instance.new("ScreenGui")
	gui.Name = "SmackyardHurt"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.fromRGB(255, 0, 0)
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Active = false
	frame.Parent = gui
	hurtFrame = frame
end

function FxController.start()
	Remotes.Fx.OnClientEvent:Connect(function(kind: string, data: { [string]: any })
		local handler = HANDLERS[kind]
		if handler and typeof(data) == "table" then
			handler(data)
		end
	end)

	RunService:BindToRenderStep("SmackyardShake", Enum.RenderPriority.Camera.Value + 1, function()
		local now = os.clock()
		if now >= shakeUntil or shakeIntensity <= 0 then
			shakeIntensity = 0
			return
		end
		local camera = workspace.CurrentCamera
		local remaining = (shakeUntil - now)
		local amount = shakeIntensity * math.clamp(remaining * 4, 0, 1)
		camera.CFrame *= CFrame.Angles(
			math.rad((math.random() - 0.5) * 2 * amount),
			math.rad((math.random() - 0.5) * 2 * amount),
			math.rad((math.random() - 0.5) * 1.5 * amount)
		) + Vector3.new(
			(math.random() - 0.5) * amount * 0.6,
			(math.random() - 0.5) * amount * 0.6,
			0
		)
	end)
end

return FxController
