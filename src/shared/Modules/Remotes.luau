--!strict
-- Single place that names every remote. The server creates them on require;
-- clients wait for them. Payload shapes are documented next to each name and
-- every client->server payload is re-validated on the server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NAMES = {
	-- client -> server
	"StartLevel", -- (level: number)
	"SkipIntro", -- ()
	"Attack", -- (kind: "Light" | "Heavy")
	"Dodge", -- (direction: Vector3)
	"Equip", -- (weaponId: string)
	"ReturnToYard", -- ()

	-- server -> client
	"IntroStart", -- (level: number, enemyModel: Model, arenaInfo: {[string]: any})
	"FightStart", -- ()
	"FightResult", -- (result: {[string]: any})
	"Fx", -- (kind: string, data: {[string]: any})
	"Knockback", -- (velocity: Vector3, ragdollTime: number)
	"Stunned", -- (duration: number)
}

local FOLDER_NAME = "Remotes"

local folder: Folder
if RunService:IsServer() then
	local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		folder = existing
	else
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = ReplicatedStorage
	end
	for _, name in NAMES do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
	end
else
	folder = ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
end

local Remotes: { [string]: RemoteEvent } = {}
for _, name in NAMES do
	Remotes[name] = folder:WaitForChild(name) :: RemoteEvent
end

return Remotes
