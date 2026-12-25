# Cricket's Maze — HUMAN-OWNED SPEC

> Drafted by an LLM from the designer's words, with the designer's permission (2026-12-25), **for the designer to review**.
> Sections marked "implementer's choice" were not specified and need a yes or a change.

- **Registry name:** `unchie_game_maze:maze`
- **Designer (goes in `author`):** Uzebu Ansel (taken from commit history: confirm)
- **Players:** 1–8 humans, plus bots
- **Bots allowed:** yes, and they move

## Goal
Survive 3 minutes in a dark, randomly generated maze inside a closed box.

## Rules (designer)
- Lanterns are placed at random: 10–12, fixed. Players carry no light.
- Spooky blocks and environment. The maze is built from several pieces that fit together.
- Cricket, the monster, catches and eats players. One touch and you are eaten, then you spectate.
- She hunts the closest player she can see, and otherwise wanders.
- Look at her for about 1 second and she targets you over closer players, and speeds up.
- She is slower than a player normally, slightly faster when enraged.
- She makes cricket noises when she comes close.
- About 41×41 blocks, roofed, a new layout each round, no exit.

## Scoring (designer)
Survivors are all 1st. Of those eaten, the last two get 2nd and 3rd.

## Map
Seed scope: round. 8×8 pieces (dead end, straight, corner, tee, cross), 5×5 blocks each, walled: 42×42.
Every corridor is reachable and there are extra loops.

## Implementer's choices (please confirm)
- Head start: she sleeps 8 s. The 3 minutes include it.
- She pauses 3 s after eating.
- Enraged: she remembers you for 3 s after losing sight. Anyone she touches on the way is still eaten.
- "Looking" means her within about 18° of the middle of your view, in sight, within 16 blocks.
- Speeds in blocks/s: player 4, Cricket 3.2 (4.4 enraged), bots 3.8.
- Bots wander, and run when they see her.
- No player-versus-player hitting in the maze.
- Eaten players ride along with her, unseen, until the round ends.
- Player limit is 16 in total, so bots fit beside 8 humans (the 8-human cap is not enforced).
- The round continues if only bots are left alive.
- 12 lanterns.
