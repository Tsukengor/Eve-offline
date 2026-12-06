extends Control

const PALETTE := [Color("#65e0cd"), Color("#70b8ff"), Color("#ffcf72"), Color("#ff899e"),
	Color("#b5a2ff"), Color("#9add89"), Color("#f49d76"), Color("#cbdaf0")]
const INK := Color("#a8bdd1")
const GRID := Color("#26394f")

var exchange: RefCounted
var day := 1
var days := 30
var percent := false
var _pointer := Vector2.INF
var _font := ThemeDB.fallback_font


func _ready() -> void:
	custom_minimum_size = Vector2(620, 340)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_exited.connect(func() -> void:
		_pointer = Vector2.INF
		queue_redraw())


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_pointer = event.position
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#0c1726"))
	if exchange == null:
		return
	var last := maxi(day, 2)
	var first := maxi(1, last - days + 1)
	var plot := Rect2(48, 23, size.x - 68, size.y - 63)
	var curves: Array[Dictionary] = []
	var minimum := INF
	var maximum := -INF
	for index: int in exchange.tracked:
		var company: Dictionary = exchange.companies[index]
		var line := PackedVector2Array()
		var base := 0.0
		for point: Array in company.history:
			if int(point[0]) < first:
				continue
			if base == 0.0:
				base = point[1]
			var value: float = (float(point[1]) / base - 1.0) * 100.0 if percent else float(point[1])
			line.append(Vector2(point[0], value))
			minimum = minf(minimum, value)
			maximum = maxf(maximum, value)
		if not line.is_empty():
			curves.append({"index": index, "line": line})
	if curves.is_empty():
		_print("Выберите бумаги в списке слева", Vector2(28, 54), 16, INK)
		return
	var pad := maxf((maximum - minimum) * 0.08, 1.0)
	minimum -= pad
	maximum += pad
	for line in range(5):
		var ratio := float(line) / 4.0
		var y := lerpf(plot.end.y, plot.position.y, ratio)
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), GRID)
		var value := lerpf(minimum, maximum, ratio)
		_print("%.1f%%" % value if percent else "%.0f" % value, Vector2(5, y + 4), 11, INK)
	for index in range(5):
		var fraction := float(index) / 4.0
		var x := lerpf(plot.position.x, plot.end.x, fraction)
		draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), GRID)
		_print(str(roundi(lerpf(first, last, fraction))), Vector2(x - 7, plot.end.y + 17), 11, INK)
	_print("ИГРОВОЙ ДЕНЬ", Vector2(plot.position.x, size.y - 5), 10, INK)
	for curve in curves:
		var path := PackedVector2Array()
		for value: Vector2 in curve.line:
			var x := lerpf(plot.position.x, plot.end.x, inverse_lerp(first, last, value.x))
			var y := lerpf(plot.end.y, plot.position.y, inverse_lerp(minimum, maximum, value.y))
			path.append(Vector2(x, y))
		var color: Color = PALETTE[curve.index % PALETTE.size()]
		if path.size() > 1:
			draw_polyline(path, color, 2.2, true)
		draw_circle(path[-1], 3.2, color, true, -1.0, true)
	if plot.has_point(_pointer):
		var date := roundi(lerpf(first, last, inverse_lerp(plot.position.x, plot.end.x, _pointer.x)))
		var x := lerpf(plot.position.x, plot.end.x, inverse_lerp(first, last, date))
		draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), INK)
		var tooltip := Vector2(clampf(x + 9.0, plot.position.x, plot.end.x - 116.0), plot.position.y + 20)
		draw_rect(Rect2(tooltip - Vector2(6, 15), Vector2(108, 25 + curves.size() * 17)), Color("#16273b"))
		_print("День %d" % date, tooltip, 12, INK)
		for index in curves.size():
			var curve: Dictionary = curves[index]
			for point: Vector2 in curve.line:
				if roundi(point.x) == date:
					var item: Dictionary = exchange.companies[curve.index]
					_print("%s  %s" % [item.ticker, "%.1f%%" % point.y if percent else "%.0f \uE000" % point.y],
						tooltip + Vector2(0, 17 * (index + 1)), 11, PALETTE[curve.index % PALETTE.size()])
					break


func _print(value: String, point: Vector2, height: int, color: Color) -> void:
	draw_string(_font, point, value, HORIZONTAL_ALIGNMENT_LEFT, -1, height, color)
