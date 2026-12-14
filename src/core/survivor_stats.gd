class_name SurvivorStats
extends RefCounted
## Health, hunger and the downed/revive state of one survivor.
##
## A survivor at 0 HP is downed, not dead: it cannot act until a teammate holds
## revive on it for [member revive_seconds]. The run is lost only when every
## survivor is downed (see [method TeamRules.all_downed]).

signal downed
signal revived

var max_hp: float
var max_hunger: float
var hunger_per_second: float
var starving_damage_per_second: float
var revive_seconds: float
var revive_hp_ratio: float

var hp: float
var hunger: float
var is_downed := false
var revive_progress := 0.0

# Per-run contribution, shown on the result screen.
var kills := 0
var revives_given := 0
var items_found := 0
var items_crafted := 0


func _init(p_max_hp: float = 100.0, p_max_hunger: float = 100.0, p_hunger_rate: float = 0.35,
		p_starve_dps: float = 1.5, p_revive_seconds: float = 3.0, p_revive_ratio: float = 0.4) -> void:
	max_hp = p_max_hp
	max_hunger = p_max_hunger
	hunger_per_second = p_hunger_rate
	starving_damage_per_second = p_starve_dps
	revive_seconds = p_revive_seconds
	revive_hp_ratio = p_revive_ratio
	hp = max_hp
	hunger = max_hunger


## Builds stats from the "survivor" block of [param b].
static func from_balance(b: Balance) -> SurvivorStats:
	return SurvivorStats.new(
		b.f("survivor.max_hp", 100.0),
		b.f("survivor.max_hunger", 100.0),
		b.f("survivor.hunger_per_second", 0.35),
		b.f("survivor.starving_damage_per_second", 1.5),
		b.f("survivor.revive_seconds", 3.0),
		b.f("survivor.revive_hp_ratio", 0.4))


## Applies [param amount] damage. Returns true if this hit downed the survivor.
func take_damage(amount: float) -> bool:
	if is_downed or amount <= 0.0:
		return false
	hp = maxf(hp - amount, 0.0)
	if hp <= 0.0:
		is_downed = true
		revive_progress = 0.0
		downed.emit()
		return true
	return false


## Restores up to [param amount] HP. Has no effect while downed.
func heal(amount: float) -> void:
	if is_downed:
		return
	hp = minf(hp + amount, max_hp)


## Restores up to [param amount] hunger.
func eat(amount: float) -> void:
	hunger = minf(hunger + amount, max_hunger)


## Drains hunger over [param delta] seconds; an empty stomach costs HP.
func tick(delta: float) -> void:
	if is_downed:
		return
	hunger = maxf(hunger - hunger_per_second * delta, 0.0)
	if hunger <= 0.0:
		take_damage(starving_damage_per_second * delta)


## Adds [param delta] seconds of a teammate's revive. Returns true when the
## survivor stands up on this call.
func add_revive(delta: float) -> bool:
	if not is_downed:
		return false
	revive_progress += delta
	if revive_progress >= revive_seconds:
		is_downed = false
		revive_progress = 0.0
		hp = max_hp * revive_hp_ratio
		revived.emit()
		return true
	return false


## Clears partial revive progress (the helper walked away).
func reset_revive() -> void:
	revive_progress = 0.0
