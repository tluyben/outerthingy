extends Area3D
class_name Pickup

# A floating, glowing collectible. kind decides the effect on touch:
#   CARD   -> grants the HQ access card
#   HEALTH -> restores health
#   AMMO   -> adds ammo
# Set `kind` (and `amount`) before adding to the tree.

enum Kind { CARD, HEALTH, AMMO }

@export var kind: int = Kind.HEALTH
@export var amount: int = 35

var _spin: Node3D
var _t: float = 0.0
var _base_y: float = 0.0
var _taken: bool = false

func _ready() -> void:
	collision_layer = 0
	collision_mask = 2          # detect the player (layer 2)
	monitoring = true
	_base_y = position.y
	_build_visual()
	body_entered.connect(_on_body_entered)

func _build_visual() -> void:
	_spin = Node3D.new()
	add_child(_spin)

	var col: Color
	var label_text: String
	var size: Vector3
	match kind:
		Kind.CARD:
			col = Color(0.35, 0.72, 1.0)
			label_text = "ACCESS CARD"
			size = Vector3(0.7, 0.45, 0.06)
		Kind.HEALTH:
			col = Color(1.0, 0.32, 0.32)
			label_text = "RATION"
			size = Vector3(0.5, 0.5, 0.5)
		_:
			col = Color(1.0, 0.82, 0.3)
			label_text = "AMMO"
			size = Vector3(0.6, 0.42, 0.42)

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 1.7
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spin.add_child(mi)

	if kind == Kind.HEALTH:
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = Color(1, 1, 1)
		cmat.emission_enabled = true
		cmat.emission = Color(1, 1, 1)
		cmat.emission_energy_multiplier = 1.4
		var v := MeshInstance3D.new()
		var vb := BoxMesh.new()
		vb.size = Vector3(0.14, 0.36, 0.54)
		v.mesh = vb
		v.material_override = cmat
		_spin.add_child(v)
		var hbar := MeshInstance3D.new()
		var hb := BoxMesh.new()
		hb.size = Vector3(0.36, 0.14, 0.54)
		hbar.mesh = hb
		hbar.material_override = cmat
		_spin.add_child(hbar)

	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 1.7
	l.omni_range = 4.5
	l.shadow_enabled = false
	add_child(l)

	var lbl := Label3D.new()
	lbl.text = label_text
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.font_size = 72
	lbl.pixel_size = 0.011
	lbl.outline_size = 16
	lbl.modulate = col
	lbl.position.y = 0.95
	add_child(lbl)

	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 1.1
	cs.shape = sp
	add_child(cs)

func _process(delta: float) -> void:
	_t += delta
	if _spin:
		_spin.rotation.y += delta * 1.6
	position.y = _base_y + sin(_t * 2.0) * 0.12

func _on_body_entered(body: Node) -> void:
	if _taken or not body.is_in_group("player"):
		return
	_taken = true
	match kind:
		Kind.CARD:
			GameManager.collect_keycard()
			GameManager.toast("ACCESS CARD acquired")
			_play("res://assets/audio/sfx/pickup/pickup_keycard.mp3")
		Kind.HEALTH:
			GameManager.heal(amount)
			GameManager.toast("+%d Health" % amount)
			_play("res://assets/audio/sfx/pickup/pickup_pickup.mp3")
		_:
			GameManager.add_ammo(amount)
			GameManager.toast("+%d Ammo" % amount)
			_play("res://assets/audio/sfx/pickup/pickup_pickup.mp3")
	queue_free()

func _play(path: String) -> void:
	if AudioManager:
		var s = load(path)
		if s:
			AudioManager.play_sfx(s, -3.0)
