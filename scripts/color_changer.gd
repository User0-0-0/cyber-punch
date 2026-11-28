extends Node

enum TintTarget { FULL = -1, FIRST = 0, SECOND = 1 }

@export var tint_target: TintTarget = TintTarget.FULL:
	set(value):
		tint_target = value
		if is_node_ready():
			_apply_color()

@export var tint := Color.WHITE:
	set(value):
		tint = value
		if is_node_ready():
			_apply_color()

@export var target_mesh: MeshInstance3D

@onready var _mesh: MeshInstance3D = (
	target_mesh if target_mesh != null else $"../player_animatinos/metarig/Skeleton3D/SKM_Manny_Simple"
)

var _original_colors: Dictionary[int, Color] = {}


func _ready() -> void:
	for surface_index in range(_mesh.mesh.get_surface_count()):
		var source := _mesh.get_active_material(surface_index) as BaseMaterial3D
		if source == null:
			continue
		var material := source.duplicate() as BaseMaterial3D
		_mesh.set_surface_override_material(surface_index, material)
		_original_colors[surface_index] = source.albedo_color

	_apply_color()


func set_style(style: GameManager.Martial_arts) -> void:
	tint = GameManager.STYLE_DATA[style][&"Real_color"] if GameManager.STYLE_DATA.has(style) else Color.WHITE


func _apply_color() -> void:
	for surface_index in _original_colors:
		var material := _mesh.get_surface_override_material(surface_index) as BaseMaterial3D
		var should_tint := tint_target == TintTarget.FULL or surface_index == tint_target
		material.albedo_color = _original_colors[surface_index] * (tint if should_tint else Color.WHITE)
