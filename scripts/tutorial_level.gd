extends Node3D

enum Phase { PHASE1, PHASE2, PHASE3, PHASE4, PHASE5, FIGHT }

signal level_completed

const Player = preload("res://scripts/player.gd")
const Enemy = preload("res://scripts/enemy.gd")
const BattleRing = preload("res://scripts/battle_ring.gd")
const ENEMY_SCENE: PackedScene = preload("res://scences/enemy.tscn")
const SystemStatus = preload("res://scripts/system_status.gd")
const MOUSE_INPUTS: Array[StringName] = [Player.MOUSE_LOOK_INPUT, Player.MOUSE_CAPTURE_INPUT]
const BASE_INPUTS: Array[StringName] = [
	&"forward", &"left", &"backward", &"right",
	Player.MOUSE_LOOK_INPUT, Player.MOUSE_CAPTURE_INPUT,
]
const ARRIVAL_DISTANCE := 0.15
const ARRIVAL_SLOWDOWN_DISTANCE := 1.0
const DEFENSE_ENEMY_DELAY := 2.0
const PRACTICE_ENEMY_MAX_HEALTH := 10.0
const FIGHT_MESSAGE_DURATION := 5.0
const FIGHT_MESSAGE := "Now defeat the real enemy"
const VICTORY_DELAY := 2.0
const COMPLETION_MESSAGE_DURATION := 3.0
const COLLECTION_MESSAGE_DURATION := 5.0
const COLLECTION_MESSAGE := "Now you can extend your fighting style collection. Defeat the enemies with new styles to get them."
const DEFENSE_PHASES: Array[Phase] = [Phase.PHASE4, Phase.PHASE5]

@export var pressed_key_style: StyleBoxFlat

var phase: Phase = Phase.PHASE1
var _transition_target: Marker3D
var _practice_enemy: Enemy
var _practice_enemy_revealed := false
var _dodge_counted_for_attack := false
var _fight_enemy: Enemy
var _fight_enemy_entered := false

@onready var _player: Player = $Player
@onready var _combat_guide: SystemStatus = $UI/CombatGuide
@onready var _movement_practice: VBoxContainer = $UI/MovementPractice
@onready var _movement_progress: ProgressBar = $UI/MovementPractice/Progress
@onready var _attack_practice: VBoxContainer = $UI/AttackPractice
@onready var _attack_progress: ProgressBar = $UI/AttackPractice/Progress
@onready var _defense_progress: ProgressBar = $UI/AttackPractice/DefenseProgress
@onready var _fight_enemy_spawn: Marker3D = $EnemySpawns/Fight
@onready var _fight_enemy_entry: Marker3D = $BattleRing/EnemyEntry
@onready var _fight_player_entry: Marker3D = $BattleRing/PlayerEntry
@onready var _ring: BattleRing = $BattleRing
@onready var _phase_transitions: Dictionary[Phase, Dictionary] = {
	Phase.PHASE2: {&"wall": $Corridor/Partitions/Partition1, &"marker": $PhaseMarkers/Phase2},
	Phase.PHASE3: {&"wall": $Corridor/Partitions/Partition2, &"marker": $PhaseMarkers/Phase3},
	Phase.PHASE4: {&"wall": $Corridor/Partitions/Partition3, &"marker": $PhaseMarkers/Phase4},
	Phase.PHASE5: {&"wall": $Corridor/Partitions/Partition4, &"marker": $PhaseMarkers/Phase5},
	Phase.FIGHT: {&"wall": $Corridor/ArenaBarrier, &"marker": _fight_player_entry},
}
@onready var _movement_keys: Dictionary[StringName, Label] = {
	&"forward": $UI/MovementPractice/W,
	&"left": $UI/MovementPractice/BottomRow/A,
	&"backward": $UI/MovementPractice/BottomRow/S,
	&"right": $UI/MovementPractice/BottomRow/D,
}
@onready var _attack_keys: Dictionary[StringName, Label] = {
	&"basic_hit_1": $UI/AttackPractice/Buttons/LMB,
	&"basic_hit_2": $UI/AttackPractice/Buttons/RMB,
	&"heavy_hit": $UI/AttackPractice/Buttons/MMB,
	&"block": $UI/AttackPractice/Buttons/Shift,
	&"dodge": $UI/AttackPractice/Buttons/Ctrl,
}
@onready var _attack_lessons: Dictionary[Phase, Dictionary] = {
	Phase.PHASE2: {
		&"spawn": $EnemySpawns/Phase2,
		&"actions": [&"basic_hit_1", &"basic_hit_2"],
		&"presses": 6,
		&"instruction": "You have 2 basic attacks on LMB and RMB",
		&"objective": "With basic attacks defeat the enemy in front of you",
	},
	Phase.PHASE3: {
		&"spawn": $EnemySpawns/Phase3,
		&"actions": [&"heavy_hit"],
		&"presses": 3,
		&"instruction": "You have heavy attack on MMB",
		&"objective": "With heavy attack defeat the enemy in fron of you",
	},
	Phase.PHASE4: {
		&"spawn": $EnemySpawns/Phase4,
		&"actions": [&"block"],
		&"presses": 3,
		&"instruction": "You can block on shift",
		&"objective": "Block enemy attacks",
	},
	Phase.PHASE5: {
		&"spawn": $EnemySpawns/Phase5,
		&"actions": [&"dodge"],
		&"presses": 3,
		&"instruction": "You can dodge on Ctrl",
		&"objective": "Dodge enemy attacks",
	},
}


# Setup, physics, and input

func _ready() -> void:
	_player.set_hud_enabled(false)
	_apply_phase_inputs()
	_combat_guide.set_process_unhandled_key_input(false)


func _physics_process(delta: float) -> void:
	if phase == Phase.FIGHT:
		_update_fight_entry(delta)
		return
	if _transition_target != null:
		_move_player_to_marker(delta)
		return

	match phase:
		Phase.PHASE1:
			_update_phase1(delta)
		_:
			_update_attack_practice(_attack_lessons[phase])


func _input(event: InputEvent) -> void:
	if phase != Phase.PHASE5 or not _practice_enemy_revealed or not is_instance_valid(_practice_enemy):
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or not event.is_action_pressed(&"dodge"):
		return
	if _dodge_counted_for_attack or not _practice_enemy.animation_tree.active or not _practice_enemy.can_begin_strike():
		return

	_dodge_counted_for_attack = true
	_defense_progress.value += 1
	if _defense_progress.value >= _defense_progress.max_value:
		_practice_enemy.queue_free()
		change_phase.call_deferred(Phase.FIGHT)


# Phase transitions and player movement

func change_phase(next_phase: Phase) -> void:
	if _transition_target != null or next_phase != phase + 1 or not _phase_transitions.has(next_phase):
		return

	var transition := _phase_transitions[next_phase]
	_set_wall_closed(transition[&"wall"], false)

	_player.set_input_locked(true)
	_player.override_movement(Vector3.ZERO)
	_transition_target = transition[&"marker"]
	phase = next_phase
	_practice_enemy = null
	_practice_enemy_revealed = false
	_combat_guide.hide()
	_movement_practice.hide()
	_attack_practice.hide()
	_defense_progress.hide()
	if phase == Phase.FIGHT:
		_fight_enemy = _spawn_enemy(_fight_enemy_spawn, "FightEnemy", GameManager.Martial_arts.BOXING)
		_fight_enemy.ai_state_changed.connect(_on_fight_enemy_state_changed)
		_fight_enemy.override_movement(Vector3.ZERO)


func _move_player_to_marker(delta: float) -> void:
	if not _advance_to_marker(_player, _transition_target):
		return

	if phase in DEFENSE_PHASES:
		var marker_position := _transition_target.global_position
		_player.global_position = Vector3(marker_position.x, _player.global_position.y, marker_position.z)
		_player.velocity.x = 0.0
		_player.velocity.z = 0.0
		_player.override_movement(Vector3.ZERO)
		var spawn: Marker3D = _attack_lessons[phase][&"spawn"]
		var enemy_direction := spawn.global_position - _player.global_position
		if not _player.turn_toward_direction(enemy_direction, delta):
			return

	_transition_target = null
	_set_wall_closed(_phase_transitions[phase][&"wall"], true)
	if phase == Phase.FIGHT:
		_player.override_movement(Vector3.ZERO)
		return
	_player.release_movement_override()
	_apply_phase_inputs()


func _advance_to_marker(fighter: CharacterBody3D, marker: Marker3D) -> bool:
	var direction := marker.global_position - fighter.global_position
	direction.y = 0.0
	if direction.length_squared() <= ARRIVAL_DISTANCE * ARRIVAL_DISTANCE:
		return true
	fighter.override_movement(direction / ARRIVAL_SLOWDOWN_DISTANCE)
	return false


func _set_wall_closed(wall: StaticBody3D, closed: bool) -> void:
	wall.visible = closed
	wall.get_node("Collision").set_deferred("disabled", not closed)


func _apply_phase_inputs() -> void:
	if _attack_lessons.has(phase):
		var allow_movement := _practice_enemy_revealed and phase not in DEFENSE_PHASES
		var allowed_inputs := (BASE_INPUTS if allow_movement else MOUSE_INPUTS).duplicate()
		allowed_inputs.append_array(_attack_lessons[phase][&"actions"])
		_player.set_input_locked(true, allowed_inputs)
	else:
		_player.set_input_locked(phase == Phase.PHASE1, BASE_INPUTS)


# Movement and combat exercises

func _update_phase1(delta: float) -> void:
	if not _combat_guide.visible:
		_combat_guide.show()
		_combat_guide.play_opening()
		_movement_practice.show()

	var any_key_pressed := false
	for action in _movement_keys:
		var pressed := Input.is_action_pressed(action)
		any_key_pressed = any_key_pressed or pressed
		_update_key_highlight(_movement_keys[action], pressed)
	if any_key_pressed:
		_movement_progress.value += delta
		if is_equal_approx(_movement_progress.value, _movement_progress.max_value):
			change_phase(Phase.PHASE2)


func _update_attack_practice(lesson: Dictionary) -> void:
	if not _combat_guide.visible:
		_combat_guide.window_title = "Combat Tutorial" if phase == Phase.PHASE2 else "Combat Guide"
		_combat_guide.message = lesson[&"instruction"]
		_combat_guide.show()
		_combat_guide.play_opening()
		_attack_progress.max_value = lesson[&"presses"]
		_attack_progress.value = 0
		for action in _attack_keys:
			_attack_keys[action].visible = action in lesson[&"actions"]
		_attack_practice.show()

	for action in lesson[&"actions"]:
		_update_key_highlight(_attack_keys[action], Input.is_action_pressed(action))

	if _attack_progress.value >= _attack_progress.max_value:
		return
	for action in lesson[&"actions"]:
		if Input.is_action_just_pressed(action):
			_attack_progress.value += 1
	if _attack_progress.value >= _attack_progress.max_value:
		_reveal_practice_enemy(phase, lesson)


func _reveal_practice_enemy(lesson_phase: Phase, lesson: Dictionary) -> void:
	var defense := lesson_phase in DEFENSE_PHASES
	if defense:
		await get_tree().create_timer(DEFENSE_ENEMY_DELAY, false, true).timeout
		if phase != lesson_phase:
			return

	var spawn: Marker3D = lesson[&"spawn"]
	_practice_enemy = _spawn_enemy(
		spawn, "Phase%dEnemy" % (lesson_phase + 1), GameManager.Martial_arts.BOXING,
		0.0 if defense else 1.0, PRACTICE_ENEMY_MAX_HEALTH
	)
	if defense:
		_practice_enemy.AI_locker(&"basic_attack_1")
		if lesson_phase == Phase.PHASE4:
			_practice_enemy.attack_blocked.connect(_on_practice_attack_blocked)
		else:
			_practice_enemy.locked_attack_started.connect(_on_dodge_attack_started)
		_defense_progress.value = 0
		_defense_progress.show()
	else:
		_practice_enemy.AI_locker()
		_practice_enemy.ai_state_changed.connect(_on_practice_enemy_state_changed.bind(lesson_phase))
		_attack_practice.hide()
	_practice_enemy_revealed = true
	_combat_guide.message = lesson[&"objective"]
	_apply_phase_inputs()


func _on_practice_enemy_state_changed(_previous: Enemy.AIState, current: Enemy.AIState, lesson_phase: Phase) -> void:
	if current == Enemy.AIState.DEAD and phase == lesson_phase and _practice_enemy_revealed:
		change_phase.call_deferred(Phase.PHASE3 if phase == Phase.PHASE2 else Phase.PHASE4)


func _on_practice_attack_blocked(target: CharacterBody3D) -> void:
	if phase != Phase.PHASE4 or not _practice_enemy_revealed or target != _player:
		return
	_defense_progress.value += 1
	if _defense_progress.value >= _defense_progress.max_value:
		_practice_enemy.queue_free()
		change_phase.call_deferred(Phase.PHASE5)


func _on_dodge_attack_started() -> void:
	_dodge_counted_for_attack = false


func _update_key_highlight(key: Label, pressed: bool) -> void:
	if pressed == key.has_theme_stylebox_override(&"normal"):
		return
	if pressed:
		key.add_theme_stylebox_override(&"normal", pressed_key_style)
		key.modulate = Color(0.72, 0.76, 0.86)
	else:
		key.remove_theme_stylebox_override(&"normal")
		key.modulate = Color.WHITE


# Enemy spawning

func _spawn_enemy(
	spawn: Marker3D, enemy_name: String, style := GameManager.Martial_arts.KARATE,
	damage_multiplier := 1.0, max_health := 0.0
) -> Enemy:
	var enemy := ENEMY_SCENE.instantiate() as Enemy
	enemy.name = enemy_name
	enemy.transform = global_transform.affine_inverse() * spawn.global_transform
	enemy.style = style
	enemy.damage_multiplier = damage_multiplier
	if max_health > 0.0:
		enemy.max_health = max_health
	add_child(enemy)
	enemy.show_health_bar()
	return enemy


# Final fight and tutorial completion

func _update_fight_entry(delta: float) -> void:
	if _transition_target != null:
		_move_player_to_marker(delta)
	if not _fight_enemy_entered and _advance_to_marker(_fight_enemy, _fight_enemy_entry):
		_fight_enemy_entered = true
		_fight_enemy.release_movement_override()
	if _transition_target == null and _fight_enemy_entered:
		_player.release_movement_override()
		_player.set_hud_enabled(true)
		_apply_phase_inputs()
		_ring.player = _player
		_ring.fighting_zone.monitoring = true
		set_physics_process(false)
		_show_fight_instruction()


func _show_fight_instruction() -> void:
	_combat_guide.window_title = "Combat Tutorial"
	_combat_guide.message = FIGHT_MESSAGE
	_combat_guide.show()
	_combat_guide.play_opening()
	await get_tree().create_timer(FIGHT_MESSAGE_DURATION, false).timeout
	if _combat_guide.message == FIGHT_MESSAGE:
		_combat_guide.hide()


func _on_fight_enemy_state_changed(_previous: Enemy.AIState, current: Enemy.AIState) -> void:
	if current == Enemy.AIState.DEAD and _player.is_alive():
		_player.show_victory()
		_ring.disarm_hazards()
		_finish_tutorial()


func _finish_tutorial() -> void:
	await get_tree().create_timer(VICTORY_DELAY, false).timeout
	_player.set_input_locked(true)
	_player.override_movement(Vector3.ZERO)

	# Walking can only reach the marker while the player is still on the platform.
	while _player.global_position.y >= _fight_player_entry.global_position.y - 0.5:
		if _advance_to_marker(_player, _fight_player_entry):
			break
		await get_tree().physics_frame
	var marker_position := _fight_player_entry.global_position
	_player.global_position = Vector3(marker_position.x, maxf(_player.global_position.y, marker_position.y), marker_position.z)
	_player.velocity = Vector3.ZERO
	_player.override_movement(Vector3.ZERO)

	_combat_guide.window_title = "Combat Tutorial"
	_combat_guide.message = "Tutorial Complete!"
	if not _combat_guide.visible:
		_combat_guide.show()
		_combat_guide.play_opening()
	await get_tree().create_timer(COMPLETION_MESSAGE_DURATION, false).timeout
	_combat_guide.message = COLLECTION_MESSAGE
	await get_tree().create_timer(COLLECTION_MESSAGE_DURATION, false).timeout
	level_completed.emit()
