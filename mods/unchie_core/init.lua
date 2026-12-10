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

unchie = unchie or {}
unchie.core = api
unchie.registry = session.registry
unchie.events = session.events
unchie.match = session.match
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
