extends Node3D

const Laser = preload("res://scripts/laser.gd")
const LASER_SCENE: PackedScene = preload("res://scences/laser.tscn")

@export var state: bool = false:
	set(value):
		state = value
		if _initialized:
			_apply_state()

@onready var upper_cube: MeshInstance3D = $MeshInstance3D/UpperCube
@onready var laser_muzzles: Node3D = $laser_muzzles

var _initialized: bool = false
var _laser_targets: Dictionary = {}


# Initialization

func _ready() -> void:
	var upper_light := OmniLight3D.new()
	upper_light.name = "RedLight"
	upper_light.light_color = Laser.NEON_LIGHT_COLOR
	upper_light.light_energy = 0.27
	upper_light.light_specular = 0.07
	upper_light.omni_range = 4.5
	upper_light.omni_attenuation = 1.6
	upper_cube.add_child(upper_light)
	_initialized = true
	_apply_state()


# Barrier activation and laser targets

func turn(s: bool) -> void:
	state = s


func switch(enabled: bool) -> void:
	turn(enabled)


func set_laser_targets(targets: Dictionary) -> void:
	_laser_targets = targets.duplicate()
	if _initialized:
		_apply_state()


func _apply_state() -> void:
	upper_cube.visible = state
	for child in laser_muzzles.get_children():
		if not child is Marker3D:
			continue
		var muzzle := child as Marker3D
		var laser := muzzle.get_node_or_null("Laser") as Laser
		var target := _laser_targets.get(muzzle) as Marker3D
		var enabled := state and is_instance_valid(target)
		if enabled:
			if laser == null:
				laser = LASER_SCENE.instantiate() as Laser
				laser.name = "Laser"
				muzzle.add_child(laser)
			# Both directions share a single light on each side of the ring.
			laser.set_target_marker(target, muzzle.get_instance_id() < target.get_instance_id())
		if laser != null:
			laser.switch(enabled)
