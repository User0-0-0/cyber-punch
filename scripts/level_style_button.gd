@tool
extends Button

const GameManagerScript = preload("res://scripts/game_manager.gd")

@export var style: GameManagerScript.Martial_arts = GameManagerScript.Martial_arts.BOXING:
	set(value):
		style = value
		if is_node_ready():
			_update_style()

@onready var _art: TextureRect = $Artwork
@onready var _style_name: Label = $StyleName


func _ready() -> void:
	_update_style()


func _update_style() -> void:
	var data := GameManagerScript.STYLE_DATA[style]
	_art.texture = data[&"image"]
	var border_color: Color = data[&"UI_color"]
	_style_name.text = String(GameManagerScript.Martial_arts.find_key(style)).capitalize()
	_style_name.add_theme_color_override(&"font_color", border_color)
	accessibility_name = _style_name.text
	_update_border(border_color)


func _update_border(border_color: Color) -> void:
	var normal := get_theme_stylebox(&"normal").duplicate() as StyleBoxFlat
	normal.border_color = border_color
	var hover := normal.duplicate() as StyleBoxFlat
	hover.border_color = border_color.lightened(0.24)
	var selected := normal.duplicate() as StyleBoxFlat
	selected.border_color = border_color.lightened(0.53)
	selected.set_border_width_all(8)
	add_theme_stylebox_override(&"normal", normal)
	add_theme_stylebox_override(&"hover", hover)
	add_theme_stylebox_override(&"pressed", selected)
	add_theme_stylebox_override(&"hover_pressed", selected)
