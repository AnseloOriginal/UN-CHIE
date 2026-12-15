# Architecture

## Modules

| Mod | Layer | Responsibility |
|-----|-------|----------------|
| `unchie_core` | logic (+ tiny init) | `Registry` (minigame definitions), `Config` (validate a setup), `Playlist` (what's next: ordered or random), `Roster` (humans + bots, alive/eliminated), `Match` (state machine), `Events` (bus), `Scoring` and `Leaderboard` (see [SCORING.md](SCORING.md); emits `round_scored`, `leaderboard_changed`). **Map generation:** `Seed`, `Rng`, `Noise`, `Chunks` (chunk library), `Ruleset`, `Layout` (see [WORLDGEN.md](WORLDGEN.md)). Publishes `unchie.*`. |
| `unchie_platform` | adapter | Privilege `game_edit`, `/unchie` command dispatcher, join/leave hooks, the globalstep that calls `match:tick`, chat announcements. |
| `unchie_lobby` | logic (`src/plan.lua`, `lobby.lua`, `walker.lua`, `hud.lua`, `form.lua`) + adapter | The lobby building (per-player cubicles around a main area, red shell, lava), its rules (no hitting, lava respawn), the next-game overlay, bot walking, and the setup form. See `docs/LOBBY.md`. |
| `unchie_player` | logic (`src/appearance.lua`, `pose.lua`, `form.lua`) + adapter | Base player model with elbow/knee joints, SkinDB skins, name colour. See `docs/PLAYER_MODEL.md`. |
| `player_api` | adapter | Minimal Minetest-Game-compatible `player_api` (needed by SkinDB). |
| `skinsdb` | third party (vendored copy) | Skin storage and list. Not ours; GPLv3. See `mods/skinsdb/VENDORED.md`. |
| `unchie_bots` | adapter | Bot entity bodies (`unchie.bots.spawn/remove`). Decisions are made by minigame logic, not here. |
| `unchie_game_<name>` | logic (`logic.lua`) + adapter (`init.lua`) | One per human-designed minigame. |

## Match flow

```
LOBBY ──start()──▶ COUNTDOWN ──▶ PLAYING ──round over──▶ INTERMISSION ─┐
  ▲                                 ▲                                   │
  │                                 └───────────────────────────────────┘
  └──reset()────────────────── FINISHED ◀── playlist exhausted / one left / no humans left
```

- `game_edit` user configures in LOBBY (`configure`), then `start()`. Bots are added at start.
- Players who join after start are spectators until the next match. Leaving mid-match eliminates.
- A solo human plays the whole playlist; otherwise the match ends when one participant is left.
- A round is skipped (event `round_skipped`) if alive players don't fit the game's `min/max_players`.

## Maps are generated, not built

There are no pre-created maps. A map is a pure function of a **seed**, a **chunk library** and a **ruleset**
(`docs/WORLDGEN.md`). The core owns the seed tree (server → match/tournament → game → round) and hands each
minigame `ctx.seed`, `ctx.seeds` and `ctx.worldgen`; the `round_started` event carries the same seeds so an
adapter can build the same map in the world. Chunks are registered by chunk mods with `unchie.register_chunk`
and are human-designed. Placing a layout in the Luanti world is adapter work and is not built yet.

## How the layers talk

- **Down (adapter → core):** call `unchie.match:*` (`join`, `leave`, `player_action`, `tick`, `configure`, `start`, `reset`, `status`).
- **Up (core → adapter):** subscribe to `unchie.events`. Event list is at the top of `unchie_core/src/match.lua`.
  `match_started` and `round_started` carry the seeds needed to rebuild a map.
- Adapters never edit core state; the core never calls the engine.

## Adding a minigame (a human designs it; then)

1. Human writes `docs/minigames/<name>.md` (copy `_TEMPLATE.md`).
2. Create `mods/unchie_game_<name>/` with `mod.conf` (`depends = unchie_core`), `logic.lua`, `init.lua`.
3. `logic.lua` returns the definition (pure). If the game has a map, it comes from `ctx.worldgen.generate(rules, ctx.seeds.<scope>)`, never from a pre-built world. `init.lua` does `unchie.register_minigame(dofile(modpath.."/logic.lua"))`
   and subscribes to `round_started` / `round_ended` filtered by its game name to build the arena, move players, etc.
4. Add `tests/specs/games/<name>_spec.lua`. The contract spec picks the game up automatically.
