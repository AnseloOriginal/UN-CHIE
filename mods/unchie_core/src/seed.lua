-- Seeds: the foundation of deterministic map generation. See docs/WORLDGEN.md.
-- Pure logic. A seed is an integer in [0, 2^32). Everything random about a map must be a pure
-- function of a seed (plus the ruleset and chunk library), never of time or order of calls.
--
-- Hashing uses ONLY + - * / % and math.floor on numbers that stay below 2^53, so the results are
-- bit-for-bit identical on Lua 5.1, LuaJIT and newer. THE ALGORITHM IS FROZEN: changing any
-- constant or step changes every map ever generated from a saved seed. tests/specs/seed_spec.lua
-- pins known values and will fail if that happens.

local Seed = {}

local floor = math.floor
local huge = math.huge
local M = 4294967296 -- 2^32

Seed.RANGE = M

-- (a * b) mod 2^32 for a, b in [0, 2^32), without ever exceeding 2^53.
local function mul32(a, b)
	local a_hi = floor(a / 65536)
	local a_lo = a % 65536
	return (((a_hi * b) % 65536) * 65536 + a_lo * b) % M
end

-- Avalanche finalizer (multiply/shift-add mixing). Maps [0, 2^32) to [0, 2^32).
function Seed.mix(x)
	x = (x + floor(x / 65536)) % M
	x = mul32(x, 2146121005)
	x = (x + floor(x / 8192)) % M
	x = mul32(x, 2221713035)
	x = (x + floor(x / 65536)) % M
	return x
end

local function finite_integer(v)
	return type(v) == "number" and v == v and v ~= huge and v ~= -huge and v == floor(v) and v > -9007199254740992
		and v < 9007199254740992
end

-- Folds an integer into a running hash. Order matters: combine(combine(h, a), b) ~= combine(combine(h, b), a).
function Seed.combine(h, v)
	if not finite_integer(v) then
		error("Seed.combine: value must be a finite integer", 2)
	end
	local u = v % M
	return Seed.mix((mul32(h % M, 2654435761) + Seed.mix((u + 1) % M) + 2531011) % M)
end

-- Hash of a string, in [0, 2^32).
function Seed.hash_string(s)
	local h = 2166136261
	for i = 1, #s do
		h = mul32((h + s:byte(i)) % M, 16777619)
	end
	return Seed.mix((h + #s) % M)
end

-- Hash of a list of integers under a seed: hash_ints(seed, x, z) is the order-independent way to
-- get "the random number at coordinates (x, z)".
function Seed.hash_ints(seed, ...)
	local h = seed % M
	for i = 1, select("#", ...) do
		h = Seed.combine(h, (select(i, ...)))
	end
	return h
end

-- A hash as a float in [0, 1).
function Seed.unit(h)
	return h / M
end

-- ---------------------------------------------------------------- user-facing seeds

Seed.MAX_TEXT = 64

-- Turns whatever a person typed or configured into a seed.
--   integer        -> itself modulo 2^32 (negative numbers wrap)
--   "12345"        -> same as the integer 12345 (so a shown seed can be typed back in)
--   "any text"     -> hash of the text (surrounding spaces ignored)
-- Returns the seed, or nil + "empty_seed" / "invalid_seed".
function Seed.normalize(v)
	local t = type(v)
	if v == nil then
		return nil, "empty_seed"
	elseif t == "number" then
		if not finite_integer(v) then
			return nil, "invalid_seed"
		end
		return v % M
	elseif t == "string" then
		local s = v:match("^%s*(.-)%s*$")
		if s == "" then
			return nil, "empty_seed"
		end
		if #s > Seed.MAX_TEXT then
			return nil, "invalid_seed"
		end
		if s:match("^%-?%d+$") and #s <= 15 then
			return tonumber(s) % M
		end
		return Seed.hash_string(s)
	end
	return nil, "invalid_seed"
end

-- Child seed for a named scope. Same parent + same labels -> same child, always; different labels
-- -> unrelated children. Labels are strings or integers, applied in order:
--   local game_seed  = Seed.derive(match_seed, "game", "unchie_game_foo:foo")
--   local round_seed = Seed.derive(match_seed, "round", 3, "unchie_game_foo:foo")
-- `seed` may be anything Seed.normalize accepts.
function Seed.derive(seed, ...)
	local h, err = Seed.normalize(seed)
	if h == nil then
		error("Seed.derive: " .. tostring(err), 2)
	end
	for i = 1, select("#", ...) do
		local label = (select(i, ...))
		if type(label) == "string" then
			h = Seed.combine(h, Seed.hash_string(label))
		elseif finite_integer(label) then
			h = Seed.combine(h, label)
		else
			error("Seed.derive: labels must be strings or integers", 2)
		end
	end
	return h
end

return Seed
