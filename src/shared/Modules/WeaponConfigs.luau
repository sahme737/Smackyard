--!strict
-- Weapon definitions: damage/knockback multipliers, reach, swing speed and SFX.
-- Damage and knockback are multipliers applied to the base values in GameConfig.

export type WeaponId = "Hands" | "Newspaper" | "FlipFlop"

export type WeaponConfig = {
	id: WeaponId,
	displayName: string,
	slot: number,
	damageMult: number,
	knockbackMult: number,
	reach: number, -- studs from the player's root to the target's surface
	lightInterval: number, -- minimum seconds between M1 swings
	hitSound: string, -- key into SoundIds
	unlockLevel: number, -- 0 = starter, otherwise the level that must be beaten
	icon: string, -- short text label for the hotbar
}

local WeaponConfigs: { [string]: WeaponConfig } = {
	Hands = {
		id = "Hands",
		displayName = "Bare Hands",
		slot = 1,
		damageMult = 1.0,
		knockbackMult = 1.0,
		reach = 5,
		lightInterval = 0.26, -- fast M1 speed
		hitSound = "HandHit",
		unlockLevel = 0,
		icon = "FISTS",
	},
	Newspaper = {
		id = "Newspaper",
		displayName = "Rolled-Up Newspaper",
		slot = 2,
		damageMult = 1.25,
		knockbackMult = 1.15,
		reach = 6.5, -- slightly longer reach
		lightInterval = 0.32,
		hitSound = "NewspaperWhap",
		unlockLevel = 1,
		icon = "NEWS",
	},
	FlipFlop = {
		id = "FlipFlop",
		displayName = "The Flip-Flop",
		slot = 3,
		damageMult = 1.5,
		knockbackMult = 1.35,
		reach = 5.5,
		lightInterval = 0.34,
		hitSound = "FlipFlopSlap",
		unlockLevel = 2,
		icon = "FLOP",
	},
}

local ORDER: { WeaponId } = { "Hands", "Newspaper", "FlipFlop" }

local module = {
	Weapons = table.freeze(WeaponConfigs),
	Order = table.freeze(ORDER),
}

function module.get(id: string): WeaponConfig?
	return WeaponConfigs[id]
end

return table.freeze(module)
