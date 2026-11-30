--!strict
-- Client-side enemy presentation: smooth render-rate animation (stance, walk
-- cycle, idle bounce, and every attack / intro clip the server triggers), plus
-- the black cartoon outline. The server only says which clip to play.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Animations = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Animations"))
local FxController = require(script.Parent:WaitForChild("FxController"))
local ProcAnimator = require(script.Parent:WaitForChild("ProcAnimator"))

local EnemyVisuals = {}

type Pose = Animations.Pose

local rigs: { [Model]: ProcAnimator.Rig } = {}

local function stancePose(enemyId: string): Pose
	local clip = if enemyId == "TrashCan"
		then Animations.Enemy.StanceSensei
		else Animations.Enemy.StanceBrawler
	return clip.keyframes[1].pose
end

local function setup(model: Model)
	if rigs[model] then
		return
	end
	local root = model:WaitForChild("HumanoidRootPart", 5)
	local torso = model:WaitForChild("Core", 5)
	if not root or not torso or not root:IsA("BasePart") then
		return
	end
	-- Wait until the joints have replicated.
	local deadline = os.clock() + 5
	local motors = ProcAnimator.collectMotors(model)
	while
		(not motors.RightShoulder or not motors.LeftHip or not motors.Torso)
		and os.clock() < deadline
	do
		task.wait(0.1)
		motors = ProcAnimator.collectMotors(model)
	end
	if not model.Parent then
		return
	end

	local enemyId = tostring(model:GetAttribute("EnemyId"))
	local stance = stancePose(enemyId)
	local walkPhase = 0
	local walkBlend = 0
	local activeBlend = 0
	local bouncy = enemyId == "WaterBottle"
	local rootPart = root :: BasePart

	local function basePose(dt: number, now: number): Pose?
		local pose: Pose = {}
		local v = rootPart.AssemblyLinearVelocity
		local speed = Vector3.new(v.X, 0, v.Z).Magnitude
		local walking = if speed > 1.5 then 1 else 0
		walkBlend += (walking - walkBlend) * math.min(dt * 10, 1)
		local active = if model:GetAttribute("Active") == true then 1 else 0
		activeBlend += (active - activeBlend) * math.min(dt * 6, 1)
		walkPhase += dt * (5 + speed * 0.45)

		local swing = math.sin(walkPhase) * walkBlend
		local bob = math.abs(math.cos(walkPhase)) * 0.25 * walkBlend
		local idleBob = math.sin(now * (if bouncy then 9 else 3)) * (if bouncy then 0.14 else 0.06)
		pose.Torso = CFrame.new(0, bob + idleBob * (1 - walkBlend), 0)
			* CFrame.Angles(math.rad(-7 * walkBlend), swing * 0.12, 0)
		pose.RightHip = CFrame.Angles(swing * 0.75, 0, 0)
		pose.LeftHip = CFrame.Angles(-swing * 0.75, 0, 0)
		-- Arms: relaxed swagger swing when walking out, fighting stance when active.
		for _, name in { "RightShoulder", "LeftShoulder", "RightElbow", "LeftElbow" } do
			local fight = stance[name] or CFrame.identity
			local relaxed = if name == "RightShoulder"
				then CFrame.Angles(-swing * 0.5, 0, math.rad(10))
				elseif name == "LeftShoulder" then CFrame.Angles(swing * 0.5, 0, math.rad(-10))
				else CFrame.Angles(math.rad(20), 0, 0)
			pose[name] = relaxed:Lerp(fight, activeBlend)
		end
		return pose
	end

	local rig = ProcAnimator.newRig(motors, false, basePose)
	rigs[model] = rig

	-- Cartoon outline (also used for attack telegraph flashes).
	local outline = Instance.new("Highlight")
	outline.Name = "SmackOutline"
	outline.FillTransparency = 1
	outline.FillColor = Color3.fromRGB(255, 60, 60)
	outline.OutlineColor = Color3.fromRGB(15, 15, 20)
	outline.OutlineTransparency = 0
	outline.DepthMode = Enum.HighlightDepthMode.Occluded
	outline.Parent = model

	model:GetAttributeChangedSignal("Ragdoll"):Connect(function()
		rig.enabled = model:GetAttribute("Ragdoll") ~= true
	end)
	model:GetAttributeChangedSignal("Defeated"):Connect(function()
		ProcAnimator.destroy(rig)
		rigs[model] = nil
		outline:Destroy()
	end)
	model.AncestryChanged:Connect(function(_, parent)
		if not parent then
			ProcAnimator.destroy(rig)
			rigs[model] = nil
		end
	end)
end

local function consider(inst: Instance)
	if inst:IsA("Model") and inst:GetAttribute("EnemyId") then
		task.spawn(setup, inst)
	end
end

function EnemyVisuals.init()
	FxController.register("EnemyAnim", function(data)
		local model = data.model
		if typeof(model) ~= "Instance" or not model:IsA("Model") then
			return
		end
		local rig = rigs[model]
		if not rig then
			setup(model)
			rig = rigs[model]
			if not rig then
				return
			end
		end
		local name = data.name
		if name == "Stop" then
			ProcAnimator.stop(rig)
			return
		end
		local clip = Animations.Enemy[name]
		if clip then
			ProcAnimator.play(
				rig,
				clip,
				name,
				if typeof(data.speed) == "number" then data.speed else 1
			)
		end
	end)
end

function EnemyVisuals.start()
	workspace.DescendantAdded:Connect(consider)
	for _, d in workspace:GetDescendants() do
		consider(d)
	end
	-- Give the local player a matching outline for the cel-shaded look.
	local player = Players.LocalPlayer
	local function outlinePlayer(character: Model)
		local h = Instance.new("Highlight")
		h.Name = "SmackOutline"
		h.FillTransparency = 1
		h.OutlineColor = Color3.fromRGB(15, 15, 20)
		h.OutlineTransparency = 0.15
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Parent = character
	end
	player.CharacterAdded:Connect(outlinePlayer)
	if player.Character then
		outlinePlayer(player.Character)
	end
end

return EnemyVisuals
