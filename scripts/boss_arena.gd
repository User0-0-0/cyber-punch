extends "res://scripts/main_battle_arena.gd"

const BossHealthBar = preload("res://scripts/boss_health_bar.gd")
const SystemStatus = preload("res://scripts/system_status.gd")
const INTRO_DURATION := 5.0
const INTRO_MESSAGE := "Now you mastered all your fighting styles and to defeat the best fighter in the world you need to use all of them. You can change styles on Tab"

@onready var _boss_health_bar: BossHealthBar = $BossHUD/BossHealthBar
@onready var _combat_guide: SystemStatus = $BossHUD/CombatGuide


# Intro and ring entry

func _ready() -> void:
	enemy_count = 1
	super._ready()
	player.set_input_locked(true)
	set_physics_process(false)
	_ring.fighting_zone.monitoring = false
	_combat_guide.set_process_unhandled_key_input(false)
	_combat_guide.message = INTRO_MESSAGE
	_combat_guide.show()
	_combat_guide.play_opening()

	await get_tree().create_timer(INTRO_DURATION, false).timeout
	_combat_guide.hide()
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _entry_targets.is_empty():
		player.set_input_locked(false)
		player.style_switch_enabled = true
		_ring.fighting_zone.monitoring = true
		set_process_input(false)


func _input(_event: InputEvent) -> void:
	get_viewport().set_input_as_handled()


# Boss spawn and health display

func _spawn_enemies() -> void:
	var boss := ENEMY_SCENE.instantiate() as Enemy
	boss.name = "Boss"
	boss.is_boss = true
	boss.style = GameManager.Martial_arts.BOXING
	_spawn_enemy(boss, $SpawnPoints/South/Boss_spawn)
	boss.health_changed.connect(_boss_health_bar.set_health)
	_boss_health_bar.set_health(boss.health, boss.max_health)
