--!strict
-- Smackyard server entry point: wires up the systems in dependency order.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Create remotes before any client asks for them.
require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Remotes"))

local CombatService = require(script.Parent:WaitForChild("CombatService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local LevelManager = require(script.Parent:WaitForChild("LevelManager"))

-- Sunny backyard afternoon.
Lighting.ClockTime = 14.5
Lighting.Brightness = 2.5
Lighting.OutdoorAmbient = Color3.fromRGB(150, 150, 160)
Lighting.GlobalShadows = true
Players.RespawnTime = 2

DataService.init()
CombatService.init()
LevelManager.init()

print("[Smackyard] server started")
