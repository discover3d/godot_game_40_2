extends CharacterBody3D

@onready var head = $head
@onready var camera = $head/camera

const WALK_SPEED = 10
const SPRINT_AMPLIFIER = 2
const SPRINT_SPEED = WALK_SPEED * SPRINT_AMPLIFIER
const DEPLETION_COEF = 25
const RESTORATION_COEF = 5
const MAX_STAMINA = 100.0
var stamina = MAX_STAMINA
var speed = WALK_SPEED

const FOV_CHANGE = 1.5
const BASE_FOV = 75.0

const JUMP_VELOCITY = 10
const GRAVITY = 9.8 * 3

const SENSITIVITY = 0.005

const BOB_FREQ = 2.4
const BOB_AMP = 0.05
var t_bob = 0.0

func _ready():
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _unhandled_input(event):
	if event is InputEventMouseMotion:
		head.rotate_y(-event.relative.x * SENSITIVITY)
		camera.rotate_x(-event.relative.y * SENSITIVITY)
		camera.rotation.x = clamp(camera.rotation.x, deg_to_rad(-90), deg_to_rad(60))

func _physics_process(delta):
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY
	
	if Input.is_action_pressed("sprint"):
		if stamina > 0:
			speed = SPRINT_SPEED
			stamina -= DEPLETION_COEF * delta
		elif stamina == 0:
			speed = WALK_SPEED
	else:
		speed = WALK_SPEED
		stamina += RESTORATION_COEF * delta
		
	stamina = clamp(stamina, 0, MAX_STAMINA)

	var input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var direction = (head.transform.basis * transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	if is_on_floor():
		if direction:
			velocity.x = direction.x * speed
			velocity.z = direction.z * speed
		else:
			velocity.x = lerp(velocity.x, direction.x * speed, delta * 7.0)
			velocity.z = lerp(velocity.z, direction.z * speed, delta * 7.0)
	else:
		velocity.x = lerp(velocity.x, direction.x * speed, delta * 3.0)
		velocity.z = lerp(velocity.z, direction.z * speed, delta * 3.0)

	t_bob += delta * velocity.length() * float(is_on_floor())
	camera.transform.origin = _headbob(t_bob)
	
	var velocity_clamped = clamp(velocity.length(), 0.5, SPRINT_SPEED * 2)
	var target_fov = BASE_FOV + FOV_CHANGE * velocity_clamped
	camera.fov = lerp(camera.fov, target_fov, delta * 8.0)
	
	move_and_slide()

func _headbob(time) -> Vector3:
	var pos = Vector3.ZERO
	pos.y = sin(time * BOB_FREQ) * BOB_AMP
	pos.x = cos(time * BOB_FREQ / 2) * BOB_AMP
	return pos
