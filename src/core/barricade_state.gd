class_name BarricadeState
extends RefCounted
## Planks nailed over one door or window of the safehouse.
##
## Each plank adds [member hp_per_plank] HP up to [member max_planks] planks.
## Zombies chip HP away; the barricade is broken (passable) at 0 HP.

signal broken
signal changed

var hp_per_plank: float
var max_planks: int
var hp := 0.0


func _init(p_hp_per_plank: float = 60.0, p_max_planks: int = 4) -> void:
	hp_per_plank = p_hp_per_plank
	max_planks = p_max_planks


## Highest HP this barricade can hold, with [param extra] planks over the
## cap (a 목수's 보강, see [RoleDuty]).
func max_hp(extra: int = 0) -> float:
	return hp_per_plank * (max_planks + maxi(extra, 0))


## True while at least some HP remains and zombies are blocked.
func is_intact() -> bool:
	return hp > 0.0


## Whole planks currently standing (rounded up, so a cracked plank still shows).
func planks() -> int:
	return int(ceil(hp / hp_per_plank - 0.0001)) if hp > 0.0 else 0


## True when another plank would raise HP (past the cap by [param extra]
## planks for a 목수).
func can_repair(extra: int = 0) -> bool:
	return hp < max_hp(extra)


## True when the planks already go past the normal cap (보강).
func reinforced() -> bool:
	return hp > max_hp() + 0.001


## Nails one plank: restores up to [member hp_per_plank] × [param strength]
## HP (a carpenter nails stronger planks), up to [param extra] planks past
## the cap (보강). Returns false if already full (the plank is not consumed).
func add_plank(strength: float = 1.0, extra: int = 0) -> bool:
	if not can_repair(extra):
		return false
	hp = minf(hp + hp_per_plank * maxf(strength, 0.0), max_hp(extra))
	changed.emit()
	return true


## Applies [param amount] zombie damage. Returns true if this hit broke it.
func damage(amount: float) -> bool:
	if hp <= 0.0 or amount <= 0.0:
		return false
	hp = maxf(hp - amount, 0.0)
	changed.emit()
	if hp <= 0.0:
		broken.emit()
		return true
	return false
