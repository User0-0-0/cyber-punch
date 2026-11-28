extends CanvasLayer

var _previous_mouse_mode: Input.MouseMode

@onready var _save_button: Button = $game_menu/MenuButtons/Save_button


# Pause input

func _input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"ui_cancel"):
		return

	get_viewport().set_input_as_handled()
	if visible:
		hide()
		Input.mouse_mode = _previous_mouse_mode
		get_tree().paused = false
	else:
		_previous_mouse_mode = Input.mouse_mode
		get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		show()


# Save availability

func set_save_enabled(enabled: bool) -> void:
	_save_button.disabled = not enabled
