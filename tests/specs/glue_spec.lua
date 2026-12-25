-- Boots the real Luanti mods against a FAKE engine to check the wiring and permissions:
-- who may run which command, and that engine callbacks reach the core.
-- This does not replace trying the game in Luanti; it catches broken wiring early.

local H = dofile(UNCHIE_ROOT .. "tests/support/harness.lua")
local F = dofile(UNCHIE_ROOT .. "tests/fixtures/games.lua")
local E = dofile(UNCHIE_ROOT .. "tests/support/fake_engine.lua")

local MODS = {
    "unchie_core",
    "unchie_platform",
    "unchie_bots",
    "player_api",
    "unchie_player",
    "unchie_lobby"
}

local function boot(settings)
    return E.boot(MODS,settings)
end

describe("Luanti glue (against a fake engine)", function()
	it("all mods load and publish the public API", function()
		local R = boot()
		local u = R.unchie
		R.restore()
		expect_true(u.registry and u.match and u.events and u.register_minigame and u.bots and u.lobby)
	end)

	it("a joining player becomes a participant in the lobby", function()
		local R = boot()
		R.join("alice")
		local n = #R.unchie.match:status().participants
		R.restore()
		expect_equal(n, 1)
	end)

	it("players without game_edit cannot start or reset a match", function()
		local R = boot()
		R.join("alice")
		local ok1 = R.run("alice", "start")
		local ok2 = R.run("alice", "reset")
		R.restore()
		expect_equal(ok1, false)
		expect_equal(ok2, false)
	end)

	it("players with game_edit can start a match once a game exists", function()
		local R = boot()
		R.privs.admin = { game_edit = true }
		R.unchie.register_minigame(F.slow("fixture:g"))
		R.join("admin")
		local ok = R.run("admin", "start")
		local state = R.unchie.match:status().state
		R.restore()
		expect_true(ok)
		expect_equal(state, "countdown")
	end)

	it("the engine's game loop drives the match forward", function()
		local R = boot()
		R.privs.admin = { game_edit = true }
		R.unchie.register_minigame(F.slow("fixture:g"))
		R.join("admin")
		R.unchie.match:configure({ countdown_s = 1, mode = "random", rounds = 1 })
		R.run("admin", "start")
		for _ = 1, 20 do for _, fn in ipairs(R.steps) do fn(0.1) end end
		local state = R.unchie.match:status().state
		R.restore()
		expect_equal(state, "playing")
	end)

	it("the setup form is only shown to game_edit players, and saves what they submit", function()
		local R = boot()
		R.privs.admin = { game_edit = true }
		R.unchie.register_minigame(F.slow("fixture:g"))
		R.join("admin"); R.join("alice")
		local denied = R.run("alice", "setup")
		R.run("admin", "setup")
		-- a non-privileged player forging a form submission must not change the setup
		for _, fn in ipairs(R.fields) do fn(R.player("alice"), "unchie_lobby:setup", { save = "1", mode = "playlist", bot_count = "9", ["game:fixture:g"] = "true" }) end
		local untouched = R.unchie.match:get_config().mode
		for _, fn in ipairs(R.fields) do fn(R.player("admin"), "unchie_lobby:setup", { save = "1", mode = "playlist", bot_count = "9", ["game:fixture:g"] = "true" }) end
		local cfg = R.unchie.match:get_config()
		local forms = #R.forms
		R.restore()
		expect_equal(denied, false)
		expect_equal(forms, 1)
		expect_equal(untouched, "random")
		expect_equal(cfg.mode, "playlist")
		expect_equal(cfg.bot_count, 9)
	end)

	it("chunk mods can register chunks and minigames can generate maps through the public API", function()
		local R = boot()
		local C = dofile(H.root .. "tests/fixtures/chunks.lua")
		R.unchie.register_chunk(C.open("fixture:open", 1))
		R.unchie.register_chunk(C.free("fixture:free", 1))
		local layout = R.unchie.worldgen.generate({ cols = 3, rows = 3 }, "glue")
		local cells = layout and #layout.cells
		local has_chunks = R.unchie.chunks:count()
		R.restore()
		expect_equal(has_chunks, 2)
		expect_equal(cells, 9)
	end)

	it("the unchie_seed engine setting becomes the server seed, so matches are reproducible", function()
		local function first_match_seed(settings)
			local R = boot(settings)
			R.privs.admin = { game_edit = true }
			R.unchie.register_minigame(F.slow("fixture:g"))
			R.join("admin")
			R.run("admin", "start")
			local seed = R.unchie.match:status().seed
			R.restore()
			return seed
		end
		local a = first_match_seed({ unchie_seed = "my world" })
		local b = first_match_seed({ unchie_seed = "my world" })
		local c = first_match_seed({ unchie_seed = "other world" })
		expect_true(a ~= nil)
		expect_equal(a, b)
		expect_true(a ~= c)
	end)

	it("a blank unchie_seed setting is the same as not setting it", function()
		local R = boot({ unchie_seed = "" })
		R.privs.admin = { game_edit = true }
		R.unchie.register_minigame(F.slow("fixture:g"))
		R.join("admin")
		local started = R.run("admin", "start")
		R.restore()
		expect_true(started)
	end)
end)

describe("Cricket's Maze glue (against a fake engine)", function()
	it("builds the maze, spawns her and the bots, darkens the sky, and cleans up on reset", function()
		local mods = {}
		for i, m in ipairs(MODS) do mods[i] = m end
		mods[#mods + 1] = "unchie_game_maze"
		local R = E.boot(mods)
		local ok, err = pcall(function()
			local p = R.join("admin")
			R.unchie.match:configure({ countdown_s = 0, mode = "playlist",
				playlist = { "unchie_game_maze:maze" }, bot_count = 2 })
			expect_true(R.unchie.match:start())
			for _ = 1, 120 do R.step(0.1) end
			local her
			for _, obj in ipairs(R.entities) do
				if obj.name == "unchie_game_maze:cricket" then her = obj end
			end
			expect_true(her and not her.removed, "she is in the world")
			expect_true(R.unchie.bots.get("bot:1") or R.unchie.match:status().state ~= "playing")
			expect_equal(p.day_night, 0)
			R.unchie.match:reset()
			expect_true(her.removed)
			expect_equal(p.day_night, nil)
			expect_equal(p.attached, nil)
		end)
		R.restore()
		if not ok then error(err, 0) end
	end)
end)
