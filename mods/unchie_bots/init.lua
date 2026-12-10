-- ADAPTER layer: gives bots a body in the world. Whether a bot "wins" or "dies" is decided
-- by the core and the minigame logic, never here. Minigame adapters call unchie.bots.spawn().

unchie.bots = {}
local active = {} -- bot id -> ObjectRef

core.register_entity("unchie_bots:bot", {
	initial_properties = {
		visual = "cube",
		visual_size = { x = 0.8, y = 1.8, z = 0.8 },
		textures = {
			"unchie_bots_bot.png", "unchie_bots_bot.png", "unchie_bots_bot.png",
			"unchie_bots_bot.png", "unchie_bots_bot.png", "unchie_bots_bot.png",
		},
		collisionbox = { -0.4, -0.9, -0.4, 0.4, 0.9, 0.4 },
		physical = true,
		static_save = false, -- bots never persist across restarts
	},
	on_activate = function(self)
		self.object:set_armor_groups({ immortal = 1 })
		self.object:set_acceleration({ x = 0, y = -9.8, z = 0 }) -- bots stand on the floor
	end,
})

local function label(id)
	return (id:gsub("^bot:", "Bot "))
end

-- pos = where the bot's feet should be
function unchie.bots.spawn(id, pos)
	unchie.bots.remove(id)
	local obj = core.add_entity({ x = pos.x, y = pos.y + 0.9, z = pos.z }, "unchie_bots:bot")
	if obj then
		obj:set_nametag_attributes({ text = label(id) })
		active[id] = obj
	end
	return obj
end

function unchie.bots.get(id)
	return active[id]
end

-- Walk toward (x, z) at `speed` nodes/second, or stop when x is nil. Keeps falling speed.
-- Used by the lobby; minigames can use it too.
function unchie.bots.walk_toward(id, x, z, speed)
	local obj = active[id]
	if not obj then return false end
	local vy = obj:get_velocity().y
	if x == nil then
		obj:set_velocity({ x = 0, y = vy, z = 0 })
		return true
	end
	local p = obj:get_pos()
	local dx, dz = x - p.x, z - p.z
	local len = math.sqrt(dx * dx + dz * dz)
	if len < 0.01 then
		obj:set_velocity({ x = 0, y = vy, z = 0 })
		return true
	end
	obj:set_velocity({ x = dx / len * speed, y = vy, z = dz / len * speed })
	obj:set_yaw(math.atan2(-dx, dz))
	return true
end

function unchie.bots.remove(id)
	local obj = active[id]
	if obj then
		obj:remove()
		active[id] = nil
	end
end

function unchie.bots.remove_all()
	for id in pairs(active) do
		unchie.bots.remove(id)
	end
end

unchie.events:on("player_eliminated", function(e)
	if e.kind == "bot" then unchie.bots.remove(e.id) end
end)

unchie.events:on("match_reset", unchie.bots.remove_all)
unchie.events:on("match_finished", unchie.bots.remove_all)
