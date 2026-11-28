extends Control

const MAIN_MENU_PATH := "res://scences/main_menu.tscn"

@onready var _quit_button: Button = $Layout/Content/QuitButton


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_quit_button.pressed.connect(_quit_to_main_menu)
	_quit_button.grab_focus()


func _quit_to_main_menu() -> void:
	var error := get_tree().change_scene_to_file(MAIN_MENU_PATH)
	if error != OK:
		push_error("Could not open the main menu: %s" % error_string(error))
