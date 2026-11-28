extends CanvasLayer

const SystemStatus = preload("res://scripts/system_status.gd")
const LOW_HEALTH_RATIO := 0.2

var _low_health := false
var _victorious := false

var enabled := true:
	set(value):
		enabled = value
		if is_node_ready():
			_update_visibility()

@onready var _camera := get_parent() as Camera3D
@onready var _health_fill: ProgressBar = $Interface/Health/Track/Fill
@onready var _system_status: SystemStatus = $Interface/SystemStatus
@onready var _hit_status_timer: Timer = $HitStatusTimer


# Setup and camera visibility

func _ready() -> void:
	_update_visibility()
	_hit_status_timer.timeout.connect(_show_online)


func _process(_delta: float) -> void:
	_update_visibility()


func _update_visibility() -> void:
	visible = enabled and is_instance_valid(_camera) and _camera.is_current()


# Health and combat messages

func set_health(current: float, maximum: float) -> void:
	_health_fill.max_value = maximum
	_health_fill.value = current
	if _victorious:
		return
	var low_health := current < maximum * LOW_HEALTH_RATIO
	if low_health == _low_health:
		return

	_low_health = low_health
	if _low_health:
		_hit_status_timer.stop()
		_system_status.set_process_unhandled_key_input(false)
		_system_status.set_message("!! WARNING !!\nLow HP", SystemStatus.StatusColor.RED)
	else:
		_show_online()


func show_successful_hit() -> void:
	if _low_health or _victorious:
		return

	_system_status.set_process_unhandled_key_input(false)
	_system_status.set_message("hit successful", SystemStatus.StatusColor.BLUE)
	_hit_status_timer.start()


func show_victory() -> void:
	_victorious = true
	_hit_status_timer.stop()
	_system_status.set_process_unhandled_key_input(false)
	_system_status.set_message("success!", SystemStatus.StatusColor.GREEN)


func _show_online() -> void:
	_system_status.set_process_unhandled_key_input(true)
	_system_status.set_message("Online", SystemStatus.StatusColor.GREEN)
