local H = dofile(UNCHIE_ROOT .. "tests/support/harness.lua")
local F = dofile(UNCHIE_ROOT .. "tests/fixtures/games.lua")
local Hud = dofile(UNCHIE_ROOT .. "mods/unchie_lobby/src/hud.lua")

local titles = { ["fixture:a"] = "Alpha", ["fixture:b"] = "Beta" }
local function title_of(n) return titles[n] end

describe("Lobby overlay text", function()
	it("formats time as m:ss and never shows negative time", function()
		expect_equal(Hud.format_time(7), "0:07")
		expect_equal(Hud.format_time(75), "1:15")
		expect_equal(Hud.format_time(0), "0:00")
		expect_equal(Hud.format_time(-3), "0:00")
	end)

	it("rounds partial seconds up so it never says 0:00 while time remains", function()
		expect_equal(Hud.format_time(0.2), "0:01")
		expect_equal(Hud.format_time(9.01), "0:10")
	end)

	it("during a countdown: next game and time until it starts", function()
		local top, bottom = Hud.lines({ state = "countdown", next_game = "fixture:a", time_left = 8 }, title_of)
		expect_equal(top, "Next: Alpha")
		expect_equal(bottom, "Starts in 0:08")
	end)

	it("in random mode it says the next game is random", function()
		local top = Hud.lines({ state = "intermission", mode = "random", time_left = 3 }, title_of)
		expect_equal(top, "Next: a random game")
	end)

	it("with nothing scheduled it does not invent a countdown", function()
		local top, bottom = Hud.lines({ state = "lobby", mode = "random" }, title_of)
		expect_equal(top, "Next: a random game")
		expect_equal(bottom, "Waiting for the host to start")
		expect_true(not bottom:find("Starts in"))
	end)

	it("a game that is running is named, with the next one if known", function()
		local top, bottom = Hud.lines({ state = "playing", round = 2, game = "fixture:a", next_game = "fixture:b" }, title_of)
		expect_equal(top, "Round 2 in progress: Alpha")
		expect_equal(bottom, "Up next: Beta")
	end)

	it("falls back to the raw name when a game has no title", function()
		local top = Hud.lines({ state = "countdown", next_game = "mystery:g", time_left = 1 }, title_of)
		expect_equal(top, "Next: mystery:g")
	end)

	it("after the match it says so", function()
		local top = Hud.lines({ state = "finished" }, title_of)
		expect_equal(top, "Match over")
	end)
end)

describe("Match status tells the overlay what is next", function()
	local function session(games)
		return H.new_session({ games = games or { F.slow("fixture:a"), F.slow("fixture:b") } })
	end

	it("in playlist mode the first chosen game is next while waiting in the lobby", function()
		local s = session()
		H.join_humans(s, "alice")
		s.match:configure({ mode = "playlist", playlist = { "fixture:b", "fixture:a" }, bot_count = 0 })
		local st = s.match:status()
		expect_equal(st.mode, "playlist")
		expect_equal(st.next_game, "fixture:b")
	end)

	it("the next game advances through the playlist as rounds start", function()
		local s = session()
		H.join_humans(s, "alice")
		s.match:configure(H.fast({ mode = "playlist", playlist = { "fixture:a", "fixture:b" }, bot_count = 0 }))
		s.match:start()
		expect_equal(s.match:status().next_game, "fixture:a")
		H.run_until(s, function(st) return st.state == "playing" end, 30)
		expect_equal(s.match:status().next_game, "fixture:b")
	end)

	it("in random mode the next game is not revealed (and the random stream is untouched)", function()
		local s = session()
		H.join_humans(s, "alice")
		s.match:configure({ mode = "random", rounds = 2, bot_count = 0 })
		s.match:start()
		local st = s.match:status()
		expect_equal(st.mode, "random")
		expect_equal(st.next_game, nil)
	end)

	it("peeking at the status does not change which games get played", function()
		local function run(peek)
			local s = session()
			H.join_humans(s, "alice")
			s.match:configure(H.fast({ mode = "random", rounds = 3, bot_count = 0 }))
			s.match:start()
			local order = {}
			s.events:on("round_started", function(e) order[#order + 1] = e.game end)
			for _ = 1, 4000 do
				if peek then s.match:status() end
				if s.match:status().state == "finished" then break end
				s.match:tick(0.1)
				-- keep the fixture game moving: end each round
				if s.match:status().state == "playing" then s.match:player_action("alice", "finish", {}) end
			end
			return order
		end
		expect_equal(run(true), run(false))
	end)

	it("after a reset the lobby shows the saved setup again", function()
		local s = session()
		H.join_humans(s, "alice")
		s.match:configure(H.fast({ mode = "playlist", playlist = { "fixture:a" }, bot_count = 0 }))
		s.match:start()
		s.match:reset()
		expect_equal(s.match:status().state, "lobby")
		expect_equal(s.match:status().next_game, "fixture:a")   -- from the saved setup, as for any lobby
	end)
end)
