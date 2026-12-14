# Game data

Every gameplay number lives here. Change a value, restart the game; no code edits.
Design record: `design/game-brief.md`.

## game_balance.json

| Key | Meaning |
|---|---|
| `cycle.day_seconds` / `night_seconds` | Length of each day and night (s) |
| `cycle.dusk_warning_seconds` | Last part of the day that turns orange and warns |
| `cycle.nights_to_win` | Nights to survive before the rescue (3) |
| `survivor.max_hp`, `max_hunger` | Health and hunger caps |
| `survivor.hunger_per_second` | Hunger drain; at 0 hunger HP drains by `starving_damage_per_second` |
| `survivor.move_speed` | px/s |
| `survivor.revive_seconds`, `revive_hp_ratio` | Hold-E time to stand a downed teammate up, and the HP fraction they get back |
| `survivor.search_seconds`, `repair_seconds` | Hold-E time per search / per plank |
| `survivor.food_hunger`, `med_heal` | What one food (F) or med (H) restores |
| `survivor.interact_range` | px from a target for E to work |
| `weapons.bat` | `damage`, `range` px, `arc_degrees` swing, `cooldown` s |
| `weapons.pistol` | `damage`, `range` px, `cooldown` s; each shot costs 1 ammo and draws nearby zombies |
| `start_stash` | Team supplies at the start |
| `barricade.hp_per_plank`, `max_planks` | Each plank's HP and planks per opening |
| `loot.rolls_per_search` | Items found per search |
| `loot.tables.<kind>` | Item weights per building kind (convenience, pharmacy, apartment, car) |
| `loot.searches_per_spot` | Searches before a building is empty |
| `loot.restock_per_day` | Searches each building regains every morning |
| `zombies.<type>` | `hp`, `speed`, `damage` to survivors, `barricade_damage`, `attack_cooldown`, `sight` px, `radius` px, `color` hex |
| `zombies.screamer.scream_*` | Radius that alerts other zombies, cooldown, extra zombies called per scream |
| `day_zombies` | Wandering zombies spawned at the start of day 1, 2, 3 |
| `nights` | Zombies per type for night 1, 2, 3 |
| `night_spawn_fraction` | Share of the night over which that night's zombies arrive |
| `night_group_size` | Night zombies come in hordes of this many, each horde from one side of the map |
| `bots.damage_multiplier` | Bot damage relative to the player |
| `bots.aim_error_degrees` | Bot shooting spread |
| `bots.eat_below_hunger`, `heal_below_hp` | When bots eat or use a med |
| `bots.ping_follow_seconds` | How long bots follow a Q ping |
| `bots.day_ammo_reserve` | By day, bots shoot only while ammo is above this |

**Difficulty:** in test runs the three bots win all three nights alone. The
first knobs to turn are `nights`, `bots.damage_multiplier` and
`zombies.brute.barricade_damage`.

## map_block.json

`size` of the block; `safehouse` (`rect` = [x, y, w, h], `wall` thickness,
`openings` with `side` north/south/west/east, `offset` 0–1 along that side and
`width`); `buildings` (`kind` picks the loot table, `loot_side` is where the
search point sits, `color` / `sign_color` hex).
