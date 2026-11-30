--!strict
-- Player progression persistence: Plastic Caps, highest level cleared and the
-- equipped weapon. Weapon unlocks are derived from highestCleared, so they can
-- never drift out of sync with progress.
--
-- Safety rules: retries with backoff, UpdateAsync for writes, autosave,
-- save on leave and on shutdown, and never overwrite stored data if the
-- initial load failed (e.g. Studio without API access) to avoid wiping it.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local WeaponConfigs = require(Modules:WaitForChild("WeaponConfigs"))

export type Profile = {
	version: number,
	caps: number,
	highestCleared: number,
	equipped: string,
}

type Entry = {
	profile: Profile,
	canSave: boolean,
	dirty: boolean,
}

local SCHEMA_VERSION = 1
local MAX_ATTEMPTS = if RunService:IsStudio() then 1 else 4

local DataService = {}

local entries: { [Player]: Entry } = {}
local store: DataStore? = nil

local function defaultProfile(): Profile
	return {
		version = SCHEMA_VERSION,
		caps = 0,
		highestCleared = 0,
		equipped = "Hands",
	}
end

-- Validates/migrates whatever came out of the DataStore.
local function reconcile(raw: unknown): Profile
	local profile = defaultProfile()
	if typeof(raw) ~= "table" then
		return profile
	end
	local data = raw :: { [string]: any }
	if typeof(data.caps) == "number" then
		profile.caps = math.max(0, math.floor(data.caps))
	end
	if typeof(data.highestCleared) == "number" then
		profile.highestCleared = math.clamp(math.floor(data.highestCleared), 0, 99)
	end
	if typeof(data.equipped) == "string" and WeaponConfigs.get(data.equipped) then
		profile.equipped = data.equipped
	end
	return profile
end

local function retry<T>(label: string, fn: () -> T): (boolean, T?)
	for attempt = 1, MAX_ATTEMPTS do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		warn(
			string.format(
				"[DataService] %s failed (attempt %d): %s",
				label,
				attempt,
				tostring(result)
			)
		)
		if attempt < MAX_ATTEMPTS then
			task.wait(2 ^ attempt * 0.5)
		end
	end
	return false, nil
end

local function key(player: Player): string
	return "player_" .. player.UserId
end

local function publish(player: Player, profile: Profile)
	player:SetAttribute("Caps", profile.caps)
	player:SetAttribute("HighestCleared", profile.highestCleared)
	player:SetAttribute("Equipped", profile.equipped)
end

function DataService.load(player: Player): Profile
	local profile = defaultProfile()
	local canSave = false
	local activeStore = store
	if activeStore then
		local ok, raw = retry("load " .. player.UserId, function()
			return activeStore:GetAsync(key(player))
		end)
		if ok then
			profile = reconcile(raw)
			canSave = true
		else
			warn("[DataService] Could not load data; progress this session will not be saved.")
		end
	end
	-- Equipped weapon must still be unlocked.
	local weapon = WeaponConfigs.get(profile.equipped)
	if not weapon or weapon.unlockLevel > profile.highestCleared then
		profile.equipped = "Hands"
	end
	if player.Parent then
		entries[player] = { profile = profile, canSave = canSave, dirty = false }
		publish(player, profile)
	end
	return profile
end

function DataService.save(player: Player)
	local entry = entries[player]
	local activeStore = store
	if not entry or not entry.canSave or not activeStore or not entry.dirty then
		return
	end
	local snapshot = table.clone(entry.profile)
	local ok = retry("save " .. player.UserId, function()
		return activeStore:UpdateAsync(key(player), function(old: unknown)
			-- Never regress progress if another server wrote more recently.
			local stored = reconcile(old)
			snapshot.highestCleared = math.max(snapshot.highestCleared, stored.highestCleared)
			return snapshot
		end)
	end)
	if ok then
		entry.dirty = false
	end
end

function DataService.get(player: Player): Profile?
	local entry = entries[player]
	return entry and entry.profile
end

local function mutate(player: Player, fn: (Profile) -> ())
	local entry = entries[player]
	if not entry then
		return
	end
	fn(entry.profile)
	entry.dirty = true
	publish(player, entry.profile)
end

function DataService.addCaps(player: Player, amount: number)
	mutate(player, function(profile)
		profile.caps += math.max(0, math.floor(amount))
	end)
end

function DataService.markCleared(player: Player, level: number)
	mutate(player, function(profile)
		profile.highestCleared = math.max(profile.highestCleared, level)
	end)
end

function DataService.setEquipped(player: Player, weaponId: string)
	mutate(player, function(profile)
		profile.equipped = weaponId
	end)
end

function DataService.isWeaponUnlocked(player: Player, weaponId: string): boolean
	local profile = DataService.get(player)
	local weapon = WeaponConfigs.get(weaponId)
	if not profile or not weapon then
		return false
	end
	return weapon.unlockLevel <= profile.highestCleared
end

function DataService.release(player: Player)
	DataService.save(player)
	entries[player] = nil
end

function DataService.init()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(GameConfig.DATASTORE_NAME)
	end)
	if ok then
		store = result
	else
		warn(
			"[DataService] DataStores unavailable (enable Studio API access to test saving):",
			result
		)
	end

	task.spawn(function()
		while true do
			task.wait(GameConfig.AUTOSAVE_INTERVAL)
			for player in entries do
				task.spawn(DataService.save, player)
			end
		end
	end)

	game:BindToClose(function()
		if RunService:IsStudio() and not store then
			return
		end
		local pending = 0
		for _, player in Players:GetPlayers() do
			pending += 1
			task.spawn(function()
				DataService.save(player)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return DataService
