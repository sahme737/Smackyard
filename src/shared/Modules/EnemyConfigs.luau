--!strict
-- Level 1-3 enemy definitions: stats, taglines, attacks, rewards and look.
-- Attack numbers are read by the server-side EnemyAI; everything else is also
-- used by the client for the title card and HUD.

export type AttackConfig = {
	damage: number,
	range: number, -- studs: max distance at which the attack connects
	windup: number, -- seconds of telegraph before the hit
	cooldown: number,
	knockbackStuds: number?,
	-- attack-specific extras
	hits: number?,
	hitInterval: number?,
	minRange: number?,
	duration: number?,
	stunTime: number?,
	slowSpeed: number?,
	speed: number?,
}

export type EnemyConfig = {
	level: number,
	id: string,
	displayName: string,
	tagline: string,
	maxHp: number,
	walkSpeed: number,
	weight: number, -- knockback multiplier: >1 flies further, <1 resists
	material: "Plastic" | "Carton" | "Metal",
	hitSound: string, -- key into SoundIds
	defeatSound: string,
	introMove: "KarateChops" | "FlexKick" | "LidClangKick",
	attacks: { [string]: AttackConfig },
	reward: {
		caps: number,
		unlockWeapon: string?,
	},
	color: Color3,
	accentColor: Color3,
	bannerColor: Color3,
}

local EnemyConfigs: { EnemyConfig } = {
	{
		level = 1,
		id = "WaterBottle",
		displayName = "BUFF WATER BOTTLE",
		tagline = "HYDRATE OR DIE-DRATE",
		maxHp = 120,
		walkSpeed = 20,
		weight = 1.3, -- very light: Heavy Smack sends it 50+ studs
		material = "Plastic",
		hitSound = "PlasticBonk",
		defeatSound = "BottleCrush",
		introMove = "KarateChops",
		attacks = {
			RapidChops = {
				damage = 4,
				hits = 3,
				hitInterval = 0.14,
				range = 5.5,
				windup = 0.3,
				cooldown = 1.4,
				knockbackStuds = 4,
			},
			PlasticBounce = {
				damage = 10,
				range = 6, -- landing radius
				minRange = 9,
				windup = 0.35,
				cooldown = 3.5,
				knockbackStuds = 14,
				duration = 0.7,
			},
		},
		reward = { caps = 50, unlockWeapon = "Newspaper" },
		color = Color3.fromRGB(120, 200, 255),
		accentColor = Color3.fromRGB(30, 110, 220),
		bannerColor = Color3.fromRGB(40, 150, 255),
	},
	{
		level = 2,
		id = "MilkCarton",
		displayName = "JACKED MILK CARTON",
		tagline = "BEST BY 2019",
		maxHp = 220,
		walkSpeed = 15,
		weight = 0.9, -- heavier knockback resistance
		material = "Carton",
		hitSound = "MilkSplat",
		defeatSound = "CartonBurst",
		introMove = "FlexKick",
		attacks = {
			SpinningKick = {
				damage = 18,
				range = 6.5,
				windup = 0.8, -- telegraphed; dodgeable with Q
				cooldown = 2.6,
				knockbackStuds = 30,
			},
			SourSplash = {
				damage = 0,
				range = 7, -- puddle radius
				windup = 0,
				cooldown = 4,
				duration = 6,
				slowSpeed = 8,
			},
			Jab = {
				damage = 7,
				range = 5.5,
				windup = 0.35,
				cooldown = 1.3,
				knockbackStuds = 6,
			},
		},
		reward = { caps = 100, unlockWeapon = "FlipFlop" },
		color = Color3.fromRGB(245, 245, 240),
		accentColor = Color3.fromRGB(70, 120, 220),
		bannerColor = Color3.fromRGB(230, 230, 230),
	},
	{
		level = 3,
		id = "TrashCan",
		displayName = "SENSEI TRASH CAN",
		tagline = "TAKE YOURSELF OUT",
		maxHp = 400,
		walkSpeed = 11,
		weight = 0.6, -- heavy
		material = "Metal",
		hitSound = "MetalClang",
		defeatSound = "LidPop",
		introMove = "LidClangKick",
		attacks = {
			LidBlock = {
				damage = 0,
				range = 0,
				windup = 0.15,
				cooldown = 5,
				duration = 2,
				stunTime = 1.3, -- how long Sensei is stunned when a Heavy Smack breaks guard
			},
			FlyingDropkick = {
				damage = 20,
				range = 6, -- hit radius during the flight
				minRange = 20, -- only used when the player stays >20 studs away
				windup = 0.55,
				cooldown = 4,
				knockbackStuds = 32,
				speed = 90,
			},
			LidSlam = {
				damage = 14,
				range = 7,
				windup = 0.6,
				cooldown = 3,
				knockbackStuds = 6,
				stunTime = 1.2,
			},
		},
		reward = { caps = 250, unlockWeapon = nil },
		color = Color3.fromRGB(140, 145, 150),
		accentColor = Color3.fromRGB(200, 30, 30),
		bannerColor = Color3.fromRGB(200, 40, 40),
	},
}

local module = {
	Levels = table.freeze(EnemyConfigs),
	MaxLevel = #EnemyConfigs,
}

function module.get(level: number): EnemyConfig?
	return EnemyConfigs[level]
end

return table.freeze(module)
