extends CanvasLayer

var dismiss_on_cancel := true

var _blocker := Control.new()
var _previous_focus: Control
var _previous_mouse_mode: Input.MouseMode
var _was_paused := false


# Overlay lifecycle and input

func _enter_tree() -> void:
	_was_paused = get_tree().paused
	_previous_mouse_mode = Input.mouse_mode
	_previous_focus = get_viewport().gui_get_focus_owner()
	if is_instance_valid(_previous_focus):
		_previous_focus.release_focus()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	if get_viewport().gui_get_focus_owner() == null:
		_blocker.grab_focus()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		if dismiss_on_cancel:
			queue_free()


func _exit_tree() -> void:
	get_tree().paused = _was_paused
	Input.mouse_mode = _previous_mouse_mode
	if is_instance_valid(_previous_focus) and _previous_focus.is_visible_in_tree():
		_previous_focus.grab_focus()


# Content setup

func set_content(content: Node) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_blocker.name = "InputBlocker"
	_blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blocker.focus_mode = Control.FOCUS_CLICK
	add_child(_blocker)

	if content is CanvasLayer:
		content.layer = layer + 1
	add_child(content)
	content.tree_exited.connect(queue_free)
