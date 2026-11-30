--!strict
-- Small shared bag of client-side state so controllers don't need to require
-- each other. Purely cosmetic/predictive: the server is the source of truth.

local ClientState = {
	heavyReadyAt = 0,
	uppercutReadyAt = 0,
	dodgeReadyAt = 0,
	stunnedUntil = 0,
	inCutscene = false,
	busyUntil = 0, -- local attack animation lock
}

return ClientState
