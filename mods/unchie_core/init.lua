-- Thin Luanti wrapper around the pure core in src/. Publishes the public API as `unchie.*`.
-- No game logic belongs in this file.

local modpath = core.get_modpath("unchie_core")

local build = dofile(modpath .. "/src/api.lua")
local api = build(function(name)
	return dofile(modpath .. "/src/" .. name .. ".lua")
end)

-- Optional server seed: set `unchie_seed` in minetest.conf (or the settings menu) to make every match's
-- map seed derive from it. Blank = matches pick their own seeds. See docs/WORLDGEN.md.
local server_seed = core.settings and core.settings:get("unchie_seed")
if server_seed == "" then
	server_seed = nil
end

local session = api.create({ seed = server_seed })

-- The global leaderboard is saved with the world. If the saved text cannot be read, leave it
-- untouched instead of overwriting it with an empty board.
local storage = core.get_mod_storage()
local saved = storage:get_string("leaderboard")
local data = saved ~= "" and core.deserialize(saved) or nil
if saved ~= "" and type(data) ~= "table" then
	core.log("error", "[unchie_core] saved leaderboard is unreadable; new points will not be saved")
else
	session.leaderboard:load(data)
	session.events:on("leaderboard_changed", function()
		storage:set_string("leaderboard", core.serialize(session.leaderboard:export()))
	end)
end

unchie = unchie or {}
unchie.core = api
unchie.registry = session.registry
unchie.events = session.events
unchie.match = session.match
unchie.leaderboard = session.leaderboard
unchie.chunks = session.chunks       -- chunk library (docs/WORLDGEN.md)
unchie.worldgen = session.worldgen   -- pure map-generation helpers: generate, Seed, Rng, Noise

-- Minigame mods call this. See docs/MINIGAME_CONTRACT.md.
function unchie.register_minigame(def)
	session.registry:register(def)
end

-- Chunk mods call this to add a human-designed map chunk. See docs/WORLDGEN.md.
function unchie.register_chunk(def)
	session.chunks:register(def)
end
