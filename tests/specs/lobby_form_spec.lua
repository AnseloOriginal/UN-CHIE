local H = dofile(UNCHIE_ROOT .. "tests/support/harness.lua")
local F = dofile(UNCHIE_ROOT .. "tests/fixtures/games.lua")
local Form = dofile(UNCHIE_ROOT .. "mods/unchie_lobby/src/form.lua")

local function session()
	return H.new_session({ games = { F.slow("fixture:a"), F.slow("fixture:b"), F.slow("fixture:c") } })
end

describe("Setup form: what a game_edit user submits becomes a match configuration", function()
	it("ticking two games in playlist mode with 4 bots configures exactly that", function()
		local s = session()
		local raw = assert(Form.parse({
			mode = "playlist", bot_count = "4",
			["game:fixture:a"] = "true", ["game:fixture:c"] = "true", ["game:fixture:b"] = "false",
		}, s.registry))
		expect_true(s.match:configure(raw))
		local cfg = s.match:get_config()
		expect_equal(cfg.mode, "playlist")
		expect_equal(cfg.playlist, { "fixture:a", "fixture:c" })
		expect_equal(cfg.bot_count, 4)
	end)

	it("random mode with nothing ticked means 'any registered game'", function()
		local s = session()
		local raw = assert(Form.parse({ mode = "random", bot_count = "0", rounds = "4" }, s.registry))
		expect_true(s.match:configure(raw))
		expect_equal(s.match:get_config().rounds, 4)
	end)

	it("text that is not a number is reported instead of silently ignored", function()
		local s = session()
		expect_equal(select(2, Form.parse({ mode = "random", bot_count = "lots" }, s.registry)), "bot_count_not_a_number")
	end)

	it("a playlist with nothing ticked is refused by the core", function()
		local s = session()
		local raw = Form.parse({ mode = "playlist", bot_count = "0" }, s.registry)
		expect_equal(select(2, s.match:configure(raw)), "empty_playlist")
	end)

	it("the form shows every registered game and reflects the current choice", function()
		local s = session()
		local spec = Form.build(s.registry, { mode = "playlist", playlist = { "fixture:b" }, bot_count = 2 })
		expect_true(spec:find("game:fixture:a", 1, true))
		expect_true(spec:find("game:fixture:c", 1, true))
		expect_true(spec:find("game:fixture:b;fixture:b;true", 1, true), "b should be ticked")
		expect_true(spec:find("game:fixture:a;fixture:a;false", 1, true), "a should not be ticked")
	end)

	it("the form still renders when no minigames exist yet", function()
		expect_true(Form.build(H.new_session().registry, {}):find("No minigames registered", 1, true))
	end)
end)
