local root = UNCHIE_ROOT or "./"
local Config = dofile(root .. "mods/unchie_core/src/config.lua")
local Match = dofile(root .. "mods/unchie_core/src/match.lua")
local Roster = dofile(root .. "mods/unchie_core/src/roster.lua")

local registry = {
	has = function(_, name) return name == "test_game" end,
	count = function() return 1 end,
}

local Seed = {
	normalize = function(value) return value end,
	derive = function() return 1 end,
}

local function make_match(config)
	local events = { emitted = {} }
	function events:emit(name, payload)
		self.emitted[#self.emitted + 1] = { name = name, payload = payload }
	end

	local match = Match.new({
		registry = registry,
		events = events,
		rng = function() return 1 end,
		deps = {
			Roster = Roster,
			Playlist = { new = function() return { peek = function() return nil end } end },
			Config = config or Config,
			Seed = Seed,
		},
	})
	return match, events
end

describe("configuration hardening", function()
	it("rejects non-table configuration instead of throwing", function()
		local cfg, err = Config.normalize(false, registry, Seed)
		expect_equal(cfg, nil)
		expect_equal(err, "invalid_config")
	end)

	it("rejects infinite countdown durations", function()
		local cfg, err = Config.normalize({ countdown_s = math.huge }, registry, Seed)
		expect_equal(cfg, nil)
		expect_equal(err, "invalid_countdown_s")
	end)

	it("rejects NaN intermission durations", function()
		local cfg, err = Config.normalize({ intermission_s = 0 / 0 }, registry, Seed)
		expect_equal(cfg, nil)
		expect_equal(err, "invalid_intermission_s")
	end)
end)

describe("match state isolation", function()
	it("copies caller configuration and its playlist on configure", function()
		local match = make_match()
		local raw = { mode = "playlist", playlist = { "test_game" } }
		expect_true(match:configure(raw))

		raw.mode = "random"
		raw.playlist[1] = "changed"
		expect_equal(match.raw_config.mode, "playlist")
		expect_equal(match.raw_config.playlist[1], "test_game")
	end)

	it("returns detached round results from status", function()
		local match = make_match()
		match.cfg = { mode = "random" }
		match.results = {
			{ round = 1, game = "test_game", eliminated = { "bot:1" }, survivors = { "player" } },
		}

		local snapshot = match:status()
		snapshot.results[1].survivors[1] = "tampered"
		snapshot.results[1].eliminated[1] = "tampered"

		expect_equal(match.results[1].survivors[1], "player")
		expect_equal(match.results[1].eliminated[1], "bot:1")
	end)
end)
