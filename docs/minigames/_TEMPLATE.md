# <Minigame name>  — HUMAN-OWNED SPEC

> Copy this file to `docs/minigames/<name>.md`. Only a human writes or changes it.
> An LLM implements what is written here and nothing more. Anything unclear becomes an entry in
> `docs/DESIGN_CONCERNS.md`, not a guess.

- **Registry name:** `unchie_game_<name>:<name>`
- **Designer (goes in `author`):**
- **Inspired by:**
- **Players:** min ___ / max ___
- **Bots allowed:** yes / no  — how should a bot behave?

## Goal
What must a player do to survive?

## Rules
Step by step, what happens from start to end.

## Elimination
Exactly who is eliminated, when, and how many (fixed number, percentage, everyone who fails, ...).

## Map
Maps are never pre-built; they are generated from a seed, chunks and rules (see `docs/WORLDGEN.md`).
Write "no generated map" if this game has no arena. Otherwise decide:
- **Seed scope:** `round` (new map every round), `game` (same map whenever this game is played in the match) or
  `match` (one map family per tournament). Anything finer (per team, per arena)? Say how.
- **Chunks:** which chunks (by registry name) may be used, and which are required or limited (min/max counts).
- **Ruleset:** grid size (cols x rows, max 64 x 64), chunk size, border socket, pinned chunks (spawn, goal...),
  whether every cell must stay reachable (`connected`), whether neighbours may repeat a chunk.
- **Map and fairness:** what must be true of every generated map for the game to be fair (equal spawn distance, no
  hazard next to a spawn...). The implementer will not guess this.
- **If a map cannot be generated:** what should happen (retry, skip the round, use a fallback layout)?
- **Randomness inside chunks:** what varies per chunk (loot, decoration, heights) and what must never vary.

## Time limit / end condition
How the round is guaranteed to end.

## Edge cases the designer has decided
(Player leaves mid-round, everyone fails, ties, only one player, ...)

## Out of scope
