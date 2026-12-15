-- ADAPTER layer: connects the Luanti engine to the pure core. Keep it thin:
-- translate engine callbacks into core calls, and core events into engine effects.
-- Decisions (rules, scoring, state changes) belong in unchie_core, not here.

local match = unchie.match
local events = unchie.events

core.register_privilege("game_edit", {
	description = "Can configure (playlist, random, bots) and control UN & CHIE game sessions",
	give_to_singleplayer = true,
	give_to_admin = true,
})

-- ---------------------------------------------------------------- helpers other mods can use

function unchie.broadcast(msg)
	core.chat_send_all(core.colorize("#ffd34d", "[UN & CHIE] ") .. msg)
end

function unchie.has_edit_priv(name)
	return core.check_player_privs(name, { game_edit = true })
end

-- Forward a human's in-game action to the running minigame.
function unchie.send_action(name, action, data)
	return match:player_action(name, action, data)
end

-- ---------------------------------------------------------------- /unchie command

unchie.subcommands = {}

-- def = { description = "...", privs = { game_edit = true } or nil, func = function(name, param) end }
function unchie.register_subcommand(sub, def)
	unchie.subcommands[sub] = def
end

core.register_chatcommand("unchie", {
	description = "UN & CHIE game control. Try /unchie help",
	func = function(name, param)
		local sub, rest = param:match("^(%S*)%s*(.-)$")
		if sub == "" then sub = "help" end
		local cmd = unchie.subcommands[sub]
		if not cmd then
			return false, "Unknown subcommand '" .. sub .. "'. Try /unchie help"
		end
		if cmd.privs and not core.check_player_privs(name, cmd.privs) then
			return false, "You need the game_edit privilege for that."
		end
		return cmd.func(name, rest)
	end,
})

unchie.register_subcommand("help", {
	description = "List subcommands",
	func = function(name)
		local lines = {}
		for sub, def in pairs(unchie.subcommands) do
			local lock = def.privs and " (game_edit)" or ""
			lines[#lines + 1] = ("/unchie %s%s - %s"):format(sub, lock, def.description or "")
		end
		table.sort(lines)
		return true, table.concat(lines, "\n")
	end,
})

unchie.register_subcommand("status", {
	description = "Show the current match state",
	func = function()
		local st = match:status()
		return true, ("State: %s | Round: %d | Players alive: %d"):format(st.state, st.round, #st.alive)
	end,
})

unchie.register_subcommand("leaderboard", {
	description = "Show the match and all-time leaderboards",
	func = function()
		return true, unchie.leaderboard:text()
	end,
})

unchie.register_subcommand("start", {
	description = "Start the match with the current setup",
	privs = { game_edit = true },
	func = function()
		local ok, err = match:start()
		if not ok then return false, "Cannot start: " .. tostring(err) end
		return true, "Starting!"
	end,
})

unchie.register_subcommand("reset", {
	description = "Abort the match and return everyone to the lobby",
	privs = { game_edit = true },
	func = function()
		match:reset()
		return true, "Match reset."
	end,
})

-- ---------------------------------------------------------------- engine -> core

core.register_on_joinplayer(function(player)
	local name = player:get_player_name()
	local role = match:join(name)
	if role == "spectator" then
		core.chat_send_player(name, "A match is in progress. You are spectating until the next one.")
	end
end)

core.register_on_leaveplayer(function(player)
	match:leave(player:get_player_name())
end)

core.register_globalstep(function(dtime)
	match:tick(dtime)
end)

-- ---------------------------------------------------------------- core -> engine

events:on("match_started", function(e)
	unchie.broadcast(("Match starting with %d players!"):format(#e.participants))
end)

events:on("round_started", function(e)
	unchie.broadcast(("Round %d: %s"):format(e.round, e.title))
end)

events:on("round_skipped", function(e)
	unchie.broadcast(("Skipping %s (%s)."):format(e.game, e.reason))
end)

events:on("player_eliminated", function(e)
	if e.kind == "human" then
		unchie.broadcast(e.id .. " has been eliminated.")
	end
end)

events:on("round_scored", function(e)
	for _, s in ipairs(e.standings) do
		unchie.broadcast(("Points: %s +%d"):format(s.id, s.points))
	end
end)

events:on("match_finished", function(e)
	if #e.human_winners > 0 then
		unchie.broadcast("Winner(s): " .. table.concat(e.human_winners, ", "))
	else
		unchie.broadcast("No human survived.")
	end
	unchie.broadcast(unchie.leaderboard:text(3))
end)
