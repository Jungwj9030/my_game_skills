class_name InputSetup
extends RefCounted
## Registers the game's input actions at startup, so the bindings live in one
## readable place instead of project.godot's serialized events.

const KEYS := {
	"move_up": [KEY_W, KEY_UP],
	"move_down": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"interact": [KEY_E],
	"weapon_melee": [KEY_1],
	"weapon_gun": [KEY_2],
	"eat": [KEY_F],
	"use_med": [KEY_H],
	"use_antidote": [KEY_R],
	"team_plan": [KEY_G],
	"power": [KEY_B],
	"guide_skip": [KEY_F1],
	"ping": [KEY_Q],
	"call_wheel": [KEY_Z],
	"flashlight": [KEY_L],
	"coop": [KEY_U],
	"toggle_goals": [KEY_M],
	"craft_next": [KEY_C],
	"inventory": [KEY_TAB, KEY_I],
	"trade_yes": [KEY_Y],
	"trade_no": [KEY_N],
	"craft_prev": [KEY_X],
	"throw_decoy": [KEY_T],
	"throw_molotov": [KEY_V],
	"sprint": [KEY_SHIFT],
	"walk": [KEY_CTRL],
	"roll": [KEY_SPACE],
	"travel": [KEY_ENTER, KEY_KP_ENTER],
	"pause": [KEY_ESCAPE],
	"restart": [KEY_R],
	"debug_skip": [KEY_N],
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
