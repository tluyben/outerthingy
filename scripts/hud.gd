extends CanvasLayer

# Stealth HUD: alert status readout + detection meter, plus the Mission Failed
# overlay shown when the player is captured. Listens to GameManager signals.

var _status_label: Label
var _detect_bar: ProgressBar
var _detect_fill: StyleBoxFlat
var _alert_panel: PanelContainer
var _fail_overlay: Control
var _objective_label: Label
var _prompt_label: Label
var _plant_bar: ProgressBar
var _win_overlay: Control
var _health_bar: ProgressBar
var _health_fill: StyleBoxFlat
var _card_label: Label
var _ammo_label: Label
var _toast_label: Label

const C_CLEAR := Color(0.55, 0.85, 0.5)
const C_CAUTION := Color(0.96, 0.82, 0.22)
const C_ALERT := Color(0.98, 0.3, 0.22)
const C_WIN := Color(0.5, 1.0, 0.55)
const C_OBJ := Color(0.5, 0.86, 1.0)

func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var kit_theme = load("res://assets/ui/theme.tres")
	if kit_theme:
		root.theme = kit_theme
	add_child(root)

	_build_alert_panel(root)
	_build_objective(root)
	_build_status(root)
	_build_center_band(root)
	_build_toast(root)
	_build_hint(root)
	_build_fail_overlay(root)
	_build_win_overlay(root)

	GameManager.alert_changed.connect(_on_alert_changed)
	GameManager.detection_changed.connect(_on_detection_changed)
	GameManager.mission_failed.connect(_on_mission_failed)
	GameManager.objective_changed.connect(_on_objective_changed)
	GameManager.prompt_changed.connect(_on_prompt_changed)
	GameManager.plant_progress.connect(_on_plant_progress)
	GameManager.mission_won.connect(_on_mission_won)
	GameManager.health_changed.connect(_on_health_changed)
	GameManager.keycard_changed.connect(_on_keycard_changed)
	GameManager.ammo_changed.connect(_on_ammo_changed)
	GameManager.notify.connect(_on_notify)
	_on_alert_changed(GameManager.alert_level)
	_on_health_changed(GameManager.health, GameManager.max_health)
	_on_keycard_changed(GameManager.has_keycard)
	_on_ammo_changed(GameManager.ammo)

func _build_alert_panel(root: Control) -> void:
	_alert_panel = PanelContainer.new()
	_alert_panel.theme_type_variation = "HudPanel"
	root.add_child(_alert_panel)
	_alert_panel.anchor_left = 0.5
	_alert_panel.anchor_right = 0.5
	_alert_panel.anchor_top = 0.0
	_alert_panel.anchor_bottom = 0.0
	_alert_panel.offset_left = -190.0
	_alert_panel.offset_right = 190.0
	_alert_panel.offset_top = 14.0
	_alert_panel.offset_bottom = 104.0

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_alert_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(row)

	var icon := TextureRect.new()
	var icon_tex = load("res://assets/ui/icon_alert.png")
	if icon_tex:
		icon.texture = icon_tex
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(28, 28)
	row.add_child(icon)

	_status_label = Label.new()
	_status_label.text = "CLEAR"
	_status_label.add_theme_font_size_override("font_size", 26)
	_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_status_label)

	_detect_bar = ProgressBar.new()
	_detect_bar.min_value = 0.0
	_detect_bar.max_value = 1.0
	_detect_bar.show_percentage = false
	_detect_bar.custom_minimum_size = Vector2(0, 14)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.06, 0.05, 0.85)
	bg.set_corner_radius_all(3)
	_detect_fill = StyleBoxFlat.new()
	_detect_fill.bg_color = C_CAUTION
	_detect_fill.set_corner_radius_all(3)
	_detect_bar.add_theme_stylebox_override("background", bg)
	_detect_bar.add_theme_stylebox_override("fill", _detect_fill)
	vbox.add_child(_detect_bar)

func _build_hint(root: Control) -> void:
	var hint := Label.new()
	hint.text = "WASD move   ·   Shift sprint   ·   C crouch-sneak   ·   sneak behind a guard + E to take down   ·   follow the beacon"
	hint.add_theme_font_size_override("font_size", 15)
	hint.modulate = Color(1, 1, 1, 0.7)
	root.add_child(hint)
	hint.anchor_left = 0.0
	hint.anchor_right = 1.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_top = -34.0
	hint.offset_bottom = -10.0
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _build_objective(root: Control) -> void:
	var panel := PanelContainer.new()
	panel.theme_type_variation = "HudPanel"
	root.add_child(panel)
	panel.anchor_left = 0.0
	panel.anchor_right = 0.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.offset_left = 18.0
	panel.offset_right = 470.0
	panel.offset_top = 120.0
	panel.offset_bottom = 188.0
	var mc := MarginContainer.new()
	mc.add_theme_constant_override("margin_left", 14)
	mc.add_theme_constant_override("margin_right", 14)
	mc.add_theme_constant_override("margin_top", 8)
	mc.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(mc)
	_objective_label = Label.new()
	_objective_label.text = "OBJECTIVE"
	_objective_label.add_theme_font_size_override("font_size", 17)
	_objective_label.add_theme_color_override("font_color", C_OBJ)
	_objective_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_objective_label.add_theme_constant_override("outline_size", 6)
	_objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mc.add_child(_objective_label)

func _build_status(root: Control) -> void:
	var panel := PanelContainer.new()
	panel.theme_type_variation = "HudPanel"
	root.add_child(panel)
	panel.anchor_left = 0.0
	panel.anchor_right = 0.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.offset_left = 18.0
	panel.offset_right = 320.0
	panel.offset_top = 196.0
	panel.offset_bottom = 320.0
	var mc := MarginContainer.new()
	mc.add_theme_constant_override("margin_left", 14)
	mc.add_theme_constant_override("margin_right", 14)
	mc.add_theme_constant_override("margin_top", 8)
	mc.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(mc)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	mc.add_child(vbox)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 8)
	vbox.add_child(hrow)
	var hlabel := Label.new()
	hlabel.text = "HEALTH"
	hlabel.add_theme_font_size_override("font_size", 15)
	hlabel.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	hlabel.add_theme_constant_override("outline_size", 5)
	hrow.add_child(hlabel)
	_health_bar = ProgressBar.new()
	_health_bar.min_value = 0.0
	_health_bar.max_value = 1.0
	_health_bar.show_percentage = false
	_health_bar.custom_minimum_size = Vector2(170, 16)
	_health_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hbg := StyleBoxFlat.new()
	hbg.bg_color = Color(0.05, 0.06, 0.05, 0.85)
	hbg.set_corner_radius_all(3)
	_health_fill = StyleBoxFlat.new()
	_health_fill.bg_color = C_CLEAR
	_health_fill.set_corner_radius_all(3)
	_health_bar.add_theme_stylebox_override("background", hbg)
	_health_bar.add_theme_stylebox_override("fill", _health_fill)
	hrow.add_child(_health_bar)

	_card_label = Label.new()
	_card_label.text = "ACCESS CARD: LOCKED"
	_card_label.add_theme_font_size_override("font_size", 15)
	_card_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_card_label.add_theme_constant_override("outline_size", 5)
	vbox.add_child(_card_label)

	_ammo_label = Label.new()
	_ammo_label.text = "AMMO: 0"
	_ammo_label.add_theme_font_size_override("font_size", 15)
	_ammo_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_ammo_label.add_theme_constant_override("outline_size", 5)
	vbox.add_child(_ammo_label)

func _build_toast(root: Control) -> void:
	_toast_label = Label.new()
	root.add_child(_toast_label)
	_toast_label.anchor_left = 0.5
	_toast_label.anchor_right = 0.5
	_toast_label.anchor_top = 0.0
	_toast_label.anchor_bottom = 0.0
	_toast_label.offset_left = -280.0
	_toast_label.offset_right = 280.0
	_toast_label.offset_top = 112.0
	_toast_label.offset_bottom = 150.0
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 22)
	_toast_label.add_theme_color_override("font_color", Color(1, 0.95, 0.8))
	_toast_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_toast_label.add_theme_constant_override("outline_size", 6)
	_toast_label.modulate = Color(1, 1, 1, 0)

func _build_center_band(root: Control) -> void:
	var band := Control.new()
	root.add_child(band)
	band.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Crosshair dot
	var dot := ColorRect.new()
	dot.color = Color(1, 1, 1, 0.55)
	band.add_child(dot)
	dot.anchor_left = 0.5
	dot.anchor_right = 0.5
	dot.anchor_top = 0.5
	dot.anchor_bottom = 0.5
	dot.offset_left = -3.0
	dot.offset_right = 3.0
	dot.offset_top = -3.0
	dot.offset_bottom = 3.0

	# Contextual prompt ("Hold E ...")
	_prompt_label = Label.new()
	band.add_child(_prompt_label)
	_prompt_label.anchor_left = 0.5
	_prompt_label.anchor_right = 0.5
	_prompt_label.anchor_top = 0.5
	_prompt_label.anchor_bottom = 0.5
	_prompt_label.offset_left = -300.0
	_prompt_label.offset_right = 300.0
	_prompt_label.offset_top = 64.0
	_prompt_label.offset_bottom = 104.0
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.add_theme_font_size_override("font_size", 26)
	_prompt_label.add_theme_color_override("font_color", Color(1, 0.95, 0.8))
	_prompt_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_prompt_label.add_theme_constant_override("outline_size", 7)
	_prompt_label.visible = false

	# Plant progress bar
	_plant_bar = ProgressBar.new()
	band.add_child(_plant_bar)
	_plant_bar.anchor_left = 0.5
	_plant_bar.anchor_right = 0.5
	_plant_bar.anchor_top = 0.5
	_plant_bar.anchor_bottom = 0.5
	_plant_bar.offset_left = -150.0
	_plant_bar.offset_right = 150.0
	_plant_bar.offset_top = 112.0
	_plant_bar.offset_bottom = 132.0
	_plant_bar.min_value = 0.0
	_plant_bar.max_value = 1.0
	_plant_bar.show_percentage = false
	_plant_bar.visible = false
	var pbg := StyleBoxFlat.new()
	pbg.bg_color = Color(0.05, 0.06, 0.05, 0.85)
	pbg.set_corner_radius_all(3)
	var pfill := StyleBoxFlat.new()
	pfill.bg_color = Color(0.98, 0.45, 0.2)
	pfill.set_corner_radius_all(3)
	_plant_bar.add_theme_stylebox_override("background", pbg)
	_plant_bar.add_theme_stylebox_override("fill", pfill)

func _build_win_overlay(root: Control) -> void:
	_win_overlay = Control.new()
	_win_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_win_overlay.visible = false
	_win_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(_win_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.03, 0.78)
	_win_overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	_win_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 18)
	center.add_child(vbox)

	var title := Label.new()
	title.text = "MISSION COMPLETE"
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", C_WIN)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var sub := Label.new()
	sub.text = "The charge is set and you slipped away. Outer Heaven is finished."
	sub.add_theme_font_size_override("font_size", 20)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(sub)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 24)
	vbox.add_child(btn_row)
	btn_row.add_child(_make_button("res://assets/ui/btn_play.tres", "Play Again", _on_retry))
	btn_row.add_child(_make_button("res://assets/ui/btn_quit.tres", "Menu", _on_menu))

func _build_fail_overlay(root: Control) -> void:
	_fail_overlay = Control.new()
	_fail_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fail_overlay.visible = false
	_fail_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(_fail_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.03, 0.78)
	_fail_overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	_fail_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 18)
	center.add_child(vbox)

	var title := Label.new()
	title.text = "MISSION FAILED"
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", C_ALERT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var sub := Label.new()
	sub.text = "You were captured. Try the infiltration again."
	sub.add_theme_font_size_override("font_size", 20)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(sub)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 24)
	vbox.add_child(btn_row)

	btn_row.add_child(_make_button("res://assets/ui/btn_play.tres", "Retry", _on_retry))
	btn_row.add_child(_make_button("res://assets/ui/btn_quit.tres", "Menu", _on_menu))

func _make_button(stylebox_path: String, fallback_text: String, cb: Callable) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(220, 84)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.focus_mode = Control.FOCUS_NONE
	if ResourceLoader.exists(stylebox_path):
		var sb = load(stylebox_path)
		btn.text = ""
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			btn.add_theme_stylebox_override(st, sb)
	else:
		btn.text = fallback_text
	btn.pressed.connect(cb)
	return btn

func _on_alert_changed(level: int) -> void:
	if _status_label == null:
		return
	match level:
		GameManager.ALERT_CLEAR:
			_status_label.text = "CLEAR"
			_status_label.add_theme_color_override("font_color", C_CLEAR)
		GameManager.ALERT_CAUTION:
			_status_label.text = "CAUTION"
			_status_label.add_theme_color_override("font_color", C_CAUTION)
		GameManager.ALERT_ALERT:
			_status_label.text = "ALERT"
			_status_label.add_theme_color_override("font_color", C_ALERT)

func _on_detection_changed(value: float) -> void:
	if _detect_bar == null:
		return
	_detect_bar.value = value
	if _detect_fill:
		_detect_fill.bg_color = C_CLEAR.lerp(C_ALERT, clampf(value, 0.0, 1.0))

func _on_objective_changed(text: String) -> void:
	if _objective_label:
		_objective_label.text = "OBJECTIVE\n" + text

func _on_prompt_changed(text: String) -> void:
	if _prompt_label:
		_prompt_label.text = text
		_prompt_label.visible = text != ""

func _on_plant_progress(value: float) -> void:
	if _plant_bar == null:
		return
	if value < 0.0:
		_plant_bar.visible = false
	else:
		_plant_bar.visible = true
		_plant_bar.value = value

func _on_health_changed(value: int, max_value: int) -> void:
	if _health_bar == null:
		return
	var f: float = float(value) / float(max(max_value, 1))
	_health_bar.value = f
	if _health_fill:
		_health_fill.bg_color = C_ALERT.lerp(C_CLEAR, clampf(f, 0.0, 1.0))

func _on_keycard_changed(has: bool) -> void:
	if _card_label == null:
		return
	if has:
		_card_label.text = "ACCESS CARD: ACQUIRED"
		_card_label.add_theme_color_override("font_color", C_OBJ)
	else:
		_card_label.text = "ACCESS CARD: LOCKED"
		_card_label.add_theme_color_override("font_color", Color(1, 0.6, 0.4))

func _on_ammo_changed(count: int) -> void:
	if _ammo_label:
		_ammo_label.text = "AMMO: %d" % count

func _on_notify(text: String) -> void:
	if _toast_label == null:
		return
	_toast_label.text = text
	_toast_label.modulate = Color(1, 1, 1, 1)
	var tw := create_tween()
	tw.tween_interval(1.3)
	tw.tween_property(_toast_label, "modulate:a", 0.0, 1.1)

func _on_mission_won() -> void:
	if _win_overlay:
		_win_overlay.visible = true
	if _prompt_label:
		_prompt_label.visible = false
	if _plant_bar:
		_plant_bar.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true

func _on_mission_failed() -> void:
	if _fail_overlay:
		_fail_overlay.visible = true
	if _prompt_label:
		_prompt_label.visible = false
	if _plant_bar:
		_plant_bar.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true

func _on_retry() -> void:
	get_tree().paused = false
	if Engine.has_singleton("LoadingScreen") or _has_loading_screen():
		LoadingScreen.preload_and_change_scene("res://scenes/game_world.tscn")
	else:
		get_tree().reload_current_scene()

func _on_menu() -> void:
	get_tree().paused = false
	if _has_loading_screen():
		LoadingScreen.preload_and_change_scene("res://scenes/main.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/main.tscn")

func _has_loading_screen() -> bool:
	return get_node_or_null("/root/LoadingScreen") != null
