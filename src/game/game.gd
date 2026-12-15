class_name Game
extends Node3D
## Root of one run of "서울, 세 번의 밤" (low-poly 3D, quarter view): owns the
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
## [br]`--quit-at=S`  print a run summary and quit after S game seconds
## [br]`--zoom=X`   camera distance multiplier (close-up screenshots)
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
## [br]`--boss`  a boss appears right away (testing)
## [br]`--blueprints=all`  the demo character knows every weapon blueprint
## [br]`--auto-travel`  after winning a region, move on by itself (testing)
## [br]`--gfx=low`  skip SSAO, night mist and smoke columns (slow PCs)
## [br]`--event=ID`  today's random event is ID (rescue, heli, horde_pass), early
## [br]`--host[=N]`  open an online room at once; start when N people are in
##   (default 2). Testing; players normally use H on the team screen
## [br]`--join=IP`  join the room at IP at once (testing; normally J)
## [br]`--net-wander`  a joined friend walks and swings by itself (testing)
## [br]`--name=X`  the demo character's name (testing)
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
const CAM_PITCH := 58.0
const ITEM_NAMES := {"food": "음식", "med": "약", "antidote": "해독제", "planks": "판자", "ammo": "탄약",
	"bolts": "화살", "scrap": "고철", "cloth": "천", "parts": "부품", "fuel": "기름", "molotov": "화염병",
	"decoy": "폭죽 미끼", "adrenaline": "아드레날린"}

var balance: Balance
var cycle: DayNightCycle
var stash: TeamStash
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
## Kind of the last ping: "here", "ammo", "danger" or "help" (see [constant PINGS]).
var ping_kind := "here"
## Who sent the last ping ("help" follows them).
var ping_by: Survivor = null
## Ping wheel state for the HUD (middle mouse held).
var ping_wheel_open := false
var ping_wheel_center := Vector2.ZERO
var ping_wheel_world := Vector2.ZERO
var ping_wheel_choice := ""
var _ping_mat: StandardMaterial3D
## Pings: what each says and its colour. The wheel puts them up/right/down/left.
const PINGS := {
	"ammo": {"text": "여기 탄약!", "color": "ffd24a", "reply": "챙길게!"},
	"danger": {"text": "위험!", "color": "ff4a3a", "reply": "조심해!"},
	"help": {"text": "도와줘!", "color": "7dff8a", "reply": "간다!"},
	"here": {"text": "여기로 모여!", "color": "5fd0ff", "reply": "알았어!"},
}
const WHEEL_ORDER := ["ammo", "danger", "help", "here"]
var player: Survivor
var fx: Fx
var sfx: Sfx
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
## True when the profession screen makes a new character.
var making_character := false
## Teammate jobs: "balanced", "same" or "random".
var team_mix := "balanced"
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
var _next_zid := 0
var _net_quit_t := 0.0
var _wander_t := 0.0
var _wander_dir := Vector2.ZERO


func _ready() -> void:
	InputSetup.ensure_actions()
	font = load("res://assets/fonts/NanumSquareRoundB.ttf")
	balance = Balance.load_file()
	_args = _parse_args()
	rng.seed = int(_args.get("seed", Time.get_ticks_usec()))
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
	cycle = DayNightCycle.from_balance(balance)
	stash = TeamStash.from_balance(balance)
	recipes = RecipeBook.from_defs(balance.dict("recipes"))
	noise = NoiseMeter.from_defs(balance.dict("noise"))
	weather = Weather.of("clear", balance.dict("weather.kinds"))
	_phase_muls = balance.dict("day_night.day")
	scaling = TeamScaling.from_defs(balance.dict("team_scaling"), 4)
	_event_deck = EventDeck.new(balance.dict("events.deck"), rng)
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
	world.build(World.load_map(str(region.get("map", World.MAP_PATH))), balance, rng, font)
	fx = Fx.new()
	add_child(fx)
	if _args.has("timescale"):
		fx.base_time_scale = float(_args["timescale"])
		Engine.time_scale = fx.base_time_scale
	_zombie_layer = Node3D.new()
	add_child(_zombie_layer)
	_setup_environment()
	_spawn_survivors()
	_setup_view()
	cycle.phase_changed.connect(_on_phase_changed)
	cycle.dusk_started.connect(func(_n: int) -> void:
		sfx.play_ui("warning", -4.0)
		alert(str(balance.get_value("alerts.dusk", "해가 진다!"))))
	cycle.run_won.connect(func() -> void: _end(true))
	cycle.dusk_started.connect(func(_n: int) -> void: _turn_stranded())
	if net:
		sync = NetSync.new()
		add_child(sync)
		sync.setup(self, net)
		net.friend_left.connect(_on_friend_left)
		net.failed.connect(_on_net_failed)
	if net_puppet:
		_begin_puppet()
		return
	if net and net.is_host() and bool(net.relaunch_cfg.get("restart", false)):
		# Online "다시 하기": same people, same seats, a fresh journey.
		var cfg := net.relaunch_cfg
		net.relaunch_cfg = {}
		team_mix = str(cfg.get("mix", "balanced"))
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
		if _args.has("team"):
			team_mix = str(_args.get("mix", team_mix))
		get_tree().paused = true
		if _args.has("host") or _args.has("join"):
			# Test shortcut: a throwaway character (--class, --level, --name),
			# straight to the room.
			profile = _demo_profile(str(_args.get("class", "nurse")))
			_save_enabled = false
			choosing_character = false
			choosing_team = true
			if _args.has("host"):
				open_room.call_deferred()
			else:
				join_room.call_deferred(str(_args["join"]))


## Starts the clock: night (with --night) or the first day.
func _begin_run() -> void:
	if _args.has("give"):
		for id in str(_args["give"]).split(","):
			player.loadout.equip(id, player.loadout.default_grade())
			var ammo := player.loadout.ammo_of(player.loadout.slot_of(id))
			if ammo != "":
				stash.add(ammo, 20)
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
	if _args.has("boss"):
		spawn_boss(player.plane_pos() + Vector2(0, -12))


## True while a start screen (character, job, team size) is up.
func in_menu() -> bool:
	return choosing_team or choosing_profession or choosing_character or in_lobby


## A throwaway character for demo runs (`--class`, `--level`); never saved.
func _demo_profile(job: String) -> CharacterProfile:
	var c := CharacterProfile.create("", str(_args.get("name", "나")), job if Profession.IDS.has(job) else "nurse")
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
	for item in scaling.start_bonus:
		stash.add(str(item), int(scaling.start_bonus[item]))


## Called by the job screen when making a new character: it gets job
## [param id] and a name, is saved, and the team screen comes up.
func choose_profession(id: String) -> void:
	if not choosing_profession:
		return
	choosing_profession = false
	making_character = false
	profile = roster.add(_new_name(), id)
	if profile == null:
		profile = _demo_profile(id)
	SaveStore.save_roster(roster)
	sfx.play_ui("click")
	choosing_team = true


func _new_name() -> String:
	var names: Array = balance.get_value("character_names", ["생존자"])
	var used := {}
	for c in roster.characters:
		used[c.name] = true
	var free: Array = names.filter(func(n: Variant) -> bool: return not used.has(n))
	if free.is_empty():
		return "생존자 %d" % (roster.characters.size() + 1)
	return str(free[rng.randi_range(0, free.size() - 1)])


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
		s.set_profession_data(ids[k], c.profession_data(defs, prog))
		if s.craft_choice == "" and not recipes.order.is_empty():
			s.craft_choice = recipes.order[0]


## Fresh-start items: each job's start ammo and the character's perks.
func _add_start_items() -> void:
	for s in survivors:
		stash.add("ammo", int(s.profession.bonus("start_ammo")))
	var items := profile.start_items(balance.dict("progression"))
	for item in items:
		stash.add(str(item), int(items[item]))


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
		var s := Survivor.new()
		s.setup(self, k, NAMES[k], VEST_COLORS[k], k != 0)
		s.controller = BotBrain.new(rng) if (k != 0 or _autoplay) else PlayerController.new()
		if k == 0 and _args.has("idle"):
			s.controller = null
		s.position = World.to3(center + offsets[k])
		s.went_down.connect(_on_survivor_down)
		add_child(s)
		survivors.append(s)
	player = survivors[0]


func _setup_environment() -> void:
	look = Look.new()
	add_child(look)
	look.setup(world, str(_args.get("gfx", "")) == "low")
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
		add_child(sl)
		_shelter_lights.append(sl)
	for p in world.streetlights:
		var l := OmniLight3D.new()
		l.light_color = Color("ffb35c")
		l.omni_range = 9.0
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
	_hurt_flash = maxf(_hurt_flash - delta * 1.5, 0.0)
	var low := not player.stats.is_downed and player.stats.hp < player.stats.max_hp * 0.35 and not ended
	_hurt.modulate.a = maxf(_hurt_flash, (0.35 + 0.15 * sin(_run_time * 6.0)) if low else 0.0)
	var night := cycle.phase == DayNightCycle.Phase.NIGHT
	sfx.set_loop_volume("rain", (-10.0 if night else -16.0) if _rain.emitting else -80.0, delta)
	sfx.set_loop_volume("drone", -8.0 if night else (-16.0 if cycle.is_dusk() else -80.0), delta)
	sfx.set_loop_volume("heartbeat", -2.0 if low else -80.0, delta)
	var calm := cycle.phase == DayNightCycle.Phase.DAY and not cycle.is_dusk() and not in_menu()
	sfx.set_loop_volume("music_day", -20.0 if calm and not ended else -80.0, delta * 0.5)
	sfx.set_loop_volume("music_night", -13.0 if night and not ended else -80.0, delta * 0.5)
	if ping_time_left > 0.0:
		if ping_kind == "help" and ping_by and is_instance_valid(ping_by):
			ping_pos = ping_by.plane_pos()
		_ping_marker.visible = true
		_ping_marker.position = World.to3(ping_pos, 1.5)
		var pulse := 1.0 + 0.3 * sin(_run_time * 8.0)
		_ping_marker.scale = Vector3(pulse, 1.0, pulse)
	else:
		_ping_marker.visible = false
	_update_camera(delta)
	if _args.has("shots") and _run_time >= _next_shot:
		_next_shot += float(_args.get("shot-every", 30.0))
		var img := get_viewport().get_texture().get_image()
		if img:
			img.save_png("%s/shot_%04d.png" % [_args["shots"], int(_run_time)])
	if _args.has("auto-travel") and ended and won and not journey.is_last():
		_auto_travel_t += delta
		if _auto_travel_t > 2.0:
			print(run_summary())
			travel_on()
			return
	if _args.has("quit-at") and _run_time >= float(_args["quit-at"]):
		print(run_summary())
		get_tree().quit()


## One-line state summary for smoke runs.
func run_summary() -> String:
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
	for s in survivors:
		crafted += s.stats.items_crafted
		if s.stats.infected:
			sick += 1
	return "RUN weather=%s spotted=%d bp=%d region=%s boss=%s boss_kills=%d event=%s team=%d hordes=%d t=%.0f phase=%s night=%d ended=%s won=%s downed=%d infected=%d zombies=%d goals=%d crafted=%d traps=%d stash=%s weapons=%s barricades=%s" % [
		weather.id, spotted_count, profile.blueprints.size() if profile else 0, region.get("id", "?"), ("%d/%d" % [int(boss.hp), int(boss.max_hp)]) if boss and is_instance_valid(boss) else "-", boss_kills, event_id,
		survivors.size(), noise_hordes, _run_time, DayNightCycle.Phase.keys()[cycle.phase], cycle.night_index, ended, won, downed, sick, zombies.size(),
		goals.done_count() if goals else 0, crafted, traps.size(), stash.counts, ",".join(weapons), ", ".join(bars)]


func _physics_process(delta: float) -> void:
	if net_puppet:
		_update_lighting()
		return
	if ended:
		return
	cycle.advance(delta)
	noise.tick(delta)
	if _args.has("throw-test") and cycle.is_dusk() and not _threw:
		_threw = true
		var b := world.barricades[0]
		stash.add("decoy")
		stash.add("molotov")
		throw_item(player, "decoy", b.outer_point() + b.normal * 9.0)
		throw_item(player, "molotov", b.outer_point() + b.normal * 3.0)
	ping_time_left = maxf(ping_time_left - delta, 0.0)
	_gas_toast = maxf(_gas_toast - delta, 0.0)
	if cycle.phase == DayNightCycle.Phase.NIGHT and _wave:
		_night_elapsed += delta
		for e in _wave.pop_due(_night_elapsed):
			_spawn_wave_zombie(e["type"])
		if cycle.night_index >= cycle.nights_to_win and not _boss_spawned \
				and _night_elapsed >= cycle.night_seconds * balance.f("boss.spawn_night_progress", 0.3):
			_boss_spawned = true
			spawn_boss(world.random_edge_point(rng))
	if cycle.phase == DayNightCycle.Phase.DAY and event_id == "" and cycle.phase_progress() >= _event_at:
		_start_event(str(_args["event"]) if _args.has("event") else _event_deck.draw())
	_tick_flare(delta)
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
	if in_menu():
		return
	if net and event.is_action_pressed("pause") and not ended:
		toast("온라인에서는 멈출 수 없다")
	elif net_puppet and (event.is_action_pressed("travel") or event.is_action_pressed("restart")) and ended:
		toast("다음 판은 방장이 정한다")
	elif net_puppet and event.is_action_pressed("team_plan") and not ended:
		do_action(player, "plan")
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
	elif event.is_action_pressed("debug_skip") and not ended:
		cycle.skip_phase()
	elif event.is_action_pressed("team_plan") and not ended:
		team_together = not team_together
		sfx.play_ui("click")
		toast("밤 계획: %s" % ("동료들이 내가 있는 건물로 모인다" if team_together else "동료들은 %s, 나는 따로" % world.safehouse.name))


func _update_lighting() -> void:
	# 0 = full day, 1 = full night; dusk blends over its warning window.
	var k := 0.0
	if cycle.phase == DayNightCycle.Phase.NIGHT:
		k = 1.0
	elif cycle.is_dusk():
		k = clampf(1.0 - cycle.time_left / cycle.dusk_warning_seconds, 0.0, 1.0)
	var dusk := sin(k * PI)
	look.update(k, dusk, float(region.get("fog", 1.0)) * weather.mul("fog"), world.indoor,
		World.to3(_cam_target), get_process_delta_time())
	var wet_to := 1.0 if weather.is_raining() and not world.indoor else 0.0
	if _wet != wet_to:
		_wet = move_toward(_wet, wet_to, get_process_delta_time() * 0.08)
		world.set_wet(_wet)
	var lights_on := k > 0.5 or world.indoor
	var flicker := 0.4 + 0.6 * float(int(_run_time * 7.0) % 9 != 0)
	for i in _street_lights.size():
		_street_lights[i].light_energy = (2.2 * (flicker if i == 3 else 1.0)) if lights_on else 0.0
	_safehouse_light.light_energy = 1.4 if lights_on else 0.0
	for sl in _shelter_lights:
		sl.light_energy = 1.0 if lights_on else 0.0
	if lights_on != _night_windows_on:
		_night_windows_on = lights_on
		world.set_night_lights(lights_on)
	for s in survivors:
		s.set_flashlight(lights_on and not s.stats.is_downed)
	_vignette.modulate.a = lerpf(_vignette.modulate.a, 0.85 if k > 0.5 else (0.55 if world.indoor else 0.35), 0.03)


func _update_camera(delta: float) -> void:
	var box := Rect2(player.plane_pos(), Vector2.ZERO)
	for s in survivors:
		box = box.expand(s.plane_pos())
	# Follow the player; widen to keep teammates in view, up to a limit.
	var spread := maxf(box.size.x * 0.6, box.size.y)
	var want_dist := clampf(14.0 + spread * 0.6, 17.0, 27.0)
	want_dist *= float(_args.get("zoom", 1.0))
	var want := player.plane_pos().lerp(box.get_center(), 0.35 if spread < 26.0 else 0.0)
	var t := clampf(delta * 3.0, 0.0, 1.0)
	_cam_target = _cam_target.lerp(want, t)
	_cam_dist = lerpf(_cam_dist, want_dist, t * 0.5)
	var pitch := deg_to_rad(CAM_PITCH)
	var focus := World.to3(_cam_target, 0.5)
	camera.position = focus + Vector3(0, sin(pitch), cos(pitch)) * _cam_dist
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
		_wave = WavePlan.build(counts, cycle.night_seconds, balance.f("night_spawn_fraction", 0.75))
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
		toast("%d번째 밤이 왔다. 새벽까지 버텨라!" % night_index)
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
	toast("목표 달성: %s → 보상 %s" % [goal.get("text", ""), Game.items_text(parts)])


## A survivor finished one search at [param spot].
func on_searched(s: Survivor, spot: LootSpot) -> void:
	var found := spot.search()
	for item in found:
		stash.add(item)
		goals.on_found(item)
	if not (spot is SupplyCrate) and rng.randf() < s.profession.bonus("extra_loot_chance"):
		var extra := spot.table.roll()
		if extra != "":
			found.append(extra)
			stash.add(extra)
			goals.on_found(extra)
	s.stats.items_found += found.size()
	sfx.play("pickup", s.global_position, -2.0 if not s.is_bot else -10.0)
	if spot is SupplyCrate:
		goals.on_supply_opened()
		sfx.play_ui("revive")
		toast("%s: 보급 상자 → %s" % [s.display_name, Game.items_text(found)])
		if (spot as SupplyCrate).always_weapon or rng.randf() < balance.f("supply_drop.weapon_chance", 1.0):
			_offer_weapon(s, (spot as SupplyCrate).bonus_weapon, "heli" if (spot as SupplyCrate).always_weapon else "supply")
		if (spot as SupplyCrate).always_weapon:
			_grant_blueprint("헬기 보급 상자에서", balance.i("blueprints.heli", 1))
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
	sfx.play("hurt", s.global_position, 2.0, 0.3)
	if not s.is_bot:
		personal(s, "alert", [str(balance.get_value("alerts.infected", "감염됐다!"))])
	else:
		toast("%s 감염됨! 해독제나 간호사 치료가 필요하다" % s.display_name)


## [param s] is standing in a stinker's gas this frame.
func on_gassed(s: Survivor) -> void:
	if s.is_bot:
		return
	personal(s, "hurt", [0.3])
	if _gas_toast <= 0.0:
		_gas_toast = 6.0
		personal(s, "toast", ["독한 악취! 가까이 가지 말고 총으로 쏴라"])


## Why [param s] cannot make recipe [param id] right now ("" when it can).
func craft_blocker(s: Survivor, id: String) -> String:
	if not recipes.recipes.has(id):
		return "제작법 없음"
	if recipes.locked(id, s.blueprints if s.peer_id != 0 else (profile.blueprints if profile else [])):
		return "설계도 필요"
	var missing := recipes.missing(stash, id)
	if not missing.is_empty():
		var parts: Array[String] = []
		for item in missing:
			parts.append("%s %d개" % [ITEM_NAMES.get(item, item), int(missing[item])])
		return ", ".join(parts) + " 부족"
	var r := recipes.get_recipe(id)
	if r.get("trap", false) and trap_slot() == null:
		return "함정 놓을 자리 없음"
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
	if not recipes.craft(stash, id, s.profession.id):
		return
	s.stats.items_crafted += 1
	if goals:
		goals.on_crafted()
	var r := recipes.get_recipe(id)
	sfx.play("craft", s.global_position, 0.0, 0.1)
	fx.splinters(World.to3(world.workbench_pos, 1.0), 4)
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


## Night zombies arrive in hordes of "night_group_size", each from one side.
func _spawn_wave_zombie(type: String) -> void:
	var group := _spawned_this_night / maxi(balance.i("night_group_size", 6), 1)
	_spawned_this_night += 1
	if not _group_side.has(group):
		_group_side[group] = rng.randi_range(0, 3)
		var names := ["북쪽", "남쪽", "서쪽", "동쪽"]
		toast("%s에서 무리가 몰려온다!" % names[_group_side[group]])
		var side_pos := [Vector2(world.size.x * 0.5, 0), Vector2(world.size.x * 0.5, world.size.y),
			Vector2(0, world.size.y * 0.5), Vector2(world.size.x, world.size.y * 0.5)]
		var toward: Vector2 = (side_pos[_group_side[group]] as Vector2).lerp(player.plane_pos(), 0.6)
		sfx.play("groan2", World.to3(toward), 4.0, 0.1)
	_spawn_zombie(type, world.random_edge_point(rng, _group_side[group]), true)


func _spawn_day_zombies() -> void:
	var counts: Array = balance.get_value("day_zombies", [6])
	var n := scaling.count(int(counts[mini(cycle.night_index - 1, counts.size() - 1)]))
	var specials: Array = balance.get_value("day_specials", [])
	if not specials.is_empty():
		var today: Dictionary = specials[mini(cycle.night_index - 1, specials.size() - 1)]
		for type in today:
			for _i in scaling.count(int(today[type])):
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
		for _i in (scaling.count(lurkers) if lurkers > 0 else 0):
			var r := sh.rect.grow(-1.2)
			var p := Vector2(rng.randf_range(r.position.x, r.end.x), rng.randf_range(r.position.y, r.end.y))
			_spawn_zombie("normal", p, false, sh.zombie_outfit).lurk_in = sh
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
	var drop := balance.dict("zombie_drops." + z.outfit)
	if drop.is_empty() or rng.randf() >= float(drop.get("chance", 0.0)):
		return
	var items: Dictionary = drop.get("items", {})
	var parts: Array[String] = []
	for item in items:
		stash.add(item, int(items[item]))
		for k in int(items[item]):
			parts.append(item)
	sfx.play("pickup", z.global_position, -6.0)
	toast("좀비 몸에서 %s" % Game.items_text(parts))


func _on_survivor_down(s: Survivor) -> void:
	sfx.play("down", s.global_position, 2.0)
	personal(s, "shake", [0.5])
	if stash.take("adrenaline"):
		s.self_revive_in = balance.f("survivor.adrenaline_seconds", 3.0)
		toast("%s 쓰러짐! 아드레날린 주사를 놓는다..." % s.display_name)
		return
	toast("%s 쓰러짐! 가까이 가서 E 길게 눌러 살려라" % s.display_name)
	if s.is_bot:
		s.say("일으켜 줘!", Color("7dff8a"), 3.5)
	for o in survivors:
		if not o.stats.is_downed or o.self_revive_in > 0.0:
			return
	_end(false)


## Adds screen shake for an event at [param pos], fading with distance.
func shake_at(pos: Vector3, amount: float) -> void:
	var d := World.to2(pos).distance_to(_cam_target)
	fx.shake(amount * clampf(1.0 - d / 28.0, 0.0, 1.0))


## A zombie hit [param s] from plane direction [param dir].
func on_survivor_hit(s: Survivor, dir: Vector2) -> void:
	fx.blood(s.global_position + Vector3(0, 1.1, 0), World.to3(dir), 6, Color("8a1a1a"))
	s.flinch()
	sfx.play("hurt", s.global_position, 0.0 if s == player else -6.0, 0.15)
	personal(s, "shake", [0.3])
	personal(s, "hurt", [0.7])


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
	if s.stats.is_downed or not stash.take(kind):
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
	if _gas_toast <= 0.0:
		_gas_toast = 4.0
		personal(s, "toast", ["앗 뜨거! 불에서 나와라"])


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
	for z in zombies:
		if absf(z.global_position.x - s.global_position.x) <= r + z.radius and me.distance_to(z.plane_pos()) <= r + z.radius:
			contacts += 1
	if s.stealth.tick(delta, s.motion, contacts, weather.mul("fill_mul")):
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
		if world.shelter_at(s.plane_pos()) == null:
			personal(s, "toast", ["들켰다! 멈춰 서거나 Ctrl로 걸어서 따돌려라"])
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


## Wheel option for a mouse offset [param off] from the wheel centre
## (up 탄약, right 위험, down 도와줘, left 모여), or "" inside the dead zone.
static func wheel_choice(off: Vector2) -> String:
	if off.length() < 24.0:
		return ""
	var a := fposmod(off.angle() + PI / 2.0 + PI / 4.0, TAU)
	return WHEEL_ORDER[int(a / (PI / 2.0)) % 4]


## What a quick ping at [param pos] means: 위험 near a zombie, 여기 탄약 near
## supplies (a loot spot with loot, a supply crate), else 여기로 모여.
func auto_ping_kind(pos: Vector2) -> String:
	for z in zombies:
		if z.plane_pos().distance_to(pos) <= 2.5:
			return "danger"
	for spot in world.loot_spots:
		if spot.has_loot() and spot.plane_pos().distance_to(pos) <= 2.0:
			return "ammo"
	for c in [crate, event_crate]:
		if c and is_instance_valid(c) and World.to2(c.global_position).distance_to(pos) <= 2.5:
			return "ammo"
	return "here"


## [param by] pings plane point [param pos] with [param kind] ("auto" picks
## one, see [method auto_ping_kind]). Bots walk there for a while ("help"
## follows the pinger), the pinger says it, and a teammate answers.
func set_ping(pos: Vector2, kind: String = "auto", by: Survivor = null) -> void:
	if by == null:
		by = player
	if kind == "auto" or not PINGS.has(kind):
		kind = auto_ping_kind(pos)
	var p: Dictionary = PINGS[kind]
	ping_kind = kind
	ping_by = by
	ping_pos = by.plane_pos() if kind == "help" else pos
	ping_time_left = balance.f("bots.ping_follow_seconds", 12.0)
	var col := Color(str(p["color"]))
	_ping_mat.albedo_color = Color(col, 0.7)
	by.say(str(p["text"]), col)
	sfx.play_ui("ping", -6.0)
	toast("%s: %s" % [by.display_name, p["text"]])
	pings_sent += 1
	for s in survivors:
		if s != by and s.is_bot and not s.stats.is_downed:
			s.say(str(p["reply"]), Color("dfe6ee"), 1.8)
			break


## Shows a short message in the HUD log (online: on everyone's screen).
func toast(msg: String) -> void:
	if net and net.is_host() and _running():
		net.send_msg("toast", [msg])
	if _hud:
		_hud.push_message(msg)


## Shows a 재난문자-style alert banner (online: on everyone's screen).
func alert(msg: String) -> void:
	if net and net.is_host() and _running() and msg != "":
		net.send_msg("alert", [msg])
	if _hud and msg != "":
		_hud.show_alert(msg)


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
	won = p_won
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
				"crafted": s.stats.items_crafted, "found": s.stats.items_found, "kill_types": s.kill_types})
		net.send_msg("end", [p_won, per, boss_kills, pings_sent])


## Spawns the boss 거인 at plane point [param at].
func spawn_boss(at: Vector2) -> Boss:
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
	sfx.play_ui("warning", 0.0)
	sfx.play("scream", World.to3(at), 8.0, 0.05)
	alert("[재난문자] 대형 변이체 '%s' 출현! 한 사람만 집요하게 노립니다." % balance.get_value("boss.name", "거인"))
	toast("거인은 한 명만 노린다(빨간 화살표). 등 뒤 빨간 혹을 치면 2배!")
	toast("빨간 원·빨간 길이 보이면 Space로 굴러서 피해라")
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
		stash.add(str(item), int(drops[item]))
		for k in int(drops[item]):
			parts.append(str(item))
	sfx.play_ui("revive", 2.0)
	fx.shake(0.6)
	alert("거인을 쓰러뜨렸다! 몸에서 %s" % Game.items_text(parts))
	boss = null
	_grant_blueprint("거인의 몸에서", balance.i("blueprints.boss", 1))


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
	alert(str(data.get("alert", "")))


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
		return "구조 요청"
	return "헬기 보급"


## [param s] rescued today's stranded survivor.
func on_rescued(s: Survivor) -> void:
	var reward := balance.dict("events.rescue.reward")
	var parts: Array[String] = []
	for item in reward:
		stash.add(str(item), int(reward[item]))
		for k in int(reward[item]):
			parts.append(str(item))
	sfx.play_ui("revive", 0.0)
	toast("%s: 생존자를 구했다! 답례로 %s" % [s.display_name, Game.items_text(parts)])


## Dusk: a survivor nobody came for turns.
func _turn_stranded() -> void:
	if stranded and is_instance_valid(stranded) and stranded.waiting():
		var p := stranded.plane_pos()
		stranded.queue_free()
		stranded = null
		_spawn_zombie("runner", p, true)
		sfx.play("scream", World.to3(p), 4.0, 0.1)
		toast("구조 무전이 끊겼다… 그 생존자는 좀비가 됐다")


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
		snap.append({"melee": s.loadout.melee, "gun": s.loadout.gun, "body": s.loadout.body,
			"grades": s.loadout.grades.duplicate(), "wear": s.loadout.wear.duplicate(),
			"hp_ratio": s.stats.hp / s.stats.max_hp if not s.stats.is_downed else 0.3, "infected": s.stats.infected})
		journey.professions.append(s.profession.id)
	journey.team_size = survivors.size()
	journey.mix = team_mix
	journey.character_id = profile.id if _save_enabled else ""
	if not journey.travel(stash.counts, snap):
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
		"blueprints":
			if args.size() > 0 and args[0] is Array:
				s.blueprints = args[0]


func _me_info() -> Dictionary:
	var prog := balance.dict("progression")
	if profile == null:
		return {"name": "생존자", "job": "nurse", "xp": 0, "level": 1, "blueprints": []}
	return {"id": profile.id, "name": profile.name, "job": profile.profession, "xp": profile.xp,
		"level": profile.level(prog), "blueprints": profile.blueprints}


func _wire_net() -> void:
	net.game = self
	if not net.friend_left.is_connected(_on_friend_left):
		net.friend_left.connect(_on_friend_left)
	if not net.failed.is_connected(_on_net_failed):
		net.failed.connect(_on_net_failed)


## Team screen, H: opens an online room; friends join with this computer's
## address. The lobby shows who is in; Enter starts.
func open_room() -> void:
	net = NetSession.ensure(get_tree())
	net.me = _me_info()
	var err := net.host()
	if err != "":
		net = null
		toast(err)
		return
	_wire_net()
	choosing_team = false
	in_lobby = true
	sfx.play_ui("click")
	if _args.has("host"):
		net.lobby_changed.connect(func() -> void:
			var want := int(_args["host"]) if str(_args["host"]).is_valid_int() else 2
			if in_lobby and net and net.humans() >= want:
				start_online.call_deferred())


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
	for s in survivors:
		names.append(s.display_name)
		jobs.append(s.profession.id)
		levels.append(s.level if s.level > 0 else (profile.level(prog) if profile else 1))
		bots.append(s.is_bot)
	return {"seed": seed, "region": journey.index, "team": survivors.size(),
		"names": names, "jobs": jobs, "levels": levels, "bots": bots, "mix": team_mix}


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
		s.level = c.level(prog)
		s.blueprints = f.get("blueprints", [])
		s.controller = RemoteController.new()
		s.set_profession_data(c.profession, c.profession_data(defs, prog))
		people += 1
	player.level = profile.level(prog) if profile else 1
	var extra := balance.dict("team_scaling.per_extra_person")
	scaling.zombie_mul *= 1.0 + float(extra.get("zombies", 0.0)) * (people - 1)
	scaling.hp_mul *= 1.0 + float(extra.get("zombie_hp", 0.0)) * (people - 1)


## Friend: builds the mirror of the host's run from [member NetSession.start_cfg].
func _begin_puppet() -> void:
	var cfg := net.start_cfg
	roster = SaveStore.load_roster()
	profile = roster.find(str(net.me.get("id", "")))
	_save_enabled = profile != null
	if profile == null:
		profile = _demo_profile(str(net.me.get("job", "nurse")))
	team_mix = str(cfg.get("mix", "balanced"))
	_set_team(int(cfg.get("team", 4)))
	var defs := balance.dict("professions")
	var prog := balance.dict("progression")
	var names: Array = cfg.get("names", [])
	var jobs: Array = cfg.get("jobs", [])
	var levels: Array = cfg.get("levels", [])
	var bots: Array = cfg.get("bots", [])
	var levels_xp: Array = prog.get("levels", [0])
	for k in survivors.size():
		var s := survivors[k]
		s.controller = null
		s.is_bot = bool(bots[k]) if k < bots.size() else true
		s.display_name = str(names[k]) if k < names.size() else s.display_name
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
	net.send_ready()
	toast("방장의 게임에 들어왔다. %s 자리" % player.display_name)
	alert(str(region.get("intro", balance.get_value("alerts.start", ""))))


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
			if _hud:
				_hud.push_message(str(args[0]))
		"alert":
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
		"throw":
			var t := Throwable.new()
			add_child(t)
			t.setup(self, str(args[0]), args[1], args[2])
		"heli":
			_fly_heli(args[0])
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
	boss_kills = int(args[2])
	_award_xp()
	_hud.show_results(won)


## Host: a friend's connection dropped; a bot takes over their survivor.
func _on_friend_left(_peer: int, seat: int, who: String) -> void:
	if in_menu() or seat >= survivors.size():
		return
	var s := survivors[seat]
	s.peer_id = 0
	s.is_bot = true
	s.controller = BotBrain.new(rng)
	toast("%s의 연결이 끊겼다. 봇이 대신 싸운다" % who)


## The connection failed or the host left.
func _on_net_failed(why: String) -> void:
	net = null
	if net_puppet:
		alert(why + " — 혼자 하기 화면으로 돌아간다")
		ended = true
		_net_quit_t = 4.0
	elif in_lobby:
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
		"profile": profile.id if _save_enabled and profile else "", "mix": team_mix}
	net.send_start(cfg)
	Journey.current = null
	get_tree().paused = false
	Engine.time_scale = fx.base_time_scale
	get_tree().reload_current_scene()
