local H = dofile(UNCHIE_ROOT .. "tests/support/harness.lua")
local F = dofile(UNCHIE_ROOT .. "tests/fixtures/games.lua")
local E = dofile(UNCHIE_ROOT .. "tests/support/fake_engine.lua")

-- A fake game whose result is decided by the arguments of out().
local function game(name, result)
	local def = F.everyone_survives(name)
	def.create = function()
		return {
			on_tick = function() end,
			is_finished = function() return true end,
			get_result = function() return result end,
		}
	end
	return def
end

local function out(eliminated, ranking)
	return { eliminated = eliminated, ranking = ranking }
end

local function session(games, humans, bots)
	local s = H.new_session({ games = games })
	for _, id in ipairs(humans) do s.match:join(id) end
	local names = {}
	for i, g in ipairs(games) do names[i] = g.name end
	assert(s.match:configure(H.fast({ mode = "playlist", playlist = names, bot_count = bots or 0 })))
	return s
end

local function play(s)
	assert(s.match:start())
	H.run_to_finish(s)
end

local function board(s)
	local lines = {}
	for i, e in ipairs(s.leaderboard:match_board()) do
		lines[i] = e.rank .. " " .. e.id .. " " .. e.points
	end
	return lines
end

local FOUR = { "ann", "bo", "cy", "di" }

describe("Scoring (points per mini-game)", function()
	it("gives 3, 2 and 1 in the order the minigame ranks them", function()
		local s = session({ game("t:a", out({ "bo", "cy", "di" }, { "di", "bo", "cy" })) }, FOUR)
		play(s)
		expect_equal(board(s), { "1 ann 3", "2 di 2", "3 bo 1" })
	end)

	it("gives every co-winner full points and skips the places they use", function()
		local s = session({ game("t:a", out({ "cy", "di" }, { "cy", "di" })) }, FOUR)
		play(s)
		expect_equal(board(s), { "1 ann 3", "1 bo 3", "3 cy 1" })
	end)

	it("scores a lone elimination without a ranking", function()
		local s = session({ game("t:a", out({ "cy" })) }, { "ann", "bo", "cy" })
		play(s)
		expect_equal(board(s), { "1 ann 3", "1 bo 3", "3 cy 1" })
	end)

	it("never guesses places when the minigame ranks nobody", function()
		local s = session({ game("t:a", out({ "cy", "di" })) }, FOUR)
		play(s)
		expect_equal(board(s), { "1 ann 3", "1 bo 3" })
	end)

	it("ignores ranked ids that were not eliminated, and repeats", function()
		local s = session({ game("t:a", out({ "bo", "cy", "di" }, { "ann", "zed", "cy", "cy", "bo", "di" })) }, FOUR)
		play(s)
		expect_equal(board(s), { "1 ann 3", "2 cy 2", "3 bo 1" })
	end)

	it("gives nobody 1st place when nobody survives", function()
		local s = session({ game("t:a", out({ "ann", "bo" }, { "bo", "ann" })) }, { "ann", "bo" })
		play(s)
		expect_equal(board(s), { "1 bo 2", "2 ann 1" })
	end)

	it("adds points up over the mini-games of a match", function()
		local s = session({ game("t:a", out({})), game("t:b", out({ "di" })) }, FOUR)
		play(s)
		expect_equal(board(s), { "1 ann 6", "1 bo 6", "1 cy 6", "4 di 3" })
	end)

	it("awards nothing when no round was played", function()
		local g = game("t:big", out({}))
		g.min_players = 5
		local s = session({ g }, { "ann" })
		play(s)
		expect_equal(board(s), {})
		expect_equal(s.leaderboard:top(), {})
	end)
end)

describe("Leaderboards", function()
	it("adds up across matches, shows only the newest match, and leaves bots off the global board", function()
		local s = session({ game("t:a", out({})) }, { "ann" }, 1)
		play(s)
		expect_equal(#s.leaderboard:match_board(), 2)
		s.match:reset()
		play(s)
		expect_equal(board(s), { "1 ann 3", "1 " .. s.leaderboard:match_board()[2].id .. " 3" })
		expect_equal(s.leaderboard:top(), { { id = "ann", points = 6, wins = 2, rank = 1 } })
	end)

	it("shares a rank between equal totals", function()
		local s = session({ game("t:a", out({})) }, { "bo", "ann" })
		play(s)
		local top = s.leaderboard:top()
		expect_equal({ top[1].id, top[1].rank, top[2].id, top[2].rank }, { "ann", 1, "bo", 1 })
	end)

	it("keeps points of finished mini-games when the match is reset", function()
		local s = session({ game("t:a", out({})), game("t:b", out({})) }, { "ann" })
		assert(s.match:start())
		for _ = 1, 200 do
			s.match:tick(0.1)
			if #s.leaderboard:top() > 0 then break end
		end
		s.match:reset()
		expect_equal(s.leaderboard:top(), { { id = "ann", points = 3, wins = 1, rank = 1 } })
	end)

	it("keeps the global board across a server restart, readable with /unchie leaderboard", function()
		local mods, stored = { "unchie_core", "unchie_platform" }, {}
		local R = E.boot(mods, nil, stored)
		R.unchie.register_minigame(game("t:a", out({})))
		R.join("ann")
		assert(R.unchie.match:configure(H.fast({ mode = "playlist", playlist = { "t:a" } })))
		assert(R.unchie.match:start())
		for _ = 1, 5 do R.step(0.1) end
		R.restore()

		local R2 = E.boot(mods, nil, stored)
		local ok, text = R2.run("ann", "leaderboard")
		R2.restore()
		expect_true(ok)
		expect_true(text:find("All time:\n1. ann - 3 pts", 1, true), text)
	end)

	it("does not overwrite saved data it cannot read", function()
		local stored = { leaderboard = "not a table {" }
		local R = E.boot({ "unchie_core" }, nil, stored)
		R.unchie.events:emit("leaderboard_changed", {})
		R.restore()
		expect_equal(stored.leaderboard, "not a table {")
	end)
end)
