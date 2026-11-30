--!strict
-- Procedural arm animations for the local player's avatar (no uploaded
-- animation assets needed). Tweens shoulder Motor6D.C0 on top of the default
-- Animate script, and handles both R15 and R6 rigs.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local CharacterAnim = {}

type Joint = { motor: Motor6D, base: CFrame, r6: boolean }

local joints: { [string]: Joint } = {}
local tweens: { [Motor6D]: Tween } = {}

local function findMotor(
	character: Model,
	r15Part: string,
	r15Name: string,
	r6Name: string
): (Motor6D?, boolean)
	local part = character:FindFirstChild(r15Part)
	if part then
		local m = part:FindFirstChild(r15Name)
		if m and m:IsA("Motor6D") then
			return m, false
		end
	end
	local torso = character:FindFirstChild("Torso")
	if torso then
		local m = torso:FindFirstChild(r6Name)
		if m and m:IsA("Motor6D") then
			return m, true
		end
	end
	return nil, false
end

function CharacterAnim.bind(character: Model)
	table.clear(joints)
	table.clear(tweens)
	local right, rightR6 = findMotor(character, "RightUpperArm", "RightShoulder", "Right Shoulder")
	local left, leftR6 = findMotor(character, "LeftUpperArm", "LeftShoulder", "Left Shoulder")
	if right then
		joints.Right = { motor = right, base = right.C0, r6 = rightR6 }
	end
	if left then
		joints.Left = { motor = left, base = left.C0, r6 = leftR6 }
	end
end

-- pitch: degrees the arm swings forward/up from hanging (90 = pointing ahead).
-- roll: degrees the arm swings outward (positive = away from the body).
local function armRotation(side: string, joint: Joint, pitch: number, roll: number): CFrame
	local p, r = math.rad(pitch), math.rad(roll)
	if joint.r6 then
		-- R6 shoulder joints are rotated 90 degrees; forward swing is about Z.
		local sign = if side == "Right" then 1 else -1
		return CFrame.Angles(0, 0, p * sign) * CFrame.Angles(r * sign, 0, 0)
	end
	local sign = if side == "Right" then 1 else -1
	return CFrame.Angles(p, 0, 0) * CFrame.Angles(0, 0, r * sign)
end

function CharacterAnim.arm(
	side: string,
	pitch: number,
	roll: number,
	duration: number,
	style: Enum.EasingStyle?
)
	local joint = joints[side]
	if not joint or not joint.motor.Parent then
		return
	end
	local existing = tweens[joint.motor]
	if existing then
		existing:Cancel()
	end
	local goal = joint.base * armRotation(side, joint, pitch, roll)
	if duration <= 0 then
		joint.motor.C0 = goal
		return
	end
	local tween = TweenService:Create(
		joint.motor,
		TweenInfo.new(duration, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ C0 = goal }
	)
	tweens[joint.motor] = tween
	tween:Play()
end

function CharacterAnim.rest(duration: number)
	CharacterAnim.arm("Right", 0, 0, duration)
	CharacterAnim.arm("Left", 0, 0, duration)
end

-- Quick smack: arm snaps forward then returns.
function CharacterAnim.lightSwing(comboIndex: number, holdingWeapon: boolean)
	local side = if holdingWeapon or comboIndex % 2 == 1 then "Right" else "Left"
	if holdingWeapon then
		-- Overhead-to-forward slap arc.
		CharacterAnim.arm(side, 160, 10, 0.05)
		task.delay(0.05, function()
			CharacterAnim.arm(side, 70, -10, 0.07, Enum.EasingStyle.Back)
		end)
	else
		CharacterAnim.arm(
			side,
			95,
			if comboIndex == 3 then 25 else -10,
			0.06,
			Enum.EasingStyle.Back
		)
	end
	task.delay(0.16, function()
		CharacterAnim.arm(side, 0, 0, 0.15)
	end)
end

function CharacterAnim.heavyWindup(windup: number)
	CharacterAnim.arm("Right", -50, 30, windup * 0.9)
	CharacterAnim.arm("Left", 40, 10, windup * 0.9)
	task.delay(windup, function()
		CharacterAnim.arm("Right", 110, -15, 0.06, Enum.EasingStyle.Back)
		CharacterAnim.arm("Left", -20, 10, 0.06)
		task.delay(0.25, function()
			CharacterAnim.rest(0.2)
		end)
	end)
end

function CharacterAnim.flail(duration: number)
	CharacterAnim.arm("Right", 150, 60, 0.1)
	CharacterAnim.arm("Left", 150, 60, 0.1)
	task.delay(duration, function()
		CharacterAnim.rest(0.2)
	end)
end

local player = Players.LocalPlayer
player.CharacterAdded:Connect(function(character)
	character:WaitForChild("Humanoid")
	task.wait(0.1)
	CharacterAnim.bind(character)
end)
if player.Character then
	task.spawn(CharacterAnim.bind, player.Character)
end

return CharacterAnim
