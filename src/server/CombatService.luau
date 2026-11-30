--!strict
-- Server-authoritative player combat. Clients only send intents ("Light",
-- "Heavy", "Dodge", "Equip"); this module enforces cooldowns, wind-ups, reach,
-- facing and weapon ownership before anything touches an enemy.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local Remotes = require(Modules:WaitForChild("Remotes"))
local WeaponConfigs = require(Modules:WaitForChild("WeaponConfigs"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local EnemyAI = require(script.Parent:WaitForChild("EnemyAI"))
local PlayerSessions = require(script.Parent:WaitForChild("PlayerSessions"))
local WeaponVisuals = require(script.Parent:WaitForChild("WeaponVisuals"))

type Session = PlayerSessions.Session

local CombatService = {}

-- Generous anti-spam limit on raw remote traffic (separate from cooldowns).
local MAX_EVENTS_PER_SECOND = 20
local eventBudget: { [Player]: { count: number, windowStart: number } } = {}

local function allowEvent(player: Player): boolean
	local now = os.clock()
	local budget = eventBudget[player]
	if not budget or now - budget.windowStart >= 1 then
		eventBudget[player] = { count = 1, windowStart = now }
		return true
	end
	budget.count += 1
	return budget.count <= MAX_EVENTS_PER_SECOND
end

local function canFight(session: Session): boolean
	return session.state == "Fighting" and os.clock() >= session.stunnedUntil
end

-- Finds the session's enemy if it is within `reach` and roughly in front.
local function findTarget(session: Session, reach: number): any?
	local enemy = session.enemy
	if not enemy or not EnemyAI.isAlive(enemy) then
		return nil
	end
	local _, _, root = PlayerSessions.getCharacterParts(session)
	if not root then
		return nil
	end
	local enemyRoot: BasePart = enemy.rig.root
	local offset = enemyRoot.Position - root.Position
	if math.abs(offset.Y) > 9 then
		return nil
	end
	local flat = Vector3.new(offset.X, 0, offset.Z)
	local dist = flat.Magnitude
	if dist - enemy.rig.radius > reach + GameConfig.REACH_TOLERANCE then
		return nil
	end
	if dist > 3 then
		local look = root.CFrame.LookVector
		local flatLook = Vector3.new(look.X, 0, look.Z)
		if flatLook.Magnitude > 1e-3 and flatLook.Unit:Dot(flat.Unit) < GameConfig.HIT_CONE_DOT then
			return nil
		end
	end
	return enemy
end

local function weaponFor(session: Session): WeaponConfigs.WeaponConfig
	return WeaponConfigs.get(session.weapon) or WeaponConfigs.Weapons.Hands
end

local function sendResult(session: Session, result: string, kind: string)
	Remotes.Fx:FireClient(session.player, "AttackResult", { result = result, kind = kind })
end

local function handleLight(session: Session)
	local weapon = weaponFor(session)
	local now = os.clock()
	-- 15% tolerance on the swing interval for network jitter.
	if now - session.lastLight < weapon.lightInterval * 0.85 then
		return
	end
	if session.heavyPending then
		return
	end
	if now - session.lastLight > GameConfig.LIGHT_COMBO_RESET then
		session.comboIndex = 0
	end
	session.lastLight = now
	session.comboIndex = (session.comboIndex % GameConfig.LIGHT_COMBO_LENGTH) + 1
	local finisher = session.comboIndex == GameConfig.LIGHT_COMBO_LENGTH

	local enemy = findTarget(session, weapon.reach)
	if not enemy then
		return
	end
	local _, _, root = PlayerSessions.getCharacterParts(session)
	if not root then
		return
	end
	local damage = GameConfig.LIGHT_BASE_DAMAGE * weapon.damageMult
	local knockback = if finisher
		then GameConfig.LIGHT_FINISHER_KNOCKBACK_STUDS
		else GameConfig.LIGHT_KNOCKBACK_STUDS
	if finisher then
		damage *= GameConfig.LIGHT_FINISHER_DAMAGE_MULT
	end
	local result = EnemyAI.receiveHit(enemy, {
		kind = "Light",
		damage = math.floor(damage + 0.5),
		knockbackStuds = knockback * weapon.knockbackMult,
		fromPosition = root.Position,
		weaponSound = weapon.hitSound,
		finisher = finisher,
	})
	sendResult(session, result, "Light")
end

local function handleHeavy(session: Session)
	local now = os.clock()
	if now - session.lastHeavy < GameConfig.HEAVY_COOLDOWN - 0.1 or session.heavyPending then
		return
	end
	session.lastHeavy = now
	session.heavyPending = true
	local token = session.token
	-- The wind-up is enforced here, so a modified client can't skip it.
	task.delay(GameConfig.HEAVY_WINDUP, function()
		session.heavyPending = false
		if session.token ~= token or not canFight(session) then
			return
		end
		local weapon = weaponFor(session)
		local enemy = findTarget(session, weapon.reach + 0.5)
		local _, _, root = PlayerSessions.getCharacterParts(session)
		if not enemy or not root then
			sendResult(session, "Miss", "Heavy")
			return
		end
		local result = EnemyAI.receiveHit(enemy, {
			kind = "Heavy",
			damage = math.floor(GameConfig.HEAVY_DAMAGE * weapon.damageMult + 0.5),
			knockbackStuds = GameConfig.HEAVY_KNOCKBACK_STUDS * weapon.knockbackMult,
			fromPosition = root.Position,
			weaponSound = "HeavyHit",
			finisher = true,
		})
		sendResult(session, result, "Heavy")
	end)
end

local function handleUppercut(session: Session)
	local now = os.clock()
	if now - session.lastUppercut < GameConfig.UPPERCUT_COOLDOWN - 0.1 or session.heavyPending then
		return
	end
	session.lastUppercut = now
	local token = session.token
	task.delay(GameConfig.UPPERCUT_WINDUP, function()
		if session.token ~= token or not canFight(session) then
			return
		end
		local weapon = weaponFor(session)
		local enemy = findTarget(session, weapon.reach)
		local _, _, root = PlayerSessions.getCharacterParts(session)
		if not enemy or not root then
			sendResult(session, "Miss", "Uppercut")
			return
		end
		local result = EnemyAI.receiveHit(enemy, {
			kind = "Uppercut",
			damage = math.floor(GameConfig.UPPERCUT_DAMAGE * weapon.damageMult + 0.5),
			knockbackStuds = 6 * weapon.knockbackMult,
			fromPosition = root.Position,
			weaponSound = weapon.hitSound,
			finisher = false,
		})
		sendResult(session, result, "Uppercut")
	end)
end

local function onAttack(player: Player, kind: unknown)
	if typeof(kind) ~= "string" or not allowEvent(player) then
		return
	end
	local session = PlayerSessions.get(player)
	if not session or not canFight(session) then
		return
	end
	if kind == "Light" then
		handleLight(session)
	elseif kind == "Heavy" then
		handleHeavy(session)
	elseif kind == "Uppercut" then
		handleUppercut(session)
	end
end

local function onDodge(player: Player, direction: unknown)
	if typeof(direction) ~= "Vector3" or not allowEvent(player) then
		return
	end
	local session = PlayerSessions.get(player)
	if not session then
		return
	end
	local now = os.clock()
	if now - session.lastDodge < GameConfig.DODGE_COOLDOWN - 0.15 or now < session.stunnedUntil then
		return
	end
	if session.movementLocked then
		return
	end
	session.lastDodge = now
	session.iframesUntil = now + GameConfig.DODGE_IFRAMES
end

function CombatService.equip(player: Player, weaponId: string): boolean
	local session = PlayerSessions.get(player)
	local weapon = WeaponConfigs.get(weaponId)
	if not session or not weapon then
		return false
	end
	if not DataService.isWeaponUnlocked(player, weapon.id) then
		return false
	end
	session.weapon = weapon.id
	DataService.setEquipped(player, weapon.id)
	player:SetAttribute("Equipped", weapon.id)
	if player.Character then
		WeaponVisuals.attach(player.Character, weapon.id)
	end
	return true
end

local function onEquip(player: Player, weaponId: unknown)
	if typeof(weaponId) ~= "string" or not allowEvent(player) then
		return
	end
	CombatService.equip(player, weaponId)
end

function CombatService.init()
	Remotes.Attack.OnServerEvent:Connect(onAttack)
	Remotes.Dodge.OnServerEvent:Connect(onDodge)
	Remotes.Equip.OnServerEvent:Connect(onEquip)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		eventBudget[player] = nil
	end)
end

return CombatService
