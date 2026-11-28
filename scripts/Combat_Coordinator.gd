extends Node

const Enemy = preload("res://scripts/enemy.gd")
const Player = preload("res://scripts/player.gd")
const MAX_ATTACK_TOKENS := 2

@export var fighting_zones: Array[Area3D] = []

var player: Player:
	set(value):
		if player == value:
			return
		if is_instance_valid(player):
			player.attack_started.disconnect(_on_player_attack_started)
		player = value
		if is_instance_valid(player):
			player.attack_started.connect(_on_player_attack_started)
var enemies_in_zone: Array[Enemy] = []
var _tracked_enemies: Array[Enemy] = []
var _ready_enemies: Array[Enemy] = []
var _token_holders: Array[Enemy] = []
var _returned_enemies: Array[Enemy] = []


# Combat update

func _physics_process(_delta: float) -> void:
	player = get_tree().get_first_node_in_group(&"player") as Player
	enemies_in_zone.clear()
	if player != null and not player.is_queued_for_deletion() and player.is_alive():
		for zone in fighting_zones:
			if not is_instance_valid(zone) or not zone.monitoring or not zone.overlaps_body(player):
				continue

			for body in zone.get_overlapping_bodies():
				var enemy := body as Enemy
				if enemy != null and enemy.is_in_group(&"enemy") and not enemy.is_queued_for_deletion():
					enemies_in_zone.append(enemy)
			break
	_update_enemy_targets()
	_grant_attack_tokens()


# Fighting zones and targets

func _update_enemy_targets() -> void:
	var current_enemies: Array[Enemy] = []
	for enemy in enemies_in_zone:
		if enemy.ai_state != Enemy.AIState.DEAD:
			if not _tracked_enemies.has(enemy):
				enemy.attack_ready.connect(_on_enemy_ready.bind(enemy))
				enemy.attack_token_returned.connect(_on_attack_token_returned.bind(enemy))
			enemy.set_combat_target(player)
			current_enemies.append(enemy)

	for enemy in _tracked_enemies:
		if is_instance_valid(enemy) and not current_enemies.has(enemy):
			enemy.set_combat_target(null)
			enemy.attack_ready.disconnect(_on_enemy_ready.bind(enemy))
			enemy.attack_token_returned.disconnect(_on_attack_token_returned.bind(enemy))
	_tracked_enemies = current_enemies


# Attack tokens

func _grant_attack_tokens() -> void:
	for enemy in _token_holders.duplicate():
		if not is_instance_valid(enemy) or not _tracked_enemies.has(enemy):
			_token_holders.erase(enemy)
		elif not enemy.is_boss and enemy.ai_state != Enemy.AIState.ATTACK:
			_token_holders.erase(enemy)

	# A boss keeps its token through hit reactions and can resume when ready.
	for enemy in _tracked_enemies:
		if not enemy.is_boss:
			continue
		if not _token_holders.has(enemy):
			_token_holders.append(enemy)
		if enemy.is_ready_to_attack():
			enemy.grant_attack_token(_get_player_state_for.bind(enemy))

	for enemy in _ready_enemies.duplicate():
		if not is_instance_valid(enemy) or not _tracked_enemies.has(enemy) or not enemy.is_ready_to_attack():
			_ready_enemies.erase(enemy)

	while _token_holders.size() < MAX_ATTACK_TOKENS and not _ready_enemies.is_empty():
		var candidates := _ready_enemies.filter(
			func(candidate: Enemy) -> bool: return not _returned_enemies.has(candidate)
		)
		if candidates.is_empty():
			candidates = _ready_enemies
		var enemy: Enemy = candidates.pick_random()
		_ready_enemies.erase(enemy)
		_token_holders.append(enemy)
		if not enemy.grant_attack_token(_get_player_state_for.bind(enemy)):
			_token_holders.erase(enemy)
	_returned_enemies.clear()


func _on_enemy_ready(enemy: Enemy) -> void:
	if not enemy.is_boss and _tracked_enemies.has(enemy) and not _ready_enemies.has(enemy):
		_ready_enemies.append(enemy)


func _on_attack_token_returned(enemy: Enemy) -> void:
	if not enemy.is_boss and _token_holders.has(enemy):
		_token_holders.erase(enemy)
		_returned_enemies.append(enemy)


# Reactions to player attacks

func _get_player_state_for(enemy: Enemy) -> Variant:
	if _token_holders.has(enemy) and is_instance_valid(player) and not player.is_queued_for_deletion():
		return player.state
	return null


func _on_player_attack_started() -> void:
	for enemy in _token_holders:
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
			enemy.react_to_player_attack()
