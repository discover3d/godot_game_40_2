extends Area3D

signal collected

const HOVER_HEIGHT = 1.0
const HOVER_SPEED = 5.0
const SPIN_SPEED = 180.0

var initial_position : Vector3

func _ready():
	initial_position = global_transform.origin

func _process(delta):
	var hover_offset = abs(sin(HOVER_SPEED * Time.get_ticks_msec() / 1000.0) * HOVER_HEIGHT)
	global_transform.origin.y = initial_position.y + hover_offset
	rotate_y(SPIN_SPEED * delta * deg_to_rad(1))

func _on_body_entered(body):
	if body is CharacterBody3D:
		collected.emit()
		queue_free()
