-- ADAPTER: writes a generated maze into the map. Decoration comes from the round seed.

local WALL_HEIGHT = 4
local P = "unchie_game_maze:"

local World = { ROOF_Y = WALL_HEIGHT + 1 }

-- origin = node position of tile (0, 0) at floor level
function World.build(maze, stream, origin, done)
	local last = maze.size - 1
	local p1 = { x = origin.x, y = origin.y, z = origin.z }
	local p2 = { x = origin.x + last, y = origin.y + World.ROOF_Y, z = origin.z + last }
	core.emerge_area(p1, p2, function(_, _, remaining)
		if remaining > 0 then return end
		local vm = core.get_voxel_manip()
		local emin, emax = vm:read_from_map(p1, p2)
		local area = VoxelArea:new({ MinEdge = emin, MaxEdge = emax })
		local data = vm:get_data()
		local ids = {}
		for _, n in ipairs({ "wall", "wall_moss", "wall_blood", "floor", "roof", "lantern", "cobweb", "bones" }) do
			ids[n] = core.get_content_id(P .. n)
		end
		local air = core.get_content_id("air")
		local function put(x, y, z, id) data[area:index(origin.x + x, origin.y + y, origin.z + z)] = id end

		for z = 0, last do
			for x = 0, last do
				local wall = maze.wall[z * maze.size + x]
				put(x, 0, z, ids.floor)
				put(x, World.ROOF_Y, z, ids.roof)
				for y = 1, WALL_HEIGHT do
					local id = air
					if wall then
						local roll = stream:int(100)
						id = roll <= 4 and ids.wall_blood or roll <= 20 and ids.wall_moss or ids.wall
					end
					put(x, y, z, id)
				end
				if not wall then
					local roll = stream:int(100)
					if roll <= 3 then put(x, 1, z, ids.bones)
					elseif roll <= 9 then put(x, WALL_HEIGHT, z, ids.cobweb) end
				end
			end
		end
		for _, l in ipairs(maze.lanterns) do put(l.x, 2, l.z, ids.lantern) end

		vm:set_data(data)
		vm:write_to_map(true)
		if done then done() end
	end)
end

return World
