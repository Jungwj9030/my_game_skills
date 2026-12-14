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


## Highest HP this barricade can hold.
func max_hp() -> float:
	return hp_per_plank * max_planks


## True while at least some HP remains and zombies are blocked.
func is_intact() -> bool:
	return hp > 0.0


## Whole planks currently standing (rounded up, so a cracked plank still shows).
func planks() -> int:
	return int(ceil(hp / hp_per_plank - 0.0001)) if hp > 0.0 else 0


## True when another plank would raise HP.
func can_repair() -> bool:
	return hp < max_hp()


## Nails one plank: restores up to [member hp_per_plank] × [param strength]
## HP (a carpenter nails stronger planks). Returns false if already full (the
## plank is not consumed).
func add_plank(strength: float = 1.0) -> bool:
	if not can_repair():
		return false
	hp = minf(hp + hp_per_plank * maxf(strength, 0.0), max_hp())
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
