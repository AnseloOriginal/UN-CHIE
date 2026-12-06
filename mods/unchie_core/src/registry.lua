-- Registry of minigame definitions. See docs/MINIGAME_CONTRACT.md.
-- Registration errors are programmer errors, so they raise (fail loudly at load time).

local Registry = {}
Registry.__index = Registry

local function nonempty_string(v)
	return type(v) == "string" and v ~= ""
end

local function integer(v)
	return type(v) == "number" and v == math.floor(v)
end

function Registry.new()
	return setmetatable({ games = {}, order = {} }, Registry)
end

function Registry:register(def)
	if type(def) ~= "table" then
		error("minigame definition must be a table", 2)
	end
	if not nonempty_string(def.name) or not def.name:match("^[%w_]+:[%w_]+$") then
		error("minigame 'name' must look like 'modname:game_name'", 2)
	end
	for _, key in ipairs({ "title", "description", "author" }) do
		if not nonempty_string(def[key]) then
			error(("minigame '%s': field '%s' is required (author = the human who designed it)")
				:format(def.name, key), 2)
		end
	end
	if not integer(def.min_players) or def.min_players < 1 then
		error(("minigame '%s': min_players must be an integer >= 1"):format(def.name), 2)
	end
	if not integer(def.max_players) or def.max_players < def.min_players then
		error(("minigame '%s': max_players must be an integer >= min_players"):format(def.name), 2)
	end
	if type(def.create) ~= "function" then
		error(("minigame '%s': create(ctx) function is required"):format(def.name), 2)
	end
	if self.games[def.name] then
		error(("minigame '%s' is already registered"):format(def.name), 2)
	end

	local copy = {}
	for k, v in pairs(def) do
		copy[k] = v
	end
	self.games[def.name] = copy
	self.order[#self.order + 1] = def.name
end

function Registry:get(name)
	return self.games[name]
end

function Registry:has(name)
	return self.games[name] ~= nil
end

-- Names in registration order (a copy).
function Registry:list()
	local out = {}
	for i, name in ipairs(self.order) do
		out[i] = name
	end
	return out
end

function Registry:count()
	return #self.order
end

return Registry
