-- ADAPTER layer for player customization. Decisions live in src/ (pure, tested):
--   appearance.lua  what can be customised + validation/storage format
--   pose.lua        elbow/knee bend angles
--   form.lua        the customization formspec and reading what the player did
-- This file wires them to Luanti, the player_api mod and SkinDB.

local modpath = core.get_modpath("unchie_player")
local Appearance = dofile(modpath .. "/src/appearance.lua")
local Pose = dofile(modpath .. "/src/pose.lua")
local Form = dofile(modpath .. "/src/form.lua")(Appearance)

local MODEL = "unchie_character.b3d"
local META_KEY = "unchie_player:appearance"

unchie.player = {}

-- ---------------------------------------------------------------- model
player_api.register_model(MODEL, {
	animation_speed = 30,
	textures = { "character.png" },
	-- Same frame ranges as the Minetest Game model, so player_api/emote-style mods keep working.
	animations = {
		stand = { x = 0, y = 79 },
		sit = { x = 81, y = 160, eye_height = 0.8, override_local = true,
			collisionbox = { -0.3, 0.0, -0.3, 0.3, 1.0, 0.3 } },
		walk = { x = 168, y = 187 },
		mine = { x = 189, y = 198 },
		walk_mine = { x = 200, y = 219 },
	},
	collisionbox = { -0.3, 0.0, -0.3, 0.3, 1.7, 0.3 },
	eye_height = 1.55,
})

-- ---------------------------------------------------------------- SkinDB
-- Starter skins ship with this mod (textures/character_N.png + meta/character_N.txt).
do
	local tex_dir = modpath .. "/textures"
	for _, file in ipairs(core.get_dir_list(tex_dir, false)) do
		if file:match("^character_%w+%.png$") then
			skins.register_skin(tex_dir, file)
		end
	end
end

-- Our model's UV layout is the classic 64x32 one, so only "1.0"-format skins fit it.
local function fits_model(skin)
	local format = skin:get_meta("format")
	return format == nil or format == "1.0"
end

local function skin_texture_for(player)
	local skin = skins.get_player_skin(player)
	if not fits_model(skin) then skin = skins.get(skins.default) end
	return skin:get_texture()
end

local function use_our_model(player)
	player_api.set_model(player, MODEL)
	player_api.set_textures(player, { skin_texture_for(player) })
end

-- SkinDB always installs its own model when it applies a skin. Let it do all of that (hand,
-- armor, clothing support), then switch to our rig, which is the one with elbows and knees.
local skindb_update = skins.update_player_skin
function skins.update_player_skin(player)
	skindb_update(player)
	use_our_model(player)
end

-- ---------------------------------------------------------------- appearance (name colour)
local function load_appearance(player)
	return Appearance.parse(player:get_meta():get_string(META_KEY))
end

local function apply_name(player)
	local color = load_appearance(player).name_color
	player:set_nametag_attributes({ text = player:get_player_name(), color = color })
end

function unchie.player.get_name_color(name)
	local player = core.get_player_by_name(name)
	return player and load_appearance(player).name_color or Appearance.DEFAULT_COLOR
end

--- @return boolean  false when the colour is not a valid #RRGGBB or the player is not online
function unchie.player.set_name_color(name, color)
	local player = core.get_player_by_name(name)
	color = Appearance.normalize_color(color)
	if not (player and color) then return false end
	local a = load_appearance(player)
	a.name_color = color
	player:get_meta():set_string(META_KEY, Appearance.serialize(a))
	apply_name(player)
	return true
end

local base_format_chat = core.format_chat_message
function core.format_chat_message(name, message)
	if core.get_player_by_name(name) then
		return "<" .. Appearance.colorize(unchie.player.get_name_color(name), name) .. "> " .. message
	end
	return base_format_chat(name, message)
end

-- ---------------------------------------------------------------- customization form
local ctx = {}   -- player name -> { selected = index into the skin list }

local function skin_choices(name)
	local out = {}
	for _, skin in ipairs(skins.get_skinlist_for_player(name)) do
		if fits_model(skin) then
			out[#out + 1] = { key = skin:get_key(), name = skin:get_meta("name") or skin:get_key(),
				preview = skin:get_preview(), skin = skin }
		end
	end
	return out
end

local function show_form(player)
	local name = player:get_player_name()
	local list = skin_choices(name)
	local current = skins.get_player_skin(player):get_key()
	local c = ctx[name] or {}
	ctx[name] = c
	if not c.selected then
		for i, s in ipairs(list) do if s.key == current then c.selected = i end end
	end
	core.show_formspec(name, Form.NAME, Form.build({
		name = name, color = load_appearance(player).name_color,
		skins = list, selected = c.selected, current = current,
	}))
end

function unchie.player.open_customizer(name)
	local player = core.get_player_by_name(name)
	if player then show_form(player) end
end

core.register_on_player_receive_fields(function(player, formname, fields)
	if formname ~= Form.NAME then return false end
	local name = player:get_player_name()
	local list = skin_choices(name)
	local action = Form.parse(fields, #list)
	if not action then return true end
	local c = ctx[name] or {}
	ctx[name] = c
	if action.type == "color" then
		unchie.player.set_name_color(name, action.value)
	elseif action.type == "bad_color" then
		core.chat_send_player(name, "Colour must look like #RRGGBB, for example #33CC66.")
	elseif action.type == "select" then
		c.selected = action.index
	elseif action.type == "apply" and list[c.selected or 0] then
		skins.set_player_skin(player, list[c.selected].skin)
	end
	show_form(player)
	return true
end)

-- ---------------------------------------------------------------- joints
local clock, accum = 0, 0
local last_applied = {}   -- player name -> bone -> last whole-degree value sent
local warned = false

local function apply_joints(player, rotations)
	if not player.set_bone_override then
		if not warned then
			core.log("warning", "[unchie_player] elbow/knee bend needs Luanti 5.9+ (set_bone_override)")
			warned = true
		end
		return
	end
	local cache = last_applied[player:get_player_name()] or {}
	last_applied[player:get_player_name()] = cache
	for bone, r in pairs(rotations) do
		local whole = math.floor(r.x + 0.5)
		if cache[bone] ~= whole then
			cache[bone] = whole
			player:set_bone_override(bone, {
				rotation = { vec = vector.new(math.rad(whole), 0, 0), interpolation = 0.1 },
			})
		end
	end
end

core.register_globalstep(function(dtime)
	clock = clock + dtime
	accum = accum + dtime
	if accum < 0.1 then return end
	accum = 0
	for _, player in ipairs(core.get_connected_players()) do
		if not player_api.player_attached[player:get_player_name()] then
			local v = player:get_velocity()
			apply_joints(player, Pose.bone_rotations(clock, math.sqrt(v.x * v.x + v.z * v.z)))
		end
	end
end)

-- ---------------------------------------------------------------- lifecycle
core.register_on_joinplayer(function(player)
	use_our_model(player)
	apply_name(player)
end)

core.register_on_leaveplayer(function(player)
	local name = player:get_player_name()
	ctx[name], last_applied[name] = nil, nil
end)
