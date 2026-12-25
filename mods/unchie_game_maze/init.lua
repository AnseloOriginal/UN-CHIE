-- ADAPTER: draws Cricket's Maze and reports where players are. All rules are in logic.lua and src/.

local modpath = core.get_modpath("unchie_game_maze")
local def = dofile(modpath .. "/logic.lua")
local World = dofile(modpath .. "/world.lua")
dofile(modpath .. "/nodes.lua")

local game        -- the running round's logic instance
local round       -- what this adapter has put in the world for it
local atan2 = math.atan2 or math.atan

local create = def.create
def.create = function(ctx)
	game = create(ctx)
	game.map_stream = ctx.worldgen.Rng.new(ctx.seed):fork("decoration")
	return game
end
unchie.register_minigame(def)

core.register_entity("unchie_game_maze:cricket", {
	initial_properties = {
		visual = "mesh", mesh = "unchie_maze_cricket.b3d", textures = { "unchie_maze_cricket.png" },
		visual_size = { x = 1.2, y = 1.2 }, glow = 9, -- her eyes show in the dark
		physical = false, pointable = false, static_save = false,
	},
})

local function origin()
	local lobby = unchie.lobby.get_spawn()
	return { x = lobby.x + 300, y = lobby.y, z = lobby.z }
end

-- maze tile units <-> world. `y` is the height of the feet above the floor block's centre.
local function to_world(x, z, y)
	local o = round.origin
	return { x = o.x + x - 0.5, y = o.y + (y or 0.5), z = o.z + z - 0.5 }
end

local function place(obj, pos)
	if obj.move_to then obj:move_to(pos, true) else obj:set_pos(pos) end
end

local function darken(player)
	player:override_day_night_ratio(0)
	player:set_sky({ type = "plain", base_color = "#000000", clouds = false })
	player:hud_set_flags({ minimap = false, minimap_radar = false })
end

local function restore(name)
	local player = core.get_player_by_name(name)
	if not player or not round then return end
	player:set_detach()
	player:set_properties({ visual_size = { x = 1, y = 1 }, pointable = true })
	player:override_day_night_ratio(nil)
	player:set_sky()
	player:hud_set_flags({ minimap = true, minimap_radar = true })
	if round.huds[name] then player:hud_remove(round.huds[name]) end
	round.huds[name] = nil
end

-- An eaten player rides along with her, unseen, until the round is over.
local function spectate(name)
	local player = core.get_player_by_name(name)
	if not player or not round.cricket then return end
	player:set_properties({ visual_size = { x = 0, y = 0 }, pointable = false })
	player:set_attach(round.cricket, "", { x = 0, y = 8, z = 0 }, { x = 0, y = 0, z = 0 })
	core.chat_send_player(name, "Cricket got you. You are watching through her until the round ends.")
end

local function start_world()
	local this = round
	World.build(game.maze, game.map_stream, this.origin, function()
		if round ~= this then return end -- the match ended while the map was loading
		local view = game:view()
		this.cricket = core.add_entity(to_world(view.cricket.x, view.cricket.z, 1.5), "unchie_game_maze:cricket")
		for _, a in ipairs(view.actors) do
			if a.id:match("^bot:") then
				if a.alive then unchie.bots.spawn(a.id, to_world(a.x, a.z)) end
			else
				local player = core.get_player_by_name(a.id)
				if player and a.alive then
					player:set_pos(to_world(a.x, a.z))
					darken(player)
				end
			end
		end
		this.ready = true
	end)
end

unchie.events:on("round_started", function(e)
	if e.game ~= def.name then return end
	round = { origin = origin(), participants = e.participants, huds = {}, caught = {}, chirp = {}, clock = 0 }
	unchie.broadcast("Cricket wakes in a few seconds. Survive 3 minutes. Do not look at her.")
	start_world()
end)

local function finish()
	if not round then return end
	if round.cricket then round.cricket:remove() end
	for _, id in ipairs(round.participants) do
		if id:match("^bot:") then
			unchie.bots.remove(id)
		else
			restore(id)
			unchie.lobby.send_to_lobby(id)
		end
	end
	round, game = nil, nil
end

unchie.events:on("round_ended", function(e) if e.game == def.name then finish() end end)
unchie.events:on("match_reset", finish)
unchie.events:on("match_finished", finish)
core.register_on_leaveplayer(function(player) restore(player:get_player_name()) end)
core.register_on_punchplayer(function()
	if round then return true end -- no fighting in the maze
end)

local function report_players()
	for _, a in ipairs(game:view().actors) do
		local player = a.alive and not a.id:match("^bot:") and core.get_player_by_name(a.id)
		if player then
			local p, look, o = player:get_pos(), player:get_look_dir(), round.origin
			unchie.send_action(a.id, "move",
				{ x = p.x - o.x + 0.5, z = p.z - o.z + 0.5, lx = look.x, lz = look.z })
		end
	end
end

local function show(view, dt)
	local her = view.cricket
	round.cricket:set_yaw(atan2(-her.dx, her.dz))
	place(round.cricket, to_world(her.x, her.z, 1.5))

	local motion = (her.state == "enraged" and "run")
		or ((her.state == "asleep" or her.state == "feeding") and "stand") or "walk"
	if motion ~= round.motion then
		local frames = { stand = { x = 0, y = 23 }, walk = { x = 24, y = 36 }, run = { x = 37, y = 49 } }
		round.cricket:set_animation(frames[motion], 15, 0)
		if motion == "run" then
			core.sound_play("unchie_maze_shriek", { object = round.cricket, max_hear_distance = 32 }, true)
		end
		round.motion = motion
	end

	local alive = 0
	for _, a in ipairs(view.actors) do
		if a.alive then alive = alive + 1 end
		if a.id:match("^bot:") then
			local obj = unchie.bots.get(a.id)
			if not a.alive then
				unchie.bots.remove(a.id)
			elseif obj then
				obj:set_yaw(atan2(-a.lx, a.lz))
				place(obj, to_world(a.x, a.z, 1.4))
			end
		elseif not a.alive and not a.left and not round.caught[a.id] then
			round.caught[a.id] = true
			core.sound_play("unchie_maze_shriek", { to_player = a.id }, true)
			spectate(a.id)
		end
	end

	-- Chirps come from where she is, and faster the closer she gets.
	for _, a in ipairs(view.actors) do
		local player = not a.id:match("^bot:") and core.get_player_by_name(a.id)
		if player then
			local d = math.sqrt((a.x - her.x) ^ 2 + (a.z - her.z) ^ 2)
			round.chirp[a.id] = (round.chirp[a.id] or 0) - dt
			if a.alive and d < 24 and round.chirp[a.id] <= 0 then
				core.sound_play("unchie_maze_cricket",
					{ to_player = a.id, object = round.cricket, max_hear_distance = 32, gain = 1.5 }, true)
				round.chirp[a.id] = math.max(0.5, math.min(5, d / 4))
			end
			local text = ("Survive %d:%02d   Alive: %d"):format(
				math.floor(view.time_left / 60), math.floor(view.time_left % 60), alive)
			if not round.huds[a.id] then
				round.huds[a.id] = player:hud_add({ hud_elem_type = "text", position = { x = 0.5, y = 0 },
					offset = { x = 0, y = 28 }, alignment = { x = 0, y = 0 }, number = 0xFF5555, text = text })
			else
				player:hud_change(round.huds[a.id], "text", text)
			end
		end
	end
end

core.register_globalstep(function(dtime)
	if not (round and round.ready and game) then return end
	report_players()
	round.clock = round.clock + dtime
	if round.clock < 0.1 then return end
	local dt = round.clock
	round.clock = 0
	if round.cricket then show(game:view(), dt) end
end)
