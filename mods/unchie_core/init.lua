-- Thin Luanti wrapper around the pure core in src/. Publishes the public API as `unchie.*`.
-- No game logic belongs in this file.

local modpath = core.get_modpath("unchie_core")

local build = dofile(modpath .. "/src/api.lua")
local api = build(function(name)
	return dofile(modpath .. "/src/" .. name .. ".lua")
end)

local session = api.create()

unchie = unchie or {}
unchie.core = api
unchie.registry = session.registry
unchie.events = session.events
unchie.match = session.match

-- Minigame mods call this. See docs/MINIGAME_CONTRACT.md.
function unchie.register_minigame(def)
	session.registry:register(def)
end
