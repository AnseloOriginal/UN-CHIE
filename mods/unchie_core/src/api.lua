-- Assembles the core. Takes a `load(name)` function so this file works both inside
-- Luanti (dofile) and in the plain-Lua test harness.

return function(load)
	local api = {
		Events = load("events"),
		Registry = load("registry"),
		Config = load("config"),
		Playlist = load("playlist"),
		Roster = load("roster"),
		Match = load("match"),
		Scoring = load("scoring"),
		Leaderboard = load("leaderboard"),
		-- Seeded, deterministic map generation (docs/WORLDGEN.md).
		Seed = load("seed"),
		Chunks = load("chunks"),
		Ruleset = load("ruleset"),
	}
	api.Rng = load("rng")(api.Seed)
	api.Noise = load("noise")(api.Seed)
	api.LayoutView = load("layout_view")(api.Seed)
	api.Layout = load("layout")(api.Seed, api.Rng, api.Ruleset, api.LayoutView)

	local function default_rng(n)
		return math.random(n)
	end

	-- Builds one independent game session (registry + chunk library + event bus + match).
	-- opts.rng(n) must return an integer in 1..n; inject a seeded one for determinism.
	-- opts.seed is the optional SERVER seed (anything Seed.normalize accepts): when set, every match
	-- seed is derived from it, so a server can replay its whole history of maps.
	function api.create(opts)
		opts = opts or {}
		local server_seed
		if opts.seed ~= nil then
			local s, err = api.Seed.normalize(opts.seed)
			if s == nil then
				error("invalid server seed: " .. tostring(err), 2)
			end
			server_seed = s
		end

		local registry = api.Registry.new()
		local events = api.Events.new()
		local chunks = api.Chunks.new()

		-- What minigame logic gets as `ctx.worldgen`: pure helpers, bound to this session's chunk library.
		local worldgen = {
			Seed = api.Seed,
			Rng = api.Rng,
			Noise = api.Noise,
			generate = function(ruleset, seed)
				return api.Layout.generate(chunks, ruleset, seed)
			end,
		}

		local match = api.Match.new({
			registry = registry,
			events = events,
			rng = opts.rng or default_rng,
			server_seed = server_seed,
			worldgen = worldgen,
			deps = { Roster = api.Roster, Playlist = api.Playlist, Config = api.Config, Seed = api.Seed },
		})
		local leaderboard = api.Leaderboard.new()
		events:on("match_started", function()
			leaderboard:new_match()
		end)
		-- Points are awarded after every mini-game and stand even if the match is reset later.
		events:on("round_ended", function(e)
			local standings = api.Scoring.round(e.survivors, e.eliminated, e.ranking)
			for _, s in ipairs(standings) do
				s.kind = match.roster:kind_of(s.id)
			end
			if leaderboard:record_round(standings) then
				events:emit("leaderboard_changed", {})
			end
			events:emit("round_scored", { round = e.round, standings = standings })
		end)

		return { registry = registry, events = events, match = match, chunks = chunks,
			worldgen = worldgen, leaderboard = leaderboard }
	end

	return api
end
