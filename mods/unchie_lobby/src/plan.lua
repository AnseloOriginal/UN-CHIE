-- Geometry and bookkeeping of the lobby building. Pure logic: no nodes, no engine; it answers
-- "what should exist where", and the adapter turns that into blocks. See docs/LOBBY.md.
--
-- The world is a grid of CELL x CELL-node cells around the lobby origin (0,0):
--   hub      the big central "main area": cells within HUB_HALF of the origin
--   slots    cells with both coordinates even, outside the hub: one cubicle each
--   streets  every other cell outside the hub: only get a walkway when a path runs through them
-- Each resident gets the free slot nearest the hub and a RANDOM shortest walkway from its door
-- to the hub. Walkways of different residents may merge ("interconnected"); when a resident
-- leaves, release() reports exactly what to clear and what to re-lay for the others.
--
-- Coordinates are relative to the lobby origin, in node units. Standing level: floor node at
-- y = FLOOR_Y, so a player's feet are at STAND_Y. Boxes are inclusive node ranges.

local Plan = {}
Plan.__index = Plan

Plan.CELL = 7
Plan.HUB_HALF = 2          -- hub = cells -2..2 in both axes (35 x 35 nodes)
Plan.RADIUS = 8            -- grid extends to cells -8..8 -> 72 cubicles
Plan.FLOOR_Y = -1
Plan.STAND_Y = -0.5
Plan.WALL_TOP_Y = 3
Plan.ROOF_Y = 4
Plan.LAVA_TOP_Y = -8       -- lava fills y = LAVA_BOTTOM_Y..LAVA_TOP_Y
Plan.LAVA_BOTTOM_Y = -9
Plan.KILL_Y = -7.5         -- feet below this = touched the lava (top surface of the lava node)
Plan.SHELL_BOTTOM_Y = -10
Plan.SHELL_TOP_Y = 10
Plan.STRIP_HALF = 1        -- walkways are 3 nodes wide

local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

local function key(i, j) return i .. "," .. j end
local function abs(v) return v < 0 and -v or v end

--- opts.rng(n) -> integer in 1..n (required). Optional: radius, hub_half (for tests).
function Plan.new(opts)
	assert(opts and opts.rng, "Plan.new: rng is required")
	local self = setmetatable({}, Plan)
	self.rng = opts.rng
	self.radius = opts.radius or Plan.RADIUS
	self.hub_half = opts.hub_half or Plan.HUB_HALF
	self.half_extent = self.radius * Plan.CELL + 3
	self.residents = {}
	self.taken = {}           -- slot key -> resident id
	self:_build_grid()
	return self
end

function Plan:_is_hub(i, j) return abs(i) <= self.hub_half and abs(j) <= self.hub_half end
function Plan:_is_slot(i, j)
	return not self:_is_hub(i, j) and i % 2 == 0 and j % 2 == 0 and abs(i) <= self.radius and abs(j) <= self.radius
end
function Plan:_is_street(i, j)
	return not self:_is_hub(i, j) and not (i % 2 == 0 and j % 2 == 0) and abs(i) <= self.radius and abs(j) <= self.radius
end

function Plan:_build_grid()
	-- slots, nearest ring first (deterministic order)
	self.slots = {}
	for i = -self.radius, self.radius do
		for j = -self.radius, self.radius do
			if self:_is_slot(i, j) then
				local ring = math.max(abs(i), abs(j))
				self.slots[#self.slots + 1] = { i = i, j = j, ring = ring }
			end
		end
	end
	table.sort(self.slots, function(a, b)
		if a.ring ~= b.ring then return a.ring < b.ring end
		if a.i ~= b.i then return a.i < b.i end
		return a.j < b.j
	end)
	-- street distance to the hub (BFS from the hub through street cells)
	self.dist = {}
	local queue, head = {}, 1
	for i = -self.radius, self.radius do
		for j = -self.radius, self.radius do
			if self:_is_street(i, j) then
				for _, d in ipairs(DIRS) do
					if self:_is_hub(i + d[1], j + d[2]) then
						self.dist[key(i, j)] = 1
						queue[#queue + 1] = { i, j }
						break
					end
				end
			end
		end
	end
	while head <= #queue do
		local c = queue[head]; head = head + 1
		local dc = self.dist[key(c[1], c[2])]
		for _, d in ipairs(DIRS) do
			local ni, nj = c[1] + d[1], c[2] + d[2]
			if self:_is_street(ni, nj) and not self.dist[key(ni, nj)] then
				self.dist[key(ni, nj)] = dc + 1
				queue[#queue + 1] = { ni, nj }
			end
		end
	end
end

function Plan:capacity() return #self.slots end
function Plan:count() local n = 0 for _ in pairs(self.residents) do n = n + 1 end return n end

local function center(i, j) return i * Plan.CELL, j * Plan.CELL end

-- A random shortest walkway from the slot to the hub: list of cells (streets..., then one hub cell).
function Plan:_route(slot)
	local best, options = nil, {}
	for _, d in ipairs(DIRS) do
		local i, j = slot.i + d[1], slot.j + d[2]
		local dd = self.dist[key(i, j)]
		if dd then
			if not best or dd < best then best, options = dd, {} end
			if dd == best then options[#options + 1] = { i, j } end
		end
	end
	assert(#options > 0, "slot has no street neighbour")
	local cur = options[self.rng(#options)]
	local path = { { cur[1], cur[2] } }
	while self.dist[key(cur[1], cur[2])] > 1 do
		local want = self.dist[key(cur[1], cur[2])] - 1
		local next_opts = {}
		for _, d in ipairs(DIRS) do
			local i, j = cur[1] + d[1], cur[2] + d[2]
			if self.dist[key(i, j)] == want then next_opts[#next_opts + 1] = { i, j } end
		end
		cur = next_opts[self.rng(#next_opts)]
		path[#path + 1] = { cur[1], cur[2] }
	end
	for _, d in ipairs(DIRS) do
		if self:_is_hub(cur[1] + d[1], cur[2] + d[2]) then
			path[#path + 1] = { cur[1] + d[1], cur[2] + d[2] }
			break
		end
	end
	return path
end

local function box(x1, y1, z1, x2, y2, z2)
	return { x1 = math.min(x1, x2), y1 = math.min(y1, y2), z1 = math.min(z1, z2),
		x2 = math.max(x1, x2), y2 = math.max(y1, y2), z2 = math.max(z1, z2) }
end

local function strip(ax, az, bx, bz)  -- 3-wide walkway floor between two points on a line
	local h = Plan.STRIP_HALF
	return box(math.min(ax, bx) - h, Plan.FLOOR_Y, math.min(az, bz) - h,
		math.max(ax, bx) + h, Plan.FLOOR_Y, math.max(az, bz) + h)
end

function Plan:hub_box()
	local e = self.hub_half * Plan.CELL + 3
	return box(-e, Plan.FLOOR_Y, -e, e, Plan.FLOOR_Y, e)
end

-- Local frame of a cubicle: forward f points at the door, right r = up x f.
local function local_to_world(cx, cz, f, u, v)
	local r = { f[2], -f[1] }
	return cx + r[1] * u + f[1] * v, cz + r[2] * u + f[2] * v
end

function Plan:_describe(id, slot)
	local path = self:_route(slot)
	local cx, cz = center(slot.i, slot.j)
	local fx, fz = path[1][1] - slot.i, path[1][2] - slot.j
	local f = { fx, fz }
	local function at(u, v) return local_to_world(cx, cz, f, u, v) end

	-- floors: the cubicle, and a strip between every pair of consecutive cells on the walkway
	local floors = { box(cx - 3, Plan.FLOOR_Y, cz - 3, cx + 3, Plan.FLOOR_Y, cz + 3) }
	local strips = {}
	local px, pz = cx, cz
	for _, c in ipairs(path) do
		local x, z = center(c[1], c[2])
		strips[#strips + 1] = strip(px, pz, x, z)
		px, pz = x, z
	end
	for _, s in ipairs(strips) do floors[#floors + 1] = s end

	-- walls, roof, door, interior
	local ops = {
		{ node = "wall", box = box(cx - 3, 0, cz - 3, cx + 3, Plan.WALL_TOP_Y, cz + 3) },
		{ node = "roof", box = box(cx - 3, Plan.ROOF_Y, cz - 3, cx + 3, Plan.ROOF_Y, cz + 3) },
		{ node = "air", box = box(cx - 2, 0, cz - 2, cx + 2, Plan.WALL_TOP_Y, cz + 2) },
	}
	local dx1, dz1 = at(-1, 3)
	local dx2, dz2 = at(1, 3)
	ops[#ops + 1] = { node = "air", box = box(dx1, 0, dz1, dx2, 2, dz2) }

	-- tools inside, relative to the door side
	local function spot(u, v)
		local x, z = at(u, v)
		return { x = x, y = 0, z = z }
	end
	local tools = {
		customize = spot(-1, -2), league = spot(1, -2), bed = spot(-2, 0), sign = spot(2, 2),
	}

	-- waypoints a walker follows: the doorway threshold, then every cell centre on the walkway
	local waypoints = {}
	local wx, wz = at(0, 3)
	waypoints[1] = { x = wx, z = wz }
	for _, c in ipairs(path) do
		local x, z = center(c[1], c[2])
		waypoints[#waypoints + 1] = { x = x, z = z }
	end

	return {
		id = id, slot = { i = slot.i, j = slot.j }, path = path, dir = { x = fx, z = fz },
		center = { x = cx, z = cz },
		spawn = { x = cx, y = Plan.STAND_Y, z = cz },
		yaw = math.atan2(-fx, fz),
		floors = floors, strips = strips, ops = ops, tools = tools, waypoints = waypoints,
		cubicle_box = box(cx - 3, Plan.FLOOR_Y, cz - 3, cx + 3, Plan.ROOF_Y, cz + 3),
	}
end

--- Gives `id` a cubicle. Idempotent. Returns the resident record, or nil, "full".
function Plan:assign(id)
	if self.residents[id] then return self.residents[id] end
	local best_ring, options = nil, {}
	for _, s in ipairs(self.slots) do
		if not self.taken[key(s.i, s.j)] then
			if best_ring and s.ring > best_ring then break end
			best_ring = s.ring
			options[#options + 1] = s
		end
	end
	if #options == 0 then return nil, "full" end
	local slot = options[self.rng(#options)]
	local r = self:_describe(id, slot)
	self.residents[id] = r
	self.taken[key(slot.i, slot.j)] = id
	return r
end

function Plan:get(id) return self.residents[id] end

local function intersects(a, b)
	return a.x1 <= b.x2 and b.x1 <= a.x2 and a.y1 <= b.y2 and b.y1 <= a.y2 and a.z1 <= b.z2 and b.z1 <= a.z2
end

--- Removes the resident. Returns { clear = {box...}, repair = {box...} }:
--- the adapter sets `clear` to air, then re-lays the floor boxes in `repair` (the hub and the
--- walkways of other residents that overlapped what was cleared). nil if `id` has no cubicle.
function Plan:release(id)
	local r = self.residents[id]
	if not r then return nil end
	self.residents[id] = nil
	self.taken[key(r.slot.i, r.slot.j)] = nil
	local clear = { r.cubicle_box }
	for _, s in ipairs(r.strips) do clear[#clear + 1] = s end
	local repair = { self:hub_box() }
	for _, other in pairs(self.residents) do
		for _, s in ipairs(other.strips) do
			for _, c in ipairs(clear) do
				if intersects(s, c) then repair[#repair + 1] = s; break end
			end
		end
	end
	return { clear = clear, repair = repair }
end

-- ---------------------------------------------------------------- queries

--- Is this relative position inside the lobby volume (between the shell walls)?
function Plan:contains(x, y, z)
	local e = self.half_extent
	return x >= -e and x <= e and z >= -e and z <= e
		and y > Plan.SHELL_BOTTOM_Y and y < Plan.SHELL_TOP_Y
end

--- Did something inside the lobby volume reach the lava?
function Plan:in_lava(x, y, z)
	return self:contains(x, y, z) and y < Plan.KILL_Y
end

--- The main area: where bots wander (inset so they stay off the edge).
function Plan:wander_rect()
	local e = self.hub_half * Plan.CELL + 3 - 2
	return { x1 = -e, z1 = -e, x2 = e, z2 = e }
end

--- Every floor box that should currently exist (hub + all residents), for rebuilding.
function Plan:all_floors()
	local out = { self:hub_box() }
	for _, r in pairs(self.residents) do
		for _, f in ipairs(r.floors) do out[#out + 1] = f end
	end
	return out
end

--- The fixed shell: red walls/roof/floor and the lava pool, as boxes (relative coordinates).
function Plan:shell()
	local e = self.half_extent + 1
	local B, T = Plan.SHELL_BOTTOM_Y, Plan.SHELL_TOP_Y
	return {
		{ node = "shell", box = box(-e, B, -e, e, B, e) },        -- bottom
		{ node = "shell_roof", box = box(-e, T, -e, e, T, e) },   -- roof (translucent: lets daylight in)
		{ node = "shell", box = box(-e, B, -e, -e, T, e) },       -- walls
		{ node = "shell", box = box(e, B, -e, e, T, e) },
		{ node = "shell", box = box(-e, B, -e, e, T, -e) },
		{ node = "shell", box = box(-e, B, e, e, T, e) },
		{ node = "lava", box = box(-e + 1, Plan.LAVA_BOTTOM_Y, -e + 1, e - 1, Plan.LAVA_TOP_Y, e - 1) },
	}
end

return Plan
