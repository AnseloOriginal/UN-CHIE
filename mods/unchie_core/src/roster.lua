-- Who is in the match (humans and bots) and who is still alive.
-- Bot ids contain a colon, which Luanti player names cannot, so they never clash.

local Roster = {}
Roster.__index = Roster

function Roster.new()
	return setmetatable({ members = {}, order = {}, bot_seq = 0 }, Roster)
end

function Roster:has(id)
	return self.members[id] ~= nil
end

function Roster:add_human(id)
	if self.members[id] then
		return false
	end
	self.members[id] = { kind = "human", alive = true }
	self.order[#self.order + 1] = id
	return true
end

-- Returns the new bot ids.
function Roster:add_bots(n)
	local ids = {}
	for _ = 1, n do
		self.bot_seq = self.bot_seq + 1
		local id = "bot:" .. self.bot_seq
		self.members[id] = { kind = "bot", alive = true }
		self.order[#self.order + 1] = id
		ids[#ids + 1] = id
	end
	return ids
end

function Roster:remove(id)
	if not self.members[id] then
		return false
	end
	self.members[id] = nil
	for i, v in ipairs(self.order) do
		if v == id then
			table.remove(self.order, i)
			break
		end
	end
	return true
end

-- Returns true only if the member was alive and now is not.
function Roster:eliminate(id)
	local m = self.members[id]
	if not m or not m.alive then
		return false
	end
	m.alive = false
	return true
end

function Roster:is_alive(id)
	local m = self.members[id]
	return m ~= nil and m.alive
end

function Roster:kind_of(id)
	local m = self.members[id]
	return m and m.kind or nil
end

function Roster:alive_ids()
	local out = {}
	for _, id in ipairs(self.order) do
		if self.members[id].alive then
			out[#out + 1] = id
		end
	end
	return out
end

function Roster:all_ids()
	local out = {}
	for i, id in ipairs(self.order) do
		out[i] = id
	end
	return out
end

function Roster:humans_alive_count()
	local n = 0
	for _, id in ipairs(self.order) do
		local m = self.members[id]
		if m.alive and m.kind == "human" then n = n + 1 end
	end
	return n
end

function Roster:snapshot()
	local out = {}
	for i, id in ipairs(self.order) do
		local m = self.members[id]
		out[i] = { id = id, kind = m.kind, alive = m.alive }
	end
	return out
end

return Roster
