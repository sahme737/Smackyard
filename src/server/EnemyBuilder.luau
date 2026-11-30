--!strict
-- Builds the buff trash enemies out of parts. Each enemy is a custom Humanoid
-- rig: an invisible HumanoidRootPart, a "Core" (joined by the Torso Motor6D so
-- the whole upper body can lean, bob and spin) carrying the body, and Motor6D
-- shoulders, elbows and hips. Muscles and gloves use ellipsoid SpecialMeshes
-- for smooth, rounded cartoon shapes; faces and labels are drawn with
-- SurfaceGuis. All animation happens client-side (EnemyVisuals), so motion is
-- smooth at render rate. No uploaded meshes, images or animations needed.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnemyConfigs = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("EnemyConfigs"))

type EnemyConfig = EnemyConfigs.EnemyConfig

export type Rig = {
	model: Model,
	root: BasePart,
	core: BasePart,
	humanoid: Humanoid,
	body: BasePart,
	motors: { [string]: Motor6D },
	baseC0: { [string]: CFrame },
	align: AlignOrientation,
	cap: BasePart?,
	lid: BasePart?,
	radius: number, -- horizontal hit radius
	ragdoll: { Instance }?,
}

local EnemyBuilder = {}

EnemyBuilder.RAGDOLL_GROUP = "EnemyRagdoll"

local SKIN = Color3.fromRGB(255, 198, 150)
local GLOVE = Color3.fromRGB(250, 250, 250)
local BLACK = Color3.fromRGB(20, 20, 24)
local WHITE = Color3.fromRGB(255, 255, 255)
local ROOT_HEIGHT = 4
local LEG_LENGTH = 2.6
local VERTICAL = CFrame.Angles(0, 0, math.rad(90)) -- turns a cylinder's X axis upright
local LIMB_JOINTS =
	{ "RightShoulder", "LeftShoulder", "RightElbow", "LeftElbow", "RightHip", "LeftHip" }

----------------------------------------------------------------------------
-- Part helpers
----------------------------------------------------------------------------

type PieceProps = {
	name: string,
	size: Vector3,
	color: Color3,
	shape: Enum.PartType?,
	material: Enum.Material?,
	transparency: number?,
	collide: boolean?,
	ellipsoid: boolean?,
	reflectance: number?,
}

local function piece(model: Instance, props: PieceProps): Part
	local part = Instance.new("Part")
	part.Name = props.name
	if props.shape then
		part.Shape = props.shape
	end
	part.Size = props.size
	part.Color = props.color
	part.Material = props.material or Enum.Material.SmoothPlastic
	part.Transparency = props.transparency or 0
	part.Reflectance = props.reflectance or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = props.collide == true
	part.CanQuery = props.collide == true
	part.CanTouch = false
	part.Massless = true
	part.Anchored = false
	part.CollisionGroup = EnemyBuilder.RAGDOLL_GROUP
	if props.ellipsoid then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
	end
	part.Parent = model
	return part
end

-- Smooth ellipsoid of any proportions.
local function blob(
	model: Instance,
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material?
): Part
	return piece(
		model,
		{ name = name, size = size, color = color, material = material, ellipsoid = true }
	)
end

local function weld(part0: BasePart, part1: BasePart, c0: CFrame)
	local w = Instance.new("Weld")
	w.Name = "Weld_" .. part1.Name
	w.Part0 = part0
	w.Part1 = part1
	w.C0 = c0
	w.Parent = part1
end

local function motor(
	rig: Rig,
	name: string,
	part0: BasePart,
	part1: BasePart,
	c0: CFrame,
	c1: CFrame
)
	local m = Instance.new("Motor6D")
	m.Name = name
	m.Part0 = part0
	m.Part1 = part1
	m.C0 = c0
	m.C1 = c1
	m.Parent = part0
	rig.motors[name] = m
	rig.baseC0[name] = c0
end

----------------------------------------------------------------------------
-- Limbs
----------------------------------------------------------------------------

-- Buff cartoon arm: deltoid + upper arm + bicep on the shoulder motor,
-- forearm + big white cartoon glove on the elbow motor.
local function buildArm(
	rig: Rig,
	side: number,
	shoulder: Vector3,
	s: number,
	skin: Color3
): BasePart
	local prefix = if side > 0 then "Right" else "Left"
	local upper = blob(rig.model, prefix .. "UpperArm", Vector3.new(1.55, 2.7, 1.6) * s, skin)
	local deltoid = blob(rig.model, prefix .. "Deltoid", Vector3.new(2.1, 1.8, 2.0) * s, skin)
	weld(upper, deltoid, CFrame.new(0.1 * side * s, 0.95 * s, 0))
	local bicep = blob(rig.model, prefix .. "Bicep", Vector3.new(1.45, 1.6, 1.3) * s, skin)
	weld(upper, bicep, CFrame.new(0, 0.05 * s, -0.42 * s))

	local fore = blob(rig.model, prefix .. "Forearm", Vector3.new(1.45, 2.4, 1.45) * s, skin)
	local cuff = piece(rig.model, {
		name = prefix .. "GloveCuff",
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(0.55, 1.75, 1.75) * s,
		color = GLOVE,
	})
	weld(fore, cuff, CFrame.new(0, -0.75 * s, 0) * VERTICAL)
	local glove = blob(rig.model, prefix .. "Glove", Vector3.new(2.0, 1.85, 2.0) * s, GLOVE)
	weld(fore, glove, CFrame.new(0, -1.55 * s, -0.1 * s))
	local thumb = blob(rig.model, prefix .. "Thumb", Vector3.new(0.75, 1.0, 0.75) * s, GLOVE)
	weld(
		fore,
		thumb,
		CFrame.new(-0.75 * side * s, -1.25 * s, -0.55 * s)
			* CFrame.Angles(0, 0, math.rad(25 * side))
	)

	motor(
		rig,
		prefix .. "Shoulder",
		rig.core,
		upper,
		CFrame.new(shoulder),
		CFrame.new(0, 1.05 * s, 0)
	)
	motor(
		rig,
		prefix .. "Elbow",
		upper,
		fore,
		CFrame.new(0, -1.15 * s, 0),
		CFrame.new(0, 1.05 * s, 0)
	)
	return fore
end

local function buildLeg(rig: Rig, side: number, hipX: number, skin: Color3, shoeColor: Color3)
	local prefix = if side > 0 then "Right" else "Left"
	local thigh = blob(rig.model, prefix .. "Leg", Vector3.new(1.75, 1.9, 1.75), skin)
	local shin = blob(rig.model, prefix .. "Shin", Vector3.new(1.35, 1.6, 1.35), skin)
	weld(thigh, shin, CFrame.new(0, -1.0, 0))
	local sock = piece(rig.model, {
		name = prefix .. "Sock",
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(0.45, 1.3, 1.3),
		color = WHITE,
	})
	weld(thigh, sock, CFrame.new(0, -1.55, 0) * VERTICAL)
	local shoe = blob(rig.model, prefix .. "Shoe", Vector3.new(1.75, 0.95, 2.6), shoeColor)
	weld(thigh, shoe, CFrame.new(0, -1.7, -0.35))
	local sole = blob(rig.model, prefix .. "Sole", Vector3.new(1.85, 0.35, 2.75), WHITE)
	weld(thigh, sole, CFrame.new(0, -1.95, -0.35))
	motor(
		rig,
		prefix .. "Hip",
		rig.root,
		thigh,
		CFrame.new(hipX * side, -ROOT_HEIGHT / 2, 0),
		CFrame.new(0, 0.55, 0)
	)
end

----------------------------------------------------------------------------
-- Faces (SurfaceGui drawings)
----------------------------------------------------------------------------

type FaceStyle = {
	eyes: "Angry" | "Squint",
	mouth: "Grit" | "Frown" | "Mustache",
	unibrow: boolean?,
	sweat: boolean?,
}

local function guiFrame(parent: Instance, props: { [string]: any }, round: number?): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	for k, v in props do
		(f :: any)[k] = v
	end
	if round then
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(round, 0)
		c.Parent = f
	end
	f.Parent = parent
	return f
end

local function outline(parent: Instance, thickness: number)
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Color = BLACK
	s.Parent = parent
end

local function buildFace(rig: Rig, size: Vector2, offset: CFrame, style: FaceStyle)
	local plate = piece(rig.model, {
		name = "FacePlate",
		size = Vector3.new(size.X, size.Y, 0.05),
		color = WHITE,
		transparency = 1,
	})
	weld(rig.core, plate, offset)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Face"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 0.4
	gui.Parent = plate

	for _, side in { -1, 1 } do
		local x = 0.5 + side * 0.2
		if style.eyes == "Angry" then
			local eye = guiFrame(gui, {
				BackgroundColor3 = WHITE,
				Position = UDim2.fromScale(x, 0.42),
				Size = UDim2.fromScale(0.26, 0.34),
			}, 0.5)
			outline(eye, 5)
			guiFrame(eye, {
				BackgroundColor3 = BLACK,
				Position = UDim2.fromScale(0.5 - side * 0.12, 0.6),
				Size = UDim2.fromScale(0.42, 0.42),
				SizeConstraint = Enum.SizeConstraint.RelativeXX,
			}, 0.5)
			local shine = guiFrame(eye, {
				BackgroundColor3 = WHITE,
				Position = UDim2.fromScale(0.5 - side * 0.05, 0.5),
				Size = UDim2.fromScale(0.13, 0.13),
				SizeConstraint = Enum.SizeConstraint.RelativeXX,
			}, 0.5)
			shine.ZIndex = 3
		else
			-- Narrow, wise sensei squint
			guiFrame(gui, {
				BackgroundColor3 = BLACK,
				Position = UDim2.fromScale(x, 0.45),
				Size = UDim2.fromScale(0.24, 0.07),
				Rotation = -10 * side,
			}, 0.5)
		end
		if not style.unibrow then
			guiFrame(gui, {
				BackgroundColor3 = BLACK,
				Position = UDim2.fromScale(0.5 + side * 0.19, 0.2),
				Size = UDim2.fromScale(0.3, 0.1),
				Rotation = 20 * side,
			}, 0.5)
		end
	end
	if style.unibrow then
		guiFrame(gui, {
			BackgroundColor3 = BLACK,
			Position = UDim2.fromScale(0.5, 0.2),
			Size = UDim2.fromScale(0.7, 0.12),
		}, 0.5)
		for _, side in { -1, 1 } do
			guiFrame(gui, {
				BackgroundColor3 = BLACK,
				Position = UDim2.fromScale(0.5 + side * 0.08, 0.26),
				Size = UDim2.fromScale(0.16, 0.1),
				Rotation = 25 * side,
			}, 0.5)
		end
	end

	if style.mouth == "Grit" then
		local mouth = guiFrame(gui, {
			BackgroundColor3 = WHITE,
			Position = UDim2.fromScale(0.5, 0.8),
			Size = UDim2.fromScale(0.5, 0.2),
		}, 0.35)
		outline(mouth, 5)
		for i = 1, 3 do
			guiFrame(mouth, {
				BackgroundColor3 = BLACK,
				Position = UDim2.fromScale(i * 0.25, 0.5),
				Size = UDim2.fromScale(0.04, 1),
			})
		end
		guiFrame(mouth, {
			BackgroundColor3 = BLACK,
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 0.06),
		})
	elseif style.mouth == "Frown" then
		local mouth = guiFrame(gui, {
			BackgroundColor3 = Color3.fromRGB(120, 20, 30),
			Position = UDim2.fromScale(0.5, 0.82),
			Size = UDim2.fromScale(0.38, 0.16),
		}, 0.5)
		outline(mouth, 5)
		guiFrame(mouth, {
			BackgroundColor3 = WHITE,
			Position = UDim2.fromScale(0.5, 0.18),
			Size = UDim2.fromScale(0.7, 0.28),
		}, 0.3)
	else
		-- Long droopy sensei mustache
		for _, side in { -1, 1 } do
			guiFrame(gui, {
				BackgroundColor3 = BLACK,
				Position = UDim2.fromScale(0.5 + side * 0.15, 0.72),
				Size = UDim2.fromScale(0.32, 0.1),
				Rotation = -18 * side,
			}, 0.5)
			guiFrame(gui, {
				BackgroundColor3 = BLACK,
				Position = UDim2.fromScale(0.5 + side * 0.32, 0.86),
				Size = UDim2.fromScale(0.07, 0.22),
				Rotation = 10 * side,
			}, 0.5)
		end
		guiFrame(gui, {
			BackgroundColor3 = BLACK,
			Position = UDim2.fromScale(0.5, 0.92),
			Size = UDim2.fromScale(0.2, 0.05),
		}, 0.5)
	end
	if style.sweat then
		local drop = guiFrame(gui, {
			BackgroundColor3 = Color3.fromRGB(120, 210, 255),
			Position = UDim2.fromScale(0.9, 0.15),
			Size = UDim2.fromScale(0.08, 0.13),
		}, 0.5)
		outline(drop, 3)
	end
end

-- A flat front label (text + decorations drawn by `draw`).
local function buildLabel(rig: Rig, size: Vector2, offset: CFrame, draw: (SurfaceGui) -> ())
	local plate = piece(rig.model, {
		name = "LabelPlate",
		size = Vector3.new(size.X, size.Y, 0.05),
		color = WHITE,
		transparency = 1,
	})
	weld(rig.core, plate, offset)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Label"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 0.6
	gui.Parent = plate
	draw(gui)
end

local function labelText(parent: Instance, text: string, props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.LuckiestGuy
	l.TextScaled = true
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Text = text
	for k, v in props do
		(l :: any)[k] = v
	end
	l.Parent = parent
	return l
end

----------------------------------------------------------------------------
-- Rig skeleton
----------------------------------------------------------------------------

local function newRig(config: EnemyConfig, spawn: CFrame): Rig
	local model = Instance.new("Model")
	model.Name = config.id

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(4, ROOT_HEIGHT, 2.6)
	root.Transparency = 1
	root.CanCollide = true
	root.CanTouch = false
	root.CollisionGroup = EnemyBuilder.RAGDOLL_GROUP
	root.CustomPhysicalProperties = PhysicalProperties.new(1, 0.4, 0.6, 1, 1)
	root.CFrame = spawn * CFrame.new(0, LEG_LENGTH + ROOT_HEIGHT / 2, 0)
	root.Parent = model
	model.PrimaryPart = root

	local core = Instance.new("Part")
	core.Name = "Core"
	core.Size = Vector3.new(1, 1, 1)
	core.Transparency = 1
	core.CanCollide = false
	core.CanQuery = false
	core.CanTouch = false
	core.Massless = true
	core.CFrame = root.CFrame
	core.Parent = model

	local attachment = Instance.new("Attachment")
	attachment.Name = "RootAttachment"
	attachment.Parent = root
	local align = Instance.new("AlignOrientation")
	align.Name = "Upright"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.MaxTorque = 1e7
	align.Responsiveness = 60
	align.Enabled = false
	align.Parent = root

	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = LEG_LENGTH
	humanoid.WalkSpeed = config.walkSpeed
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	humanoid.MaxHealth = math.huge
	humanoid.Health = math.huge
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, false)
	humanoid.Parent = model

	local rig: Rig = {
		model = model,
		root = root,
		core = core,
		humanoid = humanoid,
		body = core,
		motors = {},
		baseC0 = {},
		align = align,
		cap = nil,
		lid = nil,
		radius = 2.5,
		ragdoll = nil,
	}
	-- Torso joint pivots at the hips so the upper body leans naturally.
	local hip = CFrame.new(0, -ROOT_HEIGHT / 2, 0)
	motor(rig, "Torso", root, core, hip, hip)
	return rig
end

-- Core-space CFrame at height `y` above the hips.
local function atHip(y: number, z: number?): CFrame
	return CFrame.new(0, -ROOT_HEIGHT / 2 + y, z or 0)
end

----------------------------------------------------------------------------
-- Enemies
----------------------------------------------------------------------------

local function buildWaterBottle(rig: Rig, config: EnemyConfig)
	local m, core = rig.model, rig.core
	local dia, h = 3.9, 5.6
	local body = piece(m, {
		name = "Body",
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(h, dia, dia),
		color = config.color,
		material = Enum.Material.Glass,
		transparency = 0.35,
		reflectance = 0.15,
		collide = true,
	})
	weld(core, body, atHip(0.6 + h / 2) * VERTICAL)
	rig.body = body
	local base = blob(m, "Base", Vector3.new(dia, 1.4, dia), config.color, Enum.Material.Glass)
	base.Transparency = 0.35
	weld(core, base, atHip(0.7))
	local dome = blob(m, "Dome", Vector3.new(dia, 2.6, dia), config.color, Enum.Material.Glass)
	dome.Transparency = 0.35
	weld(core, dome, atHip(0.6 + h))
	-- The water inside
	local water = piece(m, {
		name = "Water",
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(h * 0.75, dia - 0.35, dia - 0.35),
		color = Color3.fromRGB(40, 150, 255),
		transparency = 0.25,
		material = Enum.Material.SmoothPlastic,
	})
	weld(core, water, atHip(0.5 + h * 0.4) * VERTICAL)
	local neck = piece(m, {
		name = "Neck",
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(1.2, 1.7, 1.7),
		color = config.color,
		material = Enum.Material.Glass,
		transparency = 0.3,
	})
	weld(core, neck, atHip(0.6 + h + 1.3) * VERTICAL)
	local cap = piece(m, {
		name = "Cap",
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(1.0, 2.0, 2.0),
		color = config.accentColor,
	})
	weld(core, cap, atHip(0.6 + h + 2.1) * VERTICAL)
	rig.cap = cap
	for i = 0, 2 do
		local ridge = piece(m, {
			name = "Ridge",
			shape = Enum.PartType.Cylinder,
			size = Vector3.new(0.18, dia + 0.12, dia + 0.12),
			color = Color3.fromRGB(200, 235, 255),
			transparency = 0.2,
		})
		weld(core, ridge, atHip(1.2 + i * 0.45) * VERTICAL)
	end
	-- Wrap-around label band + printed front label
	local band = piece(m, {
		name = "LabelBand",
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(1.7, dia + 0.08, dia + 0.08),
		color = config.accentColor,
	})
	weld(core, band, atHip(2.9) * VERTICAL)
	buildLabel(rig, Vector2.new(2.6, 1.5), atHip(2.9, -dia / 2 - 0.08), function(gui)
		labelText(gui, "AQUA", {
			Position = UDim2.fromScale(0.5, 0.42),
			Size = UDim2.fromScale(0.95, 0.62),
			TextColor3 = WHITE,
		})
		labelText(gui, "100% RAGE", {
			Position = UDim2.fromScale(0.5, 0.84),
			Size = UDim2.fromScale(0.8, 0.26),
			TextColor3 = Color3.fromRGB(255, 230, 80),
		})
	end)
	buildFace(
		rig,
		Vector2.new(2.7, 1.9),
		atHip(4.75, -dia / 2 - 0.1),
		{ eyes = "Angry", mouth = "Grit", sweat = true }
	)

	local shoulderY = -ROOT_HEIGHT / 2 + 4.6
	buildArm(rig, 1, Vector3.new(dia / 2 + 0.75, shoulderY, 0), 1, SKIN)
	buildArm(rig, -1, Vector3.new(-dia / 2 - 0.75, shoulderY, 0), 1, SKIN)
	buildLeg(rig, 1, 0.95, SKIN, Color3.fromRGB(40, 120, 255))
	buildLeg(rig, -1, 0.95, SKIN, Color3.fromRGB(40, 120, 255))
	rig.radius = dia / 2 + 0.6
end

local function buildMilkCarton(rig: Rig, config: EnemyConfig)
	local m, core = rig.model, rig.core
	local h, w = 6.4, 4.6
	local body = piece(m, {
		name = "Body",
		size = Vector3.new(w, h, w),
		color = config.color,
		collide = true,
	})
	weld(core, body, atHip(0.5 + h / 2))
	rig.body = body
	local band = piece(m, {
		name = "Band",
		size = Vector3.new(w + 0.06, 1.0, w + 0.06),
		color = config.accentColor,
	})
	weld(core, band, atHip(1.0))
	local side = w / math.sqrt(2)
	local gable = piece(m, {
		name = "Gable",
		size = Vector3.new(w - 0.1, side, side),
		color = config.color,
	})
	weld(core, gable, atHip(0.5 + h) * CFrame.Angles(math.rad(45), 0, 0))
	local roofBand = piece(m, {
		name = "RoofStripe",
		size = Vector3.new(w - 0.05, side + 0.05, side + 0.05),
		color = config.accentColor,
	})
	roofBand.Size = Vector3.new(0.6, side + 0.06, side + 0.06)
	weld(core, roofBand, atHip(0.5 + h) * CFrame.Angles(math.rad(45), 0, 0))
	local fin =
		piece(m, { name = "Fin", size = Vector3.new(w - 0.1, 0.9, 0.35), color = config.color })
	weld(core, fin, atHip(0.5 + h + w / 2 + 0.3))
	local spout = piece(
		m,
		{ name = "Spout", size = Vector3.new(1.3, 1.0, 0.6), color = Color3.fromRGB(235, 235, 225) }
	)
	weld(core, spout, atHip(0.5 + h + w / 2 - 0.5, -0.9) * CFrame.new(1, 0, 0))
	local drip = blob(m, "Drip", Vector3.new(0.6, 0.85, 0.6), WHITE)
	weld(core, drip, atHip(0.5 + h + w / 2 - 1.3, -1.25) * CFrame.new(1, 0, 0))

	-- Printed carton art on the front face
	buildLabel(rig, Vector2.new(w - 0.2, 3.0), atHip(2.55, -w / 2 - 0.03), function(gui)
		local spots = {
			{ 0.1, 0.25, 0.22, 0.3 },
			{ 0.85, 0.15, 0.2, 0.25 },
			{ 0.9, 0.75, 0.16, 0.28 },
			{ 0.12, 0.82, 0.14, 0.2 },
		}
		for _, sdef in spots do
			guiFrame(gui, {
				BackgroundColor3 = BLACK,
				Position = UDim2.fromScale(sdef[1], sdef[2]),
				Size = UDim2.fromScale(sdef[3], sdef[4]),
				Rotation = math.random(-20, 20),
			}, 0.5)
		end
		local milk = labelText(gui, "MILK", {
			Position = UDim2.fromScale(0.5, 0.45),
			Size = UDim2.fromScale(0.75, 0.48),
			TextColor3 = config.accentColor,
		})
		outline(milk, 4)
		labelText(gui, "BEST BY 2019", {
			Position = UDim2.fromScale(0.5, 0.86),
			Size = UDim2.fromScale(0.7, 0.18),
			TextColor3 = Color3.fromRGB(220, 40, 40),
			Rotation = -6,
		})
	end)
	buildFace(
		rig,
		Vector2.new(3.4, 2.0),
		atHip(5.6, -w / 2 - 0.04),
		{ eyes = "Angry", mouth = "Frown", unibrow = true }
	)

	local shoulderY = -ROOT_HEIGHT / 2 + 5.3
	buildArm(rig, 1, Vector3.new(w / 2 + 0.95, shoulderY, 0), 1.2, SKIN)
	buildArm(rig, -1, Vector3.new(-w / 2 - 0.95, shoulderY, 0), 1.2, SKIN)
	buildLeg(rig, 1, 1.15, SKIN, Color3.fromRGB(240, 60, 60))
	buildLeg(rig, -1, 1.15, SKIN, Color3.fromRGB(240, 60, 60))
	rig.radius = w / 2 + 0.8
end

local function buildTrashCan(rig: Rig, config: EnemyConfig)
	local m, core = rig.model, rig.core
	local h, dia = 6.8, 5
	local metal = Color3.fromRGB(150, 156, 162)
	local body = piece(m, {
		name = "Body",
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(h, dia, dia),
		color = metal,
		material = Enum.Material.Metal,
		collide = true,
	})
	weld(core, body, atHip(0.4 + h / 2) * VERTICAL)
	rig.body = body
	for i = 1, 3 do
		local ridge = piece(m, {
			name = "Ridge",
			shape = Enum.PartType.Cylinder,
			size = Vector3.new(0.3, dia + 0.22, dia + 0.22),
			color = Color3.fromRGB(115, 120, 126),
			material = Enum.Material.Metal,
		})
		weld(core, ridge, atHip(0.4 + i * h / 4 - 0.5) * VERTICAL)
	end
	local rim = piece(m, {
		name = "Rim",
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(0.35, dia + 0.35, dia + 0.35),
		color = Color3.fromRGB(120, 125, 130),
		material = Enum.Material.Metal,
	})
	weld(core, rim, atHip(0.4 + h) * VERTICAL)
	for _, d in { { 1.5, 2.2, -1 }, { -1.3, 4.0, -1 }, { 1.8, 5.2, 1 } } do
		local dent = blob(
			m,
			"Dent",
			Vector3.new(1.4, 1.1, 0.7),
			Color3.fromRGB(105, 110, 115),
			Enum.Material.Metal
		)
		weld(core, dent, atHip(d[2], d[3] * (dia / 2 - 0.25)) * CFrame.new(d[1], 0, 0))
	end
	-- Sensei headband with flowing tails
	local headband = piece(m, {
		name = "Headband",
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(0.85, dia + 0.25, dia + 0.25),
		color = config.accentColor,
		material = Enum.Material.Fabric,
	})
	weld(core, headband, atHip(0.4 + h * 0.86) * VERTICAL)
	local knot = blob(
		m,
		"HeadbandKnot",
		Vector3.new(0.9, 0.9, 0.7),
		config.accentColor,
		Enum.Material.Fabric
	)
	weld(core, knot, atHip(0.4 + h * 0.86, dia / 2 + 0.2))
	for _, s in { -1, 1 } do
		local tail = piece(m, {
			name = "HeadbandTail",
			size = Vector3.new(0.6, 2.6, 0.15),
			color = config.accentColor,
			material = Enum.Material.Fabric,
		})
		weld(
			core,
			tail,
			atHip(0.4 + h * 0.86 - 1.1, dia / 2 + 0.45) * CFrame.Angles(0.35, 0, s * 0.35)
		)
	end
	-- Trash poking out the top
	local banana = blob(m, "BananaPeel", Vector3.new(0.7, 1.8, 0.5), Color3.fromRGB(250, 220, 60))
	weld(core, banana, atHip(0.4 + h + 0.6) * CFrame.new(0.9, 0, 0.7) * CFrame.Angles(0, 0, 0.5))
	local can = piece(m, {
		name = "SodaCan",
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(1.1, 0.7, 0.7),
		color = Color3.fromRGB(220, 30, 40),
	})
	weld(
		core,
		can,
		atHip(0.4 + h + 0.3) * CFrame.new(-0.9, 0, -0.4) * CFrame.Angles(0.4, 0, math.rad(70))
	)

	buildFace(
		rig,
		Vector2.new(3.2, 2.0),
		atHip(4.3, -dia / 2 - 0.12),
		{ eyes = "Squint", mouth = "Mustache" }
	)

	local shoulderY = -ROOT_HEIGHT / 2 + 4.9
	buildArm(rig, 1, Vector3.new(dia / 2 + 1.0, shoulderY, 0), 1.28, SKIN)
	local leftForearm = buildArm(rig, -1, Vector3.new(-dia / 2 - 1.0, shoulderY, 0), 1.28, SKIN)
	buildLeg(rig, 1, 1.35, SKIN, Color3.fromRGB(30, 30, 30))
	buildLeg(rig, -1, 1.35, SKIN, Color3.fromRGB(30, 30, 30))

	-- The lid, gripped by its handle like a shield.
	local lid = piece(m, {
		name = "Lid",
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(0.45, dia + 0.7, dia + 0.7),
		color = Color3.fromRGB(170, 175, 180),
		material = Enum.Material.Metal,
		reflectance = 0.1,
	})
	weld(leftForearm, lid, CFrame.new(-1.0, -0.4, 0))
	local lidRing = piece(m, {
		name = "LidRing",
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(0.5, 3, 3),
		color = Color3.fromRGB(135, 140, 145),
		material = Enum.Material.Metal,
	})
	weld(lid, lidRing, CFrame.new(-0.05, 0, 0))
	local knob = blob(
		m,
		"LidKnob",
		Vector3.new(0.6, 1.4, 0.6),
		Color3.fromRGB(90, 90, 95),
		Enum.Material.Metal
	)
	weld(lid, knob, CFrame.new(-0.45, 0, 0))
	rig.lid = lid
	rig.radius = dia / 2 + 0.7
end

local BUILDERS: { [string]: (Rig, EnemyConfig) -> () } = {
	WaterBottle = buildWaterBottle,
	MilkCarton = buildMilkCarton,
	TrashCan = buildTrashCan,
}

-- `spawn` is a ground-level CFrame facing the direction the enemy should look.
function EnemyBuilder.build(config: EnemyConfig, spawn: CFrame, parent: Instance): Rig
	local rig = newRig(config, spawn)
	local builder = BUILDERS[config.id]
	assert(builder, "No enemy builder for " .. config.id)
	builder(rig, config)
	rig.model:SetAttribute("EnemyId", config.id)
	rig.model.Parent = parent
	if rig.root:CanSetNetworkOwnership() then
		rig.root:SetNetworkOwner(nil) -- server-authoritative physics
	end
	return rig
end

----------------------------------------------------------------------------
-- Ragdoll: limb motors become ball sockets so arms and legs flop.
----------------------------------------------------------------------------

function EnemyBuilder.setRagdoll(rig: Rig, enabled: boolean)
	if enabled == (rig.ragdoll ~= nil) then
		return
	end
	if enabled then
		local created: { Instance } = {}
		for _, name in LIMB_JOINTS do
			local m = rig.motors[name]
			if m and m.Parent and m.Part0 and m.Part1 then
				local a0 = Instance.new("Attachment")
				a0.CFrame = m.C0
				a0.Parent = m.Part0
				local a1 = Instance.new("Attachment")
				a1.CFrame = m.C1
				a1.Parent = m.Part1
				local socket = Instance.new("BallSocketConstraint")
				socket.Attachment0 = a0
				socket.Attachment1 = a1
				socket.LimitsEnabled = true
				socket.UpperAngle = 80
				socket.TwistLimitsEnabled = true
				socket.TwistLowerAngle = -45
				socket.TwistUpperAngle = 45
				socket.Parent = m.Part0
				table.insert(created, socket)
				table.insert(created, a0)
				table.insert(created, a1)
				m.Enabled = false
				local limb = m.Part1
				limb.CanCollide = true
				if limb:CanSetNetworkOwnership() then
					limb:SetNetworkOwner(nil)
				end
			end
		end
		rig.ragdoll = created
	else
		for _, inst in rig.ragdoll or {} do
			inst:Destroy()
		end
		rig.ragdoll = nil
		for _, name in LIMB_JOINTS do
			local m = rig.motors[name]
			if m and m.Parent then
				m.Enabled = true
				if m.Part1 then
					m.Part1.CanCollide = false
				end
			end
		end
	end
	rig.model:SetAttribute("Ragdoll", enabled)
end

----------------------------------------------------------------------------
-- Defeat: joints snap, parts scatter, the signature piece launches skyward.
----------------------------------------------------------------------------

function EnemyBuilder.shatter(rig: Rig, fromPosition: Vector3)
	local model = rig.model
	local away = rig.root.Position - fromPosition
	away = Vector3.new(away.X, 0, away.Z)
	away = if away.Magnitude > 1e-3 then away.Unit else Vector3.new(0, 0, 1)

	model:SetAttribute("Defeated", true)
	if rig.humanoid.Parent then
		rig.humanoid:Destroy()
	end
	for _, d in model:GetDescendants() do
		if d:IsA("JointInstance") or d:IsA("Constraint") then
			d:Destroy()
		end
	end

	-- Crushed bottle: squash the body before it flies away.
	if model.Name == "WaterBottle" and rig.body ~= rig.core then
		local size = rig.body.Size
		rig.body.Size = Vector3.new(size.X * 0.45, size.Y * 1.15, size.Z * 1.15)
	end

	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.Massless = false
			d.CanCollide = d ~= rig.root and d.Transparency < 1
			d.CanQuery = false
			local spread = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 50
			d.AssemblyLinearVelocity = away * 35
				+ spread
				+ Vector3.new(0, 30 + math.random() * 25, 0)
			d.AssemblyAngularVelocity = Vector3.new(
				math.random() - 0.5,
				math.random() - 0.5,
				math.random() - 0.5
			) * 20
		end
	end
	local signature = rig.cap or rig.lid
	if signature then
		signature.AssemblyLinearVelocity = Vector3.new(0, 110, 0) + away * 10
		signature.AssemblyAngularVelocity = Vector3.new(0, 30, 15)
	end
	Debris:AddItem(model, 4)
end

return EnemyBuilder
