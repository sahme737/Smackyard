--!strict
-- Tunable gameplay values shared by client and server.
-- NOTE: replicated to clients. The server never trusts a client-reported value;
-- clients only read this for UI timing and local prediction.

local GameConfig = {
	PLAYER_MAX_HP = 100,
	PLAYER_WALK_SPEED = 18,
	PLAYER_JUMP_HEIGHT = 7.2,

	-- Light Smack (M1): 3-hit combo
	LIGHT_BASE_DAMAGE = 10, -- matches "Base (10)" in the weapon table
	LIGHT_COMBO_LENGTH = 3,
	LIGHT_COMBO_RESET = 0.9, -- seconds of no M1 before the combo resets
	LIGHT_FINISHER_DAMAGE_MULT = 1.5,
	LIGHT_KNOCKBACK_STUDS = 8,
	LIGHT_FINISHER_KNOCKBACK_STUDS = 16,

	-- Heavy Smack (E)
	HEAVY_WINDUP = 0.4,
	HEAVY_COOLDOWN = 3,
	HEAVY_DAMAGE = 25,
	HEAVY_KNOCKBACK_STUDS = 48, -- scaled by weapon + enemy weight into the 40-60 stud band
	HEAVY_RAGDOLL_TIME = 0.75,
	HEAVY_HITSTOP = 0.09,

	-- Uppercut (R): quick launcher that pops the enemy into the air
	UPPERCUT_WINDUP = 0.15,
	UPPERCUT_COOLDOWN = 1.2,
	UPPERCUT_DAMAGE = 14,
	UPPERCUT_LIFT = 75, -- upward launch speed (studs/s), scaled by enemy weight
	UPPERCUT_RAGDOLL_TIME = 0.8,

	-- Dodge (Q)
	DODGE_COOLDOWN = 2,
	DODGE_IFRAMES = 0.4,
	DODGE_SPEED = 75,
	DODGE_DURATION = 0.2,

	-- Hit validation tolerance (server). Extra studs allowed on top of weapon reach
	-- to absorb replication latency.
	REACH_TOLERANCE = 2.5,
	HIT_CONE_DOT = 0.15, -- target must be roughly in front of the attacker

	-- Intro timeline (seconds from intro start). Server and client share these.
	INTRO_DOOR_OPEN = 0.6,
	INTRO_WALK_END = 1.9,
	INTRO_TITLE_CARD = 2.7,
	INTRO_FIGHT = 3.7,

	-- Arena layout
	ARENA_SPACING = 500, -- each player gets their own backyard, spaced along X
	ARENA_ALTITUDE = 100, -- built above the default baseplate so the two never overlap
	ARENA_WIDTH = 90, -- X
	ARENA_DEPTH = 110, -- Z
	ARENA_WALL_HEIGHT = 70,

	-- Data
	AUTOSAVE_INTERVAL = 90,
	DATASTORE_NAME = "SmackyardProfile_v1",
}

return table.freeze(GameConfig)
