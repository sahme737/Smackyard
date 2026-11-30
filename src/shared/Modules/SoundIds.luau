--!strict
-- Sound asset ids used across the game.
--
-- These default to sounds that ship with the Roblox client (rbxasset://) so the
-- game makes noise out of the box. Swap any entry for an "rbxassetid://<id>"
-- from the Creator Store to get the proper slapstick SFX (bonk, splat, CLANG...).

local SoundIds = {
	-- Player weapon swings / impacts
	Swing = "rbxasset://sounds/swordslash.wav",
	HandHit = "rbxasset://sounds/swordhit.wav",
	NewspaperWhap = "rbxasset://sounds/swordhit.wav",
	FlipFlopSlap = "rbxasset://sounds/snap.wav",
	HeavyHit = "rbxasset://sounds/collide.wav",
	Dodge = "rbxasset://sounds/swordlunge.wav",

	-- Material-based enemy hit sounds
	PlasticBonk = "rbxasset://sounds/action_jump_land.mp3",
	PlasticCrinkle = "rbxasset://sounds/action_jump.mp3",
	MilkSplat = "rbxasset://sounds/impact_water.mp3",
	MetalClang = "rbxasset://sounds/collide.wav",

	-- Enemy defeat
	BottleCrush = "rbxasset://sounds/glassbreak.wav",
	CartonBurst = "rbxasset://sounds/impact_water.mp3",
	LidPop = "rbxasset://sounds/collide.wav",

	-- Player hurt / UI
	PlayerHurt = "rbxasset://sounds/uuhhh.mp3",
	Whoosh = "rbxasset://sounds/swordlunge.wav",
	GarageDoor = "rbxasset://sounds/action_falling.mp3",
	TitleSlam = "rbxasset://sounds/collide.wav",
	Fight = "rbxasset://sounds/electronicpingshort.wav",
	Victory = "rbxasset://sounds/electronicpingshort.wav",
	Defeat = "rbxasset://sounds/uuhhh.mp3",
	Click = "rbxasset://sounds/button.wav",
}

return table.freeze(SoundIds)
