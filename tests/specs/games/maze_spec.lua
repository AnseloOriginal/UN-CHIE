-- Behaviour in docs/minigames/maze.md, through the game's public definition.

local H = dofile(UNCHIE_ROOT .. "tests/support/harness.lua")
local def = dofile(UNCHIE_ROOT .. "mods/unchie_game_maze/logic.lua")
local core = H.load_core()

local function new(participants, seed)
	return def.create({ participants = participants, seed = seed or 7, rng = H.seeded_rng(seed or 7),
		worldgen = { Rng = core.Rng } })
end

local function run(game, seconds)
	for _ = 1, math.floor(seconds * 10 + 0.5) do game:on_tick(0.1) end
end

local function person(game, id)
	for _, a in ipairs(game:view().actors) do
		if a.id == id then return a end
	end
end

local function walkable(maze, x, z)
	return not maze.wall[math.floor(z) * maze.size + math.floor(x)]
end

-- Two places she can see from where she sleeps: `near` tiles one way, `far` tiles another.
local function two_sightlines(near, far)
	for seed = 1, 500 do
		local game = new({ "a", "b" }, seed)
		local her = game:view().cricket
		local found = {}
		local dirs = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
		for _, want in ipairs({ near, far }) do
			for _, d in ipairs(dirs) do
				local clear = not (found[1] and found[1].d == d)
				for i = 1, want do clear = clear and walkable(game.maze, her.x + d[1] * i, her.z + d[2] * i) end
				if clear then
					found[#found + 1] = { d = d, x = her.x + d[1] * want, z = her.z + d[2] * want }
					break
				end
			end
		end
		if #found == 2 then return game, found[1], found[2] end
	end
	error("no suitable seed")
end

describe("Cricket's Maze", function()
	it("every maze is fully connected, walled in, and has lanterns", function()
		for seed = 1, 100 do
			local maze = new({ "a" }, seed).maze
			local floors, start = 0, nil
			for i = 0, maze.size * maze.size - 1 do
				if not maze.wall[i] then floors, start = floors + 1, start or i end
			end
			local seen, queue, head = { [start] = true }, { start }, 1
			while queue[head] do
				for _, step in ipairs({ 1, -1, maze.size, -maze.size }) do
					local j = queue[head] + step
					if not maze.wall[j] and not seen[j] then seen[j] = true; queue[#queue + 1] = j end
				end
				head = head + 1
			end
			expect_equal(#queue, floors, "seed " .. seed)
			for i = 0, maze.size - 1 do
				expect_true(maze.wall[i] and maze.wall[i * maze.size], "open edge, seed " .. seed)
			end
			expect_equal(#maze.lanterns, 12, "lanterns, seed " .. seed)
		end
	end)

	it("the same seed builds the same maze", function()
		expect_equal(new({ "a" }, 3).maze.wall, new({ "a" }, 3).maze.wall)
	end)

	it("she sleeps through the head start, even with someone beside her", function()
		local game = new({ "a" })
		local her = game:view().cricket
		game:on_action("a", "move", { x = her.x, z = her.z })
		run(game, 1.9)
		expect_true(person(game, "a").alive)
		run(game, 0.3)
		expect_true(not person(game, "a").alive)
		expect_equal(game:get_result().eliminated, { "a" })
	end)

	it("a player she never reaches survives, and the round ends at three minutes", function()
		-- the player keeps moving to wherever she is not
		local game = new({ "a" })
		local corners = { { 3.5, 3.5 }, { 38.5, 38.5 }, { 3.5, 38.5 }, { 38.5, 3.5 } }
		for _ = 1, 1800 do
			local her, best, far = game:view().cricket, nil, -1
			for _, c in ipairs(corners) do
				local d = (c[1] - her.x) ^ 2 + (c[2] - her.z) ^ 2
				if d > far then best, far = c, d end
			end
			game:on_action("a", "move", { x = best[1], z = best[2], lx = 0, lz = 0 })
			game:on_tick(0.1)
		end
		expect_true(game:is_finished())
		expect_equal(game:get_result().eliminated, {})
	end)

	it("she takes the one who is looking at her over one who is closer", function()
		local game, near, far = two_sightlines(3, 4)
		local her = game:view().cricket
		game:on_action("a", "move", { x = near.x, z = near.z, lx = near.d[1], lz = near.d[2] }) -- looks away
		game:on_action("b", "move", { x = far.x, z = far.z, lx = her.x - far.x, lz = her.z - far.z })
		run(game, 3.5)
		expect_equal(game:get_result().eliminated[1], "b")
	end)

	it("looking at her makes her faster than a walking player", function()
		local game, near = two_sightlines(4, 4)
		local her = game:view().cricket
		game:on_action("a", "move", { x = near.x, z = near.z, lx = her.x - near.x, lz = her.z - near.z })
		run(game, 2.3)
		expect_equal(game:view().cricket.state, "enraged")
	end)

	it("walls block positions, so a player cannot report being inside one", function()
		local game = new({ "a" })
		local before = person(game, "a")
		game:on_action("a", "move", { x = 0.5, z = 0.5 })
		expect_equal(person(game, "a").x, before.x)
	end)

	it("whoever is eaten last ranks highest", function()
		local game = new({ "a", "b" })
		local function feed(id)
			local her = game:view().cricket
			game:on_action(id, "move", { x = her.x, z = her.z })
		end
		run(game, 2); feed("a"); run(game, 0.2); feed("a"); run(game, 0.2)
		run(game, 4); feed("b"); run(game, 0.2)
		expect_equal(game:get_result().ranking, { "b", "a" })
	end)

	it("bots move on their own", function()
		local game = def.create({ participants = { "bot:1" }, seed = 4, rng = H.seeded_rng(4),
			worldgen = { Rng = core.Rng } })
		local start = person(game, "bot:1")
		for _ = 1, 20 do
			local intent = game:bot_intent("bot:1", 0.1)
			game:on_action("bot:1", intent.action, intent.data)
			game:on_tick(0.1)
		end
		local now = person(game, "bot:1")
		expect_true((now.x - start.x) ^ 2 + (now.z - start.z) ^ 2 > 4)
	end)
end)
