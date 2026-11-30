--!strict
-- Builds one fenced Backyard Arena per player out of plain parts: grass yard,
-- patio, wooden fence, garage with a door that opens for the enemy walkout,
-- non-colliding props, and invisible bouncy walls + ceiling so knocked-back
-- enemies rebound instead of flying into the void.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GameConfig"))

export type Arena = {
	slot: number,
	model: Model,
	origin: CFrame,
	center: Vector3, -- ground-level centre of the ring
	playerSpawn: CFrame,
	enemySpawn: CFrame, -- inside the garage, facing the yard
	enemyMark: CFrame, -- centre-ring spot where the enemy poses
	door: BasePart,
	doorClosed: CFrame,
	doorOpen: CFrame,
	doorPosition: Vector3,
	playerSide: Vector3, -- unit vector from the garage toward the patio
	minY: number,
}

local ArenaBuilder = {}

local W = GameConfig.ARENA_WIDTH
local D = GameConfig.ARENA_DEPTH
local WALL_H = GameConfig.ARENA_WALL_HEIGHT
local DOOR_W = 20
local DOOR_H = 14
local GARAGE_DEPTH = 22

local BOUNCY = PhysicalProperties.new(0.7, 0.2, 1, 1, 100)

type PartProps = {
	size: Vector3,
	cframe: CFrame,
	color: Color3?,
	material: Enum.Material?,
	shape: Enum.PartType?,
	collide: boolean?,
	transparency: number?,
	name: string?,
}

local function makePart(parent: Instance, props: PartProps): Part
	local part = Instance.new("Part")
	part.Name = props.name or "Part"
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if props.shape then
		part.Shape = props.shape
	end
	part.Size = props.size
	part.CFrame = props.cframe
	part.Color = props.color or Color3.new(1, 1, 1)
	part.Material = props.material or Enum.Material.SmoothPlastic
	local collide = if props.collide == nil then true else props.collide
	part.CanCollide = collide
	-- Decorative parts should not block raycasts or touch events either.
	part.CanQuery = collide
	part.CanTouch = collide
	part.Transparency = props.transparency or 0
	part.Parent = parent
	return part
end

local function makeInvisibleWall(
	parent: Instance,
	size: Vector3,
	cframe: CFrame,
	name: string
): Part
	local wall = makePart(parent, {
		size = size,
		cframe = cframe,
		transparency = 1,
		name = name,
	})
	wall.CustomPhysicalProperties = BOUNCY
	wall.CastShadow = false
	return wall
end

local function buildFenceRun(parent: Instance, from: Vector3, to: Vector3)
	local wood = Color3.fromRGB(176, 128, 82)
	local dark = Color3.fromRGB(140, 98, 60)
	local span = to - from
	local length = span.Magnitude
	local dir = span.Unit
	local count = math.floor(length / 1.6)
	for i = 0, count do
		local pos = from + dir * (i * length / math.max(count, 1))
		local height = 9 + (if i % 2 == 0 then 0.6 else 0)
		makePart(parent, {
			name = "Picket",
			size = Vector3.new(1.3, height, 0.35),
			cframe = CFrame.lookAt(
				pos + Vector3.new(0, height / 2, 0),
				pos + Vector3.new(0, height / 2, 0) + dir:Cross(Vector3.yAxis)
			),
			color = wood,
			material = Enum.Material.WoodPlanks,
			collide = false,
		})
	end
	for _, y in { 2.5, 7 } do
		local mid = (from + to) / 2 + Vector3.new(0, y, 0)
		makePart(parent, {
			name = "Rail",
			size = Vector3.new(length, 0.6, 0.3),
			cframe = CFrame.lookAt(mid, mid + dir:Cross(Vector3.yAxis)),
			color = dark,
			material = Enum.Material.Wood,
			collide = false,
		})
	end
end

local function buildProps(parent: Instance, origin: CFrame)
	local function at(x: number, y: number, z: number): CFrame
		return origin * CFrame.new(x, y, z)
	end
	local leaf = Color3.fromRGB(70, 150, 60)

	-- Bushes along the fence
	for _, spot in { { -40, 30 }, { -40, -10 }, { 40, 20 }, { 40, -25 }, { -38, 48 }, { 38, 48 } } do
		makePart(parent, {
			name = "Bush",
			shape = Enum.PartType.Ball,
			size = Vector3.new(7, 7, 7),
			cframe = at(spot[1], 2.5, spot[2]),
			color = leaf,
			material = Enum.Material.Grass,
			collide = false,
		})
	end

	-- Tree in the corner
	makePart(parent, {
		name = "TreeTrunk",
		size = Vector3.new(3, 22, 3),
		cframe = at(-38, 11, -38),
		color = Color3.fromRGB(110, 75, 45),
		material = Enum.Material.Wood,
		collide = false,
	})
	makePart(parent, {
		name = "TreeTop",
		shape = Enum.PartType.Ball,
		size = Vector3.new(18, 16, 18),
		cframe = at(-38, 25, -38),
		color = Color3.fromRGB(60, 135, 55),
		material = Enum.Material.Grass,
		collide = false,
	})

	-- BBQ grill on the patio
	makePart(parent, {
		name = "GrillBody",
		shape = Enum.PartType.Ball,
		size = Vector3.new(4, 4, 4),
		cframe = at(34, 4.5, 44),
		color = Color3.fromRGB(30, 30, 30),
		material = Enum.Material.Metal,
		collide = false,
	})
	for _, dx in { -1.2, 1.2 } do
		makePart(parent, {
			name = "GrillLeg",
			size = Vector3.new(0.3, 3.5, 0.3),
			cframe = at(34 + dx, 1.75, 44),
			color = Color3.fromRGB(50, 50, 50),
			material = Enum.Material.Metal,
			collide = false,
		})
	end

	-- Kiddie pool
	makePart(parent, {
		name = "KiddiePool",
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(1.4, 12, 12),
		cframe = at(30, 0.7, -8) * CFrame.Angles(0, 0, math.rad(90)),
		color = Color3.fromRGB(255, 120, 170),
		collide = false,
	})
	makePart(parent, {
		name = "PoolWater",
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(1.45, 10.5, 10.5),
		cframe = at(30, 0.75, -8) * CFrame.Angles(0, 0, math.rad(90)),
		color = Color3.fromRGB(90, 190, 255),
		material = Enum.Material.Glass,
		transparency = 0.3,
		collide = false,
	})

	-- Lawn chairs on the patio
	for i, x in { -30, -24 } do
		local chairColor = if i == 1
			then Color3.fromRGB(255, 200, 60)
			else Color3.fromRGB(80, 200, 160)
		makePart(parent, {
			name = "ChairSeat",
			size = Vector3.new(3.5, 0.4, 3.5),
			cframe = at(x, 1.8, 46),
			color = chairColor,
			collide = false,
		})
		makePart(parent, {
			name = "ChairBack",
			size = Vector3.new(3.5, 4, 0.4),
			cframe = at(x, 3.5, 47.9) * CFrame.Angles(math.rad(-15), 0, 0),
			color = chairColor,
			collide = false,
		})
	end

	-- Doghouse
	makePart(parent, {
		name = "Doghouse",
		size = Vector3.new(7, 5, 7),
		cframe = at(-36, 2.5, 8),
		color = Color3.fromRGB(200, 60, 50),
		material = Enum.Material.WoodPlanks,
		collide = false,
	})
	local roof = Instance.new("WedgePart")
	roof.Name = "DoghouseRoof"
	roof.Anchored = true
	roof.CanCollide = false
	roof.CanQuery = false
	roof.CanTouch = false
	roof.Size = Vector3.new(8, 3, 8)
	roof.CFrame = at(-36, 6.5, 8)
	roof.Color = Color3.fromRGB(80, 50, 40)
	roof.Parent = parent

	-- Garden gnome (very judgemental)
	makePart(parent, {
		name = "GnomeBody",
		size = Vector3.new(1.4, 2, 1.4),
		cframe = at(14, 1, 50),
		color = Color3.fromRGB(40, 90, 200),
		collide = false,
	})
	makePart(parent, {
		name = "GnomeHat",
		size = Vector3.new(1.2, 1.6, 1.2),
		cframe = at(14, 2.8, 50),
		color = Color3.fromRGB(220, 30, 30),
		collide = false,
	})
end

-- Extra set dressing: striped lawn, tiled patio, house facade, garage
-- details, basketball hoop, string lights and neighbourhood backdrop.
local function buildArt(parent: Instance, origin: CFrame)
	local function at(x: number, y: number, z: number): CFrame
		return origin * CFrame.new(x, y, z)
	end
	local hx, hz = W / 2, D / 2

	-- Mowed lawn stripes
	local stripeW = 10
	local count = math.floor(W / stripeW)
	for i = 0, count - 1 do
		if i % 2 == 0 then
			makePart(parent, {
				name = "LawnStripe",
				size = Vector3.new(stripeW, 0.04, D - 24),
				cframe = at(-hx + stripeW / 2 + i * stripeW, 0.02, -12),
				color = Color3.fromRGB(110, 190, 80),
				material = Enum.Material.Grass,
				collide = false,
			})
		end
	end

	-- Patio tiles (checker)
	local tile = 4
	for ix = 0, math.floor((W - 6) / tile) - 1 do
		for iz = 0, 4 do
			if (ix + iz) % 2 == 0 then
				makePart(parent, {
					name = "PatioTile",
					size = Vector3.new(tile - 0.15, 0.05, tile - 0.15),
					cframe = at(
						-(W - 6) / 2 + tile / 2 + ix * tile,
						0.42,
						hz - 20 + tile / 2 + iz * tile
					),
					color = Color3.fromRGB(205, 160, 120),
					material = Enum.Material.Slate,
					collide = false,
				})
			end
		end
	end

	-- House facade behind the patio
	local houseZ = hz + 6
	makePart(parent, {
		name = "HouseWall",
		size = Vector3.new(W + 10, 26, 2),
		cframe = at(0, 13, houseZ),
		color = Color3.fromRGB(250, 236, 205),
		material = Enum.Material.WoodPlanks,
	})
	for i = 0, 7 do
		makePart(parent, {
			name = "Siding",
			size = Vector3.new(W + 10.2, 0.25, 2.2),
			cframe = at(0, 2 + i * 3, houseZ),
			color = Color3.fromRGB(225, 205, 170),
			collide = false,
		})
	end
	for _, x in { -28, 28 } do
		makePart(parent, {
			name = "WindowFrame",
			size = Vector3.new(9, 7, 2.3),
			cframe = at(x, 12, houseZ),
			color = Color3.fromRGB(255, 255, 255),
			collide = false,
		})
		makePart(parent, {
			name = "Window",
			size = Vector3.new(8, 6, 2.4),
			cframe = at(x, 12, houseZ),
			color = Color3.fromRGB(140, 200, 255),
			material = Enum.Material.Glass,
			transparency = 0.2,
			collide = false,
		})
		makePart(parent, {
			name = "WindowCross",
			size = Vector3.new(0.4, 6, 2.5),
			cframe = at(x, 12, houseZ),
			color = Color3.fromRGB(255, 255, 255),
			collide = false,
		})
	end
	makePart(parent, {
		name = "BackDoor",
		size = Vector3.new(6, 10, 2.3),
		cframe = at(0, 5, houseZ),
		color = Color3.fromRGB(70, 140, 200),
		collide = false,
	})
	makePart(parent, {
		name = "DoorKnob",
		shape = Enum.PartType.Ball,
		size = Vector3.new(0.6, 0.6, 0.6),
		cframe = at(2, 5, houseZ - 1.3),
		color = Color3.fromRGB(255, 210, 60),
		material = Enum.Material.Metal,
		collide = false,
	})
	local roof = Instance.new("WedgePart")
	roof.Name = "HouseRoof"
	roof.Anchored = true
	roof.CanCollide = false
	roof.CanQuery = false
	roof.Size = Vector3.new(W + 14, 10, 10)
	roof.CFrame = at(0, 31, houseZ + 3) * CFrame.Angles(0, math.rad(180), 0)
	roof.Color = Color3.fromRGB(170, 70, 60)
	roof.Material = Enum.Material.Slate
	roof.Parent = parent

	-- Garage dressing: gable roof, basketball hoop
	local garageFront = -hz
	local gableW = 34
	for _, side in { -1, 1 } do
		local gable = Instance.new("WedgePart")
		gable.Name = "GarageGable"
		gable.Anchored = true
		gable.CanCollide = false
		gable.CanQuery = false
		gable.Size = Vector3.new(26, 7, gableW / 2)
		gable.CFrame = at(side * gableW / 4, 24.5, garageFront - 11)
			* CFrame.Angles(0, math.rad(90 * side), 0)
		gable.Color = Color3.fromRGB(90, 70, 70)
		gable.Material = Enum.Material.Slate
		gable.Parent = parent
	end
	makePart(parent, {
		name = "Backboard",
		size = Vector3.new(7, 4.5, 0.3),
		cframe = at(0, 23, garageFront + 0.5),
		color = Color3.fromRGB(255, 255, 255),
		collide = false,
	})
	makePart(parent, {
		name = "BackboardSquare",
		size = Vector3.new(2.6, 2, 0.35),
		cframe = at(0, 22.4, garageFront + 0.45),
		color = Color3.fromRGB(230, 50, 40),
		collide = false,
	})
	makePart(parent, {
		name = "Rim",
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(0.25, 2.6, 2.6),
		cframe = at(0, 21.2, garageFront + 2) * CFrame.Angles(0, 0, math.rad(90)),
		color = Color3.fromRGB(255, 120, 30),
		material = Enum.Material.Metal,
		collide = false,
	})

	-- String lights zig-zagging over the yard
	local bulbColors = {
		Color3.fromRGB(255, 90, 90),
		Color3.fromRGB(255, 220, 80),
		Color3.fromRGB(90, 220, 120),
		Color3.fromRGB(90, 170, 255),
	}
	for run = 0, 2 do
		local z = -30 + run * 30
		for i = 0, 18 do
			local x = -hx + 2 + i * (W - 4) / 18
			local sag = math.sin(i / 18 * math.pi) * 3
			makePart(parent, {
				name = "Bulb",
				shape = Enum.PartType.Ball,
				size = Vector3.new(0.7, 0.7, 0.7),
				cframe = at(x, 16 - sag, z),
				color = bulbColors[(i % #bulbColors) + 1],
				material = Enum.Material.Neon,
				collide = false,
			})
		end
	end

	-- Neighbourhood backdrop: tree line and rooftops beyond the fence
	for i = 0, 9 do
		local x = -hx - 10 + i * (W + 20) / 9
		for _, z in { -hz - 34, hz + 24 } do
			makePart(parent, {
				name = "BackdropTree",
				shape = Enum.PartType.Ball,
				size = Vector3.new(16, 16, 16),
				cframe = at(x + (i % 2) * 4, 14 + (i % 3) * 2, z),
				color = Color3.fromRGB(70 + (i % 3) * 10, 150, 70),
				material = Enum.Material.Grass,
				collide = false,
			})
		end
	end
	for _, side in { -1, 1 } do
		for i = 0, 2 do
			makePart(parent, {
				name = "NeighbourHouse",
				size = Vector3.new(18, 16, 20),
				cframe = at(side * (hx + 22), 8, -40 + i * 38),
				color = ({
					Color3.fromRGB(240, 200, 200),
					Color3.fromRGB(200, 230, 240),
					Color3.fromRGB(250, 240, 190),
				})[i + 1],
				material = Enum.Material.WoodPlanks,
				collide = false,
			})
			local r = Instance.new("WedgePart")
			r.Anchored = true
			r.CanCollide = false
			r.CanQuery = false
			r.Size = Vector3.new(20, 7, 11)
			r.CFrame = at(side * (hx + 22), 19.5, -40 + i * 38 + 5)
			r.Color = Color3.fromRGB(120, 60, 50)
			r.Parent = parent
			local r2 = r:Clone()
			r2.CFrame = at(side * (hx + 22), 19.5, -40 + i * 38 - 5)
				* CFrame.Angles(0, math.rad(180), 0)
			r2.Parent = parent
		end
	end
end

function ArenaBuilder.build(slot: number): Arena
	local origin = CFrame.new((slot - 1) * GameConfig.ARENA_SPACING, GameConfig.ARENA_ALTITUDE, 0)
	local model = Instance.new("Model")
	model.Name = "BackyardArena_" .. slot

	local props = Instance.new("Folder")
	props.Name = "Props"
	props.Parent = model
	local bounds = Instance.new("Folder")
	bounds.Name = "Boundaries"
	bounds.Parent = model

	-- Ground: grass yard with a patio slab at the player's end (+Z)
	makePart(model, {
		name = "Grass",
		size = Vector3.new(W + 40, 2, D + 40),
		cframe = origin * CFrame.new(0, -1, 0),
		color = Color3.fromRGB(96, 170, 70),
		material = Enum.Material.Grass,
	})
	makePart(model, {
		name = "Patio",
		size = Vector3.new(W - 6, 0.4, 22),
		cframe = origin * CFrame.new(0, 0.2, D / 2 - 11),
		color = Color3.fromRGB(190, 180, 165),
		material = Enum.Material.Concrete,
	})
	-- Fight ring marking (paint on the grass)
	makePart(model, {
		name = "RingPaint",
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(0.1, 40, 40),
		cframe = origin * CFrame.new(0, 0.06, -6) * CFrame.Angles(0, 0, math.rad(90)),
		color = Color3.fromRGB(240, 240, 220),
		material = Enum.Material.SmoothPlastic,
		transparency = 0.55,
		collide = false,
	})

	-- Fence on three sides (garage replaces the far fence around the door)
	local hx, hz = W / 2, D / 2
	buildFenceRun(props, origin * Vector3.new(-hx, 0, hz), origin * Vector3.new(hx, 0, hz))
	buildFenceRun(props, origin * Vector3.new(-hx, 0, -hz), origin * Vector3.new(-hx, 0, hz))
	buildFenceRun(props, origin * Vector3.new(hx, 0, -hz), origin * Vector3.new(hx, 0, hz))
	buildFenceRun(
		props,
		origin * Vector3.new(-hx, 0, -hz),
		origin * Vector3.new(-DOOR_W / 2 - 6, 0, -hz)
	)
	buildFenceRun(
		props,
		origin * Vector3.new(DOOR_W / 2 + 6, 0, -hz),
		origin * Vector3.new(hx, 0, -hz)
	)

	-- Garage building
	local garage = Instance.new("Model")
	garage.Name = "Garage"
	garage.Parent = model
	local garageColor = Color3.fromRGB(225, 215, 195)
	local gz = -hz - GARAGE_DEPTH / 2
	local garageW = DOOR_W + 12
	local garageH = DOOR_H + 6
	makePart(garage, {
		name = "Floor",
		size = Vector3.new(garageW, 1, GARAGE_DEPTH),
		cframe = origin * CFrame.new(0, -0.4, gz),
		color = Color3.fromRGB(120, 120, 125),
		material = Enum.Material.Concrete,
	})
	makePart(garage, {
		name = "BackWall",
		size = Vector3.new(garageW, garageH, 1),
		cframe = origin * CFrame.new(0, garageH / 2, gz - GARAGE_DEPTH / 2),
		color = garageColor,
		material = Enum.Material.Brick,
	})
	for _, side in { -1, 1 } do
		makePart(garage, {
			name = "SideWall",
			size = Vector3.new(1, garageH, GARAGE_DEPTH),
			cframe = origin * CFrame.new(side * garageW / 2, garageH / 2, gz),
			color = garageColor,
			material = Enum.Material.Brick,
		})
		makePart(garage, {
			name = "FrontPillar",
			size = Vector3.new(6, garageH, 1.5),
			cframe = origin * CFrame.new(side * (DOOR_W / 2 + 3), garageH / 2, -hz),
			color = garageColor,
			material = Enum.Material.Brick,
		})
	end
	makePart(garage, {
		name = "Header",
		size = Vector3.new(garageW, garageH - DOOR_H, 1.5),
		cframe = origin * CFrame.new(0, DOOR_H + (garageH - DOOR_H) / 2, -hz),
		color = garageColor,
		material = Enum.Material.Brick,
	})
	makePart(garage, {
		name = "Roof",
		size = Vector3.new(garageW + 2, 1, GARAGE_DEPTH + 2),
		cframe = origin * CFrame.new(0, garageH + 0.5, gz),
		color = Color3.fromRGB(90, 70, 60),
		material = Enum.Material.Slate,
	})
	local light = Instance.new("PointLight")
	light.Brightness = 2
	light.Range = 18
	light.Color = Color3.fromRGB(255, 220, 160)
	light.Parent = makePart(garage, {
		name = "GarageLight",
		size = Vector3.new(2, 0.4, 2),
		cframe = origin * CFrame.new(0, garageH - 0.3, gz),
		color = Color3.fromRGB(255, 240, 200),
		material = Enum.Material.Neon,
		collide = false,
	})

	local doorClosed = origin * CFrame.new(0, DOOR_H / 2, -hz)
	-- Open = rolled up flat under the garage roof
	local doorOpen = origin
		* CFrame.new(0, DOOR_H + 1, -hz - DOOR_H / 2)
		* CFrame.Angles(math.rad(90), 0, 0)
	local door = makePart(garage, {
		name = "GarageDoor",
		size = Vector3.new(DOOR_W, DOOR_H, 0.8),
		cframe = doorClosed,
		color = Color3.fromRGB(245, 245, 245),
		material = Enum.Material.CorrodedMetal,
	})
	door.CustomPhysicalProperties = BOUNCY
	for i = 1, 5 do
		local panel = makePart(garage, {
			name = "DoorPanelLine",
			size = Vector3.new(DOOR_W - 0.4, 0.2, 0.2),
			cframe = doorClosed * CFrame.new(0, -DOOR_H / 2 + i * DOOR_H / 6, 0.45),
			color = Color3.fromRGB(190, 190, 195),
			collide = false,
		})
		panel.Anchored = false
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = door
		weld.Part1 = panel
		weld.Parent = panel
	end

	-- Invisible bouncy boundaries along the fence line + ceiling
	local t = 4
	makeInvisibleWall(
		bounds,
		Vector3.new(W + 2 * t, WALL_H, t),
		origin * CFrame.new(0, WALL_H / 2, hz + t / 2),
		"WallSouth"
	)
	makeInvisibleWall(
		bounds,
		Vector3.new(t, WALL_H, D + 2 * t),
		origin * CFrame.new(-hx - t / 2, WALL_H / 2, 0),
		"WallWest"
	)
	makeInvisibleWall(
		bounds,
		Vector3.new(t, WALL_H, D + 2 * t),
		origin * CFrame.new(hx + t / 2, WALL_H / 2, 0),
		"WallEast"
	)
	local sideW = (W - DOOR_W) / 2
	for _, side in { -1, 1 } do
		makeInvisibleWall(
			bounds,
			Vector3.new(sideW, WALL_H, t),
			origin * CFrame.new(side * (DOOR_W / 2 + sideW / 2), WALL_H / 2, -hz - t / 2),
			"WallNorth"
		)
	end
	-- Above the garage door opening
	makeInvisibleWall(
		bounds,
		Vector3.new(DOOR_W, WALL_H - DOOR_H, t),
		origin * CFrame.new(0, DOOR_H + (WALL_H - DOOR_H) / 2, -hz - t / 2),
		"WallAboveDoor"
	)
	makeInvisibleWall(
		bounds,
		Vector3.new(W + 2 * t, t, D + 2 * t),
		origin * CFrame.new(0, WALL_H + t / 2, 0),
		"Ceiling"
	)

	buildProps(props, origin)
	buildArt(props, origin)

	model.Parent = workspace

	local center = (origin * CFrame.new(0, 0, -6)).Position
	local playerSide = origin.LookVector * -1 -- origin faces -Z by default; patio is +Z
	local enemyMarkPos = center + Vector3.new(0, 0, -4)
	local spawnPos = (origin * CFrame.new(0, 3, hz - 14)).Position
	local enemySpawnPos = (origin * CFrame.new(0, 0, gz)).Position

	return {
		slot = slot,
		model = model,
		origin = origin,
		center = center,
		playerSpawn = CFrame.lookAt(spawnPos, spawnPos - playerSide),
		enemySpawn = CFrame.lookAt(enemySpawnPos, enemySpawnPos + playerSide),
		enemyMark = CFrame.lookAt(enemyMarkPos, enemyMarkPos + playerSide),
		door = door,
		doorClosed = doorClosed,
		doorOpen = doorOpen,
		doorPosition = doorClosed.Position,
		playerSide = playerSide,
		minY = origin.Position.Y - 25,
	}
end

function ArenaBuilder.destroy(arena: Arena)
	arena.model:Destroy()
end

return ArenaBuilder
