-- Minimal re-implementation of the Minetest Game `player_api` mod (API subset), so that SkinDB
-- and unchie_player work in this standalone game. Luanti adapter: engine calls live here, the
-- decisions (which animation?) live in src/anim.lua.

player_api = {}

local Anim = dofile(core.get_modpath("player_api") .. "/src/anim.lua")

local models = {}          -- model file name -> definition
local player_model = {}    -- player name -> model file name
local player_textures = {} -- player name -> textures table
local player_anim = {}     -- player name -> animation name
player_api.registered_models = models
player_api.player_attached = {}

function player_api.register_model(name, def)
	models[name] = def
end

function player_api.get_animation(player)
	local name = player:get_player_name()
	return { model = player_model[name], textures = player_textures[name], animation = player_anim[name] }
end

function player_api.set_model(player, model_name)
	local name = player:get_player_name()
	if player_model[name] == model_name then return end
	player_model[name] = model_name
	local model = models[model_name]
	if not model then return end
	player:set_properties({
		mesh = model_name,
		textures = player_textures[name] or model.textures,
		visual = "mesh",
		visual_size = model.visual_size or { x = 1, y = 1 },
		stepheight = model.stepheight or 0.6,
		collisionbox = model.collisionbox or { -0.3, 0.0, -0.3, 0.3, 1.7, 0.3 },
		eye_height = model.eye_height or 1.47,
	})
	player_anim[name] = nil
	player_api.set_animation(player, "stand")
end

function player_api.set_textures(player, textures)
	local name = player:get_player_name()
	local model = models[player_model[name]]
	player_textures[name] = textures or (model and model.textures)
	player:set_properties({ textures = player_textures[name] })
end

function player_api.set_animation(player, anim_name, speed)
	local name = player:get_player_name()
	if player_anim[name] == anim_name then return end
	local model = models[player_model[name]]
	if not (model and model.animations[anim_name]) then return end
	player_anim[name] = anim_name
	local a = model.animations[anim_name]
	player:set_animation({ x = a.x, y = a.y }, speed or model.animation_speed or 30, 0)
end

core.register_on_leaveplayer(function(player)
	local name = player:get_player_name()
	player_model[name], player_textures[name], player_anim[name] = nil, nil, nil
	player_api.player_attached[name] = nil
end)

core.register_globalstep(function()
	for _, player in ipairs(core.get_connected_players()) do
		local name = player:get_player_name()
		local model = models[player_model[name]]
		if model and not player_api.player_attached[name] then
			local ctl = player:get_player_control()
			player_api.set_animation(player, Anim.pick(ctl), Anim.speed(model.animation_speed or 30, ctl))
		end
	end
end)
