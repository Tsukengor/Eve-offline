extends Node

const Profile = preload("res://flight/weapon_profile.gd")
const Physics = preload("res://flight/ship_physics.gd")
const Deck = preload("res://deck/deck_simulation.gd")

@export var sprite: Texture2D
@export var travel_speed := 510.0
@export var lifetime := 3.0
@export var sprite_size := 20.0

var hostile := false
var channel_time := -1.0
var automated := false
var damage := 0.0
var breach_chance := 0.0
var crew_damage := 0.0
var position := Vector2.ZERO
var velocity := Vector2.ZERO
var remaining := 0.0
var profile: Profile
var shooter: Physics.Body
var mount := Vector2.ZERO
var aim_offset := 0.0
var target_body: Physics.Body
var guidance_disabled := false
var angle := 0.0
var reach := 0.0
var end := Vector2.ZERO
var blast_time := 0.0
var affected: Dictionary[Physics.Body, bool] = {}
var contact_body: Physics.Body
var contact_tile := Deck.INVALID_CELL
var beam_tick_elapsed := 0.0
var beam_blocked := false
var penetrated: Dictionary[Physics.Body, Dictionary] = {}
var penetration_left := 0
var contact_field := false
var contact_time := 0.0
var launch_delay := 0.0
var bounced := false
var fork_end := Vector2.ZERO
var fork_blocked := false
var pulse_age := 0.0
var pending: Array[Dictionary] = []
var attached: Physics.Body
var attachment := Vector2.ZERO
var final_target
var final_tile := Deck.INVALID_CELL
var final_side := Vector2.ZERO


func launch(origin: Vector2, direction: Vector2) -> void:
	position = origin
	velocity = direction.normalized() * travel_speed
	remaining = lifetime


func advance(delta: float) -> void:
	position += velocity * minf(delta, remaining)
	remaining = maxf(0.0, remaining - delta)



func disable_guidance() -> void:
	target_body = null
	guidance_disabled = true
