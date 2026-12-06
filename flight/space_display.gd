extends Node2D

signal destination_selected(system: int)
signal fleet_group_selected(group: int)
signal fleet_order_plotted(point: Vector2)

const Voyage = preload("res://flight/voyage_state.gd")
const STARFIELD := preload("res://assets/flight/starfield.png")
const STARS := [
	preload("res://assets/flight/star_home.png"),
	preload("res://assets/flight/star_distress.png"),
	preload("res://assets/flight/star_refuge.png"),
]
const ADVENTURE_STAR_VARIANTS := {
	Voyage.Adventure.SCRAP: 1,
	Voyage.Adventure.ION: 0,
	Voyage.Adventure.NEST: 2,
}
const FIELD := Rect2(8.0, 48.0, 790.0, 660.0)
const ION_CLOUD := preload("res://assets/flight/ion_cloud.png")
const GALAXY_FIELD := Rect2(8, 48, 1104, 664)
const EMPIRE_CRESTS := preload("res://assets/flight/empire_crests.png")
const SIDEBAR := Rect2(796.0, 124.0, 292.0, 472.0)
const TEXT := Color("#e3edf6")
const MUTED := Color("#9fb4c8")
const PANEL := Color("#101e2e")
const LINE := Color("#30465c")
const GRID := Color(0.47, 0.62, 0.78, 0.10)
const ACCENT := Color("#78ead0")
const AMBER := Color("#f7bf79")
const DANGER := Color("#ff8c85")

@onready var flight_view: Control = $FlightViewport
@onready var flight_field: Node2D = $FlightViewport/FlightField

var voyage: Voyage
var map_open := false
var tactical_open := false
var fleet_group := 0
const TACTICAL_SCALE := 0.19
var selected := -1
var plotted := PackedInt32Array()
var _galaxy_zoom := 1.0
var _galaxy_pan := Vector2.ZERO
var _galaxy_hover := -1
var _hover_route := PackedInt32Array()
var _map_touch_start := Vector2.INF
var _map_dragged := false
var _font := ThemeDB.fallback_font
@onready var _settings = get_node("/root/GameSettings")


func refresh() -> void:
	flight_view.visible = not map_open and not tactical_open
	flight_field.voyage = voyage
	flight_field.scale = Vector2.ONE * voyage.computer.zoom() if voyage != null else Vector2.ONE
	flight_field.queue_redraw()
	queue_redraw()


func select_system(index: int) -> void:
	selected = index
	plotted = voyage.plot_jump(index)


func can_depart() -> bool:
	if plotted.is_empty() or not voyage.jump_blocker(plotted[0]).is_empty():
		return false
	return voyage.galaxy == null or voyage.galaxy.itinerary_cost(voyage.current_system, plotted) <= voyage.fuel


func change_map_zoom(step: int, anchor := GALAXY_FIELD.get_center()) -> void:
	_zoom_galaxy(pow(1.25, step), anchor)


func _zoom_galaxy(factor: float, anchor: Vector2) -> void:
	var old_zoom := _galaxy_zoom
	_galaxy_zoom = clampf(_galaxy_zoom * factor, 0.45, 12.0)
	var offset := anchor - GALAXY_FIELD.get_center()
	_galaxy_pan = offset - (offset - _galaxy_pan) * _galaxy_zoom / old_zoom
	queue_redraw()


func reset_map_zoom() -> void:
	_galaxy_zoom = 1.0
	_galaxy_pan = Vector2.ZERO
	_galaxy_hover = -1
	_map_touch_start = Vector2.INF
	queue_redraw()


func _star_at(point: Vector2) -> int:
	var nearest := -1
	var distance := 121.0
	for index in voyage.system_count():
		var separation := point.distance_squared_to(_galaxy_point(index))
		if separation < distance:
			distance = separation
			nearest = index
	return nearest


func _pan_galaxy(delta: Vector2) -> void:
	_galaxy_pan += delta
	_galaxy_hover = -1
	queue_redraw()
	get_viewport().set_input_as_handled()


func _galaxy_input(event: InputEvent) -> void:
	var inverse := get_global_transform_with_canvas().affine_inverse()
	if event is InputEventPanGesture:
		if GALAXY_FIELD.has_point(inverse * event.position):
			_pan_galaxy(-event.delta * 30.0)
		return
	if event is InputEventMagnifyGesture:
		var point: Vector2 = inverse * event.position
		if GALAXY_FIELD.has_point(point):
			_zoom_galaxy(event.factor, point)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		var point: Vector2 = inverse * event.position
		if event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			_pan_galaxy(inverse.basis_xform(event.relative))
		elif event.button_mask & MOUSE_BUTTON_MASK_LEFT and _map_touch_start.is_finite():
			if _map_dragged or point.distance_to(_map_touch_start) > 5.0:
				_map_dragged = true
				_pan_galaxy(inverse.basis_xform(event.relative))
		else:
			var star := _star_at(point) if GALAXY_FIELD.has_point(point) else -1
			if star != _galaxy_hover:
				_galaxy_hover = star
				_hover_route = voyage.plot_jump(star)
				queue_redraw()
		return
	if not event is InputEventMouseButton:
		return
	var point: Vector2 = inverse * event.position
	if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		if _map_touch_start.is_finite() and not _map_dragged and GALAXY_FIELD.has_point(point):
			destination_selected.emit(_star_at(point))
			get_viewport().set_input_as_handled()
		_map_touch_start = Vector2.INF
	if not event.pressed or not GALAXY_FIELD.has_point(point):
		return
	match event.button_index:
		MOUSE_BUTTON_LEFT:
			_map_touch_start = point
			_map_dragged = false
			get_viewport().set_input_as_handled()
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			var step := 1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1
			if event.ctrl_pressed:
				change_map_zoom(step, point)
			else:
				_pan_galaxy(Vector2(50 * step, 0) if event.shift_pressed else Vector2(0, 50 * step))
			get_viewport().set_input_as_handled()
		MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT:
			_pan_galaxy(Vector2(48 if event.button_index == MOUSE_BUTTON_WHEEL_LEFT else -48, 0))


func _unhandled_input(event: InputEvent) -> void:
	if tactical_open and is_visible_in_tree() and event is InputEventMouseButton and event.pressed:
		var position: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		if GALAXY_FIELD.has_point(position):
			if event.button_index == MOUSE_BUTTON_RIGHT:
				fleet_order_plotted.emit(voyage.ship_position + (position - GALAXY_FIELD.get_center()) / TACTICAL_SCALE)
				get_viewport().set_input_as_handled()
			elif event.button_index == MOUSE_BUTTON_LEFT:
				for ally in voyage.allies:
					if position.distance_to(_tactical_point(ally.position)) < 14:
						fleet_group_selected.emit(voyage.fleet_roster()[ally.encounter_slot].group)
						get_viewport().set_input_as_handled()
						break
		return
	if not map_open or not is_visible_in_tree():
		return
	if voyage.galaxy != null:
		_galaxy_input(event)
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var point: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		for index in range(voyage.system_count()):
			var star := _map_point(index)
			if Rect2(star - Vector2(57, 25), Vector2(114, 70)).has_point(point):
				destination_selected.emit(index)
				get_viewport().set_input_as_handled()
				return


func _draw() -> void:
	if voyage == null:
		return
	if tactical_open:
		_draw_tactical()
		return
	var title: String = "Карта сектора" if map_open else "Система «%s»" % voyage.system_data(voyage.current_system).name
	if map_open and voyage.galaxy != null:
		title = "Галактика"
	if voyage.in_arena:
		title = "Полигон"
	_text(title, Vector2(17, 34), 25)
	if map_open:
		if voyage.galaxy == null:
			draw_texture_rect(STARFIELD, FIELD, false, Color("#8999b3"))
			_draw_grid()
			draw_rect(FIELD, LINE, false)
			draw_rect(SIDEBAR, PANEL)
			draw_rect(SIDEBAR, LINE, false)
			_draw_map()
			_draw_map_sidebar()
		else:
			draw_texture_rect(STARFIELD, GALAXY_FIELD, false, Color("#8999b3"))
			draw_rect(GALAXY_FIELD, LINE, false)
			_draw_galaxy()
			_draw_galaxy_info()
		return
	_draw_flight_context()
	_text(voyage.training_hint if voyage.in_training else (voyage.mission_line() if voyage.notice.is_empty() else voyage.notice), Vector2(16, 602), 15,
		ACCENT if voyage.in_training else MUTED)


func _tactical_point(at: Vector2) -> Vector2:
	return GALAXY_FIELD.get_center() + (at - voyage.ship_position) * TACTICAL_SCALE


func _draw_tactical() -> void:
	_text("Тактическая карта", Vector2(17, 34), 25)
	draw_texture_rect(STARFIELD, GALAXY_FIELD, false, Color("#738094"))
	draw_rect(GALAXY_FIELD, LINE, false)
	if voyage.galaxy_hazard() == Voyage.Galaxy.Hazard.ION:
		draw_texture_rect(ION_CLOUD, GALAXY_FIELD, false, Color(0.53, 0.79, 1.0, 0.44))
		_text("Ионные облака", Vector2(907, 105), 15, AMBER)
	elif voyage.adventure != null and voyage.current_system == Voyage.Adventure.ION:
		for cloud: Vector3 in Voyage.ION_CLOUDS:
			var center := _tactical_point(voyage.station_position() + Vector2(cloud.x, cloud.y))
			var bounds := Rect2(center - Vector2.ONE * cloud.z * TACTICAL_SCALE, Vector2.ONE * cloud.z * 2 * TACTICAL_SCALE)
			if GALAXY_FIELD.encloses(bounds):
				_draw_sprite(ION_CLOUD, center, bounds.size.x)
	_draw_sprite(preload("res://assets/flight/rescue_ship.png"), GALAXY_FIELD.get_center(), 21.0)
	if voyage.station_defense != null and not voyage.station_defense.disabled():
		var position := _tactical_point(voyage.station_position())
		if GALAXY_FIELD.grow(-20).has_point(position):
			var color := DANGER if voyage.station_defense.alerted else AMBER
			var radius := Voyage.Defense.GUN_RANGE * TACTICAL_SCALE
			for segment in 55:
				var start := position + Vector2.from_angle(segment * TAU / 55.0) * radius
				var finish := position + Vector2.from_angle((segment + 1) * TAU / 55.0) * radius
				if GALAXY_FIELD.has_point(start) and GALAXY_FIELD.has_point(finish):
					draw_line(start, finish, Color(color, 0.40), 1.0, true)
			_draw_sprite(preload("res://assets/flight/orbital_station.png"), position, 39)
	for enemy in voyage.enemies:
		var position := _tactical_point(enemy.position)
		if GALAXY_FIELD.grow(-10).has_point(position):
			draw_circle(position, 6.0, DANGER)
	for ally in voyage.allies:
		var position := _tactical_point(ally.position)
		if not GALAXY_FIELD.grow(-10).has_point(position):
			continue
		var group: int = voyage.fleet_roster()[ally.encounter_slot].group
		var tint := ACCENT if group == fleet_group else Color("#81a9e3")
		_draw_sprite(ally.sprite, position, 17, tint)
		draw_arc(position, 10.0, 0, TAU, 24, tint, 1.2, true)
	var order: Dictionary = voyage.fleet_orders.get(fleet_group, {})
	if not order.is_empty() and order.order != Voyage.FleetOrder.ESCORT:
		var target := _tactical_point(order.point)
		if GALAXY_FIELD.grow(-10).has_point(target):
			draw_arc(target, 11.0, 0, TAU, 24, ACCENT, 1.3, true)
	_text("Кораблей в строю: %d" % voyage.allies.size(), Vector2(24, 76), 16, ACCENT)
	_text("ЛКМ — выбрать группу · ПКМ — движение или атака", Vector2(25, 649), 14, TEXT)


func _draw_grid() -> void:
	for x in range(72, int(FIELD.size.x), 84):
		draw_line(FIELD.position + Vector2(x, 0), FIELD.position + Vector2(x, FIELD.size.y), GRID)
	for y in range(54, int(FIELD.size.y), 84):
		draw_line(FIELD.position + Vector2(0, y), FIELD.position + Vector2(FIELD.size.x, y), GRID)


func _draw_flight_context() -> void:
	if voyage.in_arena or voyage.deck == null:
		return
	var defense := voyage.station_defense
	if defense != null and defense.alerted:
		_text("База · щит %d%% · ядро %d%%" % [
			roundi(defense.body.shield.charge * 100.0 / defense.body.shield.capacity),
			roundi(defense.integrity * 100.0 / Voyage.Defense.CORE_POINTS[defense.tier])],
			Vector2(815, 539), 15, AMBER)
	if voyage.jump_target >= 0:
		_text("Прыжок через %.1f с" % voyage.jump_remaining, Vector2(815, 520), 17, ACCENT)
	elif not voyage.jump_route.is_empty():
		_text("Транзит · осталось %d" % voyage.jump_route.size(), Vector2(815, 520), 17, ACCENT)
	elif voyage.galaxy != null and voyage.galaxy_hazard() != Voyage.Galaxy.Hazard.QUIET:
		_text(Voyage.Galaxy.HAZARDS[voyage.galaxy_hazard()], Vector2(815, 520), 15, AMBER)


func _draw_map() -> void:
	for route: Vector3i in voyage.routes():
		var a := _map_point(route.x)
		var b := _map_point(route.y)
		var active := (route.x == voyage.current_system and route.y == selected
			or route.y == voyage.current_system and route.x == selected)
		draw_line(a, b, ACCENT if active else LINE.lightened(0.15), 2.0 if active else 1.0, true)
		var label_at := (a + b) * 0.5
		draw_rect(Rect2(label_at - Vector2(31, 12), Vector2(62, 24)), PANEL)
		_centered("%d топл." % route.z, label_at + Vector2(0, 5), 13, ACCENT if active else MUTED)
	for index in range(voyage.system_count()):
		var at := _map_point(index)
		var active := index == voyage.current_system
		if index == selected or active:
			draw_circle(at, 24.0, Color(PANEL, 0.94), true, -1.0, true)
			draw_arc(at, 24.0, 0.0, TAU, 40, ACCENT if active else TEXT, 1.5, true)
		if voyage.adventure != null and not voyage.adventure.remaining(index).is_empty():
			draw_arc(at, 22.0, 0.0, TAU, 32, Color(AMBER, 0.70), 1.0, true)
		if voyage.adventure != null and voyage.adventure.has_destination(index):
			draw_arc(at, 29.0, 0.0, TAU, 32, ACCENT, 1.0, true)
		if voyage.adventure != null and index == Voyage.Adventure.ION:
			_draw_sprite(ION_CLOUD, at, 84.0, Color(0.62, 0.83, 1.0, 0.8))
		_draw_sprite(_map_star(index), at, 37)
		_centered(Voyage.SYSTEMS[index].name, at + Vector2(0, 42), 20, ACCENT if active else TEXT)
		if active and voyage.adventure == null:
			_centered("Текущая система", at + Vector2(0, 61), 13, MUTED)
		elif voyage.adventure == null and index == Voyage.DISTRESS and voyage.stage == Voyage.Stage.ANSWER_DISTRESS:
			_centered("Сигнал бедствия", at + Vector2(0, 61), 13, AMBER)


func _draw_map_sidebar() -> void:
	_section("МЕЖСИСТЕМНЫЙ ПРЫЖОК", 153)
	if selected >= 0:
		_text(Voyage.SYSTEMS[selected].name, Vector2(816, 188), 26)
		var cost := voyage.route_cost(selected)
		_text("Стоимость прыжка  %d" % cost if cost > 0 else "Прямого маршрута нет",
			Vector2(816, 220), 16, MUTED)
	else:
		_text("Выберите систему", Vector2(816, 188), 22, MUTED)
	_draw_ship_metrics(267)
	if voyage.adventure != null and selected in Voyage.Adventure.SECTOR_NOTES:
		_section("ОПАСНОСТЬ СЕКТОРА", 374, AMBER)
		_wrapped(Voyage.Adventure.SECTOR_NOTES[selected], Vector2(816, 400), 248, 15)
	else:
		_draw_objective(410)
	var blocker := voyage.jump_blocker(selected)
	if selected >= 0 and voyage.route_cost(selected) > 0 and not blocker.is_empty():
		_text(blocker, Vector2(816, 518), 15, AMBER)


const OWNER_TINTS := [
	Color("#78ead0"), Color("#ff8c85"), Color("#f7bf79"), Color("#b3a5ff"),
	Color("#7eb8ff"), Color("#ed8fd0"), Color("#b7dd7b"), Color("#ded588"),
	Color("#e79a64"), Color("#75ddfa"), Color("#cc95a8"), Color("#a3aeeb"),
	Color("#b9a372"), Color("#ffadcb"), Color("#8ab9a5"), Color("#d8a785"),
]


func _galaxy_point(index: int) -> Vector2:
	return _map_projection(voyage.galaxy.systems[index].map)


func _map_projection(point: Vector2) -> Vector2:
	var extent := voyage.galaxy.map_extent
	var scale := minf((GALAXY_FIELD.size.x * 0.5 - 16.0) / extent.x, (GALAXY_FIELD.size.y * 0.5 - 16.0) / extent.y)
	return GALAXY_FIELD.get_center() + _galaxy_pan + point * scale * _galaxy_zoom


func _draw_territories(world: Voyage.Galaxy) -> void:
	var view := PackedVector2Array([GALAXY_FIELD.position, Vector2(GALAXY_FIELD.end.x, GALAXY_FIELD.position.y),
		GALAXY_FIELD.end, Vector2(GALAXY_FIELD.position.x, GALAXY_FIELD.end.y)])
	for owner in world.territories:
		var projected := PackedVector2Array()
		for point in world.territories[owner]:
			projected.append(_map_projection(point))
		if projected.size() < 3:
			continue
		var tint: Color = OWNER_TINTS[owner]
		for piece in Geometry2D.intersect_polygons(projected, view):
			if piece.size() < 3:
				continue
			draw_colored_polygon(piece, Color(tint, 0.22))
			piece.append(piece[0])
			draw_polyline(piece, Color(tint, 0.54), 1.2, true)


func _draw_galaxy() -> void:
	var world := voyage.galaxy
	_draw_territories(world)
	var current := voyage.current_system
	var shipment: Dictionary = voyage.merchant_state.get("shipment", {})
	var trade_route: PackedInt32Array = shipment.get("route", PackedInt32Array())
	for index in range(1, trade_route.size()):
		var origin := _galaxy_point(trade_route[index - 1])
		var destination := _galaxy_point(trade_route[index])
		if GALAXY_FIELD.has_point(origin) and GALAXY_FIELD.has_point(destination):
			draw_dashed_line(origin, destination, Color("#f7b984"), 1.5, 6.0)
	var previous := current
	for index in plotted:
		var from := _galaxy_point(previous)
		var to := _galaxy_point(index)
		if GALAXY_FIELD.has_point(from) and GALAXY_FIELD.has_point(to):
			draw_line(from, to, ACCENT, 1.6, true)
		previous = index
	for index in voyage.system_count():
		var at := _galaxy_point(index)
		if not GALAXY_FIELD.grow(-9).has_point(at):
			continue
		var star := world.systems[index]
		var owner: int = star.owner
		var tint: Color = OWNER_TINTS[owner % OWNER_TINTS.size()] if owner >= 0 else TEXT
		if star.get("hazard", 0) == Voyage.Galaxy.Hazard.ION and GALAXY_FIELD.grow(-18.0).has_point(at):
			_draw_sprite(ION_CLOUD, at, 35.0 if _galaxy_zoom >= 1.0 else 20.0, Color(0.66, 0.83, 1.0, 0.85))
		var active := index == current or index == selected
		var visited := world.visited.has(index)
		var extent := 15.0 if active else (10.0 if visited else 7.0)
		if active:
			draw_arc(at, 10.0, 0, TAU, 28, ACCENT if index == current else TEXT, 1.2, true)
		elif world.cost(current, index) > 0:
			draw_circle(at, 5.0, Color(tint, 0.45), false, 1.0, true)
		_draw_sprite(STARS[star.star], at, extent, tint.lightened(0.18))


func _draw_galaxy_info() -> void:
	_text("Топливо %d/%d · день %d" % [voyage.fuel, voyage.fuel_capacity(), voyage.galaxy.day], Vector2(21, 635), 15)
	_text("Два пальца / перетаскивание — обзор   ·   Щипок / Ctrl + прокрутка — масштаб",
		Vector2(21, 655), 14, TEXT)
	_draw_galaxy_labels()
	if _galaxy_hover < 0:
		return
	var index := _galaxy_hover
	var world := voyage.galaxy
	var star := world.systems[index]
	var lines := PackedStringArray([world.control_name(index)])
	var cost := world.cost(voyage.current_system, index)
	if index == voyage.current_system:
		lines.append("Текущая система")
	elif cost > 0:
		lines.append("Прыжок · %d топлива из %d" % [cost, voyage.fuel])
	elif not _hover_route.is_empty():
		lines.append("Маршрут · %d прыж. · %d топлива" % [_hover_route.size(), world.itinerary_cost(voyage.current_system, _hover_route)])
	else:
		lines.append("За радиусом прямого прыжка")
	var law := world.local_law(star.owner)
	if not law.is_empty():
		lines.append(law)
	var observation: Dictionary = world.surveys.get(index, {})
	if not observation.is_empty():
		var minutes := int(observation.elapsed / 60.0)
		lines.append("Скан · день %d · %02d:%02d · %d контактов" % [
			observation.day, minutes / 60, minutes % 60, observation.contacts.size()])
		lines.append(Voyage.Galaxy.HAZARDS[observation.get("hazard", 0)])
		for contact in observation.contacts.slice(0, 4):
			lines.append(contact)
		var materials: PackedInt32Array = observation.get("materials", PackedInt32Array())
		for kind in mini(materials.size(), Voyage.Galaxy.Economy.GOODS.size()):
			if materials[kind] > 0:
				lines.append("%s · %d" % [Voyage.Galaxy.Economy.GOODS[kind], materials[kind]])
	if world.station_destroyed(index):
		lines.append("Станция уничтожена")
	elif not observation.is_empty() or world.visited.has(index):
		lines.append("Станция " + star.station if not star.station.is_empty() else "Станций нет")
	var site := world.expeditions.sites.find(index)
	if site in world.expeditions.discovered:
		lines.append(world.expeditions.title(site))
	var height := 47.0 + lines.size() * 22.0
	var at := _galaxy_point(index) + Vector2(16, 18)
	at = at.clamp(Vector2(10, 52), GALAXY_FIELD.end - Vector2(360, height + 5.0))
	var bounds := Rect2(at, Vector2(352, height))
	draw_rect(bounds, Color("#122335"))
	draw_rect(bounds, Color("#43637c"), false)
	_text(star.name, at + Vector2(13, 25), 19)
	for row in lines.size():
		_text(lines[row], at + Vector2(13, 49 + row * 22), 14, MUTED)


func _draw_galaxy_labels() -> void:
	var world := voyage.galaxy
	var occupied: Array[Rect2] = []
	if _galaxy_zoom <= 0.9:
		for owner in world.territories:
			var polygon: PackedVector2Array = world.territories[owner]
			var center := Vector2.ZERO
			for point in polygon:
				center += point
			if not polygon.is_empty():
				center = _map_projection(center / polygon.size())
				var title: String = Voyage.Galaxy.EMPIRES[owner]
				var width := _font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, _settings.text_size(13)).x
				var tint: Color = OWNER_TINTS[owner]
				for offset in [Vector2.ZERO, Vector2(0, -72), Vector2(0, 72), Vector2(-110, 0), Vector2(110, 0),
						Vector2(-110, -72), Vector2(110, -72), Vector2(-110, 72), Vector2(110, 72)]:
					var marker: Vector2 = center + offset
					var bounds := Rect2(marker - Vector2(width * 0.5 + 6, 32), Vector2(width + 12, 72))
					if not GALAXY_FIELD.encloses(bounds) or occupied.any(func(item: Rect2) -> bool: return item.intersects(bounds)):
						continue
					occupied.append(bounds)
					if not offset.is_zero_approx() and GALAXY_FIELD.has_point(center):
						draw_line(center, marker, Color(tint, 0.45), 1.0, true)
					var source := Rect2(Vector2(owner % 4, floori(owner / 4.0)) * 72, Vector2.ONE * 72)
					draw_texture_rect_region(EMPIRE_CRESTS, Rect2(marker - Vector2(24, 28), Vector2.ONE * 48), source, tint)
					_centered(title, marker + Vector2(0, 34), 13, tint.lightened(0.25))
					break
	elif _galaxy_zoom >= 2.3:
		var priority := PackedInt32Array([voyage.current_system, selected])
		for index in voyage.system_count():
			if index not in priority:
				priority.append(index)
		for index in priority:
			if index < 0:
				continue
			var at := _galaxy_point(index)
			var title: String = world.systems[index].name
			var width := _font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, _settings.text_size(13)).x
			var bounds := Rect2(at + Vector2(8, -9), Vector2(width + 8, 18))
			if not GALAXY_FIELD.encloses(bounds) or occupied.any(func(item: Rect2) -> bool: return item.intersects(bounds)):
				continue
			occupied.append(bounds)
			draw_rect(bounds, Color(0.035, 0.07, 0.12, 0.8))
			_text(title, bounds.position + Vector2(4, 13), 13)


func _draw_ship_metrics(baseline: float) -> void:
	_metric("Топливо", "%d / %d" % [voyage.fuel, voyage.fuel_capacity()], baseline, TEXT)



func _draw_objective(baseline: float) -> void:
	draw_line(Vector2(816, baseline - 23), Vector2(1068, baseline - 23), LINE)
	if not voyage.battle_result.is_empty():
		_section("ИСХОД БОЯ", baseline, ACCENT)
		_text(voyage.battle_result, Vector2(816, baseline + 30), 18, TEXT)
		return

	if voyage.adventure != null:
		_section("ПРИКЛЮЧЕНИЕ", baseline, ACCENT)
		var tickets := voyage.adventure.accepted.size() - voyage.adventure.settled.size()
		_text("Контракты  %d в работе" % tickets, Vector2(816, baseline + 27), 17)
		_text("%d \uE000  ·  %d деталей" % [voyage.adventure.credits, voyage.adventure.parts], Vector2(816, baseline + 44), 15, MUTED)
		return

	if voyage.galaxy != null:
		var hazard := voyage.galaxy_hazard()
		if hazard == Voyage.Galaxy.Hazard.QUIET:
			_section(voyage.galaxy.control_name(voyage.current_system), baseline, ACCENT)
		else:
			_section(Voyage.Galaxy.HAZARDS[hazard], baseline, AMBER)
		if voyage.jump_target >= 0:
			_text("Прыжок через %.1f с" % voyage.jump_remaining, Vector2(816, baseline + 30), 16)
		elif not voyage.jump_route.is_empty():
			_text("Транзит · осталось %d" % voyage.jump_route.size(), Vector2(816, baseline + 30), 16)
		return

	if voyage.in_training:
		_section("ОБУЧЕНИЕ  %d / 8" % voyage.training_step, baseline, ACCENT)
		_text("Эвакуация завершена" if voyage.stage == Voyage.Stage.COMPLETE else "Учебный рейс", Vector2(816, baseline + 28), 17)
		return

	match voyage.stage:
		Voyage.Stage.ANSWER_DISTRESS:
			_section("СПАСАТЕЛЬНАЯ ОПЕРАЦИЯ", baseline)
			_text("Эвакуируйте экипаж", Vector2(816, baseline + 28), 17)
			_text("станции «Каскад» в Искре.", Vector2(816, baseline + 50), 17)
		Voyage.Stage.DELIVER_SURVIVORS:
			_section("НА БОРТУ  %d ЧЕЛ." % voyage.survivors_onboard, baseline)
			_text("Доставьте выживших", Vector2(816, baseline + 28), 17)
			_text("в Гавань или на Рубеж.", Vector2(816, baseline + 50), 17)
		Voyage.Stage.COMPLETE:
			_section("РЕЙС ЗАВЕРШЁН", baseline, ACCENT)
			_text("Спасено %d человек" % voyage.delivered, Vector2(816, baseline + 32), 21, ACCENT)


func _wrapped(value: String, at: Vector2, width: int, size: int) -> void:
	draw_multiline_string(_font, at, value, HORIZONTAL_ALIGNMENT_LEFT, width, _settings.text_size(size), -1, MUTED)


func _metric(label: String, value: String, y: float, tint: Color) -> void:
	_text(label, Vector2(816, y), 16, MUTED)
	var width := _font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	_text(value, Vector2(1068 - width, y), 17, tint)


func _section(label: String, y: float, tint: Color = MUTED) -> void:
	_text(label, Vector2(816, y), 13, tint)


func _map_star(index: int) -> Texture2D:
	var variant := index % STARS.size()
	if voyage.adventure != null:
		variant = ADVENTURE_STAR_VARIANTS.get(index, variant)
	return STARS[variant]


func _map_point(index: int) -> Vector2:
	var point: Vector2 = Voyage.Adventure.MAP_POINTS[index] if voyage.adventure != null else Voyage.SYSTEMS[index].map
	return Vector2(32, 124) + point


func _draw_sprite(sprite: Texture2D, center: Vector2, longest: float, tint := Color.WHITE) -> void:
	var size := sprite.get_size()
	var extent := size * (longest / maxf(size.x, size.y))
	draw_texture_rect(sprite, Rect2(center - extent * 0.5, extent), false, tint)


func _centered(value: String, at: Vector2, size: int, color: Color) -> void:
	var width := _font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, _settings.text_size(size)).x
	_text(value, at - Vector2(width * 0.5, 0), size, color)


func _text(value: String, at: Vector2, size: int, color: Color = TEXT) -> void:
	draw_string(_font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, _settings.text_size(size), color)
