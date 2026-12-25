-- How Cricket senses and hunts. Pure logic.
-- take(Space) -> Cricket

return function(Space)
	local Cricket = {
		SIGHT = 16,      -- tiles
		STARE_S = 1,     -- look at her this long and she comes for you
		STARE_COS = 0.95,-- roughly within 18 degrees of the middle of your view
		MEMORY_S = 3,    -- how long an angry Cricket keeps after someone she lost sight of
		FEED_S = 3,      -- pause after eating
		SPEED = 3.2,     -- players walk at 4
		ANGRY_SPEED = 4.4,
		REACH = 1.1,
	}

	function Cricket.new(x, z)
		return { x = x, z = z, dx = 0, dz = 1, state = "asleep", feeding = 0, lost = 0 }
	end

	local function looking_at(maze, who, her)
		local vx, vz = her.x - who.x, her.z - who.z
		local len = math.sqrt(vx * vx + vz * vz)
		local look = math.sqrt(who.lx * who.lx + who.lz * who.lz)
		if len < 0.001 or look < 0.001 or len > Cricket.SIGHT then return false end
		return (vx * who.lx + vz * who.lz) / (len * look) >= Cricket.STARE_COS
			and Space.sees(maze, who, her)
	end

	-- prey: list (stable order) of living players {id, x, z, lx, lz, stare}
	function Cricket.sense(her, maze, prey, dt)
		for _, p in ipairs(prey) do
			p.stare = looking_at(maze, p, her) and (p.stare or 0) + dt or 0
		end
	end

	-- Returns the player she caught this step, or nil.
	function Cricket.act(her, maze, prey, rng, dt)
		if her.feeding > 0 then
			her.feeding = her.feeding - dt
			her.state = "feeding"
			return nil
		end

		local closest, best, starer, longest = nil, Cricket.SIGHT, nil, Cricket.STARE_S - 0.001
		for _, p in ipairs(prey) do
			local d = Space.dist(her, p)
			if d <= best and Space.sees(maze, her, p) then closest, best = p, d end
			if p.stare > longest then starer, longest = p, p.stare end
		end

		local angry
		for _, p in ipairs(prey) do
			if p.id == her.angry_at then angry = p end
		end
		if angry then
			her.lost = Space.sees(maze, her, angry) and 0 or her.lost + dt
			if her.lost >= Cricket.MEMORY_S then angry = nil end
		end
		if starer then angry, her.lost = starer, 0 end
		her.angry_at = angry and angry.id or nil

		local goal, speed = nil, Cricket.SPEED
		if angry then
			her.state, goal, speed = "enraged", angry, Cricket.ANGRY_SPEED
		elseif closest then
			her.state, goal = "chasing", closest
		else
			her.state = "wandering"
		end

		if goal then
			her.goal = { x = goal.x, z = goal.z } -- where she last knew of someone
		elseif not her.goal or Space.dist(her, her.goal) < 0.3 then
			local open = {}
			for i = 0, maze.size * maze.size - 1 do
				if not maze.wall[i] then open[#open + 1] = i end
			end
			local i = open[rng(#open)]
			her.goal = { x = i % maze.size + 0.5, z = math.floor(i / maze.size) + 0.5 }
		end
		Space.walk(maze, her, her.goal, speed * dt)

		for _, p in ipairs(prey) do
			if Space.dist(her, p) <= Cricket.REACH and Space.sees(maze, her, p) then
				her.feeding, her.angry_at, her.goal, her.state = Cricket.FEED_S, nil, nil, "feeding"
				return p
			end
		end
		return nil
	end

	return Cricket
end
