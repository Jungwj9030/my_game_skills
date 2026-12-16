class_name SurvivorStats
extends RefCounted
## Health, hunger and the downed/revive state of one survivor.
##
## A survivor at 0 HP is downed, not dead: it cannot act until a teammate holds
## revive on it for [member revive_seconds]. The run is lost only when every
## survivor is downed (see [method TeamRules.all_downed]).
##
## Infection (감염): a zombie hit taken while HP is under
## [member infect_below_ratio] of max can infect. An infected survivor slowly
## loses HP and slows down (more the longer it lasts) until cured
## (해독제, or a 간호사's ordinary med). Numbers: "infection" block.

signal downed
signal revived
## Emitted when the survivor becomes infected or is cured.
signal infection_changed(infected: bool)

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

## Infection rules (see class description).
var infect_below_ratio := 0.5
var infect_chance := 1.0
var infection_dps := 0.5
var infected_speed_min := 0.65
var infection_ramp_seconds := 40.0
var infected := false
## Seconds since infection (drives the slowdown).
var infected_time := 0.0

# Per-run contribution, shown on the result screen.
var kills := 0
var revives_given := 0
var items_found := 0
## Items handed, tossed or traded to teammates this run.
var items_given := 0
var items_crafted := 0
var rescues := 0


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
		b.f("survivor.revive_hp_ratio", 0.4)).with_infection(b.dict("infection"))


## Sets the infection numbers from an "infection" block. Returns self.
func with_infection(d: Dictionary) -> SurvivorStats:
	infect_below_ratio = float(d.get("below_hp_ratio", infect_below_ratio))
	infect_chance = float(d.get("chance", infect_chance))
	infection_dps = float(d.get("hp_per_second", infection_dps))
	infected_speed_min = float(d.get("speed_min", infected_speed_min))
	infection_ramp_seconds = float(d.get("ramp_seconds", infection_ramp_seconds))
	return self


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


## A zombie's hit of [param amount]. If HP was under the infection threshold
## before the hit, [param roll] (0..1, injected for tests) below
## infect_chance × [param infect_mul] infects. Returns true when this hit
## infected the survivor.
func zombie_hit(amount: float, roll: float, infect_mul: float = 1.0) -> bool:
	if is_downed or amount <= 0.0:
		return false
	var was_low := hp < max_hp * infect_below_ratio
	take_damage(amount)
	if was_low and not infected and roll < infect_chance * infect_mul:
		infected = true
		infected_time = 0.0
		infection_changed.emit(true)
		return true
	return false


## Clears the infection. Returns true if the survivor was infected.
func cure() -> bool:
	if not infected:
		return false
	infected = false
	infected_time = 0.0
	infection_changed.emit(false)
	return true


## Movement multiplier: 1.0 healthy, easing down to infected_speed_min over
## infection_ramp_seconds of infection.
func speed_multiplier() -> float:
	if not infected:
		return 1.0
	var k := clampf(infected_time / maxf(infection_ramp_seconds, 0.01), 0.0, 1.0)
	return lerpf(1.0, infected_speed_min, k)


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
	if infected and not is_downed:
		infected_time += delta
		take_damage(infection_dps * delta)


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
