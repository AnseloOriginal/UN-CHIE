-- How a bot moves: wander, and run when it can see her. Pure logic.
-- take(Space) -> Bot

return function(Space)
	local Bot = { SPEED = 3.8, SIGHT = 12 }

	local function pick_goal(maze, bot, her, rng, fleeing)
		local mine = Space.distances(maze, bot.x, bot.z)
		local hers = fleeing and Space.distances(maze, her.x, her.z) or nil
		local open = {}
		for i = 0, maze.size * maze.size - 1 do
			if mine[i] then open[#open + 1] = i end
		end
		local choice = open[rng(#open)]
		if fleeing then
			-- of a few places, the one furthest from her compared with how far it is for the bot
			local best = -math.huge
			for _ = 1, 12 do
				local i = open[rng(#open)]
				local score = hers[i] - mine[i]
				if score > best then choice, best = i, score end
			end
		end
		return { x = choice % maze.size + 0.5, z = math.floor(choice / maze.size) + 0.5 }
	end

	-- Returns where the bot is after dt seconds. Does not change `bot` itself except its plans.
	function Bot.step(maze, bot, her, rng, dt)
		local danger = her.state ~= "asleep" and Space.dist(bot, her) <= Bot.SIGHT and Space.sees(maze, bot, her)
		if (danger and not bot.fleeing) or not bot.goal or Space.dist(bot, bot.goal) < 0.3 then
			bot.goal = pick_goal(maze, bot, her, rng, danger)
			bot.fleeing = danger
		end
		local body = { x = bot.x, z = bot.z, dx = bot.lx, dz = bot.lz }
		Space.walk(maze, body, bot.goal, Bot.SPEED * dt)
		return { x = body.x, z = body.z, lx = body.dx, lz = body.dz }
	end

	return Bot
end
