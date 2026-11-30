--!strict
-- The local player's avatar animation layer: full-body attack clips played
-- through ProcAnimator (smooth, over the stock walk/idle), a real physics
-- ragdoll for big hits, and the slow-motion kneel-and-collapse KO.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Animations = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Animations"))
local ProcAnimator = require(script.Parent:WaitForChild("ProcAnimator"))

local player = Players.LocalPlayer

local CharacterAnim = {}

local rig: ProcAnimator.Rig? = nil
local ragdollToken = 0
local koActive = false

local function getCharacter(): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	if not character then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") then
		return nil, nil, nil
	end
	return character, humanoid, root
end

function CharacterAnim.bind(character: Model)
	if rig then
		ProcAnimator.destroy(rig)
		rig = nil
	end
	koActive = false
	ragdollToken += 1
	-- Wait for the R15 joints to exist.
	character:WaitForChild("UpperTorso", 5)
	character:WaitForChild("RightUpperArm", 5)
	rig = ProcAnimator.newRig(ProcAnimator.collectMotors(character), true, nil)
end

function CharacterAnim.play(name: string, speed: number?)
	local anim = Animations.Player[name]
	if rig and anim and not koActive then
		ProcAnimator.play(rig, anim, name, speed)
	end
end

function CharacterAnim.stop()
	if rig then
		ProcAnimator.stop(rig)
	end
end

----------------------------------------------------------------------------
-- Ragdoll
----------------------------------------------------------------------------

type RagdollState = { sockets: { Instance }, motors: { Motor6D }, collide: { [BasePart]: boolean } }

local function enableRagdoll(character: Model): RagdollState
	local state: RagdollState = { sockets = {}, motors = {}, collide = {} }
	for _, d in character:GetDescendants() do
		if
			d:IsA("Motor6D")
			and d.Name ~= "Root"
			and d.Name ~= "RootJoint"
			and d.Part0
			and d.Part1
		then
			local a0 = Instance.new("Attachment")
			a0.Name = "RagdollA0"
			a0.CFrame = d.C0
			a0.Parent = d.Part0
			local a1 = Instance.new("Attachment")
			a1.Name = "RagdollA1"
			a1.CFrame = d.C1
			a1.Parent = d.Part1
			local socket = Instance.new("BallSocketConstraint")
			socket.Attachment0 = a0
			socket.Attachment1 = a1
			socket.LimitsEnabled = true
			socket.UpperAngle = if string.find(d.Name, "Neck") then 30 else 70
			socket.TwistLimitsEnabled = true
			socket.TwistLowerAngle = -40
			socket.TwistUpperAngle = 40
			socket.Parent = d.Part0
			table.insert(state.sockets, socket)
			table.insert(state.sockets, a0)
			table.insert(state.sockets, a1)
			d.Enabled = false
			table.insert(state.motors, d)
		end
	end
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			state.collide[d] = d.CanCollide
			d.CanCollide = true
		end
	end
	return state
end

local function disableRagdoll(state: RagdollState)
	for _, inst in state.sockets do
		inst:Destroy()
	end
	for _, motor in state.motors do
		if motor.Parent then
			motor.Enabled = true
		end
	end
	for part, collide in state.collide do
		if part.Parent then
			part.CanCollide = collide
		end
	end
end

-- Flops the character for `duration` seconds with an initial `velocity`.
function CharacterAnim.ragdoll(velocity: Vector3, duration: number)
	local character, humanoid, root = getCharacter()
	if not character or not humanoid or not root or koActive then
		return
	end
	ragdollToken += 1
	local token = ragdollToken
	if rig then
		rig.enabled = false
	end
	humanoid:SetStateEnabled(Enum.HumanoidStateType.GettingUp, false)
	humanoid:ChangeState(Enum.HumanoidStateType.Physics)
	local state = enableRagdoll(character)
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") then
			d.AssemblyLinearVelocity = velocity
		end
	end
	root.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 8

	task.delay(duration, function()
		disableRagdoll(state)
		if token ~= ragdollToken or not humanoid.Parent then
			return
		end
		if rig then
			rig.enabled = true
		end
		humanoid:SetStateEnabled(Enum.HumanoidStateType.GettingUp, true)
		if humanoid.Health > 0 and not koActive then
			local look = root.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude < 1e-3 then
				flat = Vector3.new(0, 0, -1)
			end
			local pos = root.Position + Vector3.new(0, 1.5, 0)
			root.AssemblyAngularVelocity = Vector3.zero
			root.CFrame = CFrame.lookAt(pos, pos + flat)
			humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end)
end

----------------------------------------------------------------------------
-- KO
----------------------------------------------------------------------------

function CharacterAnim.isKO(): boolean
	return koActive
end

-- Slow-motion knockout: stagger, drop to the knees, then collapse forward.
function CharacterAnim.knockOut()
	local character, humanoid, root = getCharacter()
	if not character or not humanoid or not root then
		return
	end
	ragdollToken += 1 -- cancel any pending ragdoll recovery
	koActive = true
	if rig then
		rig.enabled = true
	end
	-- Settle the body upright on the ground first.
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 1e-3 then
		flat = Vector3.new(0, 0, -1)
	end
	root.CFrame = CFrame.lookAt(root.Position, root.Position + flat)
	root.Anchored = true
	humanoid.AutoRotate = false
	if rig then
		ProcAnimator.play(rig, Animations.Player.KO, "KO", 1)
	end
end

function CharacterAnim.clearKO()
	if not koActive then
		return
	end
	koActive = false
	local _, humanoid, root = getCharacter()
	if root then
		root.Anchored = false
	end
	if humanoid then
		humanoid.AutoRotate = true
	end
	if rig then
		ProcAnimator.stop(rig)
	end
end

player.CharacterAdded:Connect(CharacterAnim.bind)
if player.Character then
	task.spawn(CharacterAnim.bind, player.Character)
end

return CharacterAnim
