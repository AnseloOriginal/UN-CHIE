-- ADAPTER layer for the lobby. Decisions live in src/ (pure, tested):
--   plan.lua    where cubicles, walkways, hub, shell and lava are; who gets which cubicle
--   lobby.lua   the rules: no hitting, lava respawn, bot routes
--   hud.lua     the "next game / starts in" text
--   form.lua    the game setup form
-- This file wires them to the engine. See docs/LOBBY.md.

local modpath = core.get_modpath("unchie_lobby")
local api = dofile(modpath .. "/src/api.lua")(function(name)
	return dofile(modpath .. "/src/" .. name .. ".lua")
end)
local Form, Hud = api.Form, api.Hud
local storage = core.get_mod_storage()

local match = unchie.match
local registry = unchie.registry

dofile(modpath .. "/nodes.lua")

unchie.lobby = {}

local function default_rng(n) return math.random(n) end
local lobby = api.Lobby.new({ rng = default_rng })
local World = dofile(modpath .. "/world.lua")

-- ---------------------------------------------------------------- origin & building

local DEFAULT_SPAWN = { x = 0, y = 10, z = 0 }

--- The lobby origin: the main area's centre; players stand with their feet half a node above y-1.
function unchie.lobby.get_spawn()
	local s = storage:get_string("spawn")
	if s ~= "" then
		return core.string_to_pos(s)
	end
	return { x = DEFAULT_SPAWN.x, y = DEFAULT_SPAWN.y, z = DEFAULT_SPAWN.z }
end

function unchie.lobby.set_spawn(pos)
	storage:set_string("spawn", core.pos_to_string(pos))
end

local function origin() return unchie.lobby.get_spawn() end
local world = World.new(lobby.plan, origin)

local function to_rel(p)
	local o = origin()
	return { x = p.x - o.x, y = p.y - o.y, z = p.z - o.z }
end
local function to_abs(r)
	local o = origin()
	return { x = o.x + r.x, y = o.y + r.y, z = o.z + r.z }
end

local built = false          -- rebuilt on every server start: wipes cubicles left in the map
local building = false
local waiting = {}           -- callbacks to run once the lobby exists

local function when_built(fn)
	if built then return fn() end
	waiting[#waiting + 1] = fn
	if building then return end
	building = true
	world.build_all(function()
		built, building = true, false
		-- cubicles of anyone who is already here (e.g. after /unchie lobby_here)
		for id in pairs(lobby.plan.residents) do world.build_cubicle(lobby.plan.residents[id]) end
		local queued = waiting
		waiting = {}
		for _, f in ipairs(queued) do f() end
	end)
end

--- Rebuild the lobby at the (possibly new) origin.
function unchie.lobby.build_platform(_, done)
	built, building = false, false
	when_built(function()
		for _, player in ipairs(core.get_connected_players()) do
			unchie.lobby.send_to_lobby(player:get_player_name())
		end
		if done then done() end
	end)
end

-- ---------------------------------------------------------------- residents (cubicles)

local function enter(id)
	local r, err = lobby:enter(id)
	if r then
		world.build_cubicle(r)
	elseif err == "full" then
		core.log("warning", "[unchie_lobby] no free cubicle for " .. id .. "; using the main area")
	end
	return r
end

local function leave(id)
	local r = lobby:resident(id)
	local released = lobby:leave(id)
	if r and released and built then world.remove_cubicle(r, released) end
end

local function teleport_to_cubicle(player)
	local sp = lobby:respawn_point(player:get_player_name())
	player:set_pos(to_abs({ x = sp.x, y = sp.y + 0.1, z = sp.z }))
	player:set_velocity({ x = 0, y = 0, z = 0 })
	player:set_look_horizontal(sp.yaw)
end

function unchie.lobby.send_to_lobby(name)
	local player = core.get_player_by_name(name)
	if not player then return end
	when_built(function()
		if core.get_player_by_name(name) then
			if not lobby:resident(name) then enter(name) end
			teleport_to_cubicle(player)
		end
	end)
end

core.register_on_joinplayer(function(player)
	unchie.lobby.send_to_lobby(player:get_player_name())
end)

-- The cubicle always disappears with its owner.
core.register_on_leaveplayer(function(player)
	local name = player:get_player_name()
	leave(name)
end)

-- Everyone goes back to the lobby when a match is reset or finishes; eliminated humans wait there.
local function return_players_to_lobby()
	for id in pairs(lobby.plan.residents) do
		if id:match("^bot:") then leave(id) end
	end
	for _, player in ipairs(core.get_connected_players()) do
		unchie.lobby.send_to_lobby(player:get_player_name())
	end
end

unchie.events:on("match_reset", return_players_to_lobby)
unchie.events:on("match_finished", return_players_to_lobby)

unchie.events:on("player_eliminated", function(e)
	if e.kind == "human" then
		unchie.lobby.send_to_lobby(e.id)
	else
		leave(e.id)
	end
end)

-- Bots start the match in their own cubicles and walk out (see the step loop below).
unchie.events:on("match_started", function(e)
	when_built(function()
		for _, id in ipairs(e.participants) do
			if id:match("^bot:") then
				enter(id)
				local sp = lobby:respawn_point(id)
				unchie.bots.spawn(id, to_abs({ x = sp.x, y = sp.y, z = sp.z }))
			end
		end
	end)
end)

-- ---------------------------------------------------------------- rules: no hitting, lava

core.register_on_punchplayer(function(player, hitter)
	local hitter_pos = hitter and to_rel(hitter:get_pos()) or nil
	if not lobby:can_hit(hitter_pos, to_rel(player:get_pos())) then
		return true   -- true = the punch does nothing
	end
end)

local BOT_SPEED = 3
local clock = { lava = 0, bots = 0, hud = 0 }

local function lava_check(dtime)
	clock.lava = clock.lava + dtime
	if clock.lava < 0.2 then return end
	clock.lava = 0
	for _, player in ipairs(core.get_connected_players()) do
		if lobby:touched_lava(to_rel(player:get_pos())) then
			teleport_to_cubicle(player)
		end
	end
end

local function drive_bots(dtime)
	clock.bots = clock.bots + dtime
	if clock.bots < 0.2 then return end
	local dt = clock.bots
	clock.bots = 0
	for id in pairs(lobby.plan.residents) do
		local obj = id:match("^bot:") and unchie.bots.get(id)
		if obj then
			local rel = to_rel(obj:get_pos())
			rel.y = rel.y - 0.9   -- entity position is its centre; the rules think in feet
			if lobby:touched_lava(rel) then
				local sp = lobby:respawn_point(id)
				obj:set_pos(to_abs({ x = sp.x, y = sp.y + 0.9, z = sp.z }))
				obj:set_velocity({ x = 0, y = 0, z = 0 })
			elseif lobby:is_in_lobby(rel) then
				local t = lobby:bot_target(id, rel, dt)
				if t then
					local a = to_abs({ x = t.x, y = 0, z = t.z })
					unchie.bots.walk_toward(id, a.x, a.z, BOT_SPEED)
				else
					unchie.bots.walk_toward(id, nil)
				end
			end
		end
	end
end

-- ---------------------------------------------------------------- screen overlay (next game)

local huds = {}   -- player name -> { top = id, bottom = id, text = "..." }

local function title_of(name)
	local def = registry:get(name)
	return def and def.title or nil
end

local function ensure_hud(player)
	local name = player:get_player_name()
	local h = huds[name]
	if h then return h end
	h = {
		top = player:hud_add({ hud_elem_type = "text", position = { x = 0.5, y = 0 }, offset = { x = 0, y = 28 },
			alignment = { x = 0, y = 0 }, number = 0xFFFFFF, text = "", size = { x = 2, y = 2 }, z_index = 100 }),
		bottom = player:hud_add({ hud_elem_type = "text", position = { x = 0.5, y = 0 }, offset = { x = 0, y = 64 },
			alignment = { x = 0, y = 0 }, number = 0xFFD34D, text = "", size = { x = 1, y = 1 }, z_index = 100 }),
		text = "",
	}
	huds[name] = h
	return h
end

local function update_huds(dtime)
	clock.hud = clock.hud + dtime
	if clock.hud < 0.5 then return end
	clock.hud = 0
	local top, bottom = Hud.lines(match:status(), title_of)
	for _, player in ipairs(core.get_connected_players()) do
		local h = ensure_hud(player)
		local shown = lobby:is_in_lobby(to_rel(player:get_pos()))
		local text = shown and (top .. "\n" .. bottom) or ""
		if text ~= h.text then
			h.text = text
			player:hud_change(h.top, "text", shown and top or "")
			player:hud_change(h.bottom, "text", shown and bottom or "")
		end
	end
end

core.register_on_leaveplayer(function(player) huds[player:get_player_name()] = nil end)

core.register_globalstep(function(dtime)
	if not built then return end
	lava_check(dtime)
	drive_bots(dtime)
	update_huds(dtime)
end)

-- ---------------------------------------------------------------- setup form (game_edit only)

local function show_setup(name)
	local raw = match.raw_config
	core.show_formspec(name, Form.NAME, Form.build(registry, raw))
end

unchie.register_subcommand("setup", {
	description = "Open the game setup form (playlist/random, bots)",
	privs = { game_edit = true },
	func = function(name)
		show_setup(name)
		return true
	end,
})

unchie.register_subcommand("lobby_here", {
	description = "Make your current position the lobby spawn and build a floor there",
	privs = { game_edit = true },
	func = function(name)
		local player = core.get_player_by_name(name)
		if not player then return false, "Player not found." end
		local pos = vector.round(player:get_pos())
		unchie.lobby.set_spawn(pos)
		unchie.lobby.build_platform(pos)
		return true, "Lobby spawn set to " .. core.pos_to_string(pos)
	end,
})

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= Form.NAME then return false end
	local name = player:get_player_name()
	if not unchie.has_edit_priv(name) then return true end
	if not (fields.save or fields.start) then return true end

	local raw, err = Form.parse(fields, registry)
	if not raw then
		core.chat_send_player(name, "Setup not saved: " .. err)
		return true
	end
	local ok, cerr = match:configure(raw)
	if not ok then
		core.chat_send_player(name, "Setup not saved: " .. tostring(cerr))
		return true
	end
	core.chat_send_player(name, "Setup saved.")
	if fields.start then
		local started, serr = match:start()
		if not started then
			core.chat_send_player(name, "Cannot start: " .. tostring(serr))
		end
	end
	return true
end)
