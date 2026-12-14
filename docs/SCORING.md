# Scoring and leaderboards

## What was asked (verbatim answers, 2026-12-14)

> How should players earn points in a match? "Winner = 3, 2nd Place if applicable and third = 1. The minigame decides which is which"
>
> If several players survive the last round? "All co-winners, full win points each"
>
> What should the leaderboard cover? "Global Leaderboards (Saved), Match Leaderbaords"

## How it was read (needs the designer's confirmation)

* 1st = 3, **2nd = 2**, 3rd = 1 (`Scoring.POINTS`). No value for 2nd was clearly given.
* Points are awarded **once per match**, not after every round.
* Everyone alive at the end is 1st. Tied winners use up places: with two winners the next player is 3rd.
* 2nd and 3rd come from the minigame's `ranking`, latest round first. A round that eliminates one player
  needs no ranking. If a round leaves players unranked, nobody eliminated earlier gets a place.
* If nobody survives, nobody gets 1st.
* A match in which no round was played awards nothing. An aborted (reset) match awards nothing.
* Bots can take places and show on the match board, but are not on the global board.
* The match board is the last finished match and is not saved. The global board is saved with the world.

## Where to see them

`/unchie leaderboard`, or right-click the League block. Standings are also announced when a match ends.
