extends Node3D

# ============================================================================
#  OUTER HEAVEN — World orchestrator
#    - HTerrain desert with a flattened central pad
#    - shader-based dusk sky + sun + atmosphere
#    - a fixed, hand-designed military base (built by BaseBuilder)
#    - navigation bake, guards, player, HUD, audio
#  Rendered in a modern high-def style: textured PBR surfaces, anti-aliasing,
#  bloom, lit windows, floodlights, and atmospheric dusk lighting.
# ============================================================================

const HTerrain = preload("res://addons/zylann.hterrain/hterrain.gd")
const HTerrainData = preload("res://addons/zylann.hterrain/hterrain_data.gd")
const HTerrainTextureSet = preload("res://addons/zylann.hterrain/hterrain_texture_set.gd")
const PlayerScript = preload("res://scripts/player.gd")
const HudScript = preload("res://scripts/hud.gd")
const S_SPOTTED = preload("res://assets/audio/sfx/enemy/enemy_spotted.mp3")
const S_CAUTION = preload("res://assets/audio/sfx/enemy/enemy_caution.mp3")
const S_ALARM = preload("res://assets/audio/sfx/environment/environment_alarm.mp3")
const S_WIND = preload("res://assets/audio/ambient/ambient_desert_desert_wind.mp3")
const S_HIT = preload("res://assets/audio/sfx/player/player_hit.mp3")

const TERRAIN_SIZE := 257
const MAP_SCALE_Y := 14.0
const MAP_SCALE := Vector3(1.0, MAP_SCALE_Y, 1.0)
const TERRAIN_OFFSET := Vector3(-128.0, 0.0, -128.0)
const PAD_NORM := 0.12

# Compound footprint (world meters, centered on origin)
const WALL_HALF := 34.0
const WALL_HEIGHT := 3.6
const GATE_HALF := 3.5

var _sun: DirectionalLight3D = null
var _env: Environment = null
var _sky_material: ShaderMaterial = null
var _terrain = null
var _rng := RandomNumberGenerator.new()
var _pad_y: float = PAD_NORM * MAP_SCALE_Y
var _player: CharacterBody3D = null
var _structures: Node3D = null
var _nav_region: NavigationRegion3D = null
var _alarm_player: AudioStreamPlayer = null
var _prev_alert: int = 0
var _objective_pos: Vector3 = Vector3.ZERO
var _gate_pos: Vector3 = Vector3(0, 0, 42)
var _card_pos: Vector3 = Vector3(-18, 0, -14)
var _prev_health: int = 100

# Fixed dusk for stealth atmosphere (low warm sun, long shadows).
var _game_time: float = 17.6

var _patrol_routes: Array = []

func _ss(a: float, b: float, x: float) -> float:
	var t: float = clamp((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

const WORLD_SEED := 20260531   # fixed — the base is a hand-designed, non-procedural layout

func _ready() -> void:
	GameManager.mission_seed = WORLD_SEED
	GameManager.reset()

	_setup_environment()
	_setup_sun()
	_generate_terrain(WORLD_SEED)

	_setup_navigation()
	var builder := BaseBuilder.new()
	var info: Dictionary = builder.build(_structures, _pad_y)
	_patrol_routes = info.get("patrol_routes", [])
	_objective_pos = info.get("objective_position", Vector3(0, _pad_y, -25.0))
	_gate_pos = info.get("gate_position", Vector3(0, _pad_y, 42.0))
	_card_pos = info.get("card_position", Vector3(-18, _pad_y, -14.0))
	_bake_navigation()

	_spawn_player()
	_spawn_guards()
	_spawn_pickups()
	_setup_hud()
	_setup_audio()
	_setup_mission()
	_prev_alert = GameManager.alert_level
	_prev_health = GameManager.health
	GameManager.alert_changed.connect(_on_alert_changed)
	GameManager.mission_won.connect(_on_mission_end)
	GameManager.mission_failed.connect(_on_mission_end)
	GameManager.health_changed.connect(_on_health_changed)

func _setup_mission() -> void:
	var m := Mission.new()
	m.name = "Mission"
	m.objective_position = _objective_pos
	m.gate_position = _gate_pos
	m.card_position = _card_pos
	add_child(m)

func _spawn_pickups() -> void:
	# Access card — gates the HQ; placed in a guarded interior spot.
	_make_pickup(Pickup.Kind.CARD, 0, _card_pos)
	# Health rations
	for c in [Vector2(-30, 6), Vector2(16, -22), Vector2(4, 30)]:
		_make_pickup(Pickup.Kind.HEALTH, 35, Vector3(c.x, _pad_y, c.y))
	# Ammo crates
	for c in [Vector2(30, -4), Vector2(-16, 24), Vector2(24, -28)]:
		_make_pickup(Pickup.Kind.AMMO, 12, Vector3(c.x, _pad_y, c.y))

func _make_pickup(kind: int, amount: int, pos: Vector3) -> void:
	var p := Pickup.new()
	p.kind = kind
	p.amount = amount
	p.position = Vector3(pos.x, pos.y + 1.0, pos.z)
	add_child(p)

func _on_health_changed(value: int, _max_value: int) -> void:
	if value < _prev_health and AudioManager:
		AudioManager.play_sfx(S_HIT, -4.0)
	_prev_health = value

func _on_mission_end() -> void:
	if _alarm_player and _alarm_player.playing:
		_alarm_player.stop()

func _process(_delta: float) -> void:
	# Static dusk — apply once-ish; cheap so just keep it locked.
	_apply_sun_for_time(_game_time)

# ============================================================================
#  ENVIRONMENT / SKY
# ============================================================================
func _setup_environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()

	var sky_shader: Shader = load("res://assets/imported_assets/shader/main.gdshader")
	if sky_shader:
		var sky_mat := ShaderMaterial.new()
		sky_mat.shader = sky_shader
		# Desert palette
		sky_mat.set_shader_parameter("sky_day",        Color(0.15, 0.45, 0.75))
		sky_mat.set_shader_parameter("horizon_day",    Color(0.85, 0.80, 0.65))
		sky_mat.set_shader_parameter("horizon_sunset", Color(0.95, 0.45, 0.15))
		sky_mat.set_shader_parameter("sky_sunset",     Color(0.20, 0.15, 0.35))
		sky_mat.set_shader_parameter("horizon_night",  Color(0.10, 0.08, 0.12))
		sky_mat.set_shader_parameter("sky_night",      Color(0.03, 0.03, 0.08))
		sky_mat.set_shader_parameter("use_directional_light", true)
		sky_mat.set_shader_parameter("day_night_mix",  1.0)
		sky_mat.set_shader_parameter("horizon_exponent", 8.0)
		sky_mat.set_shader_parameter("sunset_amount_exponent", 1.0)
		sky_mat.set_shader_parameter("night_amount_exponent", 4.0)
		sky_mat.set_shader_parameter("sun_scale", 0.06)
		sky_mat.set_shader_parameter("sun_strength", 14.0)
		sky_mat.set_shader_parameter("sun_color", Color(1.0, 0.78, 0.5))
		sky_mat.set_shader_parameter("cloud_tex_01", _create_cloud_texture(4, 6))
		sky_mat.set_shader_parameter("cloud_tex_02", _create_cloud_texture(17, 4))
		sky_mat.set_shader_parameter("cloud_color", Color(0.85, 0.72, 0.6))
		sky_mat.set_shader_parameter("cloud_tiling", Vector2(0.4, 0.4))
		sky_mat.set_shader_parameter("wind_speed", Vector2(0.03, 0.02))
		sky_mat.set_shader_parameter("cloud_density", 0.55)
		sky_mat.set_shader_parameter("cloud_depth", -0.21)
		sky_mat.set_shader_parameter("cloud_shape_exponent", 2.095)
		sky_mat.set_shader_parameter("cloud_occlude_exponent", 1.6)
		sky_mat.set_shader_parameter("night_noise_01", _create_star_texture())
		sky_mat.set_shader_parameter("night_noise_02", _create_night_noise_texture())
		sky.sky_material = sky_mat
		_sky_material = sky_mat
	else:
		var fallback := ProceduralSkyMaterial.new()
		fallback.sky_top_color = Color(0.18, 0.18, 0.32)
		fallback.sky_horizon_color = Color(0.85, 0.5, 0.25)
		sky.sky_material = fallback

	env.sky = sky
	env.background_mode = Environment.BG_SKY

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.12
	env.tonemap_white = 6.0

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75

	env.ssao_enabled = true
	env.ssao_radius = 1.0
	env.ssao_intensity = 1.6

	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_strength = 1.0
	env.glow_bloom = 0.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	env.fog_enabled = true
	env.fog_light_color = Color(0.66, 0.48, 0.34)
	env.fog_density = 0.0038
	env.fog_sky_affect = 0.35
	env.fog_aerial_perspective = 0.45

	env.adjustment_enabled = true
	env.adjustment_saturation = 1.15
	env.adjustment_contrast = 1.06
	env.adjustment_brightness = 1.0

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)
	_env = env

func _create_cloud_texture(seed_val: int, octaves: int) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.seed = seed_val
	noise.fractal_octaves = octaves
	var tex := NoiseTexture2D.new()
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	tex.seamless_blend_skirt = 0.2
	tex.noise = noise
	return tex

func _create_star_texture() -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.frequency = 0.15
	noise.fractal_octaves = 1
	noise.cellular_jitter = 1.0
	noise.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	var tex := NoiseTexture2D.new()
	tex.width = 2048
	tex.height = 2048
	tex.invert = true
	tex.seamless = true
	tex.seamless_blend_skirt = 0.0
	tex.noise = noise
	return tex

func _create_night_noise_texture() -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.001
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	var tex := NoiseTexture2D.new()
	tex.seamless = true
	tex.seamless_blend_skirt = 0.2
	tex.noise = noise
	return tex

func _setup_sun() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(1.0, 0.8, 0.55)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.shadow_bias = 0.12
	sun.shadow_normal_bias = 2.0
	sun.shadow_blur = 1.2
	sun.directional_shadow_max_distance = 110.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.07
	sun.directional_shadow_split_2 = 0.16
	sun.directional_shadow_split_3 = 0.36
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_pancake_size = 0.0
	add_child(sun)
	_sun = sun
	_apply_sun_for_time(_game_time)

func _apply_sun_for_time(game_hour: float) -> void:
	if _sun == null:
		return
	var day_progress: float = (game_hour - 6.0) / 12.0
	var sun_elevation: float = sin(day_progress * PI) * 75.0
	var sun_yaw: float = fmod(game_hour / 24.0 * 360.0, 360.0)
	_sun.rotation_degrees = Vector3(-sun_elevation, sun_yaw, 0.0)

	if sun_elevation > 15.0:
		_sun.light_color = Color(1.0, 0.9, 0.78)
		_sun.light_energy = 1.2
	elif sun_elevation > 0.0:
		var hf: float = clamp(sun_elevation / 15.0, 0.0, 1.0)
		_sun.light_color = Color(1.0, lerpf(0.6, 0.88, hf), lerpf(0.3, 0.6, hf))
		_sun.light_energy = lerpf(0.55, 1.0, hf)
	else:
		_sun.light_color = Color(0.45, 0.5, 0.7)
		_sun.light_energy = 0.12

# ============================================================================
#  TERRAIN
# ============================================================================
func _generate_terrain(seed_val: int) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = seed_val
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.006
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 5
	noise.fractal_lacunarity = 2.0
	noise.fractal_gain = 0.5

	var detail := FastNoiseLite.new()
	detail.seed = seed_val + 100
	detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	detail.frequency = 0.025
	detail.fractal_octaves = 3

	var data = HTerrainData.new()
	data.resize(TERRAIN_SIZE)
	var heightmap: Image = data.get_image(HTerrainData.CHANNEL_HEIGHT)
	var normalmap: Image = data.get_image(HTerrainData.CHANNEL_NORMAL)
	var splatmap: Image = data.get_image(HTerrainData.CHANNEL_SPLAT)

	var cx := 128.0
	var cz := 128.0
	var flat_radius := 50.0
	var falloff := 18.0
	var edge_margin := float(TERRAIN_SIZE) * 0.05

	# ----- PASS 1: heights (dunes + flattened central pad) -----
	for z in TERRAIN_SIZE:
		for x in TERRAIN_SIZE:
			var raw: float = (noise.get_noise_2d(float(x), float(z)) + 1.0) * 0.5
			var det: float = (detail.get_noise_2d(float(x), float(z)) + 1.0) * 0.5 * 0.14
			var h: float = clamp(raw * 0.45 + det, 0.0, 1.0)

			# Flatten the compound pad
			var d: float = max(abs(float(x) - cx), abs(float(z) - cz))
			var pad_t: float = 1.0 - _ss(flat_radius, flat_radius + falloff, d)
			h = lerpf(h, PAD_NORM, pad_t)

			# Edge fade to avoid border cliffs
			var fx: float = clamp(min(float(x), float(TERRAIN_SIZE - 1 - x)) / edge_margin, 0.0, 1.0)
			var fz: float = clamp(min(float(z), float(TERRAIN_SIZE - 1 - z)) / edge_margin, 0.0, 1.0)
			h *= fx * fz

			heightmap.set_pixel(x, z, Color(h, 0, 0, 1))

	# ----- PASS 2: normals + splat from heightmap -----
	var norm_step := 3
	for z in TERRAIN_SIZE:
		for x in TERRAIN_SIZE:
			var h_c: float = heightmap.get_pixel(x, z).r
			var h_r: float = heightmap.get_pixel(mini(x + norm_step, TERRAIN_SIZE - 1), z).r
			var h_d: float = heightmap.get_pixel(x, mini(z + norm_step, TERRAIN_SIZE - 1)).r
			var dx: float = (h_c - h_r) * MAP_SCALE_Y
			var dz: float = (h_c - h_d) * MAP_SCALE_Y
			var normal := Vector3(dx, float(norm_step), dz).normalized()
			normalmap.set_pixel(x, z, HTerrainData.encode_normal(normal))

			var slope: float = normal.y
			var rock_w: float = clamp(_ss(0.78, 0.62, slope), 0.0, 1.0)
			var dirt_w: float = clamp(_ss(0.55, 0.7, h_c) * (1.0 - rock_w), 0.0, 1.0)
			var sand_w: float = max(1.0 - rock_w - dirt_w, 0.0)
			splatmap.set_pixel(x, z, Color(sand_w, rock_w, dirt_w, 0.0))

	var full_rect := Rect2(0, 0, TERRAIN_SIZE, TERRAIN_SIZE)
	data.notify_region_change(full_rect, HTerrainData.CHANNEL_HEIGHT)
	data.notify_region_change(full_rect, HTerrainData.CHANNEL_NORMAL)
	data.notify_region_change(full_rect, HTerrainData.CHANNEL_SPLAT)

	var terrain = HTerrain.new()
	terrain.name = "Terrain"
	terrain.map_scale = MAP_SCALE
	terrain.position = TERRAIN_OFFSET
	terrain.set_shader_type(HTerrain.SHADER_CLASSIC4)
	terrain.set_texture_set(_build_texture_set())
	terrain.set_data(data)
	add_child(terrain)

	var uv := 32.0
	terrain.set_shader_param("u_ground_uv_scale_per_texture", Color(uv, uv, uv, uv))
	terrain.set_shader_param("u_depth_blending", false)
	terrain.set_shader_param("u_tile_reduction", Color(0, 0, 0, 0))
	_terrain = terrain

func _build_texture_set() -> HTerrainTextureSet:
	var ts := HTerrainTextureSet.new()
	ts.set_mode(HTerrainTextureSet.MODE_TEXTURES)
	ts.insert_slot(-1)  # 0 sand
	ts.insert_slot(-1)  # 1 rock
	ts.insert_slot(-1)  # 2 dirt
	ts.set_texture(0, HTerrainTextureSet.TYPE_ALBEDO_BUMP, _terrain_albedo("res://assets/textures/nature/desert_sand.png", Color(0.78, 0.69, 0.47, 0.5)))
	ts.set_texture(0, HTerrainTextureSet.TYPE_NORMAL_ROUGHNESS, _flat_normal(0.92))
	ts.set_texture(1, HTerrainTextureSet.TYPE_ALBEDO_BUMP, _terrain_albedo("res://assets/textures/stone/desert_rock.png", Color(0.5, 0.45, 0.38, 0.5)))
	ts.set_texture(1, HTerrainTextureSet.TYPE_NORMAL_ROUGHNESS, _flat_normal(0.95))
	ts.set_texture(2, HTerrainTextureSet.TYPE_ALBEDO_BUMP, _terrain_albedo("res://assets/textures/surfaces/cracked_earth.png", Color(0.64, 0.52, 0.34, 0.5)))
	ts.set_texture(2, HTerrainTextureSet.TYPE_NORMAL_ROUGHNESS, _flat_normal(0.9))
	return ts

func _terrain_albedo(path: String, fallback: Color) -> Texture2D:
	var t = load(path)
	if t:
		return t
	return _solid_tex(fallback)

func _solid_tex(c: Color) -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return ImageTexture.create_from_image(img)

func _flat_normal(rough: float) -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.5, 0.5, 1.0, rough))
	return ImageTexture.create_from_image(img)

# ============================================================================
#  PLAYER
# ============================================================================
# ============================================================================
#  NAVIGATION, GUARDS, HUD, AUDIO
# ============================================================================
func _setup_navigation() -> void:
	_nav_region = NavigationRegion3D.new()
	_nav_region.name = "NavRegion"
	add_child(_nav_region)

	var nm := NavigationMesh.new()
	nm.agent_radius = 0.5
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.4
	nm.agent_max_slope = 45.0
	nm.cell_size = 0.25
	nm.cell_height = 0.2
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_BOTH
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	_nav_region.navigation_mesh = nm

	# Walkable floor, parked just under the terrain so the textured ground hides it.
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(96, 96)
	floor_mi.mesh = pm
	floor_mi.position = Vector3(0, _pad_y - 0.05, 0)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.7, 0.62, 0.42)
	floor_mi.material_override = fmat
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_nav_region.add_child(floor_mi)

	_structures = Node3D.new()
	_structures.name = "Compound"
	_nav_region.add_child(_structures)

func _bake_navigation() -> void:
	if _nav_region:
		# Synchronous bake (web export is single-threaded).
		_nav_region.bake_navigation_mesh(false)

func _spawn_guards() -> void:
	# Patrol routes come from the hand-designed base layout (BaseBuilder).
	for r in _patrol_routes:
		var pts: Array = []
		for v in r:
			pts.append(Vector3(v.x, _pad_y + 0.2, v.y))
		if pts.is_empty():
			continue
		var g := Guard.new()
		g.patrol_points = pts
		g.position = pts[0]
		add_child(g)

func _setup_hud() -> void:
	var hud := CanvasLayer.new()
	hud.set_script(HudScript)
	hud.name = "HUD"
	add_child(hud)

func _setup_audio() -> void:
	if S_WIND:
		# Duplicate so we can flag looping without mutating the const resource.
		var wind_stream = S_WIND.duplicate()
		wind_stream.loop = true
		var wind := AudioStreamPlayer.new()
		wind.stream = wind_stream
		wind.bus = "SFX"
		wind.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		wind.volume_db = -17.0
		add_child(wind)
		wind.play()
	if S_ALARM:
		var alarm_stream = S_ALARM.duplicate()
		alarm_stream.loop = true
		_alarm_player = AudioStreamPlayer.new()
		_alarm_player.stream = alarm_stream
		_alarm_player.bus = "SFX"
		_alarm_player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		_alarm_player.volume_db = -9.0
		add_child(_alarm_player)

func _on_alert_changed(level: int) -> void:
	if level > _prev_alert:
		if level == GameManager.ALERT_ALERT:
			AudioManager.play_sfx(S_SPOTTED, -2.0)
			if _alarm_player and not _alarm_player.playing:
				_alarm_player.play()
		elif level == GameManager.ALERT_CAUTION:
			AudioManager.play_sfx(S_CAUTION, -4.0)
	else:
		if level < GameManager.ALERT_ALERT and _alarm_player and _alarm_player.playing:
			_alarm_player.stop()
	_prev_alert = level

func _spawn_player() -> void:
	var p := CharacterBody3D.new()
	p.set_script(PlayerScript)
	p.name = "Player"
	# Desert approach, just outside the gate, looking toward the base (-Z).
	p.position = Vector3(0.0, _pad_y + 1.2, 50.0)
	add_child(p)
	_player = p
