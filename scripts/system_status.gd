extends Control

enum StatusColor { GREEN, BLUE, RED, PURPLE }

const ACCENT_COLORS: Array[Color] = [
	Color(0.23, 1.0, 0.51),
	Color(0.24, 0.74, 1.0),
	Color(0.99, 0.28, 0.35),
	Color(0.75, 0.37, 1.0),
]
const STANDARD_STATUS_COLOR_COUNT := 3
const HEADER_HEIGHT := 14.5
const MAX_BODY_WIDTH := 440.0
const HORIZONTAL_PADDING := 12.0
const VERTICAL_PADDING := 8.0

@export var window_title := "System":
	set(value):
		window_title = value
		if is_node_ready():
			_title.text = window_title
			_resize_panels()

@export var align_right := false

@export_multiline var message := "Online":
	set(value):
		message = value
		if is_node_ready():
			_update_message()

@export var status_color: StatusColor = StatusColor.GREEN:
	set(value):
		status_color = value
		if is_node_ready():
			_apply_color()

var _opening_tween: Tween

@onready var _header: Panel = $Header
@onready var _title: Label = $Header/Title
@onready var _body: Panel = $Body
@onready var _message_label: Label = $Body/Message
@onready var _scanlines: ColorRect = $Body/Scanlines
@onready var _accent: ColorRect = $Body/AccentLine


# Setup and keyboard input

func _ready() -> void:
	resized.connect(_resize_panels)
	_title.text = window_title
	_update_message()
	_apply_color()
	if is_visible_in_tree():
		play_opening()


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey and event.get_keycode_with_modifiers() == KEY_F2:
		status_color = ((status_color + 1) % STANDARD_STATUS_COLOR_COUNT) as StatusColor
		get_viewport().set_input_as_handled()


# Messages and opening animation

func set_message(text: String, color: StatusColor) -> void:
	message = text
	status_color = color


func play_opening() -> void:
	if _opening_tween and _opening_tween.is_valid():
		_opening_tween.kill()

	_header.scale.y = 0.01
	_title.modulate.a = 0.0
	_body.scale.y = 0.01
	_body.hide()
	_message_label.modulate.a = 0.0

	_opening_tween = create_tween()
	_opening_tween.tween_property(_header, "scale:y", 1.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_opening_tween.parallel().tween_property(_title, "modulate:a", 1.0, 0.12).set_delay(0.08)
	_opening_tween.tween_callback(_body.show)
	_opening_tween.tween_property(_body, "scale:y", 1.0, 0.23).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_opening_tween.tween_property(_message_label, "modulate:a", 1.0, 0.17)


func _update_message() -> void:
	_message_label.text = message
	_resize_panels()


# Panel layout and colors

func _resize_panels() -> void:
	var title_font := _title.get_theme_font(&"font")
	var title_size := _title.get_theme_font_size(&"font_size")
	var title_width := title_font.get_string_size(tr(_title.text), HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x
	_header.size = Vector2(minf(size.x, ceilf(title_width) + HORIZONTAL_PADDING), HEADER_HEIGHT)

	var font := _message_label.get_theme_font(&"font")
	var font_size := _message_label.get_theme_font_size(&"font_size")
	var text_width := font.get_multiline_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var desired_width := maxf(_header.size.x, ceilf(text_width) + 2.0 * HORIZONTAL_PADDING)
	var body_width := minf(desired_width, minf(size.x, MAX_BODY_WIDTH))
	_message_label.size.x = maxf(body_width - 2.0 * HORIZONTAL_PADDING, 1.0)

	var line_height := maxi(_message_label.get_line_height(), 1)
	var available_height := maxf(size.y - HEADER_HEIGHT - 2.0 * VERTICAL_PADDING, line_height)
	var visible_lines := mini(maxi(_message_label.get_line_count(), 1), floori(available_height / line_height))
	var message_height := line_height * visible_lines
	_message_label.max_lines_visible = visible_lines
	_message_label.size.y = message_height
	_body.size = Vector2(body_width, message_height + 2.0 * VERTICAL_PADDING)
	var panel_x := size.x - body_width if align_right else 0.0
	_header.position.x = panel_x
	_body.position.x = panel_x


func _apply_color() -> void:
	var accent_color := ACCENT_COLORS[status_color]
	_accent.color = accent_color
	_scanlines.color = Color(accent_color, 0.22)

	var header_style := _header.get_theme_stylebox(&"panel") as StyleBoxFlat
	header_style.bg_color = Color(accent_color.darkened(0.88), 0.84)
	header_style.border_color = Color(accent_color, 0.77)

	var body_style := _body.get_theme_stylebox(&"panel") as StyleBoxFlat
	body_style.bg_color = Color(accent_color.darkened(0.94), 0.84)
	body_style.border_color = Color(accent_color, 0.5)

	for label in [_title, _message_label]:
		var hologram := label.material as ShaderMaterial
		hologram.set_shader_parameter(&"hologram_color", accent_color.lightened(0.30))
		hologram.set_shader_parameter(&"echo_color", accent_color)
