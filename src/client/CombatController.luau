--!strict
-- Player combat input. Three attack buttons and a dodge:
--   M1 (left click)  Smack     fast 3-hit combo (punches, or slaps with a weapon)
--   E                Heavy     0.4s wind-up haymaker, huge knockback, 3s cooldown
--   R                Uppercut  quick launcher that pops the enemy up, 1.2s cooldown
--   Q                Dodge     dash with i-frames, 2s cooldown
--   1 / 2 / 3        weapon hotbar
-- Gamepad: R2 / X / Y / B. Touch: on-screen buttons.
-- Animations and feedback play instantly; the server validates every hit.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local Remotes = require(Modules:WaitForChild("Remotes"))
local WeaponConfigs = require(Modules:WaitForChild("WeaponConfigs"))

local CharacterAnim = require(script.Parent:WaitForChild("CharacterAnim"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local FxController = require(script.Parent:WaitForChild("FxController"))

local player = Players.LocalPlayer

local CombatController = {}

local lastLight = 0
local comboIndex = 0
local stunStars: BillboardGui? = nil

local PUNCH_COMBO = { "JabRight", "JabLeft", "Hook" }
local SLAP_COMBO = { "SlapDown", "SlapBack", "SlapSpin" }

local function getCharacter(): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	if not character then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil, nil
	end
	return character, humanoid, root
end

local function inFight(): boolean
	return player:GetAttribute("FightState") == "Fighting"
		and not ClientState.inCutscene
		and os.clock() >= ClientState.stunnedUntil
		and not CharacterAnim.isKO()
end

local function currentWeapon(): WeaponConfigs.WeaponConfig
	local id = player:GetAttribute("Equipped")
	return (typeof(id) == "string" and WeaponConfigs.get(id)) or WeaponConfigs.Weapons.Hands
end

----------------------------------------------------------------------------
-- Aim assist: snap to face the enemy if it's close, so smacks feel fair.
----------------------------------------------------------------------------

local arenaCache: Instance? = nil
local function findArena(): Instance?
	if arenaCache and arenaCache.Parent then
		return arenaCache
	end
	local _, _, root = getCharacter()
	if not root then
		return nil
	end
	local best: Instance? = nil
	local bestDist = math.huge
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") and string.sub(child.Name, 1, 13) == "BackyardArena" then
			local d = (child:GetPivot().Position - root.Position).Magnitude
			if d < bestDist then
				best = child
				bestDist = d
			end
		end
	end
	arenaCache = best
	return best
end

local function nearestEnemyRoot(range: number): BasePart?
	local arena = findArena()
	local _, _, root = getCharacter()
	if not arena or not root then
		return nil
	end
	local best: BasePart? = nil
	local bestDist = range
	for _, child in arena:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("EnemyId") then
			local enemyRoot = child:FindFirstChild("HumanoidRootPart")
			if enemyRoot and enemyRoot:IsA("BasePart") then
				local d = (enemyRoot.Position - root.Position).Magnitude
				if d < bestDist then
					best = enemyRoot
					bestDist = d
				end
			end
		end
	end
	return best
end

local function aimAt(range: number)
	local target = nearestEnemyRoot(range)
	local _, _, root = getCharacter()
	if target and root and not root.Anchored then
		local pos = root.Position
		root.CFrame = CFrame.lookAt(pos, Vector3.new(target.Position.X, pos.Y, target.Position.Z))
	end
end

----------------------------------------------------------------------------
-- Actions
----------------------------------------------------------------------------

function CombatController.light()
	if not inFight() then
		return
	end
	local now = os.clock()
	local weapon = currentWeapon()
	if now - lastLight < weapon.lightInterval or now < ClientState.busyUntil then
		return
	end
	if now - lastLight > GameConfig.LIGHT_COMBO_RESET then
		comboIndex = 0
	end
	lastLight = now
	comboIndex = (comboIndex % GameConfig.LIGHT_COMBO_LENGTH) + 1
	aimAt(weapon.reach + 6)
	local clips = if weapon.id == "Hands" then PUNCH_COMBO else SLAP_COMBO
	CharacterAnim.play(clips[comboIndex], 1)
	FxController.playSound("Swing", nil, 0.5, 1 + comboIndex * 0.08)
	Remotes.Attack:FireServer("Light")
end

function CombatController.heavy()
	if not inFight() then
		return
	end
	local now = os.clock()
	if now < ClientState.heavyReadyAt or now < ClientState.busyUntil then
		return
	end
	ClientState.heavyReadyAt = now + GameConfig.HEAVY_COOLDOWN
	ClientState.busyUntil = now + GameConfig.HEAVY_WINDUP + 0.2
	aimAt(currentWeapon().reach + 8)
	CharacterAnim.play("Heavy", 1)
	Remotes.Attack:FireServer("Heavy")
	task.delay(GameConfig.HEAVY_WINDUP * 0.8, function()
		aimAt(currentWeapon().reach + 6)
	end)
	task.delay(GameConfig.HEAVY_WINDUP, function()
		FxController.playSound("Swing", nil, 0.9, 0.7)
	end)
end

function CombatController.uppercut()
	if not inFight() then
		return
	end
	local now = os.clock()
	if now < ClientState.uppercutReadyAt or now < ClientState.busyUntil then
		return
	end
	ClientState.uppercutReadyAt = now + GameConfig.UPPERCUT_COOLDOWN
	ClientState.busyUntil = now + GameConfig.UPPERCUT_WINDUP + 0.15
	aimAt(currentWeapon().reach + 6)
	CharacterAnim.play("Uppercut", 1)
	Remotes.Attack:FireServer("Uppercut")
	task.delay(GameConfig.UPPERCUT_WINDUP, function()
		FxController.playSound("Swing", nil, 0.8, 1.2)
	end)
end

function CombatController.dodge()
	local state = player:GetAttribute("FightState")
	if
		ClientState.inCutscene
		or state == "Intro"
		or os.clock() < ClientState.stunnedUntil
		or CharacterAnim.isKO()
	then
		return
	end
	local now = os.clock()
	if now < ClientState.dodgeReadyAt then
		return
	end
	local _, humanoid, root = getCharacter()
	if not humanoid or not root then
		return
	end
	ClientState.dodgeReadyAt = now + GameConfig.DODGE_COOLDOWN

	local direction = humanoid.MoveDirection
	if direction.Magnitude < 0.1 then
		direction = -root.CFrame.LookVector -- back-step when standing still
	end
	direction = Vector3.new(direction.X, 0, direction.Z).Unit

	local attachment = Instance.new("Attachment")
	attachment.Parent = root
	local velocity = Instance.new("LinearVelocity")
	velocity.Attachment0 = attachment
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.MaxForce = 1e6
	velocity.VectorVelocity = direction * GameConfig.DODGE_SPEED
	velocity.Parent = root
	task.delay(GameConfig.DODGE_DURATION, function()
		velocity:Destroy()
		attachment:Destroy()
	end)

	CharacterAnim.play("Dodge", 1)
	FxController.dodgeTrail(root, GameConfig.DODGE_IFRAMES)
	FxController.playSound("Dodge", nil, 0.7, 1.2)
	Remotes.Dodge:FireServer(direction)
end

function CombatController.equipSlot(slot: number)
	local id = WeaponConfigs.Order[slot]
	if not id then
		return
	end
	local weapon = WeaponConfigs.get(id)
	local cleared = player:GetAttribute("HighestCleared")
	if not weapon or typeof(cleared) ~= "number" or weapon.unlockLevel > cleared then
		return
	end
	FxController.playSound("Click")
	Remotes.Equip:FireServer(id)
end

----------------------------------------------------------------------------
-- Server-applied effects on the local character
----------------------------------------------------------------------------

local function onKnockback(velocity: Vector3, ragdollTime: number)
	local _, humanoid, root = getCharacter()
	if not humanoid or not root or CharacterAnim.isKO() then
		return
	end
	if ragdollTime > 0 then
		CharacterAnim.ragdoll(velocity, ragdollTime)
	else
		CharacterAnim.play("HitReact", 1)
		-- Short shove that the humanoid controller can't immediately cancel.
		local attachment = Instance.new("Attachment")
		attachment.Parent = root
		local lv = Instance.new("LinearVelocity")
		lv.Attachment0 = attachment
		lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
		lv.PrimaryTangentAxis = Vector3.xAxis
		lv.SecondaryTangentAxis = Vector3.zAxis
		lv.RelativeTo = Enum.ActuatorRelativeTo.World
		lv.MaxForce = 1e5
		lv.PlaneVelocity = Vector2.new(velocity.X, velocity.Z) * 0.6
		lv.Parent = root
		task.delay(0.15, function()
			lv:Destroy()
			attachment:Destroy()
		end)
	end
end

local function onStunned(duration: number)
	ClientState.stunnedUntil = os.clock() + duration
	local _, _, root = getCharacter()
	if not root then
		return
	end
	if stunStars then
		stunStars:Destroy()
	end
	CharacterAnim.play("HitReact", 0.5)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(140, 44)
	gui.StudsOffset = Vector3.new(0, 4, 0)
	gui.AlwaysOnTop = true
	gui.Adornee = root
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.LuckiestGuy
	label.Text = "* STUNNED *"
	label.TextColor3 = Color3.fromRGB(255, 230, 60)
	label.TextStrokeTransparency = 0
	label.TextScaled = true
	label.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")
	stunStars = gui
	task.delay(duration, function()
		if stunStars == gui then
			gui:Destroy()
			stunStars = nil
		end
	end)
end

----------------------------------------------------------------------------
-- Input
----------------------------------------------------------------------------

-- A left click counts as an attack unless it landed on an actual button.
local function clickHitsButton(input: InputObject): boolean
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return false
	end
	local pos = input.Position
	for _, obj in playerGui:GetGuiObjectsAtPosition(pos.X, pos.Y) do
		if (obj:IsA("GuiButton") or obj:IsA("TextBox")) and obj.Visible then
			return true
		end
	end
	return false
end

local KEY_ACTIONS: { [Enum.KeyCode]: () -> () } = {
	[Enum.KeyCode.E] = CombatController.heavy,
	[Enum.KeyCode.R] = CombatController.uppercut,
	[Enum.KeyCode.Q] = CombatController.dodge,
	[Enum.KeyCode.ButtonR2] = CombatController.light,
	[Enum.KeyCode.ButtonX] = CombatController.heavy,
	[Enum.KeyCode.ButtonY] = CombatController.uppercut,
	[Enum.KeyCode.ButtonB] = CombatController.dodge,
	[Enum.KeyCode.One] = function()
		CombatController.equipSlot(1)
	end,
	[Enum.KeyCode.Two] = function()
		CombatController.equipSlot(2)
	end,
	[Enum.KeyCode.Three] = function()
		CombatController.equipSlot(3)
	end,
}

function CombatController.init() end

function CombatController.start()
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			-- gameProcessed can be true over decorative full-screen UI, so
			-- only ignore clicks that actually hit a button.
			if gameProcessed and clickHitsButton(input) then
				return
			end
			CombatController.light()
			return
		end
		if gameProcessed then
			return
		end
		local action = KEY_ACTIONS[input.KeyCode]
		if action then
			action()
		end
	end)

	-- On-screen buttons for touch devices.
	if UserInputService.TouchEnabled then
		local function bind(name: string, title: string, fn: () -> (), position: UDim2)
			ContextActionService:BindAction(name, function(_, inputState)
				if inputState == Enum.UserInputState.Begin then
					fn()
				end
				return Enum.ContextActionResult.Sink
			end, true)
			ContextActionService:SetTitle(name, title)
			ContextActionService:SetPosition(name, position)
		end
		bind("SmackLight", "SMACK", CombatController.light, UDim2.new(1, -170, 1, -170))
		bind("SmackHeavy", "HEAVY", CombatController.heavy, UDim2.new(1, -260, 1, -120))
		bind("SmackUpper", "UPPER", CombatController.uppercut, UDim2.new(1, -250, 1, -215))
		bind("SmackDodge", "DODGE", CombatController.dodge, UDim2.new(1, -165, 1, -260))
	end

	Remotes.Knockback.OnClientEvent:Connect(onKnockback)
	Remotes.Stunned.OnClientEvent:Connect(onStunned)

	-- Reset local cooldowns when a new fight starts.
	Remotes.FightStart.OnClientEvent:Connect(function()
		ClientState.heavyReadyAt = 0
		ClientState.uppercutReadyAt = 0
		ClientState.dodgeReadyAt = 0
		ClientState.stunnedUntil = 0
		ClientState.busyUntil = 0
		comboIndex = 0
	end)
	player.CharacterAdded:Connect(function()
		arenaCache = nil
	end)
end

return CombatController
