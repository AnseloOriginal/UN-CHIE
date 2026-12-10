-- ADAPTER: turns the pure Plan's boxes into blocks. All coordinates from the plan are relative to
-- the lobby origin; `origin()` supplies the real one. Nothing here decides anything.

local World = {}

local NODE = {
	floor = "unchie_lobby:floor", wall = "unchie_lobby:wall", roof = "unchie_lobby:roof",
	shell = "unchie_lobby:shell", shell_roof = "unchie_lobby:shell_roof", lava = "unchie_lobby:lava", air = "air",
}

--- @param plan table     the unchie_lobby Plan instance
--- @param origin function  returns the lobby origin as a position table
function World.new(plan, origin)
	local self = { plan = plan }

	local function abs(o, b)
		return { x = o.x + b.x1, y = o.y + b.y1, z = o.z + b.z1 },
			{ x = o.x + b.x2, y = o.y + b.y2, z = o.z + b.z2 }
	end

	local function fill(node, b)
		local o = origin()
		local p1, p2 = abs(o, b)
		local positions = {}
		for x = p1.x, p2.x do
			for y = p1.y, p2.y do
				for z = p1.z, p2.z do positions[#positions + 1] = { x = x, y = y, z = z } end
			end
		end
		core.bulk_set_node(positions, { name = node })
	end

	-- Builds the whole fixed part in one VoxelManip pass: empties the volume (this also wipes
	-- cubicles left over from before a server restart), then shell, lava and the hub floor.
	function self.build_all(done)
		local o = origin()
		local e = plan.half_extent + 1
		local p1 = { x = o.x - e, y = o.y + plan.SHELL_BOTTOM_Y, z = o.z - e }
		local p2 = { x = o.x + e, y = o.y + plan.SHELL_TOP_Y, z = o.z + e }
		core.emerge_area(p1, p2, function(_, _, calls_remaining)
			if calls_remaining > 0 then return end
			local vm = core.get_voxel_manip()
			local emin, emax = vm:read_from_map(p1, p2)
			local area = VoxelArea:new({ MinEdge = emin, MaxEdge = emax })
			local data = vm:get_data()
			local ids = {}
			for k, name in pairs(NODE) do ids[k] = core.get_content_id(name) end

			local function set(id, b)
				local a, z = abs(o, b)
				for y = a.y, z.y do
					for zz = a.z, z.z do
						local i = area:index(a.x, y, zz)
						for _ = a.x, z.x do data[i] = id; i = i + 1 end
					end
				end
			end
			-- everything inside is air, then the shell, lava, and the hub floor
			set(ids.air, { x1 = -e, y1 = plan.SHELL_BOTTOM_Y, z1 = -e, x2 = e, y2 = plan.SHELL_TOP_Y, z2 = e })
			for _, op in ipairs(plan:shell()) do
				set(ids[op.node], op.box)
			end
			set(ids.floor, plan:hub_box())
			vm:set_data(data)
			vm:write_to_map(true)
			if done then done() end
		end)
	end

	local function apply_ops(ops)
		for _, op in ipairs(ops) do fill(NODE[op.node], op.box) end
	end

	local function tool_node(pos, name, param2)
		local o = origin()
		core.set_node({ x = o.x + pos.x, y = o.y + pos.y, z = o.z + pos.z }, { name = name, param2 = param2 or 0 })
	end

	function self.build_cubicle(r)
		for _, f in ipairs(r.floors) do fill(NODE.floor, f) end
		apply_ops(r.ops)
		local look = { x = r.dir.x, y = 0, z = r.dir.z }   -- looking at the door wall
		tool_node(r.tools.customize, "unchie_lobby:customize")
		tool_node(r.tools.league, "unchie_lobby:league")
		tool_node(r.tools.bed, "unchie_lobby:bed", core.dir_to_facedir(look))
		tool_node(r.tools.sign, "unchie_lobby:sign", core.dir_to_facedir(look))
	end

	--- `released` is what Plan:release() returned.
	function self.remove_cubicle(r, released)
		-- tools first via set_node so their metadata goes away with them
		for _, t in pairs(r.tools) do tool_node(t, "air") end
		for _, b in ipairs(released.clear) do fill("air", b) end
		for _, b in ipairs(released.repair) do fill(NODE.floor, b) end
	end

	return self
end

return World
