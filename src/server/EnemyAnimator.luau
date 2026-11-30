--!strict
-- Server-side front for enemy animation. The server only decides *what* an
-- enemy is doing; the clip itself plays on the owning client (EnemyVisuals)
-- for smooth, render-rate motion. Also holds the intro-move timelines for the
-- sounds and physics beats that must happen on the server.

local EnemyAnimator = {}

type Fire = (kind: string, data: { [string]: any }) -> ()

-- Plays an Animations.Enemy clip on the client that owns this arena.
-- name "Stop" fades back to the stance.
function EnemyAnimator.play(fire: Fire, model: Model, name: string, speed: number?)
	fire("EnemyAnim", { model = model, name = name, speed = speed or 1 })
end

export type IntroBeat = { t: number, sound: string?, hop: number? }

-- Server beats that line up with the client-side intro clips.
EnemyAnimator.IntroBeats = {
	KarateChops = {
		{ t = 0.54, sound = "Whoosh" },
		{ t = 0.68, sound = "Whoosh" },
		{ t = 0.82, sound = "Whoosh" },
		{ t = 1.12, sound = "PlasticCrinkle" },
	},
	FlexKick = {
		{ t = 0.25, sound = "Whoosh" },
		{ t = 1.02, sound = "Whoosh" },
		{ t = 1.3, sound = "MilkSplat" },
	},
	LidClangKick = {
		{ t = 0.18, sound = "MetalClang" },
		{ t = 0.38, sound = "MetalClang" },
		{ t = 0.6, sound = "Whoosh", hop = 42 },
		{ t = 1.2, sound = "MetalClang" },
	},
} :: { [string]: { IntroBeat } }

return EnemyAnimator
