-- ADAPTER: the maze's blocks. None can be dug.

local function node(name, def)
	def.diggable = false
	def.is_ground_content = false
	def.groups = { not_in_creative_inventory = 1 }
	core.register_node("unchie_game_maze:" .. name, def)
end

local function tex(name) return "unchie_maze_" .. name .. ".png" end

for _, name in ipairs({ "wall", "wall_moss", "wall_blood", "floor", "roof" }) do
	node(name, { description = "Maze " .. name:gsub("_", " "), tiles = { tex(name) } })
end

node("lantern", {
	description = "Maze lantern", tiles = { tex("lantern") },
	paramtype = "light", light_source = 11,
})

for _, name in ipairs({ "cobweb", "bones" }) do
	node(name, {
		description = "Maze " .. name, drawtype = "plantlike", tiles = { tex(name) },
		inventory_image = tex(name), paramtype = "light", walkable = false, pointable = false,
		use_texture_alpha = "clip",
	})
end
