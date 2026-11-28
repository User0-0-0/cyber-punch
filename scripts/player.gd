extends CharacterBody3D


# --- Initial ---

enum State { IDLE, WALK, FALL, BASIC_HIT_1, BASIC_HIT_2, HEAVY_HIT, BLOCK, DODGE, HURT, DEAD, CONFUSE }
enum Mode { NORMAL, COMBAT }

signal state_changed(previous: State, current: State)
signal health_changed(current: float, maximum: float)
signal attack_started

const MAX_LOOK_PITCH := deg_to_rad(80.0)
const OVERRIDE_LOOK_SPEED := 20.0
const OVERRIDE_LOOK_TOLERANCE := deg_to_rad(0.5)
const MOUSE_LOOK_INPUT := &"mouse_look"
const MOUSE_CAPTURE_INPUT := &"mouse_capture"
const CHANGE_STYLE_INPUT := &"change_style"
const COMBAT_INPUT_BUFFER_SIZE := 2
const HURT_COOLDOWN := 2.0
const FighterAnimationTree = preload("res://scripts/animation_control.gd")
const PlayerHUD = preload("res://scripts/player_hud.gd")
const SceneOverlay = preload("res://scripts/scene_overlay.gd")
const DEATH_MENU := preload("res://scences/death_menu.tscn")
const DEATH_MENU_FADE_SECONDS := 0.55
const ATTACK_STATES: Array[State] = [State.BASIC_HIT_1, State.BASIC_HIT_2, State.HEAVY_HIT]
const COMBAT_INPUTS: Dictionary[StringName, State] = {
	&"basic_hit_1": State.BASIC_HIT_1,
	&"basic_hit_2": State.BASIC_HIT_2,
	&"heavy_hit": State.HEAVY_HIT,
	&"block": State.BLOCK,
	&"dodge": State.DODGE,
}
const COMBAT_ANIMATIONS: Dictionary[State, StringName] = {
	State.BASIC_HIT_1: &"basic_attack_1",
	State.BASIC_HIT_2: &"basic_attack_2",
	State.HEAVY_HIT: &"heavy_attack",
	State.BLOCK: &"block",
	State.DODGE: &"dodge",
}

@export_group("Movement")
@export_range(0.1, 20.0, 0.1) var move_speed: float = 4.0
@export_range(0.1, 60.0, 0.1) var acceleration: float = 16.0
@export_range(0.1, 60.0, 0.1) var deceleration: float = 20.0
@export_range(0.0, 1.0, 0.05) var air_control: float = 0.35
@export var movement_camera: Camera3D

@export_group("Mouse Look")
@export_range(0.01, 1.0, 0.01) var mouse_sensitivity: float = 0.12

@export_group("Combat")
@export_range(1.0, 1000.0, 1.0) var max_health := 150.0

@onready var animation_tree: AnimationTree = $AnimationTree
@onready var health := max_health:
	set(value):
		if health != value:
			health = value
			health_changed.emit(health, max_health)
@onready var _strike_tracing := $Node
@onready var _hud := get_node_or_null("%PlayerHUD") as PlayerHUD

var state: State = State.FALL
var mode: Mode = Mode.NORMAL:
	set(value):
		if mode == value:
			return
		mode = value
		if is_node_ready() and not COMBAT_ANIMATIONS.has(state) and not _is_reacting():
			_play_locomotion_animation()

var style_switch_enabled := false
var _pending_style_switches := 0
var _combat_animation: StringName
var _combat_animation_started := false
var _combat_chain_allowed := false
var _combat_input_buffer: Array[State] = []
var _input_locked := false
var _allowed_inputs: Array[StringName] = []
var _movement_overridden := false
var _override_direction := Vector3.ZERO
var _hurt_cooldown_left := 0.0
var _confuse_time_left := 0.0


# --- Game Cycles ---

func _enter_tree() -> void:
	add_to_group(&"fighter")


func _ready() -> void:
	animation_tree.mixer_applied.connect(_on_animation_applied)
	animation_tree.animation_finished.connect(_on_animation_finished)
	_strike_tracing.able_to_proceed.connect(_on_attack_finished)
	_strike_tracing.strike_collision.connect(_on_strike_collision)
	GameManager.to_save.player_style_changed.connect(_apply_fighting_style)
	_apply_fighting_style(GameManager.to_save.player_style)
	if not is_instance_valid(movement_camera):
		movement_camera = find_child("FirstPersonCamera", true, false) as Camera3D
	if _hud != null:
		health_changed.connect(_hud.set_health)
		_hud.set_health(health, max_health)
	if _has_active_player_camera():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if not _has_active_player_camera() or state == State.DEAD:
		return

	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if (event is InputEventMouseMotion and _is_input_allowed(MOUSE_LOOK_INPUT)
				and not _movement_overridden and not _is_reacting()):
			var motion := (event as InputEventMouseMotion).screen_relative
			rotate_y(deg_to_rad(-motion.x * mouse_sensitivity))
			movement_camera.rotation.x = clampf(
				movement_camera.rotation.x - deg_to_rad(motion.y * mouse_sensitivity),
				-MAX_LOOK_PITCH,
				MAX_LOOK_PITCH
			)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed(&"ui_cancel") and _is_input_allowed(&"ui_cancel"):
			_combat_input_buffer.clear()
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			get_viewport().set_input_as_handled()
		elif (style_switch_enabled and not _movement_overridden
				and _is_input_allowed(CHANGE_STYLE_INPUT) and event.is_action_pressed(CHANGE_STYLE_INPUT)):
			_pending_style_switches += 1
			_try_switch_style()
			get_viewport().set_input_as_handled()
		elif not _movement_overridden and not _is_reacting():
			_handle_combat_input(event)
	elif event is InputEventMouseButton and _is_input_allowed(MOUSE_CAPTURE_INPUT):
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	_hurt_cooldown_left = maxf(0.0, _hurt_cooldown_left - delta)
	_confuse_time_left = maxf(0.0, _confuse_time_left - delta)
	var reacting := _is_reacting()
	var direction := Vector3.ZERO if reacting else _get_requested_direction()
	if _movement_overridden and not direction.is_zero_approx():
		turn_toward_direction(direction, delta)
	var in_combat_action := COMBAT_ANIMATIONS.has(state)
	if not in_combat_action and not reacting:
		_change_state(_get_locomotion_state(direction))
	if (state == State.BLOCK and _combat_animation_started and not animation_tree.is_action_blending()
			and (not _is_input_allowed(&"block") or not Input.is_action_pressed(&"block")
				or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)):
		stop_action()

	var movement_state := _get_movement_state(direction) if state == State.CONFUSE else state
	if state == State.CONFUSE:
		animation_tree.play_locomotion(mode == Mode.COMBAT, movement_state == State.WALK)
	match movement_state:
		State.WALK:
			_update_horizontal_velocity(direction, acceleration, delta)
		State.FALL:
			var rate := acceleration if not direction.is_zero_approx() else deceleration
			_update_horizontal_velocity(direction, rate * air_control, delta)
		_:
			_update_horizontal_velocity(Vector3.ZERO, deceleration, delta)

	if not is_on_floor():
		velocity += get_gravity() * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0

	_strike_tracing.move_fighter(delta)
	if not in_combat_action and not reacting:
		_change_state(_get_locomotion_state(direction))
	_try_switch_style()
	_try_play_buffered_action()


# --- Main Logic ---

func _handle_combat_input(event: InputEvent) -> void:
	for input_action in COMBAT_INPUTS:
		if _is_input_allowed(input_action) and event.is_action_pressed(input_action):
			var next_state := COMBAT_INPUTS[input_action]
			if _confuse_time_left > 0.0 and next_state in ATTACK_STATES:
				return
			if next_state == State.HEAVY_HIT and not animation_tree.is_heavy_attack_ready():
				return
			mode = Mode.COMBAT
			if _combat_input_buffer.size() < COMBAT_INPUT_BUFFER_SIZE:
				_combat_input_buffer.push_back(next_state)
			_try_play_buffered_action()
			get_viewport().set_input_as_handled()
			return


func _try_play_buffered_action() -> void:
	if _combat_input_buffer.is_empty() or _pending_style_switches > 0 or _is_reacting():
		return
	if _movement_overridden or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or not _has_active_player_camera():
		_combat_input_buffer.clear()
		return

	var chaining := COMBAT_ANIMATIONS.has(state)
	if not is_on_floor() or (chaining and not _combat_chain_allowed):
		return

	var next_state: State = _combat_input_buffer.pop_front()
	var action := COMBAT_ANIMATIONS[next_state]
	if play_action(action, chaining):
		_combat_animation = action
		_combat_animation_started = false
		_combat_chain_allowed = false
		_change_state(next_state)
		if next_state in ATTACK_STATES:
			attack_started.emit()


func _on_attack_finished() -> void:
	if _combat_animation_started and COMBAT_ANIMATIONS.has(state):
		_combat_chain_allowed = true
		_try_play_buffered_action()


func _on_animation_applied() -> void:
	if not COMBAT_ANIMATIONS.has(state):
		return
	var action: StringName = animation_tree.get_current_action()
	if action == _combat_animation:
		_combat_animation_started = true
	elif _combat_animation_started and action == &"idle" and not animation_tree.is_action_blending():
		_change_state(_get_locomotion_state(_get_requested_direction()))
		_try_play_buffered_action()


func take_hit(damage: float, zone_kind: CombatZone.Kind = CombatZone.Kind.TORSO, attacker: CharacterBody3D = null) -> void:
	if not is_alive() or damage <= 0.0:
		return
	_strike_tracing.start_knockback(attacker, zone_kind == CombatZone.Kind.FOREARM and is_blocking())
	health = maxf(0.0, health - damage)
	if not is_alive():
		_interrupt_for_hit()
		_change_state(State.DEAD)
		for area in find_children("*", "Area3D", true, false):
			if area is CombatZone:
				area.set_deferred("collision_layer", 0)
		if not play_action(&"death", true):
			_show_death_menu.call_deferred()
	elif zone_kind == CombatZone.Kind.SHIN and not animation_tree.is_playing_attack():
		_interrupt_for_hit()
		_confuse_time_left = CombatZone.CONFUSE_DURATION
		_change_state(State.CONFUSE)
	elif _hurt_cooldown_left <= 0.0 and state != State.HURT:
		_interrupt_for_hit()
		if play_action(&"hurt", true):
			_hurt_cooldown_left = HURT_COOLDOWN
			_change_state(State.HURT)
		else:
			_change_state(_get_locomotion_state(_get_requested_direction()))


func _show_death_menu() -> void:
	if not is_inside_tree():
		return
	var overlay := SceneOverlay.new()
	overlay.name = "DeathOverlay"
	overlay.layer = 11
	overlay.dismiss_on_cancel = false
	var menu := DEATH_MENU.instantiate() as Control
	menu.modulate.a = 0.0
	overlay.set_content(menu)
	var scene := get_tree().current_scene
	if scene == null:
		scene = self
	scene.add_child(overlay)
	var fade := menu.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	fade.tween_property(menu, "modulate:a", 1.0, DEATH_MENU_FADE_SECONDS)


func _interrupt_for_hit() -> void:
	_combat_input_buffer.clear()
	_combat_animation_started = false
	_combat_chain_allowed = false
	_strike_tracing.cancel_strike()
	animation_tree.interrupt_action()


func _on_animation_finished(animation_name: StringName) -> void:
	if state == State.DEAD and animation_name == &"main/death":
		_show_death_menu.call_deferred()
	elif state == State.HURT and animation_name == &"main/hurt":
		_change_state(_get_locomotion_state(_get_requested_direction()))


func _on_strike_collision(zone: CombatZone, progress_percent: float, attack_action: StringName) -> void:
	var target := zone.fighter
	if is_instance_valid(target) and target.has_method("take_hit"):
		var damage := calculate_damage(zone.kind, progress_percent, attack_action, GameManager.general.player_damage_multiplier)
		target.take_hit(damage, zone.kind, self)
		if _hud != null:
			_hud.show_successful_hit()


static func calculate_damage(
	zone_kind: CombatZone.Kind, progress_percent := 100.0, attack_action: StringName = &"",
	damage_multiplier := GameManager.DEFAULT_PLAYER_DAMAGE_MULTIPLIER
) -> float:
	var base_damage: float
	match zone_kind:
		CombatZone.Kind.HEAD:
			base_damage = 10.0
		CombatZone.Kind.TORSO:
			base_damage = 4.0
		CombatZone.Kind.FOREARM, CombatZone.Kind.SHIN:
			base_damage = 0.5
		_:
			return 0.0

	var attack_multiplier := 1.0
	match attack_action:
		&"basic_attack_1", &"basic_attack_2":
			attack_multiplier = randf_range(1.0, 1.5)
		&"heavy_attack":
			attack_multiplier = randf_range(2.0, 3.0)
	return base_damage * (clampf(progress_percent, 0.0, 100.0) / 100.0) * attack_multiplier * damage_multiplier


func is_alive() -> bool:
	return health > 0.0


func is_blocking() -> bool:
	return animation_tree.get_current_action() == &"block"


func show_victory() -> void:
	if _hud != null:
		_hud.show_victory()


func set_hud_enabled(enabled: bool) -> void:
	if _hud != null:
		_hud.enabled = enabled


func set_input_locked(locked: bool, allowed_inputs: Array[StringName] = []) -> void:
	_input_locked = locked
	_allowed_inputs = allowed_inputs.duplicate()
	_combat_input_buffer.clear()
	_pending_style_switches = 0


func _is_reacting() -> bool:
	return state == State.HURT or state == State.DEAD


func override_movement(direction: Vector3) -> void:
	_override_direction = Vector3(direction.x, 0.0, direction.z).limit_length()
	_movement_overridden = true
	_combat_input_buffer.clear()
	if COMBAT_ANIMATIONS.has(state):
		stop_action()
		_change_state(_get_locomotion_state(_override_direction))


func turn_toward_direction(direction: Vector3, delta: float) -> bool:
	var target_yaw := atan2(direction.x, direction.z)
	var weight := 1.0 - exp(-OVERRIDE_LOOK_SPEED * delta)
	var yaw := lerp_angle(global_rotation.y, target_yaw, weight)
	var yaw_aligned := absf(angle_difference(yaw, target_yaw)) <= OVERRIDE_LOOK_TOLERANCE
	global_rotation.y = target_yaw if yaw_aligned else yaw

	if not _has_active_player_camera():
		return yaw_aligned
	var pitch := lerpf(movement_camera.rotation.x, 0.0, weight)
	var pitch_aligned := absf(pitch) <= OVERRIDE_LOOK_TOLERANCE
	movement_camera.rotation.x = 0.0 if pitch_aligned else pitch
	return yaw_aligned and pitch_aligned


func release_movement_override() -> void:
	_movement_overridden = false


func _change_state(next_state: State) -> void:
	if state == next_state:
		return
	var previous := state
	state = next_state
	if not COMBAT_ANIMATIONS.has(state) and not _is_reacting():
		_play_locomotion_animation()
	state_changed.emit(previous, state)


func _update_horizontal_velocity(direction: Vector3, rate: float, delta: float) -> void:
	var horizontal := Vector2(velocity.x, velocity.z)
	var target := Vector2(direction.x, direction.z) * move_speed
	horizontal = horizontal.move_toward(target, rate * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.y


# --- Additional Functions ---

func _has_active_player_camera() -> bool:
	return is_instance_valid(movement_camera) and is_ancestor_of(movement_camera) and movement_camera.is_current()


func _get_requested_direction() -> Vector3:
	if _movement_overridden:
		return _override_direction
	return _get_move_direction(_get_movement_input())


func _get_movement_input() -> Vector2:
	if not _input_locked:
		return Input.get_vector(&"left", &"right", &"forward", &"backward")
	return Vector2(
		_get_allowed_action_strength(&"right") - _get_allowed_action_strength(&"left"),
		_get_allowed_action_strength(&"backward") - _get_allowed_action_strength(&"forward")
	).limit_length()


func _get_allowed_action_strength(action: StringName) -> float:
	return Input.get_action_strength(action) if _is_input_allowed(action) else 0.0


func _is_input_allowed(action: StringName) -> bool:
	return not _input_locked or action in _allowed_inputs


func _get_locomotion_state(direction: Vector3) -> State:
	return State.CONFUSE if _confuse_time_left > 0.0 else _get_movement_state(direction)


func _get_movement_state(direction: Vector3) -> State:
	if not is_on_floor():
		return State.FALL
	return State.IDLE if direction.is_zero_approx() else State.WALK


func _get_move_direction(input_vector: Vector2) -> Vector3:
	var view_basis := movement_camera.global_basis if is_instance_valid(movement_camera) else global_basis
	var forward := -view_basis.z
	forward.y = 0.0
	if forward.is_zero_approx():
		forward = -global_basis.z
		forward.y = 0.0
	if forward.is_zero_approx():
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var right := forward.cross(Vector3.UP).normalized()
	return (right * input_vector.x - forward * input_vector.y).limit_length(1.0)


func _play_locomotion_animation() -> void:
	animation_tree.play_locomotion(mode == Mode.COMBAT, state == State.WALK)


func _try_switch_style() -> void:
	if _pending_style_switches == 0 or not style_switch_enabled or not _is_input_allowed(CHANGE_STYLE_INPUT):
		return
	if _movement_overridden or _is_reacting() or COMBAT_ANIMATIONS.has(state) or not animation_tree.active:
		return

	var progress := GameManager.to_save
	var unlocked := progress.get_unlocked_styles()
	var styles := GameManager.CAMPAIGN_STYLE_ORDER.filter(
		func(style: GameManager.Martial_arts) -> bool: return style in unlocked
	)
	if not styles.is_empty():
		var current_index := styles.find(progress.player_style)
		var next_index := (current_index + _pending_style_switches) % styles.size()
		progress.player_style = styles[next_index]
	_pending_style_switches = 0


func _apply_fighting_style(style: GameManager.Martial_arts) -> void:
	if animation_tree.style != style:
		animation_tree.set_style(style)
	_play_locomotion_animation()


func play_action(action: StringName, immediate := false) -> bool:
	if _confuse_time_left > 0.0 and action in FighterAnimationTree.ATTACK_ACTIONS:
		return false
	return animation_tree.play_action(action, immediate)


func stop_action() -> void:
	_strike_tracing.cancel_strike()
	animation_tree.stop_action()


func get_current_animation_name() -> StringName:
	return animation_tree.get_current_animation_name()
