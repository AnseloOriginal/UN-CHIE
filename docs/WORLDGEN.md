# Map generation (worldgen)

> **Pillar:** UN & CHIE has **no pre-created maps**. Every arena is *assembled at runtime* from
> human-designed **chunks** under human-written **rules**, using a **deterministic seed**. The same
> seed always produces the same map. A seed can belong to a server, a tournament, a game or a round.

This file is the reference for the pure-logic side (everything in `unchie_core/src`). Placing a generated
layout into the Luanti world is adapter work and is **not built yet** (see [Not built yet](#not-built-yet)).

## Who decides what

| What | Who | Where |
|------|-----|-------|
| Which chunks exist, what they look like, their sockets and weights | **Human designer** | chunk mods calling `unchie.register_chunk` |
| The rules a minigame's map follows (size, border, limits, pinned chunks) | **Human designer**, in the minigame's spec | `docs/minigames/<name>.md` and its `logic.lua` |
| How seeds, random streams, layouts and noise *work* | Code (LLMs may maintain it) | `unchie_core/src/{seed,rng,noise,chunks,ruleset,layout}.lua` |

LLMs must not invent chunks, rulesets or map ideas ([AGENTS.md](../AGENTS.md) rule 1). Fake chunks for
tests live in `tests/fixtures/chunks.lua` and are never shipped.

## The pieces

| Piece | File | Job |
|-------|------|-----|
| `Seed` | `seed.lua` | Turn what a person typed into a seed; derive child seeds for scopes; frozen hashing primitives |
| `Rng` | `rng.lua` | Seeded random stream (`int`, `range`, `chance`, `pick`, `weighted`, `shuffle`, `fork`, `as_fn`) |
| `Noise` | `noise.lua` | `value2` / `fbm2`: a smooth value for any `(x, z)`, independent of generation order |
| `Chunks` | `chunks.lua` | The library of chunk definitions (`unchie.chunks`) |
| `Ruleset` | `ruleset.lua` | Validates a ruleset; returns an error code for mistakes |
| `Layout` | `layout.lua`, `layout_view.lua` | `generate(chunks, ruleset, seed)`: the assembler; and the layout object you read results from |

In a running game: `unchie.worldgen` = `{ generate, Seed, Rng, Noise }`, `unchie.chunks`,
`unchie.register_chunk(def)`. In minigame logic: `ctx.worldgen` (same table) and `ctx.seed` / `ctx.seeds`.

## Determinism contract

For a fixed **(chunk library, ruleset, seed)** the result is identical on every machine and every Lua
(Lua 5.1, LuaJIT and 5.4: CI runs the whole suite on each). Rules that keep it true:

1. **Never** use `math.random`, `os.time`, `os.clock` or table iteration order to make map decisions.
   Randomness comes from a seed (`ctx.seed`, `Rng`). `architecture_spec` enforces the first part.
2. **Be order independent.** A chunk's contents must depend only on its own seed and position, not on
   which chunk was generated before it. Use `Rng.new(cell.seed)` or `Rng.at(seed, "label", x, z)` and
   `Noise.*(seed, x, z)`, not one shared stream that several chunks pull from in turn.
3. **The algorithm is frozen.** `seed.lua`'s hashing, `Rng`'s mapping and `Noise`'s formulas are pinned by
   values in `tests/specs/seed_spec.lua`. If those fail, saved seeds would silently change their maps.
   Restore the algorithm, or treat it as a deliberate, announced breaking change.
4. **The chunk set is part of the seed's meaning.** Adding a chunk, or changing weights, sockets or rotations,
   changes the maps old seeds produce. Registration *order* does not matter (the solver sorts chunk names),
   but the *contents* of the library do. See `DESIGN_CONCERNS.md` ("Seeds and chunk-set versions").
5. Noise returns floats (IEEE doubles, only `+ - * /`). Turn them into integers with `math.floor` before
   using them as world coordinates.

## Seeds and scopes

A seed is an integer in `[0, 2^32)`. People can supply a number or text:

- `12345` and `"12345"` are the same seed (so a seed shown on screen can be typed back in);
- other text is hashed (`"squid game"`); surrounding spaces are ignored; max 64 characters;
- blank is "no seed"; fractions, infinities, tables and longer text are invalid (`invalid_seed`).

Scopes form a tree; each child is `Seed.derive(parent, label...)`, a pure function of the parent and labels:

```
server seed ──▶ match (tournament) seed ──▶ game seed  (same every time that game is played in the match)
                                       └──▶ round seed (differs every round)
```

| Scope | Where it comes from | Seen in the minigame as |
|-------|---------------------|-------------------------|
| **server** | optional. Engine setting `unchie_seed` (settings menu or `minetest.conf`), or `api.create({seed = ...})` | `ctx.seeds.server` (nil if unset) |
| **match / tournament** | 1) the **Map seed** field in the setup form (`seed` in `configure`), else 2) derived from the server seed and the number of matches this session has started, else 3) drawn once from the session rng. Always announced in the `match_started` event and `match:status().seed`, so any match can be replayed | `ctx.seeds.match` |
| **game** (per minigame) | `Seed.derive(match, "game", <game name>)` | `ctx.seeds.game` |
| **round** | `Seed.derive(match, "round", <round number>, <game name>)` | `ctx.seeds.round` = `ctx.seed` |

A minigame's designer decides which scope its map uses: `ctx.seeds.round` for a new map every round,
`ctx.seeds.game` for the same map each time the game is played in the match, `ctx.seeds.match` for one
map family per tournament. For anything finer (per team, per arena) derive your own:
`Seed.derive(ctx.seeds.round, "team", 2)`.

The `round_started` event carries `seed` and `seeds`, so an adapter can build the same map the logic used.

## Registering chunks

```lua
-- in a chunk mod (depends = unchie_core); `author` is the human who designed the chunk
unchie.register_chunk({
	name      = "mymod:some_chunk",        -- "modname:chunk_name"
	author    = "Human designer",          -- REQUIRED
	weight    = 1,                         -- relative chance (> 0, default 1)
	sockets   = { n = "open", e = "wall", s = "open", w = "wall" },
	rotations = { 0, 1 },                  -- allowed quarter-turns clockwise (default {0})
	data      = { },                       -- anything: schematic name, spawn points, ... (opaque to logic)
})
```

**Sockets** are connector kinds on the four sides (`n` = -z, `e` = +x, `s` = +z, `w` = -x). Touching sockets
must be equal; a missing side or `"*"` fits anything. A rotation of `r` turns the chunk clockwise (north goes
to east), and its sockets turn with it. A chunk with more rotations is **not** more common: its weight is
shared between its rotations.

## Rulesets

A ruleset is a plain table written by the minigame's designer:

| Field | Meaning |
|-------|---------|
| `cols`, `rows` | Grid size in chunks, 1..64 each (required) |
| `chunk_size` | Edge length of one chunk in nodes (default 16); used by `world_origin` / `locate` |
| `pool` | Chunk names that may be drawn (default: every registered chunk) |
| `border` | Socket kind required on every outward-facing edge of the grid |
| `no_adjacent_repeat` | `true`: touching cells never hold the same chunk |
| `limits` | `{ ["mod:chunk"] = { min = 1, max = 3 } }` how often a chunk may appear in the whole map |
| `fixed` | `{ { x = 0, z = 0, chunk = "mod:spawn", rotation = 0 } }` pinned chunks (0-based cells) |
| `connected` | Socket kind (e.g. `"open"`): every cell must be reachable through sides with that socket |
| `max_attempts` | Retries with derived seeds if a search dead-ends (default 25) |
| `max_steps` | Search budget per attempt (default `max(5000, 50 * cells)`) |

Unknown option names are errors, so typos are caught rather than ignored.

## Generating and reading a layout

```lua
local layout, err = ctx.worldgen.generate(RULES, ctx.seeds.round)
if not layout then ... end   -- err is a code, see below
```

Error codes: `empty_seed`, `invalid_seed`; ruleset mistakes (`invalid_size`, `unknown_option: x`,
`unknown_chunk: x`, `empty_pool`, `invalid_limits: x`, `limits_exceed_grid`, `limit_chunk_not_placeable: x`,
`fixed_out_of_bounds`, `fixed_overlap`, `fixed_rotation_not_allowed: x`, ...); `fixed_conflict` (pinned chunks
cannot sit together); and `no_valid_layout` (the rules are too tight for this chunk set; the solver tried
`max_attempts` seeds). Everything except `no_valid_layout` is a bug in the ruleset.
**A minigame's own spec should generate layouts for many seeds (say 100) and require that none fails,**
because a map that cannot be built at runtime breaks a round.

The layout:

| | |
|--|--|
| `layout.seed`, `.attempt`, `.cols`, `.rows`, `.chunk_size` | Data fields |
| `layout.cells` | Row-major list (z outer, x inner) of `{ x, z, chunk, rotation, sockets, fixed, data, seed }` |
| `layout:get(x, z)` | One cell, or nil outside the grid |
| `layout:each()` | `for cell in layout:each() do` |
| `layout:counts()` | `{ [chunk name] = count }` |
| `layout:signature()` / `:checksum()` | Text / number identity; equal means identical map. Good for logs |
| `layout:world_origin(x, z, origin)` | World `{x, z}` of a cell's lowest corner |
| `layout:locate(wx, wz, origin)` | `cell, local_x, local_z` for a world position, or nil |

Treat cells and `data` as read-only. `cell.seed` depends only on `(layout seed, x, z)`: fill a chunk's
variable content (decoration, loot positions, heights) from it so it never depends on generation order:

```lua
local rng = ctx.worldgen.Rng.new(cell.seed)
local height = math.floor(ctx.worldgen.Noise.fbm2(cell.seed, wx, wz, { scale = 24 }) * 8)
```

Generating twice from the same inputs is safe and gives the same layout, so the logic and its adapter may each
call `generate` instead of passing the layout between layers (the adapter gets the seeds from `round_started`).

## How the solver works (so rulesets can be tuned)

Cells are filled in row-major order. For each cell the candidates are every allowed `(chunk, rotation)` whose
sockets fit the neighbours already placed and the border, that is under its `max`, and that obeys
`no_adjacent_repeat`. They are tried in weighted-random order (drawn from the seeded stream); on a dead end the
search backtracks. A branch is cut early if the remaining cells cannot cover the `min` counts still owed. If an
attempt dead-ends or exceeds `max_steps`, attempt `k + 1` starts from a seed derived from `(seed, "attempt", k)`.
If `connected` is set, a finished layout that is not fully connected counts as a failed attempt. It is iterative
(no recursion), so a 64x64 grid is safe on LuaJIT's small stack. Tight rules (many `min`s, narrow sockets) cost
attempts; if you see high `layout.attempt` numbers, loosen the rules or add chunk variety.

## Not built yet

- **Placing layouts in the world** (schematics / VoxelManip, emerging, choosing and cleaning arena origins,
  several arenas at once). Needs real Luanti; keep it a thin adapter that reads `layout.cells[i].data`.
- **Per-chunk content fillers** run by the engine. For now minigame code uses `cell.seed` itself.
- Multi-cell chunks, non-square grids, and infinite/streamed worlds (a layout is a bounded grid up to 64x64).
- A settings UI for the server seed beyond `settingtypes.txt`.

Open design questions are in [DESIGN_CONCERNS.md](DESIGN_CONCERNS.md).
