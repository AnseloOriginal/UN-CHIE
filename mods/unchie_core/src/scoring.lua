-- Turns one finished mini-game (round) into points. Pure logic. Rules: docs/SCORING.md.

local Scoring = {}

-- Points by place. Places below the last entry score nothing.
Scoring.POINTS = { 3, 2, 1 }

-- survivors: ids alive after the round. eliminated: ids it eliminated. ranking: those eliminated ids,
-- best first, as decided by the minigame (optional).
-- Returns a list of { id, place, points }, best first. Unplaced players are not listed.
function Scoring.round(survivors, eliminated, ranking)
	local out = {}
	local function add(id, place)
		out[#out + 1] = { id = id, place = place, points = Scoring.POINTS[place] }
	end
	-- Everyone who survived is a co-winner. They use up places: with two winners the next player is
	-- 3rd. Without a winner, nobody is given 1st place.
	for _, id in ipairs(survivors) do add(id, 1) end
	local place = math.max(#survivors + 1, 2)

	-- A lone elimination needs no ranking. Otherwise never guess the order of unranked players.
	ranking = ranking or {}
	if #ranking == 0 and #eliminated == 1 then ranking = eliminated end
	for _, id in ipairs(ranking) do
		if place > #Scoring.POINTS then break end
		add(id, place)
		place = place + 1
	end
	return out
end

return Scoring
