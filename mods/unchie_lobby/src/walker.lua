-- The bot's whole life in the lobby, as pure decisions: walk out of the cubicle along its
-- walkway into the main area, then wander randomly there. The adapter moves the entity toward
-- the point this returns. Waypoints are positions in lobby-relative node units.
local Walker = {}
Walker.__index = Walker

Walker.ARRIVE = 0.6       -- how close counts as "reached"
Walker.MAX_PAUSE_TENTHS = 30

--- opts: waypoints = { {x,z}... } (cubicle door -> hub), wander = {x1,z1,x2,z2}, rng(n) -> 1..n
function Walker.new(opts)
	assert(opts and opts.waypoints and opts.wander and opts.rng, "Walker.new: waypoints, wander and rng are required")
	local self = setmetatable({}, Walker)
	self.waypoints = opts.waypoints
	self.wander = opts.wander
	self.rng = opts.rng
	self:restart()
	return self
end

--- Back to the start of the route (used after respawning in the cubicle).
function Walker:restart()
	self.index = 1
	self.target = nil
	self.pause = 0
end

--- "leaving" until the last waypoint is reached, then "wandering".
function Walker:stage()
	return self.index <= #self.waypoints and "leaving" or "wandering"
end

local function near(x, z, t, r)
	local dx, dz = t.x - x, t.z - z
	return dx * dx + dz * dz <= r * r
end

function Walker:_pick_wander_target()
	local w = self.wander
	local x = w.x1 + self.rng(w.x2 - w.x1 + 1) - 1
	local z = w.z1 + self.rng(w.z2 - w.z1 + 1) - 1
	self.target = { x = x, z = z }
end

--- @return table|nil  { x, z } to walk toward, or nil to stand still this tick.
function Walker:step(x, z, dt)
	if self:stage() == "leaving" then
		local wp = self.waypoints[self.index]
		if near(x, z, wp, Walker.ARRIVE) then
			self.index = self.index + 1
			return self:step(x, z, 0)
		end
		return wp
	end
	if self.pause > 0 then
		self.pause = self.pause - dt
		return nil
	end
	if not self.target then self:_pick_wander_target() end
	if near(x, z, self.target, Walker.ARRIVE) then
		self.target = nil
		self.pause = (self.rng(Walker.MAX_PAUSE_TENTHS) - 1) / 10
		return nil
	end
	return self.target
end

return Walker
