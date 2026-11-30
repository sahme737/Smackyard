--!strict
-- Smooth procedural keyframe animator. Plays Animations.luau clips by writing
-- Motor6D.Transform every frame in RunService.PreSimulation, i.e. after the
-- default Animator has stepped, so our pose wins (or blends) over the stock
-- walk/idle without needing uploaded animation assets. Runs at render rate,
-- so it is always smooth (unlike server-tweened joints).

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Animations = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Animations"))

type Anim = Animations.Anim
type Pose = Animations.Pose

export type BasePoseFn = (dt: number, now: number) -> Pose?

export type Rig = {
	motors: { [string]: Motor6D },
	current: Anim?,
	currentName: string?,
	startTime: number,
	speed: number,
	stopTime: number?, -- when set, fading out toward base
	basePose: BasePoseFn?,
	usesAnimator: boolean, -- true for player characters (keep stock Animator output as base)
	enabled: boolean,
	destroyed: boolean,
	lastWritten: { [Motor6D]: CFrame },
}

local ProcAnimator = {}

local rigs: { [Rig]: boolean } = {}

function ProcAnimator.newRig(
	motors: { [string]: Motor6D },
	usesAnimator: boolean,
	basePose: BasePoseFn?
): Rig
	local rig: Rig = {
		motors = motors,
		current = nil,
		currentName = nil,
		startTime = 0,
		speed = 1,
		stopTime = nil,
		basePose = basePose,
		usesAnimator = usesAnimator,
		enabled = true,
		destroyed = false,
		lastWritten = {},
	}
	rigs[rig] = true
	return rig
end

function ProcAnimator.destroy(rig: Rig)
	rig.destroyed = true
	rigs[rig] = nil
	for _, motor in rig.motors do
		if motor.Parent then
			motor.Transform = CFrame.identity
		end
	end
end

-- Collects every Motor6D under `model` keyed by name.
function ProcAnimator.collectMotors(model: Instance): { [string]: Motor6D }
	local motors: { [string]: Motor6D } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") then
			motors[d.Name] = d
		end
	end
	return motors
end

function ProcAnimator.play(rig: Rig, anim: Anim, name: string?, speed: number?)
	rig.current = anim
	rig.currentName = name
	rig.startTime = os.clock()
	rig.speed = speed or 1
	rig.stopTime = nil
end

function ProcAnimator.stop(rig: Rig)
	if rig.current then
		rig.stopTime = os.clock()
	end
end

function ProcAnimator.isPlaying(rig: Rig, name: string): boolean
	return rig.current ~= nil and rig.currentName == name and rig.stopTime == nil
end

local function poseValue(pose: Pose, joint: string, base: CFrame): CFrame
	return pose[joint] or base
end

-- Samples `anim` at time `t` (seconds). Returns per-joint CFrames.
local function sample(anim: Anim, t: number, base: Pose, jointNames: { [string]: Motor6D }): Pose
	local out: Pose = {}
	local kfs = anim.keyframes
	local n = #kfs
	-- Find the keyframe pair around t. Keyframe "0" is implicit = base pose.
	local prevT, prevPose = 0, nil :: Pose?
	local nextKf = kfs[n]
	for i = 1, n do
		if kfs[i].t >= t then
			nextKf = kfs[i]
			if i > 1 then
				prevT = kfs[i - 1].t
				prevPose = kfs[i - 1].pose
			end
			break
		end
		if i == n then
			prevT = kfs[n].t
			prevPose = kfs[n].pose
		end
	end
	local span = nextKf.t - prevT
	local alpha = if span > 1e-4 then math.clamp((t - prevT) / span, 0, 1) else 1
	if t >= kfs[n].t then
		alpha = 1
		prevPose = kfs[n].pose
		nextKf = kfs[n]
	end
	local eased = TweenService:GetValue(
		alpha,
		nextKf.ease or Enum.EasingStyle.Quad,
		nextKf.dir or Enum.EasingDirection.Out
	)
	for joint in jointNames do
		local b = base[joint] or CFrame.identity
		local a = if prevPose then poseValue(prevPose, joint, b) else b
		local c = poseValue(nextKf.pose, joint, b)
		out[joint] = a:Lerp(c, eased)
	end
	return out
end

local function step(dt: number)
	local now = os.clock()
	for rig in rigs do
		if rig.destroyed or not rig.enabled then
			continue
		end
		-- Base pose: stock Animator output (players) or the rig's procedural stance.
		local base: Pose = {}
		if rig.usesAnimator then
			for name, motor in rig.motors do
				-- If the stock Animator didn't touch this joint this frame, the
				-- value is just what we wrote last frame: don't treat it as base.
				local current = motor.Transform
				local written = rig.lastWritten[motor]
				base[name] = if written and written == current then CFrame.identity else current
			end
		end
		if rig.basePose then
			local extra = rig.basePose(dt, now)
			if extra then
				for name, cf in extra do
					base[name] = (base[name] or CFrame.identity) * cf
				end
			end
		end

		local final = base
		local anim = rig.current
		if anim then
			local t = (now - rig.startTime) * rig.speed
			local weight = 1
			local fadeIn = anim.fadeIn or 0.05
			if t < fadeIn then
				weight = t / fadeIn
			end
			local finished = t >= anim.duration and not anim.holdLast
			if rig.stopTime then
				local fadeOut = anim.fadeOut or 0.12
				weight = math.min(weight, 1 - (now - rig.stopTime) / fadeOut)
				if weight <= 0 then
					rig.current = nil
					rig.stopTime = nil
				end
			elseif finished then
				rig.current = nil
			end
			if rig.current then
				local sampled = sample(anim, math.min(t, anim.duration), base, rig.motors)
				final = {}
				for name in rig.motors do
					local b = base[name] or CFrame.identity
					local s = sampled[name] or b
					final[name] = if weight >= 1 then s else b:Lerp(s, math.clamp(weight, 0, 1))
				end
				local spin = anim.spin
				if spin and t >= spin.from and t <= spin.to and final[spin.joint] then
					local p = (t - spin.from) / (spin.to - spin.from)
					local eased =
						TweenService:GetValue(p, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
					final[spin.joint] = final[spin.joint]
						* CFrame.Angles(0, eased * spin.turns * math.pi * 2, 0)
				end
			end
		end

		for name, motor in rig.motors do
			local cf = final[name]
			if cf and motor.Parent and motor.Enabled then
				motor.Transform = cf
				rig.lastWritten[motor] = cf
			end
		end
	end
end

RunService.PreSimulation:Connect(step)

return ProcAnimator
