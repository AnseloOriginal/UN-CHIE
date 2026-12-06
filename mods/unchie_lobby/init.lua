-- ADAPTER layer for the lobby. Form rendering/parsing lives in src/form.lua (pure, tested);
-- this file only wires it to the engine.

local modpath = core.get_modpath("unchie_lobby")
local Form = dofile(modpath .. "/src/form.lua")
local storage = core.get_mod_storage()

local match = unchie.match
local registry = unchie.registry

unchie.lobby = {}

core.register_node("unchie_lobby:floor", {
	description = "Lobby floor",
	tiles = { "unchie_lobby_floor.png" },
	diggable = false,
	is_ground_content = false,
	groups = { not_in_creative_inventory = 1 },
})

-- ---------------------------------------------------------------- spawn & platform

local DEFAULT_SPAWN = { x = 0, y = 10, z = 0 }
local PLATFORM_RADIUS = 12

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

function unchie.lobby.build_platform(center, done)
	local r = PLATFORM_RADIUS
	local p1 = { x = center.x - r, y = center.y - 2, z = center.z - r }
	local p2 = { x = center.x + r, y = center.y + 2, z = center.z + r }
	core.emerge_area(p1, p2, function(_, _, calls_remaining)
		if calls_remaining > 0 then return end
		local positions = {}
		for x = -r, r do
			for z = -r, r do
				positions[#positions + 1] = { x = center.x + x, y = center.y - 1, z = center.z + z }
			end
		end
		core.bulk_set_node(positions, { name = "unchie_lobby:floor" })
		if done then done() end
	end)
end

function unchie.lobby.send_to_lobby(name)
	local player = core.get_player_by_name(name)
	if player then
		local s = unchie.lobby.get_spawn()
		player:set_pos({ x = s.x, y = s.y + 0.5, z = s.z })
	end
end

core.register_on_joinplayer(function(player)
	local name = player:get_player_name()
	if storage:get_string("platform_built") ~= "1" then
		unchie.lobby.build_platform(unchie.lobby.get_spawn(), function()
			storage:set_string("platform_built", "1")
			unchie.lobby.send_to_lobby(name)
		end)
	else
		unchie.lobby.send_to_lobby(name)
	end
end)

-- Everyone goes back to the lobby when a match is reset or ends; eliminated humans wait there.
unchie.events:on("match_reset", function()
	for _, player in ipairs(core.get_connected_players()) do
		unchie.lobby.send_to_lobby(player:get_player_name())
	end
end)

unchie.events:on("player_eliminated", function(e)
	if e.kind == "human" then
		unchie.lobby.send_to_lobby(e.id)
	end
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
