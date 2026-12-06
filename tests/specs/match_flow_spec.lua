local H = dofile(UNCHIE_ROOT .. "tests/support/harness.lua")
local F = dofile(UNCHIE_ROOT .. "tests/fixtures/games.lua")

local function played_games(session)
	local out = {}
	for _, e in ipairs(session.events_named("round_started")) do out[#out + 1] = e.game end
	return out
end

describe("A full match in playlist mode", function()
	local function setup()
		local s = H.new_session({ games = {
			F.eliminate_last("fixture:one"), F.eliminate_last("fixture:two"), F.eliminate_last("fixture:three"),
		} })
		H.join_humans(s, "alice")
		s.match:configure(H.fast({
			mode = "playlist", playlist = { "fixture:three", "fixture:one" }, bot_count = 3,
		}))
		return s
	end

	it("plays exactly the chosen games, in the chosen order", function()
		local s = setup()
		s.match:start()
		H.run_to_finish(s)
		expect_equal(played_games(s), { "fixture:three", "fixture:one" })
	end)

	it("goes lobby -> countdown -> playing -> intermission -> playing -> finished", function()
		local s = setup()
		s.match:start()
		H.run_to_finish(s)
		local states = {}
		for _, e in ipairs(s.events_named("state_changed")) do states[#states + 1] = e.to end
		expect_equal(states, { "countdown", "playing", "intermission", "playing", "finished" })
	end)

	it("fills the match with the requested number of bots", function()
		local s = setup()
		s.match:start()
		local st = s.match:status()
		expect_equal(#st.participants, 4) -- 1 human + 3 bots
		local bots = 0
		for _, p in ipairs(st.participants) do if p.kind == "bot" then bots = bots + 1 end end
		expect_equal(bots, 3)
	end)

	it("eliminates players according to each round's result", function()
		local s = setup()
		s.match:start()
		H.run_to_finish(s)
		local r = s.match:status().results
		expect_equal(#r, 2)
		expect_equal(#r[1].eliminated, 1)
		expect_equal(#r[1].survivors, 3)
		expect_equal(#r[2].survivors, 2)
	end)

	it("ends with the survivors of the last round as winners", function()
		local s = setup()
		s.match:start()
		H.run_to_finish(s)
		local st = s.match:status()
		expect_equal(#st.winners, 2)
		expect_equal(st.human_winners, { "alice" }) -- alice joined first, so is never "last"
	end)

	it("stops early when only one player is left standing", function()
		local s = H.new_session({ games = { F.eliminate_last("fixture:g") } })
		H.join_humans(s, "alice")
		s.match:configure(H.fast({
			mode = "playlist", playlist = { "fixture:g", "fixture:g", "fixture:g", "fixture:g" }, bot_count = 1,
		}))
		s.match:start()
		H.run_to_finish(s)
		expect_equal(#played_games(s), 1)
		expect_equal(s.match:status().winners, { "alice" })
	end)

	it("stops early when no human is left alive", function()
		local s = H.new_session({ games = { F.humans_lose("fixture:ouch"), F.slow("fixture:later") } })
		H.join_humans(s, "alice")
		s.match:configure(H.fast({
			mode = "playlist", playlist = { "fixture:ouch", "fixture:later" }, bot_count = 3,
		}))
		s.match:start()
		H.run_to_finish(s)
		expect_equal(played_games(s), { "fixture:ouch" })
		expect_equal(s.match:status().human_winners, {})
	end)

	it("counts down before the first round and pauses between rounds", function()
		local s = H.new_session({ games = { F.slow("fixture:g") } })
		H.join_humans(s, "alice")
		s.match:configure({ mode = "playlist", playlist = { "fixture:g", "fixture:g" },
			countdown_s = 5, intermission_s = 3 })
		s.match:start()
		expect_equal(s.match:status().state, "countdown")
		H.run_until(s, function(st) return st.state == "playing" end)
		expect_equal(s.match:status().round, 1)
		H.run_until(s, function(st) return st.state == "intermission" end)
		expect_true(s.match:status().time_left > 0)
	end)

	it("a solo player plays the whole playlist instead of winning after round one", function()
		local s = H.new_session({ games = { F.everyone_survives("fixture:g") } })
		H.join_humans(s, "alice")
		s.match:configure(H.fast({ mode = "playlist", playlist = { "fixture:g", "fixture:g", "fixture:g" } }))
		s.match:start()
		H.run_to_finish(s)
		expect_equal(#played_games(s), 3)
		expect_equal(s.match:status().human_winners, { "alice" })
	end)
end)

describe("A match in random mode", function()
	it("plays the requested number of rounds", function()
		local s = H.new_session({ games = { F.everyone_survives("fixture:a"), F.everyone_survives("fixture:b") } })
		H.join_humans(s, "alice", "bob")
		s.match:configure(H.fast({ mode = "random", rounds = 5 }))
		s.match:start()
		H.run_to_finish(s)
		expect_equal(#played_games(s), 5)
	end)

	it("never repeats the same game back to back when there is a choice", function()
		local s = H.new_session({ seed = 7, games = {
			F.everyone_survives("fixture:a"), F.everyone_survives("fixture:b"), F.everyone_survives("fixture:c"),
		} })
		H.join_humans(s, "alice", "bob")
		s.match:configure(H.fast({ mode = "random", rounds = 20 }))
		s.match:start()
		H.run_to_finish(s)
		local g = played_games(s)
		for i = 2, #g do
			expect_true(g[i] ~= g[i - 1], "game repeated at round " .. i)
		end
	end)

	it("only picks from the chosen games when some are chosen", function()
		local s = H.new_session({ games = {
			F.everyone_survives("fixture:a"), F.everyone_survives("fixture:b"), F.everyone_survives("fixture:c"),
		} })
		H.join_humans(s, "alice", "bob")
		s.match:configure(H.fast({ mode = "random", rounds = 10, playlist = { "fixture:a", "fixture:c" } }))
		s.match:start()
		H.run_to_finish(s)
		for _, g in ipairs(played_games(s)) do
			expect_true(g == "fixture:a" or g == "fixture:c", "unexpected game " .. g)
		end
	end)

	it("is reproducible: same seed gives the same sequence of games", function()
		local function run()
			local s = H.new_session({ seed = 99, games = {
				F.everyone_survives("fixture:a"), F.everyone_survives("fixture:b"), F.everyone_survives("fixture:c"),
			} })
			H.join_humans(s, "alice", "bob")
			s.match:configure(H.fast({ mode = "random", rounds = 8 }))
			s.match:start()
			H.run_to_finish(s)
			return played_games(s)
		end
		expect_equal(run(), run())
	end)
end)

describe("Games that do not fit the player count", function()
	it("skips a game that needs more players than are alive, and says why", function()
		local s = H.new_session({ games = { F.needs_players("fixture:big", 10), F.everyone_survives("fixture:ok") } })
		H.join_humans(s, "alice", "bob")
		s.match:configure(H.fast({ mode = "playlist", playlist = { "fixture:big", "fixture:ok" } }))
		s.match:start()
		H.run_to_finish(s)
		expect_equal(played_games(s), { "fixture:ok" })
		local skipped = s.events_named("round_skipped")
		expect_equal(#skipped, 1)
		expect_equal(skipped[1].reason, "too_few_players")
	end)

	it("skips a game that cannot take this many players", function()
		local s = H.new_session({ games = { F.needs_players("fixture:small", 1, 2), F.everyone_survives("fixture:ok") } })
		H.join_humans(s, "alice", "bob", "carol")
		s.match:configure(H.fast({ mode = "playlist", playlist = { "fixture:small", "fixture:ok" } }))
		s.match:start()
		H.run_to_finish(s)
		expect_equal(s.events_named("round_skipped")[1].reason, "too_many_players")
	end)

	it("finishes cleanly if every game had to be skipped", function()
		local s = H.new_session({ games = { F.needs_players("fixture:big", 10) } })
		H.join_humans(s, "alice")
		s.match:configure(H.fast({ mode = "playlist", playlist = { "fixture:big" } }))
		s.match:start()
		H.run_to_finish(s)
		expect_equal(#played_games(s), 0)
	end)
end)
