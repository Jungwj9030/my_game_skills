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
##
## Bleeding out (출혈): a downed survivor has [member bleed_seconds] before it
## dies for good (0 = never). The caller scales the clock each frame
## ([method tick]'s bleed_mul, see [CoopRules.bleed_mul]): a shelter stops
## it, being carried slows it, zombies close by speed it up. A dead survivor
## stays downed ([member is_dead] also set) and cannot be revived.
##
## Turning (변이): infection left too long turns the survivor into a zombie
## once [member infected_time] reaches [member turn_seconds] (0 = never). The
## clock runs [member turn_downed_mul] times faster while downed, and an
## infected survivor that bleeds out turns too.

signal downed
signal revived
## Emitted once when the survivor dies for good ([param turned]: it became a zombie).
signal died(turned: bool)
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

## Bleeding out and turning (see class description).
var bleed_seconds := 0.0
var bleed_left := 0.0
var turn_seconds := 0.0
var turn_downed_mul := 1.0
var is_dead := false
var turned := false

# Per-run contribution, shown on the result screen.
var kills := 0
var revives_given := 0
var items_found := 0
## Items handed, tossed or traded to teammates this run.
var items_given := 0
var items_crafted := 0
var rescues := 0
## Times this survivor did their job's own thing (see [RoleDuty]): heals
## for a 간호사, planks for a 목수, gun kills for a 예비군 (a 배달기사's is
## [member items_found]).
var role_done := 0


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
		b.f("survivor.revive_hp_ratio", 0.4)).with_infection(b.dict("infection")).with_coop(b.dict("coop"))


## Sets the infection numbers from an "infection" block. Returns self.
func with_infection(d: Dictionary) -> SurvivorStats:
	infect_below_ratio = float(d.get("below_hp_ratio", infect_below_ratio))
	infect_chance = float(d.get("chance", infect_chance))
	infection_dps = float(d.get("hp_per_second", infection_dps))
	infected_speed_min = float(d.get("speed_min", infected_speed_min))
	infection_ramp_seconds = float(d.get("ramp_seconds", infection_ramp_seconds))
	return self


## Sets the bleed-out and turning numbers from a "coop" block. Returns self.
func with_coop(d: Dictionary) -> SurvivorStats:
	bleed_seconds = float(d.get("bleed_seconds", bleed_seconds))
	turn_seconds = float(d.get("turn_seconds", turn_seconds))
	turn_downed_mul = float(d.get("turn_downed_mul", turn_downed_mul))
	return self


## Applies [param amount] damage. Returns true if this hit downed the survivor.
func take_damage(amount: float) -> bool:
	if is_downed or amount <= 0.0:
		return false
	hp = maxf(hp - amount, 0.0)
	if hp <= 0.0:
		is_downed = true
		revive_progress = 0.0
		bleed_left = bleed_seconds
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
## Downed, it runs the bleed-out clock scaled by [param bleed_mul] instead.
## Infection runs the turning clock either way.
func tick(delta: float, bleed_mul: float = 1.0) -> void:
	if is_dead:
		return
	if is_downed:
		if infected:
			infected_time += delta * turn_downed_mul
			if turn_seconds > 0.0 and infected_time >= turn_seconds:
				_die(true)
				return
		if bleed_seconds > 0.0:
			bleed_left -= delta * maxf(bleed_mul, 0.0)
			if bleed_left <= 0.0:
				bleed_left = 0.0
				_die(infected)
		return
	hunger = maxf(hunger - hunger_per_second * delta, 0.0)
	if hunger <= 0.0:
		take_damage(starving_damage_per_second * delta)
	if infected and not is_downed:
		infected_time += delta
		take_damage(infection_dps * delta)
		if turn_seconds > 0.0 and infected_time >= turn_seconds:
			# Turns on its feet: straight to dead, no downed state first.
			hp = 0.0
			_die(true)


## 0..1 of the way to turning (0 when not infected or turning is off).
func turn_ratio() -> float:
	if not infected or turn_seconds <= 0.0:
		return 0.0
	return clampf(infected_time / turn_seconds, 0.0, 1.0)


## 0..1 of the bleed-out clock left (1 = just went down).
func bleed_ratio() -> float:
	if not is_downed or bleed_seconds <= 0.0:
		return 1.0
	return clampf(bleed_left / bleed_seconds, 0.0, 1.0)


func _die(p_turned: bool) -> void:
	if is_dead:
		return
	is_dead = true
	is_downed = true
	turned = p_turned
	revive_progress = 0.0
	died.emit(p_turned)


## Adds [param delta] seconds of a teammate's revive. Returns true when the
## survivor stands up on this call.
func add_revive(delta: float) -> bool:
	if not is_downed or is_dead:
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
