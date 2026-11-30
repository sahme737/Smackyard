--!strict
-- Smackyard client entry point. Two-phase bootstrap: init() then start().

local controllers = {
	require(script.Parent:WaitForChild("FxController")),
	require(script.Parent:WaitForChild("EnemyVisuals")),
	require(script.Parent:WaitForChild("HudController")),
	require(script.Parent:WaitForChild("IntroController")),
	require(script.Parent:WaitForChild("CombatController")),
}

for _, controller in controllers do
	controller.init()
end
for _, controller in controllers do
	task.spawn(controller.start)
end
