# Testing

```
lua tests/run.lua            # everything
lua tests/run.lua match_flow # only spec files whose path contains "match_flow"
```
Needs only Lua 5.1/LuaJIT (or newer). No luarocks, no Luanti.

## What we test: behaviour, not code

A spec reads like a rule of the game:

```lua
it("a player who leaves mid-round is eliminated", function()
	local s = running_match()
	s.match:leave("bob")
	expect_true(not alive_set(s)["bob"])
end)
```

It uses only the public API through `tests/support/harness.lua`, simulates time with `tick`, and
asserts on `status()` and emitted events. Refactoring internals must never break a spec; changing a rule must.

## Layout

| Path | What |
|------|------|
| `tests/specs/*_spec.lua` | End-to-end behaviour specs (auto-discovered) |
| `tests/specs/minigame_contract_spec.lua` | Runs every real `mods/unchie_game_*` through the contract |
| `tests/specs/architecture_spec.lua` | Logic files stay free of the engine API |
| `tests/specs/glue_spec.lua` | The real Luanti mods booted against a fake engine (wiring + permissions) |
| `tests/specs/seed_spec.lua` | Seeds, random streams and noise, including **pinned values** that keep saved seeds meaning the same map |
| `tests/specs/layout_spec.lua` | Layout generation: repeatability, sockets, border, limits, pinned chunks, connectivity, errors |
| `tests/specs/match_seed_spec.lua` | Server/match/game/round seeds, replay, and a minigame building the same map from the same seed |
| `tests/fixtures/games.lua` | FAKE games for exercising the engine. Never shipped |
| `tests/fixtures/chunks.lua` | FAKE map chunks for exercising layout generation. Never shipped |
| `tests/support/harness.lua` | Session builder, seeded rng, `run_until`, file helpers |

## Pinned values (do not "fix" them)
`seed_spec` pins exact numbers produced by the hashing, random streams and noise. They exist so that a refactor
cannot quietly change every map made from a saved seed. If one fails, restore the algorithm; changing it is a
deliberate, announced breaking change (see `docs/WORLDGEN.md`, "Determinism contract").

## Several Lua versions
Map generation must match across Lua 5.1, LuaJIT and 5.4, so CI runs the suite on all three:
`lua5.1 tests/run.lua && luajit tests/run.lua && lua5.4 tests/run.lua`.

## Writing a new spec
- Name it for the behaviour. Arrange through `join/configure`, act through `start/tick/player_action`, assert through `status/events`.
- Use `H.fast{...}` to skip countdowns, `H.run_until(session, predicate)` to advance time.
- Use a seeded rng (`seed = n`) for anything random so failures reproduce.
- Bug fix? Write the failing spec first.

## Not covered (needs a real Luanti)
Rendering, physics, real entities, formspec appearance (including the lobby's Map seed field), placing generated layouts into the world, mapgen/emerge timing. Try these by hand and
keep adapter code thin so there is little to get wrong.
