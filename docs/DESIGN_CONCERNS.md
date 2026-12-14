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
Answer (requester, 2026-12-14): all co-winners, full win points each. See `docs/SCORING.md`. To be marked resolved by a human.


## [open] Points can be farmed                                  (2026-12-14, LLM)
Where: `docs/SCORING.md`, `unchie_core/src/scoring.lua`
Problem: a lone human, or a match against only bots, still earns points for surviving. Whoever has `game_edit`
chooses the bots, games and rounds, and can repeat such matches.
Why it matters: the all-time leaderboard may stop reflecting competition.
Options: require a minimum number of humans; score only some setups; leave as is.

## [open] Scoring cases the answers did not cover               (2026-12-14, LLM)
Where: `docs/SCORING.md`
Problem: the value of 2nd place was not clearly stated; also open are points per match or per round, the place
after tied winners, a match with no survivor, and bots taking places. Current behaviour is listed in `docs/SCORING.md`.
Why it matters: each changes who tops the leaderboard.
