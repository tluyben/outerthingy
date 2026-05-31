extends RefCounted
class_name BaseBuilder

# ============================================================================
#  Outer Heaven — hand-designed military base (fixed, non-procedural layout).
#  Builds a clean, grid-aligned compound with detailed textured buildings,
#  lit windows, concrete roads, floodlights, watchtowers, hero set-pieces
#  (radar dish, fuel tanks, helicopter) and cover props.
#  build() returns { "patrol_routes": Array, "objective_position": Vector3 }.
# ============================================================================

const BASE_HALF := 40.0
const WALL_H := 3.8

var structures: Node3D
var pad_y: float = 0.0

# materials
var m_wall: StandardMaterial3D
var m_barracks: StandardMaterial3D
var m_metal: StandardMaterial3D
var m_dark: StandardMaterial3D
var m_window: StandardMaterial3D
var m_road: StandardMaterial3D
var m_line: StandardMaterial3D
var m_crate: StandardMaterial3D
var m_barrel: StandardMaterial3D
var m_sandbag: StandardMaterial3D

func build(p_structures: Node3D, p_pad_y: float) -> Dictionary:
	structures = p_structures
	pad_y = p_pad_y
	_build_materials()

	_ground_apron()
	_roads()
	_perimeter()
	_corner_towers()
	_barracks_row()
	_command_building()
	_fuel_depot()
	_motor_pool()
	_gate_defenses()
	_floodlights()

	return {
		"patrol_routes": _patrol_routes(),
		"objective_position": Vector3(0, pad_y, -25.0),
		"gate_position": Vector3(0, pad_y, BASE_HALF + 2.0),
		"card_position": Vector3(-18.0, pad_y, -14.0),
	}

# ---------------------------------------------------------------- materials
func _mat(c: Color, rough: float = 1.0, emit: float = 0.0, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emit
	return m

func _tex_mat(path: String, world_scale: float, rough: float, metallic: float, tint: Color = Color.WHITE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var t = load(path)
	if t:
		m.albedo_texture = t
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(world_scale, world_scale, world_scale)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.albedo_color = tint
	m.roughness = rough
	m.metallic = metallic
	return m

func _build_materials() -> void:
	m_wall = _tex_mat("res://assets/textures/walls/military_concrete.png", 0.3, 0.9, 0.0, Color(0.86, 0.84, 0.78))
	m_barracks = _tex_mat("res://assets/textures/walls/military_concrete.png", 0.28, 0.88, 0.0, Color(0.7, 0.73, 0.62))
	m_metal = _tex_mat("res://assets/textures/metal/corrugated_metal.png", 0.32, 0.5, 0.4, Color(0.74, 0.77, 0.72))
	m_dark = _mat(Color(0.16, 0.17, 0.15), 0.8, 0.0, 0.2)
	m_window = _mat(Color(1.0, 0.84, 0.5), 0.35, 2.6)
	m_road = _tex_mat("res://assets/textures/walls/military_concrete.png", 0.22, 0.95, 0.0, Color(0.38, 0.39, 0.4))
	m_line = _mat(Color(0.92, 0.86, 0.5), 1.0, 0.4)
	m_crate = _tex_mat("res://assets/textures/wood/crate_wood.png", 0.8, 0.8, 0.0, Color(0.95, 0.92, 0.85))
	m_barrel = _tex_mat("res://assets/textures/metal/painted_drum.png", 0.6, 0.5, 0.4, Color(0.8, 0.85, 0.72))
	m_sandbag = _tex_mat("res://assets/textures/fabric/sandbag_canvas.png", 0.7, 0.95, 0.0, Color(0.92, 0.88, 0.74))

# ---------------------------------------------------------------- primitives
func _box(center: Vector3, size: Vector3, mat: Material, collide: bool = true) -> StaticBody3D:
	var body := StaticBody3D.new()
	if collide:
		body.collision_layer = 1
		body.collision_mask = 0
	body.position = center
	structures.add_child(body)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	body.add_child(mi)
	if collide:
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		col.shape = bs
		body.add_child(col)
	return body

func _slab(center: Vector3, size: Vector3, mat: Material) -> void:
	# Visual-only flat decal (roads, aprons) — no collision.
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = center
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	structures.add_child(mi)

# ---------------------------------------------------------------- ground / roads
func _ground_apron() -> void:
	# Large concrete apron covering the interior so it reads as a paved base.
	_slab(Vector3(0, pad_y + 0.02, 0), Vector3(BASE_HALF * 2.0 - 1.0, 0.06, BASE_HALF * 2.0 - 1.0), m_road)

func _roads() -> void:
	# Brighter main avenues with painted centre dashes on top of the apron.
	var main := _mat(Color(0.46, 0.47, 0.49), 0.95)
	# main road (north-south, x = 0)
	_slab(Vector3(0, pad_y + 0.05, 4.0), Vector3(7.0, 0.05, 70.0), main)
	# cross road (east-west, z = 0)
	_slab(Vector3(0, pad_y + 0.05, 0.0), Vector3(74.0, 0.05, 6.0), main)
	# centre dashes on the main road
	for z in range(-30, 36, 4):
		_slab(Vector3(0, pad_y + 0.075, float(z)), Vector3(0.3, 0.02, 1.8), m_line)

# ---------------------------------------------------------------- perimeter
func _perimeter() -> void:
	var t := 0.7
	var span := BASE_HALF * 2.0
	var y := pad_y + WALL_H * 0.5
	var gate := 4.0
	# North / East / West solid walls
	_wall_run(Vector3(0, y, -BASE_HALF), Vector3(span, WALL_H, t), true)
	_wall_run(Vector3(-BASE_HALF, y, 0), Vector3(t, WALL_H, span), false)
	_wall_run(Vector3(BASE_HALF, y, 0), Vector3(t, WALL_H, span), false)
	# South wall split around the gate
	var seg := BASE_HALF - gate
	_wall_run(Vector3(-(gate + seg * 0.5), y, BASE_HALF), Vector3(seg, WALL_H, t), true)
	_wall_run(Vector3(gate + seg * 0.5, y, BASE_HALF), Vector3(seg, WALL_H, t), true)
	# Gatehouse posts + lintel
	for sx in [-gate, gate]:
		_box(Vector3(sx, pad_y + (WALL_H + 0.8) * 0.5, BASE_HALF), Vector3(1.0, WALL_H + 0.8, 1.0), m_wall)
	_box(Vector3(0, pad_y + WALL_H + 0.4, BASE_HALF), Vector3(gate * 2.0 + 1.4, 0.8, 1.0), m_wall)
	_box(Vector3(0, pad_y + WALL_H + 1.1, BASE_HALF), Vector3(gate * 2.0 + 2.0, 0.5, 1.2), m_metal)

func _wall_run(center: Vector3, size: Vector3, along_x: bool) -> void:
	_box(center, size, m_wall)
	# Coping cap
	var cap := size
	if along_x:
		cap = Vector3(size.x, 0.25, size.z + 0.25)
	else:
		cap = Vector3(size.x + 0.25, 0.25, size.z)
	_box(center + Vector3(0, size.y * 0.5 + 0.12, 0), cap, m_dark, false)
	# Pilasters every ~8m
	var length: float = size.x if along_x else size.z
	var count := int(length / 8.0)
	for i in range(count + 1):
		var f: float = (float(i) / float(max(count, 1))) - 0.5
		var off := Vector3((length * f) if along_x else 0.0, 0.0, 0.0 if along_x else (length * f))
		_box(center + off + Vector3(0, 0.3, 0), Vector3(0.9, size.y + 0.6, 0.9), m_wall, false)

# ---------------------------------------------------------------- towers
func _corner_towers() -> void:
	var c := BASE_HALF - 2.0
	for corner in [Vector3(-c, pad_y, -c), Vector3(c, pad_y, -c), Vector3(-c, pad_y, c), Vector3(c, pad_y, c)]:
		_tower(corner)

func _tower(base: Vector3) -> void:
	var h := 7.0
	# Four legs + cross braces
	for lx in [-1.3, 1.3]:
		for lz in [-1.3, 1.3]:
			_box(base + Vector3(lx, h * 0.5, lz), Vector3(0.4, h, 0.4), m_metal)
	_box(base + Vector3(0, h * 0.45, 0), Vector3(3.2, 0.25, 0.25), m_metal, false)
	_box(base + Vector3(0, h * 0.45, 0), Vector3(0.25, 0.25, 3.2), m_metal, false)
	# Platform + railing + roof
	_box(base + Vector3(0, h + 0.2, 0), Vector3(3.8, 0.4, 3.8), m_metal)
	for r in [Vector3(0, 0, 1.8), Vector3(0, 0, -1.8), Vector3(1.8, 0, 0), Vector3(-1.8, 0, 0)]:
		var sz := Vector3(3.8, 1.1, 0.12) if abs(r.z) > 0.0 else Vector3(0.12, 1.1, 3.8)
		_box(base + Vector3(0, h + 0.95, 0) + r, sz, m_dark, false)
	_box(base + Vector3(0, h + 2.6, 0), Vector3(4.2, 0.25, 4.2), m_metal, false)
	for px in [-1.9, 1.9]:
		_box(base + Vector3(px, h + 1.7, 0), Vector3(0.15, 1.6, 0.15), m_metal, false)
	# Searchlight + light pool
	_box(base + Vector3(0, h + 1.0, 0), Vector3(0.8, 0.6, 0.8), _mat(Color(1.0, 0.9, 0.6), 0.4, 3.2))
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.85, 0.58)
	light.light_energy = 2.6
	light.omni_range = 26.0
	light.shadow_enabled = false
	light.position = base + Vector3(0, h + 0.8, 0)
	structures.add_child(light)

# ---------------------------------------------------------------- buildings
# Detailed building: plinth, walls, lit window bands, door, parapet roof, vents.
func _building(center: Vector3, size: Vector3, with_radar: bool = false) -> void:
	var w := size.x
	var h := size.y
	var d := size.z
	var cy := center.y
	# Foundation plinth
	_box(Vector3(center.x, cy + 0.2, center.z), Vector3(w + 0.6, 0.4, d + 0.6), m_dark)
	# Main body
	_box(Vector3(center.x, cy + 0.4 + h * 0.5, center.z), Vector3(w, h, d), m_barracks)
	# Roof slab + parapet lip + vents
	var roof_y := cy + 0.4 + h
	_box(Vector3(center.x, roof_y + 0.1, center.z), Vector3(w + 0.3, 0.3, d + 0.3), m_metal)
	for pr in [Vector3(0, 0, d * 0.5), Vector3(0, 0, -d * 0.5), Vector3(w * 0.5, 0, 0), Vector3(-w * 0.5, 0, 0)]:
		var psz := Vector3(w + 0.3, 0.5, 0.25) if abs(pr.z) > 0.0 else Vector3(0.25, 0.5, d + 0.3)
		_box(Vector3(center.x, roof_y + 0.4, center.z) + pr, psz, m_wall, false)
	_box(Vector3(center.x - w * 0.25, roof_y + 0.5, center.z), Vector3(1.2, 0.8, 1.2), m_metal, false)
	_box(Vector3(center.x + w * 0.2, roof_y + 0.45, center.z + d * 0.2), Vector3(0.4, 0.7, 0.4), m_dark, false)
	# Window bands on the long (±Z) faces
	var win_y := cy + 0.4 + h * 0.55
	var n := int(w / 2.2)
	for face_z in [d * 0.5 + 0.05, -d * 0.5 - 0.05]:
		for i in range(n):
			var fx: float = (float(i) / float(max(n - 1, 1)) - 0.5) * (w - 1.6)
			_box(Vector3(center.x + fx, win_y, center.z + face_z), Vector3(0.9, 1.0, 0.08), m_window, false)
	# Door on the +Z face (faces the road)
	_box(Vector3(center.x, cy + 0.4 + 1.1, center.z + d * 0.5 + 0.06), Vector3(1.6, 2.2, 0.12), m_dark, false)
	_box(Vector3(center.x, cy + 0.4 + 1.15, center.z + d * 0.5 + 0.12), Vector3(1.9, 2.4, 0.12), m_metal, false)
	# Optional rooftop radar dish (command building)
	if with_radar:
		_place_glb("res://assets/props/decorations/radar_dish.glb",
			Vector3(center.x + w * 0.28, roof_y + 0.25, center.z), 0.6, 3.2)

# ---------------------------------------------------------------- districts
func _barracks_row() -> void:
	# Two neat rows flanking the main avenue.
	for z in [14.0, -8.0]:
		_building(Vector3(-12.0, pad_y, z), Vector3(9.0, 4.0, 6.0))
		_building(Vector3(12.0, pad_y, z), Vector3(9.0, 4.0, 6.0))

func _command_building() -> void:
	# Larger HQ at the north end of the avenue (future objective).
	_building(Vector3(0, pad_y, -30.0), Vector3(16.0, 6.5, 11.0), true)
	# Antenna mast
	_box(Vector3(-6.0, pad_y + 7.0 + 3.0, -30.0), Vector3(0.2, 6.0, 0.2), m_metal, false)
	_box(Vector3(-6.0, pad_y + 7.0 + 6.0, -30.0), Vector3(0.5, 0.5, 0.5), _mat(Color(1.0, 0.3, 0.25), 0.4, 3.0), false)

func _fuel_depot() -> void:
	# Walled depot in the NW quadrant with fuel tanks + drum cluster.
	var c := Vector3(-26.0, pad_y, -22.0)
	_place_glb("res://assets/props/containers/fuel_tank.glb", c + Vector3(-3, 0, 0), 0.0, 5.5)
	_place_glb("res://assets/props/containers/fuel_tank.glb", c + Vector3(4, 0, 1.5), 1.2, 5.0)
	# low retaining wall
	for off in [Vector3(0, 0, 6), Vector3(0, 0, -6)]:
		_box(c + off + Vector3(0, 0.6, 0), Vector3(14, 1.2, 0.4), m_wall)
	for i in range(4):
		_drum(c + Vector3(6.0, 0, -4.0 + i * 1.1))

func _motor_pool() -> void:
	# Helipad + parked helicopter + jeep + container stacks in the SE quadrant.
	var c := Vector3(22.0, pad_y, 20.0)
	# helipad disc
	var pad := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 7.0
	cyl.bottom_radius = 7.0
	cyl.height = 0.06
	pad.mesh = cyl
	pad.material_override = _mat(Color(0.2, 0.2, 0.22), 0.95)
	pad.position = c + Vector3(0, 0.06, 0)
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	structures.add_child(pad)
	# painted H
	_slab(c + Vector3(-1.4, 0.1, 0), Vector3(0.5, 0.02, 4.0), m_line)
	_slab(c + Vector3(1.4, 0.1, 0), Vector3(0.5, 0.02, 4.0), m_line)
	_slab(c + Vector3(0, 0.1, 0), Vector3(2.8, 0.02, 0.5), m_line)
	_place_glb("res://assets/props/vehicles/helicopter.glb", c, 0.4, 4.2)
	# container stacks
	_container(Vector3(30.0, pad_y, 30.0), 0.0, m_metal)
	_container(Vector3(30.0, pad_y, 26.0), 0.0, _mat(Color(0.6, 0.4, 0.25), 0.7, 0.0, 0.2))
	_container(Vector3(30.0, pad_y + 2.6, 30.0), 0.0, _mat(Color(0.35, 0.5, 0.55), 0.7, 0.0, 0.2))
	# jeep
	_jeep(Vector3(14.0, pad_y, 28.0), -0.5)

func _gate_defenses() -> void:
	# Sandbag emplacements + jersey barriers flanking the gate.
	_sandbag_ring(Vector3(-8.0, pad_y, 33.0))
	_sandbag_ring(Vector3(8.0, pad_y, 33.0))
	for x in [-3.0, 3.0]:
		_box(Vector3(x, pad_y + 0.55, 30.0), Vector3(0.8, 1.1, 2.2), m_wall)
	# crate stacks near the gate
	_crate_stack(Vector3(-14.0, pad_y, 30.0))
	_crate_stack(Vector3(15.0, pad_y, 33.0))

func _floodlights() -> void:
	# Tall lamp poles lining the main avenue.
	for z in [28.0, 14.0, 0.0, -14.0, -26.0]:
		for x in [-5.0, 5.0]:
			_floodlight(Vector3(x, pad_y, z))

func _floodlight(base: Vector3) -> void:
	_box(base + Vector3(0, 2.6, 0), Vector3(0.25, 5.2, 0.25), m_metal)
	_box(base + Vector3(0, 5.1, 0.4), Vector3(0.8, 0.4, 0.9), _mat(Color(1.0, 0.92, 0.7), 0.4, 2.4), false)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.9, 0.7)
	l.light_energy = 2.2
	l.omni_range = 16.0
	l.shadow_enabled = false
	l.position = base + Vector3(0, 5.0, 0.4)
	structures.add_child(l)

# ---------------------------------------------------------------- props
func _drum(base: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = base + Vector3(0, 0.55, 0)
	structures.add_child(body)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.4
	cm.bottom_radius = 0.4
	cm.height = 1.1
	mi.mesh = cm
	mi.material_override = m_barrel
	body.add_child(mi)
	var col := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = 0.4
	cs.height = 1.1
	col.shape = cs
	body.add_child(col)

func _container(center: Vector3, yaw: float, mat: Material) -> void:
	var b := _box(center + Vector3(0, 1.3, 0), Vector3(6.0, 2.6, 2.5), mat)
	b.rotation.y = yaw

func _crate_stack(base: Vector3) -> void:
	_box(base + Vector3(0, 0.6, 0), Vector3(1.2, 1.2, 1.2), m_crate)
	_box(base + Vector3(1.3, 0.5, 0.2), Vector3(1.0, 1.0, 1.0), m_crate)
	_box(base + Vector3(0.3, 1.75, 0), Vector3(1.0, 1.0, 1.0), m_crate)

func _sandbag_ring(base: Vector3) -> void:
	var ring := [Vector3(0, 0, 1.4), Vector3(1.4, 0, 0), Vector3(0, 0, -1.4), Vector3(-1.4, 0, 0)]
	for i in ring.size():
		var p: Vector3 = ring[i]
		var b := _box(base + p + Vector3(0, 0.35, 0), Vector3(1.6, 0.7, 0.8), m_sandbag)
		b.rotation.y = atan2(p.x, p.z)

func _jeep(base: Vector3, yaw: float) -> void:
	var jeep := Node3D.new()
	jeep.position = base
	jeep.rotation.y = yaw
	structures.add_child(jeep)
	var body_mat := _mat(Color(0.3, 0.34, 0.22), 0.7, 0.0, 0.1)
	var dark := _mat(Color(0.08, 0.08, 0.08), 0.9)
	var chassis := StaticBody3D.new()
	chassis.collision_layer = 1
	chassis.collision_mask = 0
	jeep.add_child(chassis)
	var cmi := MeshInstance3D.new()
	var cbm := BoxMesh.new()
	cbm.size = Vector3(2.0, 0.6, 3.6)
	cmi.mesh = cbm
	cmi.material_override = body_mat
	cmi.position = Vector3(0, 0.7, 0)
	chassis.add_child(cmi)
	var ccol := CollisionShape3D.new()
	var cbs := BoxShape3D.new()
	cbs.size = Vector3(2.0, 0.6, 3.6)
	ccol.shape = cbs
	ccol.position = Vector3(0, 0.7, 0)
	chassis.add_child(ccol)
	var cab := MeshInstance3D.new()
	var cabm := BoxMesh.new()
	cabm.size = Vector3(1.8, 0.9, 1.6)
	cab.mesh = cabm
	cab.material_override = body_mat
	cab.position = Vector3(0, 1.25, 0.6)
	jeep.add_child(cab)
	for wx in [-0.95, 0.95]:
		for wz in [-1.3, 1.3]:
			var wmi := MeshInstance3D.new()
			var wm := CylinderMesh.new()
			wm.top_radius = 0.45
			wm.bottom_radius = 0.45
			wm.height = 0.3
			wmi.mesh = wm
			wmi.material_override = dark
			wmi.rotation.z = PI * 0.5
			wmi.position = Vector3(wx, 0.45, wz)
			jeep.add_child(wmi)

# ---------------------------------------------------------------- GLB hero props
func _place_glb(path: String, pos: Vector3, yaw: float, height_m: float) -> void:
	var scene = load(path)
	if scene == null:
		return
	var inst = scene.instantiate()
	inst.position = pos
	inst.rotation.y = yaw
	structures.add_child(inst)
	ModelUtils.scale_to_height(inst, height_m)
	ModelUtils.ground_model(inst, pos.y)
	var meshes = inst.find_children("*", "MeshInstance3D")
	if meshes.size() > 0:
		var first := meshes[0] as MeshInstance3D
		if first and not ModelUtils.has_vertex_normals(first):
			ModelUtils.generate_normals_for_all(inst)
	ModelUtils.add_per_part_convex_collision(inst)

# ---------------------------------------------------------------- guard routes
func _patrol_routes() -> Array:
	# Clean lanes along the avenues / perimeter, clear of building footprints.
	return [
		[Vector2(-34, -34), Vector2(34, -34), Vector2(34, 34), Vector2(-34, 34)],
		[Vector2(0, 34), Vector2(0, 8), Vector2(0, -20)],
		[Vector2(-32, 0), Vector2(0, 0), Vector2(32, 0)],
		[Vector2(34, 30), Vector2(34, 0), Vector2(34, -30)],
		[Vector2(-34, 30), Vector2(-34, 0), Vector2(-34, -30)],
		[Vector2(-8, 28), Vector2(8, 28), Vector2(0, 20)],
	]
