-- Map layouts: assembled from pre-made chunks under rules, deterministically from a seed.
-- Uses only the public API: session.chunks (register), session.worldgen.generate, and the
-- layout's documented fields/methods. Chunks here are FAKE (tests/fixtures/chunks.lua).

local H = dofile(UNCHIE_ROOT .. "tests/support/harness.lua")
local C = dofile(UNCHIE_ROOT .. "tests/fixtures/chunks.lua")

local function new()
	local s = H.new_session()
	C.register_basic(s.chunks)
	return s
end

local function gen(s, rules, seed)
	local layout, err = s.worldgen.generate(rules, seed)
	return layout, err
end

local function ok(s, rules, seed)
	local layout, err = gen(s, rules, seed)
	return assert(layout, "generation failed: " .. tostring(err))
end

local DIRS = {
	{ "n", 0, -1, "s" }, { "e", 1, 0, "w" }, { "s", 0, 1, "n" }, { "w", -1, 0, "e" },
}

local function compatible(a, b)
	return a == nil or b == nil or a == "*" or b == "*" or a == b
end

describe("Layouts are repeatable", function()
	it("the same seed gives the identical layout, every time", function()
		local s = new()
		local rules = { cols = 6, rows = 6 }
		expect_equal(ok(s, rules, 42):signature(), ok(s, rules, 42):signature())
	end)

	it("a separate server with the same chunks and seed makes the same map", function()
		local a, b = new(), new()
		local rules = { cols = 5, rows = 5, no_adjacent_repeat = true }
		expect_equal(ok(a, rules, "tournament 7"):signature(), ok(b, rules, "tournament 7"):signature())
		expect_equal(ok(a, rules, "tournament 7"):checksum(), ok(b, rules, "tournament 7"):checksum())
	end)

	it("a seed typed as text and as the matching number make the same map", function()
		local s = new()
		local rules = { cols = 4, rows = 4 }
		expect_equal(ok(s, rules, "314"):signature(), ok(s, rules, 314):signature())
	end)

	it("different seeds make different maps (across a sample of seeds)", function()
		local s = new()
		local seen, distinct = {}, 0
		for seed = 1, 20 do
			local sig = ok(s, { cols = 5, rows = 5 }, seed):signature()
			if not seen[sig] then
				seen[sig] = true
				distinct = distinct + 1
			end
		end
		expect_true(distinct >= 19, "only " .. distinct .. " distinct maps out of 20 seeds")
	end)

	it("registering chunks in a different order does not change the map", function()
		local a = H.new_session()
		C.register_basic(a.chunks)
		local b = H.new_session()
		local names = a.chunks:list()
		for i = #names, 1, -1 do
			local def = a.chunks:get(names[i])
			b.chunks:register({ name = def.name, author = def.author, weight = def.weight,
				sockets = def.sockets, rotations = def.rotations, data = def.data })
		end
		local rules = { cols = 6, rows = 6 }
		expect_equal(ok(a, rules, 77):signature(), ok(b, rules, 77):signature())
	end)

	it("a chunk's own seed depends only on the layout seed and its position", function()
		local s = new()
		local one = ok(s, { cols = 4, rows = 4 }, 5)
		local other = ok(s, { cols = 7, rows = 3, no_adjacent_repeat = true }, 5)
		expect_equal(one:get(2, 1).seed, other:get(2, 1).seed)
		expect_true(one:get(2, 1).seed ~= one:get(1, 2).seed)
		expect_true(one:get(2, 1).seed ~= ok(s, { cols = 4, rows = 4 }, 6):get(2, 1).seed)
	end)
end)

describe("Layouts follow the rules", function()
	it("every cell of the grid is filled with a registered chunk", function()
		local s = new()
		local layout = ok(s, { cols = 7, rows = 5 }, 3)
		expect_equal(layout.cols, 7)
		expect_equal(layout.rows, 5)
		local n = 0
		for cell in layout:each() do
			n = n + 1
			expect_true(s.chunks:has(cell.chunk), "unknown chunk " .. cell.chunk)
		end
		expect_equal(n, 35)
	end)

	it("touching sides always carry matching sockets", function()
		local s = H.new_session()
		s.chunks:register(C.open("fixture:open"))
		s.chunks:register(C.wall("fixture:wall"))
		s.chunks:register(C.corridor("fixture:corridor"))
		s.chunks:register(C.dead_end("fixture:dead_end"))
		for seed = 1, 15 do
			local layout = ok(s, { cols = 6, rows = 6, max_attempts = 200 }, seed)
			for cell in layout:each() do
				for _, d in ipairs(DIRS) do
					local nb = layout:get(cell.x + d[2], cell.z + d[3])
					if nb then
						expect_true(compatible(cell.sockets[d[1]], nb.sockets[d[4]]),
							("seed %d: (%d,%d)%s vs (%d,%d)"):format(seed, cell.x, cell.z, d[1], nb.x, nb.z))
					end
				end
			end
		end
	end)

	it("the border rule keeps outward-facing sides matching the border socket", function()
		local s = H.new_session()
		s.chunks:register(C.open("fixture:open"))
		s.chunks:register(C.wall("fixture:wall"))
		s.chunks:register(C.corridor("fixture:corridor"))
		for seed = 1, 10 do
			local layout = ok(s, { cols = 5, rows = 4, border = "wall", max_attempts = 200 }, seed)
			for cell in layout:each() do
				if cell.z == 0 then expect_equal(cell.sockets.n, "wall") end
				if cell.z == layout.rows - 1 then expect_equal(cell.sockets.s, "wall") end
				if cell.x == 0 then expect_equal(cell.sockets.w, "wall") end
				if cell.x == layout.cols - 1 then expect_equal(cell.sockets.e, "wall") end
			end
		end
	end)

	it("rotated chunks have their sockets turned, and neighbours line up with them", function()
		local s = H.new_session()
		s.chunks:register(C.corridor("fixture:corridor"))
		-- A corridor is open north/south. Pinned turned a quarter-turn, it is open east/west, so
		-- the only way its neighbours can fit is to be turned the same way.
		local layout = ok(s, { cols = 3, rows = 1, fixed = { { x = 0, z = 0, chunk = "fixture:corridor", rotation = 1 } } }, 1)
		for cell in layout:each() do
			expect_equal(cell.rotation, 1, "cell " .. cell.x)
			expect_equal(cell.sockets.e, "open")
			expect_equal(cell.sockets.w, "open")
			expect_equal(cell.sockets.n, "wall")
			expect_equal(cell.sockets.s, "wall")
		end
	end)

	it("a chunk that may rotate is not more common just because it has more rotations", function()
		local s = H.new_session()
		s.chunks:register(C.free("fixture:plain", 1))
		local spinner = C.free("fixture:spinner", 1)
		spinner.rotations = { 0, 1, 2, 3 }
		s.chunks:register(spinner)
		local plain, spin = 0, 0
		for seed = 1, 30 do
			local c = ok(s, { cols = 6, rows = 6 }, seed):counts()
			plain = plain + (c["fixture:plain"] or 0)
			spin = spin + (c["fixture:spinner"] or 0)
		end
		expect_true(math.abs(plain - spin) < 0.2 * (plain + spin), ("plain %d vs spinner %d"):format(plain, spin))
	end)

	it("limits: a chunk never appears more than max times", function()
		local s = new()
		for seed = 1, 10 do
			local layout = ok(s, { cols = 6, rows = 6, limits = { ["fixture:open_a"] = { max = 3 } } }, seed)
			expect_true((layout:counts()["fixture:open_a"] or 0) <= 3)
		end
	end)

	it("limits: a chunk appears at least min times, even if it is rare", function()
		local s = new()
		s.chunks:register(C.free("fixture:treasure", 0.01))
		for seed = 1, 10 do
			local layout = ok(s, { cols = 5, rows = 5, limits = { ["fixture:treasure"] = { min = 2, max = 2 } } }, seed)
			expect_equal(layout:counts()["fixture:treasure"], 2)
		end
	end)

	it("fixed chunks are exactly where the rules pin them", function()
		local s = new()
		s.chunks:register(C.open("fixture:spawn"))
		local rules = { cols = 5, rows = 5, pool = { "fixture:open_a", "fixture:open_b" },
			fixed = { { x = 2, z = 2, chunk = "fixture:spawn" }, { x = 0, z = 4, chunk = "fixture:spawn" } } }
		for seed = 1, 8 do
			local layout = ok(s, rules, seed)
			expect_equal(layout:get(2, 2).chunk, "fixture:spawn")
			expect_true(layout:get(2, 2).fixed)
			expect_equal(layout:get(0, 4).chunk, "fixture:spawn")
			expect_true(not layout:get(1, 1).fixed)
			expect_equal(layout:counts()["fixture:spawn"], 2)
		end
	end)

	it("fixed chunks need not be in the random pool", function()
		local s = new()
		s.chunks:register(C.open("fixture:spawn"))
		local layout = ok(s, { cols = 3, rows = 3, pool = { "fixture:open_a" },
			fixed = { { x = 1, z = 1, chunk = "fixture:spawn" } } }, 4)
		expect_equal(layout:counts()["fixture:spawn"], 1)
		expect_equal(layout:counts()["fixture:open_a"], 8)
	end)

	it("no_adjacent_repeat: touching cells never hold the same chunk", function()
		local s = new()
		for seed = 1, 10 do
			local layout = ok(s, { cols = 6, rows = 6, no_adjacent_repeat = true }, seed)
			for cell in layout:each() do
				for _, d in ipairs(DIRS) do
					local nb = layout:get(cell.x + d[2], cell.z + d[3])
					if nb then expect_true(nb.chunk ~= cell.chunk) end
				end
			end
		end
	end)

	it("the pool restricts which chunks may be drawn", function()
		local s = new()
		local layout = ok(s, { cols = 6, rows = 6, pool = { "fixture:free_a", "fixture:free_b" } }, 9)
		for cell in layout:each() do
			expect_true(cell.chunk == "fixture:free_a" or cell.chunk == "fixture:free_b")
		end
	end)

	it("weights matter: a heavy chunk is used far more than a light one", function()
		local s = H.new_session()
		s.chunks:register(C.free("fixture:heavy", 20))
		s.chunks:register(C.free("fixture:light", 1))
		local counts = { heavy = 0, light = 0 }
		for seed = 1, 20 do
			local c = ok(s, { cols = 6, rows = 6 }, seed):counts()
			counts.heavy = counts.heavy + (c["fixture:heavy"] or 0)
			counts.light = counts.light + (c["fixture:light"] or 0)
		end
		expect_true(counts.heavy > counts.light * 8, ("heavy %d vs light %d"):format(counts.heavy, counts.light))
		expect_true(counts.light > 0, "light chunk should still appear sometimes")
	end)

	it("connected: every cell can be reached through open sides", function()
		local s = H.new_session()
		s.chunks:register(C.open("fixture:open"))
		s.chunks:register(C.wall("fixture:wall"))
		s.chunks:register(C.corridor("fixture:corridor"))
		for seed = 1, 10 do
			local layout = ok(s, { cols = 5, rows = 5, connected = "open", max_attempts = 300 }, seed)
			local seen, queue, head = { ["0,0"] = true }, { { 0, 0 } }, 1
			while head <= #queue do
				local x, z = queue[head][1], queue[head][2]
				head = head + 1
				local cell = layout:get(x, z)
				for _, d in ipairs(DIRS) do
					local nb = layout:get(x + d[2], z + d[3])
					local key = (x + d[2]) .. "," .. (z + d[3])
					if nb and not seen[key] and cell.sockets[d[1]] == "open" and nb.sockets[d[4]] == "open" then
						seen[key] = true
						queue[#queue + 1] = { x + d[2], z + d[3] }
					end
				end
			end
			expect_equal(#queue, 25, "seed " .. seed .. " left part of the map unreachable")
		end
	end)

	it("a layout reports where its chunk data is, for the world adapter", function()
		local s = new()
		local cell = ok(s, { cols = 2, rows = 2 }, 1):get(0, 0)
		expect_equal(cell.data.label, cell.chunk)
	end)
end)

describe("Layouts can fail, and say why", function()
	it("rules that cannot be satisfied report no_valid_layout instead of hanging or lying", function()
		local s = H.new_session()
		s.chunks:register(C.open("fixture:open"))
		s.chunks:register(C.wall("fixture:wall"))
		-- The border wants wall sides on every outer edge, but the only wall chunk may be used once,
		-- so a 3x3 grid (8 border cells) can never be closed.
		local layout, err = gen(s, { cols = 3, rows = 3, border = "wall", max_attempts = 5,
			limits = { ["fixture:wall"] = { max = 1 } } }, 1)
		expect_equal(layout, nil)
		expect_equal(err, "no_valid_layout")
	end)

	it("pinned chunks that cannot sit next to each other are reported as a conflict", function()
		local s = H.new_session()
		s.chunks:register(C.open("fixture:open"))
		s.chunks:register(C.wall("fixture:wall"))
		local _, err = gen(s, { cols = 2, rows = 1, pool = { "fixture:open" },
			fixed = { { x = 0, z = 0, chunk = "fixture:open" }, { x = 1, z = 0, chunk = "fixture:wall" } } }, 1)
		expect_equal(err, "fixed_conflict")
	end)

	it("a missing or invalid seed is refused", function()
		local s = new()
		expect_equal(select(2, gen(s, { cols = 2, rows = 2 }, nil)), "empty_seed")
		expect_equal(select(2, gen(s, { cols = 2, rows = 2 }, 1.5)), "invalid_seed")
	end)

	it("broken rulesets are reported with a code, not a crash", function()
		local s = new()
		local function code(rules) return select(2, gen(s, rules, 1)) end
		expect_equal(code({ cols = 0, rows = 3 }), "invalid_size")
		expect_equal(code({ cols = 65, rows = 3 }), "invalid_size")
		expect_equal(code({ cols = 3 }), "invalid_size")
		expect_equal(code("nope"), "invalid_ruleset")
		expect_equal(code({ cols = 2, rows = 2, colz = 3 }), "unknown_option: colz")
		expect_equal(code({ cols = 2, rows = 2, pool = { "fixture:ghost" } }), "unknown_chunk: fixture:ghost")
		expect_equal(code({ cols = 2, rows = 2, pool = {} }), "empty_pool")
		expect_equal(code({ cols = 2, rows = 2, chunk_size = 0 }), "invalid_chunk_size")
		expect_equal(code({ cols = 2, rows = 2, border = "" }), "invalid_border")
		expect_equal(code({ cols = 2, rows = 2, limits = { ["fixture:open_a"] = { min = 5 } } }), "invalid_limits: fixture:open_a")
		expect_equal(code({ cols = 2, rows = 2, limits = { ["fixture:open_a"] = { min = 3 }, ["fixture:open_b"] = { min = 3 } } }),
			"limits_exceed_grid")
		expect_equal(code({ cols = 2, rows = 2, limits = { ["fixture:open_a"] = { min = 3, max = 1 } } }), "invalid_limits: fixture:open_a")
		expect_equal(code({ cols = 2, rows = 2, pool = { "fixture:open_a" },
			limits = { ["fixture:open_b"] = { min = 1 } } }), "limit_chunk_not_placeable: fixture:open_b")
		expect_equal(code({ cols = 2, rows = 2, fixed = { { x = 5, z = 0, chunk = "fixture:open_a" } } }), "fixed_out_of_bounds")
		expect_equal(code({ cols = 2, rows = 2, fixed = { { x = 0, z = 0, chunk = "fixture:open_a" },
			{ x = 0, z = 0, chunk = "fixture:open_b" } } }), "fixed_overlap")
		expect_equal(code({ cols = 2, rows = 2, fixed = { { x = 0, z = 0, chunk = "fixture:open_a", rotation = 1 } } }),
			"fixed_rotation_not_allowed: fixture:open_a")
	end)

	it("a big map is still generated within the search budget", function()
		local s = new()
		local layout = ok(s, { cols = 64, rows = 64, no_adjacent_repeat = true }, 2)
		expect_equal(#layout.cells, 4096)
	end)
end)

describe("Chunk definitions", function()
	it("require a human author, like minigames", function()
		local s = H.new_session()
		local def = C.open("fixture:anon")
		def.author = nil
		expect_error(function() s.chunks:register(def) end, "author")
	end)

	it("reject names that are not 'modname:chunk'", function()
		local s = H.new_session()
		expect_error(function() s.chunks:register(C.open("plain")) end, "modname:chunk_name")
	end)

	it("reject duplicates, bad weights, bad sockets and bad rotations", function()
		local s = H.new_session()
		s.chunks:register(C.open("fixture:a"))
		expect_error(function() s.chunks:register(C.open("fixture:a")) end, "already registered")
		local heavy = C.open("fixture:b")
		heavy.weight = 0
		expect_error(function() s.chunks:register(heavy) end, "weight")
		local odd = C.open("fixture:c")
		odd.sockets = { up = "open" }
		expect_error(function() s.chunks:register(odd) end, "sockets")
		local spin = C.open("fixture:d")
		spin.rotations = { 0, 5 }
		expect_error(function() s.chunks:register(spin) end, "rotations")
	end)
end)

describe("Reading a layout in world coordinates", function()
	it("converts chunk cells to world positions from a given origin", function()
		local s = new()
		local layout = ok(s, { cols = 4, rows = 4, chunk_size = 20 }, 1)
		local p = layout:world_origin(3, 2, { x = 100, z = -50 })
		expect_equal(p.x, 160)
		expect_equal(p.z, -10)
	end)

	it("finds which chunk a world position is in, and where inside it", function()
		local s = new()
		local layout = ok(s, { cols = 4, rows = 4, chunk_size = 20 }, 1)
		local cell, lx, lz = layout:locate(165, -5, { x = 100, z = -50 })
		expect_equal(cell.x, 3)
		expect_equal(cell.z, 2)
		expect_equal(lx, 5)
		expect_equal(lz, 5)
	end)

	it("negative offsets and positions past the edge are handled", function()
		local s = new()
		local layout = ok(s, { cols = 2, rows = 2, chunk_size = 10 }, 1)
		expect_equal(layout:locate(-1, 0), nil)
		expect_equal(layout:locate(20, 0), nil)
		expect_equal(layout:locate(19, 19).x, 1)
		expect_equal(layout:get(-1, 0), nil)
		expect_equal(layout:get(2, 0), nil)
	end)
end)
