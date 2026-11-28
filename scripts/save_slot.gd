@tool
extends Button

@export_range(1, 99) var slot_number := 1:
	set(value):
		slot_number = value
		if is_node_ready():
			_update_title()

@export var level_name := "":
	set(value):
		level_name = value.strip_edges()
		if is_node_ready():
			_update_status()

@export var fighting_style := "":
	set(value):
		fighting_style = value.strip_edges()
		if is_node_ready():
			_update_status()

var save_exists := false:
	set(value):
		save_exists = value
		if is_node_ready():
			_update_status()

@onready var _title: Label = $Padding/Lines/SlotName
@onready var _status: Label = $Padding/Lines/SlotStatus
@onready var _stripe: ColorRect = $SelectionStripe
@onready var _flash: ColorRect = $Flash

var _flash_tween: Tween


# Initialization

func _ready() -> void:
	_update_title()
	_update_status()
	_stripe.visible = button_pressed
	if Engine.is_editor_hint():
		return
	toggled.connect(_on_toggled)
	pressed.connect(_play_flash)


# Slot title and save status

func has_save() -> bool:
	return save_exists or not level_name.is_empty() or not fighting_style.is_empty()


func _update_title() -> void:
	_title.text = "Slot %d" % slot_number
	tooltip_text = _title.text


func _update_status() -> void:
	_status.text = "Save available" if has_save() else "Empty slot"


# Selection and press feedback

func _on_toggled(selected: bool) -> void:
	_stripe.visible = selected


func _play_flash() -> void:
	if _flash_tween != null:
		_flash_tween.kill()
	_flash.modulate.a = 0.35
	_flash_tween = create_tween()
	_flash_tween.tween_property(_flash, "modulate:a", 0.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
