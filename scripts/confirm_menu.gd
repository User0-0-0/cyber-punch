extends Control

signal answered(confirmed: bool)

var _waiting_for_answer := false
var _previous_focus: Control

@onready var _message: Label = $Dialog/Background/Content/MessageFrame/Label
@onready var _cancel_button: Button = $Dialog/Background/Content/Buttons/Cancel
@onready var _confirm_button: Button = $Dialog/Background/Content/Buttons/Confirm
@onready var _animation_player: AnimationPlayer = $AnimationPlayer


# Setup and Escape handling

func _ready() -> void:
	hide()
	_cancel_button.pressed.connect(_finish.bind(false))
	_confirm_button.pressed.connect(_finish.bind(true))
	visibility_changed.connect(_on_visibility_changed)
	_animation_player.animation_finished.connect(_on_animation_finished)


func _input(event: InputEvent) -> void:
	if _waiting_for_answer and is_visible_in_tree() and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_finish(false)


# Confirmation flow

func ask(question: String) -> bool:
	if not is_node_ready():
		await ready
	if _waiting_for_answer:
		return false

	_waiting_for_answer = true
	_previous_focus = get_viewport().gui_get_focus_owner()
	_message.text = question
	_message.tooltip_text = question
	_animation_player.play(&"appear")
	_animation_player.advance(0.0)
	show()
	grab_focus()
	return await answered


func _finish(confirmed: bool) -> void:
	if not _waiting_for_answer:
		return

	_waiting_for_answer = false
	_animation_player.stop()
	hide()
	if is_instance_valid(_previous_focus) and _previous_focus.is_visible_in_tree():
		_previous_focus.grab_focus()
	_previous_focus = null
	answered.emit(confirmed)


# Visibility and focus callbacks

func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_finish(false)


func _on_animation_finished(animation: StringName) -> void:
	if animation == &"appear" and _waiting_for_answer:
		_cancel_button.grab_focus()
