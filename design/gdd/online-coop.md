# 온라인 협동 (Online co-op)

## Overview
Up to 4 people play one run together over the internet or LAN. One player
hosts (리슨 서버: the host's game runs the whole simulation and plays too);
friends join through a Steam invite (no address, no port forwarding: Steam's
relay network) or by IP, send their keyboard/mouse input, and see the host's
world. Empty seats are filled by bots, as in solo play. No dedicated server.
People can join a run already under way, and someone who drops out gets
their own survivor back when they return.

## Player Fantasy
"친구랑 같이 버틴다": the boss's single-target aggro, pings and the jobs
were built for people talking to each other; now the teammates can be people.

## Detailed Rules
- Team screen: **H** opens a room — a friends-only Steam lobby when Steam is
  running, else an IP room (shows the address to share). **K** opens an IP
  room even with Steam. **J** joins by IP. Lobby: host picks team size 1–4
  with number keys (raised to fit everyone who joined), **Enter** starts,
  **Esc** leaves. In a Steam room **F2** / **I** opens the Steam invite list.
- Steam friends get in by accepting the invite (overlay or chat), or with
  "게임 참가" on the host in their friends list; a game not running is
  started by Steam with `+connect_lobby <id>` and goes straight to the room
  with the last played character. Accepting an invite during a solo run
  leaves it for the room; a host with friends in ignores it.
- **F2 in a run**: solo, it opens a room around the run under way (Steam if
  running, else IP) so friends can drop in; online it opens the invite list
  (or shows the address).
- Each person plays their own saved character (job, level, blueprints); XP,
  records and blueprints are saved on their own computer at the end of a run.
- The host's survivor is seat 0; friends take seats 1–3 in joining order.
- **Mid-run join**: anyone can join while a run is under way. They load the
  host's run where it is (same map, clock, stash, gear) and take, in order:
  their own old seat if they had one, a bot seat nobody is coming back for,
  a new seat (team grows up to 4; a new survivor appears next to the host,
  nurse gear, start bag), or a bot seat kept for someone else. Four people
  already playing: refused ("자리가 없다").
- A newcomer brings their own character into the body (name, job, level;
  health kept as a share of the new maximum) and the run gets harder by
  `per_extra_person` once. Everyone's name tags update ([BOT] goes away).
- **Dropping out and coming back**: a friend who drops mid-run is replaced by
  a bot that keeps the seat (`NetSession.away`, by player key). Coming back
  (reconnect, or quitting the game and joining again by invite/IP) gives the
  same survivor back with its bag, gear, health and infection — no extra
  difficulty. A new connection with the same key replaces a stale one.
- The **player key** is the Steam ID with Steam, else a random id saved in
  `user://player_key.txt`, plus the character id.
- **Auto reconnect**: when a friend's connection breaks mid-run, their game
  tries the same way in again (`NetSession.RETRIES` times, 1.5 s, 3 s, 6 s,
  8 s), showing "다시 들어가는 중… (n/4)"; then it returns to the start
  screens. ENet connections count as dropped after 6 s of silence.
- If the host drops, the run ends for everyone (friends try to reconnect,
  then return to the start screen).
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
- Room full (4 people): the friend is told why and disconnected.
- Someone comes back while a newcomer took their kept seat: they get another
  bot seat or a new one (see the seat order above).
- Steam missing (no add-on, Steam client off): the Steam options hide and the
  team screen says why; IP still works. A Steam join that gets no answer in
  20 s gives up with a message.
- Snapshots are unreliable; zombie spawns/deaths and slow state (gear, stash,
  loot, goals) are reliable, so a lost packet never leaves a ghost zombie.

## Dependencies
NetSession (transport, lobby, seats kept for people who dropped), SteamLink
(GodotSteam: lobby, invites, relay peer), NetSync (snapshots), RemoteController,
TeamScaling, CharacterProfile, Journey.

## Tuning Knobs
`team_scaling.per_extra_person` in game_balance.json; `NetSync.SNAP_EVERY`
(20 snapshots/s), `NetSession.PORT` (UDP 24680), `NetSession.RETRIES`,
`NetSession.TIMEOUT_MS`, `NetSession.STEAM_JOIN_SECONDS`; Steam app id:
project setting `steam/initialization/app_id` (480 = Valve's test app until
the game has its own).

## Acceptance Criteria
- Two games connect by IP, the lobby lists both, the host starts, and both
  show the same map, weather, gear, zombies, boss HP and result.
- A friend leaving mid-run turns their survivor into a bot.
- Travelling to the next region takes friends along in their seats.
- A friend joining 8 s into a solo-started room run appears in a new seat;
  quitting and joining again with the same key gets "돌아왔다! 자기 자리로"
  (checked with two games: `--host=1 … --net-log`, `--join=… --net-key=f1`).
- `--net-drop-at=6` on a friend: the connection breaks, the friend gets back
  in by itself and continues the same run in the same seat.
- With Steam running (two Steam accounts, two PCs): H, F2 invite, accepting
  the invite joins the lobby and the run (not testable in the cloud).

## Not yet
The GodotSteam add-on itself (addons/godotsteam) is installed from the Godot
editor's asset store; the code finds it at run time (SteamLink) and works
without it. The game's own Steam app id replaces 480 once registered.
Client-side prediction is movement only; combat is shown when the host
confirms it (adds the round-trip time to hits).
