-- Match leaderboard (the last finished match) and global leaderboard (totals). Pure logic:
-- saving the global totals is the adapter's job, through export() / load().

local Leaderboard = {}
Leaderboard.__index = Leaderboard

function Leaderboard.new()
	return setmetatable({ totals = {}, last = {} }, Leaderboard)
end

local function is_count(n)
	return type(n) == "number" and n >= 0 and n == math.floor(n)
end

-- Replaces the global totals with saved data. Malformed entries are dropped.
function Leaderboard:load(data)
	self.totals = {}
	if type(data) ~= "table" then return end
	for id, t in pairs(data) do
		if type(id) == "string" and type(t) == "table" and is_count(t.points) and is_count(t.wins) then
			self.totals[id] = { points = t.points, wins = t.wins }
		end
	end
end

function Leaderboard:export()
	local out = {}
	for id, t in pairs(self.totals) do
		out[id] = { points = t.points, wins = t.wins }
	end
	return out
end

-- standings: from Scoring.standings, each with `kind`. Bots show on the match board only.
-- Returns true if the global totals changed.
function Leaderboard:record(standings)
	self.last = {}
	local changed = false
	for i, s in ipairs(standings) do
		self.last[i] = { id = s.id, kind = s.kind, place = s.place, points = s.points }
		if s.kind == "human" then
			local t = self.totals[s.id] or { points = 0, wins = 0 }
			t.points = t.points + s.points
			if s.place == 1 then t.wins = t.wins + 1 end
			self.totals[s.id] = t
			changed = true
		end
	end
	return changed
end

function Leaderboard:match_board()
	local out = {}
	for i, s in ipairs(self.last) do
		out[i] = { id = s.id, kind = s.kind, place = s.place, points = s.points }
	end
	return out
end

-- Global totals, most points first. Equal points share a rank (wins and name only order the list).
function Leaderboard:top(limit)
	local all = {}
	for id, t in pairs(self.totals) do
		all[#all + 1] = { id = id, points = t.points, wins = t.wins }
	end
	table.sort(all, function(a, b)
		if a.points ~= b.points then return a.points > b.points end
		if a.wins ~= b.wins then return a.wins > b.wins end
		return a.id < b.id
	end)
	local out = {}
	for i = 1, math.min(limit or #all, #all) do
		local e, prev = all[i], out[i - 1]
		e.rank = (prev and prev.points == e.points) and prev.rank or i
		out[i] = e
	end
	return out
end

local function board_line(rank, id, points)
	return ("%d. %s - %d pt%s"):format(rank, id, points, points == 1 and "" or "s")
end

function Leaderboard:text(limit)
	local lines = { "Last match:" }
	for _, s in ipairs(self.last) do
		lines[#lines + 1] = board_line(s.place, s.id, s.points)
	end
	if #self.last == 0 then lines[#lines + 1] = "No points yet." end
	lines[#lines + 1] = "All time:"
	local top = self:top(limit or 10)
	for _, e in ipairs(top) do
		lines[#lines + 1] = board_line(e.rank, e.id, e.points)
	end
	if #top == 0 then lines[#lines + 1] = "No points yet." end
	return table.concat(lines, "\n")
end

return Leaderboard
