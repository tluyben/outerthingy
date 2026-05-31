extends CharacterBody3D
class_name Player

# First-person infiltrator controller for OUTER HEAVEN.
# Walk / sprint / crouch-sneak with mouse look. Built entirely in code so it can
# be spawned by the world generator. Web pointer-lock handled via click-to-capture.

@export var walk_speed: float = 3.2
@export var sprint_speed: float = 6.2
@export var crouch_speed: float = 1.7
@export var jump_velocity: float = 5.0
@export var gravity: float = 22.0
@export var mouse_sensitivity: float = 0.0022

const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.05
const STAND_EYE := 1.62
const CROUCH_EYE := 0.95
const RADIUS := 0.34

var camera: Camera3D
var weapon_holder: Node3D
var _capsule: CapsuleShape3D
var _col: CollisionShape3D

var look_rotation: Vector2 = Vector2.ZERO
var is_crouching: bool = false
var _target_height: float = STAND_HEIGHT
var _target_eye: float = STAND_EYE
var _bob_time: float = 0.0

# Stealth: how loud the player currently is (0..1). Read by guards in Phase 2.
var noise_level: float = 0.0

func _ready() -> void:
	add_to_group("player")

	# --- Camera FIRST so a failure later never leaves a black screen ---
	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.near = 0.01
	camera.far = 600.0
	camera.fov = 74.0
	camera.position = Vector3(0, STAND_EYE, 0)
	add_child(camera)
	camera.make_current()

	weapon_holder = Node3D.new()
	weapon_holder.name = "WeaponHolder"
	camera.add_child(weapon_holder)

	# --- Collision capsule ---
	_capsule = CapsuleShape3D.new()
	_capsule.height = STAND_HEIGHT
	_capsule.radius = RADIUS
	_col = CollisionShape3D.new()
	_col.shape = _capsule
	_col.position.y = STAND_HEIGHT * 0.5
	add_child(_col)

	collision_layer = 2          # Player
	collision_mask = 1           # collide with environment

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look_rotation.x -= event.relative.y * mouse_sensitivity
		look_rotation.y -= event.relative.x * mouse_sensitivity
		look_rotation.x = clamp(look_rotation.x, -1.45, 1.45)
		rotation.y = look_rotation.y
		if camera:
			camera.rotation.x = look_rotation.x

	if event.is_action_pressed("pause"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _physics_process(delta: float) -> void:
	# Silent takedown — press interact while behind an unaware guard.
	if Input.is_action_just_pressed("interact"):
		_try_takedown()

	# Crouch toggle-by-hold
	is_crouching = Input.is_action_pressed("crouch")
	_target_height = CROUCH_HEIGHT if is_crouching else STAND_HEIGHT
	_target_eye = CROUCH_EYE if is_crouching else STAND_EYE

	# Smoothly resize the capsule + eye height
	if _capsule:
		_capsule.height = lerpf(_capsule.height, _target_height, 12.0 * delta)
		if _col:
			_col.position.y = _capsule.height * 0.5
	if camera:
		camera.position.y = lerpf(camera.position.y, _target_eye, 12.0 * delta)

	# Gravity
	if not is_on_floor():
		velocity.y -= gravity * delta

	# Jump (not while crouching)
	if Input.is_action_just_pressed("jump") and is_on_floor() and not is_crouching:
		velocity.y = jump_velocity

	# Movement
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()

	var sprinting := Input.is_action_pressed("sprint") and not is_crouching
	var speed: float = crouch_speed if is_crouching else (sprint_speed if sprinting else walk_speed)

	if direction.length() > 0.01:
		velocity.x = move_toward(velocity.x, direction.x * speed, 40.0 * delta)
		velocity.z = move_toward(velocity.z, direction.z * speed, 40.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 50.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 50.0 * delta)

	move_and_slide()

	# Noise model for stealth: crouching is near-silent, sprinting is loud.
	var planar := Vector2(velocity.x, velocity.z).length()
	var moving := planar > 0.4 and is_on_floor()
	if not moving:
		noise_level = move_toward(noise_level, 0.0, 2.0 * delta)
	elif is_crouching:
		noise_level = move_toward(noise_level, 0.12, 3.0 * delta)
	elif sprinting:
		noise_level = move_toward(noise_level, 1.0, 3.0 * delta)
	else:
		noise_level = move_toward(noise_level, 0.45, 3.0 * delta)

	# Head bob
	if moving:
		var bob_speed: float = 7.0 if is_crouching else (13.0 if sprinting else 10.0)
		var bob_amt: float = 0.018 if is_crouching else 0.035
		_bob_time += delta * bob_speed
		if camera:
			camera.position.y = lerpf(camera.position.y, _target_eye, 12.0 * delta) + sin(_bob_time) * bob_amt
	else:
		_bob_time = 0.0

# Eliminate the nearest guard that is currently takedown-ready (behind + unaware).
func _try_takedown() -> void:
	var best: Node = null
	var best_d: float = 999.0
	for g in get_tree().get_nodes_in_group("guards"):
		if g.has_method("is_takedown_ready") and g.is_takedown_ready():
			var d: float = global_position.distance_to(g.global_position)
			if d < best_d:
				best_d = d
				best = g
	if best and best.has_method("take_down"):
		best.take_down()
		if Engine.has_singleton("GameManager") or get_node_or_null("/root/GameManager"):
			GameManager.toast("Guard neutralized")
