extends Node3D

const SystemStatus = preload("res://scripts/system_status.gd")
const BACKGROUND_CLIPS: Array[StringName] = [
	&"metarigAction",
	&"metarigAction_001",
	&"metarigAction_002",
]

const IDDQD_SEQUENCE: Array[StringName] = [&"code1", &"right", &"right", &"code2", &"right"]

var _iddqd_progress := 0

@onready var _animation_player: AnimationPlayer = $main_menu_background/AnimationPlayer
@onready var _settings_button: Button = $Camera3D/UI/MenuUI/Settings_button
@onready var _corner_wipe: ColorRect = $Camera3D/Transition/CornerAccent
@onready var _wipe_animation: AnimationPlayer = $Camera3D/Transition/CornerWipeAnimation
@onready var _wipe_material: ShaderMaterial = _corner_wipe.material as ShaderMaterial
@onready var _sequence_timer: Timer = $MenuSequenceTimer
@onready var _iddqd_timer: Timer = $IDDQDTimer
@onready var _test_mode_status: SystemStatus = $Camera3D/UI/MenuUI/TestModeStatus
@onready var _test_mode_status_timer: Timer = $TestModeStatusTimer


# Initialization

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GameManager.general.player_damage_multiplier = GameManager.DEFAULT_PLAYER_DAMAGE_MULTIPLIER
	_iddqd_timer.timeout.connect(func() -> void: _iddqd_progress = 0)
	_test_mode_status.set_process_unhandled_key_input(false)
	_test_mode_status_timer.timeout.connect(_test_mode_status.hide)
	_settings_button.resized.connect(_resize_corner_stripe)
	_corner_wipe.resized.connect(_resize_corner_stripe)
	_resize_corner_stripe()
	_prepare_background_animation()
	_sequence_timer.timeout.connect(_play_menu_sequence)
	_sequence_timer.start()
	_play_menu_sequence()


# Cheat code input

func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed(IDDQD_SEQUENCE[_iddqd_progress]):
		_iddqd_progress += 1
		if _iddqd_progress == IDDQD_SEQUENCE.size():
			GameManager.general.player_damage_multiplier = GameManager.IDDQD_DAMAGE_MULTIPLIER
			_test_mode_status.show()
			_test_mode_status.play_opening()
			_test_mode_status_timer.start()
			_iddqd_progress = 0
	else:
		_iddqd_progress = 1 if event.is_action_pressed(IDDQD_SEQUENCE[0]) else 0

	if _iddqd_progress > 0:
		_iddqd_timer.start()
	else:
		_iddqd_timer.stop()


# Background animations and menu sequence

func _prepare_background_animation() -> void:
	var combined := Animation.new()
	var duration := 0.0

	for clip_name in BACKGROUND_CLIPS:
		var clip := _animation_player.get_animation(clip_name)
		duration = maxf(duration, clip.length)
		for track_index in range(clip.get_track_count()):
			clip.copy_track(track_index, combined)

	combined.length = duration
	combined.loop_mode = Animation.LOOP_NONE

	var library := AnimationLibrary.new()
	library.add_animation(&"background", combined)
	_animation_player.add_animation_library(&"menu", library)


func _play_menu_sequence() -> void:
	_wipe_material.set_shader_parameter(&"hologram_enabled", false)
	_wipe_material.set_shader_parameter(&"wipe_direction", -1.0)

	_wipe_animation.play_backwards(&"corner_wipe")
	_wipe_animation.seek(_wipe_animation.current_animation_length, true)
	_animation_player.play(&"menu/background")
	_animation_player.seek(0.0, true)
	await _animation_player.animation_finished

	_wipe_material.set_shader_parameter(&"hologram_enabled", true)
	_wipe_material.set_shader_parameter(&"wipe_direction", 1.0)
	_wipe_animation.play(&"corner_wipe")
	_wipe_animation.seek(0.0, true)


# Transition layout

func _resize_corner_stripe() -> void:
	_wipe_material.set_shader_parameter(&"canvas_size", _corner_wipe.size)
	_wipe_material.set_shader_parameter(&"stripe_width", _settings_button.size.y * 0.5)
