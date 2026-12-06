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
	}

	local function default_rng(n)
		return math.random(n)
	end

	-- Builds one independent game session (registry + event bus + match).
	-- opts.rng(n) must return an integer in 1..n; inject a seeded one for determinism.
	function api.create(opts)
		opts = opts or {}
		local registry = api.Registry.new()
		local events = api.Events.new()
		local match = api.Match.new({
			registry = registry,
			events = events,
			rng = opts.rng or default_rng,
			deps = { Roster = api.Roster, Playlist = api.Playlist, Config = api.Config },
		})
		return { registry = registry, events = events, match = match }
	end

	return api
end
