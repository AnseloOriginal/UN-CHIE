-- A FAKE Luanti engine, just big enough to boot the real adapter mods and watch what they do.
-- It records engine calls (nodes placed, teleports, HUD changes ...) so specs can assert on them.
-- It does not replace trying the game in Luanti; it catches broken wiring early.
local H = dofile(UNCHIE_ROOT .. "tests/support/harness.lua")
local E = {}

local function copy(p) return { x = p.x, y = p.y, z = p.z } end

-- stored: optional table standing in for mod storage, to simulate a server restart.
function E.boot(mods, settings, stored)
	local R = {
		commands = {}, joins = {}, leaves = {}, steps = {}, chat = {}, privs = {}, forms = {}, fields = {},
		punches = {}, registered = {}, bulk = {}, set_nodes = {}, entities = {}, players = {}, order = {},
		skin_calls = {}, events_log = {},
	}
	local store, next_id = stored or {}, 0
	local fake = {}

	fake.settings = {
    	get = function(_, key)
        	return (settings or {})[key]
    	end
	}

	function fake.get_modpath(name) return H.root .. "mods/" .. name end
	function fake.register_privilege() end
	function fake.register_chatcommand(name, def) R.commands[name] = def end
	function fake.register_on_joinplayer(fn) R.joins[#R.joins + 1] = fn end
	function fake.register_on_leaveplayer(fn) R.leaves[#R.leaves + 1] = fn end
	function fake.register_globalstep(fn) R.steps[#R.steps + 1] = fn end
	function fake.register_on_punchplayer(fn) R.punches[#R.punches + 1] = fn end
	function fake.register_node(name, def) R.registered[name] = def end
	function fake.override_item(name, def)
		for k, v in pairs(def) do R.registered[name][k] = v end
	end
	function fake.register_entity(name, def) R.registered[name] = def end
	function fake.register_on_player_receive_fields(fn) R.fields[#R.fields + 1] = fn end
	function fake.chat_send_all(m) R.chat[#R.chat + 1] = m end
	function fake.chat_send_player(n, m) R.chat[#R.chat + 1] = n .. ": " .. m end
	function fake.colorize(_, t) return t end
	function fake.log() end
	function fake.format_chat_message(name, msg) return "<" .. name .. "> " .. msg end
	function fake.check_player_privs(name, privs)
		for p in pairs(privs) do if not (R.privs[name] and R.privs[name][p]) then return false end end
		return true
	end
	function fake.get_mod_storage()
		return { get_string = function(_, k) return store[k] or "" end, set_string = function(_, k, v) store[k] = v end }
	end
	-- Stand-ins for core.serialize / core.deserialize, for flat tables of tables.
	function fake.serialize(v)
		if type(v) ~= "table" then
			return type(v) == "string" and ("%q"):format(v) or tostring(v)
		end
		local parts = {}
		for k, x in pairs(v) do parts[#parts + 1] = "[" .. fake.serialize(k) .. "]=" .. fake.serialize(x) end
		return "{" .. table.concat(parts, ",") .. "}"
	end
	function fake.deserialize(s)
		local chunk = (loadstring or load)("return " .. s)
		return chunk and chunk()
	end
	function fake.string_to_pos() return { x = 0, y = 10, z = 0 } end
	function fake.pos_to_string() return "(0,10,0)" end
	function fake.emerge_area(_, _, cb) cb(nil, nil, 0) end
	function fake.bulk_set_node(positions, node) R.bulk[#R.bulk + 1] = { count = #positions, node = node.name, first = positions[1] } end
	function fake.set_node(pos, node) R.set_nodes[#R.set_nodes + 1] = { pos = copy(pos), name = node.name, param2 = node.param2 } end
	function fake.get_meta() return { set_string = function() end } end
	function fake.dir_to_facedir() return 0 end
	function fake.get_content_id(name) next_id = next_id + 1; return next_id end
	function fake.get_voxel_manip()
		return {
			read_from_map = function(_, p1, p2) return p1, p2 end,
			get_data = function() return {} end, set_data = function() end, write_to_map = function() R.vm_written = true end,
		}
	end
	R.sounds = {}
	function fake.sound_play(name) R.sounds[#R.sounds + 1] = name end
	function fake.get_dir_list(path)
		local out = {}
		for _, f in ipairs(H.list_dir(path)) do out[#out + 1] = f end
		return out
	end
	function fake.get_player_by_name(name) return R.players[name] end
	function fake.get_connected_players()
		local out = {}
		for _, name in ipairs(R.order) do if R.players[name] then out[#out + 1] = R.players[name] end end
		return out
	end
	function fake.show_formspec(name, form, spec) R.forms[#R.forms + 1] = { name = name, form = form, spec = spec } end
	function fake.add_entity(pos, name)
		local obj = { pos = copy(pos), name = name, vel = { x = 0, y = 0, z = 0 }, removed = false, velocity_calls = 0 }
		function obj:get_pos() return copy(self.pos) end
		function obj:set_pos(p) self.pos = copy(p) end
		function obj:get_velocity() return copy(self.vel) end
		function obj:set_velocity(v) self.vel = copy(v); self.velocity_calls = self.velocity_calls + 1 end
		function obj:set_yaw() end
		function obj:set_animation() end
		function obj:set_acceleration() end
		function obj:set_armor_groups() end
		function obj:set_nametag_attributes() end
		function obj:remove() self.removed = true end
		R.entities[#R.entities + 1] = obj
		return obj
	end

	-- ---- players
	function R.make_player(name, pos)
		local meta = {}
		local p = { name = name, pos = copy(pos), vel = { x = 0, y = 0, z = 0 }, huds = {}, hud_log = {}, teleports = {}, nametag = nil }
		function p:get_player_name() return self.name end
		function p:is_player() return true end
		function p:get_pos() return copy(self.pos) end
		function p:set_pos(q) self.pos = copy(q); self.teleports[#self.teleports + 1] = copy(q) end
		function p:get_velocity() return copy(self.vel) end
		function p:set_velocity(v) self.vel = copy(v) end
		function p:set_look_horizontal(y) self.yaw = y end
		function p:hud_add(def) self.huds[#self.huds + 1] = { text = def.text }; return #self.huds end
		function p:hud_change(id, field, value)
			if field == "text" then self.huds[id].text = value end
			self.hud_log[#self.hud_log + 1] = { id = id, field = field, value = value }
		end
		function p:get_meta()
			return { get_string = function(_, k) return meta[k] or "" end, set_string = function(_, k, v) meta[k] = v end }
		end
		function p:set_nametag_attributes(a) self.nametag = a end
		function p:set_properties(props) self.props = self.props or {}; for k, v in pairs(props) do self.props[k] = v end end
		function p:set_animation() end
		function p:get_player_control() return {} end
		function p:set_bone_override(bone, o) self.bones = self.bones or {}; self.bones[bone] = o end
		function p:get_look_dir() return { x = 0, y = 0, z = 1 } end
		function p:override_day_night_ratio(v) self.day_night = v end
		function p:set_sky() end
		function p:hud_set_flags() end
		function p:hud_remove() end
		function p:set_attach(parent) self.attached = parent end
		function p:set_detach() self.attached = nil end
		return p
	end

	function R.join(name, pos)
		local p = R.make_player(name, pos or { x = 500, y = 50, z = 500 })
		R.players[name] = p
		R.order[#R.order + 1] = name
		for _, fn in ipairs(R.joins) do fn(p) end
		return p
	end
	function R.leave(name)
		local p = R.players[name]
		for _, fn in ipairs(R.leaves) do fn(p) end
		R.players[name] = nil
	end
	function R.step(dt) for _, fn in ipairs(R.steps) do fn(dt) end end
	function R.run(name, param) return R.commands.unchie.func(name, param) end
	function R.player(name) return R.players[name] or R.make_player(name, { x = 0, y = 0, z = 0 }) end

	-- ---- minimal SkinDB + engine globals
	local skin_list = {}
	for _, k in ipairs({ "character", "character_1", "character_2" }) do
		local key = k
		skin_list[#skin_list + 1] = { get_key = function() return key end, get_meta = function(_, m) return m == "name" and key or (m == "format" and "1.0" or nil) end,
			get_preview = function() return key .. "_preview.png" end, get_texture = function() return key .. ".png" end }
	end
	local worn = {}
	local skins_stub = { default = "character" }
	function skins_stub.get(key) for _, s in ipairs(skin_list) do if s.get_key() == key then return s end end end
	function skins_stub.get_player_skin(player) return worn[player:get_player_name()] or skin_list[1] end
	function skins_stub.update_player_skin() end
	function skins_stub.get_skinlist_for_player() return skin_list end
	function skins_stub.register_skin() return true end
	function skins_stub.set_player_skin(player, skin)
		worn[player:get_player_name()] = skin
		R.skin_calls[#R.skin_calls + 1] = { player = player:get_player_name(), key = skin.get_key() }
		return true
	end

	local saved = { core = _G.core, unchie = _G.unchie, vector = _G.vector, skins = _G.skins,
		player_api = _G.player_api, VoxelArea = _G.VoxelArea }
	_G.core, _G.unchie, _G.skins, _G.player_api = fake, nil, skins_stub, nil
	_G.vector = { round = function(p) return p end, new = function(x, y, z) return { x = x, y = y, z = z } end }
	_G.VoxelArea = { new = function(_, d) return { index = function() return 1 end } end }
	for _, mod in ipairs(mods) do dofile(H.root .. "mods/" .. mod .. "/init.lua") end
	R.unchie = _G.unchie
	R.player_api = _G.player_api
	R.restore = function()
		_G.core, _G.unchie, _G.vector, _G.skins = saved.core, saved.unchie, saved.vector, saved.skins
		_G.player_api, _G.VoxelArea = saved.player_api, saved.VoxelArea
	end
	return R
end

return E
