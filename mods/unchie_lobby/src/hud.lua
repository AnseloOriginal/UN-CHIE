-- Text for the lobby screen overlay (upper middle): the next game and the time until it starts.
-- Pure logic; the adapter draws the two lines.
local Hud = {}

--- 7 -> "0:07", 75 -> "1:15". Rounds up so the display never shows 0:00 while time remains.
function Hud.format_time(seconds)
	local s = math.max(0, math.ceil(seconds or 0))
	return ("%d:%02d"):format(math.floor(s / 60), s % 60)
end

--- @param status table     Match:status()
--- @param title_of function  game name -> display title (or nil)
--- @return string, string  top line, bottom line
function Hud.lines(status, title_of)
	title_of = title_of or function() return nil end
	local nxt
	if status.next_game then
		nxt = title_of(status.next_game) or status.next_game
	elseif status.mode == "random" then
		nxt = "a random game"
	end
	local state = status.state

	if state == "countdown" or state == "intermission" then
		local top = nxt and ("Next: " .. nxt) or "Next round"
		return top, "Starts in " .. Hud.format_time(status.time_left)
	elseif state == "playing" then
		local now = status.game and (title_of(status.game) or status.game) or "a game"
		local bottom = nxt and ("Up next: " .. nxt) or "Next round starts when this one ends"
		return "Round " .. tostring(status.round or 1) .. " in progress: " .. now, bottom
	elseif state == "finished" then
		return "Match over", "Waiting for the host to start a new one"
	end
	-- lobby: nothing is scheduled, so there is no honest countdown to show
	return nxt and ("Next: " .. nxt) or "Waiting for a match", "Waiting for the host to start"
end

return Hud
