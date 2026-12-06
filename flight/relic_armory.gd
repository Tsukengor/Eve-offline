extends RefCounted

enum Relic { CORVUS, NEURAL, RIFT }
const TITLES := ["Эхо Корвуса", "Нейровыжигатель", "Раскол"]
const ENERGY := [94.0, 76.0, 86.0]
const COOLDOWN := [9.0, 8.0, 7.0]
const RANGE := [1680.0, 840.0, 1440.0]
const HALF_ANGLE := [0.14, 0.62, 0.0]
const TINTS := [Color("#8de9ff"), Color("#eaa1ff"), Color("#ffb27b")]
const FLASH_TIME := [0.94, 1.24, 0.82]
const RIFT_DAMAGE := 1780.0

const Combat = preload("res://flight/weapon_combat.gd")


static func cone_contains(origin: Vector2, bearing: float, point: Vector2, relic: int) -> bool:
	var direction := point - origin
	return direction.length_squared() <= RANGE[relic] ** 2 \
		and absf(angle_difference(direction.angle(), bearing)) <= HALF_ANGLE[relic]


static func ray_target(origin: Vector2, bearing: float, targets: Array[Combat.Target],
		source: Combat.Physics.Body) -> Combat.Target:
	var end := origin + Vector2.from_angle(bearing) * RANGE[Relic.RIFT]
	var nearest: Combat.Target
	var distance := INF
	for target in targets:
		if target.body == source or target.disabled():
			continue
		var point: Variant = Combat.Physics.segment_hit(origin, end, target.body.outline())
		if point == null:
			continue
		var separation := origin.distance_squared_to(point)
		if separation < distance:
			distance = separation
			nearest = target
	return nearest
