extends Control

signal completed

const StyleButton = preload("res://scripts/level_style_button.gd")
const MAX_BUTTON_SIDE := 238.0

var has_next_level := true

@onready var _cli = $CLI
@onready var _next_level: VBoxContainer = $NextLevel
@onready var _title: Label = $NextLevel/Title
@onready var _prompt: Label = $NextLevel/ChooseStyle
@onready var _choices: HBoxContainer = $NextLevel/StyleChoices
@onready var _finish: Button = $NextLevel/Finish


# Initialization

func _ready() -> void:
	var group := ButtonGroup.new()
	for button: StyleButton in _choices.get_children():
		button.button_group = group
		button.pressed.connect(_select_style.bind(button))
	_finish.pressed.connect(func() -> void: completed.emit(), CONNECT_ONE_SHOT)
	resized.connect(_resize_style_buttons)
	_cli.completion_printed.connect(_show_results)
	_cli.play_completion()


# Results and style selection

func _show_results() -> void:
	_cli.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cli.hide()
	if has_next_level:
		_assign_unlocked_styles()
	else:
		_title.text = "All Levels Complete"
		_prompt.hide()
		_choices.hide()
		_finish.show()
	_next_level.show()
	if not has_next_level:
		_finish.grab_focus()
	_resize_style_buttons()


func _assign_unlocked_styles() -> void:
	var unlocked := GameManager.to_save.get_unlocked_styles()
	unlocked.shuffle()

	for button: StyleButton in _choices.get_children():
		button.set_pressed_no_signal(false)
		button.visible = not unlocked.is_empty()
		if button.visible:
			button.style = unlocked.pop_back()
			button.set_pressed_no_signal(button.style == GameManager.to_save.player_style)


func _select_style(button: StyleButton) -> void:
	GameManager.to_save.player_style = button.style
	completed.emit()


# Responsive layout

func _resize_style_buttons() -> void:
	if not _next_level.visible:
		return
	var content_width := size.x - _next_level.offset_left + _next_level.offset_right
	var title_size := clampi(floori(content_width / 5.5), 34, 80)
	if not has_next_level:
		_title.add_theme_font_size_override(&"font_size", mini(title_size, floori(content_width / 10.0)))
		return
	_title.add_theme_font_size_override(&"font_size", title_size)
	var visible_buttons := _choices.get_children().filter(func(button: StyleButton) -> bool: return button.visible)
	var columns := visible_buttons.size()
	if columns == 0:
		return
	var gaps := _choices.get_theme_constant(&"separation") * (columns - 1)
	var available_width := content_width - gaps
	var headings_height := _title.get_combined_minimum_size().y + _prompt.get_combined_minimum_size().y
	var available_height := size.y - _next_level.offset_top + _next_level.offset_bottom - headings_height
	available_height -= _next_level.get_theme_constant(&"separation") * 2
	var side := floorf(clampf(minf(available_width / columns, available_height), 56.0, MAX_BUTTON_SIDE))
	for button: StyleButton in visible_buttons:
		button.custom_minimum_size = Vector2(side, side)
