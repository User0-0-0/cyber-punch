extends Node3D

enum EnemyStyle {
	BOXING = GameManager.Martial_arts.BOXING,
	MUAY_THAI = GameManager.Martial_arts.MUAY_THAI,
	TAEKWONDO = GameManager.Martial_arts.TAEKWONDO,
	KARATE = GameManager.Martial_arts.KARATE,
	KUNG_FU = GameManager.Martial_arts.KUNG_FU,
	KICKBOXING = GameManager.Martial_arts.KICKBOXING,
	RANDOM = -1,
}

signal level_completed

const Enemy = preload("res://scripts/enemy.gd")
const Player = preload("res://scripts/player.gd")
const BattleRing = preload("res://scripts/battle_ring.gd")
const PLAYER_SCENE: PackedScene = preload("res://scences/player.tscn")
const ENEMY_SCENE: PackedScene = preload("res://scences/enemy.tscn")
const MAX_ENEMY_COUNT := 7
const ENTRY_ARRIVAL_DISTANCE := 0.2
const ENTRY_SLOWDOWN_DISTANCE := 1.0
const VICTORY_DELAY := 2.0

@export_range(0, MAX_ENEMY_COUNT) var enemy_count: int = 1:
	set(value):
		enemy_count = clampi(value, 0, MAX_ENEMY_COUNT)
		if is_node_ready():
			_ring.enemy_count = enemy_count
@export var general_enemy_style: EnemyStyle = EnemyStyle.KARATE
@export_range(0.0, 1000.0, 1.0) var enemy_max_health := 0.0

@onready var player_spawn: Marker3D = $SpawnPoints/North/player_spawn
@onready var _ring: BattleRing = $battle_ring
@onready var ring_spawn_points: Node3D = $battle_ring/SpawnPoints

var player: Player
var _remaining_enemies: int
var _entry_targets: Dictionary[int, Marker3D] = {}


# Setup and ring entry loop

func _ready() -> void:
	_remaining_enemies = enemy_count
	var to_local_transform := global_transform.affine_inverse()
	player = PLAYER_SCENE.instantiate() as Player
	player.transform = to_local_transform * player_spawn.global_transform
	player.rotate_y(PI)
	add_child(player)
	_ring.player = player
	_ring.enemy_count = enemy_count
	_start_ring_entry(player, player_spawn)

	_spawn_enemies()


func _physics_process(_delta: float) -> void:
	for fighter_id in _entry_targets.keys():
		var fighter := instance_from_id(fighter_id) as CharacterBody3D
		if fighter == null:
			_entry_targets.erase(fighter_id)
			continue

		var target := _entry_targets[fighter_id]
		var direction: Vector3 = target.global_position - fighter.global_position
		direction.y = 0.0
		if direction.length_squared() <= ENTRY_ARRIVAL_DISTANCE * ENTRY_ARRIVAL_DISTANCE:
			fighter.release_movement_override()
			_entry_targets.erase(fighter_id)
		else:
			fighter.override_movement(direction / ENTRY_SLOWDOWN_DISTANCE)

	if _entry_targets.is_empty():
		set_physics_process(false)


# Fighter spawning and ring entry

func _spawn_enemies() -> void:
	var enemy_spawns: Array[Marker3D] = [
		$SpawnPoints/NorthEast/enemy_spawn,
		$SpawnPoints/East/enemy_spawn,
		$SpawnPoints/SouthEast/enemy_spawn,
		$SpawnPoints/South/enemy_spawn,
		$SpawnPoints/SouthWest/enemy_spawn,
		$SpawnPoints/West/enemy_spawn,
		$SpawnPoints/NorthWest/enemy_spawn,
	]
	var enemy_styles := _get_enemy_styles()
	for index in enemy_count:
		var enemy := ENEMY_SCENE.instantiate() as Enemy
		if not enemy_styles.is_empty():
			enemy.style = enemy_styles.pick_random()
		_spawn_enemy(enemy, enemy_spawns[index])


func _spawn_enemy(enemy: Enemy, spawn_point: Marker3D) -> void:
	if enemy_max_health > 0.0:
		enemy.max_health = enemy_max_health
	enemy.transform = global_transform.affine_inverse() * spawn_point.global_transform
	enemy.rotate_y(PI)
	enemy.ai_state_changed.connect(_on_enemy_ai_state_changed.bind(enemy))
	add_child(enemy, true)
	_start_ring_entry(enemy, spawn_point)


func _get_enemy_styles() -> Array[GameManager.Martial_arts]:
	if general_enemy_style != EnemyStyle.RANDOM:
		return [general_enemy_style as GameManager.Martial_arts]

	return GameManager.to_save.get_unlocked_styles()


func _start_ring_entry(fighter: CharacterBody3D, spawn_point: Marker3D) -> void:
	var target := ring_spawn_points.get_node(NodePath(spawn_point.get_parent().name)) as Marker3D
	_entry_targets[fighter.get_instance_id()] = target
	fighter.override_movement(Vector3.ZERO)


# Victory and level completion

func _on_enemy_ai_state_changed(_previous: Enemy.AIState, current: Enemy.AIState, enemy: Enemy) -> void:
	if current != Enemy.AIState.DEAD:
		return
	_remaining_enemies -= 1
	if _remaining_enemies == 0:
		_finish_level.call_deferred(enemy)


func _finish_level(last_enemy: Enemy) -> void:
	player.show_victory()
	await get_tree().create_timer(VICTORY_DELAY, false, false, true).timeout
	if is_instance_valid(last_enemy):
		await last_enemy.tree_exited
	level_completed.emit()
