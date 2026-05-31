extends Node

# Central stealth coordinator for OUTER HEAVEN.
# Guards report what they see/hear here; this node owns the global alert level,
# the shared "last known position", the alarm cool-down, and the fail state.

signal alert_changed(level: int)            # 0 = clear, 1 = caution, 2 = alert
signal detection_changed(value: float)      # 0..1 highest detection across guards
signal mission_failed
signal mission_restarting
signal objective_changed(text: String)      # current objective line
signal prompt_changed(text: String)         # contextual prompt ("Hold E ...") — "" hides
signal plant_progress(value: float)         # 0..1 while planting the charge; < 0 = hidden
signal mission_won
signal health_changed(value: int, max_value: int)
signal keycard_changed(has: bool)
signal ammo_changed(count: int)
signal notify(text: String)                 # transient toast message

const ALERT_CLEAR := 0
const ALERT_CAUTION := 1
const ALERT_ALERT := 2

const ALARM_HOLD := 7.0   # seconds with no sighting before alert decays one step

var mission_seed: int = 0
var alert_level: int = 0
var last_known_position: Vector3 = Vector3.ZERO
var has_last_known: bool = false

var _frame_detection: float = 0.0
var _sees_player_now: bool = false
var _alarm_timer: float = 0.0
var _failed: bool = false
var won: bool = false
var charge_planted: bool = false

var max_health: int = 100
var health: int = 100
var has_keycard: bool = false
var ammo: int = 0

func reset() -> void:
	alert_level = ALERT_CLEAR
	has_last_known = false
	last_known_position = Vector3.ZERO
	_frame_detection = 0.0
	_sees_player_now = false
	_alarm_timer = 0.0
	_failed = false
	won = false
	charge_planted = false
	health = max_health
	has_keycard = false
	ammo = 0
	alert_changed.emit(alert_level)
	detection_changed.emit(0.0)
	prompt_changed.emit("")
	plant_progress.emit(-1.0)
	health_changed.emit(health, max_health)
	keycard_changed.emit(false)
	ammo_changed.emit(0)

func _process(delta: float) -> void:
	if _failed or won:
		return
	detection_changed.emit(_frame_detection)

	if _sees_player_now:
		_alarm_timer = ALARM_HOLD
	elif alert_level > ALERT_CLEAR:
		_alarm_timer -= delta
		if _alarm_timer <= 0.0:
			_set_alert(alert_level - 1)
			_alarm_timer = ALARM_HOLD if alert_level > ALERT_CLEAR else 0.0
			if alert_level == ALERT_CLEAR:
				has_last_known = false

	_sees_player_now = false
	_frame_detection = 0.0

# --- Guard reporting API ---
func report_detection(value: float, sees_player: bool) -> void:
	_frame_detection = maxf(_frame_detection, value)
	if sees_player:
		_sees_player_now = true

func raise_caution(pos: Vector3) -> void:
	last_known_position = pos
	has_last_known = true
	_alarm_timer = ALARM_HOLD
	if alert_level < ALERT_CAUTION:
		_set_alert(ALERT_CAUTION)

func raise_alarm(pos: Vector3) -> void:
	last_known_position = pos
	has_last_known = true
	_alarm_timer = ALARM_HOLD
	if alert_level < ALERT_ALERT:
		_set_alert(ALERT_ALERT)

func _set_alert(level: int) -> void:
	level = clampi(level, ALERT_CLEAR, ALERT_ALERT)
	if level != alert_level:
		alert_level = level
		alert_changed.emit(alert_level)

func is_alarmed() -> bool:
	return alert_level >= ALERT_ALERT

func fail_mission() -> void:
	if _failed or won:
		return
	_failed = true
	mission_failed.emit()

func is_failed() -> bool:
	return _failed

func set_objective(text: String) -> void:
	objective_changed.emit(text)

func set_prompt(text: String) -> void:
	prompt_changed.emit(text)

func set_plant(value: float) -> void:
	plant_progress.emit(value)

func win() -> void:
	if won or _failed:
		return
	won = true
	mission_won.emit()

# --- gear / health API ---
func damage(amount: int) -> void:
	if _failed or won:
		return
	health = clampi(health - amount, 0, max_health)
	health_changed.emit(health, max_health)
	if health <= 0:
		fail_mission()

func heal(amount: int) -> void:
	health = clampi(health + amount, 0, max_health)
	health_changed.emit(health, max_health)

func add_ammo(n: int) -> void:
	ammo += n
	ammo_changed.emit(ammo)

func collect_keycard() -> void:
	if has_keycard:
		return
	has_keycard = true
	keycard_changed.emit(true)

func toast(text: String) -> void:
	notify.emit(text)
