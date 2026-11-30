--!strict
-- Builds the held weapon model (newspaper / flip-flop) and welds it to the
-- character's right hand. Works for both R15 and R6 avatars.

local WeaponVisuals = {}

local WEAPON_NAME = "SmackyardWeapon"

local function findHand(character: Model): BasePart?
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if hand and hand:IsA("BasePart") then
		return hand
	end
	return nil
end

local function part(parent: Instance, size: Vector3, color: Color3, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function weld(a: BasePart, b: BasePart, c0: CFrame)
	local w = Instance.new("Weld")
	w.Part0 = a
	w.Part1 = b
	w.C0 = c0
	w.Parent = b
end

-- Grip offset: the weapon points forward out of the fist.
local function gripCFrame(hand: BasePart, length: number): CFrame
	local downOffset = -hand.Size.Y / 2
	return CFrame.new(0, downOffset, -length / 2 + 0.3)
end

local BUILDERS: { [string]: (Model, BasePart) -> () } = {
	Newspaper = function(model, hand)
		local length = 3.6
		local roll = part(
			model,
			Vector3.new(length, 0.7, 0.7),
			Color3.fromRGB(225, 222, 210),
			Enum.PartType.Cylinder
		)
		roll.Name = "Handle"
		roll.Material = Enum.Material.Fabric
		weld(hand, roll, gripCFrame(hand, length) * CFrame.Angles(0, math.rad(90), 0))
		for _, x in { -0.8, 0.9 } do
			local band = part(
				model,
				Vector3.new(0.2, 0.75, 0.75),
				Color3.fromRGB(200, 40, 40),
				Enum.PartType.Cylinder
			)
			weld(roll, band, CFrame.new(x, 0, 0))
		end
		local headline = part(model, Vector3.new(1.2, 0.05, 0.4), Color3.fromRGB(40, 40, 40))
		weld(roll, headline, CFrame.new(0.2, 0.36, 0))
	end,
	FlipFlop = function(model, hand)
		local length = 3
		local sole = part(model, Vector3.new(1.3, 0.3, length), Color3.fromRGB(255, 90, 160))
		sole.Name = "Handle"
		weld(hand, sole, gripCFrame(hand, length) * CFrame.Angles(0, 0, math.rad(90)))
		local insole =
			part(model, Vector3.new(1.2, 0.05, length - 0.2), Color3.fromRGB(255, 220, 90))
		weld(sole, insole, CFrame.new(0, 0.17, 0))
		for _, x in { -0.4, 0.4 } do
			local strap = part(model, Vector3.new(0.15, 0.5, 1.1), Color3.fromRGB(40, 200, 220))
			weld(
				sole,
				strap,
				CFrame.new(x, 0.35, -0.4) * CFrame.Angles(0, x > 0 and -0.6 or 0.6, 0)
			)
		end
	end,
}

function WeaponVisuals.attach(character: Model, weaponId: string)
	local existing = character:FindFirstChild(WEAPON_NAME)
	if existing then
		existing:Destroy()
	end
	local builder = BUILDERS[weaponId]
	local hand = findHand(character)
	if not builder or not hand then
		return -- bare hands
	end
	local model = Instance.new("Model")
	model.Name = WEAPON_NAME
	builder(model, hand)
	model.Parent = character
end

return WeaponVisuals
