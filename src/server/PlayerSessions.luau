--!strict
-- Per-player fight session state plus the server-authoritative player damage,
-- knockback, stun and movement rules. LevelManager, CombatService and EnemyAI
-- all read and write sessions through this module.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local Remotes = require(Modules:WaitForChild("Remotes"))
local Physics = require(script.Parent:WaitForChild("Physics"))

export type FightState = "Idle" | "Intro" | "Fighting" | "Victory" | "Defeat"

export type Session = {
	player: Player,
	arena: any, -- ArenaBuilder.Arena
	state: FightState,
	level: number,
	token: number, -- bumped every fight so stale delayed callbacks can bail out
	enemy: any?, -- EnemyAI.Enemy
	introThread: thread?,
	introTweens: { Tween },
	puddles: { { part: BasePart, radius: number, expires: number, slowSpeed: number } },

	hp: number,
	maxHp: number,
	iframesUntil: number,
	stunnedUntil: number,
	slowUntil: number,
	slowSpeed: number,
	movementLocked: boolean,

	weapon: string,
	lastLight: number,
	comboIndex: number,
	lastHeavy: number,
	heavyPending: boolean,
	lastUppercut: number,
	lastDodge: number,
}

local PlayerSessions = {}

local sessions: { [Player]: Session } = {}

-- Set by LevelManager: called when a player's fight HP reaches 0.
PlayerSessions.onPlayerDefeated = nil :: ((Session) -> ())?

function PlayerSessions.create(player: Player, arena: any): Session
	local session: Session = {
		player = player,
		arena = arena,
		state = "Idle",
		level = 1,
		token = 0,
		enemy = nil,
		introThread = nil,
		introTweens = {},
		puddles = {},

		hp = GameConfig.PLAYER_MAX_HP,
		maxHp = GameConfig.PLAYER_MAX_HP,
		iframesUntil = 0,
		stunnedUntil = 0,
		slowUntil = 0,
		slowSpeed = GameConfig.PLAYER_WALK_SPEED,
		movementLocked = false,

		weapon = "Hands",
		lastLight = 0,
		comboIndex = 0,
		lastHeavy = -math.huge,
		heavyPending = false,
		lastUppercut = -math.huge,
		lastDodge = -math.huge,
	}
	sessions[player] = session
	return session
end

function PlayerSessions.get(player: Player): Session?
	return sessions[player]
end

function PlayerSessions.remove(player: Player)
	sessions[player] = nil
end

function PlayerSessions.all(): { [Player]: Session }
	return sessions
end

function PlayerSessions.getCharacterParts(session: Session): (Model?, Humanoid?, BasePart?)
	local character = session.player.Character
	if not character then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") or humanoid.Health <= 0 then
		return nil, nil, nil
	end
	return character, humanoid, root
end

function PlayerSessions.setState(session: Session, state: FightState)
	session.state = state
	session.player:SetAttribute("FightState", state)
end

function PlayerSessions.setHp(session: Session, hp: number)
	session.hp = math.clamp(hp, 0, session.maxHp)
	session.player:SetAttribute("PlayerHP", session.hp)
	session.player:SetAttribute("PlayerMaxHP", session.maxHp)
end

-- Recomputes WalkSpeed/JumpHeight from lock, stun and slow state.
function PlayerSessions.refreshMovement(session: Session)
	local _, humanoid = PlayerSessions.getCharacterParts(session)
	if not humanoid then
		return
	end
	local now = os.clock()
	local speed = GameConfig.PLAYER_WALK_SPEED
	local jump = GameConfig.PLAYER_JUMP_HEIGHT
	if session.movementLocked or now < session.stunnedUntil then
		speed = 0
		jump = 0
	elseif now < session.slowUntil then
		speed = math.min(speed, session.slowSpeed)
	end
	humanoid.UseJumpPower = false
	if humanoid.WalkSpeed ~= speed then
		humanoid.WalkSpeed = speed
	end
	if humanoid.JumpHeight ~= jump then
		humanoid.JumpHeight = jump
	end
end

function PlayerSessions.setMovementLocked(session: Session, locked: boolean)
	session.movementLocked = locked
	PlayerSessions.refreshMovement(session)
end

function PlayerSessions.isInvulnerable(session: Session): boolean
	return os.clock() < session.iframesUntil
end

function PlayerSessions.knockbackPlayer(
	session: Session,
	fromPosition: Vector3,
	studs: number,
	ragdollTime: number
)
	local _, _, root = PlayerSessions.getCharacterParts(session)
	if not root or studs <= 0 then
		return
	end
	local direction = Physics.flatDirection(fromPosition, root.Position)
	local velocity = if ragdollTime > 0
		then Physics.launchVelocity(direction, studs, 25)
		else Physics.shoveVelocity(direction, studs)
	Remotes.Knockback:FireClient(session.player, velocity, ragdollTime)
end

function PlayerSessions.stunPlayer(session: Session, duration: number)
	local now = os.clock()
	session.stunnedUntil = math.max(session.stunnedUntil, now + duration)
	PlayerSessions.refreshMovement(session)
	Remotes.Stunned:FireClient(session.player, duration)
	local token = session.token
	task.delay(duration + 0.05, function()
		if sessions[session.player] == session and session.token == token then
			PlayerSessions.refreshMovement(session)
		end
	end)
end

export type DamageOptions = {
	knockbackStuds: number?,
	ragdollTime: number?,
	stunTime: number?,
}

-- Applies enemy damage to the player. Returns true if the hit landed.
function PlayerSessions.damagePlayer(
	session: Session,
	amount: number,
	fromPosition: Vector3,
	options: DamageOptions?
): boolean
	if session.state ~= "Fighting" then
		return false
	end
	local _, _, root = PlayerSessions.getCharacterParts(session)
	if not root then
		return false
	end
	if PlayerSessions.isInvulnerable(session) then
		Remotes.Fx:FireClient(session.player, "Dodged", { position = root.Position })
		return false
	end

	PlayerSessions.setHp(session, session.hp - amount)
	Remotes.Fx:FireClient(session.player, "PlayerHurt", {
		position = root.Position,
		damage = amount,
	})

	local opts: DamageOptions = options or {}
	if session.hp <= 0 then
		-- Slow-motion knockout plays client-side (kneel, then collapse).
		Remotes.Fx:FireClient(session.player, "KO", { from = fromPosition })
		local callback = PlayerSessions.onPlayerDefeated
		if callback then
			callback(session)
		end
		return true
	end

	if opts.knockbackStuds and opts.knockbackStuds > 0 then
		PlayerSessions.knockbackPlayer(
			session,
			fromPosition,
			opts.knockbackStuds,
			opts.ragdollTime or 0
		)
	end
	if opts.stunTime and opts.stunTime > 0 then
		PlayerSessions.stunPlayer(session, opts.stunTime)
	end
	return true
end

-- Range check + damage in one call for enemy attacks. `coneDot` (optional)
-- requires the player to be in front of `attackerCFrame`.
function PlayerSessions.tryHitPlayer(
	session: Session,
	attackerCFrame: CFrame,
	range: number,
	damage: number,
	options: DamageOptions?,
	coneDot: number?
): boolean
	local _, _, root = PlayerSessions.getCharacterParts(session)
	if not root then
		return false
	end
	local offset = root.Position - attackerCFrame.Position
	if math.abs(offset.Y) > 9 then
		return false
	end
	local flat = Vector3.new(offset.X, 0, offset.Z)
	-- +1.5 studs approximates the player's body radius.
	if flat.Magnitude > range + 1.5 then
		return false
	end
	if coneDot and flat.Magnitude > 2 then
		local look = attackerCFrame.LookVector
		local lookFlat = Vector3.new(look.X, 0, look.Z)
		if lookFlat.Magnitude > 1e-3 and lookFlat.Unit:Dot(flat.Unit) < coneDot then
			return false
		end
	end
	return PlayerSessions.damagePlayer(session, damage, attackerCFrame.Position, options)
end

function PlayerSessions.fx(session: Session, kind: string, data: { [string]: any })
	Remotes.Fx:FireClient(session.player, kind, data)
end

return PlayerSessions
