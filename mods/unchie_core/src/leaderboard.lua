-- Match leaderboard (points in the current or most recent match) and global leaderboard (totals).
-- Pure logic: saving the global totals is the adapter's job, through export() / load().

local Leaderboard = {}
Leaderboard.__index = Leaderboard

function Leaderboard.new()
	return setmetatable({ totals = {}, match = {} }, Leaderboard)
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

-- Starts a fresh match board. The previous one is kept until then.
function Leaderboard:new_match()
	self.match = {}
end

-- standings: from Scoring.round, each with `kind`. Bots show on the match board only. A "win" is
-- 1st place in a mini-game. Returns true if the global totals changed.
function Leaderboard:record_round(standings)
	local changed = false
	for _, s in ipairs(standings) do
		local m = self.match[s.id] or { kind = s.kind, points = 0 }
		m.points = m.points + s.points
		self.match[s.id] = m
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

-- Most points first. Equal points share a rank (wins and name only order the list).
local function ranked(entries, limit)
	table.sort(entries, function(a, b)
		if a.points ~= b.points then return a.points > b.points end
		if (a.wins or 0) ~= (b.wins or 0) then return (a.wins or 0) > (b.wins or 0) end
		return a.id < b.id
	end)
	local out = {}
	for i = 1, math.min(limit or #entries, #entries) do
		local e, prev = entries[i], out[i - 1]
		e.rank = (prev and prev.points == e.points) and prev.rank or i
		out[i] = e
	end
	return out
end

function Leaderboard:match_board(limit)
	local all = {}
	for id, m in pairs(self.match) do
		all[#all + 1] = { id = id, kind = m.kind, points = m.points }
	end
	return ranked(all, limit)
end

function Leaderboard:top(limit)
	local all = {}
	for id, t in pairs(self.totals) do
		all[#all + 1] = { id = id, points = t.points, wins = t.wins }
	end
	return ranked(all, limit)
end

local function lines_for(entries)
	local lines = {}
	for _, e in ipairs(entries) do
		lines[#lines + 1] = ("%d. %s - %d pt%s"):format(e.rank, e.id, e.points, e.points == 1 and "" or "s")
	end
	if #lines == 0 then lines[1] = "No points yet." end
	return lines
end

function Leaderboard:text(limit)
	local lines = { "This match:" }
	for _, l in ipairs(lines_for(self:match_board(limit or 10))) do lines[#lines + 1] = l end
	lines[#lines + 1] = "All time:"
	for _, l in ipairs(lines_for(self:top(limit or 10))) do lines[#lines + 1] = l end
	return table.concat(lines, "\n")
end

return Leaderboard
