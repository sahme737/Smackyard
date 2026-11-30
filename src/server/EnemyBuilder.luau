--!strict
-- Builds the buff trash enemies out of parts. Each enemy is a custom
-- Humanoid rig: an invisible HumanoidRootPart carries the body (welded) and
-- Motor6D shoulders, elbows and hips that EnemyAnimator poses procedurally,
-- so no uploaded meshes or animations are required.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnemyConfigs = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("EnemyConfigs"))

type EnemyConfig = EnemyConfigs.EnemyConfig

export type Rig = {
	model: Model,
	root: BasePart,
	humanoid: Humanoid,
	body: BasePart,
	motors: { [string]: Motor6D },
	baseC0: { [string]: CFrame },
	align: AlignOrientation,
	cap: BasePart?,
	lid: BasePart?,
	radius: number, -- horizontal hit radius
}

local EnemyBuilder = {}

local SKIN = Color3.fromRGB(255, 196, 150)
local BLACK = Color3.fromRGB(20, 20, 20)
local WHITE = Color3.fromRGB(255, 255, 255)
local ROOT_HEIGHT = 4
local LEG_LENGTH = 2.6
local VERTICAL = CFrame.Angles(0, 0, math.rad(90)) -- turns a cylinder's X axis upright

type PieceProps = {
	name: string,
	size: Vector3,
	color: Color3,
	shape: Enum.PartType?,
	material: Enum.Material?,
	transparency: number?,
	collide: boolean?,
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
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = props.collide == true
	part.CanQuery = props.collide == true
	part.CanTouch = false
	part.Massless = true
	part.Anchored = false
	part.Parent = model
	return part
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

-- One muscular arm: upper arm (+ bicep bulge) on a shoulder motor, forearm
-- (+ fist) on an elbow motor.
local function buildArm(
	rig: Rig,
	side: number,
	shoulder: Vector3,
	scale: number,
	color: Color3
): BasePart
	local prefix = if side > 0 then "Right" else "Left"
	local upper = piece(rig.model, {
		name = prefix .. "UpperArm",
		size = Vector3.new(1.5, 2.6, 1.5) * scale,
		color = color,
	})
	local bicep = piece(rig.model, {
		name = prefix .. "Bicep",
		shape = Enum.PartType.Ball,
		size = Vector3.new(2.1, 2.1, 2.1) * scale,
		color = color,
	})
	weld(upper, bicep, CFrame.new(0, 0.25 * scale, -0.35 * scale))
	local fore = piece(rig.model, {
		name = prefix .. "Forearm",
		size = Vector3.new(1.35, 2.4, 1.35) * scale,
		color = color,
	})
	local fist = piece(rig.model, {
		name = prefix .. "Fist",
		shape = Enum.PartType.Ball,
		size = Vector3.new(1.7, 1.7, 1.7) * scale,
		color = color,
	})
	weld(fore, fist, CFrame.new(0, -1.35 * scale, 0))
	-- wristband for a bit of style
	local band = piece(rig.model, {
		name = prefix .. "Wristband",
		size = Vector3.new(1.5, 0.4, 1.5) * scale,
		color = WHITE,
	})
	weld(fore, band, CFrame.new(0, -0.8 * scale, 0))

	motor(
		rig,
		prefix .. "Shoulder",
		rig.root,
		upper,
		CFrame.new(shoulder),
		CFrame.new(0, 1.1 * scale, 0)
	)
	motor(
		rig,
		prefix .. "Elbow",
		upper,
		fore,
		CFrame.new(0, -1.25 * scale, 0),
		CFrame.new(0, 1.15 * scale, 0)
	)
	return fore
end

local function buildLeg(rig: Rig, side: number, hipX: number, color: Color3)
	local prefix = if side > 0 then "Right" else "Left"
	local leg = piece(rig.model, {
		name = prefix .. "Leg",
		size = Vector3.new(1.5, LEG_LENGTH, 1.5),
		color = color,
	})
	local foot = piece(rig.model, {
		name = prefix .. "Foot",
		size = Vector3.new(1.6, 0.6, 2.3),
		color = Color3.fromRGB(240, 60, 60),
	})
	weld(leg, foot, CFrame.new(0, -LEG_LENGTH / 2 + 0.3, -0.35))
	motor(
		rig,
		prefix .. "Hip",
		rig.root,
		leg,
		CFrame.new(hipX * side, -ROOT_HEIGHT / 2, 0),
		CFrame.new(0, LEG_LENGTH / 2, 0)
	)
end

-- Angry cartoon face on the body's front surface (local -Z at depth `front`).
local function buildFace(rig: Rig, body: BasePart, y: number, front: number, eyeGap: number)
	for _, side in { -1, 1 } do
		local eye = piece(rig.model, {
			name = "Eye",
			shape = Enum.PartType.Ball,
			size = Vector3.new(1, 1, 1),
			color = WHITE,
		})
		weld(body, eye, CFrame.new(side * eyeGap, y, -front + 0.15))
		local pupil = piece(rig.model, {
			name = "Pupil",
			shape = Enum.PartType.Ball,
			size = Vector3.new(0.45, 0.45, 0.45),
			color = BLACK,
		})
		weld(body, pupil, CFrame.new(side * eyeGap * 0.85, y - 0.05, -front - 0.3))
		local brow = piece(rig.model, {
			name = "Brow",
			size = Vector3.new(1.3, 0.3, 0.3),
			color = BLACK,
		})
		weld(
			body,
			brow,
			CFrame.new(side * eyeGap, y + 0.65, -front - 0.15)
				* CFrame.Angles(0, 0, math.rad(22 * side))
		)
	end
	local mouth = piece(rig.model, {
		name = "Mouth",
		size = Vector3.new(1.4, 0.25, 0.2),
		color = BLACK,
	})
	weld(body, mouth, CFrame.new(0, y - 1.2, -front - 0.05))
end

local function newRig(config: EnemyConfig, spawn: CFrame): Rig
	local model = Instance.new("Model")
	model.Name = config.id

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(4, ROOT_HEIGHT, 2.6)
	root.Transparency = 1
	root.CanCollide = true
	root.CanTouch = false
	root.TopSurface = Enum.SurfaceType.Smooth
	root.BottomSurface = Enum.SurfaceType.Smooth
	root.CustomPhysicalProperties = PhysicalProperties.new(1, 0.4, 0.6, 1, 1)
	root.CFrame = spawn * CFrame.new(0, LEG_LENGTH + ROOT_HEIGHT / 2, 0)
	root.Parent = model
	model.PrimaryPart = root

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

	return {
		model = model,
		root = root,
		humanoid = humanoid,
		body = root, -- replaced by the builder
		motors = {},
		baseC0 = {},
		align = align,
		cap = nil,
		lid = nil,
		radius = 2.5,
	}
end

-- Body bottom sits on the hips, which are at root-local y = -ROOT_HEIGHT/2.
local function bodyOffset(height: number): CFrame
	return CFrame.new(0, -ROOT_HEIGHT / 2 + height / 2, 0)
end

local function buildWaterBottle(rig: Rig, config: EnemyConfig)
	local h, dia = 7.5, 3.8
	local body = piece(rig.model, {
		name = "Body",
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(h, dia, dia),
		color = config.color,
		material = Enum.Material.Glass,
		transparency = 0.25,
		collide = true,
	})
	weld(rig.root, body, bodyOffset(h) * VERTICAL)
	rig.body = body
	local function onBody(
		name: string,
		size: Vector3,
		color: Color3,
		y: number,
		shape: Enum.PartType?
	): Part
		local p = piece(
			rig.model,
			{ name = name, size = size, color = color, shape = shape or Enum.PartType.Cylinder }
		)
		weld(rig.root, p, CFrame.new(0, -ROOT_HEIGHT / 2 + y, 0) * VERTICAL)
		return p
	end
	onBody("Label", Vector3.new(2.4, dia + 0.1, dia + 0.1), config.accentColor, h * 0.42)
	onBody("Neck", Vector3.new(1.2, 2.2, 2.2), config.color, h + 0.6)
	rig.cap = onBody("Cap", Vector3.new(0.9, 2.3, 2.3), config.accentColor, h + 1.5)
	-- ridges near the bottom
	onBody("Ridge", Vector3.new(0.3, dia + 0.15, dia + 0.15), config.accentColor, 0.6)
	buildFace(rig, rig.root, -ROOT_HEIGHT / 2 + h * 0.78, dia / 2, 0.75)
	local shoulderY = -ROOT_HEIGHT / 2 + h * 0.66
	buildArm(rig, 1, Vector3.new(dia / 2 + 0.7, shoulderY, 0), 1, SKIN)
	buildArm(rig, -1, Vector3.new(-dia / 2 - 0.7, shoulderY, 0), 1, SKIN)
	buildLeg(rig, 1, 0.9, SKIN)
	buildLeg(rig, -1, 0.9, SKIN)
	rig.radius = dia / 2 + 0.6
end

local function buildMilkCarton(rig: Rig, config: EnemyConfig)
	local h, w = 6.6, 4.6
	local body = piece(rig.model, {
		name = "Body",
		size = Vector3.new(w, h, w),
		color = config.color,
		material = Enum.Material.Cardboard,
		collide = true,
	})
	weld(rig.root, body, bodyOffset(h))
	rig.body = body
	local band = piece(rig.model, {
		name = "Band",
		size = Vector3.new(w + 0.08, 1.7, w + 0.08),
		color = config.accentColor,
		material = Enum.Material.Cardboard,
	})
	weld(rig.root, band, CFrame.new(0, -ROOT_HEIGHT / 2 + h * 0.35, 0))
	local side = w / math.sqrt(2)
	local gable = piece(rig.model, {
		name = "Gable",
		size = Vector3.new(w - 0.1, side, side),
		color = config.color,
		material = Enum.Material.Cardboard,
	})
	weld(
		rig.root,
		gable,
		CFrame.new(0, -ROOT_HEIGHT / 2 + h, 0) * CFrame.Angles(math.rad(45), 0, 0)
	)
	local fin = piece(rig.model, {
		name = "Fin",
		size = Vector3.new(w - 0.1, 0.8, 0.3),
		color = config.color,
		material = Enum.Material.Cardboard,
	})
	weld(rig.root, fin, CFrame.new(0, -ROOT_HEIGHT / 2 + h + w / 2 + 0.3, 0))
	local spout = piece(rig.model, {
		name = "Spout",
		size = Vector3.new(1.2, 0.9, 0.5),
		color = Color3.fromRGB(230, 230, 220),
	})
	weld(rig.root, spout, CFrame.new(1, -ROOT_HEIGHT / 2 + h + w / 2 - 0.4, -0.9))
	local drip = piece(rig.model, {
		name = "Drip",
		shape = Enum.PartType.Ball,
		size = Vector3.new(0.6, 0.6, 0.6),
		color = WHITE,
	})
	weld(rig.root, drip, CFrame.new(1, -ROOT_HEIGHT / 2 + h + w / 2 - 1.2, -1.2))
	buildFace(rig, rig.root, -ROOT_HEIGHT / 2 + h * 0.72, w / 2, 0.95)
	local shoulderY = -ROOT_HEIGHT / 2 + h * 0.78
	buildArm(rig, 1, Vector3.new(w / 2 + 0.9, shoulderY, 0), 1.18, SKIN)
	buildArm(rig, -1, Vector3.new(-w / 2 - 0.9, shoulderY, 0), 1.18, SKIN)
	buildLeg(rig, 1, 1.1, SKIN)
	buildLeg(rig, -1, 1.1, SKIN)
	rig.radius = w / 2 + 0.8
end

local function buildTrashCan(rig: Rig, config: EnemyConfig)
	local h, dia = 7, 5
	local body = piece(rig.model, {
		name = "Body",
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(h, dia, dia),
		color = config.color,
		material = Enum.Material.Metal,
		collide = true,
	})
	weld(rig.root, body, bodyOffset(h) * VERTICAL)
	rig.body = body
	for i = 1, 3 do
		local ridge = piece(rig.model, {
			name = "Ridge",
			shape = Enum.PartType.Cylinder,
			size = Vector3.new(0.3, dia + 0.2, dia + 0.2),
			color = Color3.fromRGB(110, 115, 120),
			material = Enum.Material.Metal,
		})
		weld(rig.root, ridge, CFrame.new(0, -ROOT_HEIGHT / 2 + i * h / 4 - 0.6, 0) * VERTICAL)
	end
	-- Dent
	local dent = piece(rig.model, {
		name = "Dent",
		shape = Enum.PartType.Ball,
		size = Vector3.new(1.6, 1.4, 0.8),
		color = Color3.fromRGB(100, 104, 108),
		material = Enum.Material.Metal,
	})
	weld(rig.root, dent, CFrame.new(1.4, -ROOT_HEIGHT / 2 + h * 0.3, -dia / 2 + 0.6))
	-- Martial arts headband with tails
	local headband = piece(rig.model, {
		name = "Headband",
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(0.8, dia + 0.15, dia + 0.15),
		color = config.accentColor,
		material = Enum.Material.Fabric,
	})
	weld(rig.root, headband, CFrame.new(0, -ROOT_HEIGHT / 2 + h * 0.93, 0) * VERTICAL)
	for _, s in { -1, 1 } do
		local tail = piece(rig.model, {
			name = "HeadbandTail",
			size = Vector3.new(0.5, 2.2, 0.15),
			color = config.accentColor,
			material = Enum.Material.Fabric,
		})
		weld(
			rig.root,
			tail,
			CFrame.new(s * 0.4, -ROOT_HEIGHT / 2 + h * 0.93 - 0.9, dia / 2 + 0.15)
				* CFrame.Angles(0.3, 0, s * 0.35)
		)
	end
	-- Trash poking out the top
	local banana = piece(rig.model, {
		name = "BananaPeel",
		size = Vector3.new(0.8, 1.4, 0.4),
		color = Color3.fromRGB(250, 220, 60),
	})
	weld(
		rig.root,
		banana,
		CFrame.new(0.8, -ROOT_HEIGHT / 2 + h + 0.5, 0.6) * CFrame.Angles(0, 0, 0.4)
	)

	buildFace(rig, rig.root, -ROOT_HEIGHT / 2 + h * 0.74, dia / 2, 1)
	local shoulderY = -ROOT_HEIGHT / 2 + h * 0.7
	buildArm(rig, 1, Vector3.new(dia / 2 + 0.95, shoulderY, 0), 1.25, SKIN)
	local leftForearm = buildArm(rig, -1, Vector3.new(-dia / 2 - 0.95, shoulderY, 0), 1.25, SKIN)
	buildLeg(rig, 1, 1.3, SKIN)
	buildLeg(rig, -1, 1.3, SKIN)

	-- The lid, gripped by its handle like a shield.
	local lid = piece(rig.model, {
		name = "Lid",
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(0.45, dia + 0.6, dia + 0.6),
		color = Color3.fromRGB(160, 165, 170),
		material = Enum.Material.Metal,
		collide = false,
	})
	weld(leftForearm, lid, CFrame.new(-0.9, -0.3, 0) * CFrame.Angles(0, 0, 0))
	local knob = piece(rig.model, {
		name = "LidKnob",
		shape = Enum.PartType.Ball,
		size = Vector3.new(1, 1, 1),
		color = Color3.fromRGB(90, 90, 95),
		material = Enum.Material.Metal,
	})
	weld(lid, knob, CFrame.new(-0.4, 0, 0))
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

-- Breaks the enemy apart for its defeat: joints snap, parts scatter away from
-- `fromPosition`, and the signature piece (cap / lid) launches skyward.
function EnemyBuilder.shatter(rig: Rig, fromPosition: Vector3)
	local model = rig.model
	local away = rig.root.Position - fromPosition
	away = Vector3.new(away.X, 0, away.Z)
	away = if away.Magnitude > 1e-3 then away.Unit else Vector3.new(0, 0, 1)

	if rig.humanoid.Parent then
		rig.humanoid:Destroy()
	end
	for _, d in model:GetDescendants() do
		if d:IsA("JointInstance") then
			d:Destroy()
		elseif d:IsA("AlignOrientation") then
			d.Enabled = false
		end
	end

	-- Crushed bottle: squash the body before it flies away.
	if model.Name == "WaterBottle" and rig.body ~= rig.root then
		local size = rig.body.Size
		rig.body.Size = Vector3.new(size.X * 0.45, size.Y * 1.15, size.Z * 1.15)
	end
	if model.Name == "MilkCarton" and rig.body ~= rig.root then
		rig.body.Color = Color3.fromRGB(235, 235, 225)
	end

	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.Massless = false
			d.CanCollide = d ~= rig.root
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
