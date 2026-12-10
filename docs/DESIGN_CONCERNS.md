# Design concerns

LLMs and reviewers: add problems you notice here. **Describe, don't decide.** A human resolves each
entry (by changing a spec) and then marks it resolved.

Format:

```
## [open] Short title            (date, who raised it)
Where: file / spec / system
Problem: what is unclear, inconsistent, exploitable or unfair
Why it matters:
Options (optional, not a decision):
```

## [open] Bots versus minigames that need physical movement   (project setup)
Where: `unchie_core/src/match.lua`, `docs/MINIGAME_CONTRACT.md`
Problem: the scaffold models bots at the logic level — a minigame's `bot_intent(id, dt)` returns abstract actions that
the match feeds to `on_action`. Games where bodies physically move (e.g. a freeze game) may need bots that
move in the world, which the logic layer can't express yet.
Why it matters: decides whether bot behaviour lives in each game's logic or in world adapters.
Options: keep abstract intents and let the game's adapter animate bots from them; or add a movement model to the contract.

## [open] Games for fewer or more players than are alive   (project setup)
Where: `unchie_core/src/match.lua` (`_begin_round`)
Problem: a game whose player range doesn't fit the survivors is currently skipped (and its playlist slot is used up).
Why it matters: a playlist could silently lose rounds late in a match.
Options: skip (current); let the designer specify a fallback game; end the match; split players into groups.

## [open] Winners when the playlist ends with several survivors   (project setup)
Where: `unchie_core/src/match.lua` (`_finish`)
Problem: everyone alive after the last round is a co-winner. The design may want a tiebreaker or final round.

## [open] Which seed scope should a minigame's map use by default?   (2026-12-08, LLM: worldgen change)
Where: `docs/WORLDGEN.md` (Seeds and scopes), `docs/minigames/_TEMPLATE.md`
Problem: a minigame can build its map from `seeds.round` (new each round), `seeds.game` (same whenever that game is played in the
match) or `seeds.match` (one family per tournament). The minigame spec template has no field for this, so each spec would have to say it.
Why it matters: it decides whether players can learn a map across rounds, and whether replays/tournaments feel the same or fresh.
Options: add a "Map" section (scope, chunk set, ruleset) to the spec template; or pick one default for every game.

## [open] Seed visibility and map prediction   (2026-12-08, LLM: worldgen change)
Where: `unchie_core/src/match.lua` (`match_started` event, `status().seed`), setup form
Problem: the match seed is announced so matches can be replayed, but anyone who knows a seed (and the chunk set) can compute the
whole map, spawn points and hazards before the round starts. Players who see the seed in chat could prepare or tell others.
Why it matters: it can break surprise-based or hidden-information minigames; it also helps tournament fairness and replays.
Options: reveal the seed only after the match; show it only to `game_edit`; reveal a derived label; keep it public by design.

## [open] Seeds and chunk-set versions   (2026-12-08, LLM: worldgen change)
Where: `docs/WORLDGEN.md` (Determinism contract), `unchie_core/src/chunks.lua`
Problem: the seed alone does not identify a map: adding a chunk or changing weights/sockets/rotations changes what an old seed
produces. A tournament seed written down today may build a different map after a content update.
Why it matters: "replay seed X" and "same map for everyone on every server" only hold for one version of the chunk set.
Options: a content/version label that is shown and stored with the seed; freeze chunk sets per season; accept the drift.

## [open] What happens if a map cannot be generated?   (2026-12-08, LLM: worldgen change)
Where: `Layout.generate` (`no_valid_layout`), `unchie_core/src/match.lua` (`_begin_round`)
Problem: tight rules can fail for some seeds. The engine does not currently react: a minigame that gets `nil, "no_valid_layout"`
has no specified fallback, and the match does not skip or retry a round for it.
Why it matters: a round that cannot start could stall or crash a match.
Options: require designers to test many seeds (documented, not enforced); retry with a derived seed; skip the round (like a
wrong player count); fall back to a designer-supplied simple layout.

## [open] Fairness of generated maps   (2026-12-08, LLM: worldgen change)
Where: `docs/WORLDGEN.md`
Problem: a seed is the same for everyone, but nothing measures whether a generated map is balanced (equal distance to goals,
spawn quality, hazards near spawns). Random maps may favour some players or positions.
Why it matters: elimination games feel unfair when a map is lopsided.
Options: designers pin spawn/goal chunks with `fixed`; add per-minigame validity checks on generated layouts; regenerate
rejected layouts from derived seeds.

## [open] Bots and generated maps   (2026-12-08, LLM: worldgen change)
Where: `docs/MINIGAME_CONTRACT.md` (`bot_intent`), `unchie_bots`
Problem: bot intents are abstract; a map that differs every round means any bot movement needs navigation over a layout the
bots have not seen before. This extends the open concern about bots and physical movement.
Why it matters: bots may be unable to play games that depend on moving through a generated arena.
Options: let a game's logic compute paths on `layout` cells (they are available to it); define a bot movement model.

## [open] Where do generated arenas live in the world, and for how long?   (2026-12-08, LLM: worldgen change)
Where: not built (adapter), `docs/WORLDGEN.md` ("Not built yet")
Problem: layouts are abstract. Choosing an origin, emerging and placing chunks, running several arenas at once, and cleaning up
after a round are undecided and need real Luanti to try.
Why it matters: affects performance, griefing between arenas and lobby safety.
Options: one reusable arena area cleared each round; a fixed grid of arena slots; separate dimensions/areas per minigame.

## [open] Layout size and shape limits   (2026-12-08, LLM: worldgen change)
Where: `unchie_core/src/ruleset.lua`
Problem: a layout is a bounded square-cell grid up to 64x64 chunks; chunks cover one cell; there are no non-square or multi-cell
chunks and no infinite worlds.
Why it matters: a human may want bigger, irregular or streamed maps (e.g. a very large open arena).
Options: keep as is; add multi-cell footprints; add a separate chunk-streaming generator.

