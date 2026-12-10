-- The lobby's rules, in one place, as pure decisions about positions and residents.
-- The adapter feeds in engine positions (relative to the lobby origin) and acts on the answers.
return function(Plan, Walker)
	local Lobby = {}
	Lobby.__index = Lobby

	--- opts.rng(n) -> 1..n (required); opts.plan optionally replaces the default Plan (tests).
	function Lobby.new(opts)
		assert(opts and opts.rng, "Lobby.new: rng is required")
		local self = setmetatable({}, Lobby)
		self.rng = opts.rng
		self.plan = opts.plan or Plan.new({ rng = opts.rng })
		self.walkers = {}
		return self
	end

	--- A cubicle for this player or bot. Idempotent. nil, "full" when no slot is left.
	function Lobby:enter(id)
		return self.plan:assign(id)
	end

	--- The cubicle goes away with its owner. Returns what the adapter must clear and re-lay.
	function Lobby:leave(id)
		self.walkers[id] = nil
		return self.plan:release(id)
	end

	function Lobby:resident(id) return self.plan:get(id) end

	function Lobby:is_in_lobby(pos)
		return pos ~= nil and self.plan:contains(pos.x, pos.y, pos.z)
	end

	--- No hitting in the lobby: forbidden if either side is inside it. A nil position means
	--- "unknown/not a player" and does not by itself allow the hit.
	function Lobby:can_hit(attacker_pos, victim_pos)
		return not (self:is_in_lobby(attacker_pos) or self:is_in_lobby(victim_pos))
	end

	function Lobby:touched_lava(pos)
		return pos ~= nil and self.plan:in_lava(pos.x, pos.y, pos.z)
	end

	--- Where `id` reappears after touching the lava: its own cubicle, or the hub if it has none.
	--- Also restarts a bot's walk. Returns { x, y, z, yaw }.
	function Lobby:respawn_point(id)
		if self.walkers[id] then self.walkers[id]:restart() end
		local r = self.plan:get(id)
		if r then return { x = r.spawn.x, y = r.spawn.y, z = r.spawn.z, yaw = r.yaw } end
		return { x = 0, y = Plan.STAND_Y, z = 0, yaw = 0 }
	end

	--- Bot brain: where should this bot walk right now? nil = stand still.
	function Lobby:bot_target(id, pos, dt)
		local r = self.plan:get(id)
		if not r then return nil end
		local w = self.walkers[id]
		if not w then
			w = Walker.new({ waypoints = r.waypoints, wander = self.plan:wander_rect(), rng = self.rng })
			self.walkers[id] = w
		end
		return w:step(pos.x, pos.z, dt)
	end

	return Lobby
end
