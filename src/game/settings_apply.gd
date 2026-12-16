class_name SettingsApply
extends RefCounted
## Pushes [GameSettings] into the engine: audio bus volumes, window mode,
## vsync, frame cap, 3D resolution and key bindings. The parts that belong
## to one run (graphics preset, flashlight shadows, shake) are applied by
## [method Game.apply_settings].
## Usage: `SettingsApply.audio(s)`, `SettingsApply.display(s, get_viewport())`,
## `SettingsApply.keys(s)`.

const MUSIC_BUS := "Music"
const SFX_BUS := "SFX"


## Creates the Music (with a soft reverb) and SFX buses, both into Master,
## if they are missing.
static func ensure_buses() -> void:
	for bus_name in [MUSIC_BUS, SFX_BUS]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus_name)
			AudioServer.set_bus_send(i, "Master")
			if bus_name == MUSIC_BUS:
				# A little room around the synthesized instruments.
				var rv := AudioEffectReverb.new()
				rv.room_size = 0.6
				rv.damping = 0.5
				rv.wet = 0.22
				rv.dry = 0.9
				AudioServer.add_bus_effect(i, rv)


## Sets the master, music and effects volumes.
static func audio(s: GameSettings) -> void:
	ensure_buses()
	_set_bus("Master", s.master)
	_set_bus(MUSIC_BUS, s.music)
	_set_bus(SFX_BUS, s.sfx)


static func _set_bus(bus_name: String, v: float) -> void:
	var i := AudioServer.get_bus_index(bus_name)
	if i < 0:
		return
	AudioServer.set_bus_volume_db(i, GameSettings.to_db(v))
	AudioServer.set_bus_mute(i, v <= 0.001)


## Window mode, vsync, frame cap and 3D resolution. Skipped headless.
static func display(s: GameSettings, vp: Viewport) -> void:
	Engine.max_fps = s.fps_limit
	if vp:
		vp.scaling_3d_scale = s.render_scale
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if s.render_scale >= 0.99 else Viewport.SCALING_3D_MODE_FSR
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if s.vsync else DisplayServer.VSYNC_DISABLED)
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if s.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	var now := DisplayServer.window_get_mode()
	var is_full := now == DisplayServer.WINDOW_MODE_FULLSCREEN or now == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if is_full != s.fullscreen:
		DisplayServer.window_set_mode(want)


## Rebinds the rebindable actions' keyboard keys (mouse buttons are kept).
static func keys(s: GameSettings) -> void:
	InputSetup.ensure_actions()
	for row in GameSettings.REBINDABLE:
		var action: String = row[0]
		if not InputMap.has_action(action):
			continue
		for ev in InputMap.action_get_events(action):
			if ev is InputEventKey:
				InputMap.action_erase_event(action, ev)
		var main := s.key_for(action)
		var all: Array[int] = s.extra_keys(action)
		if main > 0:
			all.push_front(main)
		for key in all:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)


## Short name of physical key [param key] for the screen ("W", "Tab", "Shift").
static func key_name(key: int) -> String:
	if key <= 0:
		return "-"
	var shown := DisplayServer.keyboard_get_keycode_from_physical(key) if DisplayServer.get_name() != "headless" else key
	var t := OS.get_keycode_string(shown if shown != KEY_NONE else key)
	return {"Space": "Space", "Escape": "Esc", "Control": "Ctrl"}.get(t, t)
