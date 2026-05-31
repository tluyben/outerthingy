extends Node3D
class_name Mission

# Sabotage objective for OUTER HEAVEN:
#   1. FIND the access card (the HQ is sealed without it).
#   2. INFILTRATE — reach the command HQ and hold [E] to plant the charge.
#   3. Planting arms the charge and trips the base-wide alarm.
#   4. EXFILTRATE — escape back through the front gate to win.
# A guiding beacon moves card -> HQ -> gate as you progress.

@export var objective_position: Vector3 = Vector3.ZERO
@export var gate_position: Vector3 = Vector3(0, 0, 40)
@export var card_position: Vector3 = Vector3(-18, 0, -14)

const PLANT_RADIUS := 5.0
const PLANT_TIME := 3.0
const GATE_RADIUS := 6.0

const COL_CARD := Color(0.35, 0.72, 1.0)
const COL_HQ := Color(1.0, 0.72, 0.3)
const COL_GATE := Color(0.4, 1.0, 0.5)

var _player: Node3D = null
var _planted: bool = false
var _plant_t: float = 0.0

var _beacon: Node3D
var _beam_mat: StandardMaterial3D
var _dev_mat: StandardMaterial3D
var _label: Label3D
var _light: OmniLight3D
var _pulse: float = 0.0

func _ready() -> void:
	_build_beacon()
	_set_beacon(card_position, COL_CARD, "ACCESS CARD")
	GameManager.keycard_changed.connect(_on_keycard_changed)
	await get_tree().physics_frame
	_player = get_tree().get_first_node_in_group("player")
	GameManager.set_objective("INFILTRATE — find the base ACCESS CARD")

func _build_beacon() -> void:
	_beacon = Node3D.new()
	add_child(_beacon)

	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.35
	cyl.bottom_radius = 0.35
	cyl.height = 40.0
	beam.mesh = cyl
	beam.position.y = 20.0
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam_mat = StandardMaterial3D.new()
	_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beam_mat.albedo_color = Color(COL_CARD.r, COL_CARD.g, COL_CARD.b, 0.2)
	beam.material_override = _beam_mat
	_beacon.add_child(beam)

	var dev := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.7, 0.7, 0.7)
	dev.mesh = bm
	dev.position.y = 0.5
	_dev_mat = StandardMaterial3D.new()
	_dev_mat.albedo_color = COL_CARD
	_dev_mat.emission_enabled = true
	_dev_mat.emission = COL_CARD
	_dev_mat.emission_energy_multiplier = 2.5
	dev.material_override = _dev_mat
	_beacon.add_child(dev)

	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 120
	_label.pixel_size = 0.016
	_label.outline_size = 24
	_label.position.y = 4.2
	_beacon.add_child(_label)

	_light = OmniLight3D.new()
	_light.light_energy = 2.2
	_light.omni_range = 9.0
	_light.shadow_enabled = false
	_light.position.y = 1.2
	_beacon.add_child(_light)

func _set_beacon(pos: Vector3, col: Color, text: String) -> void:
	if _beacon == null:
		return
	_beacon.position = pos
	if _beam_mat:
		_beam_mat.albedo_color = Color(col.r, col.g, col.b, 0.2)
	if _dev_mat:
		_dev_mat.albedo_color = col
		_dev_mat.emission = col
	if _label:
		_label.text = text
		_label.modulate = col
	if _light:
		_light.light_color = col

func _process(delta: float) -> void:
	if GameManager.won or GameManager.is_failed():
		return
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
		return

	_pulse += delta * 3.0
	var p := 0.5 + 0.5 * sin(_pulse)
	if _dev_mat:
		_dev_mat.emission_energy_multiplier = 1.8 + p * 1.6
	if _light:
		_light.light_energy = 1.6 + p * 1.2

	if _planted:
		if _player.global_position.distance_to(gate_position) < GATE_RADIUS:
			GameManager.win()
		return

	# Not planted yet — the HQ is sealed until the access card is found.
	if not GameManager.has_keycard:
		if _player.global_position.distance_to(objective_position) < PLANT_RADIUS:
			GameManager.set_prompt("HQ sealed — find the ACCESS CARD first")
		else:
			GameManager.set_prompt("")
		return

	var d := _player.global_position.distance_to(objective_position)
	if d < PLANT_RADIUS:
		GameManager.set_prompt("Hold  E  to plant the charge")
		if Input.is_action_pressed("interact"):
			_plant_t += delta
			GameManager.set_plant(clampf(_plant_t / PLANT_TIME, 0.0, 1.0))
			if _plant_t >= PLANT_TIME:
				_on_planted()
		else:
			_decay_plant(delta)
	else:
		GameManager.set_prompt("")
		_decay_plant(delta)

func _decay_plant(delta: float) -> void:
	if _plant_t > 0.0:
		_plant_t = maxf(0.0, _plant_t - delta * 1.5)
		GameManager.set_plant(_plant_t / PLANT_TIME if _plant_t > 0.01 else -1.0)

func _on_keycard_changed(has: bool) -> void:
	if has and not _planted:
		_set_beacon(objective_position, COL_HQ, "OBJECTIVE")
		GameManager.set_objective("INFILTRATE — reach the command HQ and plant the charge")

func _on_planted() -> void:
	_planted = true
	GameManager.charge_planted = true
	GameManager.set_plant(-1.0)
	GameManager.set_prompt("")
	GameManager.set_objective("EXFILTRATE — escape through the front gate!")
	GameManager.raise_alarm(_player.global_position)
	_set_beacon(gate_position, COL_GATE, "ESCAPE")
