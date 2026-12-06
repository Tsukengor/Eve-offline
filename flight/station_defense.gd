extends "res://flight/weapon_combat.gd".Target

const Physics = preload("res://flight/ship_physics.gd")
const Deck = preload("res://deck/deck_simulation.gd")

enum Class { OUTPOST, STATION, FORTRESS }

const NAMES := ["Форпост", "Станция", "Крепость"]
const WARN_RANGE := 1130.0
const DRONE_RANGE := 880.0
const GUN_RANGE := 720.0
const SUPPRESS_RANGE := 720.0
const CARRIER_ID := -1
const SHIELD_POINTS := [135.0, 680.0, 1800.0]
const CORE_POINTS := [260.0, 1400.0, 6100.0]
const MODULE_POINTS := [70.0, 255.0, 490.0]
const DRONE_LIMITS := [2, 4, 7]
const TURRET_LIMITS := [2, 4, 6]
const FIRE_INTERVAL := [4.5, 3.2, 2.4]
const OFFSETS := [0.0, PI * 0.5, PI, PI * 1.5, PI * 0.25, PI * 1.25]
const HANGAR_ANGLE := PI * 0.75
const LOOT_AMOUNT := [48, 260, 1000]

var tier: Class
var integrity: float
var turrets := PackedFloat32Array()
var cooldowns := PackedFloat32Array()
var hangar: float
var alerted := false
var warned := false
var aggressed := false
var damage_received := 0.0
var launch_delay := 0.0
var emp_time := 0.0
var loot := 0
var burned := false
var neural_hits := 0
var surrendered := false


func _init(ship: Physics.Body, kind: Class, state: Dictionary, military: bool) -> void:
	super(ship, null, true)
	tier = kind
	body.shield = Physics.Shield.new()
	body.shield.capacity = SHIELD_POINTS[tier] * (1.25 if military else 1.0)
	body.shield.reset()
	integrity = CORE_POINTS[tier]
	hangar = MODULE_POINTS[tier]
	turrets.resize(TURRET_LIMITS[tier])
	turrets.fill(MODULE_POINTS[tier])
	cooldowns.resize(turrets.size())
	for index in cooldowns.size():
		cooldowns[index] = 0.35 + index * 0.54
	if not state.is_empty():
		integrity = state.integrity
		hangar = state.hangar
		turrets = state.turrets.duplicate()
		cooldowns = state.cooldowns.duplicate()
		damage_received = state.damage_received
		aggressed = state.aggressed
		body.shield.charge = state.shield
		body.shield.delay = state.shield_delay
		body.shield.collapsed = state.shield_down
		emp_time = state.emp
		launch_delay = state.launch_delay
		loot = state.loot
		burned = state.get("burned", false)
		surrendered = state.get("surrendered", false)
		neural_hits = state.get("neural_hits", 0)
		if burned:
			body.shield.online = false


func disabled() -> bool:
	return integrity <= 0.0


func damage_enabled() -> bool:
	return true


func can_lock() -> bool:
	return alerted and not disabled()


func strike(damage: float, _breach: float, _crew: float, side: Vector2,
		_tile := Deck.INVALID_CELL, _announce := true) -> void:
	damage_received += damage
	var angle := side.angle()
	var nearest := -1
	var separation := absf(angle_difference(angle, HANGAR_ANGLE)) if hangar > 0 else INF
	for index in turrets.size():
		var offset := absf(angle_difference(angle, OFFSETS[index]))
		if turrets[index] > 0.0 and offset < separation:
			nearest = index
			separation = offset
	if separation < 0.42:
		if nearest >= 0:
			turrets[nearest] = maxf(0.0, turrets[nearest] - damage)
		else:
			hangar = maxf(0.0, hangar - damage)
		return
	integrity = maxf(0.0, integrity - damage)
	if disabled():
		loot = LOOT_AMOUNT[tier]


func absorb(damage: float) -> void:
	damage_received += damage
	super(damage)


func apply_uncrewed_emp(duration: float) -> void:
	emp_time = maxf(emp_time, duration * 0.35)


func burn_electronics() -> void:
	burned = true
	damage_received += 70.0
	hangar = 0.0
	turrets.fill(0.0)
	body.shield.absorb(body.shield.capacity)
	body.shield.online = false


func neural_strike() -> void:
	neural_hits += 1
	damage_received += 70.0
	if neural_hits >= [2, 3, 5][tier]:
		surrendered = true
		alerted = false
		body.shield.online = false


func rift_strike(amount: float) -> void:
	damage_received += amount
	integrity = maxf(0.0, integrity - amount)
	if disabled():
		loot = LOOT_AMOUNT[tier]


func advance(delta: float) -> void:
	launch_delay = move_toward(launch_delay, 0.0, delta)
	emp_time = move_toward(emp_time, 0.0, delta)
	body.shield.advance(delta, emp_time <= 0.0 and not burned and not surrendered, 1.0 + tier * 1.5)
	for index in cooldowns.size():
		cooldowns[index] = move_toward(cooldowns[index], 0.0, delta)


func recover(days: int) -> void:
	if disabled() or days < 2 or burned or surrendered:
		return
	var recovery := float(days - 1) * 0.30
	integrity = minf(CORE_POINTS[tier], integrity + CORE_POINTS[tier] * recovery)
	hangar = minf(MODULE_POINTS[tier], hangar + MODULE_POINTS[tier] * recovery)
	for index in turrets.size():
		turrets[index] = minf(MODULE_POINTS[tier], turrets[index] + MODULE_POINTS[tier] * recovery)
	body.shield.reset()


func mount(angle: float) -> Vector2:
	var radius := 157.0 if is_zero_approx(fposmod(angle, PI * 0.5)) else 114.0
	return Vector2.from_angle(angle) * radius


func checkpoint() -> Dictionary:
	return {"integrity": integrity, "hangar": hangar, "turrets": turrets, "cooldowns": cooldowns,
		"shield": body.shield.charge, "shield_delay": body.shield.delay, "shield_down": body.shield.collapsed,
		"aggressed": aggressed, "damage_received": damage_received, "emp": emp_time,
		"launch_delay": launch_delay, "loot": loot, "burned": burned, "neural_hits": neural_hits, "surrendered": surrendered}
