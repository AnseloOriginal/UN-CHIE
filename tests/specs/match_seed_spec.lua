-- Match seeds: how a server, a tournament, a game and a round each get a repeatable seed.
-- Drives everything through the public API (configure/start/tick/status/events), exactly like the
-- Luanti glue, and observes what minigames receive in `ctx`.

local H = dofile(UNCHIE_ROOT .. "tests/support/harness.lua")
local F = dofile(UNCHIE_ROOT .. "tests/fixtures/games.lua")
local C = dofile(UNCHIE_ROOT .. "tests/fixtures/chunks.lua")

-- Plays `rounds` rounds of the recording game and returns the session and what each round received.
local function play(opts, raw, rounds)
	local sink = {}
	local s = H.new_session({
		games = { F.records_seeds("fixture:rec", sink) }, seed = opts.harness_seed, server_seed = opts.server_seed,
	})
	s.match:join("alice")
	local cfg = { mode = "random", rounds = rounds or 1 }
	for k, v in pairs(raw or {}) do cfg[k] = v end
	expect_true(s.match:configure(H.fast(cfg)))
	expect_true(s.match:start())
	H.run_to_finish(s)
	return s, sink
end

describe("A configured seed decides the maps of the whole match", function()
	it("the match reports the seed it was configured with", function()
		local s = play({}, { seed = 4242 })
		expect_equal(s.match:status().seed, 4242)
		expect_equal(s.events_named("match_started")[1].seed, 4242)
	end)

	it("playing again with the same seed gives every round the same seeds", function()
		local _, a = play({}, { seed = 99 }, 3)
		local _, b = play({ harness_seed = 12345 }, { seed = 99 }, 3)
		expect_equal(#a, 3)
		for i = 1, 3 do
			expect_equal(a[i].seed, b[i].seed, "round " .. i)
			expect_equal(a[i].seeds.game, b[i].seeds.game)
			expect_equal(a[i].seeds.match, 99)
		end
	end)

	it("a different seed gives different round seeds", function()
		local _, a = play({}, { seed = 1 })
		local _, b = play({}, { seed = 2 })
		expect_true(a[1].seed ~= b[1].seed)
	end)

	it("seed text and the same number typed as text mean the same match", function()
		local _, a = play({}, { seed = "777" })
		local _, b = play({}, { seed = 777 })
		expect_equal(a[1].seed, b[1].seed)
	end)

	it("a typed word works as a seed and is reproducible", function()
		local _, a = play({}, { seed = "squid" })
		local _, b = play({}, { seed = "squid" })
		expect_equal(a[1].seed, b[1].seed)
	end)

	it("a blank seed means 'pick one for me'", function()
		local s = play({}, { seed = "" })
		expect_true(type(s.match:status().seed) == "number")
	end)

	it("an invalid seed is refused when configuring", function()
		local s = H.new_session({ games = { F.slow("fixture:a") } })
		local ok, err = s.match:configure({ seed = 1.5 })
		expect_equal(ok, nil)
		expect_equal(err, "invalid_seed")
		ok, err = s.match:configure({ seed = string.rep("x", 100) })
		expect_equal(err, "invalid_seed")
	end)

	it("the configured seed is visible in the lobby's configuration before the match starts", function()
		local s = H.new_session({ games = { F.slow("fixture:a") } })
		expect_true(s.match:configure({ seed = "abc" }))
		expect_true(s.match:get_config().seed ~= nil)
		expect_equal(s.match:status().seed, nil)
	end)
end)

describe("Scopes inside a match", function()
	it("the game seed is the same each time the game is played; the round seed is not", function()
		local _, got = play({}, { seed = 5 }, 3)
		expect_equal(got[1].seeds.game, got[2].seeds.game)
		expect_equal(got[2].seeds.game, got[3].seeds.game)
		expect_true(got[1].seed ~= got[2].seed)
		expect_true(got[2].seed ~= got[3].seed)
		expect_equal(got[1].seed, got[1].seeds.round)
	end)

	it("different games in the same match get different game seeds", function()
		local sink = {}
		local s = H.new_session({ games = { F.records_seeds("fixture:one", sink), F.records_seeds("fixture:two", sink) } })
		s.match:join("alice")
		expect_true(s.match:configure(H.fast({ mode = "playlist", playlist = { "fixture:one", "fixture:two" }, seed = 8 })))
		expect_true(s.match:start())
		H.run_to_finish(s)
		expect_equal(#sink, 2)
		expect_true(sink[1].seeds.game ~= sink[2].seeds.game)
	end)

	it("the round_started event carries the same seeds the minigame received", function()
		local s, got = play({}, { seed = 3 })
		local ev = s.events_named("round_started")[1]
		expect_equal(ev.seed, got[1].seed)
		expect_equal(ev.seeds.game, got[1].seeds.game)
		expect_equal(ev.seeds.match, 3)
	end)

	it("minigame logic receives the worldgen helpers", function()
		local _, got = play({}, { seed = 3 })
		expect_true(got[1].has_worldgen)
	end)
end)

describe("When no seed is configured", function()
	it("the match picks a seed, reports it, and typing it back replays the same maps", function()
		local s, first = play({ harness_seed = 7 }, nil, 2)
		local picked = s.match:status().seed
		expect_true(type(picked) == "number")
		expect_equal(s.events_named("match_started")[1].seed, picked)

		local _, replay = play({ harness_seed = 999 }, { seed = picked }, 2)
		expect_equal(replay[1].seed, first[1].seed)
		expect_equal(replay[2].seed, first[2].seed)
	end)

	it("every match gets its own fresh seed, and reset clears the old one", function()
		local sink = {}
		local s = H.new_session({ games = { F.records_seeds("fixture:rec", sink) } })
		s.match:join("alice")
		expect_true(s.match:configure(H.fast({ mode = "random", rounds = 1 })))
		expect_true(s.match:start())
		local first = s.match:status().seed
		H.run_to_finish(s)
		s.match:reset()
		expect_equal(s.match:status().seed, nil)
		expect_true(s.match:start())
		expect_true(s.match:status().seed ~= first)
	end)
end)

describe("A server seed makes the whole history of matches reproducible", function()
	it("two servers with the same server seed produce the same sequence of match seeds", function()
		local function two_matches(server_seed)
			local sink = {}
			local s = H.new_session({ games = { F.records_seeds("fixture:rec", sink) }, server_seed = server_seed })
			s.match:join("alice")
			local seeds = {}
			for i = 1, 2 do
				expect_true(s.match:configure(H.fast({ mode = "random", rounds = 1 })))
				expect_true(s.match:start())
				seeds[i] = s.match:status().seed
				H.run_to_finish(s)
				s.match:reset()
			end
			return seeds, sink
		end
		local a, sink_a = two_matches("my server")
		local b = two_matches("my server")
		local c = two_matches("another server")
		expect_equal(a, b)
		expect_true(a[1] ~= a[2], "second match must differ from the first")
		expect_true(a[1] ~= c[1])
		expect_true(sink_a[1].seeds.server ~= nil)
	end)

	it("a configured match seed beats the server seed", function()
		local s = play({ server_seed = "server" }, { seed = 31337 })
		expect_equal(s.match:status().seed, 31337)
	end)

	it("an invalid server seed is refused at start-up", function()
		expect_error(function() H.new_session({ server_seed = 1.5 }) end, "invalid server seed")
	end)

	it("without a server seed, minigames see no server seed", function()
		local _, got = play({}, nil)
		expect_equal(got[1].seeds.server, nil)
	end)
end)

describe("End to end: a minigame builds the same map from the same seed", function()
	local rules = { cols = 6, rows = 6, no_adjacent_repeat = true }

	local function maps(seed, scope, rounds)
		local sink = {}
		local s = H.new_session({ games = { F.generates_layout("fixture:maps", sink, rules, scope) }, seed = 1 })
		C.register_basic(s.chunks)
		s.match:join("alice")
		expect_true(s.match:configure(H.fast({ mode = "random", rounds = rounds or 1, seed = seed })))
		expect_true(s.match:start())
		H.run_to_finish(s)
		return sink
	end

	it("same match seed, same map in every round it is replayed", function()
		local a, b = maps("final", "round", 2), maps("final", "round", 2)
		expect_equal(a, b)
		expect_true(a[1] ~= a[2], "different rounds should get different maps by default")
	end)

	it("a game that uses its game seed gets the same map every round of the match", function()
		local m = maps("final", "game", 3)
		expect_equal(m[1], m[2])
		expect_equal(m[2], m[3])
	end)

	it("a different match seed gives a different map", function()
		expect_true(maps("one", "match")[1] ~= maps("two", "match")[1])
	end)

	it("the map does not depend on the session's own random numbers", function()
		local function with_harness_seed(hs)
			local sink = {}
			local s = H.new_session({ games = { F.generates_layout("fixture:maps", sink, rules) }, seed = hs })
			C.register_basic(s.chunks)
			s.match:join("alice")
			expect_true(s.match:configure(H.fast({ mode = "random", rounds = 1, seed = "same" })))
			expect_true(s.match:start())
			H.run_to_finish(s)
			return sink[1]
		end
		expect_equal(with_harness_seed(1), with_harness_seed(50))
	end)
end)
