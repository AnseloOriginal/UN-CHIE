-- Validation/normalisation of a map ruleset (the "pre-made rules" a layout is generated under).
-- Pure logic. Returns a normalised ruleset, or nil + an error code string (like Config.normalize).
-- See docs/WORLDGEN.md for what each field means.
--
-- Rulesets are written by humans (a minigame's designer). Any error other than "no_valid_layout"
-- from Layout.generate means the ruleset itself is wrong.

local Ruleset = {}

Ruleset.MAX_SIDE = 64
Ruleset.DEFAULTS = {
	chunk_size = 16,
	no_adjacent_repeat = false,
	max_attempts = 25,
	-- max_steps (search budget per attempt) defaults to max(5000, 50 * number of cells)
}

local floor = math.floor

local function integer_in(v, lo, hi)
	return type(v) == "number" and v == floor(v) and v >= lo and v <= hi
end

local KNOWN = {
	cols = true, rows = true, chunk_size = true, pool = true, border = true,
	no_adjacent_repeat = true, limits = true, fixed = true, connected = true,
	max_attempts = true, max_steps = true,
}

function Ruleset.normalize(raw, chunks)
	if type(raw) ~= "table" then
		return nil, "invalid_ruleset"
	end
	for key in pairs(raw) do
		if not KNOWN[key] then
			return nil, "unknown_option: " .. tostring(key)
		end
	end
	local D = Ruleset.DEFAULTS
	local rs = {}

	if not integer_in(raw.cols, 1, Ruleset.MAX_SIDE) or not integer_in(raw.rows, 1, Ruleset.MAX_SIDE) then
		return nil, "invalid_size"
	end
	rs.cols, rs.rows = raw.cols, raw.rows

	local chunk_size = raw.chunk_size
	if chunk_size == nil then chunk_size = D.chunk_size end
	if not integer_in(chunk_size, 1, 4096) then
		return nil, "invalid_chunk_size"
	end
	rs.chunk_size = chunk_size

	-- Pool: which chunks may be drawn. Sorted by name so mod load order cannot change a map.
	local pool = {}
	if raw.pool ~= nil then
		if type(raw.pool) ~= "table" then
			return nil, "invalid_pool"
		end
		local seen = {}
		for _, name in ipairs(raw.pool) do
			if not chunks:has(name) then
				return nil, "unknown_chunk: " .. tostring(name)
			end
			if not seen[name] then
				seen[name] = true
				pool[#pool + 1] = name
			end
		end
	else
		pool = chunks:list()
	end
	table.sort(pool)
	rs.pool = pool

	if raw.border ~= nil and (type(raw.border) ~= "string" or raw.border == "") then
		return nil, "invalid_border"
	end
	rs.border = raw.border

	if raw.connected ~= nil and (type(raw.connected) ~= "string" or raw.connected == "" or raw.connected == "*") then
		return nil, "invalid_connected"
	end
	rs.connected = raw.connected

	local repeat_flag = raw.no_adjacent_repeat
	if repeat_flag == nil then repeat_flag = D.no_adjacent_repeat end
	if type(repeat_flag) ~= "boolean" then
		return nil, "invalid_no_adjacent_repeat"
	end
	rs.no_adjacent_repeat = repeat_flag

	local cells = rs.cols * rs.rows

	for _, key in ipairs({ "max_attempts", "max_steps" }) do
		local v = raw[key]
		if v == nil then
			v = (key == "max_attempts") and D.max_attempts or math.max(5000, 50 * cells)
		end
		if not integer_in(v, 1, 10000000) then
			return nil, "invalid_" .. key
		end
		rs[key] = v
	end

	-- Limits: per-chunk min/max counts across the whole layout.
	rs.limits = {}
	local min_total = 0
	if raw.limits ~= nil then
		if type(raw.limits) ~= "table" then
			return nil, "invalid_limits"
		end
		for name, lim in pairs(raw.limits) do
			if not chunks:has(name) then
				return nil, "unknown_chunk: " .. tostring(name)
			end
			if type(lim) ~= "table" then
				return nil, "invalid_limits: " .. name
			end
			local min, max = lim.min or 0, lim.max or math.huge
			if not integer_in(min, 0, cells) or type(max) ~= "number" or max < min then
				return nil, "invalid_limits: " .. name
			end
			rs.limits[name] = { min = min, max = max }
			min_total = min_total + min
		end
		if min_total > cells then
			return nil, "limits_exceed_grid"
		end
	end

	-- Fixed placements: chunks pinned to given cells (0-based x in 0..cols-1, z in 0..rows-1).
	rs.fixed = {}
	if raw.fixed ~= nil then
		if type(raw.fixed) ~= "table" then
			return nil, "invalid_fixed"
		end
		local taken = {}
		for i, f in ipairs(raw.fixed) do
			if type(f) ~= "table" or not integer_in(f.x, 0, rs.cols - 1) or not integer_in(f.z, 0, rs.rows - 1) then
				return nil, "fixed_out_of_bounds"
			end
			local key = f.z * rs.cols + f.x
			if taken[key] then
				return nil, "fixed_overlap"
			end
			taken[key] = true
			local def = chunks:get(f.chunk)
			if not def then
				return nil, "unknown_chunk: " .. tostring(f.chunk)
			end
			local rotation = f.rotation or 0
			local allowed = false
			for _, r in ipairs(def.rotations) do
				if r == rotation then allowed = true end
			end
			if not allowed then
				return nil, "fixed_rotation_not_allowed: " .. f.chunk
			end
			rs.fixed[i] = { x = f.x, z = f.z, chunk = f.chunk, rotation = rotation }
		end
	end

	if #pool == 0 and #rs.fixed < cells then
		return nil, "empty_pool"
	end

	local placeable = {}
	for _, name in ipairs(pool) do placeable[name] = true end
	for _, f in ipairs(rs.fixed) do placeable[f.chunk] = true end
	for name, lim in pairs(rs.limits) do
		if lim.min > 0 and not placeable[name] then
			return nil, "limit_chunk_not_placeable: " .. name
		end
	end

	return rs
end

return Ruleset
