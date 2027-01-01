extends Node2D

const Voyage = preload("res://flight/voyage_state.gd")
const Model = preload("res://flight/ship_model.gd")
const Physics = preload("res://flight/ship_physics.gd")
const SHIP := preload("res://assets/flight/rescue_ship.png")
const PLAYER_WRECK := preload("res://assets/flight/rescue_wreck.png")
const ASTEROIDS := preload("res://assets/flight/asteroid_belt.png")
const CONTAINER := preload("res://assets/flight/salvage_container.png")
const CLOAKED_HULL := preload("res://assets/flight/cloaked_derelict.png")
const CLOAK_FRAMES := preload("res://assets/flight/cloaked_derelict_cloak.png")
const EXPEDITION_DERELICT := preload("res://assets/flight/expedition_derelict.png")
const CORVUS_EFFECT := preload("res://assets/flight/relic_corvus_effect.png")
const NEURAL_EFFECT := preload("res://assets/flight/relic_neural_effect.png")
const RIFT_EFFECT := preload("res://assets/flight/relic_rift_effect.png")
const GRAVITY_ANOMALY := preload("res://assets/flight/gravity_anomaly.png")
const ACTIVE_STAR := preload("res://assets/flight/active_star.png")
const ION_CLOUD := preload("res://assets/flight/ion_cloud.png")
const STATION := preload("res://assets/flight/orbital_station.png")
const STATION_WRECK := preload("res://assets/flight/orbital_station_wreck.png")
const STATION_TURRET := preload("res://assets/flight/station_turret.png")
const STATION_TURRET_DISABLED := preload("res://assets/flight/station_turret_disabled.png")
const STATION_HANGAR := preload("res://assets/flight/station_hangar.png")
const STATION_HANGAR_DISABLED := preload("res://assets/flight/station_hangar_disabled.png")
const DISTRESS_STATION := preload("res://assets/flight/orbital_station_distress.png")
const DOCK_CLAMPS := preload("res://assets/flight/docking_clamps.png")
const HIT_FRAMES := preload("res://assets/flight/impact_frames.png")
const WRECK_FRAMES := preload("res://assets/flight/ship_explosion_frames.png")
const WARP_TRAIL := preload("res://assets/flight/warp_trail.png")
const EXHAUST := preload("res://assets/flight/thruster.png")
const MANEUVER_EXHAUST := preload("res://assets/flight/maneuver_thruster.png")
const MUZZLE_FLASH := preload("res://assets/flight/muzzle_flash.png")
const LASER_BEAM := preload("res://assets/flight/laser_beam.png")
const MISSILE := preload("res://assets/flight/guided_missile.png")
const EXPLOSION := preload("res://assets/flight/missile_blast.png")
const EMP_SPARK := preload("res://assets/flight/emp_spark.png")
const RAIL_BOLT := preload("res://assets/flight/rail_bolt.png")
const DRONE := preload("res://assets/flight/swarm_drone.png")
const SHIELD := preload("res://assets/flight/shield_field.png")
const SHIELD_HIT := preload("res://assets/flight/shield_hit.png")
const Profile = preload("res://flight/weapon_profile.gd")
const TELEPORT_FLASH := preload("res://assets/deck/teleport_flash.png")
const STARFIELD := preload("res://assets/flight/starfield.png")

const GRID_PITCH := 84.0
const GRID := Color(0.47, 0.62, 0.78, 0.14)
const VELOCITY_COLOR := Color("#78ead0")
const ACCELERATION_COLOR := Color("#f7bf79")

@onready var frame: Control = get_parent()
var voyage: Voyage
var _font := ThemeDB.fallback_font


var fleet_camera_offset := Vector2.ZERO


func camera_center() -> Vector2:
	return voyage.ship_position + fleet_camera_offset if voyage.fleet_arena else voyage.ship_position


func world_to_screen(point: Vector2) -> Vector2:
	return frame.size * 0.5 + (point - camera_center()) * voyage.computer.zoom()


func screen_to_world(point: Vector2) -> Vector2:
	return camera_center() + (point - frame.size * 0.5) / voyage.computer.zoom()


func _world_point(point: Vector2) -> Vector2:
	return world_to_screen(point) / voyage.computer.zoom()


func _draw() -> void:
	if voyage == null:
		return
	var zoom := voyage.computer.zoom()
	var size := frame.size / zoom
	var center := size * 0.5
	draw_texture_rect(STARFIELD, Rect2(Vector2.ZERO, size), false)
	_draw_grid(size)
	_draw_environment(size)
	_draw_asteroids(size)
	if voyage.has_station() or voyage.station_defense != null:
		_draw_station(size)
	_draw_wrecks(size)
	if is_instance_valid(voyage.merchant):
		_draw_enemy(voyage.merchant, size, true)
	for ally in voyage.allies:
		_draw_enemy(ally, size, true)
	for guard in voyage.station_guards:
		_draw_enemy(guard, size, true)
	for hostile in voyage.enemies:
		_draw_enemy(hostile, size)
	for drone in voyage.drones:
		_draw_drone(drone, size)
	_draw_projectiles(size)
	_draw_galaxy_expedition()
	_draw_cloaked_derelict()
	if not voyage.fleet_arena:
		_draw_ship()
	_draw_relic_flash()
	if voyage.deck.teleport_flash > 0.0:
		_sprite(TELEPORT_FLASH, center, 94.0, Color(1.0, 1.0, 1.0, voyage.deck.teleport_flash))
	if not voyage.battle_result.is_empty():
		if voyage.defeat_hull:
			var dim := smoothstep(0.45, Voyage.DEFEAT_SECONDS, voyage.defeat_elapsed)
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.09, 0.028, 0.045, dim * 0.62))
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE / zoom)
	size = frame.size
	if not voyage.fleet_arena:
		_draw_computer(size)
	if get_tree().paused:
		_text("На паузе", Vector2(size.x - 116.0, 28), 15, ACCELERATION_COLOR)
	elif voyage.simulation_speed < 1.0:
		_text("Время 0,25×", Vector2(size.x - 116.0, 28), 15, ACCELERATION_COLOR)


func _draw_galaxy_expedition() -> void:
	if voyage.galaxy == null:
		return
	var story := voyage.galaxy.expeditions
	var site := story.sites.find(voyage.current_system)
	if site < 0:
		return
	var point := _world_point(voyage.expedition_position())
	_sprite(story.sprite(site, EXPEDITION_DERELICT), point, 158.0)
	var usable := voyage.expedition_contact() >= 0
	draw_arc(point, 135, 0, TAU, 48, Color(VELOCITY_COLOR, 0.62 if usable else 0.19), 1.0, true)
	if Rect2(Vector2.ZERO, frame.size / voyage.computer.zoom()).has_point(point):
		_centered(story.title(site), point + Vector2(0, 94), VELOCITY_COLOR)


func _draw_cloaked_derelict() -> void:
	if not voyage.derelict_here():
		return
	var point := _world_point(voyage.derelict_position())
	var phase := fposmod(voyage.galaxy.elapsed, Voyage.Galaxy.CloakedDerelict.CLOAK_PERIOD)
	var visibility := (1.0 - smoothstep(0.9, 1.65, phase)) + smoothstep(4.05, 4.8, phase)
	if visibility > 0.0:
		_sprite(CLOAKED_HULL, point, 160.0, Color(1.0, 1.0, 1.0, visibility))
	if phase >= 0.9 and phase < 2.0 or phase >= 3.8:
		var cycle := phase - 0.9 if phase < 2.0 else 4.8 - phase
		var frame_index := clampi(int(cycle * 8.0), 0, 7)
		var extent := Vector2(128.0, 160.0)
		draw_texture_rect_region(CLOAK_FRAMES, Rect2(point - extent * 0.5, extent),
			Rect2(Vector2(frame_index * 128, 0), extent))
	if voyage.derelict_contact() and visibility > 0.4:
		_centered("Неизвестный корабль", point + Vector2(0, 91), VELOCITY_COLOR)


func _draw_relic_flash() -> void:
	var relic := voyage.relic_flash_kind
	if voyage.relic_flash <= 0.0 or relic < 0:
		return
	var origin := _world_point(voyage.relic_origin)
	var bearing := voyage.relic_bearing
	var progress: float = 1.0 - voyage.relic_flash / Voyage.Relics.FLASH_TIME[relic]
	var reach: float = Voyage.Relics.RANGE[relic]
	var half: float = Voyage.Relics.HALF_ANGLE[relic]
	var tint: Color = Voyage.Relics.TINTS[relic]
	match relic:
		Voyage.Relics.Relic.CORVUS:
			for ring in 3:
				var age := progress * 1.34 - ring * 0.16
				if age < 0.0 or age >= 1.0:
					continue
				var radius := maxf(24.0, age * reach)
				var width := radius * tan(half) * 2.0
				draw_set_transform(origin, bearing)
				draw_texture_rect(CORVUS_EFFECT, Rect2(radius - 188.0, -width / 2.0, 188.0, width), false, Color(1, 1, 1, 1.0 - age))
				draw_set_transform(Vector2.ZERO)
				draw_arc(origin, radius, bearing - half, bearing + half, 28, Color(tint, 1.0 - age), 2.0, true)
		Voyage.Relics.Relic.NEURAL:
			for ring in 5:
				var age := progress * 1.42 - ring * 0.1
				if age < 0.0 or age >= 1.0:
					continue
				var radius := 20.0 + age * reach
				var width := 1.0 + (1.0 - age) * 7.0
				draw_arc(origin, radius, bearing - half, bearing + half, 54, Color(tint, (1.0 - age) * 0.42), width, true)
				for ray in range(-2, 3):
					var point := origin + Vector2.from_angle(bearing + float(ray) * half / 2.2) * radius
					_sprite(NEURAL_EFFECT, point, 40.0 + 80.0 * age, Color(1, 1, 1, (1.0 - age) * 0.65))
		Voyage.Relics.Relic.RIFT:
			var length := voyage.relic_origin.distance_to(voyage.relic_end)
			var extent := length * smoothstep(0.0, 0.14, progress)
			var width := lerpf(73.0, 8.0, progress)
			var glow := 1.0 - smoothstep(0.12, 1.0, progress)
			draw_set_transform(origin, bearing)
			draw_texture_rect(RIFT_EFFECT, Rect2(0, -width / 2.0, extent, width), false, Color(1, 1, 1, glow))
			draw_set_transform(Vector2.ZERO)
			draw_line(origin, origin + Vector2.from_angle(bearing) * extent, Color("#fff1da", glow), 1.5, true)
	for impact in voyage.relic_impacts:
		var age := progress - clampf(voyage.relic_origin.distance_to(impact) / reach * 0.50, 0.08, 0.50)
		if age < 0.0:
			continue
		var point := _world_point(impact)
		var radius := 18.0 + age * (180.0 if relic == Voyage.Relics.Relic.RIFT else 94.0)
		var fade := 1.0 - smoothstep(0.04, 0.55, age)
		draw_arc(point, radius, 0.0, TAU, 48, Color(tint, fade * 0.82), 2.0, true)
		if relic == Voyage.Relics.Relic.NEURAL:
			_sprite(NEURAL_EFFECT, point, radius * 2.0, Color(1, 1, 1, fade))


func _draw_grid(size: Vector2) -> void:
	var origin := camera_center() - size * 0.5
	var start := Vector2(fposmod(-origin.x, GRID_PITCH), fposmod(-origin.y, GRID_PITCH))
	var x := start.x
	while x < size.x:
		draw_line(Vector2(x, 0), Vector2(x, size.y), GRID)
		x += GRID_PITCH
	var y := start.y
	while y < size.y:
		draw_line(Vector2(0, y), Vector2(size.x, y), GRID)
		y += GRID_PITCH


func _draw_environment(size: Vector2) -> void:
	if voyage.galaxy != null or voyage.fleet_arena:
		var elapsed := voyage.fleet_environment_time if voyage.fleet_arena else voyage.galaxy.elapsed
		match voyage.galaxy_hazard():
			Voyage.Galaxy.Hazard.ION:
				if voyage.fleet_arena:
					var center := _world_point(voyage.environment_origin())
					draw_texture_rect(ION_CLOUD, Rect2(Vector2.ZERO, size), false, Color(0.65, 0.87, 1.0, 0.25))
					draw_circle(center, 300.0, Color(0.035, 0.065, 0.10, 0.65), true, -1.0, true)
					draw_arc(center, 300.0, 0.0, TAU, 96, Color(0.55, 0.78, 0.92, 0.50), 1.0, true)
				elif voyage.distance_to_station() > 270.0:
					draw_texture_rect(ION_CLOUD, Rect2(Vector2.ZERO, size), false, Color(0.65, 0.87, 1.0, 0.30))
			Voyage.Galaxy.Hazard.GRAVITY:
				var at := _world_point(voyage.gravity_center())
				draw_set_transform(at, elapsed * 0.13)
				_sprite(GRAVITY_ANOMALY, Vector2.ZERO, 210.0, Color(1.0, 0.92, 1.0, 0.78))
				draw_set_transform(Vector2.ZERO)
			Voyage.Galaxy.Hazard.ACTIVE:
				var offset := Vector2(330, -220) if voyage.fleet_arena else Vector2(1020.0, -640.0)
				var at := _world_point(voyage.environment_origin() + offset)
				var pulse := 0.83 + 0.12 * sin(elapsed * 2.8)
				_sprite(ACTIVE_STAR, at, 340.0, Color(1.0, pulse, pulse, 0.75))
				draw_rect(Rect2(Vector2.ZERO, size), Color(0.95, 0.24, 0.11, 0.095))
	var available := Rect2(Vector2.ZERO, size)
	if voyage.has_local_ion_clouds():
		for cloud: Vector3 in Voyage.ION_CLOUDS:
			var center := _world_point(voyage.environment_origin() + Vector2(cloud.x, cloud.y))
			if available.grow(cloud.z).has_point(center):
				_sprite(ION_CLOUD, center, cloud.z * 2.0)
				for segment in range(18):
					var start := TAU * segment / 18.0
					draw_arc(center, cloud.z, start, start + 0.20, 6, Color("#4c758e"), 1.0, true)
	if voyage.adventure == null:
		return
	for item: Voyage.Adventure.SalvageCrate in voyage.adventure.containers.get(voyage.current_system, []):
		var point := _world_point(item.position)
		if not available.grow(15.0).has_point(point):
			continue
		draw_set_transform(point, item.body.heading)
		_sprite(CONTAINER, Vector2.ZERO, 27.0)
		draw_set_transform(Vector2.ZERO)
		if voyage.salvage_contact() == item:
			draw_arc(point, 17.0, 0.0, TAU, 24, VELOCITY_COLOR, 1.0, true)


func _draw_station(size: Vector2) -> void:
	var station := _world_point(voyage.station_position())
	var label: String = "«%s»" % voyage.system_data(voyage.current_system).station
	var defense := voyage.station_defense
	if defense != null and defense.disabled():
		draw_set_transform(station, voyage.station_body.heading + PI * 0.5)
		_sprite(STATION_WRECK, Vector2.ZERO, Voyage.STATION_SIZE)
		draw_set_transform(Vector2.ZERO)
		if voyage.station_loot_available():
			draw_arc(station, Voyage.DOCK_RANGE, 0, TAU, 48, ACCELERATION_COLOR, 1.2, true)
		return
	var distress := voyage.galaxy == null and voyage.adventure == null and voyage.current_system == Voyage.DISTRESS
	var active_distress := distress and voyage.stage == Voyage.Stage.ANSWER_DISTRESS
	var color := ACCELERATION_COLOR if active_distress or (defense != null and defense.alerted) else VELOCITY_COLOR
	var visible_area := Rect2(Vector2.ZERO, size)
	if visible_area.grow(Voyage.DOCK_RANGE).has_point(station):
		var ring := Color(color, 0.56 if voyage.distance_to_station() < 255.0 else 0.24)
		for segment in range(16):
			var start := TAU * segment / 16.0
			draw_arc(station, Voyage.DOCK_RANGE, start, start + TAU * 0.57 / 16.0, 6, ring, 1.0, true)
		var rotation := voyage.station_body.heading + PI * 0.5
		draw_set_transform(station, rotation)
		_sprite(DISTRESS_STATION if distress else STATION, Vector2.ZERO, Voyage.STATION_SIZE)
		draw_set_transform(Vector2.ZERO)
		if defense != null:
			_draw_station_modules(station, rotation, defense)
			if defense.alerted or voyage.station_body.shield.pulse > 0.0:
				_draw_shield(voyage.station_body)
		if voyage.docking_time > 0.0 or voyage.docked:
			var angle := voyage.dock_angle + rotation
			var clamp_position := station + Vector2.from_angle(angle) * (Voyage.STATION_SIZE * 0.5 + 2.0)
			draw_set_transform(clamp_position, angle)
			var sprite_frame := 1 if voyage.docked else 0
			var glow := 1.0 if voyage.docked else 0.7 + 0.3 * sin(voyage.docking_time * 15.0)
			draw_texture_rect_region(DOCK_CLAMPS, Rect2(-12, -12, 24, 24), Rect2(sprite_frame * 24, 0, 24, 24),
				Color(1.0, 1.0, 1.0, glow))
			draw_set_transform(Vector2.ZERO)
		var label_position := station + Vector2(0, Voyage.STATION_SIZE * 0.5 + 23.0)
		if (active_distress or voyage.computer.enabled("objects")) and visible_area.has_point(station) \
				and visible_area.grow(-34.0).has_point(label_position):
			_centered(label, label_position, color)
	if not visible_area.has_point(station) and (active_distress or voyage.computer.enabled("objects")):
		_draw_station_bearing(size, station, label, color if active_distress else _scanner_color(color))


func _draw_station_modules(station: Vector2, rotation: float, defense: Voyage.Defense) -> void:
	for index in defense.turrets.size():
		var at := station + defense.mount(Voyage.Defense.OFFSETS[index]).rotated(rotation)
		var heading := at.angle_to_point(_world_point(voyage.ship_position)) if defense.alerted else (at - station).angle()
		draw_set_transform(at, heading + PI * 0.5)
		_sprite(STATION_TURRET if defense.turrets[index] > 0.0 else STATION_TURRET_DISABLED, Vector2.ZERO, 29)
		if defense.alerted and defense.cooldowns[index] > Voyage.Defense.FIRE_INTERVAL[defense.tier] - 0.11:
			_sprite(MUZZLE_FLASH, Vector2(0, -22), 18)
	var hangar := station + defense.mount(Voyage.Defense.HANGAR_ANGLE).rotated(rotation)
	draw_set_transform(hangar, rotation + Voyage.Defense.HANGAR_ANGLE)
	_sprite(STATION_HANGAR if defense.hangar > 0.0 else STATION_HANGAR_DISABLED, Vector2.ZERO, 30)
	draw_set_transform(Vector2.ZERO)


func _draw_enemy(enemy: Voyage.EnemyShip, size: Vector2, allied := false) -> void:
	if not is_instance_valid(enemy) or enemy.disabled():
		return
	var point := _world_point(enemy.position)
	if enemy.body.marked > 0.0:
		draw_arc(point, 30.0, 0.0, TAU, 30, Color("#f3cc72"), 1.5, true)
	if enemy.body.fleet_side >= 0:
		draw_arc(point, 37.0, 0, TAU, 28, Voyage.FLEET_COLORS[enemy.body.fleet_side], 1.5, true)
	if allied:
		var tint := Color("#f7bf79") if enemy.retreating or enemy.station_guard else VELOCITY_COLOR
		draw_arc(point, 44.0, 0, TAU, 28, Color(tint, 0.72), 1.0, true)
	var danger := Color("#ff8c85")
	var visible := Rect2(Vector2.ZERO, size)
	if visible.grow(48.0).has_point(point):
		_draw_thrusters(enemy.body)
		draw_set_transform(_world_point(enemy.model.world_point(Vector2.ZERO, enemy.position, enemy.heading)), enemy.heading + PI * 0.5)
		var condition := enemy.deck.hull.integrity / Voyage.DeckSimulation.Hull.HULL_MAX
		var damaged := Color.WHITE.lerp(danger, (1.0 - condition) * 0.55)
		var flash := enemy.hit_remaining / Voyage.EnemyShip.HIT_SECONDS
		var paint := damaged.lerp(Color("#fff4d5"), flash * 0.65)
		if enemy.weapon_frames != null:
			var frame_index := int(enemy.animation_time * 7.0) % 4
			if enemy.flash_remaining > 0.0:
				frame_index = 3
			var side := enemy.sprite_size
			draw_texture_rect_region(enemy.weapon_frames, Rect2(-side * 0.5, -side * 0.5, side, side),
				Rect2(frame_index * 64, 0, 64, 64), paint)
		else:
			_sprite(enemy.sprite, Vector2.ZERO, enemy.sprite_size, paint)
		if enemy.hit_remaining > 0.0:
			var index := mini(4, int((1.0 - flash) * 5.0))
			_effect_frame(HIT_FRAMES, index, enemy.hit_side * enemy.sprite_size * 0.35, 34.0)
		if enemy.flash_remaining > 0.0 and enemy.weapon != null:
			for mount in enemy.weapon.mounts:
				_sprite(MUZZLE_FLASH, mount, 19.0, Color(1, 0.7, 0.5, enemy.flash_remaining / Voyage.FLASH_SECONDS))
		_draw_weapon_mount(enemy.weapon, enemy.body, paint, enemy.deck.module_online(enemy.deck.weapons_tile))
		draw_set_transform(Vector2.ZERO)
		_draw_shield(enemy.body)
		if enemy.deck.teleport_flash > 0.0:
			_sprite(TELEPORT_FLASH, point, 105.0, Color(1.0, 1.0, 1.0, enemy.deck.teleport_flash))
		if not visible.has_point(point):
			_draw_threat(size, enemy)
			return
		if not allied and not voyage.computer.enabled("threat") and (not voyage.scan_enemy or enemy != voyage.enemy):
			return
		draw_rect(Rect2(point + Vector2(-24, 43), Vector2(48, 3)), Color("#30465c"))
		draw_rect(Rect2(point + Vector2(-24, 43), Vector2(48 * condition, 3)), danger)
		if enemy.body.shield != null:
			draw_rect(Rect2(point + Vector2(-24, 49), Vector2(48, 2)), Color("#233b4f"))
			var field := enemy.body.shield
			var ratio := field.charge / field.capacity
			draw_rect(Rect2(point + Vector2(-24, 49), Vector2(48 * ratio, 2)), Color("#76ccf0") if field.active() else Color("#677d95"))
		_centered(enemy.call_sign + (" · отступает" if enemy.retreating else ""), point + Vector2(0, 65), danger)
	if not Rect2(Vector2.ZERO, size).has_point(point):
		_draw_threat(size, enemy)


func _draw_asteroids(size: Vector2) -> void:
	var view := Rect2(Vector2.ZERO, size)
	for rock in voyage.asteroids + voyage.deep_asteroids:
		var point := _world_point(rock.position)
		if not view.grow(rock.radius).has_point(point):
			continue
		draw_set_transform(point, rock.rotation)
		_effect_frame(ASTEROIDS, rock.frame, Vector2.ZERO, rock.radius * 2.2)
		draw_set_transform(Vector2.ZERO)


func _scanner_color(color: Color) -> Color:
	return Color(color, 0.70 + 0.30 * sin(Time.get_ticks_msec() * 0.005))


func _draw_threat(size: Vector2, enemy: Voyage.EnemyShip) -> void:
	if not voyage.computer.enabled("threat"):
		return
	var approach := (enemy.velocity - voyage.velocity).dot(enemy.position.direction_to(voyage.ship_position))
	var color := _scanner_color(Color("#ff8c85")) if approach > 20.0 else Color("#ca9c95")
	_draw_station_bearing(size, _world_point(enemy.position), enemy.call_sign, color)


func _draw_computer(size: Vector2) -> void:
	var view := Rect2(Vector2.ZERO, size)
	if voyage.computer.enabled("objects"):
		var objects: Array[Vector2] = []
		var captions: Array[String] = []
		if voyage.adventure != null:
			for item in voyage.adventure.containers.get(voyage.current_system, []):
				objects.append(item.position)
				captions.append("Контейнер")
		for wreck in voyage.wrecks:
			if wreck.collider != null:
				objects.append(wreck.position)
				captions.append("Остов")
		var nearest := -1
		var distance := INF
		for index in objects.size():
			var point := world_to_screen(objects[index])
			var offset := size * 0.5 - point
			if not view.has_point(point) and offset.length_squared() < distance:
				nearest = index
				distance = offset.length_squared()
		if nearest >= 0:
			_draw_station_bearing(size, world_to_screen(objects[nearest]), captions[nearest], _scanner_color(VELOCITY_COLOR))
	var assist := voyage.assisted_target()
	if assist.is_empty():
		return
	var lead := world_to_screen(assist.point)
	if not view.grow(-10.0).has_point(lead):
		return
	var origin := world_to_screen(voyage.muzzle_position())
	draw_dashed_line(origin, lead, Color(0.47, 0.92, 0.82, 0.38), 1.0, 7.0, true, true)
	draw_arc(lead, 10.0, 0.0, TAU, 24, VELOCITY_COLOR, 1.0, true)
	for axis in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(lead + axis * 6.0, lead + axis * 13.0, VELOCITY_COLOR, 1.0, true)


func _draw_drone(drone: Voyage.Drone, size: Vector2) -> void:
	var point := _world_point(drone.body.position)
	if not Rect2(Vector2.ZERO, size).grow(20.0).has_point(point):
		return
	var tint := Color("#7a9cab") if drone.disabled_time > 0.0 else Color.WHITE
	if drone.shutdown_time >= 0.0:
		tint = tint.lerp(Color("#d68563"), 0.5 + sin(drone.shutdown_time * 17.0) * 0.4)
	_draw_shell(DRONE, point, drone.body.heading, 25.0, tint)
	if drone.hit_time > 0.0:
		_effect_frame(HIT_FRAMES, mini(4, int((1.0 - drone.hit_time / 0.18) * 5.0)), point, 24.0)


func _draw_shield(body: Physics.Body) -> void:
	var field := body.shield
	if field == null:
		return
	var point := _world_point(body.position)
	var diameter := body.shield_radius() * 2.0
	if field.active():
		var strength := field.charge / field.capacity
		_sprite(SHIELD, point, diameter, Color(1.0, 1.0, 1.0, 0.40 + strength * 0.40))
	if field.pulse > 0.0:
		_sprite(SHIELD_HIT, point, diameter, Color(1.0, 1.0, 1.0, field.pulse / 0.28))


func _draw_wrecks(size: Vector2) -> void:
	var visible := Rect2(Vector2.ZERO, size).grow(105.0)
	for wreck in voyage.wrecks:
		var at := _world_point(wreck.position)
		if not visible.has_point(at):
			continue
		draw_set_transform(at, wreck.rotation)
		_sprite(wreck.texture, Vector2.ZERO, wreck.size)
		draw_set_transform(Vector2.ZERO)
		if wreck.broken_hull and wreck.age < 0.84:
			_effect_frame(WRECK_FRAMES, int(wreck.age * 8.0 / 0.84), at, wreck.size * 2.1)


func _effect_frame(atlas: Texture2D, index: int, point: Vector2, extent: float) -> void:
	var side := Vector2.ONE * extent
	draw_texture_rect_region(atlas, Rect2(point - side * 0.5, side), Rect2(index * 64, 0, 64, 64))


func _draw_station_bearing(size: Vector2, station: Vector2, label: String, color: Color) -> void:
	var center := size * 0.5
	var direction := center.direction_to(station)
	var inset := center - Vector2(83, 48)
	var scale := minf(inset.x / maxf(absf(direction.x), 0.0001), inset.y / maxf(absf(direction.y), 0.0001))
	var tip := center + direction * scale
	_arrow_tip(tip, direction, color, 10.0)
	_centered(label, tip - direction * 34.0 + Vector2(0, -10), color)


func _draw_projectiles(size: Vector2) -> void:
	var visible_area := Rect2(Vector2.ZERO, size).grow(24)
	for projectile in voyage.projectiles:
		if projectile.launch_delay > 0.0:
			continue
		var point := _world_point(projectile.position)
		match projectile.profile.kind:
			Profile.Kind.LASER:
				if projectile.profile.effect == Profile.Effect.STROBE and fmod(projectile.pulse_age, 0.5) >= 0.25:
					continue
				var direction := Vector2.from_angle(projectile.angle)
				var viewport_length := point.distance_to(size * 0.5) + size.length() * 0.5 + 8.0
				var finish := point + direction * viewport_length
				if projectile.beam_blocked:
					var impact := _world_point(projectile.end)
					if point.distance_to(impact) <= viewport_length:
						finish = impact
						_sprite(LASER_BEAM, impact, 8.0)
				var color := Color("#b266ed")
				if projectile.profile.technology == Profile.Technology.ARCHO:
					color = Color("#ffc965")
				elif projectile.profile.technology == Profile.Technology.INNOVATIVE:
					color = Color("#83d6f9")
				draw_line(point, finish, color, 3.0, true)
				draw_line(point, finish, Color("#f8dfff"), 1.0, true)
				if projectile.profile.effect == Profile.Effect.FORK:
					var fork := _world_point(projectile.fork_end) if projectile.fork_blocked else point + direction.rotated(0.17) * viewport_length
					draw_line(point, fork, color, 2.0, true)
					draw_line(point, fork, Color("#f8dfff"), 1.0, true)
			Profile.Kind.EMP:
				_draw_emp_wave(projectile, point)
			Profile.Kind.RAIL:
				if visible_area.has_point(point):
					_draw_shell(RAIL_BOLT, point, projectile.angle, 35.0)
			Profile.Kind.MISSILE:
				if projectile.blast_time > 0.0:
					var fraction: float = projectile.blast_time / Voyage.Weapons.BLAST_SECONDS
					var diameter := projectile.profile.missile_blast_radius * 2.0
					_sprite(EXPLOSION, point, diameter * lerpf(0.25, 0.92, 1.0 - fraction), Color(1, 1, 1, sqrt(fraction)))
					draw_arc(point, diameter * 0.5 * lerpf(0.35, 1.0, 1.0 - fraction), 0, TAU, 48, Color(1, 0.62, 0.30, fraction * 0.7), 2.0, true)
				elif visible_area.has_point(point):
					_draw_shell(MISSILE, point, projectile.angle, 26.0,
						Color("#a3c5d5") if projectile.guidance_disabled else Color.WHITE)
			_:
				if visible_area.has_point(point):
					_draw_shell(projectile.sprite, point, projectile.velocity.angle(), projectile.sprite_size,
						Color("#ff995e") if projectile.hostile else Color.WHITE)
	if voyage.flash_remaining > 0.0:
		var flash_position := _world_point(voyage.muzzle_position())
		draw_set_transform(flash_position, voyage.flash_direction.angle() + PI * 0.5)
		_sprite(MUZZLE_FLASH, Vector2.ZERO, 29.0, Color(1, 1, 1, voyage.flash_remaining / Voyage.FLASH_SECONDS))
	draw_set_transform(Vector2.ZERO)


func _draw_shell(sprite: Texture2D, point: Vector2, angle: float, extent: float, tint := Color.WHITE) -> void:
	draw_set_transform(point, angle + PI * 0.5)
	_sprite(sprite, Vector2.ZERO, extent, tint)
	draw_set_transform(Vector2.ZERO)


func _draw_emp_wave(projectile: Voyage.Projectile, point: Vector2) -> void:
	if projectile.reach <= 0.0:
		return
	var half := deg_to_rad(projectile.profile.emp_angle * 0.5)
	var first := projectile.angle - half
	var last := projectile.angle + half
	var fade := 1.0 - 0.7 * projectile.reach / projectile.profile.emp_range
	var outline := Color(0.42, 0.91, 1.0, fade)
	draw_arc(point, projectile.reach, first, last, 32, outline, 3.0, true)
	draw_arc(point, maxf(0.0, projectile.reach - 6.0), first, last, 32, Color(outline, fade * 0.42), 1.0, true)
	for factor in [-0.82, -0.41, 0.0, 0.41, 0.82]:
		var spark := point + Vector2.from_angle(projectile.angle + half * factor) * projectile.reach
		_sprite(EMP_SPARK, spark, 17.0, Color(1, 1, 1, fade))


func _draw_ship() -> void:
	var body := voyage.body
	if not voyage.battle_result.is_empty():
		_draw_player_defeat(body)
		return
	_draw_thrusters(body)
	var healthy := voyage.deck.engine_health >= 1.0 and voyage.deck.hull.condition(voyage.deck.engine_tile) >= 1.0
	var hull_center := _world_point(body.model.world_point(Vector2.ZERO, body.position, body.heading))
	var stretch := voyage.jump_stretch()
	var spool := voyage.jump_spool()
	var direction := Vector2.from_angle(body.heading)
	var launch := 360.0 * stretch * stretch
	var arrival := voyage.warp_arrival_remaining / Voyage.WARP_ARRIVAL_SECONDS
	if arrival > 0.0:
		var offset := direction * 210.0 * arrival * arrival
		draw_set_transform(hull_center - offset, body.heading)
		draw_texture_rect(WARP_TRAIL, Rect2(-100.0 - 165.0 * arrival, -18.0, 100.0 + 165.0 * arrival, 36.0),
			false, Color(0.52, 0.85, 1.0, arrival * 0.75))
		draw_set_transform(Vector2.ZERO)
		draw_arc(hull_center, lerpf(118.0, 24.0, arrival), 0.0, TAU, 36, Color(0.62, 0.9, 1.0, arrival * 0.85), 2.0, true)
		hull_center -= offset
		stretch = arrival * 0.77
	var tint := Color.WHITE if healthy else Color("#f8c599")
	if voyage.jump_target >= 0:
		var exhaust := 18.0 + 92.0 * spool + launch
		var engine := hull_center + direction * (launch - 19.0)
		var pulse := 0.82 + 0.18 * sin(voyage.jump_remaining * (29.0 + 48.0 * spool))
		draw_set_transform(engine, body.heading)
		draw_texture_rect(WARP_TRAIL, Rect2(-exhaust, -12.0 - 8.0 * spool, exhaust, 24.0 + 16.0 * spool),
			false, Color(0.64, 0.86, 1.0, (0.25 + spool * 0.75) * pulse))
		hull_center += direction * launch
		tint = tint.lerp(Color("#89e7ff"), spool * 0.46 + stretch * 0.40)
	tint.a = 1.0 - smoothstep(0.25, 1.0, stretch)
	draw_set_transform(hull_center, body.heading + PI * 0.5,
		Vector2(lerpf(1.0, 0.33, stretch), lerpf(1.0, 4.5, stretch)))
	_sprite(SHIP, Vector2.ZERO, 60, tint)
	if stretch == 0.0:
		_draw_weapon_mount(voyage.weapon, body, tint, voyage.deck.module_online(voyage.deck.weapons_tile), voyage.weapon_charge())
	draw_set_transform(Vector2.ZERO)
	if stretch == 0.0:
		_draw_shield(body)


func _draw_weapon_mount(profile: Profile, body: Voyage.Physics.Body, tint: Color, online: bool, charge := 0.0) -> void:
	if profile == null or profile.icon == null:
		return
	var fired := smoothstep(0.64, 0.8, body.firing) if online else 0.0
	var recoil := fired * 3.0 if profile.kind != Profile.Kind.LASER else 0.0
	var mount := body.model.muzzle
	mount.y += 14.0 + recoil
	var size := Vector2.ONE * 22.0
	draw_set_transform(_world_point(body.model.world_point(mount, body.position, body.heading)), body.heading)
	var paint := tint * Color(0.53, 0.61, 0.70) if not online else tint.lerp(Color(1.0, 0.83, 0.59), fired * 0.55 + charge * 0.20)
	draw_texture_rect(profile.icon, Rect2(-size * 0.5, size), false, paint)
	if charge > 0.0:
		draw_line(Vector2(-5.0, 7.0), Vector2(-5.0 + 10.0 * charge, 7.0), Color("#e8aae5"), 1.0)


func _draw_player_defeat(body: Physics.Body) -> void:
	var elapsed := voyage.defeat_elapsed
	var at := _world_point(body.model.world_point(Vector2.ZERO, body.position, body.heading))
	var broken := voyage.defeat_hull
	draw_set_transform(at, body.heading + PI * 0.5)
	if broken:
		_sprite(PLAYER_WRECK, Vector2.ZERO, 60.0)
		_sprite(SHIP, Vector2.ZERO, 60.0, Color(1.0, 1.0, 1.0, 1.0 - smoothstep(0.0, 0.62, elapsed)))
	else:
		_sprite(SHIP, Vector2.ZERO, 60.0)
	draw_set_transform(Vector2.ZERO)
	if broken:
		for index in range(3):
			var time := elapsed - 0.13 - index * 0.20
			if time >= 0.0 and time < 0.84:
				var offset := Vector2(-9.0 + index * 8.0, 15.0 - index * 14.0).rotated(body.heading)
				_effect_frame(WRECK_FRAMES, int(time / 0.84 * 8.0), at + offset, 95.0 + 20.0 * index)


func _draw_thrusters(body: Physics.Body) -> void:
	var model := body.model
	for index in body.active:
		var exhaust := -model.nozzle_forces[index].normalized().rotated(body.heading + PI * 0.5)
		var at := _world_point(model.world_point(model.nozzle_points[index], body.position, body.heading))
		var level := body.active[index]
		var main := model.nozzle_groups[index] == Model.Group.MAIN
		var length := lerpf(3.0, 23.0 if main else 13.0, level)
		draw_set_transform(at + exhaust * length * 0.38, exhaust.angle() - (PI * 0.5 if main else 0.0))
		_sprite(EXHAUST if main else MANEUVER_EXHAUST, Vector2.ZERO, length, Color(1, 1, 1, 0.85 * sqrt(level)))
	draw_set_transform(Vector2.ZERO)


func _arrow_tip(tip: Vector2, direction: Vector2, color: Color, length: float) -> void:
	var base := tip - direction * length
	var edge := direction.orthogonal() * length * 0.45
	draw_colored_polygon(PackedVector2Array([tip, base + edge, base - edge]), color)


func _sprite(texture: Texture2D, center: Vector2, longest: float, tint := Color.WHITE) -> void:
	if texture == null:
		return
	var size := texture.get_size()
	var extent := size * (longest / maxf(size.x, size.y))
	draw_texture_rect(texture, Rect2(center - extent * 0.5, extent), false, tint)


func _centered(value: String, at: Vector2, tint: Color) -> void:
	var width := _font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	_text(value, at - Vector2(width * 0.5, 0), 15, tint)


func _text(value: String, at: Vector2, size: int, tint: Color) -> void:
	draw_string(_font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, tint)
