-- Deterministic random streams for map generation. See docs/WORLDGEN.md.
-- Pure logic. Takes Seed (loaded by api.lua): `local Rng = load("rng")(Seed)`.
--
-- A stream is (seed, counter): value n is hash(seed, n). Two streams from the same seed produce the
-- same values; streams from different seeds are unrelated; and `fork`/`Rng.at` give independent
-- streams for sub-areas so that generating one chunk never disturbs another.
--
-- Public data: `rng.seed` (the normalised seed). Everything else goes through methods.

return function(Seed)
	local Rng = {}
	Rng.__index = Rng

	local floor = math.floor

	-- `seed` is anything Seed.normalize accepts. An invalid seed is a programmer error and raises.
	function Rng.new(seed)
		local s, err = Seed.normalize(seed)
		if s == nil then
			error("Rng.new: " .. tostring(err), 2)
		end
		return setmetatable({ seed = s, n = 0 }, Rng)
	end

	-- A fresh stream for a labelled sub-scope of `seed` (e.g. a chunk): Rng.at(seed, "cell", x, z).
	-- Depends only on the seed and labels, so it does not matter in which order cells are generated.
	function Rng.at(seed, ...)
		return Rng.new(Seed.derive(seed, ...))
	end

	-- Next raw value, an integer in [0, 2^32).
	function Rng:next_u32()
		self.n = self.n + 1
		return Seed.combine(self.seed, self.n)
	end

	-- Float in [0, 1).
	function Rng:float()
		return Seed.unit(self:next_u32())
	end

	-- Integer in 1..n. Same contract as `ctx.rng` in docs/MINIGAME_CONTRACT.md.
	function Rng:int(n)
		if type(n) ~= "number" or n ~= floor(n) or n < 1 then
			error("Rng:int(n): n must be an integer >= 1", 2)
		end
		return floor(self:float() * n) + 1
	end

	-- Integer in lo..hi inclusive.
	function Rng:range(lo, hi)
		if type(lo) ~= "number" or type(hi) ~= "number" or lo ~= floor(lo) or hi ~= floor(hi) or hi < lo then
			error("Rng:range(lo, hi): integers with hi >= lo required", 2)
		end
		return lo + self:int(hi - lo + 1) - 1
	end

	-- true with probability p (0 never, 1 always). Always consumes one value, so streams stay aligned.
	function Rng:chance(p)
		return self:float() < p
	end

	-- A random element of a list, or nil for an empty list (which consumes nothing).
	function Rng:pick(list)
		if #list == 0 then
			return nil
		end
		return list[self:int(#list)]
	end

	-- Picks an element with probability proportional to weight(element) (a number >= 0).
	-- Returns element, index; or nil if the list is empty or every weight is 0.
	function Rng:weighted(list, weight)
		local total = 0
		local weights = {}
		for i, item in ipairs(list) do
			local w = weight(item)
			if type(w) ~= "number" or w ~= w or w < 0 then
				error("Rng:weighted: weights must be numbers >= 0", 2)
			end
			weights[i] = w
			total = total + w
		end
		if total <= 0 then
			return nil
		end
		local roll = self:float() * total
		local last
		for i, item in ipairs(list) do
			if weights[i] > 0 then
				last = i
				if roll < weights[i] then
					return item, i
				end
				roll = roll - weights[i]
			end
		end
		return list[last], last -- rounding guard
	end

	-- A shuffled COPY of the list (Fisher-Yates); the input is left alone.
	function Rng:shuffle(list)
		local out = {}
		for i, v in ipairs(list) do
			out[i] = v
		end
		for i = #out, 2, -1 do
			local j = self:int(i)
			out[i], out[j] = out[j], out[i]
		end
		return out
	end

	-- An independent stream for a labelled sub-scope of this stream's seed.
	function Rng:fork(...)
		return Rng.at(self.seed, ...)
	end

	-- Adapts the stream to the `rng(n) -> 1..n` function shape used by ctx.rng.
	function Rng:as_fn()
		return function(n)
			return self:int(n)
		end
	end

	return Rng
end
