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
| `tests/fixtures/games.lua` | FAKE games for exercising the engine. Never shipped |
| `tests/support/harness.lua` | Session builder, seeded rng, `run_until`, file helpers |

## Writing a new spec
- Name it for the behaviour. Arrange through `join/configure`, act through `start/tick/player_action`, assert through `status/events`.
- Use `H.fast{...}` to skip countdowns, `H.run_until(session, predicate)` to advance time.
- Use a seeded rng (`seed = n`) for anything random so failures reproduce.
- Bug fix? Write the failing spec first.

## Not covered (needs a real Luanti)
Rendering, physics, real entities, formspec appearance, mapgen/emerge timing. Try these by hand and
keep adapter code thin so there is little to get wrong.
