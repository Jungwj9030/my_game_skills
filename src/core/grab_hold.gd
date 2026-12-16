class_name GrabHold
extends RefCounted
## A zombie has grabbed a survivor (붙잡힘): the survivor cannot move, swing
## or roll, the zombie bites every [member bite_interval] seconds, and only
## two things end it: struggling free (Space, mashed) or a teammate hitting
## the zombie (the caller ends it then). [member max_seconds] is a last
## safety so a hold never lasts forever.
##
## Struggling: each press adds [member per_press]; the bar slips back by
## [member decay] per second, so slow tapping never gets out. A bot
## struggles by itself at [member bot_presses_per_second].
## Numbers come from "grab" in game_balance.json. Pure rules, unit-tested.
##
## Usage: `var g := GrabHold.from_defs(defs)`; each frame
## `var r := g.tick(delta)` → {"bite": bool, "free": bool}; on a key press
## `g.struggle()`.

var per_press := 0.14
var decay := 0.3
var bite_interval := 0.9
var first_bite := 0.45
var max_seconds := 7.0
var bot_presses_per_second := 4.5
## 0 … 1: how close to breaking free.
var progress := 0.0
var elapsed := 0.0
var bites := 0
var _bite_in := 0.45
var _bot_carry := 0.0


## A new hold with numbers from the "grab" block.
static func from_defs(defs: Dictionary) -> GrabHold:
	var g := GrabHold.new()
	g.per_press = float(defs.get("struggle_per_press", g.per_press))
	g.decay = float(defs.get("struggle_decay_per_second", g.decay))
	g.bite_interval = maxf(float(defs.get("bite_interval", g.bite_interval)), 0.05)
	g.first_bite = float(defs.get("first_bite", g.first_bite))
	g.max_seconds = float(defs.get("max_seconds", g.max_seconds))
	g.bot_presses_per_second = float(defs.get("bot_presses_per_second", g.bot_presses_per_second))
	g._bite_in = g.first_bite
	return g


## One struggle press. Returns true when it breaks the hold.
func struggle(mul: float = 1.0) -> bool:
	progress = minf(progress + per_press * mul, 1.0)
	return progress >= 1.0


## Advances [param delta] seconds. [param bot] struggles by itself.
## Returns {"bite": true when the zombie bites now, "free": true when the
## hold is over (struggled free or held too long)}.
func tick(delta: float, bot: bool = false) -> Dictionary:
	elapsed += delta
	if bot:
		_bot_carry += delta * bot_presses_per_second
		while _bot_carry >= 1.0:
			_bot_carry -= 1.0
			struggle()
	if progress < 1.0:
		progress = maxf(progress - decay * delta, 0.0)
	var bite := false
	_bite_in -= delta
	if _bite_in <= 0.0 and progress < 1.0:
		_bite_in += bite_interval
		bites += 1
		bite = true
	return {"bite": bite, "free": progress >= 1.0 or elapsed >= max_seconds}
