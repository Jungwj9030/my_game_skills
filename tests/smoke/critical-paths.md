# Smoke: critical paths

1. Game starts in the safehouse on day 1 with four survivors (1 player, 3 BOT).
2. Holding E at a glowing building entrance adds items to the stash.
3. Holding E at a safehouse opening uses a plank and fills its bar.
4. Dusk tints the screen orange, then night turns it navy with flashlights on.
5. Zombies attack boarded openings at night; bars drop; a broken opening lets them in.
6. A downed survivor is stood up by holding E next to them.
7. Surviving night 3 shows the rescue result screen; R restarts.
8. All four downed shows the game-over result screen.

Automated stand-in: `godot --path . -- --autoplay --timescale=4 --quit-at=770`
must print `RUN ... phase=WON` or `ended=true` (and no `SCRIPT ERROR`).
