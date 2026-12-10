-- Library of pre-made map chunks. See docs/WORLDGEN.md.
-- Pure logic. A chunk is a human-designed piece of map (one square cell of a layout). This file only
-- stores and validates DEFINITIONS; what a chunk looks like in the world is the adapter's job
-- (it reads `data`). Registration errors are programmer errors, so they raise (like Registry).
--
-- Definition:
--   name       "modname:chunk_name", unique
--   author     REQUIRED: the human who designed the chunk (same accountability as minigames)
--   weight     > 0, relative chance of being picked (default 1)
--   sockets    { n = "...", e = "...", s = "...", w = "..." } connector kinds on each side.
--              Two neighbouring chunks fit if the touching sockets are equal. A missing side
--              (or "*") fits anything.   n = -z, e = +x, s = +z, w = -x
--   rotations  list of allowed quarter-turns clockwise, a subset of {0,1,2,3} (default {0})
--   data       anything; opaque to the logic, handed back in layouts for the adapter
--              (schematic name, node palette, spawn points...)

local Chunks = {}
Chunks.__index = Chunks

Chunks.SIDES = { "n", "e", "s", "w" }

local function nonempty_string(v)
	return type(v) == "string" and v ~= ""
end

function Chunks.new()
	return setmetatable({ defs = {}, order = {} }, Chunks)
end

function Chunks:register(def)
	if type(def) ~= "table" then
		error("chunk definition must be a table", 2)
	end
	if not nonempty_string(def.name) or not def.name:match("^[%w_]+:[%w_]+$") then
		error("chunk 'name' must look like 'modname:chunk_name'", 2)
	end
	if not nonempty_string(def.author) then
		error(("chunk '%s': 'author' is required (the human who designed it)"):format(def.name), 2)
	end
	if self.defs[def.name] then
		error(("chunk '%s' is already registered"):format(def.name), 2)
	end

	local weight = def.weight
	if weight == nil then
		weight = 1
	end
	if type(weight) ~= "number" or weight ~= weight or weight <= 0 then
		error(("chunk '%s': weight must be a number > 0"):format(def.name), 2)
	end

	local sockets = {}
	if def.sockets ~= nil then
		if type(def.sockets) ~= "table" then
			error(("chunk '%s': sockets must be a table"):format(def.name), 2)
		end
		for side, kind in pairs(def.sockets) do
			local known = false
			for _, s in ipairs(Chunks.SIDES) do
				if s == side then known = true end
			end
			if not known or not nonempty_string(kind) then
				error(("chunk '%s': sockets keys are n/e/s/w with non-empty string values"):format(def.name), 2)
			end
			sockets[side] = kind
		end
	end

	local rotations = { 0 }
	if def.rotations ~= nil then
		if type(def.rotations) ~= "table" or #def.rotations == 0 then
			error(("chunk '%s': rotations must be a non-empty list of 0..3"):format(def.name), 2)
		end
		rotations = {}
		local seen = {}
		for _, r in ipairs(def.rotations) do
			if r ~= 0 and r ~= 1 and r ~= 2 and r ~= 3 then
				error(("chunk '%s': rotations must be 0, 1, 2 or 3"):format(def.name), 2)
			end
			if not seen[r] then
				seen[r] = true
				rotations[#rotations + 1] = r
			end
		end
		table.sort(rotations)
	end

	self.defs[def.name] = {
		name = def.name,
		author = def.author,
		weight = weight,
		sockets = sockets,
		rotations = rotations,
		data = def.data,
	}
	self.order[#self.order + 1] = def.name
end

function Chunks:get(name)
	return self.defs[name]
end

function Chunks:has(name)
	return self.defs[name] ~= nil
end

-- Names in registration order (a copy). Layout generation sorts names itself, so mod load order
-- never changes what a seed produces.
function Chunks:list()
	local out = {}
	for i, name in ipairs(self.order) do
		out[i] = name
	end
	return out
end

function Chunks:count()
	return #self.order
end

return Chunks
