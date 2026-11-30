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

local CharacterAnim = require(script.Parent:WaitForChild("CharacterAnim"))

local player = Players.LocalPlayer

local FxController = {}

local effectsFolder: Folder
local shakeIntensity = 0
local shakeUntil = 0
local hurtFrame: Frame? = nil
local flashFrame: Frame? = nil
local extraHandlers: { [string]: (data: { [string]: any }) -> () } = {}
local koColor: ColorCorrectionEffect? = nil
local koCameraConn: RBXScriptConnection? = nil

-- Lets other controllers handle server Fx kinds (e.g. EnemyAnim).
function FxController.register(kind: string, handler: (data: { [string]: any }) -> ())
	extraHandlers[kind] = handler
end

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
	local highlight = model:FindFirstChild("SmackOutline")
	if not highlight or not highlight:IsA("Highlight") then
		return
	end
	highlight.FillColor = if strong
		then Color3.fromRGB(255, 40, 40)
		else Color3.fromRGB(255, 200, 60)
	highlight.OutlineColor = if strong
		then Color3.fromRGB(255, 255, 255)
		else Color3.fromRGB(15, 15, 20)
	highlight.FillTransparency = 1
	TweenService
		:Create(highlight, TweenInfo.new(math.max(duration, 0.1), Enum.EasingStyle.Linear), {
			FillTransparency = if strong then 0.3 else 0.6,
		})
		:Play()
	task.delay(duration + 0.06, function()
		if highlight.Parent then
			TweenService:Create(highlight, TweenInfo.new(0.15), { FillTransparency = 1 }):Play()
			highlight.OutlineColor = Color3.fromRGB(15, 15, 20)
		end
	end)
	if strong then
		local root = model:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			FxController.popText(
				root.Position + Vector3.new(0, 8, 0),
				"!",
				Color3.fromRGB(255, 60, 60),
				1.4
			)
		end
	end
end

----------------------------------------------------------------------------
-- Comic impact bursts ("POW!", "SLAP!", "CLANG!")
----------------------------------------------------------------------------

local BURST_WORDS: { [string]: { string } } = {
	HandHit = { "POW!", "BAM!", "WHAM!" },
	NewspaperWhap = { "WHAP!", "THWAP!" },
	FlipFlopSlap = { "SLAP!", "SMACK!", "THWACK!" },
	HeavyHit = { "KA-POW!", "BOOM!", "SMASH!" },
	PlasticBonk = { "BONK!" },
	MilkSplat = { "SPLAT!" },
	MetalClang = { "CLANG!" },
}

function FxController.comicBurst(position: Vector3, word: string, size: number, color: Color3?)
	local holder = anchorAt(position)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(220 * size, 160 * size)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Parent = holder
	local root = Instance.new("Frame")
	root.BackgroundTransparency = 1
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Size = UDim2.fromScale(1, 1)
	root.Rotation = math.random(-15, 15)
	root.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Scale = 0.2
	scale.Parent = root
	-- Jagged starburst: rotated squares stacked around the centre.
	local burstColor = color or Color3.fromRGB(255, 225, 40)
	for i = 0, 5 do
		local ray = Instance.new("Frame")
		ray.AnchorPoint = Vector2.new(0.5, 0.5)
		ray.Position = UDim2.fromScale(0.5, 0.5)
		ray.Size = UDim2.fromScale(0.62, 0.62)
		ray.SizeConstraint = Enum.SizeConstraint.RelativeYY
		ray.Rotation = i * 15
		ray.BackgroundColor3 = burstColor
		ray.BorderSizePixel = 0
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 4
		stroke.Color = Color3.fromRGB(20, 20, 20)
		stroke.Parent = ray
		ray.Parent = root
	end
	local inner = Instance.new("Frame")
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	inner.Position = UDim2.fromScale(0.5, 0.5)
	inner.Size = UDim2.fromScale(0.66, 0.66)
	inner.SizeConstraint = Enum.SizeConstraint.RelativeYY
	inner.BackgroundColor3 = burstColor
	inner.BorderSizePixel = 0
	inner.ZIndex = 2
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = inner
	inner.Parent = root
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(0.95, 0.5)
	label.Font = Enum.Font.LuckiestGuy
	label.TextScaled = true
	label.Text = word
	label.TextColor3 = Color3.fromRGB(230, 40, 40)
	label.ZIndex = 3
	local textStroke = Instance.new("UIStroke")
	textStroke.Thickness = 4
	textStroke.Color = Color3.fromRGB(255, 255, 255)
	textStroke.Parent = label
	label.Parent = root

	TweenService:Create(
		scale,
		TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	):Play()
	task.delay(0.35, function()
		TweenService:Create(
			scale,
			TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Scale = 0 }
		):Play()
	end)
	Debris:AddItem(holder, 0.6)
end

-- Quick full-screen impact frame for big hits.
function FxController.impactFrame(strength: number)
	local frame = flashFrame
	if not frame then
		return
	end
	frame.BackgroundTransparency = 1 - 0.55 * strength
	TweenService:Create(frame, TweenInfo.new(0.12), { BackgroundTransparency = 1 }):Play()
end

-- Neon afterimages while dodging.
function FxController.dodgeTrail(root: BasePart, duration: number)
	local character = root.Parent
	if not character then
		return
	end
	local parts: { BasePart } = {}
	for _, d in character:GetChildren() do
		if d:IsA("BasePart") and d ~= root then
			table.insert(parts, d)
		end
	end
	for _, part in parts do
		part.LocalTransparencyModifier = 0.5
	end
	task.spawn(function()
		for _ = 1, 4 do
			for _, part in parts do
				local ghost = Instance.new("Part")
				ghost.Anchored = true
				ghost.CanCollide = false
				ghost.CanQuery = false
				ghost.CanTouch = false
				ghost.CastShadow = false
				ghost.Material = Enum.Material.Neon
				ghost.Color = Color3.fromRGB(120, 230, 255)
				ghost.Size = part.Size
				ghost.CFrame = part.CFrame
				ghost.Transparency = 0.55
				ghost.Parent = effectsFolder
				TweenService:Create(ghost, TweenInfo.new(0.25), { Transparency = 1 }):Play()
				Debris:AddItem(ghost, 0.3)
			end
			task.wait(duration / 4)
		end
		for _, part in parts do
			part.LocalTransparencyModifier = 0
		end
	end)
end

----------------------------------------------------------------------------
-- Knockout slow-mo camera
----------------------------------------------------------------------------

function FxController.knockOut()
	CharacterAnim.knockOut()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local camera = workspace.CurrentCamera
	local color = koColor
	if color then
		TweenService:Create(color, TweenInfo.new(0.8), { Saturation = -0.7, Contrast = 0.2 }):Play()
	end
	FxController.impactFrame(1)
	FxController.playSound("Defeat", nil, 1, 0.8)
	if not root or not root:IsA("BasePart") then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	local center = root.Position
	local startAngle =
		math.atan2(camera.CFrame.Position.X - center.X, camera.CFrame.Position.Z - center.Z)
	local started = os.clock()
	if koCameraConn then
		koCameraConn:Disconnect()
	end
	koCameraConn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - started
		local angle = startAngle + t * 0.35
		local dist = math.max(14 - t * 2.2, 8)
		local height = math.max(4 - t * 0.6, 1.8)
		local pos = center + Vector3.new(math.sin(angle) * dist, height, math.cos(angle) * dist)
		camera.CFrame = CFrame.lookAt(pos, center + Vector3.new(0, -0.5 - math.min(t, 2) * 0.6, 0))
	end)
end

function FxController.clearKnockOut()
	if koCameraConn then
		koCameraConn:Disconnect()
		koCameraConn = nil
		local camera = workspace.CurrentCamera
		camera.CameraType = Enum.CameraType.Custom
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end
	local color = koColor
	if color then
		TweenService:Create(color, TweenInfo.new(0.4), { Saturation = 0, Contrast = 0 }):Play()
	end
	CharacterAnim.clearKO()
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
			FxController.comicBurst(position, "CLANG!", 1, Color3.fromRGB(200, 205, 215))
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
		local key = if heavy then "HeavyHit" else (data.weaponSound or data.sound)
		local words = BURST_WORDS[key] or BURST_WORDS[data.sound or ""] or BURST_WORDS.HandHit
		local word = words[math.random(1, #words)]
		if heavy then
			FxController.comicBurst(position + Vector3.new(0, 3, 0), word, 1.5)
			FxController.impactFrame(1)
			FxController.shake(1.1, 0.3)
			FxController.hitStop(0.09)
		elseif data.kind == "Uppercut" then
			FxController.comicBurst(
				position + Vector3.new(0, 3, 0),
				"UPPER!",
				1.2,
				Color3.fromRGB(120, 220, 255)
			)
			FxController.impactFrame(0.5)
			FxController.shake(0.6, 0.2)
		else
			if math.random() < 0.6 then
				FxController.comicBurst(position + Vector3.new(0, 2.5, 0), word, 0.8)
			end
			FxController.shake(0.2, 0.08)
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

	KO = function(_data)
		FxController.knockOut()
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
	local flash = frame:Clone()
	flash.BackgroundColor3 = Color3.new(1, 1, 1)
	flash.Parent = gui
	flashFrame = flash
	frame.Interactable = false
	flash.Interactable = false

	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "SmackKOColor"
	cc.Parent = game:GetService("Lighting")
	koColor = cc
end

function FxController.start()
	Remotes.Fx.OnClientEvent:Connect(function(kind: string, data: { [string]: any })
		local handler = HANDLERS[kind] or extraHandlers[kind]
		if handler and typeof(data) == "table" then
			handler(data)
		end
	end)

	player:GetAttributeChangedSignal("FightState"):Connect(function()
		local state = player:GetAttribute("FightState")
		if state == "Victory" then
			task.delay(0.6, function()
				CharacterAnim.play("Victory", 1)
			end)
		elseif state ~= "Defeat" then
			FxController.clearKnockOut()
			if state == "Intro" or state == "Idle" then
				CharacterAnim.stop()
			end
		end
	end)
	player.CharacterAdded:Connect(function()
		FxController.clearKnockOut()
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
