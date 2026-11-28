extends Control

const SaveSlot = preload("res://scripts/save_slot.gd")
const Game = preload("res://scripts/game.gd")
const ConfirmMenu = preload("res://scripts/confirm_menu.gd")
const GAME_SCENE := preload("res://scences/game.tscn")
const CONFIRM_MENU := preload("res://scences/confirm_menu.tscn")
const UNKNOWN_VALUE := "???"

var _selected_slot: SaveSlot
var _confirming := false

@onready var _slot_title: Label = $SaveHeader/SlotTitle
@onready var _details_status: Label = $SaveContent/SaveDetails/DetailsStatus
@onready var _details_level: Label = $SaveContent/SaveDetails/DetailsLevel
@onready var _details_style: Label = $SaveContent/SaveDetails/DetailsStyle
@onready var _save_button: Button = $SaveContent/SaveDetails/SaveButton
@onready var _load_button: Button = $SaveContent/SaveDetails/LoadButton
@onready var _cards: VBoxContainer = $SaveContent/SaveCards


# Initialization

func _ready() -> void:
	var slot_group := ButtonGroup.new()
	for card in _cards.get_children():
		if card is SaveSlot:
			card.button_group = slot_group
			card.pressed.connect(_select_slot.bind(card))
			_refresh_slot(card)
	_save_button.pressed.connect(_on_save_pressed)
	_load_button.pressed.connect(_on_load_pressed)
	_save_button.disabled = true
	_load_button.disabled = true


# Slot selection and display

func _select_slot(card: SaveSlot) -> void:
	_selected_slot = card
	_refresh_slot(card)


func _refresh_slot(card: SaveSlot) -> bool:
	var path := SaveManager.slot_path(card.slot_number)
	var data := SaveManager.read_save(path)
	var can_load: bool = data[&"error"] == OK and data[&"current_level_index"] < Game.LEVELS.size()
	card.save_exists = can_load
	card.level_name = ""
	card.fighting_style = ""
	if can_load:
		var level: int = data[&"current_level_index"]
		card.level_name = str(level + 1) if level >= 0 else "Not started"
		card.fighting_style = String(GameManager.Martial_arts.find_key(data[&"player_style"])).capitalize()
	if card != _selected_slot:
		return can_load

	_slot_title.text = "Slot %d" % card.slot_number
	_details_status.text = "Save available" if can_load else "Empty slot"
	_details_level.text = "Level: %s" % (card.level_name if can_load else UNKNOWN_VALUE)
	_details_style.text = "Style: %s" % (card.fighting_style if can_load else UNKNOWN_VALUE)
	_save_button.text = "Overwrite" if can_load else "Save"
	_save_button.disabled = _confirming
	_load_button.disabled = _confirming or not can_load
	return can_load


# Saving and overwrite confirmation

func _on_save_pressed() -> void:
	if _selected_slot == null or _confirming:
		return
	var card := _selected_slot
	var path := SaveManager.slot_path(card.slot_number)
	if _refresh_slot(card):
		_confirming = true
		_refresh_slot(card)
		var confirmed := await _confirm_overwrite(card)
		_confirming = false
		_refresh_slot(_selected_slot)
		if not confirmed or not is_visible_in_tree() or card != _selected_slot:
			return
	var error := SaveManager.save_game(path)
	_refresh_slot(card)
	_details_status.text = "Saved" if error == OK else "Save failed: %s" % error_string(error)


func _confirm_overwrite(card: SaveSlot) -> bool:
	var layer := CanvasLayer.new()
	var parent_layer := get_canvas_layer_node()
	layer.layer = parent_layer.layer + 1 if parent_layer != null else 1
	var dialog := CONFIRM_MENU.instantiate() as ConfirmMenu
	layer.add_child(dialog)
	add_child(layer)
	var confirmed := await dialog.ask("Overwrite the save in Slot %d?" % card.slot_number)
	layer.queue_free()
	return confirmed


# Loading a saved game

func _on_load_pressed() -> void:
	if _selected_slot == null or _confirming:
		return
	var path := SaveManager.slot_path(_selected_slot.slot_number)
	var error := SaveManager.load_game(path, Game.LEVELS.size())
	if error != OK:
		if _refresh_slot(_selected_slot):
			_details_status.text = "Load failed: %s" % error_string(error)
		return

	var tree := get_tree()
	var level := GameManager.to_save.current_level_index
	if level >= 0:
		var game := GAME_SCENE.instantiate() as Game
		game.resume_level_index = level
		error = tree.change_scene_to_node(game)
		if error != OK:
			game.free()
	elif tree.current_scene is Game:
		error = tree.change_scene_to_file(Game.MAIN_MENU_PATH)
	else:
		_details_status.text = "Loaded"
		return
	if error == OK:
		tree.paused = false
	else:
		_details_status.text = "Load failed: %s" % error_string(error)
