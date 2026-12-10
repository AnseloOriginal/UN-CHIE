-- Test helper: "places" the blocks a Plan describes into a plain table so specs can check what a
-- player could actually walk through. No engine involved.
local Sim = {}

local function k(x, y, z) return x .. "," .. y .. "," .. z end

function Sim.new() return { nodes = {} } end

function Sim.fill(world, node, b)
	for x = b.x1, b.x2 do for y = b.y1, b.y2 do for z = b.z1, b.z2 do
		world.nodes[k(x, y, z)] = (node ~= "air") and node or nil
	end end end
end

function Sim.apply_resident(world, r)
	for _, f in ipairs(r.floors) do Sim.fill(world, "floor", f) end
	for _, op in ipairs(r.ops) do Sim.fill(world, op.node, op.box) end
end

function Sim.apply_release(world, released)
	for _, b in ipairs(released.clear) do Sim.fill(world, "air", b) end
	for _, b in ipairs(released.repair) do Sim.fill(world, "floor", b) end
end

function Sim.get(world, x, y, z) return world.nodes[k(x, y, z)] end

-- Can a 2-high player walk from (x1,z1) to (x2,z2) over floor, never through a solid block?
function Sim.walkable(world, x1, z1, x2, z2)
	local function ok(x, z)
		return Sim.get(world, x, -1, z) == "floor" and not Sim.get(world, x, 0, z) and not Sim.get(world, x, 1, z)
	end
	local seen, queue, head = {}, { { x1, z1 } }, 1
	seen[x1 .. "," .. z1] = true
	while head <= #queue do
		local c = queue[head]; head = head + 1
		if c[1] == x2 and c[2] == z2 then return true end
		for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
			local nx, nz = c[1] + d[1], c[2] + d[2]
			local key = nx .. "," .. nz
			if not seen[key] and ok(nx, nz) then seen[key] = true; queue[#queue + 1] = { nx, nz } end
		end
	end
	return false
end

return Sim
