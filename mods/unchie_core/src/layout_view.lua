-- Read-side of a generated layout (methods on the object returned by Layout.generate).
-- See docs/WORLDGEN.md. Pure logic. Takes Seed: `local LayoutView = load("layout_view")(Seed)`.

return function(Seed)
	local LayoutView = {}
	LayoutView.__index = LayoutView

	local floor = math.floor

	-- ---------------------------------------------------------------- reading a layout
	-- Public data: seed, attempt, cols, rows, chunk_size, cells (row-major list). Cells have
	--   x, z (0-based), chunk, rotation (0..3), sockets (after rotation), fixed, data, seed.
	-- `cell.seed` depends only on (layout seed, x, z): use Rng.new(cell.seed) to fill a chunk's
	-- contents so they never depend on generation order. Treat cells and `data` as read-only.

	function LayoutView:get(x, z)
		if x < 0 or x >= self.cols or z < 0 or z >= self.rows then
			return nil
		end
		return self.cells[z * self.cols + x + 1]
	end

	-- for cell in layout:each() do ... end   (row-major: z outer, x inner)
	function LayoutView:each()
		local i = 0
		return function()
			i = i + 1
			return self.cells[i]
		end
	end

	-- { [chunk name] = how many times it appears }
	function LayoutView:counts()
		local out = {}
		for _, cell in ipairs(self.cells) do
			out[cell.chunk] = (out[cell.chunk] or 0) + 1
		end
		return out
	end

	-- Compact text identity of the map ("a@0,b@1|c@0,a@3" = rows separated by "|"). Equal
	-- signatures mean identical layouts. Handy in logs and tests.
	function LayoutView:signature()
		local rows = {}
		for z = 0, self.rows - 1 do
			local row = {}
			for x = 0, self.cols - 1 do
				local c = self:get(x, z)
				row[#row + 1] = c.chunk .. "@" .. c.rotation
			end
			rows[#rows + 1] = table.concat(row, ",")
		end
		return table.concat(rows, "|")
	end

	function LayoutView:checksum()
		return Seed.hash_string(self:signature())
	end

	-- World position (x, z) of the lowest corner of chunk cell (x, z), given the layout's origin.
	-- origin = { x = ..., z = ... } (default 0, 0).
	function LayoutView:world_origin(x, z, origin)
		origin = origin or { x = 0, z = 0 }
		return { x = origin.x + x * self.chunk_size, z = origin.z + z * self.chunk_size }
	end

	-- Which cell contains world position (wx, wz)? Returns cell, local_x, local_z (0-based offsets
	-- inside the chunk), or nil if the position is outside the layout.
	function LayoutView:locate(wx, wz, origin)
		origin = origin or { x = 0, z = 0 }
		local size = self.chunk_size
		local cx = floor((wx - origin.x) / size)
		local cz = floor((wz - origin.z) / size)
		local cell = self:get(cx, cz)
		if not cell then
			return nil
		end
		return cell, (wx - origin.x) - cx * size, (wz - origin.z) - cz * size
	end

	return LayoutView
end
