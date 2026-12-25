-- Sight and walking on the maze grid. Pure logic.

local floor, sqrt, min = math.floor, math.sqrt, math.min
local Space = {}

function Space.is_wall(maze, x, z)
	local tx, tz = floor(x), floor(z)
	if tx < 0 or tz < 0 or tx >= maze.size or tz >= maze.size then return true end
	return maze.wall[tz * maze.size + tx] == true
end

function Space.dist(a, b)
	return sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

function Space.sees(maze, a, b)
	local d = Space.dist(a, b)
	local steps = floor(d * 4) + 1
	for i = 0, steps do
		local t = i / steps
		if Space.is_wall(maze, a.x + (b.x - a.x) * t, a.z + (b.z - a.z) * t) then return false end
	end
	return true
end

local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

-- Walls never move, so each answer is worked out once per maze.
local cache = setmetatable({}, { __mode = "k" })

-- Walking distance in tiles from (x, z) to every floor tile. Treat the result as read-only.
function Space.distances(maze, x, z)
	local size = maze.size
	local start = floor(z) * size + floor(x)
	local known = cache[maze]
	if not known then known = {}; cache[maze] = known end
	if known[start] then return known[start] end
	local d, queue, head = { [start] = 0 }, { start }, 1
	while queue[head] do
		local i = queue[head]
		head = head + 1
		for _, dir in ipairs(DIRS) do
			local j = i + dir[1] + dir[2] * size
			if not d[j] and not maze.wall[j] then
				d[j] = d[i] + 1
				queue[#queue + 1] = j
			end
		end
	end
	known[start] = d
	return d
end

-- Move `body` {x, z, dx, dz} up to `step` tiles along the shortest way to `goal`.
function Space.walk(maze, body, goal, step)
	if Space.is_wall(maze, goal.x, goal.z) then return end
	local size = maze.size
	local to_goal = Space.distances(maze, goal.x, goal.z)
	while step > 0.0001 do
		local tx, tz = floor(body.x), floor(body.z)
		local here = to_goal[tz * size + tx]
		if not here then return end
		local wx, wz = goal.x, goal.z
		if here > 0 then
			for _, dir in ipairs(DIRS) do
				if to_goal[(tz + dir[2]) * size + tx + dir[1]] == here - 1 then
					wx, wz = tx + dir[1] + 0.5, tz + dir[2] + 0.5
					break
				end
			end
		end
		local vx, vz = wx - body.x, wz - body.z
		local len = sqrt(vx * vx + vz * vz)
		if len < 0.0001 then return end
		local move = min(step, len)
		body.dx, body.dz = vx / len, vz / len
		body.x, body.z = body.x + body.dx * move, body.z + body.dz * move
		step = step - move
	end
end

return Space
