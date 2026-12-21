class_name InputSetup
extends RefCounted
## Registers the game's input actions at startup, so the bindings live in one
## readable place instead of project.godot's serialized events.

const KEYS := {
	# Moving (left hand on WASD, thumb on Space, little finger on Shift/Ctrl).
	"move_up": [KEY_W, KEY_UP],
	"move_down": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"sprint": [KEY_SHIFT],
	"walk": [KEY_CTRL],
	"roll": [KEY_SPACE],
	# Around WASD: E does things (hold), R does them with a teammate, Q talks
	# to the team, F is the flashlight.
	"interact": [KEY_E],
	"coop": [KEY_R],
	"ping": [KEY_Q],
	"flashlight": [KEY_F],
	# Number row = what is in my hands or goes in my body.
	"weapon_melee": [KEY_1],
	"weapon_gun": [KEY_2],
	"eat": [KEY_3],
	"use_med": [KEY_4],
	"use_antidote": [KEY_5],
	# Throwing at the mouse.
	"throw_decoy": [KEY_T],
	"throw_molotov": [KEY_V],
	# Bag, workbench, trades and screens.
	"inventory": [KEY_TAB, KEY_I],
	"craft_next": [KEY_C],
	"craft_prev": [KEY_X],
	"trade_yes": [KEY_Y],
	"trade_no": [KEY_N],
	"ask_team": [KEY_J],
	"toggle_goals": [KEY_K, KEY_M],  # K first; M kept for old habits.
	"help": [KEY_H],
	# Night preparation.
	"team_plan": [KEY_G],
	"power": [KEY_B],
	# Fixed (not rebindable).
	"guide_skip": [KEY_F1],
	"travel": [KEY_ENTER, KEY_KP_ENTER],
	"pause": [KEY_ESCAPE],
	# Only on the results screen, so it may share R with "coop".
	"restart": [KEY_R],
	# Skips to the next day or night; only with the --dev argument.
	"debug_skip": [KEY_F9],
}


## Adds every action that is not already defined. Safe to call repeatedly.
static func ensure_actions() -> void:
	for action in KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			for key in KEYS[action]:
				var ev := InputEventKey.new()
				ev.physical_keycode = key
				InputMap.action_add_event(action, ev)
	if not InputMap.has_action("ping_wheel"):
		InputMap.add_action("ping_wheel")
		var mm := InputEventMouseButton.new()
		mm.button_index = MOUSE_BUTTON_MIDDLE
		InputMap.action_add_event("ping_wheel", mm)
	if not InputMap.has_action("attack"):
		InputMap.add_action("attack")
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("attack", mb)
