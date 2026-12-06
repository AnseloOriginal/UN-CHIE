# UN & CHIE

A game of luck and wits. A [Luanti](https://www.luanti.org/) game of survival minigames inspired by
Squid Game, Tomodachi Game and The Hunger Games.

- Players gather in a **lobby**. A player with the `game_edit` privilege picks the **playlist** (or **random**)
  and the **number of bots**, then starts the match (`/unchie setup`, `/unchie start`).
- Each round is a **minigame**; losers are eliminated until a winner remains.
- Minigames are designed by **humans only**. See [AGENTS.md](AGENTS.md).

## Status
Scaffold: lobby, match engine, bots, setup form and the test suite exist. **There are no minigames yet** and the game
has no base content (player model, sounds, etc.). Nothing here has been run inside Luanti yet; the logic is covered by tests
(below), the engine glue is only tested against a fake engine.

## Running it
1. Put this folder in Luanti's `games/` directory as `unchie` (or clone it there).
2. Create a world with the **UN & CHIE** game (singlenode mapgen).
3. Commands: `/unchie help`. Grant yourself `game_edit` (`/grant <name> game_edit`) if not in singleplayer.

## Tests
```
lua tests/run.lua
```
Needs only Lua 5.1/LuaJIT. See [docs/TESTING.md](docs/TESTING.md).

## For contributors and LLMs
- [AGENTS.md](AGENTS.md): the three rules (humans own game design, separation of concerns, behaviour tests)
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), [docs/MINIGAME_CONTRACT.md](docs/MINIGAME_CONTRACT.md)
- [docs/GAME_DESIGN.md](docs/GAME_DESIGN.md) (human-owned), [docs/DESIGN_CONCERNS.md](docs/DESIGN_CONCERNS.md)

MIT licensed.
