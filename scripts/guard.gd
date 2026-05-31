extends CharacterBody3D
class_name Guard

# Patrolling guard with a vision cone, gradual detection, and a
# patrol / suspicious / alert behaviour driven by the GameManager alert loop.

enum State { PATROL, SUSPICIOUS, ALERT }

@export var walk_speed: float = 2.1
@export var investigate_speed: float = 3.0
@export var chase_speed: float = 4.6
@export var view_range: float = 17.0
@export var view_fov_deg: float = 100.0
@export var gravity: float = 22.0
@export var capture_range: float = 2.3
@export var shoot_range: float = 19.0
@export var fire_interval: float = 0.85
@export var fire_damage: int = 8

const S_GUNSHOT = preload("res://assets/audio/sfx/weapon/weapon_gunshot.mp3")
const S_TAKEDOWN = preload("res://assets/audio/sfx/player/player_takedown.mp3")
const TAKEDOWN_RANGE := 2.3

var patrol_points: Array = []
var _fire_t: float = 0.6
var _dead: bool = false
var _takedown_ready: bool = false
var _td_label: Label3D

var _state: int = State.PATROL
var _detection: float = 0.0
var _player: Node3D = null
var _nav: NavigationAgent3D
var _anim: AnimationPlayer = null
var _mesh_root: Node3D
var _fan: MeshInstance3D
var _fan_mat: StandardMaterial3D
var _marker: Label3D
var _eye_h: float = 1.6

var _patrol_idx: int = 0
var _pause_timer: float = 0.0
var _last_seen: Vector3 = Vector3.ZERO
var _ready_done: bool = false

const DET_SUSPECT := 0.4
const DET_SPOTTED := 1.0
const COL_CALM := Color(0.35, 0.9, 0.45, 0.13)
const COL_SUSPECT := Color(0.96, 0.82, 0.22, 0.18)
const COL_ALERT := Color(0.96, 0.22, 0.16, 0.24)

func _ready() -> void:
	collision_layer = 4      # Guards
	collision_mask = 1       # collide only with environment

	# Collision capsule
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.8
	capsule.radius = 0.4
	var col := CollisionShape3D.new()
	col.shape = capsule
	col.position.y = 0.9
	add_child(col)

	# Navigation
	_nav = NavigationAgent3D.new()
	_nav.path_desired_distance = 0.6
	_nav.target_desired_distance = 1.0
	_nav.avoidance_enabled = false
	_nav.radius = 0.4
	add_child(_nav)

	# Mesh root + model
	_mesh_root = Node3D.new()
	_mesh_root.name = "MeshRoot"
	add_child(_mesh_root)
	_load_model()

	# Vision fan + marker
	_build_vision_fan()
	_build_marker()

	add_to_group("guards")

	# Wait for navigation map + player to be ready.
	await get_tree().physics_frame
	_player = get_tree().get_first_node_in_group("player")
	if patrol_points.size() > 0:
		_nav.target_position = patrol_points[0]
	_ready_done = true

func _load_model() -> void:
	var scene = load("res://assets/characters/guard/guard.glb")
	if scene:
		var model = scene.instantiate()
		_mesh_root.add_child(model)
		# Scale to height, then ground the model's feet to THIS body's origin
		# (the guard spawns at terrain height, not world 0).
		ModelUtils.scale_to_height(model, 1.85)
		ModelUtils.ground_model(model, global_position.y)
		var ap := AnimationPlayer.new()
		ap.name = "AnimationPlayer"
		model.add_child(ap)
		var lib = load("res://assets/characters/guard/guard_animations.tres")
		if lib:
			ap.add_animation_library("", lib)
			ModelUtils.set_animation_loops(ap)
			if ap.has_animation("ual1_Idle"):
				ap.play("ual1_Idle")
		_anim = ap
	else:
		# Fallback: simple capsule so the game still runs.
		var mi := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.height = 1.8
		cm.radius = 0.4
		mi.mesh = cm
		mi.position.y = 0.9
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.3, 0.34, 0.24)
		mi.material_override = m
		_mesh_root.add_child(mi)

func _build_vision_fan() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 18
	var half := deg_to_rad(view_fov_deg * 0.5)
	var r := view_range
	for i in segments:
		var a0: float = lerpf(-half, half, float(i) / float(segments))
		var a1: float = lerpf(-half, half, float(i + 1) / float(segments))
		var p0 := Vector3(sin(a0), 0.0, -cos(a0)) * r
		var p1 := Vector3(sin(a1), 0.0, -cos(a1)) * r
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(p0)
		st.add_vertex(p1)
	var mesh := st.commit()
	_fan = MeshInstance3D.new()
	_fan.mesh = mesh
	_fan.position.y = 0.08
	_fan_mat = StandardMaterial3D.new()
	_fan_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fan_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fan_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_fan_mat.albedo_color = COL_CALM
	_fan.material_override = _fan_mat
	_fan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_fan)

func _build_marker() -> void:
	_marker = Label3D.new()
	_marker.text = ""
	_marker.font_size = 120
	_marker.pixel_size = 0.007
	_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_marker.no_depth_test = true
	_marker.outline_size = 18
	_marker.modulate = Color(1, 1, 1)
	_marker.position.y = 2.4
	_marker.visible = false
	add_child(_marker)

	_td_label = Label3D.new()
	_td_label.text = "[ E ]  TAKEDOWN"
	_td_label.font_size = 80
	_td_label.pixel_size = 0.01
	_td_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_td_label.no_depth_test = true
	_td_label.outline_size = 18
	_td_label.modulate = Color(0.5, 1.0, 0.55)
	_td_label.position.y = 2.1
	_td_label.visible = false
	add_child(_td_label)

func _physics_process(delta: float) -> void:
	if _dead:
		return

	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0

	if not _ready_done:
		move_and_slide()
		return

	# --- sense ---
	var sensed := _sense()
	var visible: bool = sensed["visible"]
	var heard: bool = sensed["heard"]
	if visible:
		_detection += (0.55 + 0.9 * float(sensed["strength"])) * delta
		_last_seen = _player.global_position
	elif heard:
		_detection += 0.35 * delta
		if is_instance_valid(_player):
			_last_seen = _player.global_position
	else:
		_detection -= 0.45 * delta
	_detection = clampf(_detection, 0.0, 1.0)
	GameManager.report_detection(_detection, visible)

	# --- decide state ---
	_update_state(visible)
	_update_takedown_ready()

	# --- act ---
	match _state:
		State.PATROL:
			_do_patrol(delta)
		State.SUSPICIOUS:
			_do_investigate(delta)
		State.ALERT:
			_do_alert(delta, visible)

	_update_visuals()
	move_and_slide()

func _update_state(visible: bool) -> void:
	# React to the base-wide alarm even if this guard hasn't seen anything.
	if GameManager.is_alarmed():
		if _state != State.ALERT:
			_state = State.ALERT
		return

	if _detection >= DET_SPOTTED and is_instance_valid(_player):
		_state = State.ALERT
		GameManager.raise_alarm(_player.global_position)
	elif _detection >= DET_SUSPECT:
		if _state == State.PATROL:
			_state = State.SUSPICIOUS
		GameManager.raise_caution(_last_seen)
	else:
		# Detection faded and no global alarm → resume patrol.
		if _state != State.PATROL and GameManager.alert_level == GameManager.ALERT_CLEAR:
			_state = State.PATROL
			if patrol_points.size() > 0:
				_nav.target_position = patrol_points[_patrol_idx]

func _do_patrol(delta: float) -> void:
	if patrol_points.size() == 0:
		_stop(delta)
		_play("ual1_Idle")
		return
	if _pause_timer > 0.0:
		_pause_timer -= delta
		_stop(delta)
		_play("ual1_Idle_LookAround")
		return
	var target: Vector3 = patrol_points[_patrol_idx]
	if global_position.distance_to(target) < 1.6:
		_patrol_idx = (_patrol_idx + 1) % patrol_points.size()
		_nav.target_position = patrol_points[_patrol_idx]
		_pause_timer = randf_range(1.2, 2.4)
		return
	_move_to(target, walk_speed, delta)
	_play("ual1_Walk")

func _do_investigate(delta: float) -> void:
	var target: Vector3 = GameManager.last_known_position if GameManager.has_last_known else _last_seen
	if global_position.distance_to(target) < 1.6:
		_stop(delta)
		_play("ual1_Idle_LookAround")
		# slowly rotate to scan
		rotation.y += 0.8 * delta
	else:
		_move_to(target, investigate_speed, delta)
		_play("ual1_Walk")

func _do_alert(delta: float, visible: bool) -> void:
	var target: Vector3 = _last_seen
	if visible and is_instance_valid(_player):
		target = _player.global_position
	elif GameManager.has_last_known:
		target = GameManager.last_known_position

	# Capture (cornered) and ranged fire
	if visible and is_instance_valid(_player):
		var pdist := global_position.distance_to(_player.global_position)
		if pdist < capture_range:
			GameManager.fail_mission()
		elif pdist < shoot_range:
			_fire_t -= delta
			if _fire_t <= 0.0:
				_fire_t = fire_interval
				GameManager.damage(fire_damage)
				_gunshot()
		else:
			_fire_t = 0.4
	else:
		_fire_t = 0.5

	if global_position.distance_to(target) < 1.4:
		_stop(delta)
		_play("ual1_Idle_LookAround")
		rotation.y += 1.2 * delta
	else:
		_move_to(target, chase_speed, delta)
		_play("ual1_Sprint")

# --- helpers ---
func _sense() -> Dictionary:
	var result := {"visible": false, "strength": 0.0, "heard": false}
	if not is_instance_valid(_player):
		return result
	var eye := to_global(Vector3(0, _eye_h, 0))
	var target := _player.global_position + Vector3(0, 1.0, 0)
	var to := target - eye
	var dist := to.length()

	var crouching := bool(_player.get("is_crouching"))
	var noise := float(_player.get("noise_level"))

	# Hearing — loud movement nearby draws attention even outside the cone.
	if noise > 0.5 and dist < 17.0 * noise:
		result["heard"] = true

	var range_eff: float = view_range * (0.55 if crouching else 1.0)
	if dist > range_eff:
		return result

	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	var flat_to := Vector3(to.x, 0.0, to.z)
	if fwd.length() < 0.01 or flat_to.length() < 0.01:
		return result
	fwd = fwd.normalized()
	var ang := rad_to_deg(fwd.angle_to(flat_to.normalized()))
	if ang > view_fov_deg * 0.5:
		return result

	if not _has_line_of_sight(eye, target):
		return result

	var dn: float = 1.0 - dist / range_eff
	var an: float = 1.0 - ang / (view_fov_deg * 0.5)
	result["visible"] = true
	result["strength"] = clampf(0.3 + 0.7 * dn * an, 0.0, 1.0)
	return result

func _has_line_of_sight(from: Vector3, to: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collision_mask = 1 | 2   # environment + player
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return true
	var c = hit.get("collider")
	return c == _player or (c and c.is_in_group("player"))

func _move_to(target: Vector3, speed: float, delta: float) -> void:
	_nav.target_position = target
	if _nav.is_navigation_finished():
		_stop(delta)
		return
	var next := _nav.get_next_path_position()
	var dir := next - global_position
	dir.y = 0.0
	if dir.length() > 0.05:
		dir = dir.normalized()
		velocity.x = move_toward(velocity.x, dir.x * speed, 25.0 * delta)
		velocity.z = move_toward(velocity.z, dir.z * speed, 25.0 * delta)
		_face_dir(dir, delta)
	else:
		_stop(delta)

func _stop(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 30.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 30.0 * delta)

func _face_dir(dir: Vector3, delta: float) -> void:
	var target_yaw := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, 8.0 * delta)

func _play(anim_name: String) -> void:
	if _anim == null:
		return
	if not _anim.has_animation(anim_name):
		return
	if _anim.current_animation != anim_name:
		_anim.play(anim_name, 0.2)

func _gunshot() -> void:
	if AudioManager and S_GUNSHOT:
		AudioManager.play_sfx(S_GUNSHOT, -7.0, 0.08)

# --- Silent takedown ---
# A guard is takedownable when it is unaware (not in ALERT) and the player is
# close and standing behind it.
func _update_takedown_ready() -> void:
	_takedown_ready = false
	if _dead or _state == State.ALERT or not is_instance_valid(_player):
		if _td_label:
			_td_label.visible = false
		return
	var to := _player.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	if dist > TAKEDOWN_RANGE or dist < 0.05:
		if _td_label:
			_td_label.visible = false
		return
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		return
	# Player is behind the guard when the guard faces away from them.
	var dot := fwd.normalized().dot(to.normalized())
	_takedown_ready = dot < -0.15
	if _td_label:
		_td_label.visible = _takedown_ready

func is_takedown_ready() -> bool:
	return _takedown_ready and not _dead

func take_down() -> void:
	if _dead:
		return
	_dead = true
	_takedown_ready = false
	remove_from_group("guards")
	velocity = Vector3.ZERO
	if _fan:
		_fan.visible = false
	if _marker:
		_marker.visible = false
	if _td_label:
		_td_label.visible = false
	# Disable collision + sensing so the downed body is inert.
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	if _nav:
		_nav.set_deferred("avoidance_enabled", false)
	if _anim and _anim.has_animation("ual1_Death01"):
		_anim.play("ual1_Death01", 0.15)
	if AudioManager and S_TAKEDOWN:
		AudioManager.play_sfx(S_TAKEDOWN, -3.0)

func _update_visuals() -> void:
	if _fan_mat:
		match _state:
			State.PATROL:
				_fan_mat.albedo_color = COL_CALM
			State.SUSPICIOUS:
				_fan_mat.albedo_color = COL_SUSPECT
			State.ALERT:
				_fan_mat.albedo_color = COL_ALERT
	if _marker:
		match _state:
			State.PATROL:
				_marker.visible = false
			State.SUSPICIOUS:
				_marker.visible = true
				_marker.text = "?"
				_marker.modulate = Color(1.0, 0.85, 0.2)
			State.ALERT:
				_marker.visible = true
				_marker.text = "!"
				_marker.modulate = Color(1.0, 0.25, 0.2)
