extends Control

const StyleButton = preload("res://scripts/level_style_button.gd")

@onready var _current_style: StyleButton = $PlayerStyle/CurrentStyle


func _ready() -> void:
	GameManager.to_save.player_style_changed.connect(_update_current_style)
	_update_current_style(GameManager.to_save.player_style)


func _update_current_style(style: GameManager.Martial_arts) -> void:
	_current_style.style = style
