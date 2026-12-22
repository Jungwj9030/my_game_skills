class_name Game
extends Node3D
## Root of one run of "남쪽으로" (low-poly 3D, quarter view): owns the
## clock, the team stash, today's goals, the survivors and zombies, and decides
## win (survive night 3) and loss (all four survivors downed).
## Design: design/game-brief.md.
##
## Command-line options (after `--`):
## [br]`--autoplay`  the player's survivor is driven by a bot (demos/smoke runs)
## [br]`--idle`      the player's survivor does nothing (balance check: bots alone)
## [br]`--night=N`   start at night N with every opening half boarded (testing)
## [br]`--seed=N`    fixed random seed
## [br]`--timescale=X`  run X times faster (smoke runs)
## [br]`--shots=DIR --shot-every=S`  save a PNG of the screen every S game seconds
##   (named by hundredths of a second); `--shot-from=S` starts at S seconds
## [br]`--quit-at=S`  print a run summary and quit after S game seconds
## [br]`--zoom=X`   camera distance multiplier (close-up screenshots)
## [br]`--kit=bed,generator,bench`  carry that furniture from the start (set up at nightfall)
## [br]`--power`  switch the generator on as soon as it is set up
## [br]`--night-in=KIND`  the (autoplay) player spends nights in building KIND
##   (mart, hospital, police, fire); with the night plan "together" the bots follow
## [br]`--team=N`   team size 1-4 (1 = 솔로, no bots); skips the team screen
## [br]`--give=ID,ID`  the player starts holding these weapons (+20 of their ammo)
## [br]`--throw-test`  the player throws a decoy and a molotov at dusk (checks)
## [br]`--class=ID`  play as profession ID (nurse, courier, carpenter, reservist)
##   and skip the start screens; demo runs default to nurse
## [br]`--level=N`  the demo character's level (perks and bonuses)
## [br]`--mix=M`  teammate jobs: balanced, same, random
## [br]`--region=N`  start the journey at region N (1 = 서울)
## [br]`--layout=fixed`  build the region map as authored (no [MapShuffle]);
##   `noswap` only mirrors, `nomirror` only swaps buildings (balance checks)
## [br]`--twist=ID`  force this run's [RunTwist] (blackout, relief, looted,
##   horde, military; none = no twist)
## [br]`--boss`  a boss appears right away (testing)
## [br]`--at=X,Z`  the player starts at plane point X,Z (testing)
## [br]`--tired`  the player starts with no stamina (testing the tired swing)
## [br]`--brawl[=N]`  N (default 3) zombies start right in front of the player (hit-feel testing)
## [br]`--blueprints=all`  the demo character knows every weapon blueprint
## [br]`--auto-travel`  after winning a region, move on by itself (testing)
## [br]`--gfx=Q`  graphics level low, medium or high for this run (overrides the
##   saved setting; low skips SSAO, night mist, glow and smoke columns)
## [br]`--tutorial`  show the first-run guide and tips even in a demo run
## [br]`--event=ID`  today's random event is ID (rescue, heli, horde_pass, roof,
##   clerk, checkpoint), early
## [br]`--host[=N]`  open an online room at once; start when N people are in
##   (default 2). Testing; players normally use H on the team screen
## [br]`--join=IP`  join the room at IP at once (testing; normally J)
## [br]`--net-wander`  a joined friend walks and swings by itself (testing)
## [br]`--net-key=K`  who this game is to hosts (testing two friends on one computer)
## [br]`--net-log`  print toasts and alerts (checking joins and comebacks)
## [br]`--invite-at=S`  press F2 at S seconds (solo run: open a room around it)
## [br]`--net-drop-at=S`  a friend's connection breaks once at S seconds (testing reconnect)
## [br]`--via=steam`  with --host, open a Steam lobby instead of an IP room
## [br]`--name=X`  the demo character's name (testing)
## [br]`--dev`  F9 skips to the next day or night (testing)
## [br]`--perf`  print frame and script times every 5 s ([PerfProbe])
##
## Online co-op (온라인 협동): a listen server. The host's game runs the run;
## friends join by IP ([NetSession]), send their input and see the host's
## world through snapshots ([NetSync]). Their own characters level up on
## their own computers.
##
## Journey (여정): surviving a region's last night moves the team to the next
## region ([Journey]); the player's raised character ([CharacterProfile]) earns
## XP every run and is saved by [SaveStore].

signal ended_run(won: bool)

const VEST_COLORS := [Color("d9443c"), Color("3d7bd9"), Color("e6c23a"), Color("43b05c")]
const NAMES := ["나", "천정환", "김태우", "오지윤"]
## Body and voice of each seat's default (bot) survivor; seat 0 takes the
## player's character's gender in [method _apply_professions].
const GENDERS := ["male", "male", "male", "female"]
const CAM_PITCH := 58.0
const ITEM_NAMES := {"food": "음식", "med": "약", "antidote": "해독제", "planks": "판자", "ammo": "탄약",
	"bolts": "화살", "scrap": "고철", "cloth": "천", "parts": "부품", "fuel": "기름", "molotov": "화염병",
	"decoy": "폭죽 미끼", "adrenaline": "아드레날린"}

var balance: Balance
## Roofs over the enterable buildings, faded for the building the player is
## in (see [InteriorCover]).
var cover: InteriorCover
var cycle: DayNightCycle
## The team's storage (보관함): the shared pool every building's box reaches.
var stash: TeamStash
## Bags, boxes, handing over and trading ([Supplies]).
var supplies: Supplies
## Trades agreed this run.
var trades_done := 0
## True while the player's inventory screen (Tab) is open.
var inventory_open := false
var goals: DayGoals
var recipes: RecipeBook
## Difficulty for the team size (zombie counts, toughness). See [TeamScaling].
var scaling: TeamScaling
## The team's noise; a full meter brings a horde. See [NoiseMeter].
var noise: NoiseMeter
## True while the team-size screen is up (the game is paused).
var choosing_team := false
## Hordes drawn by noise this run (run summary).
var noise_hordes := 0
## Pings sent this run (records).
var pings_sent := 0
## The player's kills this run by zombie type (records and codex).
var run_kills := {}
## Achievement names earned at the end of this run (results screen).
var new_achievements: Array[String] = []
## Codex screen open (from the character menu).
var codex_open := false
var _best_found := 0
var _ghost_nights := 0
var _night_out := 0.0
var _night_spotted_me := false
## Today's weather (rolled each morning). See [Weather].
var weather: Weather
## Host: fire left burning on the ground by the 화염방사기 ({"at": plane
## point, "r", "t" seconds left, "by" Survivor}); see [method add_fire_patch].
var fire_patches: Array[Dictionary] = []
## Times a survivor was spotted at night this run (run summary).
var spotted_count := 0
var _phase_muls: Dictionary = {}
var _reveal_cd := {}
## Nail traps outside the safehouse.
var traps: Array[Trap] = []
## True while the profession screen is up (the game is paused).
var choosing_profession := false
var world: World
var survivors: Array[Survivor] = []
var zombies: Array[Zombie] = []
var rng := RandomNumberGenerator.new()
var font: Font
var ended := false
var won := false
var ping_pos := Vector2.ZERO
var ping_time_left := 0.0
## The team call bots follow now (see [TeamCall]): "here", "ammo", "danger",
## "help", "hold" or "follow" while [member ping_time_left] runs.
var ping_kind := "here"
## Who sent the last ping ("help" follows them).
var ping_by: Survivor = null
## Who heard the last ping (bit per survivor index): within shouting range
## or over the sender's radio ([CoopDirector.reach_mask]).
var ping_heard := 0xF
## Carrying, shutters, wall climbing, turning and radios ([CoopDirector]).
var coop: CoopDirector
## 밤 자리 (night posts): who holds which door, the roof, the generator.
var posts: PostDirector
## Where the lookout saw the next horde coming (plane point) and seconds left
## to show it; Vector2.INF when nothing is called.
var horde_warn_at := Vector2.INF
var horde_warn_left := 0.0
## Ping wheel state for the HUD (middle mouse held).
var ping_wheel_open := false
var ping_wheel_center := Vector2.ZERO
var ping_wheel_world := Vector2.ZERO
var ping_wheel_choice := ""
var _ping_mat: StandardMaterial3D
## Open heal call (치료해줘): who asked, for how long, and the bot bringing
## a med (null when only people can answer).
var heal_by: Survivor = null
var heal_time_left := 0.0
var heal_healer: Survivor = null
## Searchable zombie bodies (좀비 소지품) lying around now.
var bodies: Array[BodyLoot] = []
var _body_seq := 0
var player: Survivor
var fx: Fx
var sfx: Sfx
## The player's settings (graphics, sound, keys), loaded at start.
var settings: GameSettings
## True while the settings screen is up (online the game keeps running).
var settings_open: bool:
	get:
		return _settings_menu != null and _settings_menu.is_open()
var _settings_menu: SettingsMenu
## Run time before which no further horde stinger plays.
var _horde_sting_cd := 0.0
var camera: Camera3D
## Today's air-dropped crate, or null.
var crate: SupplyCrate = null
## Night plan (G): true = bots spend the night in the player's building,
## false = bots hold the safehouse and the player may go it alone.
var team_together := true
## The boss zombie on the field, or null.
var boss: Boss = null
## Bosses the team killed this region.
var boss_kills := 0
## Today's stranded survivor (구출 요청), or null.
var stranded: Stranded = null
## Today's helicopter crate (헬기 보급), or null.
var event_crate: SupplyCrate = null
## Id of today's random event ("" before it starts).
var event_id := ""
## The trip south; [method Journey.region] is where the team is.
var journey: Journey
## Current region data (name, map, difficulty).
var region: Dictionary = {}
## The player's raised character.
var profile: CharacterProfile
## Every saved character.
var roster: CharacterRoster
## True while the character screen is up (the game is paused).
var choosing_character := false
## True while the title screen (logo, "press any key") is up. Shown once per
## launch, before the character screen; demo and test runs skip it.
var at_title := false
## The title screen has been passed this launch (restarts skip it).
static var _title_seen := false
## True when the profession screen makes a new character.
var making_character := false
## True while the name screen is up (after picking the new character's job,
## or renaming a saved one). See [method confirm_name].
var naming_character := false
## Job picked for the character being named.
var naming_job := ""
## Gender picked on the name screen ([method set_naming_gender]).
var naming_gender := CharacterProfile.MALE
## Index of the saved character being renamed, or -1 for a new one.
var renaming := -1
## Why the typed name was refused ("" when fine), shown on the name screen.
var name_problem := ""
## Teammate jobs: "balanced", "same" or "random".
var team_mix := "balanced"
## How good the teammate bots are ([BotSkill] id: rookie, normal, veteran),
## picked on the team screen (B) and remembered in the settings.
var bot_skill_id := BotSkill.DEFAULT
## The rules for [member bot_skill_id].
var bot_skill: BotSkill
## How hard the zombies are ([ZombieDifficulty] id: easy, normal, hard),
## picked on the team screen (D) and remembered in the settings.
var zombie_difficulty_id := ZombieDifficulty.DEFAULT
## The rules for [member zombie_difficulty_id].
var zombie_difficulty: ZombieDifficulty
## What the bots say and ask on their own ([BotVoice]).
var voice := BotVoice.new()
## What the run earned the character (results screen).
var xp_report: Dictionary = {}
## Blueprints (recipe ids) learned this run (results screen).
var new_blueprints: Array[String] = []

var _event_deck: EventDeck
var _event_at := 2.0
var _flare_t := 0.0
var _flare_acc := 0.0
var _boss_spawned := false
var _save_enabled := false
var _auto_travel_t := 0.0

var _wave: WavePlan
var _night_elapsed := 0.0
var _zombie_layer: Node3D
var _hud: Hud
var _autoplay := false
var _args := {}
var _run_time := 0.0
var _next_shot := 0.0
## Sky light, sun and moon, fog and colour grade. See [Look].
var look: Look
## How wet the street is (0–1); rain soaks it slowly, it dries slowly.
var _wet := 0.0
var _env: Environment
var _sun: DirectionalLight3D
var _moon_fill: DirectionalLight3D
var _safehouse_light: OmniLight3D
var _street_lights: Array[OmniLight3D] = []
var _rain: CPUParticles3D
var _listener: AudioListener3D
var _vignette: TextureRect
var _hurt: TextureRect
var _hurt_flash := 0.0
## How scared the local player should feel (heartbeat, edges, colour). Look only.
var fear: FearMeter
var _amb_rng := RandomNumberGenerator.new()
var _amb_in := 10.0
## This run: grabs, grabs broken by struggling, by a teammate, and ambushes.
var fear_stats := {"grabs": 0, "struggled": 0, "helped": 0, "ambushes": 0, "lunges": 0}
var _group_side: Dictionary = {}
var _spawned_this_night := 0
var _crate_dropped := false
var _cam_target := Vector2.ZERO
var _cam_dist := 16.0
var _ping_marker: MeshInstance3D
var _night_windows_on := false
var _shelter_lights: Array[OmniLight3D] = []
var _gas_toast := 0.0
var _threw := false
## Online session (hosting or joined), or null when playing alone.
var net: NetSession = null
## True on a friend's computer: this game mirrors the host's (no simulation).
var net_puppet := false
## Online snapshot sender/receiver, or null.
var sync: NetSync = null
## True while the online lobby (or the join box) is up.
var in_lobby := false
## Team size the host picked for the online run (empty seats are bots).
var lobby_team := 4
## The random seed this run's map was built with (sent to friends).
var run_seed := 0
## What is going on in this region this run (정전, 구호물자 ...).
var twist := RunTwist.new()
## The map as built this run (after [MapShuffle]); "layout" says how.
var map_data: Dictionary = {}
var _next_zid := 0
var _net_quit_t := 0.0
var _wander_t := 0.0
var _wander_dir := Vector2.ZERO
## Furniture set up in each building (bed, generator, bench).
var kit := ShelterKit.new()
var _kit_nodes: Dictionary = {}
var _gen_acc := 0.0
## First-run guide; null when it is not shown this run.
var guide: Tutorial = null
## Tip on screen (bottom centre) and how long it stays.
var tip_text := ""
var tip_time := 0.0
var _tips_on := false
var _tip_queue: Array[String] = []
var _guide_from := Vector2.INF
var _guide_weapon := ""
var _event_acc := 0.0
## Look-only props of today's event (checkpoint barriers); freed each morning.
var _event_props: Node3D = null
## "처음 보는 적" card: {title, desc, tip}, shown for [member meet_time] s.
var meet_card: Dictionary = {}
var meet_time := 0.0
var _meet_queue: Array[Dictionary] = []
var _meet_acc := 0.0
## Why the player went down last ({cause, tip}; online: sent by the host).
var down_report: Dictionary = {}
## True once the player opened the workbench list (Tab / X) this run.
var bench_opened := false
## True when tonight was made gentler for a beginner (첫 밤).
var gentle_night := false


func _ready() -> void:
	InputSetup.ensure_actions()
	settings = GameSettings.load_file()
	Lang.use(Lang.pick(str(_parse_args().get("lang", settings.language))))
	font = load("res://assets/fonts/NanumSquareRoundB.ttf")
	balance = Balance.load_file()
	_args = _parse_args()
	if str(_args.get("gfx", "")) in GameSettings.QUALITIES:
		settings.quality = str(_args["gfx"])
	rng.seed = int(_args.get("seed", Time.get_ticks_usec()))
	# Starts Steam once per launch (lobbies and invites); harmless without it.
	var session := NetSession.ensure(get_tree())
	if not session.invite_accepted.is_connected(_on_invite_accepted):
		session.invite_accepted.connect(_on_invite_accepted)
	net = NetSession.active(get_tree())
	if net:
		net.game = self
		if net.is_client() and not net.start_cfg.is_empty():
			net_puppet = true
			rng.seed = int(net.start_cfg.get("seed", 1))
		elif net.is_host() and not net.relaunch_cfg.is_empty():
			rng.seed = int(net.relaunch_cfg.get("seed", rng.seed))
		elif net.is_client():
			# Joined but not started (should not happen): play alone.
			net.close()
			net = null
	run_seed = rng.seed
	_autoplay = _args.has("autoplay")
	sfx = Sfx.new()
	add_child(sfx)
	if _args.has("perf"):
		var probe := PerfProbe.new()
		probe.game = self
		add_child(probe)
	cycle = DayNightCycle.from_balance(balance)
	stash = TeamStash.from_balance(balance)
	supplies = Supplies.new(self)
	recipes = RecipeBook.from_defs(balance.dict("recipes"))
	noise = NoiseMeter.from_defs(balance.dict("noise"))
	weather = Weather.of("clear", balance.dict("weather.kinds"))
	_phase_muls = balance.dict("day_night.day")
	scaling = TeamScaling.from_defs(balance.dict("team_scaling"), 4)
	journey = Journey.current if not net_puppet else null
	if journey == null:
		journey = Journey.from_defs(balance.dict("journey"))
		if _args.has("region"):
			journey.index = clampi(int(_args["region"]) - 1, 0, maxi(journey.regions.size() - 1, 0))
		if net_puppet:
			journey.index = clampi(int(net.start_cfg.get("region", 0)), 0, maxi(journey.regions.size() - 1, 0))
	region = journey.region()
	roster = SaveStore.load_roster()
	world = World.new()
	add_child(world)
	map_data = _roll_layout()
	_event_deck = EventDeck.new(twist.deck(balance.dict("events.deck")), rng)
	world.build(map_data, balance, rng, font)
	StaticBatcher.merge(world, world.night_windows())
	cover = InteriorCover.new()
	add_child(cover)
	cover.build(world, balance.dict("interior"))
	fx = Fx.new()
	fx.kill_fly = balance.f("combat.kill_fly", 0.7)
	add_child(fx)
	if _args.has("timescale"):
		fx.base_time_scale = float(_args["timescale"])
		Engine.time_scale = fx.base_time_scale
	_zombie_layer = Node3D.new()
	add_child(_zombie_layer)
	_setup_environment()
	_spawn_survivors()
	coop = CoopDirector.new(self)
	posts = PostDirector.new(self)
	voice.setup(self)
	bot_skill_id = settings.bot_skill if BotSkill.is_level(settings.bot_skill) else str(balance.get_value("bot_skill.default", BotSkill.DEFAULT))
	if _args.has("bot-skill") and BotSkill.is_level(str(_args["bot-skill"])):
		bot_skill_id = str(_args["bot-skill"])
	bot_skill = BotSkill.from_defs(balance.dict("bot_skill"), bot_skill_id)
	var diff_id := settings.zombie_difficulty if ZombieDifficulty.is_level(settings.zombie_difficulty) else str(balance.get_value("zombie_difficulty.default", ZombieDifficulty.DEFAULT))
	if _args.has("difficulty") and ZombieDifficulty.is_level(str(_args["difficulty"])):
		diff_id = str(_args["difficulty"])
	set_zombie_difficulty(diff_id)
	var broadcasts := Broadcasts.new()
	broadcasts.game = self
	add_child(broadcasts)
	_setup_view()
	cycle.phase_changed.connect(_on_phase_changed)
	cycle.dusk_started.connect(func(_n: int) -> void:
		sfx.play_ui("warning", -4.0)
		alert(str(balance.get_value("alerts.dusk", "해가 진다!"))))
	cycle.run_won.connect(func() -> void: _end(true))
	cycle.dusk_started.connect(func(_n: int) -> void: _turn_stranded())
	cycle.dusk_started.connect(func(_n: int) -> void: show_tip("dusk"))
	cycle.dusk_started.connect(func(_n: int) -> void: show_tip("calls"))
	if net:
		sync = NetSync.new()
		add_child(sync)
		sync.setup(self, net)
		_wire_net()
	if net_puppet:
		_begin_puppet()
		return
	if net and net.is_host() and bool(net.relaunch_cfg.get("restart", false)):
		# Online "다시 하기": same people, same seats, a fresh journey.
		var cfg := net.relaunch_cfg
		net.relaunch_cfg = {}
		team_mix = str(cfg.get("mix", "balanced"))
		set_bot_skill(str(cfg.get("bot_skill", bot_skill_id)))
		set_zombie_difficulty(str(cfg.get("difficulty", zombie_difficulty_id)))
		profile = roster.find(str(cfg.get("profile", "")))
		_save_enabled = profile != null
		if profile == null:
			profile = _demo_profile("nurse")
		_set_team(int(cfg.get("team", 4)))
		_apply_professions(profile.profession)
		_net_seat_friends()
		_add_start_items()
		_begin_run()
		return
	var demo := _autoplay or _args.has("idle") or _args.has("night") or _args.has("shots") or _args.has("class")
	team_mix = str(_args.get("mix", "balanced"))
	if Journey.current != null:
		# Arrived in the next region: same team, carried gear, no menus.
		team_mix = journey.mix
		set_bot_skill(journey.bot_skill)
		set_zombie_difficulty(journey.difficulty)
		profile = roster.find(journey.character_id)
		_save_enabled = profile != null
		if profile == null:
			profile = _demo_profile(str(journey.professions[0]) if not journey.professions.is_empty() else "nurse")
		_set_team(journey.team_size)
		_apply_professions(profile.profession, journey.professions)
		if net and net.is_host():
			net.relaunch_cfg = {}
			_net_seat_friends()
		_apply_carry()
		_begin_run()
	elif demo and not (_args.has("host") or _args.has("join")):
		profile = _demo_profile(str(_args.get("class", "nurse")))
		_set_team(int(_args.get("team", 4)))
		_apply_professions(profile.profession)
		_add_start_items()
		_begin_run()
	else:
		_save_enabled = true
		choosing_character = true
		at_title = not _title_seen and not (_args.has("host") or _args.has("join") or _args.has("team"))
		if roster.characters.is_empty():
			# First time: no empty character list, straight to picking a job.
			choosing_character = false
			making_character = true
			choosing_profession = true
		if _args.has("team"):
			team_mix = str(_args.get("mix", team_mix))
		get_tree().paused = true
		var lobby: int = session.steam.pending_lobby if session.steam_ready() else 0
		if _args.has("host") or _args.has("join"):
			# Test shortcut: a throwaway character (--class, --level, --name),
			# straight to the room.
			profile = _demo_profile(str(_args.get("class", "nurse")))
			_save_enabled = false
			choosing_character = false
			choosing_profession = false
			making_character = false
			choosing_team = true
			if _args.has("host"):
				open_room.call_deferred(str(_args.get("via", "ip")) == "steam")
			else:
				join_room.call_deferred(str(_args["join"]))
		elif lobby != 0:
			# Started from a Steam invite (or accepted one in a run): the last
			# character goes straight into the friend's room.
			var last := roster.find(roster.last_id)
			if last == null and not roster.characters.is_empty():
				last = roster.characters[0]
			if last != null:
				profile = last
				choosing_character = false
				choosing_profession = false
				making_character = false
				choosing_team = true
				join_room_steam.call_deferred(lobby)


## Starts the clock: night (with --night) or the first day.
func _begin_run() -> void:
	_start_guide()
	if _args.has("kit"):
		for piece in str(_args["kit"]).split(","):
			kit.carry(piece)
	if _args.has("give"):
		for id in str(_args["give"]).split(","):
			player.loadout.equip(id, player.loadout.default_grade())
			var ammo := player.loadout.ammo_of(player.loadout.slot_of(id))
			if ammo != "":
				supplies.give_bag_or_box(player, {ammo: 20})
	if _args.has("night"):
		cycle.night_index = clampi(int(_args["night"]), 1, cycle.nights_to_win)
		for b in world.barricades:
			b.state.add_plank()
			b.state.add_plank()
		_start_goals()
		_roll_weather()
		cycle.skip_phase()
	else:
		_start_day()
		for _i in scaling.count(balance.i("opening_zombies", 0)):
			var b := world.barricades[rng.randi_range(0, world.barricades.size() - 1)]
			_spawn_zombie("normal", b.outer_point() + b.normal * rng.randf_range(4.0, 7.0), true)
		alert(str(region.get("intro", balance.get_value("alerts.start", ""))))
		toast("여정 %d/%d: %s · %s" % [journey.index + 1, journey.regions.size(), region.get("name", ""), region.get("place", "")])
		_announce_twist()
	if _args.has("boss"):
		spawn_boss(player.plane_pos() + Vector2(0, -12))
	if _args.has("at"):
		# Testing: start the player at plane point X,Z.
		var xz := str(_args["at"]).split(",")
		if xz.size() == 2:
			player.global_position = Vector3(float(xz[0]), 0.0, float(xz[1]))
	if _args.has("tired"):
		# Testing: the player starts out of breath ("기력 부족").
		player.stamina.value = 0.0
		player.stamina.winded = true
	if _args.has("brawl"):
		# Testing hit feel: a few zombies right in front of the player.
		# Out in the street in front of the safehouse door, zombies ahead.
		var n := int(_args["brawl"]) if _args["brawl"] is String else 3
		var door: Barricade = world.all_barricades()[0]
		player.global_position = World.to3(door.outer_point() + door.normal * 3.0)
		var side := door.normal.orthogonal()
		for k in n:
			_spawn_zombie("normal", player.plane_pos() + door.normal * (5.0 + (k % 2) * 1.2) + side * (-2.0 + k * 1.6), true)


## True while a start screen (character, job, team size) is up.
func in_menu() -> bool:
	return at_title or choosing_team or choosing_profession or choosing_character or naming_character or in_lobby


## Called by the title screen on any key or click: on to the character (or
## first job) screen.
func leave_title() -> void:
	if not at_title:
		return
	at_title = false
	_title_seen = true
	sfx.play_ui("click")


## A throwaway character for demo runs (`--class`, `--level`); never saved.
func _demo_profile(job: String) -> CharacterProfile:
	var c := CharacterProfile.create("", str(_args.get("name", "나")), job if Profession.IDS.has(job) else "nurse",
		str(_args.get("gender", CharacterProfile.MALE)))
	var levels: Array = balance.dict("progression").get("levels", [0])
	var lv := clampi(int(_args.get("level", 1)), 1, levels.size())
	c.xp = int(levels[lv - 1])
	if str(_args.get("blueprints", "")) == "all":
		c.blueprints = recipes.blueprint_ids()
	return c


## Called by the character screen: plays saved character [param index], or
## (index == number of characters) starts making a new one.
func choose_character(index: int) -> void:
	if not choosing_character:
		return
	if index < roster.characters.size():
		profile = roster.characters[index]
		roster.last_id = profile.id
		SaveStore.save_roster(roster)
		choosing_character = false
		choosing_team = true
	elif roster.has_room():
		choosing_character = false
		making_character = true
		choosing_profession = true
	else:
		return
	sfx.play_ui("click")


## Removes saved character [param index] (character screen, Delete key).
func delete_character(index: int) -> void:
	if choosing_character and index < roster.characters.size():
		roster.remove(roster.characters[index].id)
		SaveStore.save_roster(roster)
		sfx.play_ui("click")


## Cycles the teammate-jobs rule on the team screen.
func cycle_mix() -> void:
	var order := ["balanced", "same", "random"]
	team_mix = order[(order.find(team_mix) + 1) % order.size()]
	sfx.play_ui("click")


## Cycles the teammate-bot skill on the team screen (신참 → 보통 → 베테랑)
## and remembers it for next time.
func cycle_bot_skill() -> void:
	set_bot_skill(BotSkill.next_id(bot_skill_id))
	settings.bot_skill = bot_skill_id
	settings.save_file()
	sfx.play_ui("click")


## Cycles the zombie difficulty on the team screen (쉬움 → 보통 → 어려움)
## and remembers it for next time.
func cycle_zombie_difficulty() -> void:
	set_zombie_difficulty(ZombieDifficulty.next_id(zombie_difficulty_id))
	settings.zombie_difficulty = zombie_difficulty_id
	settings.save_file()
	sfx.play_ui("click")


## Uses zombie difficulty [param id] ([ZombieDifficulty]); unknown ids give
## normal. Takes effect when the team is set ([method _set_team]).
func set_zombie_difficulty(id: String) -> void:
	zombie_difficulty = ZombieDifficulty.from_defs(balance.dict("zombie_difficulty"), id)
	zombie_difficulty_id = zombie_difficulty.id


## Uses bot skill [param id] ([BotSkill]); unknown ids give normal.
func set_bot_skill(id: String) -> void:
	bot_skill = BotSkill.from_defs(balance.dict("bot_skill"), id)
	bot_skill_id = bot_skill.id


## Called by the team-size screen: [param n] survivors (1 = 솔로, no bots).
func choose_team(n: int) -> void:
	if not choosing_team:
		return
	choosing_team = false
	_set_team(n)
	sfx.play_ui("click")
	sfx.play_ui("revive", -4.0)
	_apply_professions(profile.profession)
	_add_start_items()
	get_tree().paused = false
	_begin_run()


## Keeps the first [param n] survivors (the player and n-1 bots) and sets the
## difficulty for that team size.
func _set_team(n: int) -> void:
	n = clampi(n, 1, survivors.size())
	while survivors.size() > n:
		var s: Survivor = survivors.pop_back()
		s.queue_free()
	scaling = TeamScaling.from_defs(balance.dict("team_scaling"), n)
	# The road south gets harder region by region.
	scaling.zombie_mul *= journey.mul("zombies")
	scaling.hp_mul *= journey.mul("zombie_hp")
	# Grades and levels make survivors stronger; zombies keep up a little.
	var lv := profile.level(balance.dict("progression")) if profile else 1
	var lv_mul := 1.0 + balance.f("difficulty.zombie_hp_per_level", 0.0) * (lv - 1)
	scaling.hp_mul *= balance.f("difficulty.zombie_hp", 1.0) * lv_mul
	scaling.boss_hp_mul *= lv_mul
	# The difficulty picked on the team screen (쉬움 · 보통 · 어려움).
	if zombie_difficulty:
		zombie_difficulty.apply(scaling)
	for item in scaling.start_bonus:
		stash.add(str(item), int(scaling.start_bonus[item]))


## Called by the job screen when making a new character: it gets job
## [param id], then the name screen comes up ([method confirm_name]).
func choose_profession(id: String) -> void:
	if not choosing_profession:
		return
	choosing_profession = false
	naming_job = id
	naming_gender = CharacterProfile.MALE
	renaming = -1
	name_problem = ""
	naming_character = true
	sfx.play_ui("click")


## Name suggested on the name screen (a random free one from
## "character_names", or the character's own name when renaming).
func suggested_name() -> String:
	if renaming >= 0 and renaming < roster.characters.size():
		return roster.characters[renaming].name
	return _new_name()


## Starts renaming saved character [param index] (character screen, R).
func rename_character(index: int) -> void:
	if not choosing_character or index < 0 or index >= roster.characters.size():
		return
	choosing_character = false
	renaming = index
	naming_gender = roster.characters[index].gender
	name_problem = ""
	naming_character = true
	sfx.play_ui("click")


## Name screen: the character will be [param g] (남자/여자). Returns true
## when it changed.
func set_naming_gender(g: String) -> bool:
	g = CharacterProfile.clean_gender(g)
	if not naming_character or g == naming_gender:
		return false
	naming_gender = g
	sfx.play_ui("click")
	return true


## Names taken by other characters on this computer.
func _taken_names() -> Array:
	var out := []
	for i in roster.characters.size():
		if i != renaming:
			out.append(roster.characters[i].name)
	return out


## Called by the name screen with what the player typed. A bad name (empty,
## too long, already used — [CharacterName]) stays on the screen with
## [member name_problem]; a good one makes (or renames) the character and
## moves on. Returns true when accepted.
func confirm_name(typed: String) -> bool:
	if not naming_character:
		return false
	var defs := balance.dict("character_name")
	var lo := int(defs.get("min_length", 1))
	var hi := int(defs.get("max_length", 8))
	name_problem = CharacterName.problem(typed, _taken_names(), lo, hi)
	if name_problem != "":
		sfx.play_ui("empty", -6.0)
		return false
	var clean := CharacterName.clean(typed, hi)
	naming_character = false
	sfx.play_ui("click")
	if renaming >= 0:
		roster.characters[renaming].name = clean
		roster.characters[renaming].gender = naming_gender
		renaming = -1
		SaveStore.save_roster(roster)
		choosing_character = true
		return true
	making_character = false
	profile = roster.add(clean, naming_job, naming_gender)
	if profile == null:
		profile = _demo_profile(naming_job)
		profile.name = clean
		profile.gender = naming_gender
	SaveStore.save_roster(roster)
	choosing_team = true
	return true


## Leaves the name screen: back to the job cards (new) or the character list.
func cancel_name() -> void:
	if not naming_character:
		return
	naming_character = false
	name_problem = ""
	if renaming >= 0:
		renaming = -1
		choosing_character = true
	else:
		choosing_profession = true
	sfx.play_ui("click")


func _new_name() -> String:
	var names: Array = balance.get_value("character_names", ["생존자"])
	# Suggest a name that suits the gender picked on the name screen.
	var by_gender: Array = balance.dict("character_name").get("suggest_" + naming_gender, [])
	if not by_gender.is_empty():
		names = by_gender
	var used := {}
	for c in roster.characters:
		used[c.name] = true
	var free: Array = names.filter(func(n: Variant) -> bool: return not used.has(n))
	if free.is_empty():
		return "생존자 %d" % (roster.characters.size() + 1)
	# Suggested in the game's language (a romanized name in English).
	return Lang.t(str(free[rng.randi_range(0, free.size() - 1)]))


## Gives every survivor a job: the player the raised character's, the bots
## jobs by [member team_mix] (or [param keep], their jobs from the last
## region). Bots get the perks of the player's level, so the team grows
## together.
func _apply_professions(first: String, keep: Array = []) -> void:
	var ids := Profession.assign_mix(first, survivors.size(), team_mix, rng)
	for k in mini(keep.size(), ids.size()):
		ids[k] = str(keep[k])
	var defs := balance.dict("professions")
	var prog := balance.dict("progression")
	for k in survivors.size():
		var s := survivors[k]
		var c := profile if k == 0 else CharacterProfile.create("", "", ids[k])
		c.xp = profile.xp
		if k == 0 and profile.name != "":
			s.display_name = profile.name
		if k == 0:
			s.set_gender(profile.gender)
		s.set_profession_data(ids[k], c.profession_data(defs, prog))
		if s.craft_choice == "" and not recipes.order.is_empty():
			s.craft_choice = recipes.order[0]


## Fresh-start items: each job's start ammo and the character's perks.
func _add_start_items() -> void:
	for s in survivors:
		supplies.give_bag_or_box(s, balance.dict("bag.start_bag"))
		supplies.give_bag_or_box(s, {"ammo": int(s.profession.bonus("start_ammo"))})
	supplies.give_bag_or_box(player, profile.start_items(balance.dict("progression")))


## Puts what the team carried from the last region back: stash, weapons,
## armour, health and infection.
func _apply_carry() -> void:
	for item in TeamStash.ITEMS:
		stash.counts[item] = int(journey.stash.get(item, 0))
	for k in mini(survivors.size(), journey.survivors.size()):
		var d: Dictionary = journey.survivors[k]
		var s := survivors[k]
		var grades: Dictionary = d.get("grades", {})
		var wear: Dictionary = d.get("wear", {})
		for slot in ["melee", "gun", "body"]:
			if str(d.get(slot, "")) != "":
				s.loadout.equip(str(d[slot]), str(grades.get(slot, s.loadout.default_grade())))
				if wear.has(slot):
					s.loadout.wear[slot] = float(wear[slot])
		s.stats.hp = s.stats.max_hp * float(d.get("hp_ratio", 1.0))
		if d.get("infected", false):
			s.stats.infected = true


func _parse_args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		out[kv[0]] = kv[1] if kv.size() > 1 else true
	return out


func _spawn_survivors() -> void:
	var center := world.safehouse_rect.get_center()
	var offsets := [Vector2(-1.3, -0.7), Vector2(1.3, -0.7), Vector2(-1.3, 1.0), Vector2(1.3, 1.0)]
	for k in 4:
		var s := _make_survivor(k, center + offsets[k])
		s.controller = BotBrain.new(rng) if (k != 0 or _autoplay) else PlayerController.new()
		if k == 0 and _args.has("idle"):
			s.controller = null
	player = survivors[0]


## Makes survivor [param k] (a bot until someone takes it) at plane point
## [param at] and adds it to the team.
func _make_survivor(k: int, at: Vector2) -> Survivor:
	var s := Survivor.new()
	s.female = GENDERS[k] == CharacterProfile.FEMALE
	s.setup(self, k, NAMES[k], VEST_COLORS[k], k != 0)
	s.position = World.to3(at)
	s.went_down.connect(_on_survivor_down)
	s.died.connect(func(who: Survivor, t: bool) -> void: coop.on_died(who, t))
	add_child(s)
	survivors.append(s)
	return s


func _setup_environment() -> void:
	look = Look.new()
	add_child(look)
	look.setup(world, settings.preset())
	look.night_ambient = balance.f("lighting.night_ambient", look.night_ambient)
	look.dusk_ambient = balance.f("lighting.dusk_ambient", look.dusk_ambient)
	look.flashed.connect(func() -> void:
		get_tree().create_timer(0.5).timeout.connect(func() -> void: sfx.play_ui("thunder", -3.0)))
	_env = look.env
	_sun = look.sun
	_moon_fill = look.moon
	_safehouse_light = OmniLight3D.new()
	_safehouse_light.light_color = Color("d8f0ff")
	_safehouse_light.omni_range = 9.0
	_safehouse_light.shadow_enabled = true
	_safehouse_light.position = World.to3(world.safehouse_rect.get_center(), 3.0)
	add_child(_safehouse_light)
	for sh in world.shelters:
		if sh.is_safehouse:
			continue
		var sl := OmniLight3D.new()
		sl.light_color = Color("e8f0ff")
		sl.omni_range = 8.0
		sl.position = World.to3(sh.center(), 2.6)
		sl.set_meta("shelter", sh.name)
		add_child(sl)
		_shelter_lights.append(sl)
	for p in world.streetlights:
		var l := OmniLight3D.new()
		l.light_color = Color("ffb35c")
		l.omni_range = balance.f("lighting.%s.range" % _lamp_kind(), 12.0)
		l.omni_attenuation = 1.2
		l.position = World.to3(p + Vector2(0.7, 0), 3.3)
		add_child(l)
		_street_lights.append(l)


func _setup_view() -> void:
	camera = Camera3D.new()
	camera.fov = 42.0
	camera.far = 200.0
	add_child(camera)
	_cam_target = player.plane_pos()
	_listener = AudioListener3D.new()
	add_child(_listener)
	_listener.make_current()
	_rain = CPUParticles3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(0.02, 0.6, 0.02)
	_rain.mesh = rm
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(0.75, 0.82, 0.95, 0.35)
	_rain.material_override = rmat
	_rain.amount = 1400
	_rain.lifetime = 0.9
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(22, 0.5, 16)
	_rain.direction = Vector3(-0.15, -1, 0.1)
	_rain.spread = 2.0
	_rain.gravity = Vector3.ZERO
	_rain.initial_velocity_min = 16.0
	_rain.initial_velocity_max = 20.0
	_rain.particle_flag_align_y = true
	_rain.emitting = false
	add_child(_rain)
	_ping_marker = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.15
	cm.bottom_radius = 0.15
	cm.height = 3.0
	_ping_marker.mesh = cm
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.albedo_color = Color(0.4, 0.9, 1.0, 0.7)
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ping_marker.material_override = pm
	_ping_mat = pm
	_ping_marker.visible = false
	add_child(_ping_marker)
	var overlay := CanvasLayer.new()
	overlay.layer = 1
	add_child(overlay)
	_vignette = _edge_rect(Color(0.0, 0.0, 0.04))
	overlay.add_child(_vignette)
	_hurt = _edge_rect(Color(0.7, 0.0, 0.0))
	_hurt.modulate.a = 0.0
	overlay.add_child(_hurt)
	_hud = Hud.new()
	_hud.layer = 2
	_hud.game = self
	add_child(_hud)
	var lobby := LobbyUi.new()
	lobby.layer = 3
	lobby.game = self
	add_child(lobby)
	_settings_menu = SettingsMenu.new()
	_settings_menu.setup(self)
	add_child(_settings_menu)
	_settings_menu.changed.connect(apply_settings)
	# A paused tree sends no input to this node: a small always-on listener
	# handles Esc (resume) and O (settings) while paused or on start screens.
	var keys := _PausedKeys.new()
	keys.game = self
	add_child(keys)
	apply_settings()
	_update_camera(1.0)


func _edge_rect(col: Color) -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, Color(col, 0.0))
	g.set_color(1, Color(col, 1.0))
	g.add_point(0.55, Color(col, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.05, 0.5)
	gt.width = 256
	gt.height = 256
	var tr := TextureRect.new()
	tr.texture = gt
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


## Every searchable spot, including today's supply crate.
func all_loot_spots() -> Array[LootSpot]:
	var out: Array[LootSpot] = world.loot_spots.duplicate()
	if crate and is_instance_valid(crate):
		out.append(crate)
	if event_crate and is_instance_valid(event_crate):
		out.append(event_crate)
	for b in bodies:
		if is_instance_valid(b) and b.has_loot():
			out.append(b)
	return out


## Plane point under the mouse cursor (ground plane at chest height).
func mouse_plane_point() -> Vector2:
	var mp := get_viewport().get_mouse_position()
	var from := camera.project_ray_origin(mp)
	var dir := camera.project_ray_normal(mp)
	if absf(dir.y) < 0.0001:
		return player.plane_pos()
	var t := (1.0 - from.y) / dir.y
	return World.to2(from + dir * t)


func _process(delta: float) -> void:
	if _net_quit_t > 0.0:
		_net_quit_t -= delta / maxf(Engine.time_scale, 0.01)
		if _net_quit_t <= 0.0:
			Journey.current = null
			get_tree().paused = false
			get_tree().reload_current_scene()
			return
	_run_time += delta
	supplies.tick(delta)
	_hurt_flash = maxf(_hurt_flash - delta * 1.5, 0.0)
	var low := not player.stats.is_downed and player.stats.hp < player.stats.max_hp * 0.35 and not ended
	_hurt.modulate.a = maxf(_hurt_flash, (0.35 + 0.15 * sin(_run_time * 6.0)) if low else 0.0)
	var night := cycle.phase == DayNightCycle.Phase.NIGHT
	sfx.set_loop_volume("rain", (-10.0 if night else -16.0) if _rain.emitting else -80.0, delta)
	# A low dread bed under everything; it swells at dusk and at night.
	sfx.set_loop_volume("drone", -6.0 if night else (-12.0 if cycle.is_dusk() else -22.0), delta)
	_tick_dread(delta)
	if player.is_grabbed():
		_hurt.modulate.a = maxf(_hurt.modulate.a, 0.45 + 0.2 * sin(_run_time * 14.0))
	sfx.set_loop_volume("generator", _generator_volume(), delta)
	_mix_music(night, delta)
	if ping_time_left > 0.0:
		if ping_kind in TeamCall.WITH_CALLER and ping_by and is_instance_valid(ping_by):
			ping_pos = ping_by.plane_pos()
		_ping_marker.visible = true
		_ping_marker.position = World.to3(ping_pos, 1.5)
		var pulse := 1.0 + 0.3 * sin(_run_time * 8.0)
		_ping_marker.scale = Vector3(pulse, 1.0, pulse)
	else:
		_ping_marker.visible = false
	_update_camera(delta)
	if player:
		cover.refresh(player.plane_pos(), delta / maxf(Engine.time_scale, 0.001), zombies)
	if _args.has("shots") and _run_time >= _next_shot:
		_next_shot = maxf(_next_shot + float(_args.get("shot-every", 30.0)), float(_args.get("shot-from", 0.0)))
		var img := get_viewport().get_texture().get_image()
		if img and _run_time >= float(_args.get("shot-from", 0.0)):
			img.save_png("%s/shot_%07d.png" % [_args["shots"], int(_run_time * 100.0)])
	if _args.has("auto-travel") and ended and won and not journey.is_last():
		_auto_travel_t += delta
		if _auto_travel_t > 2.0:
			print(run_summary())
			travel_on()
			return
	if _args.has("invite-at") and net == null and not net_puppet and _run_time >= float(_args["invite-at"]) \
			and not has_meta("invited"):
		# Testing: F2 in a solo run (opens a room around it).
		set_meta("invited", true)
		invite_friends()
	if _args.has("net-drop-at") and net_puppet and net and net.live() and _run_time >= float(_args["net-drop-at"]) \
			and not net.has_meta("dropped"):
		# Testing: the connection breaks here once (the friend should get back in).
		net.set_meta("dropped", true)
		net.drop_for_test()
	if _args.has("quit-at") and _run_time >= float(_args["quit-at"]):
		print(run_summary())
		if _args.has("lang-dump"):
			Lang.dump_missing(str(_args["lang-dump"]))
		get_tree().quit()


## Adaptive music: the day tune in calm daylight; at night a pulse, with
## drums and brass rising as hunting zombies close in (the hunt layer runs in
## step with the night bed); the 거인's own track while it lives. Levels are
## in [code]music[/code] of the balance file.
func _mix_music(night: bool, delta: float) -> void:
	var m := balance.dict("music")
	var calm := cycle.phase == DayNightCycle.Phase.DAY and not cycle.is_dusk() and not in_menu()
	var live := not ended
	var boss_on := boss != null and is_instance_valid(boss) and boss.hp > 0.0
	var hunt := look.threat if look else 0.0
	var fade := delta * float(m.get("fade_speed", 0.5))
	var off := -80.0
	sfx.set_loop_volume("music_day", float(m.get("day_db", -14.0)) if calm and live else off, fade)
	var night_db := float(m.get("night_db", -12.0)) + (float(m.get("night_under_boss_db", -10.0)) if boss_on else 0.0)
	sfx.set_loop_volume("music_night", night_db if night and live else off, fade)
	var hunt_db := lerpf(float(m.get("hunt_min_db", -40.0)), float(m.get("hunt_db", -9.0)), clampf(hunt, 0.0, 1.0))
	sfx.set_loop_volume("music_hunt", hunt_db if night and live and not boss_on and hunt > 0.05 else off, fade * 2.0)
	sfx.set_loop_volume("music_boss", float(m.get("boss_db", -8.0)) if boss_on and live else off, fade * 2.0)


## One-line state summary for smoke runs.
func run_summary() -> String:
	return _run_summary() + " fear=%s coop=%s posts=%s twist=%s layout=%s difficulty=%s zmul=%.2f" % [JSON.stringify(fear_stats),
		JSON.stringify(coop.stats), JSON.stringify(posts.stats), twist.id, layout_key(), zombie_difficulty_id, scaling.zombie_mul if scaling else 1.0]


## Short fingerprint of this run's map (which building is where, mirrors,
## stash): equal on the host and every friend.
func layout_key() -> String:
	var names: Array[String] = []
	for sh in world.shelters:
		names.append("%s@%d,%d%s" % [sh.name, int(sh.rect.position.x), int(sh.rect.position.y), "*" if sh.stash else ""])
	var lay: Dictionary = map_data.get("layout", {})
	return "%s|x%s|z%s" % [",".join(names), lay.get("mirror_x", false), lay.get("mirror_z", false)]


func _run_summary() -> String:
	var downed := 0
	for s in survivors:
		if s.stats.is_downed:
			downed += 1
	var bars: Array[String] = []
	for b in world.barricades:
		bars.append("%s=%d" % [b.id, int(b.state.hp)])
	var weapons: Array[String] = []
	for s in survivors:
		weapons.append("%s:%s/%s:%s/%s" % [s.loadout.melee, s.loadout.grade_of("melee"), s.loadout.gun, s.loadout.grade_of("gun"), s.loadout.body])
	var crafted := 0
	var sick := 0
	var given := 0
	for s in survivors:
		crafted += s.stats.items_crafted
		given += s.stats.items_given
		if s.stats.infected:
			sick += 1
	return "RUN weather=%s spotted=%d bp=%d region=%s boss=%s boss_kills=%d event=%s team=%d hordes=%d t=%.0f phase=%s night=%d ended=%s won=%s downed=%d infected=%d zombies=%d goals=%d crafted=%d traps=%d stash=%s bags=%s given=%d trades=%d weapons=%s barricades=%s" % [
		weather.id, spotted_count, profile.blueprints.size() if profile else 0, region.get("id", "?"), ("%d/%d" % [int(boss.hp), int(boss.max_hp)]) if boss and is_instance_valid(boss) else "-", boss_kills, event_id,
		survivors.size(), noise_hordes, _run_time, DayNightCycle.Phase.keys()[cycle.phase], cycle.night_index, ended, won, downed, sick, zombies.size(),
		goals.done_count() if goals else 0, crafted, traps.size(), stash.counts, _bags_line(), given, trades_done, ",".join(weapons), ", ".join(bars)]


## Everyone's bag as "이름:{item: n}" for the run summary.
func _bags_line() -> String:
	var parts: Array[String] = []
	for s in survivors:
		parts.append("%s:%s" % [s.index, s.bag.contents()])
	return " ".join(parts)


func _physics_process(delta: float) -> void:
	_prune_bodies()
	if net_puppet:
		_update_lighting()
		_tick_guide(delta)
		voice.tick_card(delta)
		return
	if ended:
		return
	cycle.advance(delta)
	noise.tick(delta)
	_tick_fire_patches(delta)
	if _args.has("throw-test") and cycle.is_dusk() and not _threw:
		_threw = true
		var b := world.barricades[0]
		player.bag.add("decoy")
		player.bag.add("molotov")
		throw_item(player, "decoy", b.outer_point() + b.normal * 9.0)
		throw_item(player, "molotov", b.outer_point() + b.normal * 3.0)
	ping_time_left = maxf(ping_time_left - delta, 0.0)
	coop.tick(delta)
	posts.tick(delta)
	_tick_watch(delta)
	_tick_heal_call(delta)
	voice.tick(delta)
	_gas_toast = maxf(_gas_toast - delta, 0.0)
	if cycle.phase == DayNightCycle.Phase.NIGHT and _wave:
		var calm_before := _night_elapsed < night_calm_seconds()
		_night_elapsed += delta
		if calm_before and _night_elapsed >= night_calm_seconds():
			sfx.play_ui("warning", -2.0)
			alert("무리가 몰려온다! 문과 창문을 지켜라")
		for e in _wave.pop_due(_night_elapsed):
			_spawn_wave_zombie(e["type"])
		if cycle.night_index >= cycle.nights_to_win and not _boss_spawned \
				and _night_elapsed >= cycle.night_seconds * balance.f("boss.spawn_night_progress", 0.3):
			_boss_spawned = true
			spawn_boss(world.random_edge_point(rng))
	if cycle.phase == DayNightCycle.Phase.DAY and event_id == "" and cycle.phase_progress() >= _event_at:
		_start_event(str(_args["event"]) if _args.has("event") else _event_deck.draw())
	_tick_flare(delta)
	_tick_event(delta)
	_tick_guide(delta)
	_tick_generators(delta)
	for t: Trap in traps.duplicate():
		if not t.tick(delta):
			traps.erase(t)
			fx.splinters(t.global_position + Vector3(0, 0.3, 0), 10)
			toast("%s 앞 함정이 망가졌다" % t.barricade.label)
			t.queue_free()
	if cycle.phase == DayNightCycle.Phase.DAY and not _crate_dropped \
			and cycle.phase_progress() >= balance.f("supply_drop.at_day_progress", 0.3):
		_drop_crate()
	_update_lighting()
	if sync and net and net.is_host():
		sync.host_tick()


func _unhandled_input(event: InputEvent) -> void:
	if _settings_key(event):
		return
	if in_menu():
		return
	if event.is_action_pressed("toggle_goals"):
		# K (or M): hide or show the mission panels (지금 할 일·오늘의 목표); remembered.
		settings.show_goals = not settings.show_goals
		settings.save_file()
		sfx.play_ui("click")
		return
	var inc := supplies.incoming
	if not inc.is_empty() and float(inc["t"]) > 0.0 and (event.is_action_pressed("trade_yes") or event.is_action_pressed("trade_no")):
		# A teammate's offer is up: Y accepts, N refuses (before N's other use).
		var yes := event.is_action_pressed("trade_yes")
		do_action(player, "trade_answer", [int(inc["id"]), yes])
		supplies.incoming = {}
		sfx.play_ui("click")
		get_viewport().set_input_as_handled()
		return
	var ask := voice.mine
	if not ask.is_empty() and float(ask["t"]) > 0.0 and (event.is_action_pressed("trade_yes") or event.is_action_pressed("trade_no")):
		# A bot's ask is up (봇 제안): Y yes, N no.
		do_action(player, "ask_answer", [int(ask["id"]), event.is_action_pressed("trade_yes")])
		voice.mine = {}
		sfx.play_ui("click")
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ask_team") and not ended and not player.stats.is_downed:
		do_action(player, "ask_team")
		get_viewport().set_input_as_handled()
		return
	if net and event.is_action_pressed("pause") and not ended:
		# Online nothing pauses: Esc opens the settings over the running game.
		open_settings()
	elif net_puppet and (event.is_action_pressed("travel") or event.is_action_pressed("restart")) and ended:
		toast("다음 판은 방장이 정한다")
	elif net_puppet and event.is_action_pressed("team_plan") and not ended:
		do_action(player, "plan")
	elif net_puppet and event.is_action_pressed("power") and not ended:
		do_action(player, "generator")
	elif event.is_action_pressed("guide_skip") and guide and not guide.is_done():
		guide.skip()
		toast("안내를 껐다. Esc 메뉴에 조작법이 있다")
	elif net_puppet:
		return
	elif event.is_action_pressed("pause") and not ended:
		get_tree().paused = not get_tree().paused
		_hud.set_paused(get_tree().paused)
	elif event.is_action_pressed("travel") and ended and won and not journey.is_last():
		travel_on()
	elif event.is_action_pressed("restart") and ended:
		if net and net.is_host():
			_net_restart()
			return
		Journey.current = null
		get_tree().paused = false
		Engine.time_scale = fx.base_time_scale
		get_tree().reload_current_scene()
	elif event.is_action_pressed("debug_skip") and not ended and _args.has("dev"):
		cycle.skip_phase()
	elif event.is_action_pressed("power") and not ended:
		toggle_generator()
	elif event.is_action_pressed("team_plan") and not ended:
		team_together = not team_together
		sfx.play_ui("click")
		toast("밤 계획: %s" % ("동료들이 내가 있는 건물로 모인다" if team_together else "동료들은 %s, 나는 따로" % world.safehouse.name))


## Input while the tree is paused (from [_PausedKeys]): O opens the
## settings, Esc resumes the game from the pause screen.
func _paused_input(event: InputEvent) -> void:
	if _settings_key(event) or settings_open or in_menu() or ended:
		return
	if event.is_action_pressed("pause") and _hud.is_paused():
		get_tree().paused = false
		_hud.set_paused(false)
		get_viewport().set_input_as_handled()


class _PausedKeys extends Node:
	var game: Game

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_WHEN_PAUSED

	func _unhandled_input(event: InputEvent) -> void:
		game._paused_input(event)


## O (on the pause or start screens) opens the settings. True if it did.
func _settings_key(event: InputEvent) -> bool:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return false
	if (event as InputEventKey).physical_keycode != KEY_O or settings_open or naming_character:
		return false
	if not (get_tree().paused or in_menu() or (net and not in_lobby)):
		return false
	open_settings()
	get_viewport().set_input_as_handled()
	return true


## Shows the settings screen on [param tab] (0 graphics, 1 sound, 2 keys).
func open_settings(tab: int = -1) -> void:
	if _settings_menu:
		sfx.play_ui("click")
		_settings_menu.open(tab)


## Applies [member settings] everywhere: sound buses, window, keys,
## graphics level, flashlight shadows, screen shake and the key names shown
## in hints. Called at start and after every change in the settings screen.
func apply_settings() -> void:
	SettingsApply.audio(settings)
	SettingsApply.display(settings, get_viewport())
	SettingsApply.keys(settings)
	var p := settings.preset()
	if look:
		look.apply_preset(p)
	if world and world.neon:
		# The Compatibility renderer allows few lights per mesh; the lamps need them.
		world.neon.set_lights(bool(p.get("neon_lights", true)) and RenderingServer.get_current_rendering_method() != "gl_compatibility")
	RenderingServer.directional_shadow_atlas_set_size(int(p.get("shadow_size", 4096)), true)
	# Smooth the stair-stepped edges of roofs, poles and wires (FXAA is the
	# cheap one for slow PCs, SMAA keeps the low-poly edges crisp).
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if str(p.get("aa", "smaa")) == "smaa" \
		else Viewport.SCREEN_SPACE_AA_FXAA
	var fl := str(p.get("flashlight_shadows", "all"))
	for s in survivors:
		s.set_flashlight_shadow(fl == "all" or (fl == "mine" and s == player))
	if fx:
		fx.shake_mul = settings.shake


## The key the player now uses for [param action], as shown on screen.
func key_label(action: String) -> String:
	return SettingsApply.key_name(settings.key_for(action)) if settings else action


## [param text] with its "{k:action}" tokens swapped for the player's own
## keys ([method ControlsSheet.fill]): "{k:coop} 키로 업자" → "R 키로 업자".
func relabel(text: String) -> String:
	return ControlsSheet.fill(Lang.t(text), key_label)


## The "lighting" entry of this region's lamps: street lamps, or the
## subway's ceiling lights.
func _lamp_kind() -> String:
	return "ceiling_light" if world.indoor else "street_lamp"


func _update_lighting() -> void:
	# 0 = full day, 1 = full night; dusk blends over its warning window.
	var k := 0.0
	if cycle.phase == DayNightCycle.Phase.NIGHT:
		k = 1.0
	elif cycle.is_dusk():
		k = clampf(1.0 - cycle.time_left / cycle.dusk_warning_seconds, 0.0, 1.0)
	var dusk := sin(k * PI)
	look.storm = weather.is_raining() and not world.indoor
	look.update(k, dusk, float(region.get("fog", 1.0)) * weather.mul("fog"), world.indoor,
		World.to3(_cam_target), get_process_delta_time())
	var wet_to := 1.0 if weather.is_raining() and not world.indoor else 0.0
	if _wet != wet_to:
		_wet = move_toward(_wet, wet_to, get_process_delta_time() * 0.08)
		world.set_wet(_wet)
	var level := 1.0 if world.indoor else Look.lamp_level(k,
		balance.f("lighting.lights_from", 0.2), balance.f("lighting.lights_full", 0.5))
	var lights_on := level > 0.0
	var flicker := 0.4 + 0.6 * float(int(_run_time * 7.0) % 9 != 0)
	# A blackout (정전) leaves only what a generator powers.
	var street := twist.f("subway_lights" if world.indoor else "street_lights", twist.f("street_lights"))
	var unpowered := twist.f("indoor_lights")
	var lamp := balance.f("lighting.%s.energy" % _lamp_kind(), 7.0) * street * level
	for i in _street_lights.size():
		_street_lights[i].light_energy = lamp * (flicker if i == 3 else 1.0)
	if world.neon:
		world.neon.update(level, street, k, _run_time)
	var gen_light := balance.f("shelter_kit.generator.light", 2.8)
	_safehouse_light.light_energy = (gen_light if kit.is_powered(world.safehouse.name) else unpowered) if lights_on else 0.0
	_safehouse_light.light_color = Color("ffe2b0") if kit.is_powered(world.safehouse.name) else Color("d8f0ff")
	for i in _shelter_lights.size():
		var on := kit.is_powered(str(_shelter_lights[i].get_meta("shelter", "")))
		_shelter_lights[i].light_energy = (gen_light if on else unpowered) if lights_on else 0.0
	var windows_on := lights_on and twist.flag("window_lights", true)
	if windows_on != _night_windows_on:
		_night_windows_on = windows_on
		world.set_night_lights(windows_on)
	for s in survivors:
		s.set_flashlight(lights_on and s.flashlight_on and not s.stats.is_downed, level)
	# At night the edges close in, more so while something hunts nearby.
	var threat := _night_threat() if k > 0.5 else 0.0
	look.threat = lerpf(look.threat, threat, 0.05)
	var edge := (0.85 + 0.15 * look.threat) if k > 0.5 else (0.62 if world.indoor else 0.5)
	edge = minf(edge + 0.3 * look.fear, 1.0)
	_vignette.modulate.a = lerpf(_vignette.modulate.a, edge, 0.03)


## 0 … 1: how many hunting zombies are close to the player right now.
func _night_threat() -> float:
	var p := player.plane_pos()
	var n := 0.0
	for z in zombies:
		# A friend's mirror has no zombie targets: count the ones close by.
		var hunting := z.target != null or (net_puppet and z.plane_pos().distance_squared_to(p) < 49.0)
		if hunting and z.plane_pos().distance_squared_to(p) < 100.0:
			n += 1.0
	return clampf(n / 4.0, 0.0, 1.0)


func _update_camera(delta: float) -> void:
	var me := player
	if player.stats.is_dead:
		# Dead (or turned): watch the nearest teammate still standing.
		for o in survivors:
			if not o.stats.is_dead and (me == player or o.plane_pos().distance_to(player.plane_pos()) < me.plane_pos().distance_to(player.plane_pos())):
				me = o
	var box := Rect2(me.plane_pos(), Vector2.ZERO)
	for s in survivors:
		box = box.expand(s.plane_pos())
	# Follow the player; widen to keep teammates in view, up to a limit.
	var spread := maxf(box.size.x * 0.6, box.size.y)
	var want_dist := clampf(14.0 + spread * 0.6, 17.0, 27.0)
	want_dist *= float(_args.get("zoom", 1.0))
	var want := me.plane_pos().lerp(box.get_center(), 0.35 if spread < 26.0 else 0.0)
	var t := clampf(delta * 3.0, 0.0, 1.0)
	_cam_target = _cam_target.lerp(want, t)
	_cam_dist = lerpf(_cam_dist, want_dist, t * 0.5)
	var pitch := deg_to_rad(CAM_PITCH)
	var focus := World.to3(_cam_target, 0.5)
	# Punch: the camera darts in a little on a solid hit, then eases back.
	camera.position = focus + Vector3(0, sin(pitch), cos(pitch)) * _cam_dist * (1.0 - fx.punch_amount())
	camera.look_at(focus, Vector3.UP)
	var sh := fx.shake_offset()
	camera.h_offset = sh.x
	camera.v_offset = sh.y
	_listener.global_position = focus + Vector3(0, 6, 4)
	_rain.global_position = focus + Vector3(0, 12, 2)


func _on_phase_changed(phase: DayNightCycle.Phase, night_index: int) -> void:
	if phase == DayNightCycle.Phase.NIGHT:
		var nights: Array = balance.get_value("nights", [])
		var counts: Dictionary = nights[mini(night_index - 1, nights.size() - 1)] if not nights.is_empty() else {}
		counts = scaling.counts(counts)
		gentle_night = _is_beginner_night(night_index)
		if gentle_night:
			counts = WavePlan.soften(counts, balance.dict("first_night"))
		_wave = WavePlan.build(counts, cycle.night_seconds, balance.f("night_spawn_fraction", 0.75), night_calm_seconds())
		_night_elapsed = 0.0
		_group_side.clear()
		_spawned_this_night = 0
		_boss_spawned = false
		sfx.play_ui("night")
		_phase_muls = balance.dict("day_night.night")
		for z in zombies:
			z.aggressive = true
		for s in survivors:
			s.stealth.reset()
		_night_out = 0.0
		_night_spotted_me = false
		_set_up_furniture()
		var calm := int(night_calm_seconds())
		if calm > 0:
			toast("%d번째 밤이 왔다. 무리는 %d초 뒤에 온다. 그 전에 작업대에서 만들고 판자를 대자" % [night_index, calm])
		else:
			toast("%d번째 밤이 왔다. 새벽까지 버텨라!" % night_index)
		show_tip("first_night")
		if gentle_night:
			toast("첫 밤은 무리가 조금 작다. 규칙을 익혀 두자")
		if night_index >= cycle.nights_to_win:
			toast("%s의 마지막 밤. 큰 놈이 온다는 소문이 있다…" % region.get("name", ""))
	elif phase == DayNightCycle.Phase.DAY:
		_wave = null
		_phase_muls = balance.dict("day_night.day")
		for z in zombies:
			z.aggressive = false
		if _night_out >= balance.f("stealth.ghost_outdoor_seconds", 20.0) and not _night_spotted_me:
			_ghost_nights += 1
			toast("그림자처럼: 밤새 밖을 다녔는데 한 번도 들키지 않았다")
		_furniture_morning()
		for s in survivors:
			if s.stats.is_downed:
				s.stats.add_revive(s.stats.revive_seconds)
		var interior := balance.i("loot.interior_restock_per_day", 1)
		for spot in world.loot_spots:
			var inside := world.shelter_at(spot.plane_pos()) != null
			spot.restock(interior if inside else balance.i("loot.restock_per_day", 2))
		sfx.play_ui("dawn", -2.0)
		toast("%d일차 아침. 살아남았다! 건물에 물자가 다시 생겼다" % night_index)
		_start_day()


## True on Seoul's first night for a character with few runs: a gentler
## night to learn the rules on ("first_night" in the balance file).
func _is_beginner_night(night_index: int) -> bool:
	if night_index != 1 or journey.index != 0:
		return false
	var runs := profile.runs if profile else 0
	return runs < balance.i("first_night.beginner_runs", 0)


func _start_day() -> void:
	_start_goals()
	_roll_weather()
	event_id = ""
	var at: Array = balance.get_value("events.at_day_progress", [0.2, 0.5])
	_event_at = rng.randf_range(float(at[0]), float(at[1]))
	if cycle.night_index == 1 and not balance.get_value("events.first_day", true):
		_event_at = 2.0
	if _args.has("event"):
		_event_at = 0.04
	if event_crate and is_instance_valid(event_crate):
		event_crate.queue_free()
	event_crate = null
	if _event_props and is_instance_valid(_event_props):
		_event_props.queue_free()
	_event_props = null
	_crate_dropped = false
	if crate and is_instance_valid(crate):
		crate.queue_free()
	crate = null
	_spawn_day_zombies()


func _start_goals() -> void:
	var days: Array = balance.get_value("day_goals", [])
	var defs: Array = days[mini(cycle.night_index - 1, days.size() - 1)] if not days.is_empty() else []
	var scaled: Array = []
	for d in defs:
		var goal: Dictionary = (d as Dictionary).duplicate(true)
		if goal.get("kind", "") == "kill":
			var before := int(goal.get("count", 1))
			goal["count"] = scaling.kill_goal(before)
			goal["text"] = str(goal.get("text", "")).replace(str(before), str(goal["count"]))
		scaled.append(goal)
	goals = DayGoals.from_defs(scaled)
	goals.goal_completed.connect(_on_goal_completed)


func _on_goal_completed(goal: Dictionary) -> void:
	var reward: Dictionary = goal.get("reward", {})
	var parts: Array[String] = []
	for item in reward:
		stash.add(item, int(reward[item]))
		for k in int(reward[item]):
			parts.append(item)
	sfx.play_ui("revive", -2.0)
	toast("목표 달성: %s → 보상 %s (보관함에 들어갔다)" % [goal.get("text", ""), Game.items_text(parts)])


## A survivor finished one search at [param spot].
func on_searched(s: Survivor, spot: LootSpot) -> void:
	guide_did(s, "search")
	var found := spot.search()
	coop.on_searched(s)
	for item in found:
		goals.on_found(item)
	if not (spot is SupplyCrate) and rng.randf() < s.profession.bonus("extra_loot_chance"):
		var extra := spot.table.roll()
		if extra != "":
			found.append(extra)
			goals.on_found(extra)
	supplies.pick_up(s, found)
	voice.on_found(s, found)
	s.stats.items_found += found.size()
	sfx.play("pickup", s.global_position, -2.0 if not s.is_bot else -10.0)
	if not s.is_bot:
		var got := "빈손" if found.is_empty() else "+" + Game.items_text(found).replace(", ", "  +")
		personal(s, "dmg", [s.global_position + Vector3(0, 2.3, 0), 0.0, false, got])
	if spot is BodyLoot:
		var gear := (spot as BodyLoot).gear
		if (spot as BodyLoot).pile:
			toast("%s: 떨어진 짐에서 %s" % [s.display_name, Game.items_text(found)])
		else:
			toast("%s: %s 몸에서 %s" % [s.display_name, spot.label, Game.items_text(found)])
		if gear != "":
			_offer_weapon(s, gear, "body")
		return
	if spot is SupplyCrate:
		goals.on_supply_opened()
		sfx.play_ui("revive")
		toast("%s: 보급 상자 → %s" % [s.display_name, Game.items_text(found)])
		if (spot as SupplyCrate).always_weapon or rng.randf() < balance.f("supply_drop.weapon_chance", 1.0):
			_offer_weapon(s, (spot as SupplyCrate).bonus_weapon, "heli" if (spot as SupplyCrate).always_weapon else "supply")
		if (spot as SupplyCrate).always_weapon:
			_grant_blueprint("헬기 보급 상자에서" if event_id != "checkpoint" else "군 보급 상자에서", balance.i("blueprints.heli", 1))
		if spot == event_crate and event_id == "checkpoint":
			_siren(spot.plane_pos())
		return
	toast("%s: %s에서 %s" % [s.display_name, spot.label, Game.items_text(found)])
	var pool: Array = balance.get_value("loot.weapon_pools." + spot.kind, [])
	if not pool.is_empty() and rng.randf() < balance.f("loot.weapon_chance", 0.0):
		_offer_weapon(s, str(pool[rng.randi_range(0, pool.size() - 1)]), "loot")
	var gear := balance.dict("loot.gear." + spot.kind)
	if not gear.is_empty() and rng.randf() < float(gear.get("chance", 0.0)):
		_offer_weapon(s, LootTable.new(gear.get("items", {}), rng).roll(), "gear")
	if world.shelter_at(spot.plane_pos()) != null and rng.randf() < balance.f("blueprints.search_chance", 0.0):
		_grant_blueprint("%s에서" % spot.label, 1)
	if rng.randf() < balance.f("loot.ambush_chance", 0.0):
		var range_arr: Array = balance.get_value("loot.ambush_zombies", [1, 1])
		var n := rng.randi_range(int(range_arr[0]), int(range_arr[1]))
		var away := (spot.plane_pos() - s.plane_pos()).normalized()
		for k in n:
			var p := spot.plane_pos() + away.rotated(rng.randf_range(-1.0, 1.0)) * rng.randf_range(0.8, 1.6)
			_spawn_zombie("normal", p, false).alert(s)
		sfx.play("groan2", World.to3(spot.plane_pos()), 6.0, 0.1)
		personal(s, "shake", [0.15])
		toast("%s 안에 좀비가 숨어 있었다!" % spot.label)


## Gives weapon [param id] to [param finder] if it is an upgrade, otherwise to
## the teammate it helps most. Its grade is rolled from
## "weapon_grades.drops.<source>" (armour has no grade).
func _offer_weapon(finder: Survivor, id: String, source: String = "loot") -> void:
	if id == "":
		return
	var g := roll_grade(source) if finder.loadout.slot_of(id) != "body" else finder.loadout.default_grade()
	var gn := finder.loadout.grade_name(g) if finder.loadout.slot_of(id) != "body" else ""
	var wname := (gn + " " if gn != "" else "") + item_name(id)
	var order: Array[Survivor] = [finder]
	for s in survivors:
		if s != finder:
			order.append(s)
	for s in order:
		if s.loadout.offer(id, g):
			if s == player and g == "best":
				_best_found += 1
			sfx.play_ui("pickup", 2.0)
			if s == finder:
				toast("%s: %s 획득!" % [s.display_name, wname])
			else:
				toast("%s: %s을(를) %s에게 넘겼다" % [finder.display_name, wname, s.display_name])
			return
	toast("%s을(를) 찾았지만 다들 더 좋은 무기가 있다" % wname)


## A weapon grade id rolled from "weapon_grades.drops.<source>".
func roll_grade(source: String) -> String:
	var w := balance.dict("weapon_grades.drops." + source)
	var g := LootTable.new(w, rng).roll() if not w.is_empty() else ""
	return g if g != "" else player.loadout.default_grade()


## [param s]'s weapon [param id] in [param slot] broke.
func on_weapon_broke(s: Survivor, slot: String, id: String) -> void:
	sfx.play("break", s.global_position, -4.0 if s.is_bot else 0.0, 0.1)
	fx.splinters(s.global_position + Vector3(0, 1.0, 0), 6)
	var back := s.loadout.display_name(slot)
	if not s.is_bot:
		personal(s, "toast", ["%s이(가) 부서졌다! %s로 돌아감. 작업대나 건물에서 새 무기를 구하자" % [item_name(id), back]])
	else:
		toast("%s의 %s이(가) 부서졌다" % [s.display_name, item_name(id)])


## Learns [param count] new weapon blueprints (설계도) for the player's
## character; [param where] says where it came from. Saved at once.
func _grant_blueprint(where: String, count: int = 1) -> void:
	if net and net.is_host():
		net.send_msg("bp", [where, count])
	for _k in count:
		var id := profile.pick_new_blueprint(recipes.blueprint_ids(), rng)
		if id == "" or not profile.learn(id):
			return
		new_blueprints.append(id)
		sfx.play_ui("revive", 0.0)
		alert("%s 설계도 획득: %s — 이제 작업대에서 만들 수 있다" % [where, recipes.display_name(id)])
	if _save_enabled:
		SaveStore.save_roster(roster)


## Korean name of weapon or armour [param id].
func item_name(id: String) -> String:
	var d := balance.dict("weapons." + id)
	if d.is_empty():
		d = balance.dict("armor." + id)
	return str(d.get("name", id))


## Where bot [param s] spends the night: with the player's building when
## [member team_together] (the safehouse if the player is outdoors), else the
## safehouse.
func night_shelter_for(s: Survivor) -> Shelter:
	if s == player and _args.has("night-in"):
		for sh in world.shelters:
			if sh.kind == str(_args["night-in"]):
				return sh
	if team_together and s != player and not player.stats.is_downed:
		var sh := world.shelter_at(player.plane_pos())
		if sh:
			return sh
	return world.safehouse


## A zombie infected [param s].
func on_infected(s: Survivor) -> void:
	sfx.play(s.voice("hurt"), s.global_position, 2.0, 0.3)
	if s == player:
		show_tip("infected")
	elif s.peer_id != 0:
		personal(s, "tip", ["infected"])
	if not s.is_bot:
		personal(s, "alert", [str(balance.get_value("alerts.infected", "감염됐다!"))])
	else:
		toast("%s 감염됨! 해독제나 간호사 치료가 필요하다" % s.display_name)


## Tip [param id] on [param s]'s own screen (mine here, a friend's there).
func _tip_for(s: Survivor, id: String) -> void:
	if s == player and not net_puppet:
		show_tip(id)
	elif s.peer_id != 0:
		personal(s, "tip", [id])


## [param s] is standing in a stinker's gas this frame.
func on_gassed(s: Survivor) -> void:
	if s.is_bot:
		return
	personal(s, "hurt", [0.3])
	_tip_for(s, "gas")
	if _gas_toast <= 0.0:
		_gas_toast = 6.0
		personal(s, "toast", ["독한 악취! 가까이 가지 말고 총으로 쏴라"])


## Seconds of quiet at the start of each night before the horde comes
## ("cycle.night_calm_seconds"): time for the workbench and the last planks.
func night_calm_seconds() -> float:
	return maxf(balance.f("cycle.night_calm_seconds", 0.0), 0.0)


## Seconds left of tonight's quiet start (0 by day and once the horde comes).
## Worked out from the clock, so it is right on every machine online.
func night_calm_left() -> float:
	if cycle.phase != DayNightCycle.Phase.NIGHT:
		return 0.0
	return maxf(night_calm_seconds() - cycle.phase_progress() * cycle.night_seconds, 0.0)


## True when the mouse is over the open workbench list.
func mouse_on_bench() -> bool:
	return _hud != null and _hud.mouse_on_bench()


## Recipe id of the workbench row under the mouse ("" when none).
func bench_row_at_mouse() -> String:
	return _hud.bench_row_at(_hud._canvas.get_local_mouse_position()) if _hud else ""


## Recipe ids the workbench lists for [param s] (blueprints they have not
## earned are left out).
func bench_shown(s: Survivor) -> Array[String]:
	return recipes.shown(s.blueprints if s.peer_id != 0 else (profile.blueprints if profile else []))


## Of [method bench_shown], the ones [param s] can make right now.
func bench_ready(s: Survivor) -> Array[String]:
	var out: Array[String] = []
	for id in bench_shown(s):
		if craft_blocker(s, id) == "":
			out.append(id)
	return out


## Why [param s] cannot make recipe [param id] right now ("" when it can).
func craft_blocker(s: Survivor, id: String, as_inside: bool = false) -> String:
	if not recipes.recipes.has(id):
		return "제작법 없음"
	if recipes.locked(id, s.blueprints if s.peer_id != 0 else (profile.blueprints if profile else [])):
		return "설계도 필요"
	var missing := recipes.missing(supplies.pool(s, as_inside), id)
	if not missing.is_empty():
		var parts: Array[String] = []
		for item in missing:
			parts.append("%s %d개" % [ITEM_NAMES.get(item, item), int(missing[item])])
		return ", ".join(parts) + " 부족"
	var r := recipes.get_recipe(id)
	if r.get("trap", false) and trap_slot() == null:
		return "함정 놓을 자리 없음"
	var piece := str(r.get("furniture", ""))
	if piece != "" and kit.pending.has(piece):
		return "이미 챙겨 둠"
	var wid := str(r.get("weapon", ""))
	if wid != "":
		if not s.is_bot or s == player:
			# The player chose it: it goes in their hands whatever its tier.
			if s.loadout.in_slot(s.loadout.slot_of(wid)) == wid:
				return "이미 들고 있음"
			return ""
		var anyone := false
		for o in survivors:
			anyone = anyone or o.loadout.would_upgrade(wid)
		if not anyone:
			return "모두 더 좋은 무기가 있음"
	return ""


## [param s] finished making recipe [param id] at the workbench.
func on_crafted(s: Survivor, id: String) -> void:
	if craft_blocker(s, id) != "":
		return
	var made := recipes.output(id, s.profession.id)
	if not supplies.spend(s, recipes.cost(id)):
		return
	# What a person makes goes in their bag (the rest in the box); a bot's
	# goes straight in the box for everyone.
	if s.is_bot:
		for item in made:
			stash.add(str(item), int(made[item]))
	else:
		supplies.give_bag_or_box(s, made)
	s.stats.items_crafted += 1
	guide_did(s, "craft")
	if goals:
		goals.on_crafted()
	var r := recipes.get_recipe(id)
	sfx.play("craft", s.global_position, 0.0, 0.1)
	if not s.is_bot:
		personal(s, "dmg", [s.global_position + Vector3(0, 2.3, 0), 0.0, true, "+" + recipes.display_name(id)])
	var bench := supplies.near_bench(s, 3.0)
	fx.splinters(World.to3(bench.bench_pos if bench else s.plane_pos(), 1.0), 4)
	if r.get("trap", false):
		var b := trap_slot()
		var kind := str(r["trap"]) if r["trap"] is String else "nail"
		var before := 0
		for o in traps:
			if o.barricade == b:
				before += 1
		var t := Trap.new()
		add_child(t)
		var along := b.normal.orthogonal() * (1.1 if before % 2 == 1 else 0.0)
		t.setup(self, b.outer_point() + b.normal * (balance.f("traps.distance", 1.6) + before * 1.2) + along, b, kind)
		traps.append(t)
		toast("%s: %s을(를) %s 앞에 깔았다" % [s.display_name, recipes.display_name(id), b.label])
		return
	var piece := str(r.get("furniture", ""))
	if piece != "":
		kit.carry(piece)
		toast("%s: %s 완성! 밤이 오면 묵을 건물에 놓는다" % [s.display_name, recipes.display_name(id)])
		return
	var wid := str(r.get("weapon", ""))
	if wid != "":
		var src := "crafted_carpenter" if s.profession.id == "carpenter" else "crafted"
		if not s.is_bot:
			var g := roll_grade(src) if s.loadout.slot_of(wid) != "body" else s.loadout.default_grade()
			s.loadout.equip(wid, g)
			sfx.play_ui("pickup", 2.0)
			toast("%s: %s을(를) 만들어 들었다" % [s.display_name, s.loadout.graded_name(s.loadout.slot_of(wid))])
		else:
			_offer_weapon(s, wid, src)
		return
	var parts: Array[String] = []
	for item in made:
		for k in int(made[item]):
			parts.append(item)
	toast("%s: %s → %s" % [s.display_name, recipes.display_name(id), Game.items_text(parts)])


## Opening that gets the next nail trap: fewest traps first (up to
## "traps.max_per_opening"), then the weakest barricade. Null when all are full.
func trap_slot() -> Barricade:
	var cap := balance.i("traps.max_per_opening", 1)
	var best: Barricade = null
	var best_key := INF
	for b in world.barricades:
		var n := 0
		for t in traps:
			if t.barricade == b:
				n += 1
		if n >= cap:
			continue
		var key := n * 10000.0 + b.state.hp
		if key < best_key:
			best_key = key
			best = b
	return best


## The player's attack connected (crosshair hit marker).
func on_player_hit(killed: bool) -> void:
	guide_did(player, "attack")
	if _hud:
		_hud.hit_marker(killed)


## A survivor killed a zombie.
func on_kill(_s: Survivor) -> void:
	if goals:
		goals.on_kill()


## A plank went up (re-checks the board goal).
func on_barricade_changed() -> void:
	if goals == null or cycle.phase != DayNightCycle.Phase.DAY:
		return
	var least := 99
	for b in world.barricades:
		least = mini(least, b.state.planks())
	goals.on_boarded(least)


func _drop_crate() -> void:
	_crate_dropped = true
	var data := balance.dict("supply_drop")
	var p := world.random_open_point(rng, float(data.get("min_distance", 17.0)))
	crate = SupplyCrate.new()
	crate.setup_crate(data)
	add_child(crate)
	crate.position = World.to3(p)
	for k in scaling.count(int(data.get("guard_zombies", 4))):
		_spawn_zombie("normal", p + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.5, 4.0), false)
	sfx.play_ui("warning", -2.0)
	alert(str(balance.get_value("alerts.supply", "보급품 투하")))


## 지붕 망보기: with someone up the ladder, the next horde's side is picked
## and called "night_posts.watch.warn_seconds" before it arrives.
func _tick_watch(delta: float) -> void:
	horde_warn_left = maxf(horde_warn_left - delta, 0.0)
	if horde_warn_left <= 0.0:
		horde_warn_at = Vector2.INF
	if _wave == null or _wave.entries.is_empty() or cycle.phase != DayNightCycle.Phase.NIGHT or not posts.watch_held():
		return
	var size := maxi(balance.i("night_group_size", 6), 1)
	if _spawned_this_night % size != 0:
		return
	var group := _spawned_this_night / size
	var due := float(_wave.entries[0]["time"]) - _night_elapsed
	var warn := balance.f("night_posts.watch.warn_seconds", 12.0)
	if _group_side.has(group) or due > warn:
		return
	var side := posts.horde_side(rng.randi_range(0, 3))
	_group_side[group] = side
	posts.stats["warned"] += 1
	posts.on_warned(side)
	var who := survivors[posts.board.holder("watch")].display_name
	horde_warn_at = _side_door(side)
	horde_warn_left = due + 6.0
	sfx.play_ui("warning", -4.0)
	var when := "바로 지금" if due < 1.0 else "%d초 뒤" % int(ceil(due))
	alert("망보기 %s: %s에서 무리가 온다! (%s)" % [who, NightPosts.SIDE_NAMES[side], when])


## Plane point to mark for a horde from [param side]: that side's opening of
## the night shelter, or the shelter wall on that side.
func _side_door(side: int) -> Vector2:
	var sh := posts.shelter if posts.shelter else world.safehouse
	for b in sh.barricades:
		if PostDirector.side_of(b.normal) == side:
			return b.center()
	var c := sh.center()
	var half := sh.rect.size * 0.5
	return c + [Vector2(0, -half.y), Vector2(0, half.y), Vector2(-half.x, 0), Vector2(half.x, 0)][side]


## Night zombies arrive in hordes of "night_group_size", each from one side.
func _spawn_wave_zombie(type: String) -> void:
	var group := _spawned_this_night / maxi(balance.i("night_group_size", 6), 1)
	_spawned_this_night += 1
	if not _group_side.has(group):
		_group_side[group] = posts.horde_side(rng.randi_range(0, 3))
		if posts.active() and not posts.watch_held():
			posts.stats["blind"] += 1
			toast("어딘가에서 무리가 몰려온다! 지붕에서 망보는 사람이 없다")
		else:
			toast("%s에서 무리가 몰려온다!" % NightPosts.SIDE_NAMES[_group_side[group]])
		var side_pos := [Vector2(world.size.x * 0.5, 0), Vector2(world.size.x * 0.5, world.size.y),
			Vector2(0, world.size.y * 0.5), Vector2(world.size.x, world.size.y * 0.5)]
		var toward: Vector2 = (side_pos[_group_side[group]] as Vector2).lerp(player.plane_pos(), 0.6)
		sfx.play("groan2", World.to3(toward), 4.0, 0.1)
		if _run_time >= _horde_sting_cd:
			_horde_sting_cd = _run_time + balance.f("music.horde_sting_gap", 25.0)
			sfx.play_sting("sting_horde", -3.0)
	_spawn_zombie(type, world.random_edge_point(rng, _group_side[group]), true)


func _spawn_day_zombies() -> void:
	var counts: Array = balance.get_value("day_zombies", [6])
	var n := scaling.count(int(counts[mini(cycle.night_index - 1, counts.size() - 1)]))
	n = int(round(n * twist.f("day_zombies")))
	var specials: Array = balance.get_value("day_specials", [])
	if not specials.is_empty():
		var today: Dictionary = specials[mini(cycle.night_index - 1, specials.size() - 1)]
		for type in today:
			for _i in scaling.count_of(str(type), int(today[type])):
				_spawn_zombie(str(type), world.random_open_point(rng, 15.0), false)
	# Zombies lurking inside the enterable buildings, dressed for the place.
	var lurk: Array = balance.get_value("loot.building_zombies", [0, 0])
	for sh in world.shelters:
		if sh.is_safehouse:
			continue
		var occupied := false
		for s in survivors:
			occupied = occupied or sh.has_point(s.plane_pos())
		if occupied:
			continue
		var lurkers := rng.randi_range(int(lurk[0]), int(lurk[1]))
		if sh.stash:
			lurkers += balance.i("map_shuffle.stash.lurkers", 3)
		var amb := balance.dict("ambush")
		var extra: Array = amb.get("extra_per_building", [0, 0])
		var hidden := rng.randi_range(int(extra[0]), int(extra[1])) if extra.size() == 2 else 0
		var total := (scaling.count(lurkers) if lurkers > 0 else 0) + hidden
		for i in total:
			var r := sh.rect.grow(-1.2)
			var p := Vector2(rng.randf_range(r.position.x, r.end.x), rng.randf_range(r.position.y, r.end.y))
			var z := _spawn_zombie("normal", p, false, sh.zombie_outfit)
			z.lurk_in = sh
			# Some lie over a body in the dark, waiting (매복).
			if i >= total - hidden or rng.randf() < float(amb.get("ratio", 0.0)):
				make_ambusher(z)
	var clustered := int(round(n * balance.f("day_zombie_cluster_ratio", 0.0)))
	for i in n:
		var p: Vector2
		if i < clustered and not world.loot_spots.is_empty():
			var spot := world.loot_spots[rng.randi_range(0, world.loot_spots.size() - 1)]
			p = spot.plane_pos() + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(2.0, 4.5)
			if world.is_blocked(p):
				p = world.random_open_point(rng, 13.0)
		else:
			p = world.random_open_point(rng, 13.0)
		_spawn_zombie("normal", p, false)


func _spawn_zombie(type: String, pos: Vector2, aggressive: bool, outfit: String = "") -> Zombie:
	var z := Zombie.new()
	_net_tag(z)
	z.setup(self, type, outfit)
	z.max_hp *= scaling.hp_mul
	z.hp = z.max_hp
	z.damage *= scaling.damage_mul
	z.position = World.to3(pos)
	z.aggressive = aggressive
	z.died.connect(_on_zombie_died)
	_zombie_layer.add_child(z)
	zombies.append(z)
	if sync:
		sync.on_spawned(z)
	return z


func _on_zombie_died(z: Zombie) -> void:
	zombies.erase(z)
	if sync:
		sync.on_died(z)
	if z.last_hit_by == player:
		run_kills[z.type] = int(run_kills.get(z.type, 0)) + 1
	if z.last_hit_by and is_instance_valid(z.last_hit_by):
		var kt := z.last_hit_by.kill_types
		kt[z.type] = int(kt.get(z.type, 0)) + 1
	if z == boss:
		_on_boss_died()
		return
	_drop_body(z)


## Leaves [param z]'s belongings on its body to be searched (좀비 소지품,
## see [ZombieLoot]); nothing when it carried nothing.
func _drop_body(z: Zombie) -> void:
	var defs := balance.dict("zombie_loot")
	var loot := ZombieLoot.roll(defs, z.outfit, rng)
	if not ZombieLoot.has_any(loot):
		return
	_body_seq += 1
	var b := BodyLoot.new()
	b.setup_body(_body_seq, "%s 좀비" % ZombieLoot.person(defs, z.outfit), loot, float(defs.get("lifetime", 70.0)))
	b.position = Vector3(z.global_position.x, 0.0, z.global_position.z)
	add_child(b)
	bodies.append(b)
	if z.last_hit_by == player:
		show_tip("body")
	var most := int(defs.get("max_bodies", 14))
	while bodies.size() > most:
		var old: BodyLoot = bodies.pop_front()
		if is_instance_valid(old):
			old.queue_free()


## Drops bodies that were searched or rotted away (host and friends).
func _prune_bodies() -> void:
	for k in range(bodies.size() - 1, -1, -1):
		var b := bodies[k]
		if not is_instance_valid(b):
			bodies.remove_at(k)
		elif b.gone():
			bodies.remove_at(k)
			b.queue_free()


func _on_survivor_down(s: Survivor) -> void:
	if s == player:
		inventory_open = false
	if s.grabbed_by:
		end_grab(s, "down")
	sfx.play(s.voice("down"), s.global_position, 2.0)
	s.down_report = explain_down(s)
	if s == player:
		down_report = s.down_report
		toast("쓰러진 이유: " + str(down_report.get("cause", "")))
	elif s.peer_id != 0:
		personal(s, "down", [s.down_report])
	if s != player:
		show_tip("downed")
	personal(s, "shake", [0.5])
	if supplies.use(s, "adrenaline"):
		s.self_revive_in = balance.f("survivor.adrenaline_seconds", 3.0)
		toast("%s 쓰러짐! 아드레날린 주사를 놓는다..." % s.display_name)
		return
	toast("%s 쓰러짐! %d초 안에 {k:interact} 길게 눌러 살리거나 {k:coop} 키로 업어 건물 안으로!" % [s.display_name,
		int(s.stats.bleed_seconds)])
	if s.is_bot:
		s.say("일으켜 줘!", Color("7dff8a"), 3.5)
	check_team_lost()


## Ends the run when nobody is left standing (downed or dead) and no
## adrenaline shot is coming.
func check_team_lost() -> void:
	if ended:
		return
	for o in survivors:
		if not o.stats.is_downed or (o.self_revive_in > 0.0 and not o.stats.is_dead):
			return
	_end(false)


## Spawns the zombie teammate [param s] turned into (변이): tougher than a
## normal one, with their name over it ("coop" turned_* numbers).
func spawn_turned(s: Survivor) -> Zombie:
	var d := balance.dict("coop")
	var z := _spawn_zombie("normal", s.plane_pos(), true)
	z.max_hp *= float(d.get("turned_hp_mul", 1.8))
	z.hp = z.max_hp
	z.damage *= float(d.get("turned_damage_mul", 1.3))
	CoopDirector.tag_turned(z, s, font)
	var near: Survivor = null
	for o in survivors:
		if not o.stats.is_downed and (near == null or o.plane_pos().distance_to(s.plane_pos()) < near.plane_pos().distance_to(s.plane_pos())):
			near = o
	if near:
		z.alert(near)
	return z


## Gives weapon [param id] to [param finder] or the teammate it helps most.
func offer_weapon(finder: Survivor, id: String, source: String = "loot") -> void:
	_offer_weapon(finder, id, source)


## Why [param s] went down, as {cause, tip} ([DeathReport] with the
## "death_report" rules and the zombie codex for names and tips).
func explain_down(s: Survivor) -> Dictionary:
	var defs := balance.dict("death_report")
	var names: Dictionary = (defs.get("names", {}) as Dictionary).duplicate()
	var tips := {}
	for z in balance.dict("codex").get("zombies", []):
		names[str(z.get("type", ""))] = str(z.get("name", ""))
		tips[str(z.get("type", ""))] = str(z.get("tip", ""))
	var me := s.plane_pos()
	var alone := true
	for o in survivors:
		if o != s and not o.stats.is_downed and o.plane_pos().distance_to(me) <= float(defs.get("alone_radius", 8.0)):
			alone = false
	var breached := false
	var sh := world.shelter_at(me)
	if sh == null:
		sh = night_shelter_for(s)
	for b in sh.barricades:
		if not b.state.is_intact():
			breached = true
	var night := cycle.phase == DayNightCycle.Phase.NIGHT
	var facts := {"by": s.down_cause(), "night": night, "outside": world.shelter_at(me) == null,
		"spotted": s.stealth.spotted, "alone": alone and survivors.size() > 1, "breached": breached and night,
		"had_antidote": supplies.have(s, "antidote") > 0, "had_med": supplies.have(s, "med") > 0}
	return DeathReport.explain(facts, defs.get("rules", []), names, tips)


## Adds screen shake for an event at [param pos], fading with distance.
func shake_at(pos: Vector3, amount: float) -> void:
	var d := World.to2(pos).distance_to(_cam_target)
	fx.shake(amount * clampf(1.0 - d / 28.0, 0.0, 1.0))


## A zombie hit [param s] from plane direction [param dir].
func on_survivor_hit(s: Survivor, dir: Vector2) -> void:
	fx.blood(s.global_position + Vector3(0, 1.1, 0), World.to3(dir), 6, Color("8a1a1a"))
	s.flinch(dir)
	sfx.play(s.voice("hurt"), s.global_position, 0.0 if s == player else -6.0, 0.15)
	sfx.play("flesh", s.global_position, -4.0 if s == player else -10.0, 0.15)
	personal(s, "shake", [0.3])
	personal(s, "punch", [0.04])
	personal(s, "hurt", [0.7])


## Lays [param z] down over a body (dark stain under it) until someone comes
## close ([method Zombie.make_dormant]).
func make_ambusher(z: Zombie) -> void:
	z.make_dormant()
	fx.stain(z.global_position + Vector3(0.3, 0, 0.2), 0.7, Color("3a0808"))


## [param z] grabbed [param s] after a lunge (붙잡힘): [param s] is held until
## they struggle free (Space) or a teammate hits [param z] ([method end_grab]).
func start_grab(z: Zombie, s: Survivor) -> void:
	if s.grabbed_by != null or s.grab_immune > 0.0 or s.stats.is_downed or z.grabbing != null or z.hp <= 0.0:
		return
	if s.carrying:
		coop.put_down(s)
	s.boosting = false
	var defs := balance.dict("grab")
	s.grabbed_by = z
	s.grab = GrabHold.from_defs(defs)
	z.grabbing = s
	fear_stats["grabs"] += 1
	sfx.play("grab", s.global_position + Vector3(0, 1.2, 0), 3.0, 0.1)
	personal(s, "sting", ["sting_grab", -1.0])
	personal(s, "shake", [0.55])
	personal(s, "punch", [0.08])
	personal(s, "hurt", [1.0])
	s.say(str(defs.get("call_text", "붙잡혔어! 떼어줘!")), Color("ff6a5a"), 2.4)
	if s == player:
		show_tip("grab")


## Ends [param s]'s hold. [param why]: "struggle" (broke free), "helped" (a
## teammate [param by] hit the zombie), "down". The zombie is shoved off,
## staggers, and [param s] cannot be grabbed again for a moment.
func end_grab(s: Survivor, why: String, by: Survivor = null) -> void:
	var z := s.grabbed_by
	s.grabbed_by = null
	s.grab = null
	var defs := balance.dict("grab")
	s.grab_immune = float(defs.get("regrab_immunity", 2.0))
	if z and is_instance_valid(z):
		z.grabbing = null
		if z.hp > 0.0 and why != "down":
			z.shove(s.plane_pos().direction_to(z.plane_pos()), float(defs.get("escape_push", 4.0)),
				float(defs.get("escape_stun", 0.9)))
	if why == "down":
		return
	fear_stats["struggled" if why == "struggle" else "helped"] += 1
	sfx.play("shove", s.global_position + Vector3(0, 1.0, 0), 0.0, 0.15)
	if why == "struggle":
		personal(s, "dmg", [s.global_position + Vector3(0, 2.1, 0), 0.0, false, "뿌리쳤다!"])
	elif by and by != s:
		personal(s, "toast", ["%s이(가) 좀비를 떼어냈다!" % by.display_name])
		personal(by, "dmg", [s.global_position + Vector3(0, 2.1, 0), 0.0, false, "떼어냈다!"])


## A held survivor is bitten (each [GrabHold] bite).
func on_grab_bite(s: Survivor, z: Zombie) -> void:
	var dmg := z.damage * zombie_phase_mul("damage") * balance.f("grab.bite_damage_mul", 0.6)
	s.take_zombie_hit(dmg, z.plane_pos().direction_to(s.plane_pos()), z.type)
	sfx.play("bite", s.global_position + Vector3(0, 1.4, 0), 2.0, 0.15)
	fx.blood(s.global_position + Vector3(0, 1.4, 0), Vector3.UP, 10, Color("8a1a1a"))


## A [member Zombie.dormant] zombie rose at [param s]: a shriek, a jolt.
func on_ambush(z: Zombie, s: Survivor) -> void:
	fear_stats["ambushes"] += 1
	sfx.play("shriek", z.global_position + Vector3(0, 1.4, 0), 6.0, 0.08)
	shake_at(z.global_position, 0.35)
	if s:
		personal(s, "sting", ["sting_ambush", 0.0])
		personal(s, "hurt", [0.35])
		if s == player:
			show_tip("ambush")


## Far-off sounds of a dying city now and then (a scream, a siren, a crash),
## and the local player's fear: heartbeat, breathing edges, drained colour.
func _tick_dread(delta: float) -> void:
	if fear == null:
		fear = FearMeter.from_defs(balance.dict("fear"))
		_amb_rng.randomize()
	var night := is_night()
	var amb := balance.dict("ambience")
	_amb_in -= delta
	if _amb_in <= 0.0 and not in_menu() and not ended:
		var lo := float(amb.get("min_seconds", 14.0))
		var hi := float(amb.get("max_seconds", 34.0))
		_amb_in = _amb_rng.randf_range(lo, hi) * (float(amb.get("night_mul", 0.6)) if night else 1.0)
		var sounds: Array = amb.get("sounds", [])
		if not sounds.is_empty():
			var at := _cam_target + Vector2.from_angle(_amb_rng.randf() * TAU) * float(amb.get("distance", 30.0))
			sfx.play_local(str(sounds[_amb_rng.randi_range(0, sounds.size() - 1)]), World.to3(at, 3.0), 4.0, 0.12)
	var dists := []
	var p := player.plane_pos()
	var r := fear.radius
	for z in zombies:
		if z.dormant or z.state == Zombie.State.WANDER:
			continue
		var d := z.plane_pos().distance_to(p)
		if d <= r and (z.target == player or net_puppet or d < 3.0):
			dists.append(d)
	var alive := not player.stats.is_downed and not ended and not in_menu()
	var level := fear.update(dists if alive else [], player.stats.hp / maxf(player.stats.max_hp, 1.0),
		night and alive, alive and player.is_grabbed(), delta)
	var f := balance.dict("fear")
	var hb := lerpf(float(f.get("heartbeat_db_min", -30.0)), float(f.get("heartbeat_db_max", -1.0)), level)
	sfx.set_loop_volume("heartbeat", hb if level > 0.1 else -80.0, delta)
	sfx.set_loop_pitch("heartbeat", fear.heart_rate())
	if look:
		look.fear = level


## Called by a screamer: nearby zombies hunt its target, and more arrive.
func on_scream(z: Zombie) -> void:
	var r := float(balance.dict("zombies.screamer").get("scream_radius", 16.0))
	for o in zombies:
		if o != z and o.plane_pos().distance_to(z.plane_pos()) <= r:
			o.alert(z.target)
	for _i in scaling.count(int(balance.dict("zombies.screamer").get("scream_spawn", 2))):
		_spawn_zombie("normal", world.random_edge_point(rng), true).alert(z.target)
	toast("비명 좀비가 소리를 질렀다! 좀비가 몰려온다")


## A noise at plane point [param pos] (gunshot, chainsaw, firework):
## wandering zombies within [param radius] hunt [param source] (when given),
## and [param amount] goes on the noise meter. A full meter brings a horde.
func make_noise(pos: Vector2, radius: float, amount: float, source: Survivor) -> void:
	if source and amount > 0.0:
		add_stealth(source, radius / maxf(balance.f("stealth.loud_radius", 12.0), 0.1))
	if source:
		for z in zombies:
			if z.state == Zombie.State.WANDER and z.plane_pos().distance_to(pos) <= radius:
				z.alert(source)
	if noise.add(amount):
		_noise_horde(pos, source)


## A horde that heard the noise at [param pos] comes in from the nearest edge.
func _noise_horde(pos: Vector2, source: Survivor) -> void:
	var data := balance.dict("noise")
	var n := float(data.get("horde_size", 6))
	if cycle.phase == DayNightCycle.Phase.NIGHT:
		n *= float(data.get("night_horde_mul", 0.5))
	var count := scaling.count(roundi(n))
	var dists := [pos.y, world.size.y - pos.y, pos.x, world.size.x - pos.x]
	var side := 0
	for k in 4:
		if dists[k] < dists[side]:
			side = k
	noise_hordes += 1
	for k in count:
		var type := "runner" if rng.randf() < float(data.get("horde_runner_ratio", 0.0)) else "normal"
		var z := _spawn_zombie(type, world.random_edge_point(rng, side), true)
		if source:
			z.alert(source)
	sfx.play("horde", World.to3(pos.lerp(world.size * 0.5, 0.3)), 6.0, 0.05)
	sfx.play_ui("warning", -4.0)
	alert(str(balance.get_value("alerts.noise", "소음을 듣고 좀비가 몰려온다!")))


## [param s] throws a [param kind] (molotov, decoy) at plane point [param at]
## if the stash has one. Returns true when thrown.
func throw_item(s: Survivor, kind: String, at: Vector2) -> bool:
	if s.stats.is_downed or not supplies.use(s, kind):
		return false
	var me := s.plane_pos()
	var reach := balance.f("throwables.range", 11.0)
	var to := me + (at - me).limit_length(reach)
	var t := Throwable.new()
	add_child(t)
	t.setup(self, kind, me + s.aim_dir * 0.4, to)
	sfx.play("swing", s.global_position, -2.0, 0.1)
	if net and net.is_host():
		net.send_msg("throw", [kind, me + s.aim_dir * 0.4, to])
	return true


## [param s] is standing in fire this frame.
func on_burned(s: Survivor) -> void:
	if s.is_bot:
		return
	personal(s, "hurt", [0.35])
	_tip_for(s, "fire")
	if _gas_toast <= 0.0:
		_gas_toast = 4.0
		personal(s, "toast", ["앗 뜨거! {k:roll} 키로 굴러서 불을 꺼라"])


## How well fire burns today: the weather's "fire" multiplier outdoors
## (폭우 0.6: shorter reach, sooner out), 1 underground.
func fire_mul() -> float:
	return 1.0 if world.indoor else weather.mul("fire")


## Host: leaves fire burning on the ground at plane point [param at] (radius
## [param r]) for [param seconds]; zombies and survivors walking through it
## burn ("fire.ground_*"). Every screen draws it ([method Fx.ground_fire]).
func add_fire_patch(at: Vector2, r: float, seconds: float, by: Survivor) -> void:
	if seconds <= 0.0:
		return
	for p in fire_patches:
		if (p["at"] as Vector2).distance_to(at) < r * 0.6:
			# Re-lit where it already burns: just keep it going.
			p["t"] = maxf(float(p["t"]), seconds)
			fx.ground_fire(World.to3(at), r, seconds)
			return
	if fire_patches.size() >= int(balance.f("fire.ground_max", 24.0)):
		fire_patches.pop_front()
	fire_patches.append({"at": at, "r": r, "t": seconds, "by": by})
	fx.ground_fire(World.to3(at), r, seconds)


func _tick_fire_patches(delta: float) -> void:
	if fire_patches.is_empty():
		return
	var zdps := balance.f("fire.ground_zombie_dps", 12.0)
	var sdps := balance.f("fire.ground_survivor_dps", 5.0)
	var ignite := balance.f("fire.ground_ignite_seconds", 2.0) * fire_mul()
	for p in fire_patches:
		p["t"] = float(p["t"]) - delta
		var at: Vector2 = p["at"]
		var r := float(p["r"])
		var by: Survivor = p["by"] if is_instance_valid(p["by"]) else null
		for z: Zombie in zombies.duplicate():
			if z.plane_pos().distance_to(at) <= r + z.radius:
				z.burn(zdps * delta, ignite, by)
		for s in survivors:
			if not s.stats.is_downed and s.plane_pos().distance_to(at) <= r:
				s.take_fire(sdps * delta)
	fire_patches = fire_patches.filter(func(p: Dictionary) -> bool: return float(p["t"]) > 0.0)


## Rolls today's weather from the region's weights (or --weather=ID) and
## announces it. Rain and fog last through the night after.
func _roll_weather() -> void:
	var kinds := balance.dict("weather.kinds")
	var id := str(_args["weather"]) if _args.has("weather") else Weather.pick(region.get("weather", {"clear": 1}), kinds, rng)
	weather = Weather.of(id, kinds)
	if world.indoor:
		weather = Weather.of("clear", kinds)
	if _rain:
		_rain.emitting = weather.is_raining()
	if not world.indoor:
		toast("오늘 날씨: %s · %s" % [weather.label(), weather.data.get("note", "")])


## True during the night phase (zombies fast and strong, stealth rules).
func is_night() -> bool:
	return cycle.phase == DayNightCycle.Phase.NIGHT


## Day/night zombie multiplier for [param key] ("speed", "damage").
func zombie_phase_mul(key: String) -> float:
	return float(_phase_muls.get(key, 1.0))


## Advances [param s]'s night meter for [param delta] seconds (called by the
## survivor every frame after moving). Zombies within touching distance fill
## it fast; when it fills, zombies around come for [param s].
func tick_stealth(s: Survivor, delta: float) -> void:
	if not is_night() or s.stats.is_downed:
		return
	var r := balance.f("stealth.contact_radius", 1.6)
	var me := s.plane_pos()
	var contacts := 0
	if world.shelter_at(me) != null:
		# Holed up: the horde knows anyway, so the meter just settles.
		s.stealth.tick(delta, "still")
		return
	if s == player:
		_night_out += delta
	var lit := 0
	var beam := balance.f("stealth.beam_range", 7.0)
	var cos_half := cos(deg_to_rad(balance.f("stealth.beam_degrees", 24.0)))
	var aim := s.aim_dir.normalized()
	for z in zombies:
		if absf(z.global_position.x - s.global_position.x) <= r + z.radius and me.distance_to(z.plane_pos()) <= r + z.radius:
			contacts += 1
		elif s.flashlight_on and absf(z.global_position.x - s.global_position.x) <= beam:
			var to := z.plane_pos() - me
			if to.length() <= beam and to.normalized().dot(aim) >= cos_half:
				lit += 1
	var motion := s.motion
	if motion == "still" and s.is_searching():
		motion = "walk"
	if s.stealth.tick(delta, motion, contacts, weather.mul("fill_mul"), s.flashlight_on, lit):
		_on_spotted(s)
	if s.stealth.spotted:
		_reveal_cd[s] = float(_reveal_cd.get(s, 0.0)) - delta
		if float(_reveal_cd[s]) <= 0.0:
			_reveal_cd[s] = 0.5
			_reveal(s)


## Adds a chunk to [param s]'s night meter (a swing, a gunshot).
func add_stealth(s: Survivor, amount: float) -> void:
	if is_night() and s and not s.stats.is_downed and s.stealth.add(amount):
		_on_spotted(s)


func _on_spotted(s: Survivor) -> void:
	spotted_count += 1
	if s == player:
		_night_spotted_me = true
	_reveal_cd[s] = 0.5
	_reveal(s)
	if not s.is_bot:
		personal(s, "ui", ["warning", -6.0])
		personal(s, "sting", ["sting_spotted", -4.0])
		if world.shelter_at(s.plane_pos()) == null:
			personal(s, "toast", ["들켰다! 멈춰 서거나 {k:walk} 키로 걸어서 따돌려라"])
	elif s.is_bot:
		s.say("들켰어!", Color("ff7a5a"))


## Zombies around a spotted [param s] come for them.
func _reveal(s: Survivor) -> void:
	var rr := balance.f("stealth.reveal_radius", 13.0)
	var me := s.plane_pos()
	for z in zombies:
		if z.target_locked or z.state != Zombie.State.WANDER:
			continue
		if z.plane_pos().distance_to(me) <= rr:
			z.alert(s)


## Text, colour, reply and seconds of team call [param kind] ([TeamCall]).
func call_info(kind: String) -> Dictionary:
	return TeamCall.info(balance.dict("calls"), kind)


## Gives the bots team call [param kind] at [param pos] on behalf of
## [param by] without [param by] shouting it (a bot's ask was answered yes,
## [BotVoice]). Everyone hears it: the bot that asked passes it on.
func order_bots(kind: String, pos: Vector2, by: Survivor) -> void:
	var p := call_info(kind)
	ping_kind = kind
	ping_by = by
	ping_heard = 0xF
	ping_pos = by.plane_pos() if kind in TeamCall.WITH_CALLER else pos
	ping_time_left = float(p["seconds"])
	_ping_mat.albedo_color = Color(Color(str(p["color"])), 0.7)


## What a quick ping at [param pos] means: 위험! near a zombie, 여기 물자
## 있어! near supplies (a loot spot with loot, a body, a supply crate), else
## 저쪽으로 가자!
func auto_ping_kind(pos: Vector2) -> String:
	for z in zombies:
		if z.plane_pos().distance_to(pos) <= 2.5:
			return "danger"
	for spot in all_loot_spots():
		if spot.has_loot() and spot.plane_pos().distance_to(pos) <= 2.0:
			return "ammo"
	for c in [crate, event_crate]:
		if c and is_instance_valid(c) and World.to2(c.global_position).distance_to(pos) <= 2.5:
			return "ammo"
	return "here"


## [param by] calls [param kind] at plane point [param pos] ("auto" picks
## one, see [method auto_ping_kind]; the kinds are [TeamCall]'s). The caller
## says it, a teammate answers, and bots act on it: walk there, come along,
## wait, follow, or bring a med for 치료해줘. 각자 움직여 cancels the call.
func set_ping(pos: Vector2, kind: String = "auto", by: Survivor = null) -> void:
	if by == null:
		by = player
	guide_did(by, "ping")
	if kind == "auto" or not TeamCall.is_call(kind):
		kind = auto_ping_kind(pos)
	var p := call_info(kind)
	var col := Color(str(p["color"]))
	by.say(str(p["text"]), col)
	sfx.play_ui("ping", -6.0)
	toast("%s: %s" % [by.display_name, p["text"]])
	pings_sent += 1
	if kind == "heal":
		_call_heal(by, p)
		return
	if kind == "free":
		ping_time_left = 0.0
		ping_kind = "free"
		_bot_reply(by, str(p["reply"]))
		return
	if kind in ["hold", "here"] and posts.order_at(pos, by, coop.reach_mask(by)):
		return
	ping_kind = kind
	ping_by = by
	ping_heard = coop.reach_mask(by)
	ping_pos = by.plane_pos() if kind in TeamCall.WITH_CALLER else pos
	ping_time_left = float(p["seconds"])
	_ping_mat.albedo_color = Color(col, 0.7)
	_bot_reply(by, str(p["reply"]))


## The first standing bot other than [param by] says [param text].
func _bot_reply(by: Survivor, text: String) -> void:
	for s in survivors:
		if s != by and s.is_bot and not s.stats.is_downed:
			s.say(text, Color("dfe6ee"), 1.8)
			return


## 치료해줘 from [param by]: the closest standing bot brings a med, or says
## there is none. People see the call and can treat [param by] by holding
## interact on them.
func _call_heal(by: Survivor, p: Dictionary) -> void:
	heal_by = by
	heal_time_left = float(p["seconds"])
	var bots: Array[Survivor] = []
	var at: Array = []
	for s in survivors:
		if s != by and s.is_bot and not s.stats.is_downed:
			bots.append(s)
			at.append(s.plane_pos())
	var meds := 0
	for o in bots:
		meds = maxi(meds, supplies.have(o, "med"))
	var k := TeamCall.pick_healer(by.plane_pos(), at, meds)
	heal_healer = bots[k] if k >= 0 else null
	if heal_healer:
		heal_healer.say(str(p["reply"]), Color("ffc0e6"), 2.0)
	elif not bots.is_empty():
		bots[0].say(str(balance.get_value("calls.no_med_reply", "약이 없어!")), Color("ff9a8a"), 2.2)


func _tick_heal_call(delta: float) -> void:
	if heal_time_left <= 0.0:
		return
	heal_time_left = maxf(heal_time_left - delta, 0.0)
	if heal_by == null or not is_instance_valid(heal_by) or heal_by.stats.is_downed \
			or (heal_by.stats.hp >= heal_by.stats.max_hp - 5.0 and not heal_by.stats.infected):
		heal_time_left = 0.0
	if heal_time_left <= 0.0:
		heal_by = null
		heal_healer = null


## True while [param s] has an open 치료해줘 call.
func wants_heal(s: Survivor) -> bool:
	return heal_time_left > 0.0 and heal_by == s


## [param healer] treated [param patient] (see [method Survivor.treat]).
func on_treated(healer: Survivor, patient: Survivor) -> void:
	toast("%s → %s 치료했다" % [healer.display_name, patient.display_name])
	patient.say("고마워!", Color("ffc0e6"), 1.8)
	if patient == heal_by:
		heal_time_left = 0.0
		heal_by = null
		heal_healer = null


## Shows a short message in the HUD log (online: on everyone's screen).
func toast(msg: String) -> void:
	if _args.has("net-log"):
		print("[toast] ", msg)
	if net and net.is_host() and _running():
		net.send_msg("toast", [msg])
	if _hud:
		_hud.push_message(msg)


## Shows a 재난문자-style alert banner (online: on everyone's screen).
func alert(msg: String) -> void:
	if _args.has("net-log") and msg != "":
		print("[alert] ", msg)
	if net and net.is_host() and _running() and msg != "":
		net.send_msg("alert", [msg])
	if _hud and msg != "":
		_hud.show_alert(msg)


## True while an alert banner is still on screen.
func alert_showing() -> bool:
	return _hud != null and _hud.alert_left() > 0.0


## Formats a list of found items in Korean ("음식 2, 판자 1").
static func items_text(items: Array[String]) -> String:
	if items.is_empty():
		return "아무것도 없음"
	var names := ITEM_NAMES
	var counts := {}
	for it in items:
		counts[it] = int(counts.get(it, 0)) + 1
	var parts: Array[String] = []
	for k in counts:
		parts.append("%s %d" % [names.get(k, k), counts[k]])
	return ", ".join(parts)


func _end(p_won: bool) -> void:
	if ended:
		return
	ended = true
	if _args.has("autoplay"):
		print("END t=%d night=%d won=%s" % [int(_run_time), cycle.night_index, p_won])
	won = p_won
	if not p_won and down_report.is_empty() and player.stats.is_downed:
		down_report = explain_down(player)
	if won and profile:
		_grant_blueprint("%s을(를) 지나며" % region.get("name", ""), balance.i("blueprints.region", 1))
	_award_xp()
	_hud.show_results(p_won)
	ended_run.emit(p_won)
	if net and net.is_host():
		if sync:
			sync.flush()
		var per: Array = []
		for s in survivors:
			per.append({"kills": s.stats.kills, "revives": s.stats.revives_given, "rescues": s.stats.rescues,
				"crafted": s.stats.items_crafted, "found": s.stats.items_found, "kill_types": s.kill_types,
				"report": s.down_report})
		net.send_msg("end", [p_won, per, boss_kills, pings_sent])


## Spawns the boss 거인 at plane point [param at].
func spawn_boss(at: Vector2) -> Boss:
	show_tip("boss")
	if boss and is_instance_valid(boss):
		return boss
	var b := Boss.new()
	_net_tag(b)
	b.setup_boss(self)
	b.max_hp *= scaling.boss_hp_mul * journey.mul("boss_hp")
	b.hp = b.max_hp
	b.damage *= scaling.damage_mul
	b.position = World.to3(at)
	b.died.connect(_on_zombie_died)
	_zombie_layer.add_child(b)
	zombies.append(b)
	boss = b
	if sync:
		sync.on_spawned(b)
	sfx.play_ui("warning", -4.0)
	sfx.play_sting("sting_boss", 0.0)
	sfx.play("scream", World.to3(at), 8.0, 0.05)
	alert("[재난문자] 대형 변이체 '%s' 출현! 한 사람만 집요하게 노립니다." % balance.get_value("boss.name", "거인"))
	toast("거인은 한 명만 노린다(빨간 화살표). 등 뒤 빨간 혹을 치면 2배!")
	toast("빨간 원·빨간 길이 보이면 {k:roll} 키로 굴러서 피해라")
	return b


## The boss roared: zombies come from the edges toward its target.
func on_boss_roar(b: Boss) -> void:
	var t := b.target_survivor()
	for _i in scaling.count(balance.i("boss.summon_count", 3)):
		var z := _spawn_zombie("normal", world.random_edge_point(rng), true)
		if t:
			z.alert(t)
	sfx.play("scream", b.global_position, 6.0, 0.05)
	fx.scream_ring(b.global_position)
	toast("거인이 울부짖었다! 좀비가 몰려온다")


## The boss is badly hurt and enraged.
func on_boss_rage(_b: Boss) -> void:
	sfx.play_ui("warning", -2.0)
	toast("거인이 분노했다! 더 빠르고 더 자주 내려찍는다")


## The boss announced its next target [param next].
func on_boss_warn(_b: Boss, next: Survivor) -> void:
	if next == null:
		return
	sfx.play_ui("warning", -8.0)
	if not next.is_bot:
		personal(next, "toast", ["곧 거인이 나를 노린다! 준비해라"])
	if next.is_bot or net:
		toast("곧 거인이 %s을(를) 노린다 (노란 화살표)" % next.display_name)
		next.say("거인이 날 노려! 뒤를 쳐!", Color("ffb347"))


## The boss now hunts [param t].
func on_boss_target(_b: Boss, t: Survivor) -> void:
	if t:
		toast("거인의 표적: %s" % (t.display_name if net or t != player else "나!"))


func _on_boss_died() -> void:
	boss_kills += 1
	var drops := balance.dict("boss.drops")
	var parts: Array[String] = []
	for item in drops:
		for k in int(drops[item]):
			parts.append(str(item))
	# Its belongings stay on the street: someone has to go and pick them up.
	supplies.drop_pile(boss.plane_pos() if boss and is_instance_valid(boss) else player.plane_pos(), parts)
	sfx.play_ui("revive", 2.0)
	fx.shake(0.6)
	alert("거인을 쓰러뜨렸다! 몸에서 %s" % Game.items_text(parts))
	boss = null
	_grant_blueprint("거인의 몸에서", balance.i("blueprints.boss", 1))


## Starts the first-run guide when this player has never finished it (or
## with `--tutorial`). Tips show in real runs and with `--tutorial`.
func _start_guide() -> void:
	var demo := _autoplay or _args.has("idle") or _args.has("night") or _args.has("shots") or _args.has("class")
	var forced := _args.has("tutorial")
	_tips_on = forced or (not demo and Journey.current == null) or (Journey.current != null and _save_enabled)
	if forced or (not demo and Journey.current == null and not roster.tutorial_done):
		guide = Tutorial.from_defs(balance.dict("tutorial"), roster.tips_seen)
		guide.step_done.connect(func(_st: Dictionary) -> void:
			sfx.play_ui("pickup", 0.0))
		guide.finished.connect(func() -> void:
			roster.tutorial_done = true
			if _save_enabled:
				SaveStore.save_roster(roster)
			if not guide.skipped:
				sfx.play_ui("revive", -2.0)
				toast("안내 끝! 이제 동료들과 살아남자"))
	_guide_from = player.plane_pos()
	_guide_weapon = player.weapon
	if settings.layout_changed:
		# Saved before the key layout changed: say once what moved.
		settings.layout_changed = false
		settings.save_file()
		alert("키 배치가 바뀌었다! {k:help} 키를 누르고 있으면 전체 조작이 보인다")
		toast("먹기 {k:eat} · 약 {k:use_med} · 해독제 {k:use_antidote} · 손전등 {k:flashlight} · 업기·담 넘기 {k:coop} · 부르기 휠 {k:ping} 길게")


## The player ([param s]) did [param action] (for the first-run guide).
func guide_did(s: Survivor, action: String) -> void:
	if guide and s == player and not (_autoplay and s.is_bot):
		guide.did(action)
	elif s.peer_id != 0 and net and net.is_host():
		personal(s, "guide", [action])


## Shows tip [param id] (bottom centre) the first time it comes up.
func show_tip(id: String) -> void:
	if net and net.is_host() and not id in ["infected", "hungry", "gas", "fire"]:
		net.send_msg("tip", [id])
	if not _tips_on:
		return
	var seen: Array[String] = roster.tips_seen
	if guide:
		seen = guide.seen
	if seen.has(id):
		return
	var text := str((balance.dict("tutorial").get("tips", {}) as Dictionary).get(id, ""))
	if text == "":
		return
	seen.append(id)
	if tip_time > 2.0:
		_tip_queue.append(text)
	else:
		_show_tip_text(text)
	if _save_enabled:
		SaveStore.save_roster(roster)


func _show_tip_text(text: String) -> void:
	tip_text = text
	tip_time = balance.f("tutorial.tip_seconds", 7.0)
	sfx.play_ui("ping", -6.0)


func _tick_guide(delta: float) -> void:
	tip_time = maxf(tip_time - delta / maxf(Engine.time_scale, 0.01), 0.0)
	if tip_time <= 0.0 and not _tip_queue.is_empty():
		_show_tip_text(_tip_queue.pop_front())
	meet_time = maxf(meet_time - delta / maxf(Engine.time_scale, 0.01), 0.0)
	if meet_time <= 0.0 and not _meet_queue.is_empty():
		_show_meet(_meet_queue.pop_front())
	_meet_acc += delta
	if _tips_on and _meet_acc >= 0.25:
		_meet_acc = 0.0
		_check_meet()
	if guide == null or guide.is_done():
		return
	if _guide_from != Vector2.INF and player.plane_pos().distance_to(_guide_from) > 3.0:
		guide.did("move")
	if player.weapon != _guide_weapon:
		_guide_weapon = player.weapon
		guide.did("switch")
	if player.stats.hunger < player.stats.max_hunger * 0.3:
		show_tip("hungry")


## The first time the player sees a kind of zombie up close, a card names it
## and says how to deal with it (from the codex). Once per save.
func _check_meet() -> void:
	if _run_time < balance.f("tutorial.meet_after_seconds", 6.0):
		return  # Let the opening alert and the first step land first.
	var seen: Array[String] = guide.seen if guide else roster.tips_seen
	var r2 := pow(balance.f("tutorial.meet_radius", 13.0), 2)
	var me := player.plane_pos()
	for z in zombies:
		if not is_instance_valid(z) or z.type == "boss" or seen.has("meet_" + z.type):
			continue
		if z.plane_pos().distance_squared_to(me) > r2:
			continue
		seen.append("meet_" + z.type)
		for c in balance.dict("codex").get("zombies", []):
			if str(c.get("type", "")) == z.type:
				var card := {"title": str(c.get("name", "")), "desc": str(c.get("desc", "")), "tip": str(c.get("tip", "")), "type": z.type}
				if meet_time > 1.0:
					_meet_queue.append(card)
				else:
					_show_meet(card)
		if _save_enabled:
			SaveStore.save_roster(roster)


func _show_meet(card: Dictionary) -> void:
	meet_card = card
	meet_time = balance.f("tutorial.meet_seconds", 6.0)
	sfx.play_ui("warning", -8.0)


## Nightfall: carried furniture goes into the building the team sleeps in.
func _set_up_furniture() -> void:
	if kit.pending.is_empty():
		return
	var sh := world.shelter_at(player.plane_pos())
	if sh == null:
		sh = night_shelter_for(player)
	var placed := kit.set_up(sh.name)
	for piece in placed:
		_build_furniture(sh, piece)
	if not placed.is_empty():
		var names: Array[String] = []
		for piece in placed:
			names.append(recipes.display_name(piece))
		toast("%s에 %s을(를) 놓았다" % [sh.name, ", ".join(names)])
		if placed.has("generator"):
			toast("발전기: {k:power} 키로 켜면 환해지고 바리케이드에 전기가 흐른다. 대신 소리가 좀비를 부른다")
			if _args.has("power"):
				stash.add("fuel", 1)
				toggle_generator()


## True when furniture [param piece] stands in shelter [param shelter_name].
func has_furniture(shelter_name: String, piece: String) -> bool:
	return _kit_nodes.has(shelter_name + ":" + piece)


## Builds the look of [param piece] in [param sh] (also for a friend's mirror).
func build_furniture(sh: Shelter, piece: String) -> void:
	_build_furniture(sh, piece)


## Furniture meshes in a corner of [param sh] (look only; rules are in [member kit]).
func _build_furniture(sh: Shelter, piece: String) -> void:
	var r := sh.rect.grow(-sh.wall - 0.9)
	var root := Node3D.new()
	add_child(root)
	match piece:
		"bed":
			root.position = World.to3(Vector2(r.position.x + 0.5, r.position.y + 1.0))
			world.box(Vector3(1.0, 0.3, 2.0), Vector3(0, 0.2, 0), Color("6a4a30"), 0.8, root)
			world.box(Vector3(0.92, 0.16, 1.9), Vector3(0, 0.42, 0), Color("c8c0b0"), 0.95, root)
			world.box(Vector3(0.6, 0.12, 0.35), Vector3(0, 0.55, -0.72), Color("e8e4dc"), 0.95, root)
			world.box(Vector3(0.94, 0.06, 1.1), Vector3(0, 0.52, 0.35), Color("3d6a8a"), 0.95, root)
		"generator":
			root.position = World.to3(Vector2(r.end.x - 0.5, r.position.y + 0.6))
			world.box(Vector3(1.0, 0.7, 0.7), Vector3(0, 0.4, 0), Color("c8a020"), 0.5, root)
			world.box(Vector3(1.1, 0.08, 0.8), Vector3(0, 0.05, 0), Color("2a2a2a"), 0.6, root)
			world.box(Vector3(0.5, 0.3, 0.02), Vector3(0, 0.45, 0.36), Color("1a1a1a"), 0.6, root)
			world.box(Vector3(0.1, 0.4, 0.1), Vector3(0.38, 0.9, -0.2), Color("505050"), 0.4, root)
			var lamp := world.box(Vector3(0.08, 0.08, 0.02), Vector3(-0.35, 0.6, 0.36), Color("40ff60"), 0.4, root)
			lamp.set_meta("lamp", true)
			root.set_meta("lamp", lamp)
		"bench":
			root.position = World.to3(Vector2(r.position.x + 0.9, r.end.y - 0.4))
			world.box(Vector3(1.4, 0.08, 0.6), Vector3(0, 0.8, 0), Color("6a6f78"), 0.4, root)
			for dx in [-0.6, 0.6]:
				world.box(Vector3(0.08, 0.8, 0.5), Vector3(dx, 0.4, 0), Color("3a3d44"), 0.5, root)
			world.box(Vector3(0.18, 0.18, 0.3), Vector3(-0.4, 0.93, 0), Color("2e5a9a"), 0.5, root)
			world.box(Vector3(0.6, 0.04, 0.05), Vector3(0.25, 0.86, 0.1), Color("9aa0a8"), 0.3, root)
	_kit_nodes[sh.name + ":" + piece] = root


## Dawn: whoever slept in a building with a bed heals; a bench fixes weapons.
func _furniture_morning() -> void:
	var defs := balance.dict("shelter_kit")
	var healed := 0
	var fixed := 0
	for s in survivors:
		if s.stats.is_downed:
			continue
		var sh := world.shelter_at(s.plane_pos())
		if sh == null:
			continue
		var m := kit.morning(sh.name, defs)
		if float(m["heal_ratio"]) > 0.0:
			s.stats.heal(s.stats.max_hp * float(m["heal_ratio"]))
			healed += 1
		if float(m["repair_ratio"]) > 0.0:
			for slot in ["melee", "gun"]:
				if s.loadout.wear.has(slot):
					var mx := s.loadout.max_durability(s.loadout.in_slot(slot), s.loadout.grade_of(slot))
					s.loadout.wear[slot] = minf(float(s.loadout.wear[slot]) + mx * float(m["repair_ratio"]), mx)
			fixed += 1
	kit.dawn()
	if healed > 0:
		toast("침대에서 푹 잤다: %d명 체력 회복" % healed)
	if fixed > 0:
		toast("밤새 정비대에서 무기를 손봤다: %d명 내구도 회복" % fixed)


## B: switches the generator of the building [param s] (default: the
## player) is in on or off.
func toggle_generator(s: Survivor = null) -> void:
	if s == null:
		s = player
	var sh := world.shelter_at(s.plane_pos())
	if sh == null or not kit.has(sh.name, "generator"):
		personal(s, "toast", ["발전기가 있는 건물 안에서만 켤 수 있다"])
		return
	if kit.is_powered(sh.name):
		kit.power_off(sh.name)
		sfx.play_ui("click")
		toast("%s: 발전기를 껐다. 다시 켜려면 기름이 또 든다" % s.display_name)
		return
	if not (is_night() or cycle.is_dusk()):
		personal(s, "toast", ["발전기는 해 질 무렵부터 켤 수 있다"])
		return
	var cost := balance.i("shelter_kit.generator.fuel", 1)
	var why := kit.power_blocker(sh.name, supplies.have(s, "fuel"), cost)
	if why != "":
		personal(s, "toast", ["발전기: " + why])
		return
	supplies.use(s, "fuel", cost)
	kit.power_on(sh.name)
	sfx.play_ui("craft", 2.0)
	alert("%s에 불이 들어왔다! 바리케이드에 전기가 흐른다… 그런데 소리가 너무 크다" % sh.name)


func _tick_generators(delta: float) -> void:
	if kit.powered.is_empty():
		return
	_gen_acc += delta
	if _gen_acc < 1.0:
		return
	_gen_acc -= 1.0
	for sh in world.shelters:
		if kit.is_powered(sh.name):
			make_noise(sh.center(), balance.f("shelter_kit.generator.noise_radius", 24.0),
				balance.f("shelter_kit.generator.noise_per_second", 0.55), null)


func _generator_volume() -> float:
	if kit.powered.is_empty():
		return -80.0
	var best := INF
	for sh in world.shelters:
		if kit.is_powered(sh.name):
			best = minf(best, sh.center().distance_to(player.plane_pos()))
	return lerpf(-8.0, -40.0, clampf(best / 30.0, 0.0, 1.0))


## A zombie [param z] hit barricade [param b]: a powered building shocks it.
func on_barricade_struck(z: Zombie, b: Barricade) -> void:
	if not b.state.is_intact() and cycle.phase == DayNightCycle.Phase.NIGHT:
		show_tip("breach")
	for sh in world.shelters:
		if sh.owns(b) and kit.is_powered(sh.name):
			var at := World.to3(b.center(), 0.9)
			fx.sparks(at)
			sfx.play("hit", at, -6.0, 0.3)
			z.take_hit(balance.f("shelter_kit.generator.shock_damage", 14.0), b.normal)
			return


## Starts today's random event [param id] (see "events" in the balance file).
func _start_event(id: String) -> void:
	event_id = id if id != "" else "none"
	var data := balance.dict("events." + id)
	match id:
		"rescue":
			var p := world.random_open_point(rng, float(data.get("min_distance", 15.0)))
			stranded = Stranded.new()
			stranded.setup(self, data)
			add_child(stranded)
			stranded.position = World.to3(p)
			for _i in scaling.count(int(data.get("zombies", 5))):
				var z := _spawn_zombie("normal", p + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(2.0, 4.0), false)
				z.lure(p, 999.0)
		"heli":
			var p := world.random_open_point(rng, float(data.get("min_distance", 20.0)))
			var weapons: Dictionary = data.get("weapons", {})
			event_crate = SupplyCrate.new()
			event_crate.setup_crate({"label": "헬기 보급 상자", "contents": data.get("contents", {}),
				"weapon": LootTable.new(weapons, rng).roll()})
			event_crate.always_weapon = true
			add_child(event_crate)
			event_crate.position = World.to3(p)
			_flare_t = float(data.get("flare_seconds", 30.0))
			for _i in scaling.count(int(data.get("guard_zombies", 3))):
				_spawn_zombie("normal", p + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(2.0, 4.0), false)
			_fly_heli(p)
			if net and net.is_host():
				net.send_msg("heli", [p])
		"roof":
			var spot := _roof_spot(float(data.get("min_distance", 14.0)))
			if spot.is_empty() or world.indoor or world.roof_height(spot[0]) < 2.5:
				_start_event("rescue")
				return
			stranded = Stranded.new()
			stranded.raise = world.roof_height(spot[0])
			stranded.setup(self, data)
			add_child(stranded)
			stranded.position = World.to3(spot[1])
			for _i in scaling.count(int(data.get("zombies", 6))):
				var z := _spawn_zombie("normal", spot[1] + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(3.0, 7.0), false)
				z.lure(spot[1], 999.0)
			_event_acc = 0.0
		"clerk":
			var p := world.random_open_point(rng, 12.0)
			var place := "가게"
			for sh in world.shelters:
				if sh.kind == "mart":
					p = sh.center()
					place = sh.name
			data = data.duplicate()
			data["alert"] = str(data.get("alert", "")).replace("{place}", place)
			stranded = Stranded.new()
			stranded.setup(self, data)
			add_child(stranded)
			stranded.position = World.to3(p)
			for _i in scaling.count(int(data.get("zombies", 5))):
				var z := _spawn_zombie("normal", p + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.8, 3.5), false, "mart")
				z.lure(p, 999.0)
		"checkpoint":
			var p := _checkpoint_spot(float(data.get("min_distance", 18.0)))
			_build_checkpoint(p)
			var weapons: Dictionary = data.get("weapons", {})
			event_crate = SupplyCrate.new()
			event_crate.setup_crate({"label": "군 보급 상자", "contents": data.get("contents", {}),
				"weapon": LootTable.new(weapons, rng).roll()})
			event_crate.always_weapon = true
			add_child(event_crate)
			event_crate.position = World.to3(p)
			for _i in scaling.count(int(data.get("guard_zombies", 5))):
				_spawn_zombie("normal", p + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(2.0, 4.5), false, "soldier")
			for _i in int(data.get("guard_brute", 0)):
				_spawn_zombie("brute", p + Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3)), false, "soldier")
		"horde_pass":
			var side := rng.randi_range(0, 3)
			var other: int = [1, 0, 3, 2][side]
			for _i in scaling.count(int(data.get("count", 14))):
				var type := "runner" if rng.randf() < float(data.get("runner_ratio", 0.0)) else "normal"
				var z := _spawn_zombie(type, world.random_edge_point(rng, side), false)
				z.lure(world.random_edge_point(rng, other), float(data.get("lure_seconds", 40.0)))
			sfx.play("horde", World.to3(world.size * 0.5), 2.0, 0.05)
		_:
			return
	sfx.play_ui("warning", -2.0)
	show_tip("event")
	if id in ["rescue", "clerk", "roof"]:
		sfx.play_ui("radio", -2.0)
	alert(str(data.get("alert", "")))


## Building to broadcast from (옥상 방송): [Rect2 building, Vector2 spot by its
## south wall], at least [param min_dist] from the safehouse when possible.
func _roof_spot(min_dist: float) -> Array:
	var picks: Array = []
	var best_h := 0.0
	for b: Dictionary in world.buildings:
		best_h = maxf(best_h, float(b["height"]))
	for b: Dictionary in world.buildings:
		var r: Rect2 = b["rect"]
		# Apartments first; elsewhere the tallest things on the map.
		if str(b["kind"]) != "apartment" and float(b["height"]) < best_h - 0.01:
			continue
		var p := Vector2(r.get_center().x, r.end.y + 1.3)
		if world.is_blocked(p) or p.y > world.size.y - 1.0:
			continue
		picks.append([r, p, str(b["name"])])
	var apts := picks.filter(func(a: Array) -> bool: return str(a[2]).contains("아파트"))
	if not apts.is_empty():
		picks = apts
	if picks.is_empty():
		return []
	var far := picks.filter(func(a: Array) -> bool:
		return (a[1] as Vector2).distance_to(world.safehouse_rect.get_center()) >= min_dist)
	var pool := far if not far.is_empty() else picks
	return pool[rng.randi_range(0, pool.size() - 1)]


## An open point a few metres in from a map edge, far from the safehouse.
func _checkpoint_spot(min_dist: float) -> Vector2:
	var home := world.safehouse_rect.get_center()
	var best := world.random_open_point(rng, min_dist)
	for _i in 12:
		var e := world.random_edge_point(rng)
		var p := e.lerp(world.size * 0.5, 4.0 / maxf(e.distance_to(world.size * 0.5), 4.0))
		if not world.is_blocked(p) and p.distance_to(home) >= min_dist:
			return p
	return best


## Sandbags, a striped barrier and a sign around plane point [param p].
func _build_checkpoint(p: Vector2) -> void:
	if net and net.is_host():
		net.send_msg("checkpoint", [p])
	_event_props = Node3D.new()
	add_child(_event_props)
	_event_props.position = World.to3(p)
	var sand := Color("8a7a5a")
	for k in 5:
		var a := -0.9 + k * 0.45
		var at := Vector2.from_angle(a + PI * 0.5) * 2.4
		world.box(Vector3(0.9, 0.35, 0.45), Vector3(at.x, 0.18, at.y), sand, 0.95, _event_props)
		world.box(Vector3(0.8, 0.3, 0.42), Vector3(at.x, 0.5, at.y), sand.darkened(0.08), 0.95, _event_props)
	world.box(Vector3(3.2, 0.12, 0.12), Vector3(0, 0.95, -2.2), Color("d8d0c0"), 0.6, _event_props)
	for k in 4:
		world.box(Vector3(0.36, 0.13, 0.13), Vector3(-1.2 + k * 0.8, 0.95, -2.2), Color("c02a20"), 0.6, _event_props)
	world.box(Vector3(0.15, 1.1, 0.15), Vector3(-1.6, 0.55, -2.2), Color("3a3d40"), 0.5, _event_props)
	world.box(Vector3(1.4, 0.7, 0.06), Vector3(1.8, 1.5, -1.4), Color("e8e0c8"), 0.7, _event_props)
	world.box(Vector3(0.08, 1.4, 0.08), Vector3(1.8, 0.7, -1.4), Color("3a3d40"), 0.5, _event_props)
	var l := Label3D.new()
	l.text = "검문소"
	l.font = font
	l.font_size = 48
	l.pixel_size = 0.01
	l.modulate = Color("c02a20")
	l.position = Vector3(1.8, 1.5, -1.36)
	_event_props.add_child(l)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("ff5a40")
	lamp.omni_range = 5.0
	lamp.light_energy = 1.2
	lamp.position = Vector3(-1.6, 1.3, -2.2)
	_event_props.add_child(lamp)


## Per second while an event runs: the rooftop loudspeaker keeps calling
## zombies in; a 편의점 알바 nobody reached in time turns.
func _tick_event(delta: float) -> void:
	if stranded == null or not is_instance_valid(stranded) or not stranded.waiting():
		return
	if stranded.expired():
		var data := balance.dict("events." + event_id)
		toast(str(data.get("expired", "무전이 끊겼다… 늦었다")))
		_turn_stranded(true)
		return
	if event_id != "roof":
		return
	_event_acc += delta
	if _event_acc < 1.0:
		return
	_event_acc -= 1.0
	var data := balance.dict("events.roof")
	var p := stranded.plane_pos()
	var radius := float(data.get("broadcast_noise_radius", 20.0))
	for z in zombies:
		if z.state == Zombie.State.WANDER and z.plane_pos().distance_to(p) <= radius:
			z.lure(p, 6.0)
	make_noise(p, radius, float(data.get("broadcast_noise_per_second", 0.8)), null)


## Where today's event wants the team (HUD arrow), or Vector2.INF.
func event_marker() -> Vector2:
	if stranded and is_instance_valid(stranded) and stranded.waiting():
		return stranded.plane_pos()
	if event_crate and is_instance_valid(event_crate) and event_crate.has_loot():
		return event_crate.plane_pos()
	return Vector2.INF


## HUD label for [method event_marker].
func event_marker_label() -> String:
	if stranded and is_instance_valid(stranded) and stranded.waiting():
		return {"roof": "옥상 생존자", "clerk": "편의점 알바"}.get(event_id, "구조 요청")
	return "군 검문소" if event_id == "checkpoint" else "헬기 보급"


## [param s] rescued today's stranded survivor.
func on_rescued(s: Survivor) -> void:
	var data := balance.dict("events." + (event_id if event_id in ["roof", "clerk"] else "rescue"))
	var reward: Dictionary = data.get("reward", {})
	var parts: Array[String] = []
	supplies.give_bag_or_box(s, reward)
	for item in reward:
		for k in int(reward[item]):
			parts.append(str(item))
	sfx.play_ui("revive", 0.0)
	if data.has("done"):
		alert(str(data["done"]))
	toast("%s: 생존자를 구했다! 답례로 %s" % [s.display_name, Game.items_text(parts)])
	if int(data.get("blueprints", 0)) > 0:
		_grant_blueprint("옥상 생존자에게서", int(data["blueprints"]))


## Dusk: a survivor nobody came for turns.
func _turn_stranded(quiet: bool = false) -> void:
	if stranded and is_instance_valid(stranded) and stranded.waiting():
		var p := stranded.plane_pos()
		stranded.queue_free()
		stranded = null
		_spawn_zombie("runner", p, true)
		sfx.play("scream", World.to3(p), 4.0, 0.1)
		if not quiet:
			toast("구조 무전이 끊겼다… 그 생존자는 좀비가 됐다")


## The checkpoint crate trips the alarm: nearby zombies come at once and a
## horde follows.
func _siren(p: Vector2) -> void:
	var data := balance.dict("events.checkpoint")
	var radius := float(data.get("siren_noise_radius", 30.0))
	for z in zombies:
		if z.plane_pos().distance_to(p) <= radius:
			z.lure(p, 20.0)
	sfx.play_ui("warning", 2.0)
	sfx.play("scream", World.to3(p), 6.0, 0.0)
	fx.shake(0.4)
	_noise_horde(p, null)
	alert(str(data.get("opened", "경보가 울렸다!")))


## The helicopter crate's flare keeps making noise until it is opened.
func _tick_flare(delta: float) -> void:
	if _flare_t <= 0.0 or event_crate == null or not is_instance_valid(event_crate) or not event_crate.has_loot():
		_flare_t = 0.0
		return
	_flare_t -= delta
	_flare_acc += delta
	if _flare_acc >= 1.0:
		_flare_acc -= 1.0
		make_noise(event_crate.plane_pos(), balance.f("events.heli.flare_noise_radius", 18.0),
			balance.f("events.heli.flare_noise_per_second", 1.0), null)


## A helicopter crosses the sky over [param at] (look only).
func _fly_heli(at: Vector2) -> void:
	var heli := Node3D.new()
	var green := Color("3e4a32")
	world.box(Vector3(1.4, 1.2, 3.4), Vector3(0, 0, 0), green, 0.6, heli)
	world.box(Vector3(0.4, 0.4, 3.0), Vector3(0, 0.2, -3.0), green, 0.6, heli)
	world.box(Vector3(1.2, 0.6, 1.0), Vector3(0, 0.1, 1.5), Color("8ab0c8"), 0.1, heli)
	var rotor := world.box(Vector3(7.0, 0.05, 0.3), Vector3(0, 0.8, 0), Color("202020"), 0.5, heli)
	add_child(heli)
	var from := World.to3(Vector2(-10, at.y - 10), 14.0)
	var over := World.to3(at, 11.0)
	var to := World.to3(Vector2(world.size.x + 10, at.y + 10), 14.0)
	heli.position = from
	heli.look_at(over, Vector3.UP)
	heli.rotate_object_local(Vector3.UP, PI)
	var tw := create_tween()
	tw.tween_property(heli, "position", over, 3.0)
	tw.tween_property(heli, "position", to, 3.0)
	tw.tween_callback(heli.queue_free)
	var spin := create_tween().set_loops(30)
	spin.tween_property(rotor, "rotation:y", TAU, 0.2).from(0.0)


## Moves the team on to the next region with what it carries.
func travel_on() -> void:
	var snap: Array = []
	journey.professions = []
	for s in survivors:
		if s.stats.is_dead:
			# Gone this region: rejoins further on, weak and with nothing.
			snap.append({"melee": "", "gun": "", "body": "", "grades": {}, "wear": {},
				"hp_ratio": balance.f("coop.dead_rejoin_hp_ratio", 0.25), "infected": false})
			journey.professions.append(s.profession.id)
			continue
		snap.append({"melee": s.loadout.melee, "gun": s.loadout.gun, "body": s.loadout.body,
			"grades": s.loadout.grades.duplicate(), "wear": s.loadout.wear.duplicate(),
			"hp_ratio": s.stats.hp / s.stats.max_hp if not s.stats.is_downed else 0.3, "infected": s.stats.infected})
		journey.professions.append(s.profession.id)
	journey.team_size = survivors.size()
	journey.mix = team_mix
	journey.bot_skill = bot_skill_id
	journey.difficulty = zombie_difficulty_id
	journey.character_id = profile.id if _save_enabled else ""
	if not journey.travel(supplies.everything(), snap):
		return
	Journey.current = journey
	if net and net.is_host():
		net.relaunch_cfg = {"seed": randi()}
		net.send_start(_net_cfg(int(net.relaunch_cfg["seed"])))
	get_tree().paused = false
	Engine.time_scale = fx.base_time_scale
	get_tree().reload_current_scene()


## Gives the player's character XP for this region (also on a loss: dying
## teaches too) and saves it. Fills [member xp_report] for the results screen.
func _award_xp() -> void:
	if profile == null:
		return
	var prog := balance.dict("progression")
	var st := player.stats
	var nights := cycle.nights_to_win if won else maxi(cycle.night_index - 1, 0)
	var counts := {"kill": st.kills, "revive": st.revives_given, "rescue": st.rescues, "craft": st.items_crafted,
		"night": nights, "region": 1 if won else 0, "boss_kill": boss_kills, "death": 0 if won else 1}
	var gained := CharacterProfile.run_xp(counts, prog)
	# 신참 bots: the player carried the team, so the run pays more (베테랑 less).
	if bot_skill and survivors.size() > 1:
		gained = int(round(gained * bot_skill.xp))
	# 쉬움 pays less, 어려움 more.
	if zombie_difficulty:
		gained = int(round(gained * zombie_difficulty.xp))
	var before := profile.perks(prog).size()
	var ups := profile.add_xp(gained, prog)
	profile.bosses += boss_kills
	profile.best_region = maxi(profile.best_region, journey.index + 1)
	var run := {"kills": st.kills, "nights": nights, "rescues": st.rescues, "revives": st.revives_given,
		"crafted": st.items_crafted, "pings": pings_sent, "ghost_nights": _ghost_nights,
		"best_weapons": _best_found, "best_run_nights": journey.index * cycle.nights_to_win + nights}
	for t in run_kills:
		run["kills_" + str(t)] = int(run_kills[t])
	profile.add_records(run)
	roster.add_codex(run_kills)
	var defs: Array = balance.get_value("achievements", [])
	new_achievements.clear()
	for id in profile.earn_achievements(defs, prog):
		new_achievements.append(str(Achievements.find(defs, id).get("name", id)))
	if not won or journey.is_last():
		profile.runs += 1
		profile.deaths += 0 if won else 1
	var fresh: Array[String] = []
	var all := profile.perks(prog)
	for k in range(before, all.size()):
		fresh.append(str(all[k].get("text", "")))
	xp_report = {"xp": gained, "levels": ups, "level": profile.level(prog), "progress": profile.level_progress(prog),
		"perks": fresh, "counts": counts}
	if _save_enabled:
		SaveStore.save_roster(roster)



# --- Online co-op (see NetSession, NetSync) ----------------------------------

func _running() -> bool:
	return not in_menu()


## True once an online run is under way (friends can no longer join).
func net_running() -> bool:
	return net != null and not in_menu()


## Gives zombie [param z] an id friends share (online only).
func _net_tag(z: Zombie) -> void:
	if net:
		_next_zid += 1
		z.net_id = _next_zid
		z.look_seed = _next_zid


## Feedback meant for the person playing [param s] only (screen shake, hit
## marker, a private toast): shown here for my own survivor, sent to the
## friend playing it online, dropped for bots.
## [param kind]: toast, alert, shake, kick, hitstop, hit, dmg, hurt, ui.
func personal(s: Survivor, kind: String, args: Array) -> void:
	if s == player and not net_puppet:
		_apply_personal(kind, args)
	elif s.peer_id != 0 and net and net.is_host():
		net.send_msg("personal", [kind, args], s.peer_id)


func _apply_personal(kind: String, args: Array) -> void:
	match kind:
		"toast":
			if _hud:
				_hud.push_message(str(args[0]))
		"alert":
			if _hud:
				_hud.show_alert(str(args[0]))
		"shake":
			fx.shake(float(args[0]))
		"kick":
			fx.kick(args[0], float(args[1]))
		"punch":
			fx.punch(float(args[0]))
		"hitstop":
			# Online the host's clock is everyone's clock: no freeze frames.
			if net == null:
				fx.hitstop(float(args[0]))
		"hit":
			on_player_hit(bool(args[0]))
		"dmg":
			fx.damage_number(args[0], float(args[1]), bool(args[2]), str(args[3]))
		"hurt":
			_hurt_flash = maxf(_hurt_flash, float(args[0]))
		"guide":
			guide_did(player, str(args[0]))
		"tip":
			show_tip(str(args[0]))
		"down":
			down_report = args[0]
			toast("쓰러진 이유: " + str(down_report.get("cause", "")))
		"sting":
			var rs := sfx.relay
			sfx.relay = Callable()
			sfx.play_sting(str(args[0]), float(args[1]))
			sfx.relay = rs
		"bot_ask":
			voice.mine = {} if args.is_empty() else {"id": args[0], "from": args[1], "kind": args[2], "text": args[3], "t": args[4]}
			if not args.is_empty():
				sfx.play_ui("ping", -8.0)
		"trade_in":
			supplies.incoming = {} if args.is_empty() else {"id": args[0], "from": args[1], "give": args[2], "ask": args[3], "t": args[4]}
			if not args.is_empty():
				sfx.play_ui("click", 2.0)
		"trade_out":
			supplies.outgoing = {} if args.is_empty() else {"id": args[0], "to": args[1], "give": args[2], "ask": args[3], "t": args[4]}
		"ui":
			var r := sfx.relay
			sfx.relay = Callable()
			sfx.play_ui(str(args[0]), float(args[1]))
			sfx.relay = r


## A one-off action by [param s] from the keyboard: done here, or sent to the
## host when this game is a friend's mirror (shown at once where it can be).
## Actions: roll, weapon [slot], eat, med, antidote, craft [id],
## throw [kind, plane point], ping [plane point, kind], plan.
func do_action(s: Survivor, action: String, args: Array = []) -> void:
	if net_puppet:
		if action == "ping":
			pings_sent += 1
		s.net_predict(action, args)
		net.send_action(action, args)
		return
	apply_action(s, action, args)


## Carries out [param action] for [param s] (my own, or a friend's sent over
## the network). Bad arguments are ignored.
func apply_action(s: Survivor, action: String, args: Array) -> void:
	match action:
		"roll":
			s.want_roll = true
		"weapon":
			if args.size() > 0 and str(args[0]) in ["melee", "gun"]:
				s.set_weapon(str(args[0]))
		"eat":
			if not s.eat():
				personal(s, "toast", ["먹을 게 없거나 배부르다"])
		"med":
			if not s.use_med():
				personal(s, "toast", ["약이 없거나 다치지 않았다"])
		"antidote":
			if ended:
				return
			if not s.stats.infected:
				personal(s, "toast", ["감염되지 않았다"])
			elif not s.use_antidote():
				personal(s, "toast", ["해독제가 없다! 병원·약국을 뒤지거나 간호사에게 가라"])
		"craft":
			if args.size() > 0 and recipes.recipes.has(str(args[0])):
				s.craft_choice = str(args[0])
		"throw":
			if ended or args.size() < 2 or not (args[1] is Vector2) or not str(args[0]) in ["decoy", "molotov"]:
				return
			if not throw_item(s, str(args[0]), args[1]):
				personal(s, "toast", ["%s이(가) 없다! 작업대에서 만들자" % ITEM_NAMES[str(args[0])]])
		"ping":
			if args.size() > 1 and args[0] is Vector2:
				set_ping(args[0], str(args[1]), s)
		"plan":
			team_together = not team_together
			toast("밤 계획: %s" % ("동료들이 방장이 있는 건물로 모인다" if team_together else "동료들은 %s에서 버틴다" % world.safehouse.name))
		"generator":
			if not ended:
				toggle_generator(s)
		"coop":
			coop.on_coop_key(s)
		"flashlight":
			s.flashlight_on = not s.flashlight_on
			if not s.is_bot:
				personal(s, "toast", ["손전등 %s" % ("켬: 잘 보이지만 좀비 눈에도 잘 띈다" if s.flashlight_on else "끔: 어둡지만 들키기 어렵다")])
			sfx.play("click", s.global_position, -10.0)
		"blueprints":
			if args.size() > 0 and args[0] is Array:
				s.blueprints = args[0]
		"inv":
			_inv_action(s, args)
		"trade":
			if ended or args.size() < 3 or not (args[1] is Dictionary) or not (args[2] is Dictionary):
				return
			var k := int(args[0])
			if k < 0 or k >= survivors.size():
				return
			var why := supplies.offer(s, survivors[k], args[1], args[2])
			if why != "":
				personal(s, "toast", [why])
		"trade_answer":
			if args.size() >= 2:
				supplies.answer(s, int(args[0]), bool(args[1]))
		"ask_answer":
			if args.size() >= 2:
				voice.answer(s, int(args[0]), bool(args[1]))
		"ask_team":
			voice.ask_team(s)


## Bag and box moves from the inventory screen: [op, item, count, -1] with
## op "put" (bag → box), "take" (box → bag) or "put_all".
func _inv_action(s: Survivor, args: Array) -> void:
	if ended or args.size() < 3:
		return
	var op := str(args[0])
	var item := str(args[1])
	var n := clampi(int(args[2]), 0, 999)
	if op != "put_all" and not item in TeamStash.ITEMS:
		return
	if supplies.near_box(s) == null:
		personal(s, "toast", ["보관함 옆에서만 넣고 뺄 수 있다 (모든 건물 안에 하나씩 있다)"])
		return
	match op:
		"put":
			supplies.deposit(s, item, n)
		"take":
			if supplies.withdraw(s, item, n) <= 0 and stash.count(item) > 0:
				personal(s, "toast", ["가방에 자리가 없다"])
		"put_all":
			var moved := supplies.deposit_all(s)
			if not moved.is_empty():
				personal(s, "toast", ["보관함에 넣었다: " + Supplies._text(moved)])
	sfx.play("pickup", s.global_position, -10.0)


func _me_info() -> Dictionary:
	var prog := balance.dict("progression")
	var out := {"name": "생존자", "job": "nurse", "xp": 0, "level": 1, "blueprints": []}
	if profile != null:
		out = {"id": profile.id, "name": profile.name, "gender": profile.gender, "job": profile.profession, "xp": profile.xp,
			"level": profile.level(prog), "blueprints": profile.blueprints}
	# Who I am to the host, so I get my survivor back after dropping out.
	var session := NetSession.ensure(get_tree())
	out["key"] = str(_args.get("net-key", session.player_key(str(out.get("id", out["name"])))))
	return out


func _wire_net() -> void:
	net.game = self
	if not net.friend_left.is_connected(_on_friend_left):
		net.friend_left.connect(_on_friend_left)
	if not net.friend_joined_midrun.is_connected(_on_friend_joined_midrun):
		net.friend_joined_midrun.connect(_on_friend_joined_midrun)
	if not net.failed.is_connected(_on_net_failed):
		net.failed.connect(_on_net_failed)


## Team screen, H: opens an online room, over Steam when [param via_steam]
## (friends are invited from the Steam overlay) or by IP (friends type this
## computer's address). The lobby shows who is in; Enter starts.
func open_room(via_steam: bool = false) -> void:
	net = NetSession.ensure(get_tree())
	net.me = _me_info()
	var err := net.host_steam() if via_steam else net.host()
	if err != "":
		net = null
		toast(err)
		return
	_wire_net()
	choosing_team = false
	in_lobby = true
	sfx.play_ui("click")
	if _args.has("host"):
		# Test shortcut: start once N people are in (--host=1 starts at once,
		# friends then join mid-run).
		var want := int(_args["host"]) if str(_args["host"]).is_valid_int() else 2
		net.lobby_changed.connect(func() -> void:
			if in_lobby and net and net.humans() >= want:
				start_online.call_deferred())
		if net.humans() >= want:
			start_online.call_deferred()


## Team screen, J (and the address box): joins the room at [param address].
func join_room(address: String) -> void:
	net = NetSession.ensure(get_tree())
	net.me = _me_info()
	var err := net.join(address)
	if err != "":
		net = null
		toast(err)
		return
	_wire_net()
	choosing_team = false
	in_lobby = true
	sfx.play_ui("click")


## Joins the Steam lobby [param lobby_id] (an accepted invite).
func join_room_steam(lobby_id: int) -> void:
	net = NetSession.ensure(get_tree())
	net.me = _me_info()
	var err := net.join_steam(lobby_id)
	if err != "":
		net = null
		toast(err)
		return
	_wire_net()
	choosing_team = false
	in_lobby = true
	sfx.play_ui("click")


## A Steam invite was accepted (overlay or friends list). On a start screen
## the room opens at once; in a solo run the game goes there (the solo run
## ends); a host with friends in stays put.
func _on_invite_accepted(lobby_id: int) -> void:
	if net and net.is_host() and not net.friends.is_empty():
		toast("방장은 다른 방에 들어갈 수 없다. 지금 방을 닫고 다시 수락해라")
		return
	if net and net.is_client() and int(net.last_route.get("lobby", 0)) == lobby_id:
		return
	if profile != null and (choosing_team or in_lobby) and not net_puppet:
		if net:
			net.close()
			net = null
		in_lobby = false
		join_room_steam(lobby_id)
		return
	# Somewhere else (a run, the character list): start over into the room.
	if net:
		net.close()
	NetSession.ensure(get_tree()).steam.pending_lobby = lobby_id
	Journey.current = null
	get_tree().paused = false
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()


## F2 in a run: brings friends in. Solo, it opens a room around the run under
## way (Steam if it is running, else IP) so friends can join mid-run; in an
## online run it opens the Steam invite list (or shows the address).
func invite_friends() -> void:
	if ended or in_menu():
		return
	if net == null:
		if net_puppet:
			return
		var session := NetSession.ensure(get_tree())
		session.me = _me_info()
		var err := session.host_steam() if session.steam_ready() else session.host()
		if err != "":
			toast(err)
			return
		net = session
		_wire_net()
		if sync == null:
			sync = NetSync.new()
			add_child(sync)
			sync.setup(self, net)
		get_tree().paused = false
		if _hud:
			_hud.set_paused(false)
		alert("방을 열었다! 친구가 지금 판에 들어올 수 있다")
		if net.transport == "steam":
			net.invite.call_deferred()
		toast(net.how_to_join())
		return
	if not net.invite():
		if net.is_host():
			toast(net.how_to_join())
		else:
			toast("방장에게 주소를 물어봐라 (스팀 방이면 F2로 초대할 수 있다)")


## Lobby, Esc: leaves (or closes) the room and goes back to the team screen.
func leave_room() -> void:
	if net:
		net.close()
	net = null
	in_lobby = false
	choosing_team = true


## Host, lobby Enter: everyone starts. Empty seats up to [member lobby_team]
## are bots.
func start_online() -> void:
	if not in_lobby or net == null or not net.is_host():
		return
	in_lobby = false
	net.compact_seats()
	_set_team(NetCodec.team_size(lobby_team, net.humans()))
	_apply_professions(profile.profession)
	_net_seat_friends()
	_add_start_items()
	if sync == null:
		sync = NetSync.new()
		add_child(sync)
		sync.setup(self, net)
	get_tree().paused = false
	sfx.play_ui("revive", -4.0)
	net.send_start(_net_cfg(run_seed))
	_begin_run()
	if net.humans() > 1:
		toast("온라인 협동 시작! 사람 %d명 + 봇 %d명" % [net.humans(), survivors.size() - net.humans()])


## What friends need to build the same run: seed, region, team, seats.
func _net_cfg(seed: int) -> Dictionary:
	var prog := balance.dict("progression")
	var names: Array = []
	var jobs: Array = []
	var levels: Array = []
	var bots: Array = []
	var genders: Array = []
	for s in survivors:
		names.append(s.display_name)
		genders.append(CharacterProfile.FEMALE if s.female else CharacterProfile.MALE)
		jobs.append(s.profession.id)
		levels.append(s.level if s.level > 0 else (profile.level(prog) if profile else 1))
		bots.append(s.is_bot)
	# Only forced test layouts travel: the twist and map follow from the seed.
	return {"seed": seed, "region": journey.index, "team": survivors.size(),
		"twist": str(_args.get("twist", "")) if _args.get("twist", "") is String else "",
		"layout": str(_args.get("layout", "")) if _args.get("layout", "") is String else "",
		"names": names, "jobs": jobs, "levels": levels, "bots": bots, "genders": genders, "mix": team_mix, "bot_skill": bot_skill_id, "difficulty": zombie_difficulty_id}


## Host: puts each friend in their seat (their job, level and name, driven by
## their input) and makes the run a little harder for each extra person.
func _net_seat_friends() -> void:
	var defs := balance.dict("professions")
	var prog := balance.dict("progression")
	var people := 1
	for id in net.friends:
		var f: Dictionary = net.friends[id]
		var seat := int(f["seat"])
		if seat >= survivors.size():
			continue
		var s := survivors[seat]
		var c := CharacterProfile.create("", str(f.get("name", "친구")), str(f.get("job", "nurse")))
		c.xp = int(f.get("xp", 0))
		s.peer_id = int(id)
		s.is_bot = false
		s.display_name = c.name
		s.set_gender(str(f.get("gender", "")))
		s.level = c.level(prog)
		s.blueprints = f.get("blueprints", [])
		s.controller = RemoteController.new()
		s.set_profession_data(c.profession, c.profession_data(defs, prog))
		people += 1
	player.level = profile.level(prog) if profile else 1
	var extra := balance.dict("team_scaling.per_extra_person")
	scaling.zombie_mul *= 1.0 + float(extra.get("zombies", 0.0)) * (people - 1)
	scaling.hp_mul *= 1.0 + float(extra.get("zombie_hp", 0.0)) * (people - 1)


## Rolls this region's twist and shuffles its map ([RunTwist], [MapShuffle])
## from the run seed and region alone, with an RNG of their own, so the main
## RNG keeps its sequence and a friend with the same seed builds the same.
func _roll_layout() -> Dictionary:
	var layout_rng := RandomNumberGenerator.new()
	layout_rng.seed = hash([run_seed, journey.index, "layout"])
	var cfg: Dictionary = net.start_cfg if net_puppet else _args
	var forced := str(cfg.get("twist", "")) if cfg.get("twist", "") is String else ""
	var mode := str(cfg.get("layout", ""))
	twist = RunTwist.roll(balance.dict("run_twists"), layout_rng, forced)
	var map := World.load_map(str(region.get("map", World.MAP_PATH)))
	if mode == "fixed":
		return map
	var defs := balance.dict("map_shuffle").duplicate()
	if mode == "noswap":
		defs["swap_shelters"] = false
		defs["richness"] = {"0": 1}
	elif mode == "nomirror":
		defs["mirror_chance"] = 0.0
	return MapShuffle.apply(map, defs, layout_rng, twist.data)


## The twist's 재난문자 for this region ("" without one).
func twist_alert() -> String:
	return twist.alert_text(str(region.get("name", "")), str(map_data.get("stash_name", "")))


## Shows this run's twist: a toast now, its 재난문자 once the region's
## intro alert has had its time.
func _announce_twist() -> void:
	if twist.id == "":
		return
	toast("이번 판: %s" % twist.label())
	var msg := twist_alert()
	if msg != "":
		get_tree().create_timer(7.5, false).timeout.connect(func() -> void: alert(msg))


## Friend: builds the mirror of the host's run from [member NetSession.start_cfg].
func _begin_puppet() -> void:
	var cfg := net.start_cfg
	roster = SaveStore.load_roster()
	profile = roster.find(str(net.me.get("id", "")))
	_save_enabled = profile != null
	if profile == null:
		profile = _demo_profile(str(net.me.get("job", "nurse")))
	team_mix = str(cfg.get("mix", "balanced"))
	set_bot_skill(str(cfg.get("bot_skill", BotSkill.DEFAULT)))
	set_zombie_difficulty(str(cfg.get("difficulty", ZombieDifficulty.DEFAULT)))
	_set_team(int(cfg.get("team", 4)))
	var defs := balance.dict("professions")
	var prog := balance.dict("progression")
	var names: Array = cfg.get("names", [])
	var jobs: Array = cfg.get("jobs", [])
	var levels: Array = cfg.get("levels", [])
	var bots: Array = cfg.get("bots", [])
	var genders: Array = cfg.get("genders", [])
	var levels_xp: Array = prog.get("levels", [0])
	for k in survivors.size():
		var s := survivors[k]
		s.controller = null
		s.is_bot = bool(bots[k]) if k < bots.size() else true
		s.display_name = str(names[k]) if k < names.size() else s.display_name
		if k < genders.size():
			s.set_gender(str(genders[k]))
		var job := str(jobs[k]) if k < jobs.size() else "nurse"
		var lv := clampi(int(levels[k]) if k < levels.size() else 1, 1, levels_xp.size())
		var c := CharacterProfile.create("", s.display_name, job)
		c.xp = int(levels_xp[lv - 1])
		s.level = lv
		s.set_profession_data(job, c.profession_data(defs, prog))
	player = survivors[clampi(net.my_seat, 0, survivors.size() - 1)]
	player.controller = WanderController.new() if _args.has("net-wander") else PlayerController.new()
	player.blueprints = profile.blueprints
	goals = DayGoals.from_defs([])
	_cam_target = player.plane_pos()
	_start_guide()
	net.send_ready()
	if bool(cfg.get("back", false)):
		toast("다시 들어왔다. 봇이 지키던 %s 자리로 돌아왔다" % player.display_name)
		alert("다시 연결됐다! 하던 판 그대로 이어간다")
	elif bool(cfg.get("mid", false)):
		toast("판 도중에 들어왔다. %s 자리" % player.display_name)
		alert("방장의 판에 합류했다! 동료들 곁으로 가자")
	else:
		toast("방장의 게임에 들어왔다. %s 자리" % player.display_name)
		alert(str(region.get("intro", balance.get_value("alerts.start", ""))))
	if twist.id != "":
		toast("이번 판: %s" % twist.label())


## Host: a friend finished loading; send them the zombies already out there.
func net_send_world(peer: int) -> void:
	if sync:
		sync.send_world(peer)


## Friend: a snapshot from the host.
func net_apply_snapshot(snap: Dictionary) -> void:
	if net_puppet and sync and not ended:
		sync.apply(snap)


## Host: held input from the friend in [param seat].
func net_on_input(seat: int, data: PackedFloat32Array) -> void:
	if seat < survivors.size() and survivors[seat].controller is RemoteController:
		(survivors[seat].controller as RemoteController).receive(data)


## Host: a one-off action from the friend in [param seat].
func net_on_action(seat: int, action: String, args: Array) -> void:
	if seat < survivors.size() and survivors[seat].peer_id != 0 and not in_menu():
		apply_action(survivors[seat], action, args)


## Friend: sends this frame's held input for my survivor [param s].
func net_send_input(s: Survivor) -> void:
	net.send_input(NetCodec.pack_input(s.move_dir, s.aim_dir, s.want_attack, s.want_interact, s.want_sprint, s.want_walk))


## Friend: the host's day/night phase changed to [param phase].
func net_phase_changed(phase: DayNightCycle.Phase) -> void:
	if phase == DayNightCycle.Phase.DAY and _event_props and is_instance_valid(_event_props):
		_event_props.queue_free()
		_event_props = null
	if phase == DayNightCycle.Phase.NIGHT:
		show_tip("first_night")
	_phase_muls = balance.dict("day_night.night" if phase == DayNightCycle.Phase.NIGHT else "day_night.day")
	for s in survivors:
		s.stealth.reset()


## Friend: today's weather on the host is [param id].
func net_set_weather(id: String) -> void:
	if id == weather.id:
		return
	weather = Weather.of(id, balance.dict("weather.kinds"))
	if _rain:
		_rain.emitting = weather.is_raining()


## Friend: adds a mirrored zombie to the field.
func net_add_zombie(z: Zombie) -> void:
	_zombie_layer.add_child(z)
	zombies.append(z)


## Friend: a reliable message from the host.
func net_on_msg(kind: String, args: Array) -> void:
	if not net_puppet:
		return
	match kind:
		"toast":
			if _args.has("net-log"):
				print("[host toast] ", args[0])
			if _hud:
				_hud.push_message(str(args[0]))
		"alert":
			if _args.has("net-log"):
				print("[host alert] ", args[0])
			if _hud:
				_hud.show_alert(str(args[0]))
		"personal":
			_apply_personal(str(args[0]), args[1])
		"ents":
			if sync:
				sync.apply_ents(args[0], args[1])
		"slow":
			if sync:
				sync.apply_slow(args[0])
		"bp":
			_grant_blueprint(str(args[0]), int(args[1]))
			net.send_action("blueprints", [profile.blueprints])
		"toss":
			supplies.toss_fx(args[0], args[1], str(args[2]))
		"throw":
			var t := Throwable.new()
			add_child(t)
			t.setup(self, str(args[0]), args[1], args[2])
		"heli":
			_fly_heli(args[0])
		"checkpoint":
			_build_checkpoint(args[0])
		"tip":
			show_tip(str(args[0]))
		"seats":
			_net_apply_seats(args[0], args[1], args[2], args[3], args[4] if args.size() > 4 else [])
		"end":
			_net_end(args)


## Friend: the run ended on the host; my character earns its XP here.
func _net_end(args: Array) -> void:
	if ended:
		return
	ended = true
	won = bool(args[0])
	var per: Array = args[1]
	var me := player.index
	if me < per.size():
		var d: Dictionary = per[me]
		player.stats.kills = int(d.get("kills", 0))
		player.stats.revives_given = int(d.get("revives", 0))
		player.stats.rescues = int(d.get("rescues", 0))
		player.stats.items_crafted = int(d.get("crafted", 0))
		run_kills = d.get("kill_types", {})
		if not won and (d.get("report", {}) as Dictionary).size() > 0:
			down_report = d["report"]
	boss_kills = int(args[2])
	_award_xp()
	_hud.show_results(won)


## Host: a friend's connection dropped; a bot takes over their survivor
## and keeps the seat for them (see [member NetSession.away]).
func _on_friend_left(_peer: int, seat: int, who: String) -> void:
	if in_menu() or seat >= survivors.size():
		return
	var s := survivors[seat]
	s.peer_id = 0
	s.is_bot = true
	s.controller = BotBrain.new(rng)
	s.refresh_label()
	_net_send_seats()
	toast("%s의 연결이 끊겼다. 봇이 대신 싸우며 자리를 지킨다" % who)


## Host: the seat for someone coming in mid-run (key [param key]): their own
## survivor if they were here before, else a bot's, else a new survivor.
## -1 when four people already play.
func net_seat_for(key: String) -> int:
	var held: Array = []
	for s in survivors:
		held.append(s == player or s.peer_id != 0)
	var seat := NetCodec.pick_seat(key, net.away, held)
	if seat == survivors.size():
		var near := player.plane_pos() + Vector2(1.2, 0.8)
		var s := _make_survivor(seat, near)
		s.controller = BotBrain.new(rng)
		s.set_profession("nurse")
		if s.craft_choice == "" and not recipes.order.is_empty():
			s.craft_choice = recipes.order[0]
		supplies.give_bag_or_box(s, balance.dict("bag.start_bag"))
	return seat


## Host: friend [param peer] came in mid-run and sits in [param seat]
## ([param back]: their own survivor, kept for them). They take it over and
## load the run where it is; everyone sees the new name on it.
func _on_friend_joined_midrun(peer: int, seat: int, back: bool) -> void:
	if seat >= survivors.size() or not net.friends.has(peer):
		return
	var f: Dictionary = net.friends[peer]
	var s := survivors[seat]
	s.peer_id = peer
	s.is_bot = false
	s.controller = RemoteController.new()
	if not back:
		# A newcomer brings their own character into the body: their name,
		# job and level (health kept as a share of the new maximum).
		var prog := balance.dict("progression")
		var c := CharacterProfile.create("", str(f.get("name", "친구")), str(f.get("job", "nurse")))
		c.xp = int(f.get("xp", 0))
		s.display_name = c.name
		s.set_gender(str(f.get("gender", "")))
		s.level = c.level(prog)
		s.blueprints = f.get("blueprints", [])
		var share := s.stats.hp / maxf(s.stats.max_hp, 1.0)
		s.set_profession_data(c.profession, c.profession_data(balance.dict("professions"), prog))
		s.stats.hp = s.stats.max_hp * share
		var extra := balance.dict("team_scaling.per_extra_person")
		scaling.zombie_mul *= 1.0 + float(extra.get("zombies", 0.0))
		scaling.hp_mul *= 1.0 + float(extra.get("zombie_hp", 0.0))
	s.refresh_label()
	_net_send_seats()
	var cfg := _net_cfg(run_seed)
	cfg["mid"] = true
	cfg["back"] = back
	net.send_start_to(peer, cfg)
	sfx.play_ui("revive", -6.0)
	toast("%s이(가) %s" % [s.display_name, "돌아왔다! 자기 자리로" if back else "판 도중에 들어왔다"])


## Host: tells every friend who sits where (names, jobs, levels, bots).
func _net_send_seats() -> void:
	if net == null or not net.is_host():
		return
	var cfg := _net_cfg(run_seed)
	net.send_msg("seats", [cfg["names"], cfg["jobs"], cfg["levels"], cfg["bots"], cfg["genders"]])


## Friend: who sits where now (someone joined, left or came back).
func _net_apply_seats(names: Array, jobs: Array, levels: Array, bots: Array, genders: Array = []) -> void:
	var defs := balance.dict("professions")
	var prog := balance.dict("progression")
	var levels_xp: Array = prog.get("levels", [0])
	for k in names.size():
		if k >= survivors.size():
			if k >= NetCodec.SEATS:
				break
			_make_survivor(k, survivors[0].plane_pos())
		var s := survivors[k]
		if s != player:
			s.controller = null
		s.is_bot = bool(bots[k]) if k < bots.size() else true
		s.display_name = str(names[k])
		if k < genders.size():
			s.set_gender(str(genders[k]))
		var job := str(jobs[k]) if k < jobs.size() else "nurse"
		var lv := clampi(int(levels[k]) if k < levels.size() else 1, 1, levels_xp.size())
		if job != s.profession.id or lv != s.level:
			var c := CharacterProfile.create("", s.display_name, job)
			c.xp = int(levels_xp[lv - 1])
			s.level = lv
			var hp := s.stats.hp
			s.set_profession_data(job, c.profession_data(defs, prog))
			s.stats.hp = hp
		s.refresh_label()


## The connection failed or the host left. A friend in a run tries to get
## back in a few times (the host keeps their survivor), then goes to the
## start screens.
func _on_net_failed(why: String) -> void:
	if net_puppet:
		var session := NetSession.ensure(get_tree())
		session.retries += 1
		var wait := NetCodec.retry_delay(session.retries, NetSession.RETRIES)
		if wait > 0.0 and not session.last_route.is_empty() and not ended:
			alert("연결이 끊겼다. 다시 들어가는 중… (%d/%d)" % [session.retries, NetSession.RETRIES])
			get_tree().create_timer(wait, true, false, true).timeout.connect(func() -> void:
				var err := session.rejoin()
				if err != "":
					_on_net_failed(err))
			return
		session.retries = 0
		net = null
		alert(why + " — 처음 화면으로 돌아간다")
		ended = true
		_net_quit_t = 4.0
		return
	net = null
	if in_lobby:
		in_lobby = false
		choosing_team = true
		toast(why)


## Host, R after a run: everyone plays again from the start, same seats.
func _net_restart() -> void:
	var seed := randi()
	var first := clampi(int(_args.get("region", 1)) - 1, 0, maxi(journey.regions.size() - 1, 0))
	var cfg := _net_cfg(seed)
	cfg["region"] = first
	net.relaunch_cfg = {"seed": seed, "restart": true, "team": survivors.size(),
		"profile": profile.id if _save_enabled and profile else "", "mix": team_mix, "bot_skill": bot_skill_id, "difficulty": zombie_difficulty_id}
	net.send_start(cfg)
	Journey.current = null
	get_tree().paused = false
	Engine.time_scale = fx.base_time_scale
	get_tree().reload_current_scene()
