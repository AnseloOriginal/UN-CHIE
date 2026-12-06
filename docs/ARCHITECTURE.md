# Architecture

## Modules

| Mod | Layer | Responsibility |
|-----|-------|----------------|
| `unchie_core` | logic (+ tiny init) | `Registry` (minigame definitions), `Config` (validate a setup), `Playlist` (what's next: ordered or random), `Roster` (humans + bots, alive/eliminated), `Match` (state machine), `Events` (bus). Publishes `unchie.*`. |
| `unchie_platform` | adapter | Privilege `game_edit`, `/unchie` command dispatcher, join/leave hooks, the globalstep that calls `match:tick`, chat announcements. |
| `unchie_lobby` | logic (`src/form.lua`) + adapter | Lobby platform and spawn; the setup form where a `game_edit` player picks **playlist or random, which games, rounds, number of bots**. |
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

## How the layers talk

- **Down (adapter → core):** call `unchie.match:*` (`join`, `leave`, `player_action`, `tick`, `configure`, `start`, `reset`, `status`).
- **Up (core → adapter):** subscribe to `unchie.events`. Event list is at the top of `unchie_core/src/match.lua`.
- Adapters never edit core state; the core never calls the engine.

## Adding a minigame (a human designs it; then)

1. Human writes `docs/minigames/<name>.md` (copy `_TEMPLATE.md`).
2. Create `mods/unchie_game_<name>/` with `mod.conf` (`depends = unchie_core`), `logic.lua`, `init.lua`.
3. `logic.lua` returns the definition (pure). `init.lua` does `unchie.register_minigame(dofile(modpath.."/logic.lua"))`
   and subscribes to `round_started` / `round_ended` filtered by its game name to build the arena, move players, etc.
4. Add `tests/specs/games/<name>_spec.lua`. The contract spec picks the game up automatically.
