--!strict
-- Knockback / ragdoll helpers for server-owned assemblies (enemies).
-- Player characters are owned by their client, so player knockback is sent to
-- the client instead (see PlayerSessions.knockbackPlayer).

local Physics = {}

-- Returns the launch velocity that carries an assembly roughly `studs` along
-- `direction` (flattened) before it lands.
function Physics.launchVelocity(direction: Vector3, studs: number, lift: number?): Vector3
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 1e-3 then
		flat = Vector3.new(0, 0, 1)
	end
	flat = flat.Unit
	local vy = (lift or 30) + studs * 0.35
	local airTime = 2 * vy / workspace.Gravity
	local vh = studs / math.max(airTime, 0.15)
	return flat * vh + Vector3.new(0, vy, 0)
end

-- Horizontal shove that keeps the target on the ground (light hits).
function Physics.shoveVelocity(direction: Vector3, studs: number): Vector3
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 1e-3 then
		return Vector3.zero
	end
	-- Ground friction stops a sliding humanoid fast, so overshoot a bit.
	return flat.Unit * studs * 5 + Vector3.new(0, 6, 0)
end

function Physics.flatDirection(from: Vector3, to: Vector3): Vector3
	local d = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	if d.Magnitude < 1e-3 then
		return Vector3.new(0, 0, 1)
	end
	return d.Unit
end

function Physics.flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

return Physics
