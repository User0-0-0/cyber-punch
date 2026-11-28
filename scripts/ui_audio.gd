extends Node

const BUTTON_CLICK := preload("res://assets/audio/ButtonClick.wav")

var _click := AudioStreamPlayer.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_click.name = "ButtonClick"
	_click.stream = BUTTON_CLICK
	_click.bus = &"SFX"
	_click.max_polyphony = 4
	add_child(_click)
	get_tree().node_added.connect(_connect_button)


func _connect_button(node: Node) -> void:
	var button := node as BaseButton
	if button != null and not button.pressed.is_connected(_click.play):
		button.pressed.connect(_click.play)
