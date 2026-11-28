extends Button

const DISABLED_GLOW := preload("res://assets/materials/ui/cyber_button_disabled.tres")
const CONFIRM_MENU := preload("res://scences/confirm_menu.tscn")
const SceneOverlay = preload("res://scripts/scene_overlay.gd")

@export_file("*.tscn", "*.scn") var target_scene_path: String
@export var full_transition: bool = true
@export var is_confirm_needed := false
@export_multiline var confirmation_question := "Are you sure?"

var hover_player: AnimationPlayer
var glow_materials: Array[Material] = []
var showing_disabled_glow := false
var changing_scene := false

@onready var frame: Panel = $Frame
@onready var title: Label = $Title
@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var glow_layers: Array[CanvasItem] = [$Frame, $Accent, $Decoration]


# Initialization

func _ready() -> void:
	accessibility_name = title.text
	focus_entered.connect(_update_focus)
	focus_exited.connect(_update_focus)
	pressed.connect(_on_pressed)
	_update_focus()
	_setup_hover_animation()
	for layer in glow_layers:
		glow_materials.append(layer.material)
	draw.connect(_sync_disabled_appearance)
	_sync_disabled_appearance()


# Press handling and scene transitions

func _on_pressed() -> void:
	if disabled or changing_scene:
		return
	animation_player.stop()
	animation_player.play(&"press_flash")

	var scene_path := target_scene_path
	if scene_path.is_empty() and not is_confirm_needed:
		return

	changing_scene = true
	var tree := get_tree()
	await tree.create_timer(animation_player.current_animation_length).timeout
	var confirmed := true
	if is_confirm_needed and not disabled and is_visible_in_tree():
		confirmed = await _ask_for_confirmation()

	changing_scene = false
	if not confirmed or scene_path.is_empty() or disabled or not is_visible_in_tree():
		return

	if not full_transition:
		_open_overlay(scene_path)
		return

	var result := tree.change_scene_to_file(scene_path)
	if result == OK:
		tree.paused = false
	else:
		push_error("CyberButton could not open '%s': %s" % [scene_path, error_string(result)])


func _open_overlay(scene_path: String) -> void:
	var next_scene := load(scene_path) as PackedScene
	if next_scene == null:
		push_error("CyberButton could not load overlay scene '%s'." % scene_path)
		return
	var content := next_scene.instantiate()
	if content == null:
		push_error("CyberButton could not open the scene as an overlay.")
		return

	var overlay := SceneOverlay.new()
	var menu_layer := get_canvas_layer_node()
	overlay.layer = maxi(10, menu_layer.layer + 1) if menu_layer != null else 10
	overlay.set_content(content)
	var current_scene := get_tree().current_scene
	if current_scene == null:
		current_scene = get_parent()
	current_scene.add_child(overlay)


func _ask_for_confirmation() -> bool:
	var overlay := CanvasLayer.new()
	var menu_layer := get_canvas_layer_node()
	overlay.layer = menu_layer.layer + 1 if menu_layer != null else 1
	var dialog = CONFIRM_MENU.instantiate()
	overlay.add_child(dialog)
	add_child(overlay)
	visibility_changed.connect(dialog.hide)

	var confirmed: bool = await dialog.ask(confirmation_question)
	overlay.queue_free()
	return confirmed


# Focus, hover, and disabled appearance

func _update_focus() -> void:
	frame.self_modulate.a = 1.0 if has_focus() else 0.48


func _setup_hover_animation() -> void:
	var hover_library := AnimationLibrary.new()
	hover_library.add_animation(&"hover", animation_player.get_animation(&"hover"))
	hover_player = AnimationPlayer.new()
	hover_player.name = "HoverAnimationPlayer"
	hover_player.root_node = animation_player.root_node
	hover_player.add_animation_library(&"", hover_library)
	add_child(hover_player)
	mouse_entered.connect(_play_hover)
	mouse_exited.connect(_reverse_hover)


func _play_hover() -> void:
	if not disabled:
		hover_player.play(&"hover")


func _reverse_hover() -> void:
	if disabled or hover_player.assigned_animation.is_empty():
		return
	if is_zero_approx(hover_player.current_animation_position):
		hover_player.stop(true)
		return
	hover_player.play_backwards(&"hover")


func _sync_disabled_appearance() -> void:
	if disabled == showing_disabled_glow:
		return
	showing_disabled_glow = disabled

	for index in glow_layers.size():
		glow_layers[index].material = DISABLED_GLOW if disabled else glow_materials[index]

	if disabled:
		if not hover_player.assigned_animation.is_empty():
			hover_player.seek(0.0, true)
			hover_player.stop(true)
		if animation_player.assigned_animation == &"press_flash":
			animation_player.seek(animation_player.current_animation_length, true)
			animation_player.stop(true)
	elif is_hovered():
		_play_hover()
