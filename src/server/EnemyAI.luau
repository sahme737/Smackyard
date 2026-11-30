--!strict
-- Server-side, state-based AI for the level enemies, plus the authoritative
-- "enemy takes a hit" rules (blocking, ragdoll, death). One Heartbeat loop
-- drives every active enemy; each enemy re-decides ~10 times per second.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local EnemyConfigs = require(Modules:WaitForChild("EnemyConfigs"))
local GameConfig = require(Modules:WaitForChild("GameConfig"))

local EnemyAnimator = require(script.Parent:WaitForChild("EnemyAnimator"))
local EnemyBuilder = require(script.Parent:WaitForChild("EnemyBuilder"))
local Physics = require(script.Parent:WaitForChild("Physics"))
local PlayerSessions = require(script.Parent:WaitForChild("PlayerSessions"))

type EnemyConfig = EnemyConfigs.EnemyConfig
type AttackConfig = EnemyConfigs.AttackConfig
type Session = PlayerSessions.Session
type Rig = EnemyBuilder.Rig

export type Enemy = {
	rig: Rig,
	config: EnemyConfig,
	session: Session,
	hp: number,
	maxHp: number,
	alive: boolean,
	active: boolean, -- true once the fight has started
	actionId: number, -- bumped to cancel whatever the enemy is doing
	busyUntil: number,
	ragdollUntil: number,
	stunnedUntil: number,
	blockingUntil: number,
	cooldowns: { [string]: number },
	nextDecide: number,
	walkPhase: number,
	legsBusy: boolean,
	onDefeated: ((Enemy, Vector3) -> ())?,
}

export type HitInfo = {
	kind: "Light" | "Heavy" | "Uppercut",
	damage: number,
	knockbackStuds: number,
	fromPosition: Vector3,
	weaponSound: string,
	finisher: boolean,
}

export type HitResult = "Hit" | "Blocked" | "Miss" | "Killed"

local EnemyAI = {}

local DECIDE_INTERVAL = 0.1
local RECOVERY = 0.35

local enemies: { [Enemy]: boolean } = {}

----------------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------------

local function fx(enemy: Enemy, kind: string, data: { [string]: any })
	PlayerSessions.fx(enemy.session, kind, data)
end

local function sound(enemy: Enemy, name: string)
	fx(enemy, "Sound", { sound = name, position = enemy.rig.root.Position })
end

local function anim(enemy: Enemy, name: string, speed: number?)
	EnemyAnimator.play(function(kind, data)
		fx(enemy, kind, data)
	end, enemy.rig.model, name, speed)
end

local function telegraph(enemy: Enemy, duration: number, strong: boolean)
	fx(enemy, "Telegraph", { model = enemy.rig.model, duration = duration, strong = strong })
end

local function playerRoot(enemy: Enemy): BasePart?
	local _, _, root = PlayerSessions.getCharacterParts(enemy.session)
	return root
end

local function face(enemy: Enemy, target: Vector3)
	local root = enemy.rig.root
	local pos = root.Position
	local flatTarget = Vector3.new(target.X, pos.Y, target.Z)
	if (flatTarget - pos).Magnitude > 0.1 then
		root.CFrame = CFrame.lookAt(pos, flatTarget)
	end
end

local function stopMoving(enemy: Enemy)
	enemy.rig.humanoid:MoveTo(enemy.rig.root.Position)
end

local function ready(enemy: Enemy, attack: string): boolean
	return os.clock() >= (enemy.cooldowns[attack] or 0)
end

local function attackConfig(enemy: Enemy, name: string): AttackConfig
	local cfg = enemy.config.attacks[name]
	assert(cfg, "Missing attack config " .. name)
	return cfg
end

-- Anchoring drops network ownership; always hand physics back to the server.
local function claimPhysics(root: BasePart)
	if root:CanSetNetworkOwnership() then
		root:SetNetworkOwner(nil)
	end
end

local function setAirborne(enemy: Enemy, airborne: boolean)
	local rig = enemy.rig
	rig.humanoid.PlatformStand = airborne
	if airborne then
		local look = rig.root.CFrame.LookVector
		rig.align.CFrame = CFrame.lookAt(Vector3.zero, Vector3.new(look.X, 0, look.Z))
	end
	rig.align.Enabled = airborne
end

-- Cancels the current action (attack, intro move...) and frees the legs.
function EnemyAI.interrupt(enemy: Enemy)
	enemy.actionId += 1
	enemy.legsBusy = false
	enemy.blockingUntil = 0
	if enemy.alive then
		setAirborne(enemy, false)
	end
end

local function setRagdoll(enemy: Enemy, enabled: boolean)
	EnemyBuilder.setRagdoll(enemy.rig, enabled)
end

-- Runs `fn` as the enemy's current action. `alive()` turns false as soon as
-- the action is interrupted, the enemy dies or the fight ends.
local function runAction(enemy: Enemy, name: string, fn: (alive: () -> boolean) -> ())
	enemy.actionId += 1
	local id = enemy.actionId
	local cfg = enemy.config.attacks[name]
	enemy.busyUntil = math.huge
	if cfg then
		enemy.cooldowns[name] = os.clock() + cfg.cooldown
	end
	local function alive(): boolean
		return enemy.alive and enemy.actionId == id and enemy.session.state == "Fighting"
	end
	task.spawn(function()
		fn(alive)
		if enemy.actionId == id and enemy.alive then
			enemy.busyUntil = os.clock() + RECOVERY
			enemy.legsBusy = false
		end
	end)
end

local function waitAlive(seconds: number, alive: () -> boolean): boolean
	task.wait(seconds)
	return alive()
end

----------------------------------------------------------------------------
-- Sour Splash puddles (Milk Carton)
----------------------------------------------------------------------------

local function spawnPuddle(enemy: Enemy)
	local cfg = enemy.config.attacks.SourSplash
	if not cfg or not ready(enemy, "SourSplash") then
		return
	end
	enemy.cooldowns.SourSplash = os.clock() + cfg.cooldown
	local session = enemy.session
	local pos = enemy.rig.root.Position
	local groundY = session.arena.center.Y
	local radius = cfg.range
	local puddle = Instance.new("Part")
	puddle.Name = "SourMilkPuddle"
	puddle.Shape = Enum.PartType.Cylinder
	puddle.Size = Vector3.new(0.15, radius * 2, radius * 2)
	puddle.CFrame = CFrame.new(pos.X, groundY + 0.12, pos.Z) * CFrame.Angles(0, 0, math.rad(90))
	puddle.Color = Color3.fromRGB(250, 248, 225)
	puddle.Material = Enum.Material.SmoothPlastic
	puddle.Transparency = 0.15
	puddle.Anchored = true
	puddle.CanCollide = false
	puddle.CanQuery = false
	puddle.CanTouch = false
	puddle.Parent = session.arena.model
	local duration = cfg.duration or 6
	Debris:AddItem(puddle, duration)
	table.insert(session.puddles, {
		part = puddle,
		radius = radius,
		expires = os.clock() + duration,
		slowSpeed = cfg.slowSpeed or 8,
	})
	sound(enemy, "MilkSplat")
end

-- Slows the player while they stand in any live puddle.
function EnemyAI.updatePuddles(session: Session)
	if #session.puddles == 0 then
		return
	end
	local now = os.clock()
	local _, _, root = PlayerSessions.getCharacterParts(session)
	for i = #session.puddles, 1, -1 do
		local puddle = session.puddles[i]
		if now >= puddle.expires or not puddle.part.Parent then
			table.remove(session.puddles, i)
		elseif
			root and Physics.flatDistance(root.Position, puddle.part.Position) <= puddle.radius
		then
			if math.abs(root.Position.Y - puddle.part.Position.Y) < 6 then
				local wasSlowed = now < session.slowUntil
				session.slowUntil = now + 0.3
				session.slowSpeed = puddle.slowSpeed
				if not wasSlowed then
					PlayerSessions.refreshMovement(session)
					local token = session.token
					task.delay(0.35, function()
						if session.token == token then
							PlayerSessions.refreshMovement(session)
						end
					end)
				end
			end
		end
	end
end

function EnemyAI.clearPuddles(session: Session)
	for _, puddle in session.puddles do
		puddle.part:Destroy()
	end
	table.clear(session.puddles)
end

----------------------------------------------------------------------------
-- Attacks
----------------------------------------------------------------------------

local function hitPlayer(
	enemy: Enemy,
	cfg: AttackConfig,
	extraRange: number?,
	coneDot: number?,
	opts: PlayerSessions.DamageOptions?
): boolean
	local range = cfg.range + enemy.rig.radius * 0.5 + (extraRange or 0)
	local options: PlayerSessions.DamageOptions = opts or { knockbackStuds = cfg.knockbackStuds }
	return PlayerSessions.tryHitPlayer(
		enemy.session,
		enemy.rig.root.CFrame,
		range,
		cfg.damage,
		options,
		coneDot
	)
end

-- Arcing leap toward `target`, landing after `duration` seconds.
local function leapTo(enemy: Enemy, target: Vector3, duration: number, maxSpeed: number)
	local root = enemy.rig.root
	local offset = Vector3.new(target.X - root.Position.X, 0, target.Z - root.Position.Z)
	local vh = math.min(offset.Magnitude / duration, maxSpeed)
	local vy = workspace.Gravity * duration / 2
	setAirborne(enemy, true)
	local dir = if offset.Magnitude > 1e-3 then offset.Unit else root.CFrame.LookVector
	root.AssemblyLinearVelocity = dir * vh + Vector3.new(0, vy, 0)
end

local ATTACKS: { [string]: (Enemy, alive: () -> boolean) -> () } = {}

ATTACKS.RapidChops = function(enemy, alive)
	local cfg = attackConfig(enemy, "RapidChops")
	local target = playerRoot(enemy)
	if target then
		face(enemy, target.Position)
	end
	telegraph(enemy, cfg.windup, false)
	anim(enemy, "Chops", 0.3 / cfg.windup)
	if not waitAlive(cfg.windup + 0.05, alive) then
		return
	end
	for _ = 1, cfg.hits or 3 do
		sound(enemy, "Whoosh")
		hitPlayer(enemy, cfg, nil, 0.2)
		if not waitAlive(cfg.hitInterval or 0.14, alive) then
			return
		end
	end
	waitAlive(0.15, alive)
end

ATTACKS.PlasticBounce = function(enemy, alive)
	local cfg = attackConfig(enemy, "PlasticBounce")
	local target = playerRoot(enemy)
	if not target then
		return
	end
	face(enemy, target.Position)
	stopMoving(enemy)
	telegraph(enemy, cfg.windup, false)
	anim(enemy, "BounceWindup", 0.35 / cfg.windup)
	if not waitAlive(cfg.windup, alive) then
		return
	end
	target = playerRoot(enemy)
	if not target then
		return
	end
	sound(enemy, "PlasticCrinkle")
	anim(enemy, "BounceAir")
	leapTo(enemy, target.Position, cfg.duration or 0.7, 90)
	if not waitAlive(cfg.duration or 0.7, alive) then
		return
	end
	setAirborne(enemy, false)
	anim(enemy, "Land")
	sound(enemy, "PlasticBonk")
	fx(enemy, "Shockwave", { position = enemy.rig.root.Position, radius = cfg.range })
	hitPlayer(enemy, cfg, 1)
	waitAlive(0.3, alive)
end

ATTACKS.SpinningKick = function(enemy, alive)
	local cfg = attackConfig(enemy, "SpinningKick")
	local target = playerRoot(enemy)
	if target then
		face(enemy, target.Position)
	end
	stopMoving(enemy)
	telegraph(enemy, cfg.windup, true) -- the 0.8s tell: dodge with Q
	anim(enemy, "SpinKick", 0.8 / cfg.windup)
	if not waitAlive(cfg.windup + 0.06, alive) then
		return
	end
	sound(enemy, "Whoosh")
	hitPlayer(enemy, cfg, nil, nil, { knockbackStuds = cfg.knockbackStuds, ragdollTime = 0.9 })
	if not waitAlive(0.3, alive) then
		return
	end
	-- Sour Splash after the heavy attack
	spawnPuddle(enemy)
	waitAlive(0.3, alive)
end

ATTACKS.Jab = function(enemy, alive)
	local cfg = attackConfig(enemy, "Jab")
	local target = playerRoot(enemy)
	if target then
		face(enemy, target.Position)
	end
	telegraph(enemy, cfg.windup, false)
	anim(enemy, "Jab", 0.35 / cfg.windup)
	if not waitAlive(cfg.windup + 0.05, alive) then
		return
	end
	sound(enemy, "Whoosh")
	hitPlayer(enemy, cfg, nil, 0.25)
	waitAlive(0.25, alive)
end

ATTACKS.LidBlock = function(enemy, alive)
	local cfg = attackConfig(enemy, "LidBlock")
	stopMoving(enemy)
	anim(enemy, "LidBlock")
	sound(enemy, "MetalClang")
	local total = cfg.windup + (cfg.duration or 2)
	enemy.blockingUntil = os.clock() + total
	local elapsed = 0
	while elapsed < total do
		local target = playerRoot(enemy)
		if target then
			-- Turn slowly so the player can flank.
			local root = enemy.rig.root
			local desired = CFrame.lookAt(
				root.Position,
				Vector3.new(target.Position.X, root.Position.Y, target.Position.Z)
			)
			root.CFrame = root.CFrame:Lerp(desired, 0.12)
		end
		if not waitAlive(0.1, alive) then
			return
		end
		elapsed += 0.1
	end
	enemy.blockingUntil = 0
	anim(enemy, "Stop")
end

ATTACKS.FlyingDropkick = function(enemy, alive)
	local cfg = attackConfig(enemy, "FlyingDropkick")
	local target = playerRoot(enemy)
	if not target then
		return
	end
	face(enemy, target.Position)
	stopMoving(enemy)
	telegraph(enemy, cfg.windup, true)
	anim(enemy, "DropkickWindup", 0.55 / cfg.windup)
	if not waitAlive(cfg.windup, alive) then
		return
	end
	target = playerRoot(enemy)
	if not target then
		return
	end
	local root = enemy.rig.root
	face(enemy, target.Position)
	anim(enemy, "DropkickAir")
	sound(enemy, "Whoosh")
	local dist = Physics.flatDistance(root.Position, target.Position)
	local speed = cfg.speed or 90
	local flight = math.clamp(dist / speed + 0.15, 0.3, 1.0)
	local dir = Physics.flatDirection(root.Position, target.Position)
	setAirborne(enemy, true)
	root.AssemblyLinearVelocity = dir * speed + Vector3.new(0, workspace.Gravity * flight / 2, 0)
	local landed = false
	local t = 0
	while t < flight do
		local dt = task.wait()
		t += dt
		if not alive() then
			return
		end
		if
			not landed
			and hitPlayer(
				enemy,
				cfg,
				nil,
				nil,
				{ knockbackStuds = cfg.knockbackStuds, ragdollTime = 1.0 }
			)
		then
			landed = true
			sound(enemy, "MetalClang")
			root.AssemblyLinearVelocity = Vector3.new(0, 20, 0) - dir * 15
		end
	end
	setAirborne(enemy, false)
	anim(enemy, "Land")
	waitAlive(0.5, alive) -- long recovery: punish window
end

ATTACKS.LidSlam = function(enemy, alive)
	local cfg = attackConfig(enemy, "LidSlam")
	local target = playerRoot(enemy)
	if target then
		face(enemy, target.Position)
	end
	stopMoving(enemy)
	telegraph(enemy, cfg.windup, true)
	anim(enemy, "LidSlam", 0.6 / cfg.windup)
	if not waitAlive(cfg.windup + 0.06, alive) then
		return
	end
	sound(enemy, "MetalClang")
	local root = enemy.rig.root
	fx(
		enemy,
		"Shockwave",
		{ position = (root.CFrame * CFrame.new(0, 0, -3)).Position, radius = cfg.range }
	)
	hitPlayer(
		enemy,
		cfg,
		nil,
		0.1,
		{ knockbackStuds = cfg.knockbackStuds, stunTime = cfg.stunTime }
	)
	waitAlive(0.45, alive)
end

----------------------------------------------------------------------------
-- Brains
----------------------------------------------------------------------------

local function startAttack(enemy: Enemy, name: string)
	local attack = ATTACKS[name]
	runAction(enemy, name, function(alive)
		attack(enemy, alive)
	end)
end

local BRAINS: { [string]: (Enemy, BasePart, number) -> () } = {
	WaterBottle = function(enemy, target, dist)
		local chops = attackConfig(enemy, "RapidChops")
		local bounce = attackConfig(enemy, "PlasticBounce")
		if dist <= chops.range + enemy.rig.radius and ready(enemy, "RapidChops") then
			startAttack(enemy, "RapidChops")
		elseif dist >= (bounce.minRange or 9) and dist <= 40 and ready(enemy, "PlasticBounce") then
			startAttack(enemy, "PlasticBounce")
		else
			enemy.rig.humanoid:MoveTo(target.Position)
		end
	end,
	MilkCarton = function(enemy, target, dist)
		local kick = attackConfig(enemy, "SpinningKick")
		local jab = attackConfig(enemy, "Jab")
		if dist <= kick.range + enemy.rig.radius * 0.5 and ready(enemy, "SpinningKick") then
			startAttack(enemy, "SpinningKick")
		elseif dist <= jab.range + enemy.rig.radius * 0.5 and ready(enemy, "Jab") then
			startAttack(enemy, "Jab")
		else
			enemy.rig.humanoid:MoveTo(target.Position)
		end
	end,
	TrashCan = function(enemy, target, dist)
		local dropkick = attackConfig(enemy, "FlyingDropkick")
		local slam = attackConfig(enemy, "LidSlam")
		if dist > (dropkick.minRange or 20) and ready(enemy, "FlyingDropkick") then
			startAttack(enemy, "FlyingDropkick")
		elseif dist <= slam.range + enemy.rig.radius * 0.5 and ready(enemy, "LidSlam") then
			startAttack(enemy, "LidSlam")
		elseif dist <= 14 and ready(enemy, "LidBlock") and math.random() < 0.25 then
			startAttack(enemy, "LidBlock")
		else
			enemy.rig.humanoid:MoveTo(target.Position)
		end
	end,
}

local function recoverFromRagdoll(enemy: Enemy)
	local rig = enemy.rig
	setRagdoll(enemy, false)
	rig.humanoid.PlatformStand = false
	local root = rig.root
	local look = root.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 1e-3 then
		flatLook = Vector3.new(0, 0, -1)
	end
	root.AssemblyAngularVelocity = Vector3.zero
	root.CFrame = CFrame.lookAt(
		root.Position + Vector3.new(0, 1.5, 0),
		root.Position + Vector3.new(0, 1.5, 0) + flatLook
	)
	rig.humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
	anim(enemy, "Stop")
	enemy.busyUntil = os.clock() + 0.4
end

local function decide(enemy: Enemy, now: number)
	local session = enemy.session
	if session.state ~= "Fighting" or not enemy.active then
		return
	end
	EnemyAI.updatePuddles(session)

	if enemy.ragdollUntil > 0 then
		if now >= enemy.ragdollUntil then
			enemy.ragdollUntil = 0
			recoverFromRagdoll(enemy)
		end
		return
	end
	if now < enemy.stunnedUntil or now < enemy.busyUntil then
		return
	end
	local target = playerRoot(enemy)
	if not target then
		stopMoving(enemy)
		return
	end
	local dist = Physics.flatDistance(enemy.rig.root.Position, target.Position)
	local brain = BRAINS[enemy.config.id]
	if brain then
		brain(enemy, target, dist)
	end
end

local function step(_dt: number)
	local now = os.clock()
	for enemy in enemies do
		if not enemy.alive or not enemy.rig.root.Parent then
			continue
		end
		-- Safety net: never lose an enemy out of the arena.
		if enemy.rig.root.Position.Y < enemy.session.arena.minY then
			enemy.rig.root.AssemblyLinearVelocity = Vector3.zero
			enemy.rig.model:PivotTo(enemy.session.arena.enemyMark + Vector3.new(0, 5, 0))
		end
		if now >= enemy.nextDecide then
			enemy.nextDecide = now + DECIDE_INTERVAL
			decide(enemy, now)
		end
	end
end

----------------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------------

function EnemyAI.create(config: EnemyConfig, session: Session): Enemy
	local arena = session.arena
	local rig = EnemyBuilder.build(config, arena.enemySpawn, arena.model)
	local enemy: Enemy = {
		rig = rig,
		config = config,
		session = session,
		hp = config.maxHp,
		maxHp = config.maxHp,
		alive = true,
		active = false,
		actionId = 0,
		busyUntil = 0,
		ragdollUntil = 0,
		stunnedUntil = 0,
		blockingUntil = 0,
		cooldowns = {},
		nextDecide = 0,
		walkPhase = 0,
		legsBusy = false,
		onDefeated = nil,
	}
	enemies[enemy] = true
	return enemy
end

-- Plays the walkout pose (called by LevelManager once the enemy is centre-ring).
function EnemyAI.playIntroMove(enemy: Enemy)
	enemy.actionId += 1
	local id = enemy.actionId
	local move = enemy.config.introMove
	anim(enemy, "Intro" .. move)
	local beats = EnemyAnimator.IntroBeats[move] or {}
	local start = os.clock()
	for _, beat in beats do
		local waitFor = beat.t - (os.clock() - start)
		if waitFor > 0 then
			task.wait(waitFor)
		end
		if not enemy.alive or enemy.actionId ~= id then
			return
		end
		if beat.sound then
			sound(enemy, beat.sound)
		end
		if beat.hop then
			enemy.rig.root.AssemblyLinearVelocity = Vector3.new(0, beat.hop, 0)
		end
	end
end

function EnemyAI.activate(enemy: Enemy)
	EnemyAI.interrupt(enemy)
	enemy.active = true
	enemy.rig.model:SetAttribute("Active", true)
	enemy.busyUntil = os.clock() + 0.3
	-- Stagger the first attacks a little so the fight doesn't open with one.
	for name in enemy.config.attacks do
		enemy.cooldowns[name] = os.clock() + 0.6 + math.random() * 0.8
	end
	anim(enemy, "Stop")
end

function EnemyAI.destroy(enemy: Enemy)
	enemy.alive = false
	enemy.active = false
	enemy.actionId += 1
	enemies[enemy] = nil
	if enemy.rig.model.Parent then
		enemy.rig.model:Destroy()
	end
end

-- Celebrate over a defeated player.
function EnemyAI.celebrate(enemy: Enemy)
	EnemyAI.interrupt(enemy)
	enemy.active = false
	if enemy.ragdollUntil > 0 then
		enemy.ragdollUntil = 0
		recoverFromRagdoll(enemy)
	end
	stopMoving(enemy)
	local target = playerRoot(enemy)
	if target then
		face(enemy, target.Position)
	end
	anim(enemy, "Celebrate")
end

local function die(enemy: Enemy, fromPosition: Vector3)
	EnemyAI.interrupt(enemy)
	enemy.alive = false
	enemy.active = false
	enemies[enemy] = nil
	local root = enemy.rig.root
	root.Anchored = false
	fx(enemy, "Defeat", {
		position = root.Position,
		enemyId = enemy.config.id,
		sound = enemy.config.defeatSound,
	})
	EnemyBuilder.shatter(enemy.rig, fromPosition)
	local callback = enemy.onDefeated
	if callback then
		callback(enemy, fromPosition)
	end
end

local function updateHpAttribute(enemy: Enemy)
	enemy.session.player:SetAttribute("EnemyHP", math.max(enemy.hp, 0))
end

-- Launch into a floppy ragdoll after a short hit-stop freeze.
local function launchRagdoll(enemy: Enemy, velocity: Vector3, hitstop: number, duration: number)
	local rig = enemy.rig
	local root = rig.root
	EnemyAI.interrupt(enemy)
	local id = enemy.actionId
	stopMoving(enemy)
	rig.humanoid.PlatformStand = true
	enemy.ragdollUntil = os.clock() + hitstop + duration
	if hitstop > 0 then
		root.Anchored = true
	end
	task.delay(hitstop, function()
		root.Anchored = false
		if not enemy.alive or enemy.actionId ~= id or not root.Parent then
			return
		end
		claimPhysics(root)
		setRagdoll(enemy, true)
		root.AssemblyLinearVelocity = velocity
		root.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 16
	end)
end

function EnemyAI.receiveHit(enemy: Enemy, hit: HitInfo): HitResult
	if not enemy.alive or not enemy.active then
		return "Miss"
	end
	local now = os.clock()
	local rig = enemy.rig
	local root = rig.root

	-- Sensei Trash Can's Lid Block: frontal hits clang off.
	if now < enemy.blockingUntil then
		local look = root.CFrame.LookVector
		local flatLook = Vector3.new(look.X, 0, look.Z)
		local toAttacker = Physics.flatDirection(root.Position, hit.fromPosition)
		local frontal = flatLook.Magnitude > 1e-3 and flatLook.Unit:Dot(toAttacker) > 0.2
		if frontal then
			if hit.kind ~= "Heavy" then
				fx(enemy, "Hit", {
					position = (root.CFrame * CFrame.new(0, 1, -3)).Position,
					sound = "MetalClang",
					blocked = true,
				})
				PlayerSessions.knockbackPlayer(enemy.session, root.Position, 10, 0)
				return "Blocked"
			end
			-- Heavy Smack breaks the guard and stuns.
			local cfg = enemy.config.attacks.LidBlock
			EnemyAI.interrupt(enemy)
			enemy.stunnedUntil = now + ((cfg and cfg.stunTime) or 1.2)
			fx(enemy, "GuardBreak", { position = root.Position })
			anim(enemy, "GuardBreak")
		end
	end

	enemy.hp -= hit.damage
	updateHpAttribute(enemy)
	fx(enemy, "Hit", {
		position = root.Position + Vector3.new(0, 2, 0),
		sound = enemy.config.hitSound,
		weaponSound = hit.weaponSound,
		heavy = hit.kind == "Heavy",
		kind = hit.kind,
		damage = hit.damage,
		material = enemy.config.material,
	})

	if enemy.hp <= 0 then
		die(enemy, hit.fromPosition)
		return "Killed"
	end

	local direction = Physics.flatDirection(hit.fromPosition, root.Position)
	local studs = hit.knockbackStuds * enemy.config.weight
	if hit.kind == "Heavy" then
		launchRagdoll(
			enemy,
			Physics.launchVelocity(direction, studs),
			GameConfig.HEAVY_HITSTOP,
			GameConfig.HEAVY_RAGDOLL_TIME
		)
		if enemy.config.id == "MilkCarton" then
			spawnPuddle(enemy) -- Sour Splash when hit hard
		end
	elseif hit.kind == "Uppercut" then
		local lift = GameConfig.UPPERCUT_LIFT * math.clamp(enemy.config.weight, 0.6, 1.3)
		launchRagdoll(
			enemy,
			direction * studs + Vector3.new(0, lift, 0),
			0.04,
			GameConfig.UPPERCUT_RAGDOLL_TIME
		)
	elseif enemy.ragdollUntil == 0 and not rig.humanoid.PlatformStand then
		root.AssemblyLinearVelocity = Physics.shoveVelocity(direction, studs)
		if now >= enemy.busyUntil then
			anim(enemy, "Flinch") -- never cancel a wind-up tell
		end
	end
	return "Hit"
end

function EnemyAI.isAlive(enemy: Enemy): boolean
	return enemy.alive
end

RunService.Heartbeat:Connect(step)

return EnemyAI
