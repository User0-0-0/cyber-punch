extends CharacterBody3D


# --- Initial ---

enum State { IDLE, WALK, FALL, BASIC_HIT_1, BASIC_HIT_2, HEAVY_HIT, BLOCK, DODGE, COMBAT }
enum AIState { ORBIT, ATTACK, STAGGER, DEAD, CONFUSE }
enum AttackPhase { APPROACH, STRIKE }

signal state_changed(previous: State, current: State)
signal health_changed(current: float, maximum: float)
signal ai_state_changed(previous: AIState, current: AIState)
signal attack_ready
signal attack_token_returned
signal attack_blocked(target: CharacterBody3D)
signal locked_attack_started

const BOSS_MAX_HEALTH := 500.0
const BOSS_HEALTH_PHASES := 10
const ATTACK_PHASE_TIMEOUT := 3.0
const ORBIT_WAIT := 2.0
const ORBIT_MOVE_MIN := 0.8
const ORBIT_MOVE_MAX := 2.5
const HURT_COOLDOWN := 2.0
const CORPSE_LIFETIME := 3.0
const CHARACTER_COLLISION_LAYER := 2
const REACTION_RANGE_MULTIPLIER := 1.5
const REACTION_BLOCK_DURATION := 0.5
const BLOCK_CHANCE := 0.3
const DODGE_CHANCE := 0.6
const Player = preload("res://scripts/player.gd")
const ColorChanger = preload("res://scripts/color_changer.gd")
const FighterAnimationTree = preload("res://scripts/animation_control.gd")
const ATTACK_STATES: Array[State] = [State.BASIC_HIT_1, State.BASIC_HIT_2, State.HEAVY_HIT]
const BASIC_ATTACK_STATES: Array[State] = [State.BASIC_HIT_1, State.BASIC_HIT_2]
const COMBAT_ACTIONS: Dictionary[State, StringName] = {
	State.BASIC_HIT_1: &"basic_attack_1",
	State.BASIC_HIT_2: &"basic_attack_2",
	State.HEAVY_HIT: &"heavy_attack",
	State.BLOCK: &"block",
	State.DODGE: &"dodge",
}

@export var is_boss := false:
	set(value):
		is_boss = value
		if is_boss and not is_node_ready():
			max_health = BOSS_MAX_HEALTH
@export var style: GameManager.Martial_arts = GameManager.Martial_arts.BOXING:
	set(value):
		if not is_node_ready():
			style = value
			return
		if style == value or not animation_tree.set_style(value):
			return
		style = value
		_color_changer.set_style(style)
		_action_started = false
		_play_state_animation()

@export_range(0.1, 10.0, 0.1) var move_speed: float = 3.0
@export_range(1.0, 10.0, 0.1) var orbit_distance := 3.5
@export_range(0.5, 3.0, 0.05) var strike_distance := 1.0
@export_range(1.0, 1000.0, 1.0) var max_health := 50.0
@export_range(0.0, 2.0, 0.1, "or_greater") var damage_multiplier := 1.0

@onready var animation_tree: AnimationTree = $AnimationTree
@onready var health := max_health:
	set(value):
		if health != value:
			health = value
			health_changed.emit(health, max_health)
@onready var _strike_tracing := $Node
@onready var _model: Node3D = $player_animatinos
@onready var _proximity := $RayCast
@onready var _color_changer: ColorChanger = $Color_changer
@onready var _health_bar: Sprite3D = $HP_bar
@onready var _health_viewport: SubViewport = $HP_bar/SubViewport
@onready var _health_fill: ProgressBar = $HP_bar/SubViewport/Health/Track/Fill


var ai_state: AIState = AIState.ORBIT
var move_direction := Vector3.ZERO
var state: State = State.IDLE:
	set(value):
		if state == value:
			return
		var previous := state
		state = value
		_action_started = false
		if is_node_ready():
			_play_state_animation()
		state_changed.emit(previous, state)

var _boss_style_phase := 0
var _action_started := false
var _ai_locked := false
var _locked_action: StringName
var _walking := false
var _movement_overridden := false
var _override_direction := Vector3.ZERO
var _combat_target: Node3D
var _read_target_state: Callable
var _attack_phase: AttackPhase
var _attack_ready_announced := false
var _phase_time_left := 0.0
var _block_time_left := 0.0
var _avoidance_direction := Vector3.ZERO
var _orbit_side := 0.0
var _orbit_time_left := ORBIT_WAIT
var _hurt_cooldown_left := 0.0
var _confuse_time_left := 0.0
var _health_flash: Tween


# --- Game Cycles ---

func _enter_tree() -> void:
	add_to_group(&"fighter")


func _ready() -> void:
	_health_bar.texture = _health_viewport.get_texture()
	if is_boss:
		_health_bar.hide()
		_color_changer.tint_target = ColorChanger.TintTarget.SECOND
	_health_fill.max_value = max_health
	_health_fill.value = health
	if style != animation_tree.style and not animation_tree.set_style(style):
		style = animation_tree.style
	_color_changer.set_style(style)
	_strike_tracing.able_to_proceed.connect(_on_strike_finished)
	_strike_tracing.strike_collision.connect(_on_strike_collision)
	animation_tree.animation_finished.connect(_on_animation_finished)
	_proximity.avoidance_changed.connect(_on_avoidance_changed)
	_play_state_animation()


func _physics_process(delta: float) -> void:
	_hurt_cooldown_left = maxf(0.0, _hurt_cooldown_left - delta)
	_confuse_time_left = maxf(0.0, _confuse_time_left - delta)
	if ai_state == AIState.CONFUSE and _confuse_time_left <= 0.0:
		_change_ai_state(AIState.ORBIT)
	if _ai_locked:
		_update_locked_action()
	elif not _movement_overridden:
		if is_boss:
			_update_boss_style()
		_update_ai(delta)
		_update_combat_action(delta)
	var movement := Vector3.ZERO
	if _can_walk():
		var direction := _get_move_direction()
		var moving := not direction.is_zero_approx()
		if moving != _walking:
			_walking = moving
			animation_tree.play_locomotion(state == State.COMBAT, moving)
		if moving:
			movement = direction * move_speed
		if _movement_overridden and moving:
			_face_direction(direction)
		elif not _movement_overridden and is_instance_valid(_combat_target):
			_face_direction(_horizontal_offset_to_target())
		elif moving:
			_face_direction(direction)

	velocity.x = movement.x
	velocity.z = movement.z
	if not is_on_floor():
		velocity += get_gravity() * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0
	_strike_tracing.move_fighter(delta)


# --- Main Logic ---

func AI_locker(action: StringName = &"", locked: bool = true) -> void:
	var next_action := (&"neutral_idle" if action.is_empty() else action) if locked else &""
	if _ai_locked == locked and _locked_action == next_action:
		return
	_ai_locked = locked
	_locked_action = next_action
	_attack_ready_announced = false
	move_direction = Vector3.ZERO
	_walking = false
	if not is_node_ready() or ai_state == AIState.DEAD:
		return
	if ai_state == AIState.ATTACK:
		_change_ai_state(AIState.ORBIT)
	_strike_tracing.cancel_strike()
	if ai_state == AIState.STAGGER:
		return
	animation_tree.interrupt_action()
	if _ai_locked:
		state = State.IDLE
	else:
		_resume_movement(ai_state)


func _update_locked_action() -> void:
	if ai_state == AIState.ORBIT and animation_tree.active and animation_tree.get_current_action() != _locked_action:
		_play_locked_action()


func _play_locked_action() -> void:
	if animation_tree.play_action(_locked_action, true) and _locked_action in FighterAnimationTree.ATTACK_ACTIONS:
		locked_attack_started.emit()


func set_combat_target(target: Node3D) -> void:
	if ai_state == AIState.DEAD or _combat_target == target:
		return
	_combat_target = target
	_attack_ready_announced = false
	if _ai_locked:
		return
	if ai_state == AIState.ATTACK:
		_change_ai_state(AIState.ORBIT)
		_interrupt_attack()
	if ai_state == AIState.ORBIT:
		move_direction = Vector3.ZERO
		_start_orbit_wait()
		if not _movement_overridden:
			state = State.COMBAT if target != null else State.IDLE


func grant_attack_token(read_target_state: Callable) -> bool:
	if not is_ready_to_attack():
		return false
	_read_target_state = read_target_state
	_prepare_next_strike()
	_change_ai_state(AIState.ATTACK)
	react_to_player_attack()
	return true


func get_target_state() -> Variant:
	return _read_target_state.call() if _read_target_state.is_valid() else null


func react_to_player_attack() -> void:
	if ai_state != AIState.ATTACK or not is_on_floor() or not is_instance_valid(_combat_target):
		return
	if state == State.BLOCK or state == State.DODGE or not animation_tree.active:
		return
	if get_target_state() not in Player.ATTACK_STATES:
		return
	var offset := _horizontal_offset_to_target()
	if offset.length() > strike_distance * REACTION_RANGE_MULTIPLIER:
		return
	if _attack_phase == AttackPhase.STRIKE:
		_interrupt_attack()
	_start_combat_action(_pick_attack_response(), offset.normalized())


func _pick_attack_response() -> State:
	var roll := randf()
	if not animation_tree.is_heavy_attack_ready():
		return State.BLOCK if roll < BLOCK_CHANCE / (BLOCK_CHANCE + DODGE_CHANCE) else State.DODGE
	if roll < BLOCK_CHANCE:
		return State.BLOCK
	if roll < BLOCK_CHANCE + DODGE_CHANCE:
		return State.DODGE
	return State.HEAVY_HIT


func take_hit(damage: float, zone_kind: CombatZone.Kind = CombatZone.Kind.TORSO, attacker: CharacterBody3D = null) -> void:
	if not is_alive() or damage <= 0.0:
		return
	var blocked := zone_kind == CombatZone.Kind.FOREARM and is_blocking()
	var knockback_multiplier := 1.0
	if is_boss:
		knockback_multiplier = 2.0 if blocked else 3.0
	_strike_tracing.start_knockback(attacker, blocked, knockback_multiplier)
	health = maxf(0.0, health - damage)
	_update_health_bar_after_hit()
	if not is_alive():
		_strike_tracing.stop_knockback()
		_change_ai_state(AIState.DEAD)
		_interrupt_attack()
		set_deferred("collision_layer", 0)
		set_collision_mask_value.call_deferred(CHARACTER_COLLISION_LAYER, false)
		for area in _model.find_children("*", "Area3D", true, false):
			if area is CombatZone:
				area.set_deferred("collision_layer", 0)
		animation_tree.play_action(&"death", true)
	elif zone_kind == CombatZone.Kind.SHIN and not animation_tree.is_playing_attack():
		_interrupt_attack()
		_confuse_time_left = CombatZone.CONFUSE_DURATION
		_resume_movement(AIState.CONFUSE)
	elif _hurt_cooldown_left <= 0.0 and ai_state != AIState.STAGGER:
		_change_ai_state(AIState.STAGGER)
		_interrupt_attack()
		if animation_tree.play_action(&"hurt", true):
			_hurt_cooldown_left = HURT_COOLDOWN
		else:
			_finish_hurt()


func _on_animation_finished(animation_name: StringName) -> void:
	if ai_state == AIState.DEAD and animation_name == &"main/death":
		await get_tree().create_timer(CORPSE_LIFETIME, false).timeout
		hide()
		queue_free()
	elif ai_state == AIState.STAGGER and animation_name == &"main/hurt":
		_finish_hurt()
	elif (_ai_locked and ai_state == AIState.ORBIT and animation_tree.active
			and animation_tree.get_current_action() == _locked_action and get_current_animation_name() == animation_name):
		_play_locked_action()


func _finish_hurt() -> void:
	_resume_movement(AIState.CONFUSE if _confuse_time_left > 0.0 else AIState.ORBIT)


func _resume_movement(next_ai_state: AIState) -> void:
	_change_ai_state(next_ai_state)
	var next_state := state
	if not _movement_overridden:
		next_state = State.COMBAT if is_instance_valid(_combat_target) else State.IDLE
	if state == next_state:
		_play_state_animation()
	else:
		state = next_state


func _on_strike_collision(zone: CombatZone, progress_percent: float, attack_action: StringName) -> void:
	var target := zone.fighter
	if is_instance_valid(target) and target.has_method("take_hit"):
		if zone.kind == CombatZone.Kind.FOREARM and target.is_blocking():
			attack_blocked.emit(target)
		var multiplier := GameManager.general.enemy_damage_multiplier * damage_multiplier
		var damage := Player.calculate_damage(zone.kind, progress_percent, attack_action, multiplier)
		target.take_hit(damage, zone.kind, self)


func is_alive() -> bool:
	return health > 0.0


func is_blocking() -> bool:
	return animation_tree.get_current_action() == &"block"


func show_health_bar() -> void:
	if not is_boss and is_alive():
		_health_bar.show()


func _update_health_bar_after_hit() -> void:
	_health_fill.value = health
	if _health_flash:
		_health_flash.kill()
	if not is_alive():
		_health_bar.hide()
		return
	if not _health_bar.visible:
		return

	_health_bar.modulate.a = 0.2
	_health_flash = create_tween()
	_health_flash.tween_property(_health_bar, "modulate:a", 1.0, 0.08)
	_health_flash.tween_property(_health_bar, "modulate:a", 0.2, 0.07)
	_health_flash.tween_property(_health_bar, "modulate:a", 1.0, 0.12)


func override_movement(direction: Vector3) -> void:
	_override_direction = Vector3(direction.x, 0.0, direction.z).limit_length()
	_movement_overridden = true
	_attack_ready_announced = false
	if ai_state == AIState.ATTACK:
		_change_ai_state(AIState.ORBIT)
		_interrupt_attack()
	if COMBAT_ACTIONS.has(state):
		state = State.COMBAT


func release_movement_override() -> void:
	if not _movement_overridden:
		return
	_movement_overridden = false
	if is_node_ready():
		show_health_bar()
		if ai_state == AIState.ORBIT and is_instance_valid(_combat_target):
			state = State.COMBAT
		else:
			_play_state_animation()


func _update_boss_style() -> void:
	if not animation_tree.active or ai_state in [AIState.STAGGER, AIState.DEAD] or COMBAT_ACTIONS.has(state):
		return

	var lost_fraction := (max_health - health) / max_health
	var phase := mini(floori(lost_fraction * BOSS_HEALTH_PHASES), BOSS_HEALTH_PHASES - 1)
	if phase <= _boss_style_phase:
		return

	var styles := GameManager.CAMPAIGN_STYLE_ORDER
	var next_index := (styles.find(style) + phase - _boss_style_phase) % styles.size()
	style = styles[next_index] as GameManager.Martial_arts
	_boss_style_phase = phase


func _update_ai(delta: float) -> void:
	if ai_state == AIState.DEAD or ai_state == AIState.STAGGER:
		return
	if not is_instance_valid(_combat_target):
		if ai_state == AIState.ATTACK:
			_change_ai_state(AIState.ORBIT)
			_interrupt_attack()
		return

	var offset := _horizontal_offset_to_target()
	if ai_state == AIState.ORBIT or ai_state == AIState.CONFUSE:
		_update_orbit(offset, delta)
	else:
		_update_attack(offset, delta)


func _update_orbit(offset: Vector3, delta: float) -> void:
	var attack_available := is_ready_to_attack()
	if attack_available and not _attack_ready_announced:
		attack_ready.emit()
	_attack_ready_announced = attack_available

	_orbit_time_left -= delta
	if _orbit_time_left <= 0.0:
		if is_zero_approx(_orbit_side):
			_orbit_side = -1.0 if randf() < 0.5 else 1.0
			_orbit_time_left = randf_range(ORBIT_MOVE_MIN, ORBIT_MOVE_MAX)
		else:
			_start_orbit_wait()

	if is_zero_approx(_orbit_side):
		move_direction = Vector3.ZERO
		return

	var toward := offset.normalized()
	var radial_speed := clampf(offset.length() - orbit_distance, -1.0, 1.0)
	var tangent := toward.cross(Vector3.UP)
	move_direction = (toward * radial_speed + tangent * 0.45 * _orbit_side).limit_length()


func _start_orbit_wait() -> void:
	_orbit_side = 0.0
	_orbit_time_left = ORBIT_WAIT


func _update_attack(offset: Vector3, delta: float) -> void:
	_phase_time_left -= delta
	if _phase_time_left <= 0.0:
		_change_ai_state(AIState.ORBIT)
		_interrupt_attack()
		return

	var distance := offset.length()
	var toward := offset.normalized()
	if _attack_phase == AttackPhase.STRIKE:
		return
	if distance <= strike_distance and is_on_floor():
		_start_combat_action(_pick_attack(), toward)
	else:
		move_direction = toward * clampf(distance - strike_distance, 0.35, 1.0)


func _pick_attack() -> State:
	var choices := ATTACK_STATES if animation_tree.is_heavy_attack_ready() else BASIC_ATTACK_STATES
	return choices.pick_random()


func _start_combat_action(next_state: State, toward: Vector3) -> void:
	move_direction = Vector3.ZERO
	_face_direction(toward)
	_attack_phase = AttackPhase.STRIKE
	_phase_time_left = ATTACK_PHASE_TIMEOUT
	_block_time_left = REACTION_BLOCK_DURATION if next_state == State.BLOCK else 0.0
	state = next_state


func _update_combat_action(delta: float) -> void:
	if not COMBAT_ACTIONS.has(state):
		return
	var action: StringName = animation_tree.get_current_action()
	if action == COMBAT_ACTIONS[state]:
		_action_started = true
		if state == State.BLOCK and _block_time_left > 0.0:
			_block_time_left -= delta
			if _block_time_left <= 0.0:
				animation_tree.stop_action()
	elif _action_started and action == &"idle" and not animation_tree.is_action_blending():
		if ai_state == AIState.ATTACK and _attack_phase == AttackPhase.STRIKE:
			_prepare_next_strike()
		else:
			state = State.COMBAT


func _on_strike_finished() -> void:
	if not _ai_locked and can_begin_strike():
		_prepare_next_strike()


func _prepare_next_strike() -> void:
	_attack_phase = AttackPhase.APPROACH
	_phase_time_left = ATTACK_PHASE_TIMEOUT
	move_direction = Vector3.ZERO
	state = State.COMBAT


func _interrupt_attack() -> void:
	move_direction = Vector3.ZERO
	_strike_tracing.cancel_strike()
	if _ai_locked or COMBAT_ACTIONS.has(state):
		state = State.IDLE if _ai_locked else State.COMBAT
		animation_tree.interrupt_action()


func _change_ai_state(next_state: AIState) -> void:
	if ai_state == next_state:
		return
	var previous := ai_state
	ai_state = next_state
	_attack_ready_announced = false
	if previous == AIState.ATTACK:
		_read_target_state = Callable()
		attack_token_returned.emit()
	if ai_state == AIState.ORBIT:
		_start_orbit_wait()
	ai_state_changed.emit(previous, ai_state)


func _play_state_animation() -> void:
	if _ai_locked or ai_state == AIState.DEAD or ai_state == AIState.STAGGER:
		return
	if COMBAT_ACTIONS.has(state) and not _movement_overridden:
		animation_tree.play_action(COMBAT_ACTIONS[state], ai_state == AIState.ATTACK and _attack_phase == AttackPhase.STRIKE)
	else:
		_walking = _can_walk() and not _get_move_direction().is_zero_approx()
		animation_tree.play_locomotion(state == State.COMBAT, _walking)


func _on_avoidance_changed(direction: Vector3) -> void:
	_avoidance_direction = direction


# --- Additional Functions ---

func is_ready_to_attack() -> bool:
	return (
		ai_state == AIState.ORBIT
		and not _ai_locked
		and not _movement_overridden
		and is_on_floor()
		and is_instance_valid(_combat_target)
		and not _combat_target.is_queued_for_deletion()
		and not is_queued_for_deletion()
	)


func can_begin_strike() -> bool:
	if _ai_locked:
		return (ai_state == AIState.ORBIT and animation_tree.get_current_action() == _locked_action
			and _locked_action in FighterAnimationTree.ATTACK_ACTIONS)
	return ai_state == AIState.ATTACK and _attack_phase == AttackPhase.STRIKE and state in ATTACK_STATES


func _can_walk() -> bool:
	if _ai_locked or ai_state == AIState.DEAD or ai_state == AIState.STAGGER:
		return false
	if _movement_overridden or state == State.WALK or state == State.COMBAT:
		return true
	return not COMBAT_ACTIONS.has(state) and not _avoidance_direction.is_zero_approx()


func _get_move_direction() -> Vector3:
	if _movement_overridden:
		return _override_direction
	if not _avoidance_direction.is_zero_approx():
		return _avoidance_direction
	return Vector3(move_direction.x, 0.0, move_direction.z).limit_length()


func _horizontal_offset_to_target() -> Vector3:
	var offset := _combat_target.global_position - global_position
	offset.y = 0.0
	return offset


func _face_direction(direction: Vector3) -> void:
	if not direction.is_zero_approx():
		# The fighter model faces its local +Z axis.
		look_at(global_position + direction, Vector3.UP, true)


func get_current_animation_name() -> StringName:
	return animation_tree.get_current_animation_name()
