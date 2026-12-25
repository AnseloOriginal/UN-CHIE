-- Builds the maze from 5x5 pieces. Pure logic: a function of the seed only.
-- Coordinates are tiles, 0-based; tile (x, z) covers [x, x+1) x [z, z+1).

local Maze = {}

Maze.CELLS = 8        -- pieces per side
Maze.PIECE = 5        -- tiles per piece side
Maze.SIZE = Maze.CELLS * Maze.PIECE + 2 -- plus the outer wall
Maze.LANTERNS = 12
Maze.EXTRA_LINKS = 14 -- loops, so there is always another way round

-- "#" wall, "." floor. Each is drawn open to the listed sides; turning it gives the others.
Maze.PIECES = {
	dead_end = { open = "n",    "#...#", "#...#", "#...#", "#...#", "#####" },
	straight = { open = "ns",   "#...#", "#...#", "#...#", "#...#", "#...#" },
	corner   = { open = "ne",   "#...#", "#....", "#....", "#....", "#####" },
	tee      = { open = "nes",  "#...#", "#....", "#....", "#....", "#...#" },
	cross    = { open = "nesw", "#...#", ".....", ".....", ".....", "#...#" },
}
local ORDER = { "dead_end", "straight", "corner", "tee", "cross" }
local SIDES = { "n", "e", "s", "w" } -- clockwise; n = -z, e = +x
local STEP = { n = { 0, -1 }, e = { 1, 0 }, s = { 0, 1 }, w = { -1, 0 } }
local OPPOSITE = { n = "s", e = "w", s = "n", w = "e" }

local function turned(open, r)
	local set = {}
	for i = 1, #open do
		for k, side in ipairs(SIDES) do
			if side == open:sub(i, i) then set[SIDES[(k - 1 + r) % 4 + 1]] = true end
		end
	end
	return set
end

-- Which piece, turned how often, has exactly these openings?
local function piece_for(open)
	for _, name in ipairs(ORDER) do
		for r = 0, 3 do
			local set, same = turned(Maze.PIECES[name].open, r), true
			for _, side in ipairs(SIDES) do
				if (set[side] or false) ~= (open[side] or false) then same = false end
			end
			if same then return name, r end
		end
	end
	error("no piece fits")
end

-- Tile (x, z) of a piece after r clockwise quarter turns.
local function piece_tile(name, r, x, z)
	for _ = 1, r do x, z = z, Maze.PIECE - 1 - x end
	return Maze.PIECES[name][z + 1]:sub(x + 1, x + 1)
end

local function links(rng)
	local n = Maze.CELLS
	local open, seen = {}, { [0] = true }
	for i = 0, n * n - 1 do open[i] = {} end
	local function neighbours(i)
		local out = {}
		for _, side in ipairs(SIDES) do
			local x, z = i % n + STEP[side][1], math.floor(i / n) + STEP[side][2]
			if x >= 0 and x < n and z >= 0 and z < n then out[#out + 1] = { side = side, i = z * n + x } end
		end
		return out
	end
	local function join(a, b) open[a][b.side] = true; open[b.i][OPPOSITE[b.side]] = true end

	-- spanning tree (every cell reachable) ...
	local stack = { 0 }
	while #stack > 0 do
		local here, fresh = stack[#stack], {}
		for _, nb in ipairs(neighbours(here)) do
			if not seen[nb.i] then fresh[#fresh + 1] = nb end
		end
		if #fresh == 0 then
			stack[#stack] = nil
		else
			local nb = rng:pick(fresh)
			join(here, nb)
			seen[nb.i] = true
			stack[#stack + 1] = nb.i
		end
	end
	-- ... plus some loops
	local shut = {}
	for i = 0, n * n - 1 do
		for _, nb in ipairs(neighbours(i)) do
			if nb.i > i and not open[i][nb.side] then shut[#shut + 1] = { a = i, b = nb } end
		end
	end
	shut = rng:shuffle(shut)
	for k = 1, math.min(Maze.EXTRA_LINKS, #shut) do join(shut[k].a, shut[k].b) end
	return open
end

-- rng: a unchie Rng stream made from the round's seed.
function Maze.generate(rng)
	local size = Maze.SIZE
	local maze = { size = size, wall = {}, pieces = {}, lanterns = {} }
	for i = 0, size * size - 1 do maze.wall[i] = true end

	local open = links(rng)
	for c = 0, Maze.CELLS * Maze.CELLS - 1 do
		local cx, cz = c % Maze.CELLS, math.floor(c / Maze.CELLS)
		local name, r = piece_for(open[c])
		maze.pieces[#maze.pieces + 1] = { name = name, rotation = r, x = cx, z = cz }
		for z = 0, Maze.PIECE - 1 do
			for x = 0, Maze.PIECE - 1 do
				if piece_tile(name, r, x, z) == "." then
					maze.wall[(1 + cz * Maze.PIECE + z) * size + 1 + cx * Maze.PIECE + x] = nil
				end
			end
		end
	end

	-- Lanterns sit in wall tiles that face a corridor, spread apart.
	local faces = {}
	for z = 1, size - 2 do
		for x = 1, size - 2 do
			local w = maze.wall
			if w[z * size + x] and not (w[z * size + x - 1] and w[z * size + x + 1]
				and w[(z - 1) * size + x] and w[(z + 1) * size + x]) then
				faces[#faces + 1] = { x = x, z = z }
			end
		end
	end
	for _, f in ipairs(rng:shuffle(faces)) do
		if #maze.lanterns >= Maze.LANTERNS then break end
		local far = true
		for _, l in ipairs(maze.lanterns) do
			if (l.x - f.x) ^ 2 + (l.z - f.z) ^ 2 < 81 then far = false end
		end
		if far then maze.lanterns[#maze.lanterns + 1] = f end
	end
	return maze
end

-- Centre of piece cell number c (0-based), in tile units.
function Maze.cell_centre(c)
	local cx, cz = c % Maze.CELLS, math.floor(c / Maze.CELLS)
	return 1 + cx * Maze.PIECE + 2.5, 1 + cz * Maze.PIECE + 2.5
end

return Maze
