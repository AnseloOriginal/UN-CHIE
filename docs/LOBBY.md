# The lobby

## Spec (as given by the project owner)

> The Lobby is a bunch of interconnected cubicles leading to the main centre region. When a player
> joins the game, a small cubicle is created for them with tools: a **customization block** for skins,
> a **league block**, a **bed** (cosmetic) and a **sign** saying go to the main area. The cubicle has a
> **random path** connecting to the main area. When the player leaves the game their lobby cubicle
> **always disappears**. The whole arena floats, inside a **red rectangle** layer, with a **pool of lava**
> on the floor (lightweight).
>
> - The league block is unimplemented for now. The customization block lets the player customise name
>   colour, skin, etc.
> - People in the lobby see, upper middle of the screen, the next game and the time until it starts.
> - Bots have one goal: leave their cubicle for the main area, then move randomly there.
> - No hitting in the lobby.
> - Falling into the lava puts you back in your cubicle.

Anything this spec does not say is listed in [DESIGN_CONCERNS.md](DESIGN_CONCERNS.md), not guessed.

## What gets built

```
        red shell (1 node thick, translucent roof so daylight gets in)
 ┌───────────────────────────────────────────────────────────────┐
 │        [cubicle]──╮      ╭──[cubicle]                          │
 │                   ╰──┬───╯            walkways are 3 wide,     │
 │   [cubicle]──────────┤  MAIN AREA     random shortest route    │
 │                   ╭──┴───╮  35x35     from each door to the    │
 │        [cubicle]──╯      ╰──[cubicle]  main area; they merge    │
 │ ░░░░░░░░░░░░░░░░░ lava pool (static, no flow) ░░░░░░░░░░░░░░░ │
 └───────────────────────────────────────────────────────────────┘
```

* **Main area**: 35 x 35 floor at the lobby origin (`unchie.lobby.get_spawn()`, set with `/unchie lobby_here`).
* **Cubicles**: 7 x 7 cells on a grid around it, 5 x 5 inside, 72 in total. Nearest free cubicle first.
  Inside: customization block, league block, bed, and a sign by the door with an arrow.
* **Walkways**: from the door, a random shortest route through the street cells to the main area. Routes of
  different players may merge. When someone leaves, only what nobody else needs is removed.
* **Lava**: one static 2-node layer (a plain non-walkable block, no liquid updates), well below the floors.
  It never hurts; reaching it sends you to your own cubicle.
* **Overlay**: top-centre, two lines. Countdown / next round / round in progress, from `match:status()`.

## Who owns what

| File | Layer | Role |
|---|---|---|
| `mods/unchie_lobby/src/plan.lua` | logic | geometry, cubicle assignment, random routes, release/repair |
| `mods/unchie_lobby/src/lobby.lua` | logic | rules: no hitting, lava respawn point, bot target |
| `mods/unchie_lobby/src/walker.lua` | logic | a bot's route out of its cubicle, then wandering |
| `mods/unchie_lobby/src/hud.lua` | logic | overlay text |
| `mods/unchie_lobby/init.lua`, `world.lua`, `nodes.lua` | adapter | blocks, callbacks, overlay, driving bots |
| `mods/unchie_bots/init.lua` | adapter | `walk_toward`, gravity |

Lifecycle: join / elimination / reset -> `send_to_lobby` (cubicle created if missing, player placed in it);
leave -> cubicle removed; bots get cubicles on `match_started` and lose them when eliminated or on reset.
The fixed shell is rebuilt on every server start, which also wipes any cubicle left in the map by a crash.

## Known limits

* If more than 72 people/bots are present, the extra ones get no cubicle and land in the main area.
* `/unchie lobby_here` builds a new lobby at the new spot; it does not remove the old one.
* Everything is built with one VoxelManip pass (shell/lava/hub, about 35k nodes) and small `bulk_set_node` calls
  per cubicle.
