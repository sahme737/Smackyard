--!strict
-- Smackyard server entry point: world look, collision groups, then systems.

local Lighting = game:GetService("Lighting")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Create remotes before any client asks for them.
require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Remotes"))

local CombatService = require(script.Parent:WaitForChild("CombatService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local EnemyBuilder = require(script.Parent:WaitForChild("EnemyBuilder"))
local LevelManager = require(script.Parent:WaitForChild("LevelManager"))

-- Enemy ragdoll limbs shouldn't collide with their own body.
pcall(function()
	PhysicsService:RegisterCollisionGroup(EnemyBuilder.RAGDOLL_GROUP)
end)
PhysicsService:CollisionGroupSetCollidable(
	EnemyBuilder.RAGDOLL_GROUP,
	EnemyBuilder.RAGDOLL_GROUP,
	false
)

----------------------------------------------------------------------------
-- Look & feel: bright, saturated, sunny cartoon backyard.
----------------------------------------------------------------------------

local function ensure(className: string, name: string, parent: Instance): Instance
	local existing = parent:FindFirstChild(name)
	if existing and existing.ClassName == className then
		return existing
	end
	local inst = Instance.new(className)
	inst.Name = name
	inst.Parent = parent
	return inst
end

Lighting.ClockTime = 15
Lighting.Brightness = 3
Lighting.Ambient = Color3.fromRGB(90, 90, 110)
Lighting.OutdoorAmbient = Color3.fromRGB(150, 150, 170)
Lighting.ColorShift_Top = Color3.fromRGB(255, 240, 220)
Lighting.EnvironmentDiffuseScale = 0.6
Lighting.EnvironmentSpecularScale = 0.5
Lighting.GlobalShadows = true
Lighting.ShadowSoftness = 0.3

local sky = ensure("Sky", "SmackSky", Lighting) :: Sky
sky.SunAngularSize = 14
sky.CelestialBodiesShown = true

local atmosphere = ensure("Atmosphere", "SmackAtmosphere", Lighting) :: Atmosphere
atmosphere.Density = 0.28
atmosphere.Offset = 0.15
atmosphere.Color = Color3.fromRGB(200, 225, 255)
atmosphere.Decay = Color3.fromRGB(120, 160, 220)
atmosphere.Glare = 0.2
atmosphere.Haze = 1.2

local color = ensure("ColorCorrectionEffect", "SmackColor", Lighting) :: ColorCorrectionEffect
color.Saturation = 0.25
color.Contrast = 0.1
color.Brightness = 0.02
color.TintColor = Color3.fromRGB(255, 250, 240)

local bloom = ensure("BloomEffect", "SmackBloom", Lighting) :: BloomEffect
bloom.Intensity = 0.6
bloom.Size = 30
bloom.Threshold = 1.6

local rays = ensure("SunRaysEffect", "SmackSunRays", Lighting) :: SunRaysEffect
rays.Intensity = 0.06
rays.Spread = 0.5

local clouds = ensure("Clouds", "SmackClouds", workspace.Terrain) :: Clouds
clouds.Cover = 0.55
clouds.Density = 0.6
clouds.Color = Color3.fromRGB(255, 255, 255)

Players.RespawnTime = 2

DataService.init()
CombatService.init()
LevelManager.init()

print("[Smackyard] server started")
