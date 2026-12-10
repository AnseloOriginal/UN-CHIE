-- Assembles the lobby logic. Takes `load(name)` so it works both in Luanti (dofile) and in the
-- plain-Lua test harness, like unchie_core/src/api.lua.
return function(load)
	local Plan, Walker, Hud = load("plan"), load("walker"), load("hud")
	return {
		Plan = Plan, Walker = Walker, Hud = Hud,
		Lobby = load("lobby")(Plan, Walker),
		Form = load("form"),
	}
end
