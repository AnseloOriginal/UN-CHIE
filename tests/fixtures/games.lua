-- FAKE minigames used only by tests, to exercise the engine.
-- These are NOT part of the game and must never be shipped or copied into mods/.
-- (Real minigames are designed by humans; see AGENTS.md rule 1.)

local F = {}

local function base(name, extra)
	local def = {
		name = name,
		title = name,
		description = "test fixture",
		author = "tests",
		min_players = 1,
		max_players = 100,
	}
	for k, v in pairs(extra) do def[k] = v end
	return def
end

-- Runs `duration` seconds, then eliminates the LAST participant in join order.
function F.eliminate_last(name, duration)
	duration = duration or 5
	return base(name or "fixture:eliminate_last", {
		create = function(ctx)
			local elapsed = 0
			return {
				on_tick = function(_, dt) elapsed = elapsed + dt end,
				is_finished = function() return elapsed >= duration end,
				get_result = function()
					return { eliminated = { ctx.participants[#ctx.participants] } }
				end,
			}
		end,
	})
end

-- Nobody is ever eliminated.
function F.everyone_survives(name)
	return base(name or "fixture:everyone_survives", {
		create = function()
			local elapsed = 0
			return {
				on_tick = function(_, dt) elapsed = elapsed + dt end,
				is_finished = function() return elapsed >= 2 end,
				get_result = function() return { eliminated = {} } end,
			}
		end,
	})
end

-- Eliminates every human, leaves the bots.
function F.humans_lose(name)
	return base(name or "fixture:humans_lose", {
		create = function(ctx)
			local done = false
			return {
				on_tick = function() done = true end,
				is_finished = function() return done end,
				get_result = function()
					local out = {}
					for _, id in ipairs(ctx.participants) do
						if ctx.kinds[id] == "human" then out[#out + 1] = id end
					end
					return { eliminated = out }
				end,
			}
		end,
	})
end

-- Needs `n` players at minimum (to test skipping).
function F.needs_players(name, min_players, max_players)
	return base(name, {
		min_players = min_players,
		max_players = max_players or 100,
		create = function()
			local done = false
			return {
				on_tick = function() done = true end,
				is_finished = function() return done end,
				get_result = function() return { eliminated = {} } end,
			}
		end,
	})
end

-- Within 3 seconds, anyone who did not send the action "go" is eliminated.
-- Bots send "go" through bot_intent; humans must call match:player_action.
-- `bots_go=false` makes bots idle so they get eliminated instead.
function F.must_act(name, bots_go)
	if bots_go == nil then bots_go = true end
	return base(name or "fixture:must_act", {
		create = function(ctx)
			local elapsed, acted, left = 0, {}, {}
			return {
				on_action = function(_, id, action)
					if action == "go" then acted[id] = true end
				end,
				bot_intent = function(_, id)
					if bots_go then return { action = "go" } end
				end,
				on_player_left = function(_, id) left[id] = true end,
				on_tick = function(_, dt) elapsed = elapsed + dt end,
				is_finished = function() return elapsed >= 3 end,
				get_result = function()
					local out = {}
					for _, id in ipairs(ctx.participants) do
						if not acted[id] then out[#out + 1] = id end
					end
					return { eliminated = out }
				end,
			}
		end,
	})
end

-- Takes 10 seconds; lets tests act mid-round (leave, join, reset).
function F.slow(name)
	return base(name or "fixture:slow", {
		create = function()
			local elapsed = 0
			return {
				on_tick = function(_, dt) elapsed = elapsed + dt end,
				is_finished = function() return elapsed >= 10 end,
				get_result = function() return { eliminated = {} } end,
			}
		end,
	})
end

-- Records the seeds the match hands to the round (into `sink`, a list) and ends after 1 second.
function F.records_seeds(name, sink)
	return base(name or "fixture:records_seeds", {
		create = function(ctx)
			sink[#sink + 1] = { seed = ctx.seed, seeds = ctx.seeds, has_worldgen = ctx.worldgen ~= nil }
			local elapsed = 0
			return {
				on_tick = function(_, dt) elapsed = elapsed + dt end,
				is_finished = function() return elapsed >= 1 end,
				get_result = function() return { eliminated = {} } end,
			}
		end,
	})
end

-- Builds a map layout from the seed of the given scope ("round", "game" or "match") through
-- ctx.worldgen, records its signature into `sink`, and ends after 1 second.
function F.generates_layout(name, sink, rules, scope)
	return base(name or "fixture:generates_layout", {
		create = function(ctx)
			local layout, err = ctx.worldgen.generate(rules, ctx.seeds[scope or "round"])
			sink[#sink + 1] = layout and layout:signature() or ("error:" .. tostring(err))
			local elapsed = 0
			return {
				on_tick = function(_, dt) elapsed = elapsed + dt end,
				is_finished = function() return elapsed >= 1 end,
				get_result = function() return { eliminated = {} } end,
			}
		end,
	})
end

return F
