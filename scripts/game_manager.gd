extends Node

# General

const DEFAULT_PLAYER_DAMAGE_MULTIPLIER := 10.0
const IDDQD_DAMAGE_MULTIPLIER := 100_000.0

class General:
	var player_damage_multiplier := DEFAULT_PLAYER_DAMAGE_MULTIPLIER
	var enemy_damage_multiplier := 5.0
	var laser_damage_multiplier := 5.0
	var animations: Dictionary[StringName, Animation] = {}


var general := General.new()

const ANIMATION_LIBRARIES: Dictionary[StringName, AnimationLibrary] = {
	&"main": preload("res://assets/animations/player/main_animation_library.tres"),
	&"boxing": preload("res://assets/animations/player/boxing_animation_library.tres"),
	&"muay_thai": preload("res://assets/animations/player/muay_thai_animation_library.tres"),
	&"taekwondo": preload("res://assets/animations/player/taekwondo_animation_library.tres"),
	&"karate": preload("res://assets/animations/player/karate_animation_library.tres"),
	&"kung_fu": preload("res://assets/animations/player/kung_fu_animation_library.tres"),
	&"kickboxing": preload("res://assets/animations/player/kickboxing_animation_library.tres"),
}

const STYLE_ACTIONS: Array[StringName] = [
	&"basic_attack_1", &"basic_attack_2", &"heavy_attack",
	&"block", &"dodge",
]

enum Martial_arts {
	BOXING,
	MUAY_THAI,
	TAEKWONDO,
	KARATE,
	KUNG_FU,
	KICKBOXING,
}

const CAMPAIGN_STYLE_ORDER: Array[Martial_arts] = [
	Martial_arts.BOXING,
	Martial_arts.KICKBOXING,
	Martial_arts.MUAY_THAI,
	Martial_arts.KUNG_FU,
	Martial_arts.KARATE,
	Martial_arts.TAEKWONDO,
]

const STYLE_DATA: Dictionary[Martial_arts, Dictionary] = {
	Martial_arts.BOXING: {
		&"image": preload("res://assets/textures/fighting_styles/boxing_image.png"),
		&"Real_color": Color("#c21850"),
		&"UI_color": Color("#ff508e"),
		&"locked": false,
		&"animations": {
			&"basic_attack_1": &"boxing/jab",
			&"basic_attack_2": &"boxing/cross",
			&"heavy_attack": &"boxing/uppercut",
			&"block": &"boxing/highguard",
			&"dodge": &"boxing/dodge",
		},
	},
	Martial_arts.MUAY_THAI: {
		&"image": preload("res://assets/textures/fighting_styles/muay_thai_image.png"),
		&"Real_color": Color("#707070"),
		&"UI_color": Color("#d6d6d6"),
		&"locked": true,
		&"animations": {
			&"basic_attack_1": &"muay_thai/elbow_hit",
			&"basic_attack_2": &"muay_thai/knee_kick",
			&"heavy_attack": &"muay_thai/roundhouse_kick",
			&"block": &"muay_thai/muay_thai_guard",
			&"dodge": &"muay_thai/muay_thai_dodge",
		},
	},
	Martial_arts.TAEKWONDO: {
		&"image": preload("res://assets/textures/fighting_styles/taekwondo_image.png"),
		&"Real_color": Color("#326cff"),
		&"UI_color": Color("#5694ff"),
		&"locked": true,
		&"animations": {
			&"basic_attack_1": &"taekwondo/mid_kick",
			&"basic_attack_2": &"taekwondo/back_kick",
			&"heavy_attack": &"taekwondo/tornado_kick",
			&"block": &"taekwondo/cross_guard",
			&"dodge": &"taekwondo/taekwondo_dodge",
		},
	},
	Martial_arts.KARATE: {
		&"image": preload("res://assets/textures/fighting_styles/karate.png"),
		&"Real_color": Color("#ff3030"),
		&"UI_color": Color("#ff554d"),
		&"locked": true,
		&"animations": {
			&"basic_attack_1": &"karate/forward_fist_hit",
			&"basic_attack_2": &"karate/forward_foot_kick",
			&"heavy_attack": &"karate/fly_kick",
			&"block": &"karate/karate_guard",
			&"dodge": &"karate/karate_dodge",
		},
	},
	Martial_arts.KUNG_FU: {
		&"image": preload("res://assets/textures/fighting_styles/kung_fu_image.png"),
		&"Real_color": Color("#32cd32"),
		&"UI_color": Color("#5cff5c"),
		&"locked": true,
		&"animations": {
			&"basic_attack_1": &"kung_fu/axe_kick",
			&"basic_attack_2": &"kung_fu/long_hit",
			&"heavy_attack": &"kung_fu/spin_kick",
			&"block": &"kung_fu/kung_fu_block",
			&"dodge": &"kung_fu/kung_fu_dodge",
		},
	},
	Martial_arts.KICKBOXING: {
		&"image": preload("res://assets/textures/fighting_styles/kickboxing_image.png"),
		&"Real_color": Color("#ff8c24"),
		&"UI_color": Color("#ffa62e"),
		&"locked": true,
		&"animations": {
			&"basic_attack_1": &"kickboxing/side_hit",
			&"basic_attack_2": &"kickboxing/low_kick",
			&"heavy_attack": &"kickboxing/body_kick",
			&"block": &"kickboxing/kickboxing_guard",
			&"dodge": &"kickboxing/kickboxing_dodge",
		},
	},
}

# Animation cache

func _init() -> void:
	for library_name in ANIMATION_LIBRARIES:
		var library := ANIMATION_LIBRARIES[library_name]
		for animation_name in library.get_animation_list():
			var qualified_name := StringName("%s/%s" % [library_name, animation_name])
			general.animations[qualified_name] = library.get_animation(animation_name)


func get_style_animations(style: Martial_arts) -> Dictionary[StringName, StringName]:
	var result: Dictionary[StringName, StringName] = {}
	if not STYLE_DATA.has(style):
		push_error("Unknown martial arts style: %s" % style)
		return result
	var mapping: Dictionary = STYLE_DATA[style][&"animations"]
	for action in STYLE_ACTIONS:
		var animation_name := StringName(mapping.get(action, &""))
		if not general.animations.has(animation_name):
			push_error("Style %s: missing animation for '%s': '%s'" % [style, action, animation_name])
			return {}
		result[action] = animation_name
	return result


# To save

class ToSave:
	signal player_style_changed(style: Martial_arts)

	var sfx_volume := 1.0:
		set(value):
			sfx_volume = clampf(value, 0.0, 1.0)
			_set_bus_volume(&"SFX", sfx_volume)

	var music_volume := 1.0:
		set(value):
			music_volume = clampf(value, 0.0, 1.0)
			_set_bus_volume(&"Music", music_volume)

	var current_level_index := -1
	var player_style: Martial_arts = Martial_arts.BOXING:
		set(value):
			if player_style == value:
				return
			player_style = value
			player_style_changed.emit(player_style)

	var _unlocked_styles: Array[Martial_arts] = []

	# Initial campaign state

	func _init() -> void:
		reset_campaign_progress()

	func reset_campaign_progress() -> void:
		current_level_index = -1
		_unlocked_styles.clear()
		for style in STYLE_DATA:
			if not STYLE_DATA[style][&"locked"]:
				_unlocked_styles.append(style)
		player_style = Martial_arts.BOXING

	# Unlocked styles

	func unlock_style(style: Martial_arts) -> void:
		if not _unlocked_styles.has(style):
			_unlocked_styles.append(style)
			_unlocked_styles.sort()

	func get_unlocked_styles() -> Array[Martial_arts]:
		return _unlocked_styles.duplicate()


	# Audio bus volume

	func _set_bus_volume(bus: StringName, volume: float) -> void:
		var index := AudioServer.get_bus_index(bus)
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(volume, 0.0001)))
		AudioServer.set_bus_mute(index, volume == 0.0)


var to_save := ToSave.new()
