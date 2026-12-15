# Scoring and leaderboards

## What was asked (verbatim answers, 2026-12-14)

> How should players earn points in a match? "Winner = 3, 2nd Place if applicable and third = 1. The minigame decides which is which"
>
> If several players survive the last round? "All co-winners, full win points each"
>
> What should the leaderboard cover? "Global Leaderboards (Saved), Match Leaderbaords"

## Confirmed by the requester (2026-12-15)

* 2nd place scores 2 (`Scoring.POINTS = { 3, 2, 1 }`).
* Points are awarded **after every mini-game**, not once per match.
* Tied winners use up places: with two winners the next player is 3rd.
* Bots taking places and staying off the global board: "Okay".
* Farming risk, recorded in `docs/DESIGN_CONCERNS.md`: "Okay".

## How it works

* After a mini-game, everyone still alive is 1st (3 points each). A mini-game that eliminates nobody
  gives everyone 3.
* 2nd and 3rd go to the players eliminated in that mini-game, in the order of the `ranking` it returns.
  A lone elimination needs no ranking. If several are eliminated and unranked, they get no place points.
* If nobody survives, nobody gets 1st.
* A skipped mini-game awards nothing. Points already awarded stand if the match is reset.
* Bots can take places and show on the match board, but are not on the global board.
* The match board covers the current match, or the latest one until the next starts. It is not saved.
  The global board is saved with the world. A "win" in its data is a 1st place in a mini-game.

## Where to see them

`/unchie leaderboard`, or right-click the League block. Points are announced after each mini-game and
the match standings when the match ends.
