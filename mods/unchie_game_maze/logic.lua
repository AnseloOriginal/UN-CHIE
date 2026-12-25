-- Cricket's Maze. Rules: docs/minigames/maze.md. Pure logic.

local here = debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./"
local Maze = dofile(here .. "src/maze.lua")
local Space = dofile(here .. "src/space.lua")
local Cricket = dofile(here .. "src/cricket.lua")(Space)
local Bot = dofile(here .. "src/bot.lua")(Space)

local SURVIVE_S = 180
local HEAD_START_S = 8

local function finite(n)
	return type(n) == "number" and n == n and n > -math.huge and n < math.huge
end

local function create(ctx)
	local stream = ctx.worldgen.Rng.new(ctx.seed)
	local maze = Maze.generate(stream:fork("maze"))

	local cells = {}
	for c = 0, Maze.CELLS * Maze.CELLS - 1 do cells[#cells + 1] = c end
	cells = stream:fork("spawns"):shuffle(cells)

	local actors, order, spawn_distances = {}, {}, {}
	for i, id in ipairs(ctx.participants) do
		local x, z = Maze.cell_centre(cells[i])
		actors[id] = { id = id, x = x, z = z, lx = 0, lz = 1, stare = 0, alive = true, spawn = { x = x, z = z } }
		order[#order + 1] = id
		spawn_distances[#spawn_distances + 1] = Space.distances(maze, x, z)
	end

	-- She starts as far from everyone as she can.
	local lair, furthest
	for c = 0, Maze.CELLS * Maze.CELLS - 1 do
		local x, z = Maze.cell_centre(c)
		local nearest = math.huge
		for _, d in ipairs(spawn_distances) do
			nearest = math.min(nearest, d[math.floor(z) * maze.size + math.floor(x)])
		end
		if not furthest or nearest > furthest then lair, furthest = { x = x, z = z }, nearest end
	end

	local her = Cricket.new(lair.x, lair.z)
	local elapsed, eaten, gone = 0, {}, {}
	local game = { maze = maze }

	local function living()
		local out = {}
		for _, id in ipairs(order) do
			if actors[id].alive then out[#out + 1] = actors[id] end
		end
		return out
	end

	function game:on_action(id, action, data)
		local a = actors[id]
		if action ~= "move" or not a or not a.alive or type(data) ~= "table" then return end
		if not (finite(data.x) and finite(data.z)) or Space.is_wall(maze, data.x, data.z) then return end
		a.x, a.z = data.x, data.z
		if finite(data.lx) and finite(data.lz) then a.lx, a.lz = data.lx, data.lz end
	end

	function game:bot_intent(id, dt)
		local a = actors[id]
		if not a or not a.alive then return nil end
		return { action = "move", data = Bot.step(maze, a, her, ctx.rng, dt) }
	end

	function game:on_tick(dt)
		if self:is_finished() then return end
		-- small steps, so a slow server cannot make her skip past anyone
		local left = math.min(dt, SURVIVE_S - elapsed)
		while left > 0.000001 and #living() > 0 do
			local step = math.min(left, 0.1)
			left, elapsed = left - step, elapsed + step
			local prey = living()
			Cricket.sense(her, maze, prey, step)
			if elapsed > HEAD_START_S then
				local caught = Cricket.act(her, maze, prey, ctx.rng, step)
				if caught then
					caught.alive = false
					eaten[#eaten + 1] = caught.id
				end
			end
		end
	end

	function game:on_player_left(id)
		if actors[id] then actors[id].alive, gone[id] = false, true end
	end

	function game:is_finished()
		return elapsed >= SURVIVE_S - 0.000001 or #living() == 0
	end

	function game:get_result()
		local out, ranking = {}, {}
		for _, id in ipairs(eaten) do out[#out + 1] = id end
		for i = #eaten, 1, -1 do ranking[#ranking + 1] = eaten[i] end -- eaten last ranks highest
		return { eliminated = out, ranking = ranking }
	end

	-- A read-only snapshot for whoever draws the game.
	function game:view()
		local people = {}
		for _, id in ipairs(order) do
			local a = actors[id]
			people[#people + 1] = { id = id, x = a.x, z = a.z, lx = a.lx, lz = a.lz, alive = a.alive,
				left = gone[id] == true }
		end
		return {
			time_left = math.max(0, SURVIVE_S - elapsed),
			cricket = { x = her.x, z = her.z, dx = her.dx, dz = her.dz, state = her.state, angry_at = her.angry_at },
			actors = people,
		}
	end

	return game
end

return {
	name = "unchie_game_maze:maze",
	title = "Cricket's Maze",
	description = "Survive three minutes in a dark maze. Do not look at her.",
	author = "Uzebu Ansel",
	min_players = 1,
	max_players = 16,
	create = create,
}
