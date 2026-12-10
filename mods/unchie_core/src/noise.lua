-- Coordinate-based value noise for chunk contents (heights, scatter, caves...). See docs/WORLDGEN.md.
-- Pure logic. Takes Seed (loaded by api.lua): `local Noise = load("noise")(Seed)`.
--
-- Every value is a pure function of (seed, x, z): it does not matter which chunk is generated
-- first, or whether a position is asked for twice. Output is a float in [0, 1).
-- Floats are IEEE doubles computed with + - * / only, so they agree across platforms in practice;
-- turn them into integers (math.floor) before using them as world coordinates.

return function(Seed)
	local Noise = {}
	local floor = math.floor

	local function lattice(seed, ix, iz)
		return Seed.unit(Seed.hash_ints(seed, ix, iz))
	end

	-- Smooth noise at (x, z). One lattice cell is 1 unit wide; divide coordinates to get bigger features.
	function Noise.value2(seed, x, z)
		seed = Seed.normalize(seed)
		if seed == nil then
			error("Noise.value2: invalid seed", 2)
		end
		local x0, z0 = floor(x), floor(z)
		local fx, fz = x - x0, z - z0
		local u = fx * fx * (3 - 2 * fx)
		local v = fz * fz * (3 - 2 * fz)
		local a = lattice(seed, x0, z0)
		local b = lattice(seed, x0 + 1, z0)
		local c = lattice(seed, x0, z0 + 1)
		local d = lattice(seed, x0 + 1, z0 + 1)
		local top = a + (b - a) * u
		local bottom = c + (d - c) * u
		return top + (bottom - top) * v
	end

	-- Several octaves of value2 added up (rougher, more natural). opts (all optional):
	--   scale       size of the biggest features in world units (default 16)
	--   octaves     how many layers (default 4)
	--   lacunarity  frequency multiplier per layer (default 2)
	--   gain        amplitude multiplier per layer (default 0.5)
	function Noise.fbm2(seed, x, z, opts)
		opts = opts or {}
		local scale = opts.scale or 16
		local octaves = opts.octaves or 4
		local lacunarity = opts.lacunarity or 2
		local gain = opts.gain or 0.5
		if scale <= 0 or octaves < 1 or octaves ~= floor(octaves) then
			error("Noise.fbm2: scale must be > 0 and octaves an integer >= 1", 2)
		end
		seed = Seed.normalize(seed)
		if seed == nil then
			error("Noise.fbm2: invalid seed", 2)
		end

		local sum, norm = 0, 0
		local freq, amp = 1 / scale, 1
		for i = 1, octaves do
			sum = sum + amp * Noise.value2(Seed.derive(seed, "octave", i), x * freq, z * freq)
			norm = norm + amp
			freq = freq * lacunarity
			amp = amp * gain
		end
		return sum / norm
	end

	return Noise
end
