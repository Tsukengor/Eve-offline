extends Control

const Voyage = preload("res://flight/voyage_state.gd")
const REACTOR := preload("res://assets/deck/reactor.png")
const ROOM_DAMAGE := preload("res://assets/deck/room_damage.png")
const EMP_SPARK := preload("res://assets/flight/emp_spark.png")

const SCAN_FLOORS := {
	"B": Color("#36526b"), "E": Color("#3c4a5d"), "S": Color("#365450"),
	"C": Color("#243447"), "W": Color("#583c51"), "L": Color("#34566a"), "R": Color("#554b3c"),
	"G": Color("#505244"), "H": Color("#325363"), "T": Color("#544477"),
}

var voyage: Voyage
var _moving := false
var _font := ThemeDB.fallback_font


func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_MOVE
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_moving = event.pressed and event.position.y <= 33.0
		accept_event()
	elif event is InputEventMouseMotion and _moving:
		var outer := get_viewport_rect().size - size
		position = (position + event.relative).clamp(Vector2(8, 48), outer - Vector2(8, 8))
		accept_event()


func _draw() -> void:
	if voyage == null or not is_instance_valid(voyage.enemy):
		return
	var deck := voyage.enemy.deck
	if deck.plan.is_empty():
		return
	var panel := Rect2(Vector2.ZERO, size)
	var cell_size := minf((size.x - 24.0) / deck.plan[0].length(), (size.y - 43.0) / deck.plan.size())
	var origin := Vector2((size.x - deck.plan[0].length() * cell_size) * 0.5, 37)
	draw_rect(panel, Color("#101e2e"))
	draw_rect(panel, Color("#30465c"), false)
	draw_line(Vector2(0, 32), Vector2(size.x, 32), Color("#30465c"))
	_text("%s  ·  %d/%d" % [voyage.enemy.call_sign.to_upper(), voyage.scan_index % voyage.enemies.size() + 1, voyage.enemies.size()], panel.position + Vector2(12, 22), 13, Color("#bfd1e4"))
	_text("%d%%" % floori(deck.power.energy), panel.position + Vector2(281, 22), 12, Color("#f7bf79"))
	for y in range(deck.plan.size()):
		for x in range(deck.plan[y].length()):
			var tile := Vector2i(x, y)
			var kind := deck.tile_kind(tile)
			if kind == ".":
				continue
			var at := origin + Vector2(tile) * cell_size
			var air := deck.hull.oxygen_at(tile)
			var fill: Color = SCAN_FLOORS[kind].lerp(Color("#307da2"), 1.0 - air)
			var damage := 1.0 - deck.hull.condition(tile)
			fill = fill.lerp(Color("#a25956"), damage * 0.72)
			draw_rect(Rect2(at, Vector2.ONE * (cell_size - 1.0)), fill)
			if deck.hull.breaches.has(tile):
				draw_circle(at + Vector2.ONE * 4.5, 2.4, Color("#ffb297"))
	for edge: Vector4i in deck.doors:
		var a := Vector2(edge.x, edge.y)
		var b := Vector2(edge.z, edge.w)
		var center := origin + ((a + b) * 0.5 + Vector2.ONE * 0.45) * cell_size
		var tangent := (b - a).orthogonal() * 3.5
		var door: Voyage.DeckSimulation.Door = deck.doors[edge]
		draw_line(center - tangent, center + tangent, Color("#547883") if door.openness > 0.95 else Color("#cd9c6b"), 2.0)
	for tile: Vector2i in deck.module_cells:
		var at := origin + (Vector2(tile) + Vector2.ONE * 0.45) * cell_size
		if deck.emp_time(tile) > 0.0 or deck.hacked(tile):
			_sprite(EMP_SPARK, at, 9.0)
		elif deck.hull.condition(tile) < 1.0:
			_sprite(ROOM_DAMAGE, at, 9.0)
		elif tile == deck.reactor_tile:
			_sprite(REACTOR, at, 7.0)
		else:
			draw_rect(Rect2(at - Vector2.ONE * 2.5, Vector2.ONE * 5.0), Color("#7291a6"), false)
	for member in deck.crew:
		if member.health <= 0.0:
			continue
		var color := member.color.lerp(Color("#ff766f"), 1.0 - member.health_ratio())
		draw_circle(origin + (member.position + Vector2.ONE * 0.45) * cell_size, 2.8, color)


func _sprite(texture: Texture2D, center: Vector2, longest: float, tint := Color.WHITE) -> void:
	if texture == null:
		return
	var size := texture.get_size()
	var extent := size * (longest / maxf(size.x, size.y))
	draw_texture_rect(texture, Rect2(center - extent * 0.5, extent), false, tint)


func _text(value: String, at: Vector2, height: int, tint: Color) -> void:
	draw_string(_font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, height, tint)
