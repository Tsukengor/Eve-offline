extends RefCounted

const BASE := [
	preload("res://flight/kinetic_weapon.tres"),
	preload("res://flight/laser_weapon.tres"),
	preload("res://flight/missile_weapon.tres"),
	preload("res://flight/emp_weapon.tres"),
	preload("res://flight/rail_weapon.tres"),
]
# Existing save indices stay stable. Append future ordinary weapons here.
const VARIANTS := [
	preload("res://flight/weapons/burst.tres"),
	preload("res://flight/weapons/pellets.tres"),
	preload("res://flight/weapons/ricochet.tres"),
	preload("res://flight/weapons/tracer.tres"),
	preload("res://flight/weapons/splash.tres"),
	preload("res://flight/weapons/heat.tres"),
	preload("res://flight/weapons/fork.tres"),
	preload("res://flight/weapons/melt.tres"),
	preload("res://flight/weapons/strobe.tres"),
	preload("res://flight/weapons/redirect.tres"),
	preload("res://flight/weapons/relock.tres"),
	preload("res://flight/weapons/mine.tres"),
	preload("res://flight/weapons/cluster.tres"),
	preload("res://flight/weapons/slow.tres"),
	preload("res://flight/weapons/drill.tres"),
	preload("res://flight/weapons/shield_delay.tres"),
	preload("res://flight/weapons/jam.tres"),
	preload("res://flight/weapons/double_wave.tres"),
	preload("res://flight/weapons/feedback.tres"),
	preload("res://flight/weapons/reactor.tres"),
	preload("res://flight/weapons/through.tres"),
	preload("res://flight/weapons/fracture.tres"),
	preload("res://flight/weapons/isolate.tres"),
	preload("res://flight/weapons/charge.tres"),
	preload("res://flight/weapons/stop.tres"),
]
const ORDINARY := BASE + VARIANTS
const ARCHO := preload("res://flight/weapons/archo_heat.tres")
const INNOVATION := preload("res://flight/weapons/innovation_pulse.tres")
const BASE_PRICES := [0, 0, 110, 135, 165]


static func price(index: int) -> int:
	if index < BASE.size():
		return BASE_PRICES[index]
	return ORDINARY[index].price
