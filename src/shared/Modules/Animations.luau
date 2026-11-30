--!strict
-- Keyframe animation library played by the client-side procedural animator
-- (see StarterPlayerScripts/ProcAnimator). No uploaded animation assets are
-- needed: every pose is a Motor6D.Transform offset authored here.
--
-- Conventions (R15 player joints and enemy joints share them):
--   +X on a shoulder / hip  = limb swings forward/up
--   +Z on a right shoulder  = arm swings outward (left shoulder: -Z)
--   +X on an elbow          = forearm bends up toward the chest
--   -X on a knee            = shin bends back
--   +Y on Waist / Torso     = twist to the left
--   -X on Root / Waist / Torso = lean forward
-- A joint missing from a keyframe means "whatever the base pose is" (the
-- default Animate walk/idle for players, the fighting stance for enemies).

export type Pose = { [string]: CFrame }
export type Keyframe = {
	t: number,
	pose: Pose,
	ease: Enum.EasingStyle?,
	dir: Enum.EasingDirection?,
}
export type Spin = { joint: string, from: number, to: number, turns: number }
export type Anim = {
	keyframes: { Keyframe },
	duration: number,
	holdLast: boolean?, -- keep the final pose until another anim plays
	fadeIn: number?,
	fadeOut: number?,
	spin: Spin?,
}

local function R(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local function T(x: number, y: number, z: number, rx: number?, ry: number?, rz: number?): CFrame
	return CFrame.new(x, y, z) * R(rx or 0, ry or 0, rz or 0)
end

local BACK = Enum.EasingStyle.Back
local SINE = Enum.EasingStyle.Sine
local QUAD = Enum.EasingStyle.Quad

local function anim(duration: number, keyframes: { Keyframe }, extra: { [string]: any }?): Anim
	local a: Anim = { duration = duration, keyframes = keyframes }
	if extra then
		for k, v in extra do
			(a :: any)[k] = v
		end
	end
	return a
end

----------------------------------------------------------------------------
-- Player (R15)
----------------------------------------------------------------------------

local GUARD_L = { LeftShoulder = R(35, 0, -10), LeftElbow = R(95, 0, 0) }
local GUARD_R = { RightShoulder = R(35, 0, 10), RightElbow = R(95, 0, 0) }

local function merge(...: Pose): Pose
	local out: Pose = {}
	for _, pose in { ... } do
		for k, v in pose do
			out[k] = v
		end
	end
	return out
end

local Player: { [string]: Anim } = {
	JabRight = anim(0.3, {
		{
			t = 0.05,
			pose = merge(
				GUARD_L,
				{ Waist = R(0, -15, 0), RightShoulder = R(40, 0, 15), RightElbow = R(110, 0, 0) }
			),
		},
		{
			t = 0.11,
			ease = BACK,
			pose = merge(GUARD_L, {
				Waist = R(0, 30, 0),
				Root = R(-4, 0, 0),
				RightShoulder = R(92, 0, -6),
				RightElbow = R(4, 0, 0),
			}),
		},
		{ t = 0.3, pose = {} },
	}, { fadeIn = 0.02, fadeOut = 0.1 }),

	JabLeft = anim(0.3, {
		{
			t = 0.05,
			pose = merge(
				GUARD_R,
				{ Waist = R(0, 15, 0), LeftShoulder = R(40, 0, -15), LeftElbow = R(110, 0, 0) }
			),
		},
		{
			t = 0.11,
			ease = BACK,
			pose = merge(GUARD_R, {
				Waist = R(0, -30, 0),
				Root = R(-4, 0, 0),
				LeftShoulder = R(92, 0, 6),
				LeftElbow = R(4, 0, 0),
			}),
		},
		{ t = 0.3, pose = {} },
	}, { fadeIn = 0.02, fadeOut = 0.1 }),

	Hook = anim(0.42, {
		{
			t = 0.08,
			pose = merge(GUARD_L, {
				Waist = R(0, -40, 0),
				Root = R(0, -10, 0),
				RightShoulder = R(0, -55, 0) * R(85, 0, 0),
				RightElbow = R(70, 0, 0),
			}),
		},
		{
			t = 0.18,
			ease = BACK,
			pose = merge(GUARD_L, {
				Waist = R(0, 50, 0),
				Root = R(-6, 15, 0),
				RightShoulder = R(0, 35, 0) * R(88, 0, 0),
				RightElbow = R(35, 0, 0),
			}),
		},
		{
			t = 0.27,
			pose = merge(GUARD_L, {
				Waist = R(0, 45, 0),
				RightShoulder = R(0, 30, 0) * R(80, 0, 0),
				RightElbow = R(40, 0, 0),
			}),
		},
		{ t = 0.42, pose = {} },
	}, { fadeIn = 0.03, fadeOut = 0.12 }),

	SlapDown = anim(0.34, {
		{
			t = 0.07,
			pose = { Waist = R(0, -25, 0), RightShoulder = R(165, 0, 20), RightElbow = R(45, 0, 0) },
		},
		{
			t = 0.15,
			ease = BACK,
			pose = {
				Waist = R(0, 35, 0),
				Root = R(-10, 0, 0),
				RightShoulder = R(55, 0, -25),
				RightElbow = R(0, 0, 0),
			},
		},
		{ t = 0.34, pose = {} },
	}, { fadeIn = 0.02, fadeOut = 0.12 }),

	SlapBack = anim(0.34, {
		{
			t = 0.07,
			pose = {
				Waist = R(0, 40, 0),
				RightShoulder = R(0, 60, 0) * R(85, 0, 0),
				RightElbow = R(60, 0, 0),
			},
		},
		{
			t = 0.15,
			ease = BACK,
			pose = {
				Waist = R(0, -35, 0),
				RightShoulder = R(0, -55, 0) * R(85, 0, 0),
				RightElbow = R(5, 0, 0),
			},
		},
		{ t = 0.34, pose = {} },
	}, { fadeIn = 0.02, fadeOut = 0.12 }),

	SlapSpin = anim(0.44, {
		{
			t = 0.1,
			pose = {
				Root = T(0, -0.3, 0),
				Waist = R(0, -50, 0),
				RightShoulder = R(0, -70, 0) * R(90, 0, 0),
				RightElbow = R(30, 0, 0),
			},
		},
		{
			t = 0.22,
			ease = BACK,
			pose = {
				Root = T(0, -0.2, 0, -8, 0, 0),
				Waist = R(0, 60, 0),
				RightShoulder = R(0, 50, 0) * R(90, 0, 0),
				RightElbow = R(0, 0, 0),
			},
		},
		{ t = 0.44, pose = {} },
	}, { fadeIn = 0.03, fadeOut = 0.12 }),

	Heavy = anim(0.9, {
		{
			t = 0.4,
			ease = SINE,
			pose = {
				Root = T(0, -0.35, 0.2, 8, 0, 0),
				Waist = R(5, -60, 0),
				Neck = R(0, 30, 0),
				RightShoulder = R(-35, 0, 75),
				RightElbow = R(100, 0, 0),
				LeftShoulder = R(70, 0, -15),
				LeftElbow = R(70, 0, 0),
				RightHip = R(-10, 0, 0),
				LeftHip = R(20, 0, 0),
				LeftKnee = R(-20, 0, 0),
			},
		},
		{
			t = 0.47,
			ease = BACK,
			pose = {
				Root = T(0, -0.45, -0.7, -16, 0, 0),
				Waist = R(-8, 55, 0),
				RightShoulder = R(95, 0, -12),
				RightElbow = R(0, 0, 0),
				LeftShoulder = R(-25, 0, -35),
				LeftElbow = R(25, 0, 0),
				RightHip = R(-25, 0, 0),
				LeftHip = R(35, 0, 0),
				LeftKnee = R(-35, 0, 0),
			},
		},
		{
			t = 0.64,
			pose = {
				Root = T(0, -0.4, -0.6, -12, 0, 0),
				Waist = R(-5, 50, 0),
				RightShoulder = R(90, 0, -10),
				RightElbow = R(5, 0, 0),
				LeftShoulder = R(-20, 0, -30),
				LeftElbow = R(25, 0, 0),
				RightHip = R(-20, 0, 0),
				LeftHip = R(30, 0, 0),
				LeftKnee = R(-30, 0, 0),
			},
		},
		{ t = 0.9, pose = {} },
	}, { fadeIn = 0.06, fadeOut = 0.2 }),

	Uppercut = anim(0.6, {
		{
			t = 0.15,
			ease = SINE,
			pose = merge(GUARD_L, {
				Root = T(0, -0.7, 0, -12, 0, 0),
				Waist = R(0, -25, 0),
				RightShoulder = R(-25, 0, 20),
				RightElbow = R(120, 0, 0),
				RightHip = R(45, 0, 0),
				RightKnee = R(-60, 0, 0),
				LeftHip = R(45, 0, 0),
				LeftKnee = R(-60, 0, 0),
			}),
		},
		{
			t = 0.24,
			ease = BACK,
			pose = {
				Root = T(0, 0.5, 0, 10, 0, 0),
				Waist = R(12, 30, 0),
				Neck = R(15, 0, 0),
				RightShoulder = R(172, 0, -8),
				RightElbow = R(15, 0, 0),
				LeftShoulder = R(-30, 0, -25),
				RightHip = R(-15, 0, 0),
				LeftHip = R(25, 0, 0),
				LeftKnee = R(-40, 0, 0),
			},
		},
		{
			t = 0.36,
			pose = {
				Root = T(0, 0.3, 0, 8, 0, 0),
				Waist = R(10, 25, 0),
				RightShoulder = R(165, 0, -5),
				RightElbow = R(20, 0, 0),
				LeftShoulder = R(-25, 0, -20),
			},
		},
		{ t = 0.6, pose = {} },
	}, { fadeIn = 0.04, fadeOut = 0.15 }),

	Dodge = anim(0.32, {
		{
			t = 0.06,
			pose = {
				Root = T(0, -0.6, 0, -28, 0, 0),
				Waist = R(-10, 0, 0),
				RightShoulder = R(-55, 0, 25),
				LeftShoulder = R(-55, 0, -25),
				RightHip = R(35, 0, 0),
				RightKnee = R(-50, 0, 0),
				LeftHip = R(-20, 0, 0),
			},
		},
		{
			t = 0.22,
			pose = {
				Root = T(0, -0.4, 0, -18, 0, 0),
				RightShoulder = R(-40, 0, 20),
				LeftShoulder = R(-40, 0, -20),
			},
		},
		{ t = 0.32, pose = {} },
	}, { fadeIn = 0.02, fadeOut = 0.1 }),

	HitReact = anim(0.32, {
		{
			t = 0.05,
			ease = QUAD,
			pose = {
				Root = T(0, 0, 0.2, 10, 0, 0),
				Waist = R(18, 0, 0),
				Neck = R(22, 0, 0),
				RightShoulder = R(25, 0, 45),
				LeftShoulder = R(25, 0, -45),
				RightElbow = R(40, 0, 0),
				LeftElbow = R(40, 0, 0),
			},
		},
		{ t = 0.32, pose = {} },
	}, { fadeIn = 0.01, fadeOut = 0.12 }),

	KO = anim(2.3, {
		{
			t = 0.3,
			ease = QUAD,
			pose = {
				Root = T(0, 0, 0.4, 16, 0, 0),
				Waist = R(16, 0, 0),
				Neck = R(28, 0, 0),
				RightShoulder = R(25, 0, 55),
				LeftShoulder = R(25, 0, -55),
				RightElbow = R(30, 0, 0),
				LeftElbow = R(30, 0, 0),
			},
		},
		{
			t = 0.95,
			ease = SINE,
			pose = {
				Root = T(0, -1.35, 0.1, -4, 0, 0),
				Waist = R(-12, 0, 0),
				Neck = R(-30, 0, 0),
				RightShoulder = R(8, 0, 12),
				LeftShoulder = R(8, 0, -12),
				RightElbow = R(20, 0, 0),
				LeftElbow = R(20, 0, 0),
				RightKnee = R(-92, 0, 0),
				LeftKnee = R(-92, 0, 0),
			},
		},
		{
			t = 1.45,
			pose = {
				Root = T(0, -1.4, 0.1, -8, 0, 0),
				Waist = R(-18, 0, 0),
				Neck = R(-35, 0, 0),
				RightShoulder = R(5, 0, 8),
				LeftShoulder = R(5, 0, -8),
				RightElbow = R(15, 0, 0),
				LeftElbow = R(15, 0, 0),
				RightKnee = R(-92, 0, 0),
				LeftKnee = R(-92, 0, 0),
			},
		},
		{
			t = 2.05,
			ease = Enum.EasingStyle.Bounce,
			pose = {
				Root = T(0, -2.3, -1.3, -86, 0, 0),
				Waist = R(-4, 0, 0),
				Neck = R(10, 20, 0),
				RightShoulder = R(150, 0, 30),
				LeftShoulder = R(150, 0, -30),
				RightElbow = R(10, 0, 0),
				LeftElbow = R(10, 0, 0),
				RightKnee = R(-25, 0, 0),
				LeftKnee = R(-10, 0, 0),
				RightHip = R(-5, 0, 8),
				LeftHip = R(-5, 0, -8),
			},
		},
		{
			t = 2.3,
			pose = {
				Root = T(0, -2.3, -1.3, -86, 0, 0),
				Waist = R(-4, 0, 0),
				Neck = R(10, 20, 0),
				RightShoulder = R(150, 0, 30),
				LeftShoulder = R(150, 0, -30),
				RightElbow = R(10, 0, 0),
				LeftElbow = R(10, 0, 0),
				RightKnee = R(-25, 0, 0),
				LeftKnee = R(-10, 0, 0),
				RightHip = R(-5, 0, 8),
				LeftHip = R(-5, 0, -8),
			},
		},
	}, { holdLast = true, fadeIn = 0.05 }),

	Victory = anim(0.6, {
		{
			t = 0.15,
			ease = BACK,
			pose = {
				Root = T(0, 0.4, 0),
				RightShoulder = R(170, 0, 15),
				LeftShoulder = R(170, 0, -15),
			},
		},
		{
			t = 0.45,
			ease = BACK,
			pose = {
				Waist = R(8, 0, 0),
				RightShoulder = R(0, 0, 95),
				RightElbow = R(0, 0, 100),
				LeftShoulder = R(0, 0, -95),
				LeftElbow = R(0, 0, -100),
			},
		},
		{
			t = 0.6,
			pose = {
				Waist = R(8, 0, 0),
				RightShoulder = R(0, 0, 95),
				RightElbow = R(0, 0, 100),
				LeftShoulder = R(0, 0, -95),
				LeftElbow = R(0, 0, -100),
			},
		},
	}, { holdLast = true, fadeIn = 0.05 }),
}

----------------------------------------------------------------------------
-- Enemies (joints: Torso, RightShoulder, RightElbow, LeftShoulder,
-- LeftElbow, RightHip, LeftHip). Times match EnemyConfigs wind-ups.
----------------------------------------------------------------------------

local LID_FRONT = R(0, -25, 0) * R(90, 0, 0) * R(0, -90, 0)
local DOUBLE_BICEP: Pose = {
	Torso = R(8, 0, 0),
	RightShoulder = R(0, 0, 95),
	RightElbow = R(0, 0, 100),
	LeftShoulder = R(0, 0, -95),
	LeftElbow = R(0, 0, -100),
}
local CROUCH: Pose = {
	Torso = T(0, -0.8, 0, -22, 0, 0),
	RightShoulder = R(-45, 0, 25),
	LeftShoulder = R(-45, 0, -25),
	RightHip = R(45, 0, 0),
	LeftHip = R(45, 0, 0),
}

local Enemy: { [string]: Anim } = {
	-- Stances are sampled as the base pose every frame (looping not needed).
	StanceBrawler = anim(1, {
		{
			t = 0,
			pose = {
				RightShoulder = R(70, 0, -20),
				RightElbow = R(75, 0, 0),
				LeftShoulder = R(70, 0, 20),
				LeftElbow = R(75, 0, 0),
			},
		},
	}),
	StanceSensei = anim(1, {
		{
			t = 0,
			pose = {
				LeftShoulder = LID_FRONT,
				LeftElbow = R(0, 0, 90),
				RightShoulder = R(60, 0, -15),
				RightElbow = R(85, 0, 0),
			},
		},
	}),

	Chops = anim(0.95, {
		{
			t = 0.3,
			ease = SINE,
			pose = {
				Torso = R(0, -15, 0),
				RightShoulder = R(155, 0, 10),
				RightElbow = R(25, 0, 0),
				LeftShoulder = R(70, 0, 20),
				LeftElbow = R(70, 0, 0),
			},
		},
		{
			t = 0.35,
			ease = BACK,
			pose = {
				Torso = R(-12, 18, 0),
				RightShoulder = R(50, 0, -18),
				RightElbow = R(0, 0, 0),
				LeftShoulder = R(150, 0, -10),
				LeftElbow = R(25, 0, 0),
			},
		},
		{
			t = 0.49,
			ease = BACK,
			pose = {
				Torso = R(-12, -18, 0),
				LeftShoulder = R(50, 0, 18),
				LeftElbow = R(0, 0, 0),
				RightShoulder = R(150, 0, 10),
				RightElbow = R(25, 0, 0),
			},
		},
		{
			t = 0.63,
			ease = BACK,
			pose = {
				Torso = R(-14, 18, 0),
				RightShoulder = R(50, 0, -18),
				RightElbow = R(0, 0, 0),
				LeftShoulder = R(95, 0, 10),
				LeftElbow = R(40, 0, 0),
			},
		},
		{ t = 0.95, pose = {} },
	}, { fadeIn = 0.05, fadeOut = 0.2 }),

	BounceWindup = anim(0.35, { { t = 0.35, ease = SINE, pose = CROUCH } }, { holdLast = true }),
	BounceAir = anim(0.25, {
		{
			t = 0.25,
			ease = QUAD,
			pose = {
				Torso = T(0, 0.3, 0, 18, 0, 0),
				RightHip = R(85, 0, 0),
				LeftHip = R(85, 0, 0),
				RightShoulder = R(165, 0, 35),
				LeftShoulder = R(165, 0, -35),
			},
		},
	}, { holdLast = true, fadeIn = 0.03 }),
	Land = anim(0.4, {
		{
			t = 0.06,
			ease = QUAD,
			pose = {
				Torso = T(0, -0.7, 0, -12, 0, 0),
				RightHip = R(35, 0, 0),
				LeftHip = R(35, 0, 0),
				RightShoulder = R(20, 0, 45),
				LeftShoulder = R(20, 0, -45),
			},
		},
		{ t = 0.4, pose = {} },
	}, { fadeIn = 0.01, fadeOut = 0.15 }),

	SpinKick = anim(1.45, {
		{
			t = 0.8,
			ease = SINE,
			pose = {
				Torso = T(0, -0.35, 0, 0, 55, 0),
				RightHip = R(-50, 0, 0),
				RightShoulder = R(45, 0, 45),
				LeftShoulder = R(45, 0, -45),
			},
		},
		{
			t = 0.86,
			ease = BACK,
			pose = {
				Torso = T(0, 0.2, 0, 0, 0, -12),
				RightHip = R(0, 0, 100),
				LeftHip = R(0, 0, -12),
				RightShoulder = R(0, 0, -25),
				LeftShoulder = R(0, 0, -105),
			},
		},
		{
			t = 1.2,
			pose = {
				Torso = T(0, 0.2, 0, 0, 0, -12),
				RightHip = R(0, 0, 95),
				LeftHip = R(0, 0, -12),
				RightShoulder = R(0, 0, -25),
				LeftShoulder = R(0, 0, -105),
			},
		},
		{ t = 1.45, pose = {} },
	}, {
		fadeIn = 0.08,
		fadeOut = 0.2,
		spin = { joint = "Torso", from = 0.84, to = 1.16, turns = 1 },
	}),

	Jab = anim(0.65, {
		{
			t = 0.35,
			ease = SINE,
			pose = { Torso = R(0, -18, 0), RightShoulder = R(-30, 0, 15), RightElbow = R(85, 0, 0) },
		},
		{
			t = 0.4,
			ease = BACK,
			pose = { Torso = R(-8, 25, 0), RightShoulder = R(95, 0, -10), RightElbow = R(0, 0, 0) },
		},
		{ t = 0.65, pose = {} },
	}, { fadeIn = 0.05, fadeOut = 0.2 }),

	LidBlock = anim(0.15, {
		{
			t = 0.15,
			ease = BACK,
			pose = {
				Torso = T(0, -0.2, 0, -6, 0, 0),
				LeftShoulder = LID_FRONT,
				LeftElbow = R(0, 0, 90),
				RightShoulder = R(40, 0, -10),
				RightElbow = R(100, 0, 0),
			},
		},
	}, { holdLast = true }),

	DropkickWindup = anim(0.55, { { t = 0.55, ease = SINE, pose = CROUCH } }, { holdLast = true }),
	DropkickAir = anim(0.12, {
		{
			t = 0.12,
			ease = QUAD,
			pose = {
				Torso = T(0, 0.5, 0, 55, 0, 0),
				RightHip = R(105, 0, 0),
				LeftHip = R(85, 0, 0),
				RightShoulder = R(-70, 0, 35),
				LeftShoulder = R(-70, 0, -35),
			},
		},
	}, { holdLast = true }),

	LidSlam = anim(1.1, {
		{
			t = 0.6,
			ease = SINE,
			pose = {
				Torso = R(18, 0, 0),
				LeftShoulder = R(170, 0, 0) * R(0, -90, 0),
				RightShoulder = R(170, 0, 0),
				RightElbow = R(20, 0, 0),
			},
		},
		{
			t = 0.66,
			ease = BACK,
			pose = {
				Torso = T(0, -0.5, 0, -28, 0, 0),
				LeftShoulder = R(70, 0, 0) * R(0, -90, 0),
				RightShoulder = R(70, 0, 0),
			},
		},
		{
			t = 0.9,
			pose = {
				Torso = T(0, -0.4, 0, -22, 0, 0),
				LeftShoulder = R(70, 0, 0) * R(0, -90, 0),
				RightShoulder = R(70, 0, 0),
			},
		},
		{ t = 1.1, pose = {} },
	}, { fadeIn = 0.05, fadeOut = 0.2 }),

	Flinch = anim(0.28, {
		{
			t = 0.05,
			ease = QUAD,
			pose = {
				Torso = T(0, -0.1, 0, 16, 0, 0),
				RightShoulder = R(30, 0, 50),
				LeftShoulder = R(30, 0, -50),
				RightElbow = R(20, 0, 0),
				LeftElbow = R(20, 0, 0),
			},
		},
		{ t = 0.28, pose = {} },
	}, { fadeIn = 0.01, fadeOut = 0.12 }),

	GuardBreak = anim(1.3, {
		{
			t = 0.1,
			ease = BACK,
			pose = {
				Torso = T(0, 0, 0, 25, 0, 6),
				RightShoulder = R(20, 0, 85),
				LeftShoulder = R(20, 0, -85),
			},
		},
		{
			t = 0.5,
			ease = SINE,
			pose = {
				Torso = T(0, 0, 0, 18, 0, -8),
				RightShoulder = R(25, 0, 75),
				LeftShoulder = R(25, 0, -75),
			},
		},
		{
			t = 0.9,
			ease = SINE,
			pose = {
				Torso = T(0, 0, 0, 20, 0, 8),
				RightShoulder = R(20, 0, 80),
				LeftShoulder = R(20, 0, -80),
			},
		},
		{ t = 1.3, pose = {} },
	}, { fadeIn = 0.02, fadeOut = 0.25 }),

	Celebrate = anim(0.4, { { t = 0.4, ease = BACK, pose = DOUBLE_BICEP } }, { holdLast = true }),

	-- Intro moves (~1.6s each, triggered when the enemy reaches centre ring)
	IntroKarateChops = anim(1.75, {
		{
			t = 0.1,
			ease = QUAD,
			pose = { Torso = T(0, -0.5, 0), RightHip = R(25, 0, 0), LeftHip = R(25, 0, 0) },
		},
		{ t = 0.2, ease = QUAD, pose = { Torso = T(0, 0.3, 0) } },
		{
			t = 0.3,
			ease = QUAD,
			pose = { Torso = T(0, -0.5, 0), RightHip = R(25, 0, 0), LeftHip = R(25, 0, 0) },
		},
		{ t = 0.4, ease = QUAD, pose = { Torso = T(0, 0.3, 0) } },
		{ t = 0.48, pose = { RightShoulder = R(155, 0, 10), RightElbow = R(25, 0, 0) } },
		{
			t = 0.54,
			ease = BACK,
			pose = {
				Torso = R(-10, 18, 0),
				RightShoulder = R(50, 0, -18),
				LeftShoulder = R(155, 0, -10),
				LeftElbow = R(25, 0, 0),
			},
		},
		{
			t = 0.68,
			ease = BACK,
			pose = {
				Torso = R(-10, -18, 0),
				LeftShoulder = R(50, 0, 18),
				RightShoulder = R(155, 0, 10),
				RightElbow = R(25, 0, 0),
			},
		},
		{ t = 0.82, ease = BACK, pose = { Torso = R(-12, 18, 0), RightShoulder = R(50, 0, -18) } },
		{
			t = 1.05,
			ease = SINE,
			pose = {
				Torso = R(8, 0, 0),
				RightShoulder = R(178, 0, -28),
				RightElbow = R(65, 0, 0),
				LeftShoulder = R(178, 0, 28),
				LeftElbow = R(65, 0, 0),
			},
		},
		{
			t = 1.12,
			ease = BACK,
			pose = {
				Torso = T(0, -0.3, 0, -6, 0, 0),
				RightShoulder = R(160, 0, -42),
				RightElbow = R(110, 0, 0),
				LeftShoulder = R(160, 0, 42),
				LeftElbow = R(110, 0, 0),
			},
		},
		{
			t = 1.4,
			pose = {
				Torso = T(0, -0.3, 0, -6, 0, 0),
				RightShoulder = R(160, 0, -42),
				RightElbow = R(110, 0, 0),
				LeftShoulder = R(160, 0, 42),
				LeftElbow = R(110, 0, 0),
			},
		},
		{ t = 1.75, pose = {} },
	}, { fadeIn = 0.05, fadeOut = 0.25 }),

	IntroFlexKick = anim(1.7, {
		{ t = 0.25, ease = BACK, pose = DOUBLE_BICEP },
		{ t = 0.75, pose = merge(DOUBLE_BICEP, { Torso = R(12, 0, 0) }) },
		{
			t = 0.95,
			ease = SINE,
			pose = {
				Torso = T(0, -0.35, 0, 0, 55, 0),
				RightHip = R(-50, 0, 0),
				RightShoulder = R(45, 0, 45),
				LeftShoulder = R(45, 0, -45),
			},
		},
		{
			t = 1.02,
			ease = BACK,
			pose = {
				Torso = T(0, 0.2, 0, 0, 0, -12),
				RightHip = R(0, 0, 100),
				LeftHip = R(0, 0, -12),
				RightShoulder = R(0, 0, -25),
				LeftShoulder = R(0, 0, -105),
			},
		},
		{
			t = 1.35,
			pose = {
				Torso = T(0, 0.2, 0, 0, 0, -12),
				RightHip = R(0, 0, 95),
				RightShoulder = R(0, 0, -25),
				LeftShoulder = R(0, 0, -105),
			},
		},
		{ t = 1.7, pose = {} },
	}, {
		fadeIn = 0.05,
		fadeOut = 0.25,
		spin = { joint = "Torso", from = 1.0, to = 1.34, turns = 1 },
	}),

	IntroLidClangKick = anim(1.75, {
		{
			t = 0.1,
			pose = {
				LeftShoulder = R(80, 0, 40) * R(0, -90, 0),
				RightShoulder = R(80, 0, -55),
				RightElbow = R(35, 0, 0),
			},
		},
		{
			t = 0.18,
			ease = BACK,
			pose = {
				LeftShoulder = R(80, 0, 40) * R(0, -90, 0),
				RightShoulder = R(70, 0, 10),
				RightElbow = R(70, 0, 0),
			},
		},
		{
			t = 0.3,
			pose = {
				LeftShoulder = R(80, 0, 40) * R(0, -90, 0),
				RightShoulder = R(80, 0, -55),
				RightElbow = R(35, 0, 0),
			},
		},
		{
			t = 0.38,
			ease = BACK,
			pose = {
				LeftShoulder = R(80, 0, 40) * R(0, -90, 0),
				RightShoulder = R(70, 0, 10),
				RightElbow = R(70, 0, 0),
			},
		},
		{ t = 0.55, ease = SINE, pose = CROUCH },
		{
			t = 0.65,
			ease = BACK,
			pose = {
				Torso = T(0, 0.4, 0, 25, 0, 0),
				RightHip = R(100, 0, 0),
				LeftHip = R(-30, 0, 0),
				RightShoulder = R(-60, 0, 30),
				LeftShoulder = R(-60, 0, -30),
			},
		},
		{
			t = 1.05,
			pose = {
				Torso = T(0, 0.4, 0, 25, 0, 0),
				RightHip = R(100, 0, 0),
				LeftHip = R(-30, 0, 0),
				RightShoulder = R(-60, 0, 30),
				LeftShoulder = R(-60, 0, -30),
			},
		},
		{
			t = 1.2,
			ease = BACK,
			pose = {
				Torso = T(0, -0.3, 0, -6, 0, 0),
				LeftShoulder = LID_FRONT,
				LeftElbow = R(0, 0, 90),
				RightHip = R(15, 0, 0),
				LeftHip = R(-15, 0, 0),
			},
		},
		{
			t = 1.4,
			ease = BACK,
			pose = {
				LeftShoulder = LID_FRONT,
				LeftElbow = R(0, 0, 90),
				RightShoulder = R(92, 0, 0),
				RightElbow = R(0, 0, 0),
			},
		},
		{
			t = 1.75,
			pose = {
				LeftShoulder = LID_FRONT,
				LeftElbow = R(0, 0, 90),
				RightShoulder = R(90, 0, 0),
				RightElbow = R(0, 0, 0),
			},
		},
	}, { fadeIn = 0.05, fadeOut = 0.2 }),
}

return table.freeze({
	Player = table.freeze(Player),
	Enemy = table.freeze(Enemy),
})
