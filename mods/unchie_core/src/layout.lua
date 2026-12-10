-- Layout generation: assembles a map from pre-made chunks under a ruleset and a seed.
-- See docs/WORLDGEN.md. Pure logic. Takes its deps from api.lua:
--   local Layout = load("layout")(Seed, Rng, Ruleset, LayoutView)
--
-- The result is a pure function of (chunk library, ruleset, seed): same inputs, same layout, on every
-- machine, in any order of calls. The solver is a depth-first search with backtracking whose choices
-- are drawn from a seeded stream; if one attempt dead-ends (or exceeds max_steps) the next attempt
-- uses a derived seed, up to ruleset.max_attempts.

return function(Seed, Rng, Ruleset, LayoutView)
	local Layout = {}

	local floor = math.floor

	local SIDES = { "n", "e", "s", "w" }
	local DIRS = {
		{ key = "n", dx = 0, dz = -1, opp = "s" },
		{ key = "e", dx = 1, dz = 0, opp = "w" },
		{ key = "s", dx = 0, dz = 1, opp = "n" },
		{ key = "w", dx = -1, dz = 0, opp = "e" },
	}

	-- Do two touching sockets fit? A missing socket or "*" fits anything.
	local function fits(a, b)
		return a == nil or b == nil or a == "*" or b == "*" or a == b
	end

	-- Sockets after turning a chunk r quarter-turns clockwise (n -> e -> s -> w -> n).
	local function rotate(sockets, r)
		local out = {}
		for i, side in ipairs(SIDES) do
			out[side] = sockets[SIDES[((i - 1 - r) % 4) + 1]]
		end
		return out
	end

	local function variants_of(def)
		local list = {}
		for _, r in ipairs(def.rotations) do
			list[#list + 1] = {
				chunk = def.name, rotation = r, sockets = rotate(def.sockets, r),
				weight = def.weight / #def.rotations, -- rotating does not make a chunk more common
			}
		end
		return list
	end

	-- ---------------------------------------------------------------- generation

	-- chunks: a Chunks library. raw_ruleset: see Ruleset. seed: anything Seed.normalize accepts.
	-- Returns a layout object, or nil + an error code:
	--   "empty_seed"/"invalid_seed", any Ruleset error, "fixed_conflict", or "no_valid_layout".
	function Layout.generate(chunks, raw_ruleset, seed)
		local base, serr = Seed.normalize(seed)
		if base == nil then
			return nil, serr
		end
		local rs, rerr = Ruleset.normalize(raw_ruleset, chunks)
		if not rs then
			return nil, rerr
		end

		local cols, rows = rs.cols, rs.rows
		local total = cols * rows
		local max_steps = rs.max_steps

		local variants = {}
		for _, name in ipairs(rs.pool) do
			for _, v in ipairs(variants_of(chunks:get(name))) do
				variants[#variants + 1] = v
			end
		end

		local fixed_grid = {}
		for _, f in ipairs(rs.fixed) do
			fixed_grid[f.z * cols + f.x + 1] = {
				x = f.x, z = f.z, chunk = f.chunk, rotation = f.rotation, fixed = true,
				sockets = rotate(chunks:get(f.chunk).sockets, f.rotation),
			}
		end

		-- Does a cell with `sockets` fit at (x, z) next to what is already in `grid` and the border?
		local function sockets_fit(grid, x, z, sockets)
			for _, d in ipairs(DIRS) do
				local nx, nz = x + d.dx, z + d.dz
				if nx < 0 or nx >= cols or nz < 0 or nz >= rows then
					if rs.border and not fits(sockets[d.key], rs.border) then
						return false
					end
				else
					local nb = grid[nz * cols + nx + 1]
					if nb and not fits(sockets[d.key], nb.sockets[d.opp]) then
						return false
					end
				end
			end
			return true
		end

		local function repeats_neighbour(grid, x, z, name)
			for _, d in ipairs(DIRS) do
				local nx, nz = x + d.dx, z + d.dz
				if nx >= 0 and nx < cols and nz >= 0 and nz < rows then
					local nb = grid[nz * cols + nx + 1]
					if nb and nb.chunk == name then
						return true
					end
				end
			end
			return false
		end

		-- Pinned chunks must fit each other and the border; this does not depend on the seed.
		for idx, cell in pairs(fixed_grid) do
			if not sockets_fit(fixed_grid, cell.x, cell.z, cell.sockets) then
				return nil, "fixed_conflict"
			end
			if rs.no_adjacent_repeat and repeats_neighbour(fixed_grid, cell.x, cell.z, cell.chunk) then
				return nil, "fixed_conflict"
			end
		end

		local function is_connected(grid)
			local kind = rs.connected
			if not kind then
				return true
			end
			local seen, queue, head = { [1] = true }, { 1 }, 1
			while head <= #queue do
				local idx = queue[head]
				head = head + 1
				local x, z = (idx - 1) % cols, floor((idx - 1) / cols)
				local cell = grid[idx]
				for _, d in ipairs(DIRS) do
					local nx, nz = x + d.dx, z + d.dz
					if cell.sockets[d.key] == kind and nx >= 0 and nx < cols and nz >= 0 and nz < rows then
						local nidx = nz * cols + nx + 1
						if not seen[nidx] and grid[nidx].sockets[d.opp] == kind then
							seen[nidx] = true
							queue[#queue + 1] = nidx
						end
					end
				end
			end
			return #queue == total
		end

		local function weight_of(variant)
			return variant.weight
		end

		-- One search attempt. Returns a grid (index = z*cols + x + 1) or nil.
		local function attempt(k)
			local rng = Rng.new(Seed.derive(base, "attempt", k))
			local grid, counts = {}, {}
			for idx, cell in pairs(fixed_grid) do
				grid[idx] = cell
				counts[cell.chunk] = (counts[cell.chunk] or 0) + 1
			end

			local free = {}
			for z = 0, rows - 1 do
				for x = 0, cols - 1 do
					if not grid[z * cols + x + 1] then
						free[#free + 1] = { x = x, z = z }
					end
				end
			end

			-- Minimum counts still owed; must always fit in the cells that are left.
			local deficit = 0
			for name, lim in pairs(rs.limits) do
				deficit = deficit + math.max(0, lim.min - (counts[name] or 0))
			end

			local function prepare(i)
				if deficit > #free - i + 1 then
					return nil
				end
				local cell = free[i]
				local cands = {}
				for _, v in ipairs(variants) do
					local lim = rs.limits[v.chunk]
					if (not lim or (counts[v.chunk] or 0) < lim.max)
						and sockets_fit(grid, cell.x, cell.z, v.sockets)
						and not (rs.no_adjacent_repeat and repeats_neighbour(grid, cell.x, cell.z, v.chunk)) then
						cands[#cands + 1] = v
					end
				end
				return { cell = cell, cands = cands }
			end

			local function apply(frame, v)
				local cell = frame.cell
				local lim = rs.limits[v.chunk]
				frame.before = counts[v.chunk] or 0
				frame.dec = (lim and frame.before < lim.min) and 1 or 0
				frame.idx = cell.z * cols + cell.x + 1
				grid[frame.idx] = {
					x = cell.x, z = cell.z, chunk = v.chunk, rotation = v.rotation,
					sockets = v.sockets, fixed = false,
				}
				counts[v.chunk] = frame.before + 1
				deficit = deficit - frame.dec
				frame.v = v
			end

			local function unapply(frame)
				grid[frame.idx] = nil
				counts[frame.v.chunk] = frame.before
				deficit = deficit + frame.dec
				frame.v = nil
			end

			local frames = {}
			local n = #free
			local i = 1
			local steps = 0
			if n > 0 then
				frames[1] = prepare(1)
			end

			while true do
				steps = steps + 1
				if steps > max_steps then
					return nil
				end
				if i > n then
					if deficit == 0 then
						return grid
					end
					-- finished the cells but a minimum count is unmet: undo the last choice.
					i = i - 1
					if i < 1 then
						return nil
					end
					unapply(frames[i])
				else
					local f = frames[i]
					if f and #f.cands > 0 then
						local v, idx = rng:weighted(f.cands, weight_of)
						table.remove(f.cands, idx)
						apply(f, v)
						i = i + 1
						if i <= n then
							frames[i] = prepare(i)
						end
					else
						frames[i] = nil
						i = i - 1
						if i < 1 then
							return nil
						end
						unapply(frames[i])
					end
				end
			end
		end

		for k = 1, rs.max_attempts do
			local grid = attempt(k)
			if grid and is_connected(grid) then
				local cells = {}
				for z = 0, rows - 1 do
					for x = 0, cols - 1 do
						local p = grid[z * cols + x + 1]
						cells[#cells + 1] = {
							x = x, z = z, chunk = p.chunk, rotation = p.rotation, sockets = p.sockets,
							fixed = p.fixed, data = chunks:get(p.chunk).data,
							seed = Seed.derive(base, "cell", x, z),
						}
					end
				end
				return setmetatable({
					seed = base, attempt = k, cols = cols, rows = rows,
					chunk_size = rs.chunk_size, cells = cells,
				}, LayoutView)
			end
		end
		return nil, "no_valid_layout"
	end

	return Layout
end
