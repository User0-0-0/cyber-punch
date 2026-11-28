extends Control

const NEON_COLORS: Array[Color] = [
	Color(1.0, 0.09, 0.2),
	Color(0.09, 0.44, 1.0),
	Color(0.64, 0.13, 1.0),
]
const SECONDS_PER_COLOR := 3.0
const CENTER_BASE := Color(0.039, 0.033, 0.055)

var _color_time := 0.0

@onready var _center: ColorRect = $Center
@onready var _title: Label = $Center/Title
@onready var _settings_labels: Array[Label] = [
	$Center/Settings/SFXLabel,
	$Center/Settings/MusicLabel,
	$Center/Settings/LanguageLabel,
]
@onready var _sfx_slider: HSlider = $Center/Settings/SFXVolume
@onready var _music_slider: HSlider = $Center/Settings/MusicVolume
@onready var _barrier_material: ShaderMaterial = $Left.material as ShaderMaterial
@onready var _frame: StyleBoxFlat = $Left/Frame.get_theme_stylebox(&"panel") as StyleBoxFlat
@onready var _slider_fill: StyleBoxFlat = _sfx_slider.get_theme_stylebox(&"grabber_area") as StyleBoxFlat
@onready var _title_material: ShaderMaterial = _title.material.duplicate() as ShaderMaterial


# Setup and color animation loop

func _ready() -> void:
	_title.material = _title_material
	for label in _settings_labels:
		label.material = _title_material
	_center.resized.connect(_resize_labels)
	_resize_labels()
	_update_colors(NEON_COLORS[0], NEON_COLORS[1])

	_sfx_slider.set_value_no_signal(GameManager.to_save.sfx_volume)
	_music_slider.set_value_no_signal(GameManager.to_save.music_volume)
	_sfx_slider.value_changed.connect(func(value: float) -> void: GameManager.to_save.sfx_volume = value)
	_music_slider.value_changed.connect(func(value: float) -> void: GameManager.to_save.music_volume = value)
	_sfx_slider.grab_focus()


func _process(delta: float) -> void:
	_color_time = fposmod(_color_time + delta, SECONDS_PER_COLOR * NEON_COLORS.size())
	var phase := _color_time / SECONDS_PER_COLOR
	var index := int(phase)
	var next := (index + 1) % NEON_COLORS.size()
	var echo := (next + 1) % NEON_COLORS.size()
	var blend := smoothstep(0.0, 1.0, phase - index)
	_update_colors(NEON_COLORS[index].lerp(NEON_COLORS[next], blend),
			NEON_COLORS[next].lerp(NEON_COLORS[echo], blend))


# Neon colors and label layout

func _update_colors(accent: Color, echo: Color) -> void:
	_center.color = CENTER_BASE.lerp(accent, 0.09)
	var highlight := accent.lerp(Color.WHITE, 0.14)
	_frame.border_color = highlight
	_slider_fill.bg_color = highlight
	_barrier_material.set_shader_parameter(&"accent_color", accent)
	_title_material.set_shader_parameter(&"hologram_color", accent.lerp(Color.WHITE, 0.24))
	_title_material.set_shader_parameter(&"echo_color", echo)


func _resize_labels() -> void:
	_title.add_theme_font_size_override(&"font_size", clampi(roundi(_center.size.x * 0.17), 12, 100))
	var font_size := clampi(roundi(_center.size.x * 0.075), 12, 36)
	for label in _settings_labels:
		label.add_theme_font_size_override(&"font_size", font_size)
