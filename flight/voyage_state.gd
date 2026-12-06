extends Node

signal changed
signal weapon_fired(kind: int)
signal defeat_started

const Computer = preload("res://flight/flight_computer.gd")
const Belt = preload("res://flight/asteroid_belt.gd")
const Galaxy = preload("res://flight/galaxy.gd")
const Adventure = preload("res://flight/adventure.gd")
const DeckSimulation = preload("res://deck/deck_simulation.gd")
const WeaponProfile = preload("res://flight/weapon_profile.gd")
const Projectile = preload("res://flight/projectile.gd")
const Relics = preload("res://flight/relic_armory.gd")
const MERCHANT_MODEL = preload("res://flight/models/merchant.tres")
const MERCHANT_WRECK = preload("res://assets/flight/merchant_wreck.png")
const MERCHANT_SPRITE = preload("res://assets/flight/merchant.png")
const PIRATE_SPRITE = preload("res://assets/flight/pirate_fighter.png")
const OLD_DERELICT_TEXTURES := {
	"drill_enemy_derelict.png": "drill_enemy.png",
	"fighter_derelict.png": "fighter.png",
	"swarm_derelict.png": "swarm_ship.png",
	"interceptor_derelict.png": "interceptor_ship.png",
	"merchant_wreck.png": "merchant.png",
}
const Defense = preload("res://flight/station_defense.gd")
const STATION_WEAPON := preload("res://flight/station_weapon.tres")
const Weapons = preload("res://flight/weapon_combat.gd")
const EnemyShip = preload("res://flight/enemy_ship.gd")
const Physics = preload("res://flight/ship_physics.gd")
const RESCUE_MODEL = preload("res://flight/models/rescue_ship.tres")
const STATION_MODEL = preload("res://flight/models/station.tres")
const DRILL_SCENE := preload("res://flight/drill_enemy.tscn")
const FIGHTER_SCENE := preload("res://flight/fighter_enemy.tscn")
const SWARM_SCENE := preload("res://flight/swarm_enemy.tscn")
const INTERCEPTOR_SCENE := preload("res://flight/interceptor_enemy.tscn")
const Interceptor = preload("res://flight/interceptor_enemy.gd")
const SwarmShip = preload("res://flight/swarm_enemy.gd")
const Drone = preload("res://flight/drone.gd")
const DRONE_WEAPON := preload("res://flight/drone_weapon.tres")
const MISSILE_WEAPON := preload("res://flight/missile_weapon.tres")
const TEST_WEAPONS := [
	preload("res://flight/kinetic_weapon.tres"), preload("res://flight/laser_weapon.tres"),
	MISSILE_WEAPON, preload("res://flight/emp_weapon.tres"),
	preload("res://flight/rail_weapon.tres"),
]
const MAX_TEST_ENEMIES := 16

const FLEET_PRICES := [240, 4500, 0]
const FLEET_COUNTS := [2, 8, 6]

enum Opponent { DRILL, FIGHTER, MISSILE_FIGHTER, SWARM, INTERCEPTOR }

enum Stage { ANSWER_DISTRESS, DELIVER_SURVIVORS, COMPLETE }

const HOME := 0
const DISTRESS := 1
const REFUGE := 2
const SYSTEMS := [
	{"name": "Гавань", "station": "Маяк", "map": Vector2(138, 305),
		"position": Vector2(563, 200), "arrival": Vector2(167, 316)},
	{"name": "Искра", "station": "Каскад", "map": Vector2(376, 142),
		"position": Vector2(592, 159), "arrival": Vector2(119, 353)},
	{"name": "Рубеж", "station": "Перевал", "map": Vector2(601, 292),
		"position": Vector2(579, 291), "arrival": Vector2(126, 129)},
	{"name": "Свалка", "station": "Сборщик", "map": Vector2(302, 338),
		"position": Vector2(630, 252), "arrival": Vector2(100, 366)},
	{"name": "Гроза", "station": "Кромка", "map": Vector2(580, 115),
		"position": Vector2(660, 208), "arrival": Vector2(142, 410)},
	{"name": "Гнездо", "station": "Якорь", "map": Vector2(441, 237),
		"position": Vector2(690, 276), "arrival": Vector2(80, 315)},
	{"name": "Заслон", "station": "Дозор", "map": Vector2(552, 370),
		"position": Vector2(627, 227), "arrival": Vector2(123, 435)},
]
# Start system, end system and fuel cost. Routes work in both directions.
const ROUTES := [Vector3i(HOME, DISTRESS, 2), Vector3i(DISTRESS, REFUGE, 3)]
const JUMP_CHARGE := 3.0
const JUMP_STRETCH := 0.45
const FULL_FUEL := 5
const RESCUE_COUNT := 8
const DOCK_RANGE := 264.0
const DOCK_SPEED := 34.0
const STATION_SIZE := 392.0
const STATION_SPIN := 0.035
const DOCK_RADIUS := 230.0
const DOCK_SECONDS := 1.65
const PLAYER_TURN_SCALE := 1.15
const LINEAR_DRAG := 0.07
const FORWARD_DRAG := 0.10
const PASSIVE_ANGULAR_DECELERATION := 0.24
const DEFEAT_SECONDS := 2.25
const ADVENTURE_FUEL := 8
const ION_CLOUDS := [Vector3(-330, 137, 116), Vector3(-130, 239, 91)]
const DEBRIS := preload("res://assets/flight/drill_enemy_derelict.png")
const MAX_SPEED := 225.0
const MAX_SPIN := 3.3
const FLASH_SECONDS := 0.10

class Wreck:
	var position: Vector2
	var velocity: Vector2
	var rotation: float
	var spin: float
	var texture: Texture2D
	var size: float
	var age := 0.0
	var broken_hull: bool
	var collider: Physics.Body
	var vanishes := false


@export var weapon: WeaponProfile

var deck: DeckSimulation
var current_system := HOME
var fuel := FULL_FUEL
var stage := Stage.ANSWER_DISTRESS
var survivors_onboard := 0
var delivered := 0
var body := Physics.Body.new()
var station_body := Physics.Body.new()
var station_defense: Defense
var _reported_station_loss := false
var docking_time := 0.0
var dock_angle := 0.0
var _dock_start_bearing := 0.0
var _dock_start_radius := 0.0
var _dock_start_heading := 0.0
var ship_position: Vector2:
	get: return body.position
	set(value): body.position = value
var velocity: Vector2:
	get: return body.velocity
	set(value): body.velocity = value
var heading: float:
	get: return body.heading
	set(value): body.heading = value
var angular_velocity: float:
	get: return body.spin
	set(value): body.spin = value
var acceleration := Vector2.ZERO
var turn_input := 0.0
var projectiles: Array[Projectile] = []
var test_weapon := 0
var _voyage_weapon: WeaponProfile
var laser_beam: Projectile
var _laser_spent := false
var weapon_cooldown := 0.0
var flash_remaining := 0.0
var relic_flash := 0.0
var relic_flash_kind := -1
var relic_end := Vector2.ZERO
var relic_impacts := PackedVector2Array()
var relic_origin := Vector2.ZERO
var relic_bearing := 0.0
var flash_direction := Vector2.RIGHT
var thrusting := false
var docked := false
var manual_control := true
var simulation_speed := 1.0
var computer := Computer.new()
var scan_enemy := false
var incident_seen := false
var notice := ""
var in_arena := false
var in_training := false
var training_can_dock := false
var training_hint := ""
var training_step := 1
var enemies: Array[EnemyShip] = []
var merchant: EnemyShip
var merchant_state := {}
var merchant_goal := Vector2.ZERO
const PORT_SECURITY_RADIUS := 1250.0
var allies: Array[EnemyShip] = []
var drones: Array[Drone] = []
var wrecks: Array[Wreck] = []
var asteroids: Array[Belt.Rock] = []
var _belts := {}
var deep_asteroids: Array[Belt.Rock] = []
var _destroyed_asteroids := {}
var _asteroid_time := 0.0
var _asteroid_chunk := Vector2i.MAX
var _wrecks_by_system: Dictionary[int, Array] = {}
var enemy: EnemyShip:
	get:
		return null if enemies.is_empty() else enemies[scan_index % enemies.size()]
var scan_index := 0
var player_damage := true
var enemy_damage := true
var test_mass := 1.0
var test_thrust := 1.0
var _spawn_slot := 0
var _cascade_enemy: EnemyShip
var battle_result := ""
var defeat_elapsed := 0.0
var defeat_hull := false
var galaxy: Galaxy
var jump_target := -1
var jump_remaining := 0.0
var jump_route := PackedInt32Array()
var transit_remaining := 0.0
var transit_duration := 1.0
var beacon_remaining := 0.0
var beacon_ambush := false
var _radiation_time := 0.0
var adventure: Adventure
var adventure_save_path := Adventure.SAVE_PATH


func configure(ship_deck: DeckSimulation) -> void:
	deck = ship_deck
	_voyage_weapon = weapon
	body.model = RESCUE_MODEL
	body.passive_angular_deceleration = PASSIVE_ANGULAR_DECELERATION
	body.turn_scale = PLAYER_TURN_SCALE
	body.power = deck.power
	body.shield = Physics.Shield.new()
	station_body.model = STATION_MODEL
	station_body.fixed = true
	station_body.spin = STATION_SPIN
	computer.outage = deck.computer_interrupted
	deck.changed.connect(changed.emit)
	reset()


func reset() -> void:
	_clear_jump()
	_clear_allies()
	beacon_remaining = 0.0
	beacon_ambush = false
	weapon = TEST_WEAPONS[mini(test_weapon, TEST_WEAPONS.size() - 1)] if in_arena else _voyage_weapon
	_clear_enemies()
	if is_instance_valid(_cascade_enemy) and not _cascade_enemy.is_queued_for_deletion():
		_cascade_enemy.queue_free()
	_cascade_enemy = null
	battle_result = ""
	defeat_elapsed = 0.0
	defeat_hull = false
	scan_enemy = false
	current_system = HOME
	fuel = FULL_FUEL
	stage = Stage.ANSWER_DISTRESS
	survivors_onboard = 0
	delivered = 0
	incident_seen = false
	wrecks.clear()
	_wrecks_by_system.clear()
	_belts.clear()
	_destroyed_asteroids.clear()
	_asteroid_time = 0.0
	body.shield.reset()
	body.shield.online = false
	_spawn_ship()
	set_test_physics(test_mass, test_thrust)
	set_test_damage(player_damage, enemy_damage)
	notice = "Получен сигнал бедствия со станции «Каскад»."
	deck.allow_empty_crew = in_arena
	deck.reset(true)
	deck.reactor_multiplier = 1.0
	body.turn_scale = PLAYER_TURN_SCALE
	body.shield.capacity = Physics.Shield.CAPACITY
	body.shield.reset()
	if in_arena:
		notice = "Полигон готов."
	changed.emit()


func add_test_enemy(kind: Opponent) -> EnemyShip:
	if not in_arena or enemies.size() >= MAX_TEST_ENEMIES:
		return null
	var bearing := heading if _spawn_slot == 0 else heading + _spawn_slot * 2.39996
	var distance := 360.0 + float(_spawn_slot % 4) * 48.0
	_spawn_slot += 1
	var hostile := _spawn_enemy(ship_position + Vector2.from_angle(bearing) * distance, kind)
	enemies.append(hostile)
	changed.emit()
	return hostile


func spawn_training_target() -> EnemyShip:
	var target := _spawn_enemy(ship_position + Vector2.from_angle(heading) * 190.0, Opponent.FIGHTER)
	target.call_sign = "Учебная цель"
	enemies.append(target)
	return target


func finish_training_target(target: EnemyShip) -> void:
	if is_instance_valid(target):
		enemies.erase(target)
		if not target.is_queued_for_deletion():
			target.queue_free()
	for shot in projectiles:
		shot.queue_free()
	projectiles.clear()


func clear_test_enemies() -> void:
	if not in_arena:
		return
	wrecks.clear()
	stop_laser()
	_clear_enemies()
	_clear_allies()
	deck.clear_boarders()
	for index in range(projectiles.size() - 1, -1, -1):
		projectiles[index].queue_free()
		projectiles.remove_at(index)
	scan_enemy = false
	changed.emit()


func _clear_enemies() -> void:
	for hostile in enemies:
		hostile.queue_free()
	enemies.clear()
	drones.clear()
	scan_index = 0
	_spawn_slot = 0


func set_test_physics(mass: float, thrust: float) -> void:
	test_mass = clampf(mass, 0.5, 3.0)
	test_thrust = clampf(thrust, 0.25, 2.0)
	body.mass_scale = test_mass if in_arena else 1.0
	body.thrust_scale = test_thrust if in_arena else 1.0


func set_test_damage(player: bool, hostiles: bool) -> void:
	player_damage = player
	enemy_damage = hostiles
	deck.damage_enabled = not in_arena or player
	for hostile in enemies:
		hostile.deck.damage_enabled = not in_arena or hostiles
	for drone in drones:
		drone.damage_enabled = not in_arena or hostiles
	for member in deck.boarders:
		member.immune = in_arena and not hostiles


func _spawn_enemy(at: Vector2, kind: Opponent = Opponent.DRILL) -> EnemyShip:
	var scene := FIGHTER_SCENE
	if kind == Opponent.DRILL:
		scene = DRILL_SCENE
	elif kind == Opponent.SWARM:
		scene = SWARM_SCENE
	elif kind == Opponent.INTERCEPTOR:
		scene = INTERCEPTOR_SCENE
	var hostile := scene.instantiate() as EnemyShip
	if kind == Opponent.MISSILE_FIGHTER:
		hostile.weapon = MISSILE_WEAPON
		hostile.call_sign = "Ракетчик"
	hostile.position = at
	hostile.heading = at.angle_to_point(ship_position)
	add_child(hostile)
	if hostile.deck.shield_tile != DeckSimulation.INVALID_CELL:
		hostile.body.shield = Physics.Shield.new()
		hostile.body.shield.online = false
	hostile.deck.damage_enabled = not in_arena or enemy_damage
	return hostile


func _spawn_ship() -> void:
	_clear_traffic()
	stop_laser()
	_laser_spent = false
	for projectile in projectiles:
		projectile.queue_free()
	projectiles.clear()
	weapon_cooldown = 0.0
	flash_remaining = 0.0
	relic_flash = 0.0
	angular_velocity = 0.0
	body.active.clear()
	station_body.position = station_position()
	station_defense = null
	station_body.shield = null
	_radiation_time = 0.0
	_reported_station_loss = false
	if galaxy != null and not system_data(current_system).station.is_empty():
		var tier: int = system_data(current_system).get("tier", Defense.Class.STATION)
		var remembered: Dictionary = galaxy.defenses.get(current_system, {})
		var owner: int = system_data(current_system).owner
		station_defense = Defense.new(station_body, tier, remembered, owner >= 0 and owner % Galaxy.SPECIALTIES.size() == 3)
		station_defense.recover(galaxy.day - int(remembered.get("day", galaxy.day)))
		_reported_station_loss = station_defense.disabled()
	asteroids = []
	deep_asteroids.clear()
	_asteroid_chunk = Vector2i.MAX
	if not in_arena:
		if not _belts.has(current_system):
			_belts[current_system] = Belt.generate(station_position(), _belt_seed())
			if galaxy != null:
				if galaxy_hazard() == Galaxy.Hazard.ASTEROIDS:
					_belts[current_system].append_array(Belt.inner_field(station_position(), _belt_seed()))
				var removed: Dictionary = _destroyed_asteroids.get(current_system, {})
				_belts[current_system] = _belts[current_system].filter(func(rock: Belt.Rock) -> bool:
					return not removed.has(rock.id))
		asteroids = _belts[current_system]
	station_body.heading = -PI * 0.5
	docking_time = 0.0
	acceleration = Vector2.ZERO
	turn_input = 0.0
	body.fixed = false
	ship_position = system_data(current_system).arrival
	velocity = Vector2.ZERO
	heading = ship_position.angle_to_point(station_position())
	docked = false
	thrusting = false


func system_data(index: int) -> Dictionary:
	return SYSTEMS[index] if galaxy == null else galaxy.systems[index]


func has_station() -> bool:
	return not in_arena and not system_data(current_system).station.is_empty() \
		and (station_defense == null or not station_defense.disabled())


func system_count() -> int:
	if galaxy != null:
		return galaxy.systems.size()
	return SYSTEMS.size() if adventure != null else 3


func routes() -> Array:
	return ROUTES + Adventure.ROUTES if adventure != null else ROUTES


func fuel_capacity() -> int:
	if galaxy != null:
		return Galaxy.FUEL_CAPACITY
	return ADVENTURE_FUEL if adventure != null else FULL_FUEL


func station_position() -> Vector2:
	return system_data(current_system).position


func distance_to_station() -> float:
	return ship_position.distance_to(station_position())


func route_cost(destination: int) -> int:
	if galaxy != null:
		return galaxy.cost(current_system, destination)
	for route: Vector3i in routes():
		if (route.x == current_system and route.y == destination
				or route.y == current_system and route.x == destination):
			return route.z
	return 0


func route_distance(destination: int) -> int:
	var distances := {current_system: 0}
	for pass_index in system_count() - 1:
		for route: Vector3i in routes():
			distances[route.y] = mini(distances.get(route.y, 9999), distances.get(route.x, 9999) + route.z)
			distances[route.x] = mini(distances.get(route.x, 9999), distances.get(route.y, 9999) + route.z)
	return distances.get(destination, 9999)


func plot_jump(destination: int) -> PackedInt32Array:
	if galaxy != null:
		return galaxy.itinerary(current_system, destination)
	return PackedInt32Array([destination]) if route_cost(destination) > 0 else PackedInt32Array()


func request_jump(destination: int, route: PackedInt32Array) -> bool:
	if jump_target >= 0 or not jump_route.is_empty() or route.is_empty() or route[-1] != destination:
		return false
	if not jump_blocker(route[0]).is_empty():
		return false
	if galaxy != null and galaxy.itinerary_cost(current_system, route) > fuel:
		return false
	jump_route = route.duplicate()
	transit_duration = clampf(1.6 - float(route.size()) * 0.12, 0.28, 1.45)
	_start_jump_leg()
	changed.emit()
	return true


func _start_jump_leg(charged := false) -> void:
	var destination := jump_route[0]
	var blocker := jump_blocker(destination)
	if not blocker.is_empty():
		_clear_jump()
		notice = "Прыжок отменён. " + blocker
		return
	jump_route.remove_at(0)
	if docked:
		docked = false
		body.fixed = false
		heading = station_position().angle_to_point(ship_position)
		angular_velocity = 0.0
		velocity = Vector2.from_angle(heading) * 21.0
	beacon_remaining = 0.0
	jump_target = destination
	jump_remaining = JUMP_STRETCH if charged else JUMP_CHARGE + JUMP_STRETCH
	stop_laser()
	notice = ("Транзит к системе «%s»." if charged else "Подготовка прыжка в систему «%s».") % system_data(destination).name


func jump_spool() -> float:
	if jump_target < 0:
		return 0.0
	return smoothstep(0.0, 1.0, clampf(1.0 - (jump_remaining - JUMP_STRETCH) / JUMP_CHARGE, 0.0, 1.0))


func jump_stretch() -> float:
	return clampf(1.0 - jump_remaining / JUMP_STRETCH, 0.0, 1.0) if jump_target >= 0 else 0.0


func _clear_jump() -> void:
	jump_target = -1
	jump_remaining = 0.0
	transit_remaining = 0.0
	jump_route.clear()


func cancel_jump() -> void:
	if jump_target >= 0 and jump_remaining <= JUMP_STRETCH:
		jump_route.clear()
	else:
		_clear_jump()
	notice = "Маршрут прерван."
	changed.emit()


func _advance_jump(delta: float) -> void:
	if jump_target >= 0:
		var blocker := jump_blocker(jump_target)
		if not blocker.is_empty():
			_clear_jump()
			notice = "Прыжок отменён. " + blocker
			return
		jump_remaining = move_toward(jump_remaining, 0.0, delta)
		if jump_remaining == 0.0:
			var target := jump_target
			jump_target = -1
			jump(target)
			if not jump_route.is_empty():
				transit_remaining = transit_duration
	elif not jump_route.is_empty():
		transit_remaining = move_toward(transit_remaining, 0.0, delta)
		if transit_remaining == 0.0:
			_start_jump_leg(true)


func jump_blocker(destination: int) -> String:
	if docking_time > 0.0:
		return "Дождитесь завершения стыковки."
	if in_training:
		return "Учебный рейс проходит в одной системе."
	if in_arena:
		return "Полигон находится вне звёздной карты."
	if stage == Stage.COMPLETE or not battle_result.is_empty():
		return "Рейс завершён."
	if destination < 0 or destination >= system_count():
		return "Выберите систему на карте."
	if destination == current_system:
		return "Корабль уже в этой системе."
	var cost := route_cost(destination)
	if cost == 0:
		return "Прямого маршрута нет."
	if _boarded():
		return "На борту противники."
	if deck.engine_health < 1.0 or not deck.module_online(deck.engine_tile) or deck.hacked(deck.engine_tile):
		return "Сначала восстановите двигатель."
	if deck.pilot_efficiency() <= 0.0 and (not deck.module_online(deck.bridge_tile)
			or _automated_efficiency("pilot") <= 0.0):
		return "Для прыжка нужен пилот на мостике или автоматика пилота."
	if station_defense != null and _station_hostile() and not station_defense.disabled() \
			and not station_defense.burned and not station_defense.surrendered \
			and station_defense.emp_time <= 0.0 and distance_to_station() <= Defense.SUPPRESS_RANGE:
		return "Станция подавляет гиперпрыжок. Выйдите из зоны обороны."
	if fuel < cost:
		return "Недостаточно топлива."
	return ""


func jump(destination: int) -> bool:
	if not jump_blocker(destination).is_empty():
		return false
	fuel -= route_cost(destination)
	_store_station_defense()
	_store_allies()
	_store_traffic()
	_wrecks_by_system[current_system] = wrecks.duplicate()
	current_system = destination
	if galaxy != null:
		galaxy.advance_day(destination)
	wrecks.assign(_wrecks_by_system.get(destination, []))
	_spawn_ship()
	if galaxy != null:
		_clear_enemies()
		_enter_traffic()
		_enter_contract_area()
		_deploy_allies(false)
		galaxy.visited[destination] = true
		galaxy.expeditions.discover(destination)
		notice = "Вход в систему «%s»." % system_data(destination).name
		changed.emit()
		return true
	if adventure != null:
		_clear_enemies()
		_enter_adventure_sector()
		notice = "Вход в систему «%s»." % SYSTEMS[destination].name
		changed.emit()
		return true
	enemies.clear()
	drones.clear()
	scan_index = 0
	if destination == DISTRESS:
		if not is_instance_valid(_cascade_enemy):
			_cascade_enemy = _spawn_enemy(ship_position + Vector2.from_angle(heading) * 260.0)
		if is_instance_valid(_cascade_enemy) and not _cascade_enemy.disabled():
			enemies.append(_cascade_enemy)
	if destination == DISTRESS and not incident_seen:
		incident_seen = true
		notice = "Двигатель повреждён. Возле «Каскада» обнаружен вражеский бур."
		deck.damage_engine(0.30)
	else:
		notice = "Прыжок завершён. Система «%s»." % SYSTEMS[destination].name
	changed.emit()
	return true


func dock_blocker() -> String:
	if jump_target >= 0 or not jump_route.is_empty():
		return "Сначала прервите маршрут."
	if docking_time > 0.0:
		return "Идёт стыковка."
	if in_training and not training_can_dock:
		return "Сначала выполни учебные задачи."
	if not has_station():
		return "В этой системе нет станции."
	if stage == Stage.COMPLETE or not battle_result.is_empty():
		return "Рейс завершён."
	if docked:
		return ""
	if galaxy != null and galaxy.standing(system_data(current_system).owner) < Galaxy.Standing.NEUTRAL:
		return "Империя запретила стыковку и обслуживание."
	if (adventure != null or galaxy != null) and (not enemies.is_empty() or not drones.is_empty() or _boarded()):
		return "Причал закрыт во время боя."
	if deck.hacked(deck.airlock_tile):
		return "Управление шлюзом перехвачено."
	if distance_to_station() > DOCK_RANGE:
		return "Войдите в зону стыковки."
	if velocity.length() > DOCK_SPEED:
		return "Снизьте скорость до %d ед/с." % int(DOCK_SPEED)
	if galaxy == null and adventure == null and current_system == DISTRESS and stage == Stage.ANSWER_DISTRESS and (deck.airlock_progress < 1.0 or not deck.module_online(deck.airlock_tile)):
		return "Подготовьте шлюз на палубе."
	return ""


func toggle_docking() -> bool:
	if not dock_blocker().is_empty():
		return false
	if docked:
		docked = false
		body.fixed = false
		notice = "Корабль отстыкован."
	else:
		_begin_docking()
	changed.emit()
	return true


func _begin_docking() -> void:
	stop_laser()
	body.fixed = true
	body.active.clear()
	thrusting = false
	turn_input = 0.0
	angular_velocity = 0.0
	acceleration = Vector2.ZERO
	flash_remaining = 0.0
	velocity = Vector2.ZERO
	var station_rotation := station_body.heading + PI * 0.5
	_dock_start_bearing = station_position().angle_to_point(ship_position) - station_rotation
	dock_angle = snappedf(_dock_start_bearing, PI * 0.5)
	_dock_start_radius = distance_to_station()
	_dock_start_heading = heading
	docking_time = DOCK_SECONDS


func _advance_station(delta: float) -> void:
	if docking_time <= 0.0 and not docked:
		return
	if deck.disabled():
		docking_time = 0.0
		docked = false
		body.fixed = false
		return
	var was_docking := docking_time > 0.0
	docking_time = move_toward(docking_time, 0.0, delta)
	var approach := smoothstep(0.0, 1.0, 1.0 - docking_time / DOCK_SECONDS)
	var angle := lerp_angle(_dock_start_bearing, dock_angle, approach) + station_body.heading + PI * 0.5
	var radius := lerpf(_dock_start_radius, DOCK_RADIUS, approach)
	ship_position = station_position() + Vector2.from_angle(angle) * radius
	heading = lerp_angle(_dock_start_heading, angle + PI, approach)
	if was_docking and docking_time == 0.0:
		_finish_docking()


func _finish_docking() -> void:
	docked = true
	if galaxy != null:
		notice = "Пристыкован. Сдайте груз на станции или через журнал." if can_turn_in_delivery() else "Пристыкован. Доступны услуги станции."
		if save_galaxy(true) != OK:
			notice += " Ошибка автосохранения."
		return
	if adventure != null:
		_arrive_at_adventure_station()
		return
	if in_training:
		deck.board_passengers(RESCUE_COUNT)
		delivered = RESCUE_COUNT
		stage = Stage.COMPLETE
		return
	if current_system == DISTRESS:
		if stage == Stage.ANSWER_DISTRESS:
			survivors_onboard = RESCUE_COUNT
			deck.board_passengers(survivors_onboard)
			stage = Stage.DELIVER_SURVIVORS
			notice = "На борту %d человек. Доставьте их в Гавань или на Рубеж." % RESCUE_COUNT
		else:
			notice = "Выжившие с «Каскада» уже на борту."
		return
	fuel = FULL_FUEL
	if stage == Stage.DELIVER_SURVIVORS:
		delivered = survivors_onboard
		survivors_onboard = 0
		deck.unload_passengers()
		stage = Stage.COMPLETE
		notice = "На станцию «%s» доставлено %d человек." % [SYSTEMS[current_system].station, delivered]
	else:
		notice = "Стыковка со станцией «%s». Топливо пополнено." % SYSTEMS[current_system].station


func _physics_process(delta: float) -> void:
	delta *= simulation_speed
	if galaxy != null and battle_result.is_empty():
		galaxy.elapsed += delta
	if not battle_result.is_empty():
		_advance_defeat(delta)
		return
	_apply_ion_hazards(delta)
	if galaxy != null:
		_apply_galaxy_hazards(delta)
		_advance_traffic(delta)
	var draw := computer.overload_draw() * delta
	deck.power.spend(minf(deck.power.energy, draw))
	if not in_arena:
		station_body.heading = wrapf(station_body.heading + station_body.spin * delta, -PI, PI)
	var firing := (manual_control and not docked and docking_time <= 0.0 and stage != Stage.COMPLETE
		and jump_target < 0 and battle_result.is_empty() and Input.is_action_pressed("flight_fire"))
	if not firing or weapon_efficiency() <= 0.0:
		stop_laser()
		if not firing:
			_laser_spent = false
	var steering := 0.0
	var forward_thrust := false
	var braking := false
	if manual_control:
		steering = Input.get_axis("flight_turn_left", "flight_turn_right")
		forward_thrust = Input.is_action_pressed("flight_thrust")
		braking = Input.is_action_pressed("flight_brake")

	var stabilized := manual_control and Input.is_action_pressed("flight_stabilize")
	var shield_efficiency := _shield_efficiency()
	if deck.hacked(deck.shield_tile):
		body.shield.absorb(delta * 13.0)
	var changed_shield := body.shield.advance(delta, shield_efficiency > 0.0, shield_efficiency)
	var changed_flight := advance_flight(delta, steering if jump_target < 0 else 0.0,
		forward_thrust and jump_target < 0, braking and jump_target < 0, stabilized or jump_target >= 0)
	var changed_battle := _advance_battle(delta)
	if not battle_result.is_empty():
		changed.emit()
		return
	if has_station():
		_advance_station(delta)
	var changed_rocks := _advance_asteroids(delta)
	var changed_wrecks := _advance_wrecks(delta)
	var changed_loot := _advance_salvage(delta)
	var channeling := selected_relic() < 0 and weapon != null and weapon.kind == WeaponProfile.Kind.LASER
	if firing and channeling:
		fire()
	var changed_weapons := _advance_weapons(delta)
	_advance_jump(delta)
	if galaxy != null:
		_advance_beacon(delta)
	if firing and not channeling and fire():
		return # Firing already notified the view.
	if changed_flight or changed_weapons or changed_battle or changed_rocks or changed_wrecks or changed_loot or changed_shield or not in_arena:
		changed.emit()


func advance_flight(delta: float, steering: float, forward_thrust: bool, braking: bool,
		stabilized := false) -> bool:
	if docked or docking_time > 0.0 or stage == Stage.COMPLETE or not battle_result.is_empty() or delta <= 0.0:
		return false
	var previous_velocity := velocity
	var previous_acceleration := acceleration
	var previous_angular := angular_velocity
	var had_visuals := not body.active.is_empty()
	if deck.electronics_burned:
		body.active.clear()
		thrusting = false
		turn_input = 0.0
		acceleration = Vector2.ZERO
		ship_position += velocity * delta
		heading = wrapf(heading + angular_velocity * delta, -PI, PI)
		if has_station():
			_resolve_contact()
		return had_visuals or not velocity.is_zero_approx() or not is_zero_approx(angular_velocity)
	var pilot := deck.pilot_efficiency()
	if pilot <= 0.0 and deck.module_online(deck.bridge_tile):
		pilot = _automated_efficiency("pilot") * deck.hull.condition(deck.bridge_tile)
	var engine_online := deck.module_online(deck.engine_tile)
	var engine := deck.hull.condition(deck.engine_tile) if engine_online else 0.0
	var drive := lerpf(0.38, 1.0, deck.engine_health) * engine * pilot * deck.drive_modifier()
	turn_input = steering * pilot if engine_online else 0.0
	if turn_input * angular_velocity > 0.0 and absf(angular_velocity) >= MAX_SPIN * pilot:
		turn_input = 0.0
	var main := drive if forward_thrust and not braking else 0.0
	var brake := engine * pilot if braking else 0.0
	var assistance := computer.enabled("assist")
	var supply := body.advance(delta, main, turn_input, brake,
		engine_online and pilot > 0.0 and (stabilized or braking and assistance), assistance)
	thrusting = main > 0.0 and supply > 0.0
	if thrusting:
		velocity = velocity.limit_length(maxf(MAX_SPEED * drive, previous_velocity.length()))
	velocity *= exp(-LINEAR_DRAG * delta)
	var forward := Vector2.from_angle(heading)
	velocity -= forward * maxf(0.0, velocity.dot(forward)) * (1.0 - exp(-FORWARD_DRAG * delta))
	if velocity.length_squared() < 0.0025:
		velocity = Vector2.ZERO
	ship_position += velocity * delta
	if has_station():
		_resolve_contact()
	acceleration = (velocity - previous_velocity) / delta
	return (had_visuals or not body.active.is_empty() or previous_angular != 0.0
		or not velocity.is_zero_approx() or previous_velocity != velocity
		or previous_acceleration != acceleration)


func select_test_weapon(index: int) -> void:
	if not in_arena or index < 0 or index >= TEST_WEAPONS.size() + Relics.TITLES.size():
		return
	stop_laser()
	test_weapon = index
	weapon = TEST_WEAPONS[mini(index, TEST_WEAPONS.size() - 1)]
	changed.emit()


func selected_relic() -> int:
	if in_arena:
		return test_weapon - TEST_WEAPONS.size() if test_weapon >= TEST_WEAPONS.size() else -1
	return galaxy.fitted_relic if galaxy != null else -1


func mission_line() -> String:
	if in_training:
		return training_hint
	if galaxy != null or adventure != null or in_arena:
		return ""
	match stage:
		Stage.ANSWER_DISTRESS:
			return "Эвакуируйте экипаж станции «Каскад» в системе Искра."
		Stage.DELIVER_SURVIVORS:
			return "Доставьте выживших на станцию в Гавани или на Рубеже."
		Stage.COMPLETE:
			return "Спасательный рейс завершён. Спасено: %d." % delivered
	return ""


func weapon_cycle() -> float:
	if weapon == null or weapon.projectile == null or docked or docking_time > 0.0 or jump_target >= 0 \
			or stage == Stage.COMPLETE or not battle_result.is_empty() or weapon_efficiency() <= 0.0:
		return -1.0
	var relic := selected_relic()
	if relic < 0 and weapon.kind == WeaponProfile.Kind.LASER:
		return 1.0 if is_instance_valid(laser_beam) else (0.0 if _laser_spent else clampf(deck.power.energy, 0.0, 1.0))
	var cost: float = Relics.ENERGY[relic] if relic >= 0 else weapon.energy_cost
	var duration: float = Relics.COOLDOWN[relic] if relic >= 0 else weapon.cooldown / weapon_efficiency()
	var charge := 1.0 if cost <= 0.0 else minf(1.0, deck.power.energy / cost)
	return minf(charge, clampf(1.0 - weapon_cooldown / maxf(0.01, duration), 0.0, 1.0))


func weapon_status() -> String:
	if jump_target >= 0:
		return "Подготовка прыжка"
	var relic := selected_relic()
	if relic >= 0:
		return "%s · %d Э" % [Relics.TITLES[relic], int(Relics.ENERGY[relic])]
	if weapon == null or weapon.projectile == null:
		return "Не установлено"
	if not deck.module_online(deck.weapons_tile):
		return "Орудие отключено"
	if weapon_efficiency() <= 0.0:
		return "Пост свободен"
	if docked or docking_time > 0.0 or stage == Stage.COMPLETE or not battle_result.is_empty():
		return "Заблокировано"
	if weapon.kind == WeaponProfile.Kind.LASER:
		return "Луч активен" if is_instance_valid(laser_beam) else ("Зарядка" if _laser_spent or deck.power.energy <= 0.0 else "Готово")
	if weapon_cooldown > 0.0:
		return "Перезарядка"
	return "Готово" if deck.power.can_spend(weapon.energy_cost) else "Зарядка"


func fire() -> bool:
	if jump_target >= 0:
		return false
	if weapon == null or weapon.projectile == null or docked or docking_time > 0.0 or stage == Stage.COMPLETE or not battle_result.is_empty():
		return false
	var efficiency := weapon_efficiency()
	if deck.disabled() or efficiency <= 0.0:
		return false
	var relic := selected_relic()
	if relic >= 0:
		return _fire_relic(relic)
	var is_laser := weapon.kind == WeaponProfile.Kind.LASER
	if is_laser:
		if is_instance_valid(laser_beam) or _laser_spent or deck.power.energy <= 0.0:
			return false
	elif weapon_cooldown > 0.0 or not deck.power.can_spend(weapon.energy_cost):
		return false
	var gunner := deck.operator_at(deck.WorkPose.WEAPONS)
	var spread := (1.0 - deck.hull.condition(deck.weapons_tile)) * weapon.damaged_spread_degrees
	if gunner == null:
		spread += (1.0 - efficiency) * 20.0
	elif gunner.role != "Наводчик":
		spread += 5.0
	var assist := assisted_target()
	var aim := heading
	if not assist.is_empty():
		aim += clampf(angle_difference(heading, assist.angle), -deg_to_rad(4.0), deg_to_rad(4.0))
	var angle := aim + deg_to_rad(randf_range(-spread, spread))
	var mount := body.model.muzzle
	mount.y = -weapon.muzzle_offset
	if not _launch_shot(weapon, body, mount, angle, false):
		return false
	if is_laser:
		laser_beam = projectiles.back()
		laser_beam.automated = gunner == null
		laser_beam.damage *= efficiency
	else:
		deck.power.spend(weapon.energy_cost)
		weapon_fired.emit(weapon.kind)
	flash_direction = Vector2.from_angle(angle)
	flash_remaining = FLASH_SECONDS if weapon.kind in [WeaponProfile.Kind.KINETIC, WeaponProfile.Kind.MISSILE, WeaponProfile.Kind.RAIL] else 0.0
	if not is_laser:
		weapon_cooldown = weapon.cooldown / efficiency
	changed.emit()
	return true


func _fire_relic(relic: int) -> bool:
	if (not in_arena and (galaxy == null or not galaxy.expeditions.restored)) or weapon_cooldown > 0.0 or not deck.power.spend(Relics.ENERGY[relic]):
		return false
	relic_flash = Relics.FLASH_TIME[relic]
	relic_flash_kind = relic
	relic_origin = muzzle_position()
	relic_bearing = heading
	relic_impacts.clear()
	relic_end = relic_origin + Vector2.from_angle(heading) * Relics.RANGE[relic]
	weapon_cooldown = Relics.COOLDOWN[relic]
	var targets := _weapon_targets()
	if relic == Relics.Relic.CORVUS:
		for projectile in projectiles:
			if projectile.profile.kind == WeaponProfile.Kind.MISSILE and projectile.target_body != null \
					and Relics.cone_contains(relic_origin, heading, projectile.position, relic):
				projectile.disable_guidance()
	if relic == Relics.Relic.RIFT:
		var hit := Relics.ray_target(relic_origin, heading, targets, body)
		if hit != null:
			relic_end = Physics.segment_hit(relic_origin, relic_end, hit.body.outline())
			relic_impacts.append(relic_end)
			if hit is Defense:
				hit.rift_strike(Relics.RIFT_DAMAGE)
			else:
				hit.strike(Relics.RIFT_DAMAGE, 0.85, 45.0, -Vector2.from_angle(heading))
	else:
		for target in targets:
			if target.body == body or target.disabled() or not Relics.cone_contains(relic_origin, heading, target.body.position, relic):
				continue
			relic_impacts.append(target.body.position)
			if relic == Relics.Relic.CORVUS:
				target.body.active.clear()
				if target is Defense:
					target.burn_electronics()
				elif target.deck != null:
					target.deck.burn_electronics()
					if target.body.shield != null:
						target.body.shield.absorb(target.body.shield.capacity)
				else:
					target.drone.strike(target.drone.health)
			else:
				if target is Defense:
					target.neural_strike()
					if target.surrendered:
						notice = "Гарнизон станции капитулировал."
				elif target.deck != null:
					target.deck.neutralize_crew()
	weapon_fired.emit(WeaponProfile.Kind.RAIL if relic == Relics.Relic.RIFT else WeaponProfile.Kind.EMP)
	changed.emit()
	return true


func assisted_target() -> Dictionary:
	if not computer.enabled("aim") or weapon == null:
		return {}
	var speed := 510.0
	match weapon.kind:
		WeaponProfile.Kind.LASER: speed = INF
		WeaponProfile.Kind.RAIL: speed = weapon.rail_speed
		WeaponProfile.Kind.MISSILE: speed = weapon.missile_speed
		WeaponProfile.Kind.EMP: speed = weapon.emp_speed
	var origin := muzzle_position()
	var target: Physics.Body
	var best := INF
	for candidate in _weapon_targets():
		if not candidate.hostile or candidate.disabled():
			continue
		var offset := candidate.body.position - origin
		if offset.length_squared() > 950.0 ** 2 or absf(angle_difference(heading, offset.angle())) > deg_to_rad(13.0):
			continue
		if offset.length_squared() < best:
			best = offset.length_squared()
			target = candidate.body
	if target == null:
		return {}
	var lead := target.position
	if speed != INF:
		for iteration in range(4):
			lead = target.position + target.velocity * minf(origin.distance_to(lead) / speed, 3.0)
	var angle := origin.angle_to_point(lead)
	return {"point": lead, "angle": angle} if absf(angle_difference(heading, angle)) <= deg_to_rad(13.0) else {}


func stop_laser() -> void:
	if not is_instance_valid(laser_beam):
		return
	projectiles.erase(laser_beam)
	laser_beam.queue_free()
	laser_beam = null
	changed.emit()


func muzzle_position() -> Vector2:
	var mount := body.model.muzzle
	mount.y = -weapon.muzzle_offset if weapon != null else mount.y
	return body.model.world_point(mount, ship_position, heading)


func _advance_weapons(delta: float) -> bool:
	var updated := not projectiles.is_empty() or weapon_cooldown > 0.0 or flash_remaining > 0.0 or relic_flash > 0.0
	weapon_cooldown = move_toward(weapon_cooldown, 0.0, delta)
	flash_remaining = move_toward(flash_remaining, 0.0, delta)
	relic_flash = move_toward(relic_flash, 0.0, delta)
	if not projectiles.is_empty():
		var targets := _weapon_targets()
		var station := station_body if station_defense == null and has_station() else null
		var wreck_colliders := _wreck_colliders()
		for projectile in projectiles:
			if projectile.profile.kind == WeaponProfile.Kind.EMP:
				Weapons.jam_missiles(projectile, delta, projectiles)
		for index in range(projectiles.size() - 1, -1, -1):
			var projectile := projectiles[index]
			if not Weapons.tick(projectile, delta, targets, station, wreck_colliders):
				if projectile == laser_beam:
					_laser_spent = deck.power.energy <= 0.0
					laser_beam = null
				projectiles.remove_at(index)
				projectile.queue_free()
	return updated


func _weapon_targets() -> Array[Weapons.Target]:
	var targets: Array[Weapons.Target] = [Weapons.Target.new(body, deck, false)]
	if station_defense != null and not station_defense.disabled():
		targets.append(station_defense)
	if is_instance_valid(merchant) and not merchant.disabled():
		var trader := Weapons.Target.new(merchant.body, merchant.deck, false)
		trader.neutral = true
		trader.guarded = _port_protects(merchant.position)
		targets.append(trader)
	for ally in allies:
		targets.append(Weapons.Target.new(ally.body, ally.deck, false))
	for hostile in enemies:
		targets.append(Weapons.Target.new(hostile.body, hostile.deck, true))
	for drone in drones:
		targets.append(Weapons.Target.new(drone.body, null, true, drone))
	return targets


func _launch_shot(profile: WeaponProfile, shooter: Physics.Body, mount: Vector2, angle: float, hostile: bool,
		preferred_target: Physics.Body = null) -> bool:
	var instance := profile.projectile.instantiate()
	var shot := instance as Projectile
	if shot == null:
		instance.free()
		push_error("Weapon projectile must inherit projectile.gd")
		return false
	var targets: Array[Weapons.Target] = []
	if profile.kind == WeaponProfile.Kind.MISSILE:
		for candidate in _weapon_targets():
			if preferred_target == null or candidate.body == preferred_target:
				targets.append(candidate)
	Weapons.begin(shot, profile, shooter, mount, angle, hostile, targets)
	add_child(shot)
	projectiles.append(shot)
	return true


func _advance_battle(delta: float) -> bool:
	if not battle_result.is_empty() or stage == Stage.COMPLETE:
		return false
	if deck.disabled():
		_begin_defeat()
		return true
	_advance_allies(delta)
	var merchant_contact_changed := _resolve_merchant_collisions()
	var station_active := _advance_station_defense(delta)
	var fleet_contact := _resolve_fleet_contacts(delta)
	if enemies.is_empty() and drones.is_empty():
		return station_active or merchant_contact_changed or fleet_contact or not allies.is_empty()
	var obstacles := _wreck_colliders()
	var pressure: Dictionary[Physics.Body, int] = {}
	for index in range(enemies.size() - 1, -1, -1):
		var hostile := enemies[index]
		if hostile.body.shield != null:
			if hostile.deck.hacked(hostile.deck.shield_tile):
				hostile.body.shield.absorb(delta * 13.0)
			var operator := hostile.deck.operator_at(DeckSimulation.WorkPose.SHIELD)
			hostile.body.shield.advance(delta, operator != null,
				1.28 if operator != null and operator.specialty == DeckSimulation.SHIELD_TECH else 1.0)
		hostile.hit_remaining = move_toward(hostile.hit_remaining, 0.0, delta)
		if hostile.disabled():
			if hostile.contract_pirate:
				var hunt := _local_contract(Galaxy.Contract.HUNT)
				if not hunt.is_empty():
					hunt.remaining -= 1
					if hunt.remaining == 0:
						_complete_contract(hunt)
			if not in_training:
				_add_wreck(hostile)
			if adventure != null and hostile.encounter_slot >= 0:
				var away := ship_position.direction_to(hostile.position)
				if away.is_zero_approx():
					away = Vector2.UP
				var at := hostile.position + away.orthogonal() * 46.0
				var kind: int = Adventure.ENCOUNTERS[current_system][hostile.encounter_slot]
				adventure.record_defeat(current_system, hostile.encounter_slot, at, kind, hostile.velocity * 0.55)
			notice = "%s выведен из строя." % hostile.call_sign
			if hostile != _cascade_enemy:
				hostile.queue_free()
			enemies.remove_at(index)
		elif not in_training:
			hostile.obstacles = obstacles
			hostile.belt_center = station_position() if not in_arena else Vector2.INF
			var target := _enemy_target(hostile, pressure)
			hostile.combat_target = target
			pressure[target] = pressure.get(target, 0) + 1
			hostile.advance(delta, target.position, target.velocity)
			if not in_arena:
				Belt.constrain(hostile.body, station_position())
			if hostile.shot_requested:
				_fire_hostile(hostile)
			if hostile is SwarmShip:
				_maybe_launch_drone(hostile)
			elif hostile is Interceptor:
				if target == body and not docked and docking_time <= 0.0:
					hostile.advance_boarding(delta, deck, ship_position)
				else:
					for ally in allies:
						if ally.body == target:
							hostile.advance_boarding(delta, ally.deck, ally.position)
							break

	_advance_drones(delta)
	for index in range(enemies.size()):
		var hostile := enemies[index]
		_resolve_enemy_contact(hostile, delta)
		for other in range(index + 1, enemies.size()):
			var hit := Physics.contact(hostile.body, enemies[other].body)
			if hit != null:
				var second := enemies[other]
				Physics.resolve(hostile.body, second.body, hit, 0.18)
				_collision_damage(hostile.deck, hostile.body, hit)
				_collision_damage(second.deck, second.body, hit)
	return true


func _enemy_target(hostile: EnemyShip, pressure: Dictionary[Physics.Body, int]) -> Physics.Body:
	if hostile.pirate and is_instance_valid(merchant) and not merchant.disabled() \
			and not _port_protects(merchant.position) and hostile.position.distance_to(ship_position) > 335.0:
		return merchant.body
	var target := body
	var nearest := _target_cost(hostile, body, pressure.get(body, 0))
	for ally in allies:
		var distance := _target_cost(hostile, ally.body, pressure.get(ally.body, 0))
		if not ally.disabled() and distance < nearest:
			target = ally.body
			nearest = distance
	return target


func _target_cost(hostile: EnemyShip, candidate: Physics.Body, pressure: int) -> float:
	var lock_bonus := 55.0 if hostile.combat_target == candidate else 0.0
	return hostile.position.distance_to(candidate.position) + float(pressure) * 85.0 - lock_bonus


func _closest_friendly_body(at: Vector2) -> Physics.Body:
	var target := body
	var nearest := at.distance_squared_to(ship_position)
	for ally in allies:
		var distance := at.distance_squared_to(ally.position)
		if not ally.disabled() and distance < nearest:
			target = ally.body
			nearest = distance
	return target


func fleet_hire_blocker(option: int) -> String:
	if not station_access() or option < 0 or option >= FLEET_PRICES.size():
		return "Нужна доступная станция."
	if galaxy.fleet.size() >= FLEET_COUNTS[option]:
		return "В строю уже достаточно кораблей."
	if galaxy.credits < FLEET_PRICES[option]:
		return "Недостаточно кредитов."
	var owner: int = system_data(current_system).owner
	if option == 2 and (owner < 0 or galaxy.standing(owner) != Galaxy.Standing.ALLIED):
		return "Нужен статус союзного наёмника у владельца станции."
	return ""


func hire_fleet(option: int) -> void:
	if not fleet_hire_blocker(option).is_empty():
		return
	_store_allies()
	for index in range(galaxy.fleet.size(), FLEET_COUNTS[option]):
		galaxy.fleet.append({"kind": Opponent.MISSILE_FIGHTER if index % 3 == 2 else Opponent.FIGHTER})
	galaxy.credits -= FLEET_PRICES[option]
	_deploy_allies(false)
	notice = "Флот готов и будет сопровождать корабль."
	_save_galaxy_purchase()


func add_test_fleet(kind: Opponent) -> void:
	if not in_arena or allies.size() >= 8:
		return
	var index := allies.size()
	for slot in mini(2, 8 - index):
		var bearing := heading + PI * 0.5 + (index + slot) * 0.73
		var ally := _spawn_enemy(ship_position + Vector2.from_angle(bearing) * 240.0, kind)
		ally.call_sign = "Союзный корабль %d" % (index + slot + 1)
		ally.deck.damage_enabled = true
		ally.encounter_slot = index + slot
		allies.append(ally)
	changed.emit()


func _clear_allies() -> void:
	for ally in allies:
		ally.queue_free()
	allies.clear()


func _store_allies() -> void:
	if galaxy == null or allies.is_empty():
		return
	_retire_allies()
	for ally in allies:
		var state := galaxy.fleet[ally.encounter_slot]
		state.deck = ally.deck.flight_checkpoint()
		state.position = ally.position
		state.heading = ally.heading
		state.velocity = ally.velocity


func _deploy_allies(restore_position: bool) -> void:
	if not restore_position:
		_clear_allies()
	for index in galaxy.fleet.size():
		var state := galaxy.fleet[index]
		var offset := Vector2.from_angle(heading + PI * 0.5 + index * 0.74) * (290.0 + index * 20.0)
		var ally := _spawn_enemy(state.get("position", ship_position + offset) if restore_position else ship_position + offset, state.kind)
		ally.call_sign = "Союзный корабль %d" % (index + 1)
		ally.encounter_slot = index
		if state.has("deck"):
			ally.deck.restore_flight(state.deck)
		if restore_position:
			ally.heading = state.get("heading", ally.heading)
			ally.velocity = state.get("velocity", Vector2.ZERO)
		allies.append(ally)


func _retire_allies() -> void:
	if allies.is_empty():
		return
	var dead := false
	for index in range(allies.size() - 1, -1, -1):
		var ally := allies[index]
		if ally.disabled():
			_add_wreck(ally)
			if galaxy != null:
				galaxy.fleet.remove_at(index)
			ally.queue_free()
			allies.remove_at(index)
			dead = true
	if dead:
		for index in allies.size():
			allies[index].encounter_slot = index



func _advance_allies(delta: float) -> void:
	_retire_allies()
	if allies.is_empty():
		return
	var targets := _weapon_targets()
	var focus := _fleet_focus(targets)
	var secondary := _fleet_focus(targets, focus) if allies.size() >= 4 and focus != null else null
	var axis := Vector2.from_angle(heading)
	if focus != null and not ship_position.is_equal_approx(focus.position):
		axis = ship_position.direction_to(focus.position)
	var obstacles := _wreck_colliders()
	obstacles.append(body)
	if has_station():
		obstacles.append(station_body)
	for ally in allies:
		obstacles.append(ally.body)

	for ally in allies:
		var index := ally.encounter_slot
		var rank := floori(float(index) * 0.5)
		var flank := -1.0 if index % 2 == 0 else 1.0
		var lateral := axis.orthogonal() * flank
		var formation := ship_position - axis * (150.0 + rank * 104.0) + lateral * (122.0 + rank * 23.0)
		var formation_speed := velocity
		var aim: Variant = null
		var condition := ally.deck.hull.integrity / DeckSimulation.Hull.HULL_MAX
		ally.retreating = condition < (0.55 if ally.retreating else 0.34)
		ally.combat_target = null
		if ally.retreating:
			var withdrawal := axis if focus != null else Vector2.ZERO
			formation -= withdrawal * 490.0
		elif focus != null:
			var contact: Physics.Body = secondary if rank % 2 == 1 and secondary != null else focus
			var attack_axis := ship_position.direction_to(contact.position)
			if attack_axis.is_zero_approx():
				attack_axis = axis
			var missiles := ally.weapon != null and ally.weapon.kind == WeaponProfile.Kind.MISSILE
			var assault := contact == station_body
			var distance := (335.0 if missiles else 205.0) + (45.0 if assault else 0.0) + rank * 17.0
			# Against a station, spread the approach so the firing lanes do not overlap.
			var separation := (120.0 if assault else 75.0) + rank * 57.0
			formation = contact.position - attack_axis * distance + attack_axis.orthogonal() * flank * separation
			formation_speed = contact.velocity
			ally.combat_target = contact
			var offset := contact.position - ally.position
			aim = (offset + contact.velocity * minf(offset.length() / 510.0, 0.65)).angle() if not missiles else offset.angle()
		ally.obstacles = obstacles
		ally.belt_center = station_position() if not in_arena else Vector2.INF
		ally.advance(delta, formation, formation_speed, true, aim)
		if aim != null and _fleet_can_fire(ally, ally.combat_target, float(aim), obstacles):
			_fire_hostile(ally, false)


func _fleet_focus(targets: Array[Weapons.Target], primary: Physics.Body = null) -> Physics.Body:
	var focus: Physics.Body
	var threat_distance := 820.0 ** 2
	for contact in targets:
		if not contact.hostile or contact.disabled() or contact.body == primary:
			continue
		if contact is Defense and (not _station_hostile() or contact.burned):
			continue
		if primary != null and ship_position.direction_to(primary.position).dot(
				ship_position.direction_to(contact.body.position)) > 0.65:
			continue
		var distance := contact.body.position.distance_squared_to(ship_position)
		if distance < threat_distance:
			focus = contact.body
			threat_distance = distance
	return focus


func _fleet_can_fire(ally: EnemyShip, target: Physics.Body, aim: float, obstacles: Array[Physics.Body]) -> bool:
	if ally.weapon == null or ally.weapons_cooldown > 0.0 or not ally.deck.weapons_are_manned() \
			or ally.deck.power.energy < ally.weapon.energy_cost + 8.0 or ally.position.distance_squared_to(target.position) > 414.0 ** 2 \
			or absf(angle_difference(ally.heading, aim)) > 0.14:
		return false
	var muzzle := ally.body.model.world_point(ally.body.model.muzzle, ally.position, ally.heading)
	for obstacle in obstacles:
		if obstacle != ally.body and obstacle != target and Physics.segment_hit(muzzle, target.position, obstacle.outline()) != null:
			return false
	return true


func _can_capture_station() -> bool:
	if station_defense == null or station_defense.disabled() or not _station_hostile() and not station_defense.surrendered:
		return false
	if distance_to_station() > DOCK_RANGE + 25.0 or velocity.length() > DOCK_SPEED \
			or not allies.any(func(ally: EnemyShip) -> bool: return not ally.disabled() and not ally.retreating):
		return false
	var defense := station_defense
	return defense.surrendered or defense.burned or (defense.hangar <= 0.0 and
		defense.integrity <= Defense.CORE_POINTS[defense.tier] * 0.2 and defense.turrets.count(0.0) == defense.turrets.size())


func capture_recipients() -> Array[int]:
	var recipients: Array[int] = []
	if not _can_capture_station():
		return recipients
	var current := system_data(current_system)
	for index in galaxy.systems.size():
		var star := galaxy.systems[index]
		var owner: int = star.owner
		if owner >= 0 and owner != current.owner and owner not in recipients and not star.station.is_empty() 				and not galaxy.station_destroyed(index) and galaxy.standing(owner) >= Galaxy.Standing.NEUTRAL 				and star.map.distance_to(current.map) <= Galaxy.RANGE * 1.65:
			recipients.append(owner)
	return recipients


func transfer_station(owner: int) -> void:
	if owner not in capture_recipients():
		return
	var star := system_data(current_system)
	star.owner = owner
	station_defense.aggressed = false
	station_defense.surrendered = false
	station_defense.damage_received = 0.0
	station_defense.alerted = false
	galaxy.change_standing(owner, 28)
	galaxy._rebuild_territories()
	notice = "Станция передана державе «%s»." % Galaxy.EMPIRES[owner]
	if save_galaxy(true) != OK:
		_store_station_defense()
	changed.emit()


func _station_hostile() -> bool:
	return station_defense != null and not station_defense.surrendered and (station_defense.aggressed or
		galaxy.standing(system_data(current_system).owner) == Galaxy.Standing.WANTED)


func _store_station_defense() -> void:
	if station_defense != null:
		var data := station_defense.checkpoint()
		data.day = galaxy.day
		galaxy.defenses[current_system] = data


func _advance_station_defense(delta: float) -> bool:
	var defense := station_defense
	if defense == null:
		return false
	var owner: int = system_data(current_system).owner
	if defense.disabled():
		if not _reported_station_loss:
			_reported_station_loss = true
			galaxy.change_standing(owner, -85)
			galaxy.economy.lose_station(current_system, system_data(current_system).station, galaxy.day)
			_store_station_defense()
			notice = "Станция уничтожена. Подойдите к обломкам, чтобы забрать добычу."
			if docked or docking_time > 0.0:
				docked = false
				docking_time = 0.0
				body.fixed = false
		return false
	if defense.damage_received > 0.0 and not defense.warned:
		defense.warned = true
		notice = "Станция предупреждает: прекратите огонь."
	if defense.damage_received >= 35.0 and not defense.aggressed:
		defense.aggressed = true
		galaxy.change_standing(owner, -70)
	if defense.surrendered or defense.burned:
		defense.alerted = false
		return false
	defense.advance(delta)
	var target := _closest_friendly_body(station_position())
	var distance := station_position().distance_to(target.position)
	defense.alerted = _station_hostile() and distance <= Defense.WARN_RANGE
	if not defense.alerted or defense.emp_time > 0.0 or defense.damage_received == 0.0 and docked:
		return false
	if distance > Defense.DRONE_RANGE:
		if not defense.warned:
			defense.warned = true
			notice = "Военная зона. Немедленно покиньте зону обороны."
		return false
	if defense.hangar > 0.0 and defense.launch_delay == 0.0:
		var deployed := 0
		for drone in drones:
			if drone.carrier_id == Defense.CARRIER_ID and not drone.disabled():
				deployed += 1
		if deployed < Defense.DRONE_LIMITS[defense.tier]:
			var bearing := station_position().angle_to_point(ship_position)
			var drone := Drone.new(station_position() + Vector2.from_angle(bearing) * 200.0, bearing + deployed * 1.4)
			drone.carrier_id = Defense.CARRIER_ID
			drones.append(drone)
			defense.launch_delay = 1.8
			notice = "Станция выпустила дронов."
	if distance > Defense.GUN_RANGE:
		return true
	for index in defense.turrets.size():
		if defense.turrets[index] <= 0.0 or defense.cooldowns[index] > 0.0:
			continue
		var mount := defense.mount(Defense.OFFSETS[index])
		var origin := station_body.model.world_point(mount, station_body.position, station_body.heading)
		var outward := (origin - station_body.position).normalized()
		var aim := origin.direction_to(target.position + target.velocity * minf(origin.distance_to(target.position) / 510.0, 0.8))
		if outward.dot(aim) < -0.15:
			continue
		if _launch_shot(STATION_WEAPON, station_body, mount, aim.angle(), true):
			defense.cooldowns[index] = Defense.FIRE_INTERVAL[defense.tier]
			weapon_fired.emit(WeaponProfile.Kind.KINETIC)
	return true


func _maybe_launch_drone(carrier: SwarmShip) -> void:
	if carrier.launch_timer > 0.0 or not carrier.deck.weapons_are_manned():
		return
	var occupied: Array[int] = []
	for drone in drones:
		if drone.carrier_id == carrier.get_instance_id() and not drone.disabled():
			occupied.append(drone.orbit_slot)
	if occupied.size() >= SwarmShip.DRONE_LIMIT or not carrier.deck.power.spend(10.0):
		return
	var slot := 0
	while slot in occupied:
		slot += 1
	var phase := carrier.orbit_phase + slot * TAU / SwarmShip.DRONE_LIMIT
	var drone := Drone.new(carrier.position, phase)
	drone.carrier_id = carrier.get_instance_id()
	drone.orbit_slot = slot
	drone.body.velocity = carrier.velocity
	drone.damage_enabled = not in_arena or enemy_damage
	drones.append(drone)
	carrier.launch_timer = SwarmShip.LAUNCH_INTERVAL


func _advance_drones(delta: float) -> void:
	var carriers := {}
	if station_defense != null and station_defense.alerted and not station_defense.disabled():
		carriers[Defense.CARRIER_ID] = true
	for hostile in enemies:
		if hostile is SwarmShip:
			carriers[hostile.get_instance_id()] = true
	for index in range(drones.size() - 1, -1, -1):
		var drone := drones[index]
		if not carriers.has(drone.carrier_id):
			drone.shutdown_time = 3.0 if drone.shutdown_time < 0.0 else move_toward(drone.shutdown_time, 0.0, delta)
		if drone.disabled() or drone.shutdown_time == 0.0:
			var wreck := Wreck.new()
			wreck.position = drone.body.position
			wreck.velocity = drone.body.velocity * 0.45
			wreck.rotation = drone.body.heading + PI * 0.5
			wreck.spin = 0.7
			wreck.vanishes = true
			wreck.broken_hull = true
			wreck.size = 23.0
			wrecks.append(wreck)
			drones.remove_at(index)
			continue
		var target := _closest_friendly_body(drone.body.position)
		drone.advance(delta, target.position, target.velocity, ship_position)
		if not in_arena:
			Belt.constrain(drone.body, station_position())
		if drone.shot_requested and _launch_shot(DRONE_WEAPON, drone.body, drone.body.model.muzzle, drone.body.heading, true):
			weapon_fired.emit(WeaponProfile.Kind.KINETIC)


func _add_wreck(hostile: EnemyShip) -> void:
	var wreck := Wreck.new()
	wreck.position = hostile.model.world_point(Vector2.ZERO, hostile.position, hostile.heading)
	wreck.velocity = hostile.velocity if hostile.deck.hull.integrity > 0.0 else hostile.velocity * 0.45
	wreck.rotation = hostile.heading + PI * 0.5
	wreck.spin = hostile.body.spin
	wreck.broken_hull = hostile.deck.hull.integrity <= 0.0
	wreck.texture = hostile.hull_wreck if wreck.broken_hull else hostile.sprite
	wreck.size = hostile.sprite_size
	wreck.collider = Physics.Body.new()
	wreck.collider.model = hostile.body.model
	wreck.collider.position = hostile.body.position
	wreck.collider.velocity = wreck.velocity
	wreck.collider.heading = hostile.body.heading
	wreck.collider.spin = wreck.spin
	wrecks.append(wreck)


func _wreck_colliders() -> Array[Physics.Body]:
	var obstacles: Array[Physics.Body] = []
	for wreck in wrecks:
		if wreck.collider != null:
			obstacles.append(wreck.collider)
	return obstacles


func _advance_wrecks(delta: float) -> bool:
	var updated := not wrecks.is_empty()
	var previous_velocity := velocity
	for index in range(wrecks.size() - 1, -1, -1):
		var wreck := wrecks[index]
		wreck.age += delta
		if wreck.vanishes:
			wreck.position += wreck.velocity * delta
			if wreck.age >= 0.84:
				wrecks.remove_at(index)
			continue
		var obstacle := wreck.collider
		obstacle.position += obstacle.velocity * delta
		obstacle.heading = wrapf(obstacle.heading + obstacle.spin * delta, -PI, PI)
		if has_station():
			_resolve_wreck_contact(station_body, obstacle)
		_resolve_wreck_contact(body, obstacle)
		if is_instance_valid(merchant):
			_resolve_wreck_contact(merchant.body, obstacle)
		for hostile in enemies:
			_resolve_wreck_contact(hostile.body, obstacle)
		for ally in allies:
			_resolve_wreck_contact(ally.body, obstacle)
		wreck.velocity = obstacle.velocity
		wreck.position = obstacle.model.world_point(Vector2.ZERO, obstacle.position, obstacle.heading)
		wreck.rotation = obstacle.heading + PI * 0.5
	if delta > 0.0:
		acceleration += (velocity - previous_velocity) / delta
	return updated


func _resolve_wreck_contact(ship: Physics.Body, obstacle: Physics.Body) -> void:
	if ship.position.distance_squared_to(obstacle.position) > (ship.shield_radius() + obstacle.shield_radius()) ** 2:
		return
	var contact := Physics.contact(ship, obstacle)
	if contact != null:
		Physics.resolve(ship, obstacle, contact, 0.16)


func _fire_hostile(hostile: EnemyShip, hostile_to_player := true) -> void:
	var profile := hostile.weapon
	if profile == null or profile.projectile == null:
		return
	if not hostile.deck.power.can_spend(profile.energy_cost):
		return
	var spread := (1.0 - hostile.deck.hull.condition(hostile.deck.weapons_tile)) * profile.damaged_spread_degrees
	var mounts := profile.mounts
	if mounts.is_empty():
		var nose := hostile.body.model.muzzle
		nose.y = -profile.muzzle_offset
		mounts = PackedVector2Array([nose])
	for mount in mounts:
		var angle := hostile.heading + deg_to_rad(randf_range(-spread, spread))
		if not _launch_shot(profile, hostile.body, mount, angle, hostile_to_player, hostile.combat_target):
			return
	hostile.deck.power.spend(profile.energy_cost)
	hostile.weapons_cooldown = profile.cooldown
	hostile.flash_remaining = FLASH_SECONDS
	weapon_fired.emit(profile.kind)


func _resolve_fleet_contacts(delta: float) -> bool:
	var changed_contact := false
	var before := velocity
	for index in allies.size():
		var ally := allies[index]
		if ally.disabled():
			continue
		changed_contact = _resolve_ship_contact(body, deck, ally, false) or changed_contact
		if has_station():
			_resolve_wreck_contact(ally.body, station_body)
		for hostile in enemies:
			if not hostile.disabled():
				changed_contact = _resolve_ship_contact(ally.body, ally.deck, hostile) or changed_contact
		for other in range(index + 1, allies.size()):
			if not allies[other].disabled():
				changed_contact = _resolve_ship_contact(ally.body, ally.deck, allies[other], false) or changed_contact
	if delta > 0.0:
		acceleration += (velocity - before) / delta
	return changed_contact


func _resolve_enemy_contact(hostile: EnemyShip, delta: float) -> void:
	var before := velocity
	if _resolve_ship_contact(body, deck, hostile) and delta > 0.0:
		acceleration += (velocity - before) / delta


func _resolve_ship_contact(ship: Physics.Body, interior: DeckSimulation, other: EnemyShip, allow_ram := true) -> bool:
	var hit := Physics.contact(ship, other.body)
	if hit == null:
		return false
	var ram := allow_ram and other.can_ram()
	Physics.resolve(ship, other.body, hit, 0.72 if ram else 0.22)
	if ram and hit.closing_speed >= 12.0:
		var side := (hit.point - ship.position).rotated(-ship.heading - PI * 0.5)
		interior.apply_hit(other.ram_damage, 0.87, 16.0, side)
		other.on_ram(hit.point)
		if ship == body:
			notice = "Удар бура · проверьте отсеки"
	else:
		_collision_damage(interior, ship, hit)
		_collision_damage(other.deck, other.body, hit)
	return true


func _collision_damage(interior: DeckSimulation, ship: Physics.Body, contact: Physics.Contact) -> void:
	if contact.closing_speed < 18.0:
		return
	var damage := clampf(contact.closing_speed * 0.12, 3.0, 16.0)
	interior.apply_hit(damage, 0.16, damage * 0.25,
		(contact.point - ship.position).rotated(-ship.heading - PI * 0.5))


func _belt_seed() -> int:
	return current_system if galaxy == null else hash([galaxy.seed_text, current_system])


func _advance_asteroids(delta := 0.0) -> bool:
	if in_arena or docked or docking_time > 0.0:
		return false
	_asteroid_time += delta
	var offset := ship_position - station_position()
	var outer := offset.length() >= Belt.INNER_LIMIT - 850.0
	if not outer and galaxy_hazard() != Galaxy.Hazard.ASTEROIDS:
		return false
	var chunk := Vector2i((offset / Belt.CHUNK).floor())
	if outer and chunk != _asteroid_chunk:
		_asteroid_chunk = chunk
		if not _destroyed_asteroids.has(current_system):
			_destroyed_asteroids[current_system] = {}
		deep_asteroids = Belt.deep_field(station_position(), _belt_seed(), chunk, _destroyed_asteroids[current_system])
	if galaxy != null and not _destroyed_asteroids.has(current_system):
		_destroyed_asteroids[current_system] = {}
	var hit := false
	for field: Array in [asteroids, deep_asteroids]:
		for index in range(field.size() - 1, -1, -1):
			var rock: Belt.Rock = field[index]
			rock.advance(_asteroid_time)
			if ship_position.distance_squared_to(rock.position) > (rock.radius + 29.0) ** 2:
				continue
			field.remove_at(index)
			if galaxy != null or rock.id.z >= Belt.COUNT:
				_destroyed_asteroids[current_system][rock.id] = true
			_hit_asteroid(rock)
			hit = true
	return hit


func _hit_asteroid(rock: Belt.Rock) -> void:
	var direction := rock.position.direction_to(ship_position)
	if direction.is_zero_approx():
		direction = -Vector2.from_angle(heading)
	var impact_speed := maxf(0.0, -velocity.dot(direction))
	deck.apply_hit(clampf(14.0 + impact_speed * 0.19, 15.0, 48.0), 0.48, 8.0,
		(-direction).rotated(-heading - PI * 0.5))
	velocity += direction * impact_speed * 0.65
	var burst := Wreck.new()
	burst.position = rock.position
	burst.size = rock.radius * 1.25
	burst.broken_hull = true
	burst.vanishes = true
	wrecks.append(burst)


func start_galaxy(world: Galaxy, saved := {}) -> void:
	galaxy = null
	adventure = null
	reset()
	galaxy = world
	current_system = int(saved.get("system", 0))
	fuel = fuel_capacity()
	if not saved.is_empty():
		_destroyed_asteroids = saved.removed_rocks.duplicate(true)
	_spawn_ship()
	_apply_ship_refits(galaxy.refits)
	weapon = TEST_WEAPONS[clampi(galaxy.fitted_weapon, 0, TEST_WEAPONS.size() - 1)]
	if saved.is_empty():
		_moor_at_checkpoint()
		notice = "Вольный маяк. Откройте карту, чтобы проложить маршрут."
		if save_galaxy(true) != OK:
			notice += " Ошибка автосохранения."
	else:
		_restore_galaxy_ship(saved)
		_deploy_allies(true)
		deck.freight_count = ceili(float(galaxy.economy.cargo_used()) / 4.0) + (0 if galaxy.delivery.is_empty() else 1)
		notice = "Партия загружена."
	_enter_traffic()
	_enter_contract_area()
	changed.emit()


func galaxy_save_blocker() -> String:
	if jump_target >= 0 or not jump_route.is_empty():
		return "Сохранение недоступно во время прыжка."
	if not battle_result.is_empty() or not enemies.is_empty() or not drones.is_empty() or _boarded() \
			or (station_defense != null and station_defense.alerted):
		return "Сохранение недоступно во время боя."
	return ""


func save_galaxy(automatic := false) -> Error:
	if not galaxy_save_blocker().is_empty():
		return ERR_BUSY
	_store_station_defense()
	_store_allies()
	_store_traffic()
	return galaxy.write_slot({
		"system": current_system, "fuel": fuel, "position": ship_position, "velocity": velocity,
		"heading": heading, "spin": angular_velocity, "station_heading": station_body.heading,
		"docked": docked, "docking": Vector4(docking_time, dock_angle, _dock_start_bearing, _dock_start_radius),
		"dock_heading": _dock_start_heading, "jump_target": jump_target, "jump_remaining": jump_remaining,
		"route": jump_route, "transit": transit_remaining, "transit_duration": transit_duration,
		"computer": computer.levels, "deck": deck.flight_checkpoint(), "asteroid_time": _asteroid_time,
		"removed_rocks": _destroyed_asteroids, "cooldown": weapon_cooldown,
		"beacon": beacon_remaining, "ambush": beacon_ambush, "radiation": _radiation_time, "wrecks": _galaxy_wreck_checkpoint(),
		"shield": [body.shield.charge, body.shield.delay, body.shield.emp_time, body.shield.collapsed, body.shield.online],
	}, automatic)


func _restore_galaxy_ship(saved: Dictionary) -> void:
	fuel = saved.fuel
	ship_position = saved.position
	velocity = saved.velocity
	heading = saved.heading
	angular_velocity = saved.spin
	station_body.heading = saved.station_heading
	docked = saved.docked
	docking_time = saved.docking.x
	dock_angle = saved.docking.y
	_dock_start_bearing = saved.docking.z
	_dock_start_radius = saved.docking.w
	_dock_start_heading = saved.dock_heading
	body.fixed = docked or docking_time > 0.0
	jump_target = saved.jump_target
	jump_remaining = saved.jump_remaining
	jump_route = saved.route
	transit_remaining = saved.transit
	transit_duration = saved.transit_duration
	computer.restore(saved.computer)
	deck.restore_flight(saved.deck)
	_asteroid_time = saved.asteroid_time
	beacon_remaining = saved.get("beacon", 0.0)
	beacon_ambush = saved.get("ambush", false)
	_radiation_time = saved.get("radiation", 0.0)
	for sector in saved.get("wrecks", {}):
		var restored: Array[Wreck] = []
		for state: Dictionary in saved.wrecks[sector]:
			var wreck := Wreck.new()
			wreck.collider = Physics.Body.new()
			wreck.collider.model = load(state.model)
			wreck.collider.position = state.position
			wreck.collider.velocity = state.velocity
			wreck.collider.heading = state.heading
			wreck.collider.spin = state.spin
			wreck.position = wreck.collider.model.world_point(Vector2.ZERO, state.position, state.heading)
			wreck.velocity = state.velocity
			wreck.rotation = state.heading + PI * 0.5
			wreck.spin = state.spin
			wreck.size = state.size
			var texture_path: String = state.texture
			wreck.broken_hull = state.broken
			if not wreck.broken_hull and OLD_DERELICT_TEXTURES.has(texture_path.get_file()):
				texture_path = texture_path.get_base_dir().path_join(OLD_DERELICT_TEXTURES[texture_path.get_file()])
			wreck.texture = load(texture_path)
			wreck.age = state.age
			restored.append(wreck)
		_wrecks_by_system[sector] = restored
	wrecks.assign(_wrecks_by_system.get(current_system, []))
	weapon_cooldown = saved.cooldown
	body.shield.charge = saved.shield[0]
	body.shield.delay = saved.shield[1]
	body.shield.emp_time = saved.shield[2]
	body.shield.collapsed = saved.shield[3]
	body.shield.online = saved.shield[4]


func _galaxy_wreck_checkpoint() -> Dictionary:
	var sectors := _wrecks_by_system.duplicate()
	sectors[current_system] = wrecks
	var saved := {}
	for sector in sectors:
		var entries := []
		for wreck: Wreck in sectors[sector]:
			if wreck.collider == null or wreck.texture == null:
				continue
			var collider := wreck.collider
			entries.append({"model": collider.model.resource_path, "texture": wreck.texture.resource_path,
				"position": collider.position, "velocity": collider.velocity, "heading": collider.heading,
				"spin": collider.spin, "size": wreck.size, "age": wreck.age, "broken": wreck.broken_hull})
		if not entries.is_empty():
			saved[sector] = entries
	return saved


func station_access() -> bool:
	return galaxy != null and docked and has_station() and battle_result.is_empty() \
		and galaxy.standing(system_data(current_system).owner) >= Galaxy.Standing.NEUTRAL


func station_quote(service: Galaxy.Service) -> Vector3i:
	var owner: int = system_data(current_system).owner
	var damage := 0.0
	match service:
		Galaxy.Service.FUEL:
			damage = (fuel_capacity() - fuel) * 10.0
		Galaxy.Service.REPAIR:
			damage = DeckSimulation.Hull.HULL_MAX - deck.hull.integrity + (1.0 - deck.engine_health) * 100.0
			for room in deck.hull.rooms:
				damage += DeckSimulation.Hull.ROOM_MAX - room.integrity
			for breach: float in deck.hull.breaches.values():
				damage += breach * 10.0
		Galaxy.Service.MEDICINE:
			for member in deck.crew:
				if member.health > 0.0:
					damage += member.max_health - member.health
	var desired := ceili(damage / 10.0)
	var unit := galaxy.unit_price(owner, service)
	var affordable := desired if unit == 0 else mini(desired, floori(float(galaxy.credits) / unit))
	return Vector3i(desired, affordable, unit)


func buy_station_service(service: Galaxy.Service) -> bool:
	if not station_access():
		return false
	var quote := station_quote(service)
	if quote.y <= 0:
		return false
	galaxy.credits -= quote.y * quote.z
	var budget := quote.y * 10.0
	match service:
		Galaxy.Service.FUEL:
			fuel += quote.y
		Galaxy.Service.REPAIR:
			var hull_repair := minf(budget, DeckSimulation.Hull.HULL_MAX - deck.hull.integrity)
			deck.hull.integrity += hull_repair
			budget -= hull_repair
			var engine_repair := minf(budget, (1.0 - deck.engine_health) * 100.0)
			deck.engine_health = minf(1.0, deck.engine_health + engine_repair / 100.0)
			budget -= engine_repair
			for tile in deck.hull.breaches.keys():
				var repair := minf(budget, deck.hull.breaches[tile] * 10.0)
				if repair > 0.0:
					deck.hull.seal(tile, repair / 10.0)
				budget -= repair
			for room in deck.hull.rooms:
				var repair := minf(budget, DeckSimulation.Hull.ROOM_MAX - room.integrity)
				room.integrity += repair
				budget -= repair
		Galaxy.Service.MEDICINE:
			for member in deck.crew:
				if member.health > 0.0:
					var treatment := minf(budget, member.max_health - member.health)
					member.health += treatment
					budget -= treatment
	notice = "Услуга выполнена."
	if save_galaxy(true) != OK:
		notice += " Ошибка автосохранения."
	changed.emit()
	return true


func station_contracts() -> Array[Dictionary]:
	var offers: Array[Dictionary] = []
	if not station_access():
		return offers
	for kind in Galaxy.CONTRACT_TITLES.size():
		var active: Dictionary = galaxy.delivery if kind == Galaxy.Contract.DELIVERY else galaxy.contracts.get(kind, {})
		var ready: bool = can_turn_in_delivery() if kind == Galaxy.Contract.DELIVERY else (
			active.get("ready", false) and active.source == current_system)
		if not active.is_empty() and not ready:
			continue
		var job: Dictionary = active.duplicate() if ready else galaxy.contract_offer(current_system, kind)
		if not job.is_empty():
			job.kind = kind
			job.ready = ready
			offers.append(job)
	return offers


func journal_contracts() -> Array[Dictionary]:
	var jobs: Array[Dictionary] = []
	if galaxy == null:
		return jobs
	jobs.append_array(galaxy.contract_history.values())
	for kind in Galaxy.CONTRACT_TITLES.size():
		var active: Dictionary = galaxy.delivery if kind == Galaxy.Contract.DELIVERY else galaxy.contracts.get(kind, {})
		if not active.is_empty():
			var job := active.duplicate()
			job.kind = kind
			job.result = "Готово к сдаче" if job.get("ready", false) or kind == Galaxy.Contract.DELIVERY and current_system == job.target else "В работе"
			jobs.append(job)
		for sector in galaxy.visited:
			if system_data(sector).station.is_empty() or galaxy.station_destroyed(sector) or sector == active.get("source", -1):
				continue
			var job := galaxy.contract_offer(sector, kind)
			if not job.is_empty():
				job.kind = kind
				var can_accept := active.is_empty() and galaxy.standing(system_data(sector).owner) >= Galaxy.Standing.NEUTRAL
				job.result = "Доступно" if can_accept else "Ожидает"
				jobs.append(job)
	return jobs


func interact_with_contract(kind: int) -> void:
	for job in station_contracts():
		if job.kind != kind:
			continue
		if kind == Galaxy.Contract.DELIVERY:
			if job.ready:
				turn_in_galaxy_delivery()
			else:
				accept_galaxy_delivery()
			return
		if job.ready:
			galaxy.credits += job.reward
			galaxy.change_standing(job.owner, 6)
			galaxy.close_contract(kind, job, "Сдано")
			galaxy.contracts.erase(kind)
			notice = "Задание сдано. Выплачено %d \uE000" % job.reward
		else:
			job.accepted_day = galaxy.day
			galaxy.contracts[kind] = job
			notice = "Задание принято: %s." % Galaxy.CONTRACT_TITLES[kind]
		_save_galaxy_purchase()
		return


func _local_contract(kind: int) -> Dictionary:
	var job: Dictionary = galaxy.contracts.get(kind, {})
	return job if job.get("target", -1) == current_system and not job.get("ready", false) else {}


func _complete_contract(job: Dictionary) -> void:
	job.ready = true
	notice = "Задание выполнено. Вернитесь на станцию «%s»." % system_data(job.source).station


func _enter_contract_area() -> void:
	var hunt := _local_contract(Galaxy.Contract.HUNT)
	if not hunt.is_empty():
		_spawn_galaxy_pirates(hunt.remaining, ship_position, true)


func accept_galaxy_delivery() -> bool:
	if not station_access() or not galaxy.delivery.is_empty():
		return false
	var offer := galaxy.delivery_offer(current_system)
	if offer.is_empty():
		return false
	galaxy.delivery = offer
	deck.freight_count = ceili(float(galaxy.economy.cargo_used()) / 4.0) + 1
	notice = "Груз принят для доставки."
	if save_galaxy(true) != OK:
		notice += " Ошибка автосохранения."
	changed.emit()
	return true


func can_turn_in_delivery() -> bool:
	return station_access() and not galaxy.delivery.is_empty() and galaxy.delivery.target == current_system


func turn_in_galaxy_delivery() -> bool:
	if not can_turn_in_delivery():
		return false
	var reward := galaxy.finish_delivery(current_system)
	notice = "Груз принят. Выплачено %d \uE000" % reward
	_save_galaxy_purchase()
	return true


func cancel_galaxy_delivery() -> void:
	if galaxy == null or galaxy.delivery.is_empty() or not galaxy_save_blocker().is_empty():
		return
	galaxy.close_contract(Galaxy.Contract.DELIVERY, galaxy.delivery, "Отменено")
	galaxy.delivery.clear()
	notice = "Договор доставки отменён."
	deck.freight_count = ceili(float(galaxy.economy.cargo_used()) / 4.0)
	if docked:
		_save_galaxy_purchase()
	else:
		changed.emit()


func hire_galaxy_recruit(id: int) -> void:
	if not station_access():
		return
	for candidate in galaxy.recruits(current_system, DeckSimulation.SPECIALTIES.size()):
		if candidate.id != id or candidate.price > galaxy.credits:
			continue
		if not deck.hire_member(candidate.name, candidate.role, candidate.rank):
			return
		var recruited: Array = galaxy.crew_hires.get(current_system, [])
		recruited.append(id)
		galaxy.crew_hires[current_system] = recruited
		galaxy.credits -= candidate.price
		_save_galaxy_purchase()
		return


func buy_galaxy_refit(key: String) -> void:
	if not station_access():
		return
	var current: int = galaxy.refits.get(key, 0)
	var stock: int = galaxy.module_stock(current_system).get(key, 0)
	var price := (current + 1) * 90
	if stock <= current or galaxy.credits < price:
		return
	galaxy.credits -= price
	galaxy.refits[key] = current + 1
	_apply_ship_refits(galaxy.refits, false)
	_save_galaxy_purchase()


func fit_galaxy_weapon(index: int) -> void:
	if not station_access() or index < 0 or index >= TEST_WEAPONS.size():
		return
	if index not in galaxy.weapon_stock:
		var price: int = maxi(85, Adventure.WEAPON_PRICES[index])
		if index not in galaxy.weapons_for_sale(current_system) or galaxy.credits < price:
			return
		galaxy.credits -= price
		galaxy.weapon_stock.append(index)
	galaxy.fitted_weapon = index
	galaxy.fitted_relic = -1
	weapon = TEST_WEAPONS[index]
	_save_galaxy_purchase()


func trade_galaxy_good(kind: int, buying: bool) -> void:
	if not station_access():
		return
	var cost := galaxy.economy.trade_good(current_system, kind, buying, galaxy.credits)
	if cost != 0:
		galaxy.credits += cost
		_save_galaxy_purchase()


func has_galaxy_exchange() -> bool:
	return galaxy != null and (station_access() or computer.enabled("broker"))


func trade_galaxy_share(index: int, buying: bool) -> void:
	if not has_galaxy_exchange() or not galaxy_save_blocker().is_empty():
		return
	var cost := galaxy.economy.trade_share(index, buying, galaxy.credits)
	if cost != 0:
		galaxy.credits += cost
		_save_galaxy_purchase()


func fit_relic(index: int) -> void:
	if not station_access() or not galaxy.expeditions.restored or index < 0 or index >= Relics.TITLES.size():
		return
	galaxy.fitted_relic = index
	_save_galaxy_purchase()


func _save_galaxy_purchase() -> void:
	deck.freight_count = ceili(float(galaxy.economy.cargo_used()) / 4.0) + (0 if galaxy.delivery.is_empty() else 1)
	if save_galaxy(true) != OK:
		notice = "Ошибка автосохранения."
	changed.emit()


func expedition_position() -> Vector2:
	return station_position() + Vector2(-175.0, -238.0)


func expedition_contact() -> int:
	if galaxy == null or docked or docking_time > 0.0 or not battle_result.is_empty() 			or not enemies.is_empty() or not drones.is_empty():
		return -1
	var site := galaxy.expeditions.sites.find(current_system)
	if site < 0 or ship_position.distance_to(expedition_position()) > 135.0 or velocity.length() > Adventure.PICKUP_SPEED:
		return -1
	return site


func expedition_choice_blocker(site: int, choice: int) -> String:
	if galaxy == null or site < 0 or site != expedition_contact():
		return "Сблизьтесь с объектом и сбросьте скорость."
	var story := galaxy.expeditions
	var choices: Array = story.definition(site).get("choices", [])
	if choice < 0 or choice >= choices.size():
		return "Выберите действие."
	var option: Dictionary = choices[choice]
	if not story.choice_available(site, option):
		return "Действие недоступно."
	var requirements: Dictionary = option.get("requires", {})
	var specialist: String = requirements.get("specialist", "")
	if not specialist.is_empty() and not _has_galaxy_specialist(specialist):
		return "Нужен специалист: %s." % specialist
	if deck.engine_health < float(requirements.get("engine_min", 0.0)):
		return "Исправность двигателя должна быть не ниже %d%%." % (float(requirements.engine_min) * 100.0)
	var computer_module: String = requirements.get("computer", "")
	if not computer_module.is_empty() and not computer.enabled(computer_module):
		return "Активируйте модуль «%s»." % Computer.MODULES[computer_module].title
	for proof: String in requirements.get("research", []):
		if not story.research.has(proof):
			return "Не хватает данных исследования."
	for prerequisite: String in requirements.get("completed", []):
		if not story.completed(prerequisite):
			return "Сначала завершите «%s»." % story.title(story.index_of(prerequisite))
	if story.consultants.size() < int(requirements.get("consultations", 0)):
		return "Нужны дополнительные консультации учёных."
	return ""


func _has_galaxy_specialist(role: String) -> bool:
	return deck.crew.any(func(member: DeckSimulation.CrewMember) -> bool:
		return member.health > 0.0 and member.role == role)


func resolve_expedition(site: int, choice: int) -> void:
	if not expedition_choice_blocker(site, choice).is_empty():
		return
	var story := galaxy.expeditions
	var option: Dictionary = story.definition(site).choices[choice]
	story.results[site] = choice
	var effects: Dictionary = option.get("effects", {})
	var flag: String = effects.get("flag", "")
	if not flag.is_empty():
		story.flags[flag] = true
	var finding: Dictionary = effects.get("research", {})
	if not finding.is_empty():
		story.research[finding.id] = finding.title
	galaxy.credits += int(effects.get("credits", 0))
	fuel = mini(fuel_capacity(), fuel + int(effects.get("fuel", 0)))
	if effects.get("archive_news", false):
		galaxy.economy.publish_archive(galaxy.day)
	if effects.get("crew_echo", false):
		for member in deck.crew:
			if member.health > 0.0 and not member.echo_touched:
				member.echo_touched = true
				member.color = member.color.lerp(Color("#b696eb"), 0.55)
				member.health = minf(member.health, member.max_health)
				break
	notice = option.outcome
	_spawn_galaxy_pirates(int(effects.get("pirates", 0)), expedition_position())
	changed.emit()


func can_consult_scientist() -> bool:
	return station_access() and galaxy.expeditions.results.has(Galaxy.Expeditions.Site.DEVICE) 		and current_system in galaxy.expeditions.labs and current_system not in galaxy.expeditions.consultants


func consult_scientist() -> void:
	if not can_consult_scientist():
		return
	galaxy.expeditions.consultants.append(current_system)
	notice = "Получена консультация по восстановлению прибора."
	_save_galaxy_purchase()


func can_survey(destination: int) -> bool:
	return galaxy != null and galaxy.valid_system(destination) and computer.enabled("survey") \
		and (destination == current_system or route_cost(destination) > 0)


func survey_system(destination: int) -> void:
	if not can_survey(destination):
		return
	galaxy.expeditions.discover(destination)
	var star := system_data(destination)
	var hostile_signals := 0
	var friendly_signals := 0
	if destination == current_system:
		for hostile in enemies:
			if not hostile.disabled():
				hostile_signals += 1
		for drone in drones:
			if not drone.disabled():
				hostile_signals += 1
		for ally in allies:
			if not ally.disabled():
				friendly_signals += 1
		if is_instance_valid(merchant) and not merchant.disabled():
			friendly_signals += 1
	else:
		var traffic := galaxy.traffic.forecast(star, destination, galaxy.day, galaxy.seed_text, galaxy.economy.shipments)
		if traffic.get("fate", "") == "en_route":
			friendly_signals += 1
			if traffic.get("attacked", false) and not traffic.get("paid", false):
				hostile_signals += 2
		var hunt: Dictionary = galaxy.contracts.get(Galaxy.Contract.HUNT, {})
		if hunt.get("target", -1) == destination and not hunt.get("ready", false):
			hostile_signals += int(hunt.remaining)
	var site := galaxy.expeditions.sites.find(destination)
	var unknown_signals := 1 if site >= 0 and not galaxy.expeditions.results.has(site) else 0
	var station: String = star.station
	if galaxy.station_destroyed(destination):
		station = ""
	galaxy.surveys[destination] = {"day": galaxy.day, "elapsed": galaxy.elapsed,
		"hostile": hostile_signals, "friendly": friendly_signals, "unknown": unknown_signals, "station": station}
	var survey: Dictionary = galaxy.contracts.get(Galaxy.Contract.SURVEY, {})
	if survey.get("target", -1) == destination and not survey.get("ready", false):
		_complete_contract(survey)
	changed.emit()


func _port_protects(point: Vector2) -> bool:
	return has_station() and point.distance_squared_to(station_position()) < PORT_SECURITY_RADIUS ** 2


func _resolve_merchant_collisions() -> bool:
	if not is_instance_valid(merchant) or merchant.disabled():
		return false
	var hit := Physics.contact(body, merchant.body)
	if hit != null:
		Physics.resolve(body, merchant.body, hit, 0.20)
		_collision_damage(deck, body, hit)
		_collision_damage(merchant.deck, merchant.body, hit)
	if has_station():
		_resolve_wreck_contact(station_body, merchant.body)
	for hostile in enemies:
		_resolve_wreck_contact(hostile.body, merchant.body)
	for ally in allies:
		_resolve_wreck_contact(ally.body, merchant.body)
	return hit != null


func _clear_traffic() -> void:
	if is_instance_valid(merchant):
		merchant.queue_free()
	merchant = null
	merchant_state = {}


func _enter_traffic() -> void:
	if galaxy.station_destroyed(current_system):
		return
	merchant_state = galaxy.traffic.forecast(system_data(current_system), current_system, galaxy.day,
		galaxy.seed_text, galaxy.economy.shipments)
	var escort := _local_contract(Galaxy.Contract.ESCORT)
	if not escort.is_empty():
		var transport_key: String = escort.get("transport", "")
		if not transport_key.is_empty() and galaxy.traffic.visits.has(transport_key):
			merchant_state = galaxy.traffic.visits[transport_key].duplicate(true)
		if merchant_state.is_empty() or merchant_state.fate != "en_route":
			merchant_state = {"key": "escort:%d:%d:%d" % [escort.source, escort.target, escort.accepted_day],
				"good": 0, "stock": 0, "shipment": {}, "ambush": true, "fate": "en_route", "paid": false}
		escort.transport = merchant_state.key
	if merchant_state.is_empty() or merchant_state.fate != "en_route":
		return
	if not escort.is_empty() and not merchant_state.get("attacked", false):
		merchant_state.ambush = true
	var center := station_position()
	var origin := center + Vector2(-275.0, -110.0) if not escort.is_empty() else center + Vector2(-575.0, -335.0)
	merchant_goal = center + Vector2(2140.0, -335.0)
	var shipment: Dictionary = merchant_state.shipment
	var route: PackedInt32Array = shipment.get("route", PackedInt32Array())
	if route.size() >= 2:
		var leg := route.find(current_system)
		var incoming := _trade_bearing(route[leg - 1]) if leg > 0 else Vector2.ZERO
		var outgoing := _trade_bearing(route[leg + 1]) if leg + 1 < route.size() else Vector2.ZERO
		if leg == 0:
			origin = center + outgoing * 340.0 + outgoing.orthogonal() * 315.0
		else:
			origin = center + incoming * 1840.0 + incoming.orthogonal() * 300.0
		if leg == route.size() - 1:
			merchant_goal = center + incoming * 300.0 + incoming.orthogonal() * 260.0
		else:
			merchant_goal = center + outgoing * 2180.0 + outgoing.orthogonal() * 330.0
	merchant = _spawn_enemy(merchant_state.get("position", origin), Opponent.FIGHTER)
	merchant.call_sign = "Торговый транспорт"
	merchant.sprite = MERCHANT_SPRITE
	merchant.sprite_size = 80.0
	merchant.model = MERCHANT_MODEL
	merchant.body.model = MERCHANT_MODEL
	merchant.belt_center = station_position()
	merchant.hull_wreck = MERCHANT_WRECK
	merchant.heading = merchant_state.get("heading", origin.angle_to_point(merchant_goal))
	merchant.velocity = merchant_state.get("velocity", Vector2.from_angle(merchant.heading) * 55.0)
	if merchant_state.has("deck"):
		merchant.deck.restore_flight(merchant_state.deck)
	if not escort.is_empty() and merchant_state.get("attacked", false) and not merchant_state.paid:
		_spawn_galaxy_pirates(2, merchant.position)


func _trade_bearing(neighbor: int) -> Vector2:
	var here: Vector2 = system_data(current_system).map
	var there: Vector2 = system_data(neighbor).map
	return here.direction_to(there)


func _store_traffic() -> void:
	if is_instance_valid(merchant):
		merchant_state.position = merchant.position
		merchant_state.heading = merchant.heading
		merchant_state.velocity = merchant.velocity
		merchant_state.deck = merchant.deck.flight_checkpoint()
	if galaxy != null:
		galaxy.traffic.record(merchant_state)


func _advance_traffic(delta: float) -> void:
	if not is_instance_valid(merchant):
		return
	var escort := _local_contract(Galaxy.Contract.ESCORT)
	if merchant.disabled():
		if not escort.is_empty():
			galaxy.close_contract(Galaxy.Contract.ESCORT, escort, "Провалено")
			galaxy.contracts.erase(Galaxy.Contract.ESCORT)
		_add_wreck(merchant)
		galaxy.economy.lose_shipment(merchant_state.shipment, galaxy.day)
		merchant_state.fate = "lost"
		notice = "Торговый транспорт потерян."
		if not escort.is_empty():
			notice += " Сопровождение провалено."
		if str(merchant_state.key).begins_with("escort:"):
			galaxy.traffic.visits.erase(merchant_state.key)
		else:
			galaxy.traffic.record(merchant_state)
		_clear_traffic()
		return
	if not docked and jump_target < 0 and jump_route.is_empty():
		merchant_state.approach_time = float(merchant_state.get("approach_time", 0.0)) + delta
	if merchant_state.ambush and merchant_state.get("approach_time", 0.0) >= 4.0 \
			and not docked and jump_target < 0 and not _port_protects(merchant.position) \
			and ship_position.distance_to(merchant.position) < 595.0:
		merchant_state.ambush = false
		merchant_state.attacked = true
		_spawn_galaxy_pirates(2, merchant.position)
		notice = "Пираты атакуют торговый транспорт."
	if merchant_state.get("attacked", false) and not merchant_state.paid and not enemies.any(
			func(enemy: EnemyShip) -> bool: return enemy.pirate and not enemy.contract_pirate):
		merchant_state.paid = true
		if escort.is_empty():
			galaxy.credits += 90
			galaxy.change_standing(system_data(current_system).owner, 9)
			notice = "Торговый транспорт спасён. Выплачено 90 \uE000"
		else:
			notice = "Пираты отбиты. Сопроводите транспорт до точки назначения."
	var under_attack: bool = merchant_state.get("attacked", false) and not merchant_state.paid
	var alongside := merchant_contact()
	var waiting_for_escort := not escort.is_empty() and merchant.position.distance_to(ship_position) > 720.0
	var goal := merchant_goal
	if under_attack:
		goal = merchant.position + (merchant_goal - merchant.position).limit_length(105.0)
	elif alongside or waiting_for_escort:
		goal = merchant.position
	merchant.obstacles = _wreck_colliders()
	if has_station():
		merchant.obstacles.append(station_body)
	merchant.advance(delta, goal, Vector2.ZERO, true)
	if not alongside and not waiting_for_escort and (not under_attack or _port_protects(merchant.position)) \
			and merchant.position.distance_to(merchant_goal) < 75.0:
		if galaxy.economy.deliver_shipment(merchant_state.shipment, current_system):
			notice = "Торговый транспорт разгрузился. Поставка поступила на рынок."
			merchant_state.fate = "delivered"
		else:
			merchant_state.fate = "departed"
		if not escort.is_empty():
			_complete_contract(escort)
		galaxy.traffic.record(merchant_state)
		_clear_traffic()


func _spawn_galaxy_pirates(count: int, center: Vector2, bounty := false) -> void:
	var away := station_position().angle_to_point(center) if has_station() else 0.0
	for index in count:
		var offset := Vector2(460.0 + index * 75.0, -225.0 + index * 255.0).rotated(away)
		var pirate := _spawn_enemy(center + offset, Opponent.FIGHTER if index % 2 == 0 else Opponent.MISSILE_FIGHTER)
		pirate.call_sign = "Пират" if index == 0 else "Пиратский ракетчик"
		pirate.pirate = true
		pirate.contract_pirate = bounty
		pirate.sprite = PIRATE_SPRITE
		enemies.append(pirate)


func merchant_contact() -> bool:
	return is_instance_valid(merchant) and not merchant.disabled() and not docked and docking_time <= 0.0 \
		and jump_target < 0 and enemies.is_empty() and drones.is_empty() \
		and ship_position.distance_to(merchant.position) < 170.0 \
		and (velocity - merchant.velocity).length() < 90.0


func merchant_price() -> int:
	return Galaxy.Economy.BASE_PRICES[merchant_state.good] + 2


func trade_merchant(buying: bool) -> void:
	if not merchant_contact():
		return
	var price := merchant_price()
	var good: int = merchant_state.good
	var economy := galaxy.economy
	if buying and merchant_state.stock > 0 and economy.cargo_used() < Galaxy.Economy.CARGO_LIMIT and galaxy.credits >= price:
		galaxy.credits -= price
		economy.cargo[good] += 1
		merchant_state.stock -= 1
		economy.adjust_manifest(merchant_state.shipment, -1, price)
	elif not buying and economy.cargo[good] > 0:
		galaxy.credits += price - 4
		economy.cargo[good] -= 1
		merchant_state.stock += 1
		economy.adjust_manifest(merchant_state.shipment, 1, 4 - price)
	else:
		return
	deck.freight_count = ceili(float(economy.cargo_used()) / 4.0) + (0 if galaxy.delivery.is_empty() else 1)
	_store_traffic()
	changed.emit()


func beacon_available() -> bool:
	return galaxy != null and not has_station() and fuel < 4 and enemies.is_empty() and drones.is_empty()


func _advance_beacon(delta: float) -> void:
	if beacon_remaining <= 0.0:
		return
	beacon_remaining = move_toward(beacon_remaining, 0.0, delta)
	if beacon_remaining > 0.0:
		return
	if beacon_ambush:
		beacon_ambush = false
		_spawn_galaxy_pirates(1, ship_position)
		notice = "На аварийный сигнал вышел пират. После боя можно вызвать помощь снова."
		return
	var rescued := not galaxy.visited.has(current_system) or galaxy.beacon_calls % 3 == 0
	fuel = maxi(fuel, 8)
	notice = ("Неизвестный корабль передал топливо и исчез." if rescued
		else "Спасательная служба передала аварийный запас топлива.")


func start_adventure(continue_saved: bool) -> void:
	var saved := Adventure.new()
	saved.save_path = adventure_save_path
	var restored := continue_saved and saved.load_checkpoint(SYSTEMS.size())
	adventure = null
	reset()
	adventure = saved
	current_system = adventure.saved_system
	fuel = fuel_capacity()
	_spawn_ship()
	_enter_adventure_sector()
	_apply_adventure_upgrades()
	weapon = TEST_WEAPONS[adventure.slots[adventure.equipped]]
	_sync_freight()
	computer = Computer.new()
	computer.outage = deck.computer_interrupted
	if restored:
		computer.restore(adventure.computer_settings)
		if adventure.roster.is_empty():
			for index in adventure.crew_health.size():
				if adventure.crew_health[index] <= 0.0:
					deck._hurt_crew(deck.crew[index], 100.0)
		else:
			deck.restore_roster(adventure.roster)
	_moor_at_checkpoint()
	notice = "Загружено сохранение на станции." if restored else "Откройте верфь, чтобы взять первый контракт."
	if not continue_saved:
		_save_adventure()
	changed.emit()


func _moor_at_checkpoint() -> void:
	var approach := station_position().direction_to(ship_position)
	dock_angle = snappedf(approach.angle(), PI * 0.5)
	_dock_start_bearing = dock_angle
	_dock_start_radius = DOCK_RADIUS
	_dock_start_heading = dock_angle + PI
	body.fixed = true
	docked = true
	docking_time = 0.0
	_advance_station(0.0)


func _enter_adventure_sector() -> void:
	var opponents: Array = Adventure.ENCOUNTERS.get(current_system, [])
	for slot: int in adventure.remaining(current_system):
		var relative := Vector2(330.0 + 75.0 * slot, (155.0 if slot % 2 == 0 else -152.0))
		var at := ship_position + relative.rotated(heading)
		var from_station := at - station_position()
		if from_station.length() < DOCK_RANGE + 38.0:
			at = station_position() + from_station.normalized() * (DOCK_RANGE + 38.0)
		var hostile := _spawn_enemy(at, opponents[slot])
		hostile.encounter_slot = slot
		enemies.append(hostile)
	if current_system != Adventure.SCRAP or _wrecks_by_system.has(current_system):
		return
	for offset: Vector2 in [Vector2(-328, 76), Vector2(-315, -68), Vector2(-145, 248), Vector2(-54, -240)]:
		var debris := Wreck.new()
		var obstacle := Physics.Body.new()
		obstacle.model = RESCUE_MODEL
		obstacle.position = station_position() + offset
		obstacle.heading = offset.angle() + 0.78
		debris.collider = obstacle
		debris.position = obstacle.position
		debris.rotation = obstacle.heading + PI * 0.5
		debris.texture = DEBRIS
		debris.size = 72.0
		debris.age = 4.0
		wrecks.append(debris)


func galaxy_hazard() -> Galaxy.Hazard:
	return Galaxy.Hazard.QUIET if galaxy == null else system_data(current_system).get("hazard", Galaxy.Hazard.QUIET)


func gravity_center() -> Vector2:
	return station_position() + Vector2(-870, -410)


func _apply_galaxy_hazards(delta: float) -> void:
	var hazard := galaxy_hazard()
	if hazard not in [Galaxy.Hazard.ION, Galaxy.Hazard.GRAVITY, Galaxy.Hazard.ACTIVE]:
		return
	var ships := enemies.duplicate()
	ships.append_array(allies)
	if is_instance_valid(merchant):
		ships.append(merchant)
	if hazard == Galaxy.Hazard.ION:
		if not docked and distance_to_station() > 300.0:
			deck.power.spend(minf(deck.power.energy, 11.0 * delta))
		for hostile in ships:
			if hostile.position.distance_to(station_position()) > 300.0:
				hostile.deck.power.spend(minf(hostile.deck.power.energy, 11.0 * delta))
	elif hazard == Galaxy.Hazard.GRAVITY:
		if not body.fixed:
			body.velocity += _gravity_force(ship_position) * delta
		for hostile in ships:
			hostile.body.velocity += _gravity_force(hostile.position) * delta
		for drone in drones:
			drone.body.velocity += _gravity_force(drone.body.position) * delta
	elif hazard == Galaxy.Hazard.ACTIVE:
		_radiation_time += delta
		if _radiation_time >= 1.0:
			_radiation_time -= 1.0
			if not docked:
				_apply_radiation(deck, body)
			for hostile in ships:
				_apply_radiation(hostile.deck, hostile.body)
			for drone in drones:
				drone.strike(1.0)


func _gravity_force(at: Vector2) -> Vector2:
	var offset := gravity_center() - at
	var strength := maxf(0.0, 1.0 - offset.length() / 740.0)
	return offset.normalized() * 58.0 * strength


func _apply_radiation(interior: DeckSimulation, ship: Physics.Body) -> void:
	if ship.shield != null and ship.shield.charge > 0.0:
		ship.shield.absorb(4.0)
	interior.apply_hit(1.5, 0.0, 0.0, Vector2.ZERO, DeckSimulation.INVALID_CELL, false)


func _apply_ion_hazards(delta: float) -> void:
	if adventure == null or current_system != Adventure.ION:
		return
	if not docked and _inside_ion(ship_position):
		deck.power.spend(minf(deck.power.energy, 13.0 * delta))
	for hostile in enemies:
		if _inside_ion(hostile.position):
			hostile.deck.power.spend(minf(hostile.deck.power.energy, 13.0 * delta))


func _advance_salvage(delta: float) -> bool:
	if adventure == null:
		return false
	var crates: Array = adventure.containers.get(current_system, [])
	for index in crates.size():
		var crate: Adventure.SalvageCrate = crates[index]
		var cargo := crate.body
		cargo.position += cargo.velocity * delta
		cargo.heading = wrapf(cargo.heading + cargo.spin * delta, -PI, PI)
		_resolve_wreck_contact(body, cargo)
		_resolve_wreck_contact(station_body, cargo)
		for hostile in enemies:
			_resolve_wreck_contact(hostile.body, cargo)
		for wreck in wrecks:
			if wreck.collider != null:
				_resolve_wreck_contact(wreck.collider, cargo)
		for other in range(index):
			_resolve_wreck_contact(crates[other].body, cargo)
	return not crates.is_empty()


func set_computer(module: String, level: int) -> void:
	if not computer.configure(module, level):
		return
	if not scanner_available():
		scan_enemy = false
	if adventure != null and docked:
		_save_adventure()
	changed.emit()


func scanner_available() -> bool:
	return computer.enabled("scanner")


func _automated_efficiency(module: String) -> float:
	return computer.efficiency(module) if deck.power.energy > 0.5 else 0.0


func weapon_efficiency() -> float:
	if not deck.module_online(deck.weapons_tile):
		return 0.0
	return 1.0 if deck.weapons_are_manned() else _automated_efficiency("weapons")


func _shield_efficiency() -> float:
	if deck.shield_tile == deck.INVALID_CELL or not deck.module_online(deck.shield_tile):
		return 0.0
	var operator := deck.operator_at(DeckSimulation.WorkPose.SHIELD)
	if operator != null:
		return 1.28 if operator.specialty == deck.SHIELD_TECH else 1.0
	return _automated_efficiency("shield")


func hire_recruit(id: int) -> bool:
	if adventure == null or not docked or adventure.credits < Adventure.HIRE_COST or not deck.available_berth():
		return false
	for candidate in adventure.candidates(current_system, DeckSimulation.SPECIALTIES.size()):
		if candidate.id != id:
			continue
		if not deck.hire_member(candidate.name, candidate.specialty):
			return false
		if not adventure.recruited.has(current_system):
			adventure.recruited[current_system] = []
		adventure.recruited[current_system].append(id)
		adventure.credits -= Adventure.HIRE_COST
		_save_adventure()
		changed.emit()
		return true
	return false


func _inside_ion(point: Vector2) -> bool:
	for cloud: Vector3 in ION_CLOUDS:
		var center := station_position() + Vector2(cloud.x, cloud.y)
		if point.distance_to(center) < cloud.z:
			return true
	return false


func _arrive_at_adventure_station() -> void:
	fuel = fuel_capacity()
	deck.service_at_station()
	body.shield.reset()
	var completed := adventure.settle(current_system)
	_sync_freight()
	notice = "Контракты сданы. Кредиты и детали зачислены." if not completed.is_empty() else "Станция пополнила топливо и обслужила корабль."
	_save_adventure()


func _save_adventure() -> void:
	var health: Array[float] = []
	for member in deck.crew:
		health.append(member.health)
	adventure.computer_settings = computer.levels.duplicate()
	if adventure.save(current_system, health, deck.crew_checkpoint()) != OK:
		notice += " Сохранение не записано."


func _sync_freight() -> void:
	deck.freight_count = 0
	if adventure != null:
		for index in adventure.accepted:
			if index not in adventure.settled and not Adventure.CONTRACTS[index].battle:
				deck.freight_count += 1


func salvage_contact() -> Adventure.SalvageCrate:
	if adventure == null or docked or not battle_result.is_empty():
		return null
	return adventure.nearest_container(current_system, ship_position)


func station_loot_available() -> bool:
	return station_defense != null and station_defense.disabled() and station_defense.loot > 0 \
		and distance_to_station() <= DOCK_RANGE and velocity.length() <= Adventure.PICKUP_SPEED


func interact() -> void:
	if station_loot_available():
		var reward := station_defense.loot
		station_defense.loot = 0
		galaxy.credits += reward
		notice = "Среди обломков найдено %d \uE000" % reward
		changed.emit()
		return
	if beacon_available():
		if beacon_remaining <= 0.0:
			galaxy.beacon_calls += 1
			beacon_ambush = galaxy.beacon_calls % 2 == 1 and posmod(hash([galaxy.seed_text, current_system, galaxy.beacon_calls]), 4) == 0
			beacon_remaining = 6.0
			notice = "Маяк включён. Ожидайте ответа."
			changed.emit()
		return
	var item := salvage_contact()
	if item == null:
		toggle_docking()
		return
	if velocity.length() > Adventure.PICKUP_SPEED:
		notice = "Сбавьте скорость до 75 ед/с для подбора."
	elif not deck.cargo_controls_online():
		notice = "Взломано управление грузовым отсеком."
	else:
		adventure.collect(current_system, item)
		notice = "Подобрано %d \uE000 и %d дет." % [item.credits, item.parts]
	changed.emit()


func accept_contract(index: int) -> bool:
	if adventure == null or not docked or not adventure.can_accept(index, current_system):
		return false
	adventure.accepted.append(index)
	_sync_freight()
	_save_adventure()
	changed.emit()
	return true


func refit(module: String) -> bool:
	if adventure == null or not docked or not adventure.buy_module(module):
		return false
	_apply_adventure_upgrades()
	_save_adventure()
	changed.emit()
	return true


func purchase_weapon(index: int) -> bool:
	if adventure == null or not docked or not adventure.buy_weapon(index):
		return false
	_save_adventure()
	changed.emit()
	return true


func mount_weapon(slot: int, profile: int) -> bool:
	if adventure == null or not docked or not adventure.equip_weapon(slot, profile):
		return false
	weapon = TEST_WEAPONS[adventure.slots[adventure.equipped]]
	_save_adventure()
	changed.emit()
	return true


func cycle_weapon() -> void:
	if adventure == null or not battle_result.is_empty():
		return
	stop_laser()
	_laser_spent = Input.is_action_pressed("flight_fire")
	adventure.equipped = 1 - adventure.equipped
	weapon = TEST_WEAPONS[adventure.slots[adventure.equipped]]
	if docked:
		_save_adventure()
	changed.emit()


func _apply_adventure_upgrades() -> void:
	_apply_ship_refits(adventure.levels)


func _apply_ship_refits(levels: Dictionary, recharge := true) -> void:
	body.turn_scale = PLAYER_TURN_SCALE * (1.0 + levels.thrusters * 0.2)
	deck.reactor_multiplier = 1.0 + levels.reactor * 0.2
	deck.upgrade_levels = levels.duplicate()
	body.shield.capacity = Physics.Shield.CAPACITY + levels.shield * 25.0
	if recharge:
		body.shield.reset()


func _begin_defeat() -> void:
	_clear_jump()
	battle_result = "Корабль потерян"
	defeat_hull = deck.hull.integrity <= 0.0
	defeat_elapsed = 0.0
	stop_laser()
	thrusting = false
	turn_input = 0.0
	acceleration = Vector2.ZERO
	body.active.clear()
	_discard_projectiles()
	notice = ""
	defeat_started.emit()


func _discard_projectiles() -> void:
	for projectile in projectiles:
		projectile.queue_free()
	projectiles.clear()


func _advance_defeat(delta: float) -> void:
	if defeat_elapsed >= DEFEAT_SECONDS:
		return
	defeat_elapsed = minf(DEFEAT_SECONDS, defeat_elapsed + delta)
	ship_position += velocity * delta * (0.42 if defeat_hull else 1.0)
	heading = wrapf(heading + angular_velocity * delta * (0.5 if defeat_hull else 1.0), -PI, PI)
	changed.emit()


func _resolve_contact() -> void:
	var hit := Physics.contact(body, station_body)
	if hit != null:
		Physics.resolve(body, station_body, hit, 0.0)


func _boarded() -> bool:
	return deck.boarders.any(func(member: DeckSimulation.CrewMember) -> bool: return member.health > 0.0)


func hack_target_available(hostile: EnemyShip) -> bool:
	return is_instance_valid(hostile) and hostile in enemies and not hostile.disabled() \
		and ship_position.distance_to(hostile.position) <= DeckSimulation.HACK_RANGE


func hack_enemy(hostile: EnemyShip, kind: String, subject: Variant = null) -> bool:
	return hack_target_available(hostile) and deck.send_hack(hostile.deck, kind, subject)
