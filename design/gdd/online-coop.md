# 온라인 협동 (Online co-op)

## Overview
Up to 4 people play one run together over the internet or LAN. One player
hosts (리슨 서버: the host's game runs the whole simulation and plays too);
friends join by IP, send their keyboard/mouse input, and see the host's world.
Empty seats are filled by bots, as in solo play. No dedicated server.

## Player Fantasy
"친구랑 같이 버틴다": the boss's single-target aggro, pings and the jobs
were built for people talking to each other; now the teammates can be people.

## Detailed Rules
- Team screen: **H** opens a room (shows the address to share), **J** joins
  (type the host's IP). Lobby: host picks team size 1–4 with number keys
  (raised to fit everyone who joined), **Enter** starts, **Esc** leaves.
- Each person plays their own saved character (job, level, blueprints); XP,
  records and blueprints are saved on their own computer at the end of a run.
- The host's survivor is seat 0; friends take seats 1–3 in joining order.
- A friend who drops mid-run is replaced by a bot. If the host drops, the run
  ends for everyone (friends return to the start screen).
- Joining is only possible in the lobby (not mid-run).
- Shelter furniture, generators (B works for whoever stands in the building),
  event survivors (roof, clerk deadline), checkpoint props and first-run tips
  are mirrored; each person's guide and tips are their own.
- Team calls (call wheel) go to the host like any action; the call marker,
  the open 치료해줘 request and searchable zombie bodies are mirrored, and
  anyone can treat a teammate who called for a med. Flashlight on/off is
  per person and predicted at once on the friend's side.
- Pause is disabled online. Travel to the next region and restart are the
  host's keys; friends follow automatically.

## Formulas
- Team size = max(host's choice, people in the room), at most 4.
- Difficulty uses the existing `team_scaling.by_size` row for the team size,
  then for each person beyond the first:
  `zombie_mul *= 1 + per_extra_person.zombies × (people − 1)` and
  `hp_mul *= 1 + per_extra_person.zombie_hp × (people − 1)`
  (people play better than bots; 4 people = ×1.18 zombies, ×1.15 HP).

## Edge Cases
- Bad or missing input packets: the survivor stands still after 0.5 s.
- Input vectors are clamped (no speed hacks by sending long vectors).
- Room full / run already started: the friend is told why and disconnected.
- Snapshots are unreliable; zombie spawns/deaths and slow state (gear, stash,
  loot, goals) are reliable, so a lost packet never leaves a ghost zombie.

## Dependencies
NetSession (transport, lobby), NetSync (snapshots), RemoteController,
TeamScaling, CharacterProfile, Journey.

## Tuning Knobs
`team_scaling.per_extra_person` in game_balance.json; `NetSync.SNAP_EVERY`
(20 snapshots/s), `NetSession.PORT` (UDP 24680).

## Acceptance Criteria
- Two games connect by IP, the lobby lists both, the host starts, and both
  show the same map, weather, gear, zombies, boss HP and result.
- A friend leaving mid-run turns their survivor into a bot.
- Travelling to the next region takes friends along in their seats.

## Not yet
Steam lobby/relay (no port forwarding) — needs the GodotSteam add-on and a
Steam app id; the transport is isolated in `NetSession.host/join`.
Client-side prediction is movement only; combat is shown when the host
confirms it (adds the round-trip time to hits).
