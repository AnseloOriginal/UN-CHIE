# Minigame contract

`logic.lua` of a minigame mod returns this table (validated by `Registry:register`):

```lua
return {
	name        = "unchie_game_foo:foo", -- "modname:game", unique
	title       = "Foo",                  -- shown to players
	description = "One line.",
	author      = "Human designer",      -- REQUIRED: the human who designed it (AGENTS.md rule 1)
	min_players = 2,
	max_players = 32,

	-- Called once per round. ctx = {
	--   participants = { "alice", "bot:1", ... },  -- everyone alive, in join order
	--   kinds        = { alice = "human", ["bot:1"] = "bot" },
	--   rng          = function(n) -> integer 1..n } -- the ONLY source of randomness
	create = function(ctx)
		return {
			on_tick     = function(self, dt) end,        -- required: advance time by dt seconds
			is_finished = function(self) return false end, -- required: true when the round is over
			get_result  = function(self)                   -- required: called once, after is_finished()
				return { eliminated = { "alice" } }        -- ids eliminated THIS round
			end,

			on_action     = function(self, id, action, data) end, -- optional: a player/bot did something
			bot_intent    = function(self, id, dt) end,           -- optional: return {action=, data=} or nil
			on_player_left = function(self, id) end,              -- optional: a participant disconnected
		}
	end,
}
```

## Guarantees the engine gives
- `on_tick` is called with real elapsed seconds; bots' `bot_intent` is polled each tick before `on_tick`
  and its result is delivered to `on_action`.
- A participant who leaves is eliminated by the engine; `on_player_left` is only a notification.
- Ids in `eliminated` that are not alive participants are ignored.

## Guarantees the minigame must give (checked automatically by `minigame_contract_spec`)
1. **Terminates on its own** for the min, middle and max player count, even if no human ever acts.
2. **Only eliminates players who were in the round**, each at most once.
3. **Deterministic** for a given rng seed (use `ctx.rng`, never `math.random`/`os.time`).
4. `logic.lua` uses no engine API (see `architecture_spec`). World effects go in `init.lua`.
