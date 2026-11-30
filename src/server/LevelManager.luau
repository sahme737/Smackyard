--!strict
-- Level state machine per player: Idle -> Intro -> Fighting -> Victory/Defeat.
-- Owns arena allocation, the garage door, enemy spawning, the server half of
-- the Mortal Kombat-style walkout, rewards and retries.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local EnemyConfigs = require(Modules:WaitForChild("EnemyConfigs"))
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local Remotes = require(Modules:WaitForChild("Remotes"))
local WeaponConfigs = require(Modules:WaitForChild("WeaponConfigs"))

local ArenaBuilder = require(script.Parent:WaitForChild("ArenaBuilder"))
local CombatService = require(script.Parent:WaitForChild("CombatService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local EnemyAI = require(script.Parent:WaitForChild("EnemyAI"))
local PlayerSessions = require(script.Parent:WaitForChild("PlayerSessions"))
local WeaponVisuals = require(script.Parent:WaitForChild("WeaponVisuals"))

type Session = PlayerSessions.Session

local LevelManager = {}

local MAX_SLOTS = 40
local slots: { [number]: Player } = {}

----------------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------------

local function allocateSlot(player: Player): number
	for i = 1, MAX_SLOTS do
		if not slots[i] then
			slots[i] = player
			return i
		end
	end
	error("No free arena slots")
end

local function freeSlot(player: Player)
	for i, owner in slots do
		if owner == player then
			slots[i] = nil
		end
	end
end

local function tweenDoor(session: Session, open: boolean, duration: number): Tween
	local arena = session.arena
	local tween = TweenService:Create(
		arena.door,
		TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut),
		{ CFrame = if open then arena.doorOpen else arena.doorClosed }
	)
	table.insert(session.introTweens, tween)
	tween:Play()
	return tween
end

local function cancelIntroTweens(session: Session)
	for _, tween in session.introTweens do
		tween:Cancel()
	end
	table.clear(session.introTweens)
end

local function clearEnemyAttributes(player: Player)
	player:SetAttribute("EnemyName", "")
	player:SetAttribute("EnemyHP", 0)
	player:SetAttribute("EnemyMaxHP", 0)
end

local function teleportToSpawn(session: Session)
	local character, _, root = PlayerSessions.getCharacterParts(session)
	if character and root then
		root.AssemblyLinearVelocity = Vector3.zero
		character:PivotTo(session.arena.playerSpawn)
	end
end

-- Puts the enemy on its centre-ring mark, facing the player side.
local function placeEnemyOnMark(session: Session)
	local enemy = session.enemy
	if not enemy then
		return
	end
	local root: BasePart = enemy.rig.root
	local mark = session.arena.enemyMark
	local height = root.Position.Y - mark.Position.Y
	if height < 2 or height > 12 then
		height = 2.6 + 2 -- leg length + half root height
	end
	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = mark + Vector3.new(0, height, 0)
	enemy.rig.humanoid:MoveTo(root.Position)
end

-- Ends whatever fight is in progress and tidies the arena.
local function cleanupFight(session: Session)
	session.token += 1
	local thread = session.introThread
	session.introThread = nil
	if thread and coroutine.running() ~= thread then
		pcall(task.cancel, thread)
	end
	cancelIntroTweens(session)
	session.arena.door.CFrame = session.arena.doorClosed
	if session.enemy then
		EnemyAI.destroy(session.enemy)
		session.enemy = nil
	end
	EnemyAI.clearPuddles(session)
	session.heavyPending = false
	session.stunnedUntil = 0
	session.slowUntil = 0
	session.iframesUntil = 0
	session.comboIndex = 0
	PlayerSessions.setMovementLocked(session, false)
end

----------------------------------------------------------------------------
-- Fight flow
----------------------------------------------------------------------------

local function beginFight(session: Session, token: number)
	if session.token ~= token or session.state ~= "Intro" then
		return
	end
	session.introThread = nil
	local enemy = session.enemy
	if not enemy then
		return
	end
	cancelIntroTweens(session)
	-- If the enemy never made it out (skip), snap it to centre ring.
	local root: BasePart = enemy.rig.root
	local doorLine = session.arena.doorPosition
	if (root.Position - doorLine):Dot(session.arena.playerSide) < 6 then
		placeEnemyOnMark(session)
	end
	enemy.rig.humanoid.WalkSpeed = enemy.config.walkSpeed
	tweenDoor(session, false, 0.4)
	PlayerSessions.setMovementLocked(session, false)
	PlayerSessions.setState(session, "Fighting")
	EnemyAI.activate(enemy)
	Remotes.FightStart:FireClient(session.player)
end

local function runIntro(session: Session, token: number)
	local enemy = session.enemy
	if not enemy then
		return
	end
	local arena = session.arena
	local humanoid: Humanoid = enemy.rig.humanoid

	-- 1. Garage door rolls up.
	tweenDoor(session, true, GameConfig.INTRO_DOOR_OPEN)
	PlayerSessions.fx(session, "Sound", { sound = "GarageDoor", position = arena.doorPosition })
	task.wait(GameConfig.INTRO_DOOR_OPEN * 0.6)

	-- 2. Aggressive walkout to centre ring.
	local walkTime = GameConfig.INTRO_WALK_END - GameConfig.INTRO_DOOR_OPEN * 0.6
	local dist = (enemy.rig.root.Position - arena.enemyMark.Position).Magnitude
	humanoid.WalkSpeed = math.max(dist / walkTime, 8)
	humanoid:MoveTo(arena.enemyMark.Position)
	task.wait(walkTime)

	-- 3. Signature martial-arts move.
	placeEnemyOnMark(session)
	humanoid.WalkSpeed = enemy.config.walkSpeed
	task.spawn(EnemyAI.playIntroMove, enemy)

	-- 4. Title card is shown client-side; hand over control at INTRO_FIGHT.
	task.wait(GameConfig.INTRO_FIGHT - GameConfig.INTRO_WALK_END)
	beginFight(session, token)
end

function LevelManager.startLevel(player: Player, level: number): boolean
	local session = PlayerSessions.get(player)
	local config = EnemyConfigs.get(level)
	local profile = DataService.get(player)
	if not session or not config or not profile then
		return false
	end
	if session.state == "Intro" or session.state == "Fighting" then
		return false
	end
	if level > profile.highestCleared + 1 then
		return false -- locked
	end
	local _, _, root = PlayerSessions.getCharacterParts(session)
	if not root then
		return false
	end

	cleanupFight(session)
	local token = session.token

	session.level = level
	session.lastHeavy = -math.huge
	session.lastUppercut = -math.huge
	session.lastDodge = -math.huge
	PlayerSessions.setHp(session, session.maxHp)
	player:SetAttribute("Level", level)
	player:SetAttribute("EnemyName", config.displayName)
	player:SetAttribute("EnemyHP", config.maxHp)
	player:SetAttribute("EnemyMaxHP", config.maxHp)

	teleportToSpawn(session)
	PlayerSessions.setMovementLocked(session, true)

	local enemy = EnemyAI.create(config, session)
	session.enemy = enemy
	enemy.onDefeated = function()
		LevelManager.onVictory(session, token)
	end

	PlayerSessions.setState(session, "Intro")
	local arena = session.arena
	Remotes.IntroStart:FireClient(player, level, enemy.rig.model, {
		center = arena.center,
		playerSpawn = arena.playerSpawn,
		doorPosition = arena.doorPosition,
		playerSide = arena.playerSide,
		enemyMark = arena.enemyMark.Position,
	})
	session.introThread = task.spawn(runIntro, session, token)
	return true
end

function LevelManager.skipIntro(player: Player)
	local session = PlayerSessions.get(player)
	if not session or session.state ~= "Intro" then
		return
	end
	local thread = session.introThread
	session.introThread = nil
	if thread then
		pcall(task.cancel, thread)
	end
	local enemy = session.enemy
	if enemy then
		EnemyAI.interrupt(enemy)
	end
	placeEnemyOnMark(session)
	cancelIntroTweens(session)
	session.arena.door.CFrame = session.arena.doorClosed
	beginFight(session, session.token)
end

function LevelManager.onVictory(session: Session, token: number)
	if session.token ~= token or session.state ~= "Fighting" then
		return
	end
	local player = session.player
	local level = session.level
	local config = EnemyConfigs.get(level)
	if not config then
		return
	end
	PlayerSessions.setState(session, "Victory")
	session.enemy = nil
	EnemyAI.clearPuddles(session)
	session.slowUntil = 0
	session.stunnedUntil = 0
	PlayerSessions.refreshMovement(session)

	local profile = DataService.get(player)
	local firstClear = profile ~= nil and level > profile.highestCleared
	DataService.addCaps(player, config.reward.caps)
	DataService.markCleared(player, level)

	local unlocked: string? = nil
	local unlockId = config.reward.unlockWeapon
	if firstClear and unlockId then
		local weapon = WeaponConfigs.get(unlockId)
		if weapon then
			unlocked = weapon.displayName
			CombatService.equip(player, weapon.id) -- auto-equip the new toy
		end
	end

	task.delay(1.4, function()
		if session.token ~= token or session.state ~= "Victory" then
			return
		end
		Remotes.FightResult:FireClient(player, {
			result = "Victory",
			level = level,
			caps = config.reward.caps,
			unlockedWeapon = unlocked,
			isFinal = level >= EnemyConfigs.MaxLevel,
		})
	end)
end

local function onPlayerDefeated(session: Session)
	if session.state ~= "Fighting" then
		return
	end
	local token = session.token
	PlayerSessions.setState(session, "Defeat")
	if session.enemy then
		EnemyAI.celebrate(session.enemy)
	end
	task.delay(2.8, function()
		if session.token ~= token or session.state ~= "Defeat" then
			return
		end
		Remotes.FightResult:FireClient(session.player, {
			result = "Defeat",
			level = session.level,
		})
	end)
end

function LevelManager.returnToYard(player: Player)
	local session = PlayerSessions.get(player)
	if not session or (session.state ~= "Victory" and session.state ~= "Defeat") then
		return
	end
	cleanupFight(session)
	PlayerSessions.setHp(session, session.maxHp)
	clearEnemyAttributes(player)
	PlayerSessions.setState(session, "Idle")
end

----------------------------------------------------------------------------
-- Players
----------------------------------------------------------------------------

local function onCharacterAdded(session: Session, character: Model)
	local player = session.player
	-- A fresh character mid-fight (reset, void...) ends that fight.
	if session.state ~= "Idle" then
		cleanupFight(session)
		clearEnemyAttributes(player)
		PlayerSessions.setState(session, "Idle")
	end
	PlayerSessions.setHp(session, session.maxHp)

	local humanoid = character:WaitForChild("Humanoid", 10)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not humanoid or not root or not humanoid:IsA("Humanoid") then
		return
	end
	humanoid.BreakJointsOnDeath = false
	task.defer(function()
		if character.Parent then
			character:PivotTo(session.arena.playerSpawn)
			PlayerSessions.refreshMovement(session)
			WeaponVisuals.attach(character, session.weapon)
		end
	end)
	humanoid.Died:Connect(function()
		if session.state == "Fighting" then
			onPlayerDefeated(session)
		elseif session.state == "Intro" then
			cleanupFight(session)
			PlayerSessions.setState(session, "Idle")
		end
	end)
end

local function onPlayerAdded(player: Player)
	local slot = allocateSlot(player)
	local arena = ArenaBuilder.build(slot)
	local session = PlayerSessions.create(player, arena)
	PlayerSessions.setState(session, "Idle")
	PlayerSessions.setHp(session, session.maxHp)
	player:SetAttribute("Level", 1)
	clearEnemyAttributes(player)

	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(session, character)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, session, player.Character)
	end

	local profile = DataService.load(player)
	if PlayerSessions.get(player) == session then
		session.weapon = profile.equipped
		player:SetAttribute("Equipped", profile.equipped)
		if player.Character then
			WeaponVisuals.attach(player.Character, profile.equipped)
		end
		player:SetAttribute("DataLoaded", true)
	end
end

local function onPlayerRemoving(player: Player)
	local session = PlayerSessions.get(player)
	if session then
		cleanupFight(session)
		ArenaBuilder.destroy(session.arena)
		PlayerSessions.remove(player)
	end
	freeSlot(player)
	DataService.release(player)
end

----------------------------------------------------------------------------
-- Remotes
----------------------------------------------------------------------------

local lastRequest: { [Player]: number } = {}

local function throttled(player: Player): boolean
	local now = os.clock()
	if now - (lastRequest[player] or 0) < 0.4 then
		return true
	end
	lastRequest[player] = now
	return false
end

function LevelManager.init()
	PlayerSessions.onPlayerDefeated = onPlayerDefeated

	Remotes.StartLevel.OnServerEvent:Connect(function(player: Player, level: unknown)
		if typeof(level) ~= "number" or level ~= level or level % 1 ~= 0 or throttled(player) then
			return
		end
		LevelManager.startLevel(player, level)
	end)
	Remotes.SkipIntro.OnServerEvent:Connect(function(player: Player)
		LevelManager.skipIntro(player)
	end)
	Remotes.ReturnToYard.OnServerEvent:Connect(function(player: Player)
		if not throttled(player) then
			LevelManager.returnToYard(player)
		end
	end)

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
		onPlayerRemoving(player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return LevelManager
