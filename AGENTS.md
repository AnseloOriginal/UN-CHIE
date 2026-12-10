# Rules for LLMs (and humans) working on UN & CHIE

This project is a Luanti game of survival minigames inspired by Squid Game, Tomodachi Game and
The Hunger Games. Most of the code is written by LLMs. These rules keep that safe.
**Read this whole file before changing anything.** If a task conflicts with a rule, stop and ask.

## Rule 1 — Humans decide what the game IS. LLMs never do.

Only humans may decide the core idea of the game and add, remove, rename or redesign minigames.

You MAY:
- Implement a minigame **from a human-written spec** in `docs/minigames/<name>.md`.
- Spot problems and write them in `docs/DESIGN_CONCERNS.md` (ambiguity, contradictions, exploits,
  balance, unfairness, missing edge cases, impossible player counts, griefing). Describe the problem
  and, if you like, options. **Do not pick an option and build it.**
- Fix bugs, refactor, improve tests and tooling, as long as game behaviour a human specified is unchanged.

You MUST NOT:
- Invent a minigame, or add one "as an example". (Test fixtures in `tests/fixtures/` are fake games for
  testing the engine; they are never shipped and never copied into `mods/`.)
- Invent map **chunks** or **rulesets**, or ship a pre-built map. Chunks and the rules a minigame's map follows are
  game design: humans write them (`author` is required on every chunk). Fake chunks for tests live in
  `tests/fixtures/chunks.lua` only.
- Change `docs/GAME_DESIGN.md` or any `docs/minigames/*.md` spec. Those are human-owned.
- Fill gaps in a spec by guessing. If the spec does not say, write a concern and implement only what is specified
  (or stop and ask).
- Register a minigame without `author` = the human who designed it.

`.github/CODEOWNERS` makes the owner review every change to those files. Turn on
"Require review from Code Owners" in branch protection so this is enforced, not just advised.

## Rule 2 — Separation of concerns

Three layers. Dependencies point **down only**.

```
 ADAPTERS (talk to Luanti)     unchie_platform, unchie_lobby/init.lua, unchie_bots,
                               unchie_game_*/init.lua   (world, arenas, nodes, entities, formspec I/O)
        │ call
        ▼
 LOGIC (pure Lua, no engine)   unchie_core/src/*, unchie_lobby/src/*, unchie_game_*/logic.lua
        │ nothing below
```

- **Logic files never touch the engine**: no `core.*`, `minetest.*`, `vector.*`, `os.*`, `io.*`, `math.random`.
  Time comes from `tick(dt)`; randomness from the injected `rng`. `tests/specs/architecture_spec.lua` enforces this.
- **Adapters stay thin**: translate engine callbacks into core calls and core events into engine effects.
  No rules, scoring or state decisions in adapters.
- **Mods talk through the public API only**: `unchie.match`, `unchie.registry`, `unchie.events`,
  `unchie.register_minigame`, `unchie.bots`, `unchie.lobby`. Never read or write another mod's private tables.
  Prefer events over direct calls when one mod reacts to another.
- **One reason to change per file.** If a file grows past roughly 300 lines or does two jobs, split it.
- **A minigame is its own mod** `mods/unchie_game_<name>/` with:
  `mod.conf`, `logic.lua` (pure; returns the definition), `init.lua` (registers it + world adapter).
  See `docs/MINIGAME_CONTRACT.md`.

Details and the full module map: `docs/ARCHITECTURE.md`.

## Rule 3 — End-to-end tests of logic, not code

Run before you finish: `lua tests/run.lua` (Lua 5.1 or LuaJIT; no other dependencies).

- Tests describe **behaviour a player or game_edit user could observe**, in plain language
  ("a player who leaves mid-round is eliminated"), and drive the system through the **public API**
  (`join`, `configure`, `start`, `tick`, `player_action`, `status`, events).
- Do **not** test private fields, call internals, or assert "function X was called". Do not mock our own modules.
  If you cannot observe it through the public API, either it does not matter or the API is missing something.
- Every new behaviour or bug fix comes with a spec. For a bug: write the failing spec first.
- Every real minigame is run through `tests/specs/minigame_contract_spec.lua` automatically. Also write
  `tests/specs/games/<name>_spec.lua` covering the rules in its human-written spec.
- Never weaken or delete a test to make it pass. If a test is wrong, explain why in your message.
- Adapters cannot be fully tested without Luanti. Keep them thin, extend `tests/specs/glue_spec.lua` for wiring and
  permissions, and **say clearly in your final message what you could not verify in the engine**.

More: `docs/TESTING.md`.

## Conventions

- Lua 5.1 / LuaJIT syntax only (no `goto`, `//`, bit operators, integer division, `table.unpack` without a fallback).
- Tabs for indentation in Lua, as in the Luanti ecosystem.
- Player ids are Luanti player names; bot ids look like `bot:3` (colon cannot occur in a player name).
- Privilege `game_edit` gates configuring/starting/resetting a match. Never bypass it in adapters.
- **Maps are generated, never pre-created.** Anything about a map (layout, spawns, loot, decoration) must be a pure
  function of a seed: use `ctx.seed`/`ctx.seeds` and `ctx.worldgen` (`docs/WORLDGEN.md`), never `math.random`, time,
  or iteration order. Do not change the algorithms in `unchie_core/src/seed.lua`, `rng.lua`, `noise.lua` or `layout.lua`
  without updating the pinned values in `tests/specs/seed_spec.lua` on purpose: it changes every map made from a saved seed.
- Keep changes small and focused; update the docs in the same change when you alter a contract.
