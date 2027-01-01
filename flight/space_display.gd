extends Node2D

signal destination_selected(system: int)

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
const HOSTILE_SIGNAL := Color("#ff8c85")
const FRIENDLY_SIGNAL := Color("#86e5a0")
const SURVEY_SECONDS := 0.9
const MAP_LAYERS := {
	"empires": "Державы и границы",
	"capital": "Столицы",
	"fort": "Форты",
	"trade": "Торговые станции",
	"lab": "Лаборатории",
	"neutral": "Нейтральные станции",
}
const STATION_COLORS := {
	"capital": Color("#ffd389"), "fort": Color("#f88e83"), "trade": Color("#78ead0"),
	"lab": Color("#93caff"), "neutral": Color("#e3edf6"),
}

@onready var flight_view: Control = $FlightViewport
@onready var flight_field: Node2D = $FlightViewport/FlightField

var voyage: Voyage
var map_open := false
var selected := -1
var plotted := PackedInt32Array()
var _galaxy_zoom := 1.0
var _galaxy_pan := Vector2.ZERO
var _galaxy_hover := -1
var _survey_elapsed := 0.0
var survey_input := false
var _hover_route := PackedInt32Array()
var _map_touch_start := Vector2.INF
var _map_dragged := false
var _font := ThemeDB.fallback_font
@onready var _settings = get_node("/root/GameSettings")


func refresh() -> void:
	if not map_open or not survey_input:
		_set_galaxy_hover(-1)
	flight_view.visible = not map_open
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
	return voyage.galaxy == null or voyage.can_afford_fuel(voyage.galaxy.itinerary_cost(voyage.current_system, plotted))


func change_map_zoom(step: int, anchor := GALAXY_FIELD.get_center()) -> void:
	_zoom_galaxy(pow(1.25, step), anchor)


func _zoom_galaxy(factor: float, anchor: Vector2) -> void:
	var old_zoom := _galaxy_zoom
	_galaxy_zoom = clampf(_galaxy_zoom * factor, 0.45, 12.0)
	var offset := anchor - GALAXY_FIELD.get_center()
	_galaxy_pan = offset - (offset - _galaxy_pan) * _galaxy_zoom / old_zoom
	_set_galaxy_hover(-1)
	queue_redraw()


func reset_map_zoom() -> void:
	_galaxy_zoom = 1.0
	_galaxy_pan = Vector2.ZERO
	_set_galaxy_hover(-1)
	_map_touch_start = Vector2.INF
	queue_redraw()


func center_on_system(index: int) -> void:
	_galaxy_pan += GALAXY_FIELD.get_center() - _galaxy_point(index)
	_set_galaxy_hover(-1)
	queue_redraw()


func _set_galaxy_hover(index: int) -> void:
	if index == _galaxy_hover:
		return
	_galaxy_hover = index
	_survey_elapsed = 0.0
	_hover_route = voyage.plot_jump(index) if voyage != null and index >= 0 else PackedInt32Array()
	queue_redraw()


func _process(delta: float) -> void:
	if not map_open or not survey_input or _survey_elapsed >= SURVEY_SECONDS or not voyage.can_survey(_galaxy_hover):
		return
	_survey_elapsed = minf(_survey_elapsed + delta, SURVEY_SECONDS)
	if _survey_elapsed >= SURVEY_SECONDS:
		voyage.survey_system(_galaxy_hover)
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
	_set_galaxy_hover(-1)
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
			_set_galaxy_hover(star if survey_input else -1)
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
	var title: String = "Карта сектора" if map_open else "Система «%s»" % voyage.system_data(voyage.current_system).name
	if map_open and voyage.galaxy != null:
		title = "Галактика"
	if voyage.in_arena:
		title = "Битва флотов" if voyage.fleet_arena else "Полигон"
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


func _galaxy_scale() -> float:
	var extent := voyage.galaxy.map_extent
	return _galaxy_zoom * minf((GALAXY_FIELD.size.x * 0.5 - 16.0) / extent.x, (GALAXY_FIELD.size.y * 0.5 - 16.0) / extent.y)


func _map_projection(point: Vector2) -> Vector2:
	return GALAXY_FIELD.get_center() + _galaxy_pan + point * _galaxy_scale()


static func clip_map_segment(start: Vector2, finish: Vector2) -> PackedVector2Array:
	var direction := finish - start
	var first := 0.0
	var last := 1.0
	for axis in 2:
		if is_zero_approx(direction[axis]):
			if start[axis] < GALAXY_FIELD.position[axis] or start[axis] > GALAXY_FIELD.end[axis]:
				return PackedVector2Array()
			continue
		var entry: float = (GALAXY_FIELD.position[axis] - start[axis]) / direction[axis]
		var exit: float = (GALAXY_FIELD.end[axis] - start[axis]) / direction[axis]
		first = maxf(first, minf(entry, exit))
		last = minf(last, maxf(entry, exit))
		if first > last:
			return PackedVector2Array()
	return PackedVector2Array([start + direction * first, start + direction * last])


func _jump_radius() -> float:
	var radius := Voyage.Galaxy.RANGE if voyage.debug_unlimited_fuel else minf(Voyage.Galaxy.RANGE, voyage.fuel * Voyage.Galaxy.FUEL_DISTANCE)
	return radius * _galaxy_scale()


func _draw_jump_range(center: Vector2) -> void:
	var radius := _jump_radius()
	if radius <= 0.0:
		return
	var previous := center + Vector2(radius, 0)
	for step in range(1, 81):
		var next := center + Vector2.from_angle(step * TAU / 80.0) * radius
		var line := clip_map_segment(previous, next)
		if not line.is_empty():
			draw_line(line[0], line[1], Color(ACCENT, 0.58), 1.2, true)
		previous = next


func _draw_territories(world: Voyage.Galaxy) -> void:
	var view := PackedVector2Array([GALAXY_FIELD.position, Vector2(GALAXY_FIELD.end.x, GALAXY_FIELD.position.y),
		GALAXY_FIELD.end, Vector2(GALAXY_FIELD.position.x, GALAXY_FIELD.end.y)])
	for sector in world.territory_cells.size():
		var owner: int = world.systems[sector].owner
		if owner < 0:
			continue
		var projected := PackedVector2Array()
		var bounds := Rect2()
		for point in world.territory_cells[sector]:
			var at := _map_projection(point)
			bounds = Rect2(at, Vector2.ZERO) if projected.is_empty() else bounds.expand(at)
			projected.append(at)
		if projected.size() < 3 or not bounds.intersects(GALAXY_FIELD):
			continue
		var tint: Color = OWNER_TINTS[owner]
		for piece in Geometry2D.intersect_polygons(projected, view):
			if piece.size() < 3:
				continue
			draw_colored_polygon(piece, Color(tint, 0.15))
	for edge in world.territory_edges:
		var first: int = world.systems[edge.sector].owner
		var neighbor: int = edge.neighbor
		var second: int = world.systems[neighbor].owner if neighbor >= 0 else -1
		if first == second:
			continue
		var tint: Color = OWNER_TINTS[maxi(first, second)]
		if mini(first, second) >= 0:
			tint = tint.lerp(OWNER_TINTS[mini(first, second)], 0.5)
		var line := clip_map_segment(_map_projection(edge.start), _map_projection(edge.finish))
		if not line.is_empty():
			draw_line(line[0], line[1], Color(tint, 0.63), 1.35, true)


func _draw_galaxy() -> void:
	var world := voyage.galaxy
	var empires := map_layer_visible("empires")
	if empires:
		_draw_territories(world)
	var labs := world.quest_labs()
	var current := voyage.current_system
	_draw_jump_range(_galaxy_point(current))
	var shipment: Dictionary = voyage.merchant_state.get("shipment", {})
	var trade_route: PackedInt32Array = shipment.get("route", PackedInt32Array())
	for index in range(1, trade_route.size()):
		var line := clip_map_segment(_galaxy_point(trade_route[index - 1]), _galaxy_point(trade_route[index]))
		if not line.is_empty():
			draw_dashed_line(line[0], line[1], Color("#f7b984"), 1.5, 6.0)
	var previous := current
	for index in plotted:
		var line := clip_map_segment(_galaxy_point(previous), _galaxy_point(index))
		if not line.is_empty():
			draw_line(line[0], line[1], ACCENT, 1.6, true)
		previous = index
	for index in voyage.system_count():
		var at := _galaxy_point(index)
		if not GALAXY_FIELD.grow(-9).has_point(at):
			continue
		var star := world.systems[index]
		var owner: int = star.owner
		var tint: Color = OWNER_TINTS[owner] if empires and owner >= 0 else TEXT
		if star.get("hazard", 0) == Voyage.Galaxy.Hazard.ION and GALAXY_FIELD.grow(-18.0).has_point(at):
			_draw_sprite(ION_CLOUD, at, 35.0 if _galaxy_zoom >= 1.0 else 20.0, Color(0.66, 0.83, 1.0, 0.85))
		var active := index == current or index == selected
		var visited := world.visited.has(index)
		var extent := 15.0 if active else (10.0 if visited else 7.0)
		if active:
			draw_arc(at, 10.0, 0, TAU, 28, ACCENT if index == current else TEXT, 1.2, true)
		elif world.cost(current, index) > 0 and voyage.can_afford_fuel(world.cost(current, index)):
			draw_circle(at, 5.0, Color(tint, 0.45), false, 1.0, true)
		_draw_sprite(STARS[star.star], at, extent, tint.lightened(0.18))
		var offset := Vector2(8, -8)
		for marker in station_markers(world, index, labs):
			if map_layer_visible(marker) and GALAXY_FIELD.grow(-6).has_point(at + offset):
				_draw_station_marker(marker, at + offset)
				offset.x += 12.0
		if world.politics.campaigns.has(index):
			draw_arc(at, 11.0, 0, TAU, 22, HOSTILE_SIGNAL, 1.8, true)
		elif world.politics.pressure.has(index):
			draw_arc(at, 11.0, -PI * 0.5, -PI * 0.5 + TAU *
				float(world.politics.pressure[index].days) / Voyage.Galaxy.Politics.TRANSFER_DAYS, 20, AMBER, 1.8, true)
		if index == _galaxy_hover and voyage.can_survey(index) and GALAXY_FIELD.grow(-16).has_point(at):
			var progress := _survey_elapsed / SURVEY_SECONDS
			draw_arc(at, 15.0, 0.0, TAU, 30, Color(LINE, 0.9), 2.0, true)
			draw_arc(at, 15.0, -PI * 0.5, -PI * 0.5 + TAU * progress, 30, ACCENT, 2.2, true)


func map_layer_visible(layer: String) -> bool:
	return _settings.map_layers.get(layer, true)


func station_markers(world: Voyage.Galaxy, index: int, labs: PackedInt32Array) -> PackedStringArray:
	var star := world.systems[index]
	if star.station.is_empty() or world.station_destroyed(index):
		return PackedStringArray()
	var kind := "trade"
	if star.owner < 0:
		kind = "neutral"
	elif star.capital:
		kind = "capital"
	elif star.tier == Voyage.Defense.Class.FORTRESS:
		kind = "fort"
	var markers := PackedStringArray([kind])
	if star.owner >= 0 and index in labs:
		markers.append("lab")
	return markers


func _draw_station_marker(marker: String, at: Vector2) -> void:
	var tint: Color = STATION_COLORS[marker]
	if marker != "neutral":
		draw_circle(at, 6.0, Color("#0c1928"))
	match marker:
		"capital":
			draw_colored_polygon(PackedVector2Array([at + Vector2(0, -5), at + Vector2(1.6, -1.6),
				at + Vector2(5, 0), at + Vector2(1.6, 1.6), at + Vector2(0, 5), at + Vector2(-1.6, 1.6),
				at + Vector2(-5, 0), at + Vector2(-1.6, -1.6)]), tint)
		"fort":
			draw_rect(Rect2(at - Vector2(4, 4), Vector2(8, 8)), tint, false, 1.25)
			draw_rect(Rect2(at - Vector2(1, 1), Vector2(2, 3)), tint)
		"trade":
			draw_line(at + Vector2(-4, -2), at + Vector2(3, -2), tint, 1.5)
			draw_line(at + Vector2(-3, 2), at + Vector2(4, 2), tint, 1.5)
		"lab":
			draw_colored_polygon(PackedVector2Array([at + Vector2(-1.5, -4.5), at + Vector2(1.5, -4.5),
				at + Vector2(1.5, -1), at + Vector2(4, 3.5), at + Vector2(-4, 3.5), at + Vector2(-1.5, -1)]), tint)
		"neutral":
			draw_colored_polygon(PackedVector2Array([at + Vector2(0, -3), at + Vector2(3, 0),
				at + Vector2(0, 3), at + Vector2(-3, 0)]), tint)


func _draw_galaxy_info() -> void:
	_text("Топливо %s · день %d" % [voyage.fuel_status(), voyage.galaxy.day], Vector2(21, 635), 15)
	_text("Перетаскивание — обзор   ·   Ctrl + колесо — масштаб",
		Vector2(21, 655), 14, TEXT)
	_draw_galaxy_labels()
	if _galaxy_hover < 0:
		return
	var index := _galaxy_hover
	var world := voyage.galaxy
	var star := world.systems[index]
	var lines := PackedStringArray([world.control_name(index)])
	var markers := station_markers(world, index, world.quest_labs())
	if not markers.is_empty():
		var type_names := {"capital": "Столица", "fort": "Форт", "trade": "Торговая станция", "neutral": "Независимая станция"}
		var kind: String = type_names[markers[0]]
		if "lab" in markers or ("neutral" in markers and index in world.expeditions.labs):
			kind += " · Лаборатория"
		lines.append(star.station)
		lines.append(kind)
	var control := world.politics.control(world, index)
	lines.append("Контроль владельца · %.1f" % control.owner_power)
	if control.rival >= 0:
		lines.append("%s · %.1f" % [Voyage.Galaxy.EMPIRES[control.rival], control.rival_power])
	var pressure: Dictionary = world.politics.pressure.get(index, {})
	if not pressure.is_empty():
		lines.append("До перехода · %d дн." % (Voyage.Galaxy.Politics.TRANSFER_DAYS - int(pressure.days)))
	var campaign: Dictionary = world.politics.campaigns.get(index, {})
	if not campaign.is_empty():
		lines.append("Наступление · %d кораблей · день %d" % [campaign.ships, campaign.arrival])
	var garrison := world.politics.garrison(world, index)
	if garrison > 0:
		lines.append("Гарнизон · %d" % garrison)
	var cost := world.cost(voyage.current_system, index)
	if index == voyage.current_system:
		lines.append("Текущая система")
	elif cost > 0:
		var budget := "∞" if voyage.debug_unlimited_fuel else str(voyage.fuel)
		lines.append("Прыжок · %d топлива из %s" % [cost, budget])
	elif not _hover_route.is_empty():
		lines.append("Маршрут · %d прыж. · %d топлива" % [_hover_route.size(), world.itinerary_cost(voyage.current_system, _hover_route)])
	else:
		lines.append("За радиусом прямого прыжка")
	var colors: Array[Color] = []
	var observation: Dictionary = world.surveys.get(index, {})
	if observation.has("hostile") and (_survey_elapsed >= SURVEY_SECONDS or not voyage.can_survey(index)):
		var chart := PackedStringArray([
			"Враждебные сигнатуры · %d" % observation.hostile,
			"Дружественные сигнатуры · %d" % observation.friendly,
			"Неопознанные сигнатуры · %d" % observation.unknown,
		])
		colors.append_array([HOSTILE_SIGNAL, FRIENDLY_SIGNAL, AMBER])
		if markers.is_empty() and not observation.station.is_empty():
			chart.append("База «%s»" % observation.station)
			colors.append(TEXT)
		chart.append_array(lines)
		lines = chart
	elif voyage.can_survey(index):
		lines.append("Сканирование…")
	var law := world.local_law(star.owner)
	if not law.is_empty():
		lines.append(law)
	var height := 47.0 + lines.size() * 22.0
	var at := _galaxy_point(index) + Vector2(18, 19)
	at = at.clamp(Vector2(10, 52), GALAXY_FIELD.end - Vector2(360, height + 5.0))
	var bounds := Rect2(at, Vector2(352, height))
	draw_rect(bounds, Color("#122335"))
	draw_rect(bounds, Color("#43637c"), false)
	_text(star.name, at + Vector2(13, 25), 19)
	for row in lines.size():
		_text(lines[row], at + Vector2(13, 49 + row * 22), 14, colors[row] if row < colors.size() else MUTED)


func _draw_galaxy_labels() -> void:
	var world := voyage.galaxy
	var occupied: Array[Rect2] = []
	if _galaxy_zoom <= 1.65 and map_layer_visible("empires"):
		for owner in world.territorial_seats:
			var center := _map_projection(world.territorial_seats[owner])
			var title: String = Voyage.Galaxy.EMPIRES[owner]
			var width := _font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, _settings.text_size(13)).x
			var tint: Color = OWNER_TINTS[owner]
			for offset in [Vector2(0, -26), Vector2(0, 25), Vector2(0, -46), Vector2(0, 47),
					Vector2(-72, -21), Vector2(72, -21), Vector2(-72, 23), Vector2(72, 23)]:
				var marker: Vector2 = center + offset
				var bounds := Rect2(marker - Vector2((width + 34) * 0.5, 11), Vector2(width + 34, 22))
				if not GALAXY_FIELD.encloses(bounds) or occupied.any(func(item: Rect2) -> bool: return item.intersects(bounds)):
					continue
				occupied.append(bounds)
				if GALAXY_FIELD.has_point(center):
					draw_line(center, marker, Color(tint, 0.55), 1.0, true)
				draw_rect(bounds, Color(0.05, 0.10, 0.16, 0.95))
				draw_rect(bounds, Color(tint, 0.52), false, 1.0)
				var source := Rect2(Vector2(owner % 4, floori(owner / 4.0)) * 72, Vector2.ONE * 72)
				draw_texture_rect_region(EMPIRE_CRESTS, Rect2(bounds.position + Vector2(3, 1), Vector2.ONE * 20), source, tint.lightened(0.25))
				_text(title, bounds.position + Vector2(26, 16), 13, tint.lightened(0.30))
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
			var bounds := Rect2(at + Vector2(8, 3), Vector2(width + 8, 18))
			if not GALAXY_FIELD.encloses(bounds) or occupied.any(func(item: Rect2) -> bool: return item.intersects(bounds)):
				continue
			occupied.append(bounds)
			draw_rect(bounds, Color(0.035, 0.07, 0.12, 0.8))
			_text(title, bounds.position + Vector2(4, 13), 13)


func _draw_ship_metrics(baseline: float) -> void:
	_metric("Топливо", voyage.fuel_status(), baseline, TEXT)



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
