--!strict
-- Procedural animation for enemy rigs: tweens Motor6D.C0 offsets from their
-- rest pose. Poses are tables of joint name -> rotation (applied on top of
-- the joint's rest C0). Also holds each enemy's signature intro move.

local TweenService = game:GetService("TweenService")

local EnemyAnimator = {}

type Rig = {
	motors: { [string]: Motor6D },
	baseC0: { [string]: CFrame },
	root: BasePart,
	[string]: any,
}

export type Pose = { [string]: CFrame }

local function rad(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end
EnemyAnimator.rad = rad

local activeTweens: { [Motor6D]: Tween } = {}

function EnemyAnimator.pose(rig: Rig, pose: Pose, duration: number, style: Enum.EasingStyle?)
	for name, rotation in pose do
		local m = rig.motors[name]
		local base = rig.baseC0[name]
		if m and base then
			local existing = activeTweens[m]
			if existing then
				existing:Cancel()
			end
			if duration <= 0 then
				m.C0 = base * rotation
				activeTweens[m] = nil
			else
				local tween = TweenService:Create(
					m,
					TweenInfo.new(
						duration,
						style or Enum.EasingStyle.Quad,
						Enum.EasingDirection.Out
					),
					{ C0 = base * rotation }
				)
				activeTweens[m] = tween
				tween:Play()
			end
		end
	end
end

function EnemyAnimator.reset(rig: Rig, duration: number)
	local pose: Pose = {}
	for name in rig.motors do
		pose[name] = CFrame.identity
	end
	EnemyAnimator.pose(rig, pose, duration)
end

-- Spin the whole enemy around its vertical axis (root is humanoid-driven, so
-- this is done with a short series of CFrame steps).
function EnemyAnimator.spin(rig: Rig, turns: number, duration: number)
	local steps = math.max(math.floor(duration / 0.03), 1)
	local start = rig.root.CFrame
	for i = 1, steps do
		if not rig.root.Parent then
			return
		end
		local angle = (i / steps) * turns * math.pi * 2
		local pos = rig.root.Position
		rig.root.CFrame = CFrame.new(pos) * (start - start.Position) * CFrame.Angles(0, angle, 0)
		task.wait(duration / steps)
	end
end

----------------------------------------------------------------------------
-- Common poses
----------------------------------------------------------------------------

EnemyAnimator.Poses = {
	Guard = {
		RightShoulder = rad(70, 0, -25),
		RightElbow = rad(70, 0, 0),
		LeftShoulder = rad(70, 0, 25),
		LeftElbow = rad(70, 0, 0),
	},
	DoubleBicep = {
		RightShoulder = rad(0, 0, 95),
		RightElbow = rad(0, 0, 100),
		LeftShoulder = rad(0, 0, -95),
		LeftElbow = rad(0, 0, -100),
	},
	ChopRaiseRight = {
		RightShoulder = rad(150, 0, 10),
		RightElbow = rad(20, 0, 0),
	},
	ChopDownRight = {
		RightShoulder = rad(60, 0, -15),
		RightElbow = rad(0, 0, 0),
	},
	ChopRaiseLeft = {
		LeftShoulder = rad(150, 0, -10),
		LeftElbow = rad(20, 0, 0),
	},
	ChopDownLeft = {
		LeftShoulder = rad(60, 0, 15),
		LeftElbow = rad(0, 0, 0),
	},
	Crouch = {
		RightHip = rad(40, 0, 0),
		LeftHip = rad(40, 0, 0),
		RightShoulder = rad(-40, 0, 20),
		LeftShoulder = rad(-40, 0, -20),
	},
	KickWindup = {
		RightHip = rad(-45, 0, 0),
		RightShoulder = rad(40, 0, 40),
		LeftShoulder = rad(40, 0, -40),
	},
	KickExtend = {
		RightHip = rad(0, 0, 95),
		LeftHip = rad(0, 0, -10),
		RightShoulder = rad(0, 0, -30),
		LeftShoulder = rad(0, 0, -100),
	},
	FlyingKick = {
		RightHip = rad(85, 0, 0),
		LeftHip = rad(-30, 0, 0),
		RightShoulder = rad(-60, 0, 30),
		LeftShoulder = rad(-60, 0, -30),
	},
	Punch = {
		RightShoulder = rad(95, 0, -10),
		RightElbow = rad(0, 0, 0),
	},
	-- Sensei: lid swung across the front of the body like a shield.
	LidBlock = {
		-- upper arm forward, forearm hanging, lid turned to face the front
		LeftShoulder = rad(0, -25, 0) * rad(90, 0, 0) * rad(0, -90, 0),
		LeftElbow = rad(0, 0, 90),
	},
	LidOverhead = {
		LeftShoulder = rad(170, 0, 0) * rad(0, -90, 0),
		RightShoulder = rad(170, 0, 0),
	},
	LidSlam = {
		LeftShoulder = rad(70, 0, 0) * rad(0, -90, 0),
		RightShoulder = rad(70, 0, 0),
	},
	Point = {
		RightShoulder = rad(90, 0, 0),
		RightElbow = rad(0, 0, 0),
	},
} :: { [string]: Pose }

local P = EnemyAnimator.Poses

----------------------------------------------------------------------------
-- Intro moves (each runs ~1.6s). `alive()` lets the caller cancel early.
----------------------------------------------------------------------------

local function waitAlive(seconds: number, alive: () -> boolean): boolean
	task.wait(seconds)
	return alive()
end

local INTRO_MOVES: { [string]: (Rig, () -> boolean, (string) -> ()) -> () } = {
	-- Water bottle: bounce on toes, 3-hit karate chop combo, crush own cap.
	KarateChops = function(rig, alive, sound)
		for _ = 1, 2 do
			EnemyAnimator.pose(rig, P.Crouch, 0.1)
			if not waitAlive(0.1, alive) then
				return
			end
			EnemyAnimator.reset(rig, 0.1)
			if not waitAlive(0.1, alive) then
				return
			end
		end
		for i = 1, 3 do
			local raise = if i % 2 == 1 then P.ChopRaiseRight else P.ChopRaiseLeft
			local down = if i % 2 == 1 then P.ChopDownRight else P.ChopDownLeft
			EnemyAnimator.pose(rig, raise, 0.07)
			if not waitAlive(0.08, alive) then
				return
			end
			EnemyAnimator.pose(rig, down, 0.06, Enum.EasingStyle.Back)
			sound("Whoosh")
			if not waitAlive(0.12, alive) then
				return
			end
		end
		-- Crush its own cap: both fists slam down on top of its head.
		EnemyAnimator.pose(rig, {
			RightShoulder = rad(175, 0, -25),
			RightElbow = rad(60, 0, 0),
			LeftShoulder = rad(175, 0, 25),
			LeftElbow = rad(60, 0, 0),
		}, 0.15)
		if not waitAlive(0.2, alive) then
			return
		end
		EnemyAnimator.pose(rig, {
			RightShoulder = rad(160, 0, -40),
			RightElbow = rad(100, 0, 0),
			LeftShoulder = rad(160, 0, 40),
			LeftElbow = rad(100, 0, 0),
		}, 0.06)
		sound("PlasticCrinkle")
		if not waitAlive(0.25, alive) then
			return
		end
		EnemyAnimator.pose(rig, P.Guard, 0.2)
	end,

	-- Milk carton: flex both biceps, then a spinning jiu-jitsu roundhouse.
	FlexKick = function(rig, alive, sound)
		EnemyAnimator.pose(rig, P.DoubleBicep, 0.2)
		if not waitAlive(0.55, alive) then
			return
		end
		EnemyAnimator.reset(rig, 0.1)
		EnemyAnimator.pose(rig, P.KickWindup, 0.15)
		if not waitAlive(0.18, alive) then
			return
		end
		EnemyAnimator.pose(rig, P.KickExtend, 0.08)
		sound("Whoosh")
		EnemyAnimator.spin(rig, 1, 0.35)
		if not alive() then
			return
		end
		sound("MilkSplat")
		EnemyAnimator.pose(rig, P.Guard, 0.2)
	end,

	-- Sensei trash can: clang lid twice, flying kick into stance, point.
	LidClangKick = function(rig, alive, sound)
		for _ = 1, 2 do
			EnemyAnimator.pose(rig, {
				LeftShoulder = rad(80, 0, 40) * rad(0, -90, 0),
				RightShoulder = rad(80, 0, -50),
				RightElbow = rad(30, 0, 0),
			}, 0.1)
			if not waitAlive(0.12, alive) then
				return
			end
			sound("MetalClang")
			EnemyAnimator.pose(rig, { RightShoulder = rad(60, 0, 0) }, 0.1)
			if not waitAlive(0.15, alive) then
				return
			end
		end
		-- Hop + flying kick
		EnemyAnimator.pose(rig, P.FlyingKick, 0.12)
		rig.root.AssemblyLinearVelocity = Vector3.new(0, 45, 0)
		sound("Whoosh")
		if not waitAlive(0.45, alive) then
			return
		end
		EnemyAnimator.pose(rig, P.LidBlock, 0.15)
		EnemyAnimator.pose(rig, { RightHip = CFrame.identity, LeftHip = CFrame.identity }, 0.15)
		if not waitAlive(0.2, alive) then
			return
		end
		EnemyAnimator.pose(rig, P.Point, 0.15)
	end,
}

function EnemyAnimator.playIntroMove(
	rig: Rig,
	moveName: string,
	alive: () -> boolean,
	sound: (string) -> ()
)
	local move = INTRO_MOVES[moveName]
	if move then
		move(rig, alive, sound)
	end
end

-- Defeated player? Enemy celebrates with a flex.
function EnemyAnimator.celebrate(rig: Rig)
	EnemyAnimator.pose(rig, P.DoubleBicep, 0.25)
end

return EnemyAnimator
