# Game data

Every gameplay number lives here. Distances are metres (the game is 3D; one old
2D pixel = 1/32 m), speeds m/s. Change a value, restart the game; no code edits.
Design record: `design/game-brief.md`.

## game_balance.json

| Key | Meaning |
|---|---|
| `cycle.day_seconds` / `night_seconds` | Length of each day and night (s) |
| `cycle.dusk_warning_seconds` | Last part of the day that turns orange and warns |
| `cycle.nights_to_win` | Nights to survive before the rescue (3) |
| `survivor.max_hp`, `max_hunger` | Health and hunger caps |
| `survivor.hunger_per_second` | Hunger drain; at 0 hunger HP drains by `starving_damage_per_second` |
| `survivor.move_speed` | m/s |
| `survivor.revive_seconds`, `revive_hp_ratio` | Hold-E time to stand a downed teammate up, and the HP fraction they get back |
| `survivor.search_seconds`, `repair_seconds` | Hold-E time per search / per plank |
| `survivor.food_hunger`, `med_heal` | What one food (F) or med (H) restores |
| `survivor.interact_range` | m from a target for E to work |
| `weapons.<id>` | `slot` melee/gun, `tier` (a find only replaces a lower tier), `name`, `damage`, `range` m, `cooldown` s; melee `arc_degrees`; guns `pellets`, `spread_degrees`; `color`; each shot costs 1 ammo and draws nearby zombies |
| (start) | Everyone starts with the tier-1 weapon of each slot |
| `start_stash` | Team supplies at the start |
| `barricade.hp_per_plank`, `max_planks` | Each plank's HP and planks per opening |
| `loot.rolls_per_search` | Items found per search |
| `loot.tables.<kind>` | Item weights per building kind (convenience, pharmacy, apartment, car) |
| `loot.searches_per_spot` | Searches before a building is empty |
| `loot.restock_per_day` | Searches each building regains every morning |
| `loot.weapon_chance`, `weapon_pools.<kind>` | Chance a search also finds a weapon, and which ids each building kind can give |
| `loot.ambush_chance`, `ambush_zombies` | Chance a search wakes zombies inside, and how many [min, max] |
| `opening_zombies` | Zombies already near the safehouse when the game starts |
| `day_zombie_cluster_ratio` | Share of day zombies placed around buildings instead of evenly |
| `supply_drop` | 재난문자 crate: `at_day_progress` (0–1), `guard_zombies`, `min_distance` from the safehouse, `search_seconds`, `contents`, `weapon` and `weapon_chance` |
| `day_goals` | Per day, a list of goals (`kind` collect/kill/board/supply/craft, `item`, `count`, `text`) and their `reward` |
| `alerts` | 재난문자 text for `start`, `supply`, `dusk` |
| `start_stash.scrap`, `cloth` | Crafting materials (고철, 천) at the start; loot tables and the supply crate also give them |
| `professions.<id>` | `name`, `summary` (card text, split on ", "), and effects: multipliers `move_speed`, `search_speed`, `repair_speed`, `revive_speed`, `craft_speed`, `med_heal`, `plank_strength`, `gun_damage`, `gun_cooldown`, `aim_error` (bots) — unlisted = 1.0; bonuses `extra_loot_chance`, `start_ammo`, `heal_aura_radius` m, `heal_aura_ratio` — unlisted = 0 |
| `recipes.<id>` | Workbench recipe: `name`, `cost` {item: n}, `makes` {item: n}, optional `weapon` id or `trap: true`, `seconds` hold-E time, optional `bonus_by` {profession: extra per made item}. Key order = list order |
| `traps` | Nail trap: `damage` per hit, `hit_interval` s, `slow` speed multiplier, `radius` m, `uses` hits before it breaks, `max_per_opening`, `distance` m outside the opening |
| `bots.craft_after_day_progress` | The crafter bot starts crafting when the day is this far along (0–1), and at dusk/night |
| `zombies.<type>` | `hp`, `speed`, `damage` to survivors, `barricade_damage`, `attack_cooldown`, `sight` m, `radius` m, `color` hex |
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

**Difficulty:** target is that `--autoplay` (four bots) usually wins and
`--idle` (player stands still, three bots) dies by night 2–3. The first knobs to turn are `nights`, `bots.damage_multiplier` and
`zombies.brute.barricade_damage`.

## map_block.json

All in metres. `size` of the block; `safehouse` (`rect` = [x, y, w, h], `wall` thickness,
`workbench` [x, z], `openings` with `side` north/south/west/east, `offset` 0–1 along that side and
`width`); `buildings` (`kind` picks the loot table, `loot_side` is where the
search point sits, `color` / `sign_color` hex, `height`); `streetlights`, `props`, `roads`.
