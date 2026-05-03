extends Camera3D

@export var target: Node3D

const FOLLOW_SPEED = 5

func _process(delta):
	if target:
		var target_position = target.global_transform.origin + Vector3(0, 2, -5)
		global_transform.origin = global_transform.origin.lerp(target_position, FOLLOW_SPEED * delta)
