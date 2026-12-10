-- Seeds and deterministic random numbers: the same seed must always mean the same map.
-- Uses only the public API (unchie.core.Seed / Rng / Noise).

local H = dofile(UNCHIE_ROOT .. "tests/support/harness.lua")

local core = H.load_core()
local Seed, Rng, Noise = core.Seed, core.Rng, core.Noise

local function draw(rng, n, count)
	local out = {}
	for i = 1, count do out[i] = rng:int(n) end
	return out
end

describe("Seeds: what a person types becomes a stable number", function()
	it("a number and the same number typed as text are the same seed", function()
		expect_equal(Seed.normalize(12345), Seed.normalize("12345"))
		expect_equal(Seed.normalize("12345"), 12345)
	end)

	it("surrounding spaces in typed text do not change the seed", function()
		expect_equal(Seed.normalize("  my seed "), Seed.normalize("my seed"))
	end)

	it("text seeds are stable, and different texts give different seeds", function()
		expect_equal(Seed.normalize("hello"), Seed.normalize("hello"))
		expect_true(Seed.normalize("hello") ~= Seed.normalize("hellp"))
	end)

	it("negative numbers are accepted and wrap into the valid range", function()
		local s = Seed.normalize(-1)
		expect_true(s >= 0 and s < Seed.RANGE)
	end)

	it("a blank seed is reported as empty, not silently turned into something", function()
		expect_equal(select(2, Seed.normalize("")), "empty_seed")
		expect_equal(select(2, Seed.normalize("   ")), "empty_seed")
		expect_equal(select(2, Seed.normalize(nil)), "empty_seed")
	end)

	it("fractions, infinities, tables and very long text are invalid", function()
		expect_equal(select(2, Seed.normalize(1.5)), "invalid_seed")
		expect_equal(select(2, Seed.normalize(math.huge)), "invalid_seed")
		expect_equal(select(2, Seed.normalize({})), "invalid_seed")
		expect_equal(select(2, Seed.normalize(string.rep("x", 65))), "invalid_seed")
	end)
end)

describe("Seeds: scopes (server -> tournament -> game -> round)", function()
	it("the same parent and labels always give the same child seed", function()
		expect_equal(Seed.derive(7, "game", "a:b"), Seed.derive(7, "game", "a:b"))
	end)

	it("different labels give different child seeds", function()
		expect_true(Seed.derive(7, "round", 1) ~= Seed.derive(7, "round", 2))
		expect_true(Seed.derive(7, "game", "a:b") ~= Seed.derive(7, "game", "a:c"))
	end)

	it("label order matters", function()
		expect_true(Seed.derive(7, "x", "y") ~= Seed.derive(7, "y", "x"))
	end)

	it("different parents give different children for the same label", function()
		expect_true(Seed.derive(1, "round", 1) ~= Seed.derive(2, "round", 1))
	end)

	it("deriving through steps equals deriving all labels at once", function()
		expect_equal(Seed.derive(Seed.derive(7, "a"), "b"), Seed.derive(7, "a", "b"))
	end)

	it("labels that are not strings or whole numbers are refused", function()
		expect_error(function() Seed.derive(7, {}) end, "labels")
		expect_error(function() Seed.derive(7, 1.5) end, "labels")
	end)
end)

describe("Random streams: repeatable, independent, and well behaved", function()
	it("the same seed gives the same sequence", function()
		expect_equal(draw(Rng.new(123), 1000, 50), draw(Rng.new(123), 1000, 50))
	end)

	it("different seeds give different sequences", function()
		expect_true(not pcall(expect_equal, draw(Rng.new(1), 1000, 20), draw(Rng.new(2), 1000, 20)))
	end)

	it("a text seed and its normalised number drive the same stream", function()
		expect_equal(draw(Rng.new("hello"), 100, 20), draw(Rng.new(Seed.normalize("hello")), 100, 20))
	end)

	it("a forked stream does not depend on how much the parent was used", function()
		local fresh = Rng.new(5)
		local used = Rng.new(5)
		draw(used, 10, 100)
		expect_equal(draw(fresh:fork("cell", 1, 2), 1000, 10), draw(used:fork("cell", 1, 2), 1000, 10))
	end)

	it("a stream for a cell depends only on the seed and the coordinates, not on order", function()
		local first = {}
		for x = 1, 5 do first[x] = Rng.at(9, "cell", x, 3):int(1000000) end
		local backwards = {}
		for x = 5, 1, -1 do backwards[x] = Rng.at(9, "cell", x, 3):int(1000000) end
		expect_equal(first, backwards)
	end)

	it("int(n) stays in 1..n and reaches every value", function()
		local rng = Rng.new(11)
		local seen = {}
		for _ = 1, 600 do
			local v = rng:int(6)
			expect_true(v >= 1 and v <= 6 and v == math.floor(v), "out of range: " .. tostring(v))
			seen[v] = true
		end
		for v = 1, 6 do expect_true(seen[v], "never produced " .. v) end
	end)

	it("int(1) is always 1, and int(0) is a programmer error", function()
		expect_equal(Rng.new(3):int(1), 1)
		expect_error(function() Rng.new(3):int(0) end, "n must be")
	end)

	it("range(lo, hi) includes both ends and nothing outside", function()
		local rng = Rng.new(21)
		local seen = {}
		for _ = 1, 300 do
			local v = rng:range(-2, 2)
			expect_true(v >= -2 and v <= 2)
			seen[v] = true
		end
		for v = -2, 2 do expect_true(seen[v], "never produced " .. v) end
	end)

	it("results are spread evenly (no value is badly over- or under-used)", function()
		local rng = Rng.new(2024)
		local counts = {}
		for v = 1, 6 do counts[v] = 0 end
		for _ = 1, 6000 do
			local v = rng:int(6)
			counts[v] = counts[v] + 1
		end
		for v = 1, 6 do
			expect_true(counts[v] > 850 and counts[v] < 1150, ("value %d came up %d times"):format(v, counts[v]))
		end
	end)

	it("neighbouring seeds do not produce correlated streams", function()
		-- first value of seeds 0..999 should itself look spread out
		local buckets = {}
		for b = 1, 10 do buckets[b] = 0 end
		for s = 0, 999 do
			local b = Rng.new(s):int(10)
			buckets[b] = buckets[b] + 1
		end
		for b = 1, 10 do
			expect_true(buckets[b] > 60 and buckets[b] < 140, ("bucket %d has %d"):format(b, buckets[b]))
		end
	end)

	it("weighted() never picks a zero-weight item and follows the weights", function()
		local rng = Rng.new(31)
		local items = { { n = "never", w = 0 }, { n = "rare", w = 1 }, { n = "common", w = 9 } }
		local counts = { never = 0, rare = 0, common = 0 }
		for _ = 1, 2000 do
			local item = rng:weighted(items, function(i) return i.w end)
			counts[item.n] = counts[item.n] + 1
		end
		expect_equal(counts.never, 0)
		expect_true(counts.common > counts.rare * 5, "common should be far more frequent")
		expect_true(counts.rare > 100, "rare should still appear")
	end)

	it("weighted() on an empty list or all-zero weights gives nothing", function()
		local rng = Rng.new(1)
		expect_equal(rng:weighted({}, function() return 1 end), nil)
		expect_equal(rng:weighted({ 1, 2 }, function() return 0 end), nil)
	end)

	it("weighted() refuses negative weights", function()
		expect_error(function() Rng.new(1):weighted({ 1 }, function() return -1 end) end, "weights")
	end)

	it("shuffle() returns a permutation and leaves the original list alone", function()
		local input = { 1, 2, 3, 4, 5, 6, 7, 8 }
		local out = Rng.new(8):shuffle(input)
		expect_equal(input, { 1, 2, 3, 4, 5, 6, 7, 8 })
		local sorted = {}
		for i, v in ipairs(out) do sorted[i] = v end
		table.sort(sorted)
		expect_equal(sorted, { 1, 2, 3, 4, 5, 6, 7, 8 })
	end)

	it("pick() of an empty list is nil", function()
		expect_equal(Rng.new(1):pick({}), nil)
	end)

	it("as_fn() gives the rng(n) -> 1..n shape that minigames receive as ctx.rng", function()
		local f = Rng.new(4):as_fn()
		for _ = 1, 50 do
			local v = f(10)
			expect_true(v >= 1 and v <= 10)
		end
		expect_equal(draw(Rng.new(4), 10, 5), (function()
			local g, out = Rng.new(4):as_fn(), {}
			for i = 1, 5 do out[i] = g(10) end
			return out
		end)())
	end)

	it("an invalid seed is refused loudly", function()
		expect_error(function() Rng.new({}) end, "invalid_seed")
		expect_error(function() Rng.new("") end, "empty_seed")
	end)
end)

describe("Saved seeds keep their meaning (pinned values)", function()
	-- If one of these fails, the generation algorithm changed and every map made from a saved seed
	-- would change with it. Do not 'fix' the numbers: restore the algorithm, or treat it as a
	-- deliberate, announced breaking change (docs/WORLDGEN.md, "Determinism contract").
	it("hashing and derivation give the known numbers", function()
		expect_equal(Seed.mix(1), 3547937850)
		expect_equal(Seed.hash_string("hello"), 2139751865)
		expect_equal(Seed.derive(12345, "game", "a:b"), 2537214094)
		expect_equal(Seed.derive(12345, "round", 3, "a:b"), 293315484)
	end)

	it("a stream gives the known numbers", function()
		expect_equal(draw(Rng.new(12345), 1000, 8), { 697, 586, 22, 29, 313, 976, 894, 645 })
		expect_equal(Rng.new(99):shuffle({ 1, 2, 3, 4, 5, 6, 7, 8 }), { 4, 3, 1, 6, 7, 5, 8, 2 })
	end)

	it("noise gives the known numbers", function()
		expect_equal(string.format("%.8f", Noise.value2(5, 1.5, 2.25)), "0.43752322")
		expect_equal(string.format("%.8f", Noise.value2(5, -3.3, 7.7)), "0.67786178")
		expect_equal(string.format("%.8f", Noise.fbm2(5, 100.5, -20.25)), "0.66064817")
	end)
end)

describe("Noise: a value for every coordinate, independent of order", function()
	it("is always in [0, 1)", function()
		for i = -20, 20 do
			local v = Noise.value2(3, i * 0.37, i * -1.13)
			expect_true(v >= 0 and v < 1, "value2 out of range: " .. v)
			local f = Noise.fbm2(3, i * 5.1, i * 2.7)
			expect_true(f >= 0 and f < 1, "fbm2 out of range: " .. f)
		end
	end)

	it("gives the same value every time for the same seed and position", function()
		expect_equal(Noise.value2(9, 12.5, -3.25), Noise.value2(9, 12.5, -3.25))
		expect_equal(Noise.fbm2(9, 12.5, -3.25, { octaves = 5 }), Noise.fbm2(9, 12.5, -3.25, { octaves = 5 }))
	end)

	it("changes with the seed", function()
		expect_true(Noise.value2(1, 4.5, 4.5) ~= Noise.value2(2, 4.5, 4.5))
	end)

	it("is smooth: a tiny step never causes a big jump", function()
		for i = 0, 200 do
			local x = i * 0.1
			local a, b = Noise.value2(6, x, 1.5), Noise.value2(6, x + 0.01, 1.5)
			expect_true(math.abs(a - b) < 0.1, ("jump of %f at x=%f"):format(math.abs(a - b), x))
		end
	end)

	it("octave settings are checked", function()
		expect_error(function() Noise.fbm2(1, 0, 0, { octaves = 0 }) end, "octaves")
		expect_error(function() Noise.fbm2(1, 0, 0, { scale = 0 }) end, "scale")
	end)
end)
