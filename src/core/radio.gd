class_name Radio
extends RefCounted
## One survivor's walkie-talkie (무전기). Within [member voice_range] the
## team just shouts; farther away a call goes over the radio, which costs
## battery. With a flat battery, far teammates neither hear your calls nor
## show where they are. The battery also drains slowly while a teammate is
## out of shouting range (the radio stays on), and charges inside a building
## with a running generator. Numbers: the "radio" block.

var voice_range := 16.0
var max_battery := 100.0
var battery := 100.0
var call_cost := 6.0
var link_drain := 0.25
var charge_rate := 4.0


## Builds a radio from a "radio" block.
static func from_defs(d: Dictionary) -> Radio:
	var r := Radio.new()
	r.voice_range = float(d.get("voice_range", r.voice_range))
	r.max_battery = float(d.get("battery_max", r.max_battery))
	r.battery = clampf(float(d.get("start_battery", r.max_battery)), 0.0, r.max_battery)
	r.call_cost = float(d.get("call_cost", r.call_cost))
	r.link_drain = float(d.get("link_drain_per_second", r.link_drain))
	r.charge_rate = float(d.get("charge_per_second", r.charge_rate))
	return r


## True while there is battery left.
func is_on() -> bool:
	return battery > 0.0


## True if a teammate [param dist] metres away can be heard or reached.
func reaches(dist: float) -> bool:
	return dist <= voice_range or is_on()


## Sends a call to someone [param dist] metres away. Shouting is free; over
## the radio it costs [member call_cost] (the last bit of battery still
## gets one call through). Returns false when it cannot reach.
func send(dist: float) -> bool:
	if dist <= voice_range:
		return true
	if not is_on():
		return false
	battery = maxf(battery - call_cost, 0.0)
	return true


## Advances [param delta] seconds: drains while [param far_link] (a teammate
## out of shouting range), charges while [param charging].
func tick(delta: float, far_link: bool, charging: bool) -> void:
	if charging:
		battery = minf(battery + charge_rate * delta, max_battery)
	elif far_link:
		battery = maxf(battery - link_drain * delta, 0.0)


## Adds [param amount] battery (a found 건전지). Returns the amount added.
func add(amount: float) -> float:
	var before := battery
	battery = minf(battery + maxf(amount, 0.0), max_battery)
	return battery - before


## 0..1 battery.
func ratio() -> float:
	return battery / maxf(max_battery, 0.01)
