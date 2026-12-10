-- Test harness. Specs may only drive the game through the PUBLIC API:
--   session.registry, session.events, session.match (join/leave/configure/start/tick/
--   player_action/reset/status) -- exactly what the Luanti glue uses.
-- Do not reach into private fields (anything starting with "_" or internal tables).

local H = {}

local root = UNCHIE_ROOT or "./"
H.root = root

function H.load_core()
	local base = root .. "mods/unchie_core/src/"
	local build = dofile(base .. "api.lua")
	return build(function(name) return dofile(base .. name .. ".lua") end)
end

-- Deterministic rng (linear congruential) so tests are reproducible.
function H.seeded_rng(seed)
	local state = seed or 1
	return function(n)
		state = (state * 1103515245 + 12345) % 2147483648
		return (math.floor(state / 65536) % n) + 1
	end
end

-- opts.games: list of definitions to register; opts.seed: rng seed; opts.server_seed: map seed of the server
-- Returns session + `log` (every event emitted, in order) and `names` (event names only).
function H.new_session(opts)
	opts = opts or {}
	local core = H.load_core()
	local s = core.create({ rng = H.seeded_rng(opts.seed or 1), seed = opts.server_seed })
	for _, def in ipairs(opts.games or {}) do
		s.registry:register(def)
	end
	s.log = {}
	s.events:on("*", function(payload, name)
		s.log[#s.log + 1] = { name = name, payload = payload }
	end)
	function s.events_named(name)
		local out = {}
		for _, e in ipairs(s.log) do
			if e.name == name then out[#out + 1] = e.payload end
		end
		return out
	end
	return s
end

-- Advance simulated time until `predicate(status)` is true. Fails if it takes too long.
function H.run_until(session, predicate, max_seconds, dt)
	dt = dt or 0.1
	max_seconds = max_seconds or 600
	local t = 0
	while t < max_seconds do
		if predicate(session.match:status()) then return t end
		session.match:tick(dt)
		t = t + dt
	end
	if predicate(session.match:status()) then return t end
	error(("condition not reached within %d simulated seconds (state: %s)")
		:format(max_seconds, session.match:status().state))
end

function H.run_to_finish(session, max_seconds)
	return H.run_until(session, function(st) return st.state == "finished" end, max_seconds)
end

function H.join_humans(session, ...)
	for _, id in ipairs({ ... }) do
		session.match:join(id)
	end
end

-- Instant countdown/intermission so specs stay about game logic, not waiting.
function H.fast(raw)
	raw.countdown_s = raw.countdown_s or 0
	raw.intermission_s = raw.intermission_s or 0
	return raw
end

-- ---- filesystem helpers (used by contract/architecture specs) ----
local is_windows = package.config:sub(1, 1) == "\\"

function H.list_dir(path)
	local cmd = is_windows and ('dir /b "' .. path:gsub("/", "\\") .. '" 2>nul')
		or ('ls -1 "' .. path .. '" 2>/dev/null')
	local p = assert(io.popen(cmd))
	local out = {}
	for line in p:lines() do out[#out + 1] = line end
	p:close()
	table.sort(out)
	return out
end

function H.file_exists(path)
	local f = io.open(path, "r")
	if f then f:close() return true end
	return false
end

function H.read_file(path)
	local f = assert(io.open(path, "r"))
	local s = f:read("*a")
	f:close()
	return s
end

-- Real minigame mods are mods/unchie_game_*/ with a pure logic.lua returning the definition.
function H.discover_minigames()
	local defs = {}
	for _, dir in ipairs(H.list_dir(root .. "mods")) do
		if dir:match("^unchie_game_") then
			local path = root .. "mods/" .. dir .. "/logic.lua"
			if H.file_exists(path) then
				defs[#defs + 1] = { mod = dir, def = dofile(path) }
			else
				defs[#defs + 1] = { mod = dir, missing_logic = true }
			end
		end
	end
	return defs
end

return H
