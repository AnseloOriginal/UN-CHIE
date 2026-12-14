-- Turns a finished match into standings. Pure logic. Rules: docs/SCORING.md.

local Scoring = {}

-- Points by place. Places below the last entry score nothing.
Scoring.POINTS = { 3, 2, 1 }

-- winners: ids alive at the end. results: the match's round results, oldest first; each may carry
-- `ranking` (ids that round eliminated, best first, as decided by the minigame).
-- Returns a list of { id, place, points }, best first. Unplaced players are not listed.
function Scoring.standings(winners, results)
	local out = {}
	-- No round was played (everything skipped, or everyone left in the countdown): nothing to award.
	if #results == 0 then return out end

	local function add(id, place)
		out[#out + 1] = { id = id, place = place, points = Scoring.POINTS[place] }
	end
	for _, id in ipairs(winners) do add(id, 1) end

	-- Tied winners use up places (two winners: the next player is 3rd). Without a winner,
	-- nobody is given 1st place.
	local place = math.max(#winners + 1, 2)

	-- Whoever was eliminated in a later round finished above those eliminated earlier.
	for i = #results, 1, -1 do
		local eliminated, ranking = results[i].eliminated, results[i].ranking or {}
		-- A lone elimination needs no ranking.
		if #ranking == 0 and #eliminated == 1 then ranking = eliminated end
		for _, id in ipairs(ranking) do
			if place > #Scoring.POINTS then return out end
			add(id, place)
			place = place + 1
		end
		-- Unranked players from this round finished above all earlier rounds, in an unknown order:
		-- never guess it, and never hand their place to someone eliminated earlier.
		if #ranking < #eliminated then break end
	end
	return out
end

return Scoring
