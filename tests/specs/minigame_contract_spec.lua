-- Runs EVERY real minigame (mods/unchie_game_*/logic.lua) through the same behavioural contract.
-- A human adds a game -> it is automatically checked here. See docs/MINIGAME_CONTRACT.md.
-- With no games yet this spec checks only that discovery works.

local H = dofile(UNCHIE_ROOT .. "tests/support/harness.lua")

local found = H.discover_minigames()
local MAX_SECONDS = 600

describe("Minigame contract (auto-discovered real games)", function()
	it("every unchie_game_* mod has a pure logic.lua returning its definition", function()
		for _, g in ipairs(found) do
			expect_true(not g.missing_logic, g.mod .. " has no logic.lua")
		end
	end)

	for _, g in ipairs(found) do
		if g.def then
			local def = g.def

			local function play(player_count, seed)
				local s = H.new_session({ games = { def }, seed = seed })
				-- One human who never acts (a worst case for games that wait for input) + bots.
				s.match:join("idle_human")
				s.match:configure(H.fast({ mode = "playlist", playlist = { def.name }, bot_count = player_count - 1 }))
				expect_true(s.match:start())
				H.run_to_finish(s, MAX_SECONDS)
				return s
			end

			local function counts()
				local lo, hi = def.min_players, math.min(def.max_players, 65)
				local mid = math.floor((lo + hi) / 2)
				return { lo, mid, hi }
			end

			it(def.name .. ": is accepted by the registry", function()
				H.new_session({ games = { def } })
			end)

			it(def.name .. ": always ends on its own, for min/mid/max player counts", function()
				for _, n in ipairs(counts()) do
					local s = play(n, 1)
					expect_equal(#s.events_named("round_ended"), 1, "players=" .. n)
				end
			end)

			it(def.name .. ": only eliminates players who were in the round", function()
				for _, n in ipairs(counts()) do
					local s = play(n, 2)
					local started = s.events_named("round_started")[1]
					local in_round = {}
					for _, id in ipairs(started.participants) do in_round[id] = true end
					local seen = {}
					for _, e in ipairs(s.events_named("player_eliminated")) do
						expect_true(in_round[e.id], "eliminated stranger " .. tostring(e.id))
						expect_true(not seen[e.id], "eliminated twice " .. e.id)
						seen[e.id] = true
					end
				end
			end)

			it(def.name .. ": is deterministic for a given rng seed", function()
				local function outcome(seed)
					local s = play(def.min_players, seed)
					return s.match:status().results[1].eliminated
				end
				expect_equal(outcome(5), outcome(5))
			end)
		end
	end
end)
