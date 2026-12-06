extends Node2D

const Voyage = preload("res://flight/voyage_state.gd")
const TEXT := Color("#dcecf8")
const TRACK := Color("#223951")
const BLUE := Color("#4aa9ff")
const RED := Color("#ef6977")
const YELLOW := Color("#ffcd68")
const READY := Color("#6de4cd")
const OFFLINE := Color("#758292")

var voyage: Voyage
var show_speed := true
var _font := ThemeDB.fallback_font
@onready var _settings = get_node("/root/GameSettings")
var _plate := _backplate()


func _draw() -> void:
	if voyage == null or voyage.deck == null:
		return
	var shield := voyage.body.shield
	var frame := Rect2(15, 617, 404, 94)
	draw_style_box(_plate, frame)
	_meter("ЩИТ", shield.charge / maxf(1.0, shield.capacity), 632, BLUE)
	_meter("КОРПУС", voyage.deck.hull.integrity / Voyage.DeckSimulation.Hull.HULL_MAX, 657, RED)
	_meter("ЭНЕРГИЯ", voyage.deck.power.energy / Voyage.DeckSimulation.ShipPower.CAPACITY, 682, YELLOW)
	_draw_cycle(Vector2(369, 664))
	if show_speed:
		var speed := str(roundi(voyage.velocity.length()))
		var width := _font.get_string_size(speed, HORIZONTAL_ALIGNMENT_LEFT, -1, _settings.text_size(38)).x
		draw_string(_font, Vector2(1096 - width, 677), speed,
			HORIZONTAL_ALIGNMENT_LEFT, -1, _settings.text_size(38), Color(TEXT, 0.62))
		draw_string(_font, Vector2(1055, 697), "ЕД/С", HORIZONTAL_ALIGNMENT_LEFT, -1, _settings.text_size(13), Color(TEXT, 0.48))


func _backplate() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.044, 0.090, 0.145, 0.88)
	style.border_color = Color("#365674")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	return style


func _meter(title: String, fraction: float, y: float, tint: Color) -> void:
	draw_string(_font, Vector2(28, y + 11), title, HORIZONTAL_ALIGNMENT_LEFT, -1, _settings.text_size(12), TEXT)
	var fill := clampf(fraction, 0.0, 1.0) * 221.0
	for index in 12:
		var offset := index * (221.0 / 12)
		var bar := Rect2(103 + offset, y + 3, 16.4, 8)
		draw_rect(bar, TRACK)
		bar.size.x = clampf(fill - offset, 0.0, bar.size.x)
		if bar.size.x > 0.0:
			draw_rect(bar, tint)


func _draw_cycle(at: Vector2) -> void:
	var cycle := voyage.weapon_cycle()
	var color := OFFLINE if cycle < 0.0 else READY
	draw_circle(at, 30, Color("#162a3d"), true, -1.0, true)
	draw_arc(at, 29, 0.0, TAU, 48, TRACK, 3.0, true)
	if cycle >= 0.0:
		draw_circle(at, 26.0, Color(color, 0.06 + cycle * 0.10), true, -1.0, true)
		if cycle > 0.0:
			draw_arc(at, 29, -PI * 0.5, TAU * cycle - PI * 0.5, 48, color, 3.0, true)
	else:
		draw_arc(at, 29, 0.0, TAU, 48, OFFLINE, 2.0, true)
	var label := "ГОТОВ" if cycle >= 1.0 else ("×" if cycle < 0.0 else "· · ·")
	var width := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, _settings.text_size(10)).x
	draw_string(_font, at + Vector2(-width * 0.5, 4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, _settings.text_size(10), color)
