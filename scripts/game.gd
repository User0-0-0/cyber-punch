extends Node3D

const BattleArena = preload("res://scripts/main_battle_arena.gd")
const ConfirmMenu = preload("res://scripts/confirm_menu.gd")
const LevelMenu = preload("res://scripts/level_menu.gd")
const PauseMenu = preload("res://scripts/pause_menu.gd")
const TutorialLevel = preload("res://scripts/tutorial_level.gd")
const MAIN_BATTLE_ARENA: PackedScene = preload("res://scences/main_battle_arena.tscn")
const BOSS_ARENA: PackedScene = preload("res://scences/boss_arena.tscn")
const GAME_OVER_MENU: PackedScene = preload("res://scences/game_over_menu.tscn")
const LEVEL_MENU: PackedScene = preload("res://scences/level_menu.tscn")
const CONFIRM_MENU: PackedScene = preload("res://scences/confirm_menu.tscn")
const TUTORIAL_LEVEL: PackedScene = preload("res://scences/tutorial_level.tscn")
const MAIN_MENU_PATH := "res://scences/main_menu.tscn"
const LEVELS: Array[Dictionary] = [
	{&"general_enemy_style": GameManager.CAMPAIGN_STYLE_ORDER[1], &"enemy_count": 1, &"enemy_max_health": 200.0},
	{&"general_enemy_style": GameManager.CAMPAIGN_STYLE_ORDER[2], &"enemy_count": 1, &"enemy_max_health": 200.0},
	{&"general_enemy_style": GameManager.CAMPAIGN_STYLE_ORDER[3], &"enemy_count": 1, &"enemy_max_health": 200.0},
	{&"general_enemy_style": GameManager.CAMPAIGN_STYLE_ORDER[4], &"enemy_count": 1, &"enemy_max_health": 200.0},
	{&"general_enemy_style": GameManager.CAMPAIGN_STYLE_ORDER[5], &"enemy_count": 1, &"enemy_max_health": 200.0},
	{&"general_enemy_style": BattleArena.EnemyStyle.RANDOM, &"enemy_count": 1, &"enemy_max_health": 75.0},
	{&"general_enemy_style": BattleArena.EnemyStyle.RANDOM, &"enemy_count": 2, &"enemy_max_health": 75.0},
	{&"general_enemy_style": BattleArena.EnemyStyle.RANDOM, &"enemy_count": 3, &"enemy_max_health": 75.0},
	{&"general_enemy_style": BattleArena.EnemyStyle.RANDOM, &"enemy_count": 4, &"enemy_max_health": 75.0},
	{&"general_enemy_style": BattleArena.EnemyStyle.RANDOM, &"enemy_count": 5, &"enemy_max_health": 75.0},
	{&"general_enemy_style": BattleArena.EnemyStyle.RANDOM, &"enemy_count": 6, &"enemy_max_health": 75.0},
	{&"general_enemy_style": BattleArena.EnemyStyle.RANDOM, &"enemy_count": 7, &"enemy_max_health": 75.0},
	{&"general_enemy_style": BattleArena.EnemyStyle.RANDOM, &"enemy_count": 1, &"enemy_max_health": 500.0, &"arena": BOSS_ARENA},
]

var resume_level_index := -1
var current_level: BattleArena

@onready var _pause_menu: PauseMenu = $PauseMenu


# Campaign loop

func _ready() -> void:
	if resume_level_index < 0:
		GameManager.to_save.reset_campaign_progress()
		if not await _ask_to_skip_tutorial():
			_pause_menu.set_save_enabled(false)
			var tutorial := TUTORIAL_LEVEL.instantiate() as TutorialLevel
			add_child(tutorial)
			await tutorial.level_completed
			await _show_level_menu()
			await _remove_scene_child(tutorial)
			_pause_menu.set_save_enabled(true)

	for index in range(maxi(resume_level_index, 0), LEVELS.size()):
		GameManager.to_save.current_level_index = index
		var level := LEVELS[index]
		var enemy_style: BattleArena.EnemyStyle = level[&"general_enemy_style"]
		var arena: PackedScene = level.get(&"arena", MAIN_BATTLE_ARENA)
		current_level = arena.instantiate() as BattleArena
		current_level.general_enemy_style = enemy_style
		current_level.enemy_count = level[&"enemy_count"]
		current_level.enemy_max_health = level[&"enemy_max_health"]
		add_child(current_level)
		await current_level.level_completed
		if enemy_style != BattleArena.EnemyStyle.RANDOM:
			GameManager.to_save.unlock_style(enemy_style as GameManager.Martial_arts)
		await _remove_scene_child(current_level)
		current_level = null

		if index + 1 < LEVELS.size():
			await _show_level_menu()

	get_tree().change_scene_to_packed(GAME_OVER_MENU)


# Tutorial and level results

func _ask_to_skip_tutorial() -> bool:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_pause_menu.set_process_input(false)

	var overlay := CanvasLayer.new()
	overlay.name = "TutorialPrompt"
	overlay.layer = _pause_menu.layer + 1
	var dialog := CONFIRM_MENU.instantiate() as ConfirmMenu
	overlay.add_child(dialog)
	add_child(overlay)
	var skip := await dialog.ask("Skip the tutorial?")
	await _remove_scene_child(overlay)
	_pause_menu.set_process_input(true)
	return skip


func _show_level_menu() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var overlay := CanvasLayer.new()
	overlay.name = "LevelComplete"
	overlay.layer = 9
	var menu := LEVEL_MENU.instantiate() as LevelMenu
	overlay.add_child(menu)
	add_child(overlay)
	await menu.completed
	await _remove_scene_child(overlay)


# Scene transitions

func _remove_scene_child(child: Node) -> void:
	var tree := get_tree()
	child.queue_free()
	await child.tree_exited
	# The parent can still be busy while the child emits tree_exited.
	await tree.process_frame
