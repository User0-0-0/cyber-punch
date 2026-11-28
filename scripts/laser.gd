extends Node3D

const NEON_LIGHT_COLOR := Color(1.0, 0.015, 0.035)
const AVOIDANCE_LAYER := 4
const AVOIDANCE_WIDTH := 0.24
const AVOIDANCE_HEIGHT_BELOW := 2.0
const AVOIDANCE_HEIGHT_ABOVE := 3.0
const FIGHTER_MASK := 1 << 1

@onready var raycast: RayCast3D = $RayCast3D
@onready var beam_mesh: MeshInstance3D = $MeshInstance3D
@onready var _avoidance_area: Area3D = $AvoidanceArea
@onready var _avoidance_shape := $AvoidanceArea/CollisionShape3D.shape as BoxShape3D

var is_on: bool = false
var target_marker: Marker3D
var _initialized: bool = false
var _beam_width := Vector2.ONE
var _mesh_height: float = 1.0
var _beam_light: OmniLight3D
var _emit_light := true
var _contact_shape := BoxShape3D.new()
var _contact_query := PhysicsShapeQueryParameters3D.new()


# Initialization and physics update

func _ready() -> void:
	raycast.set_collision_mask_value(2, true)
	_contact_query.shape = _contact_shape
	_contact_query.collision_mask = FIGHTER_MASK
	_beam_width = Vector2(beam_mesh.scale.x, beam_mesh.scale.z)
	if beam_mesh.mesh != null:
		_mesh_height = maxf(beam_mesh.mesh.get_aabb().size.y, 0.0001)
	_beam_light = OmniLight3D.new()
	_beam_light.name = "RedLight"
	_beam_light.light_color = NEON_LIGHT_COLOR
	_beam_light.light_energy = 0.4
	_beam_light.light_specular = 0.1
	_beam_light.omni_attenuation = 1.6
	add_child(_beam_light)
	_initialized = true
	switch(is_on)


func _physics_process(_delta: float) -> void:
	_update_beam()


# Laser activation and targeting

func switch(state: bool) -> void:
	is_on = state
	if not _initialized:
		return
	raycast.enabled = state
	_avoidance_area.set_collision_layer_value(AVOIDANCE_LAYER, state)
	beam_mesh.visible = state
	_beam_light.hide()
	set_physics_process(state)
	if state:
		_update_beam()


func set_direction(direction: Vector3) -> void:
	if direction.is_zero_approx():
		return
	target_marker = null
	var cast := get_node("RayCast3D") as RayCast3D
	cast.target_position = direction.normalized() * cast.target_position.length()
	if _initialized and is_on:
		_update_beam()


func set_target_marker(marker: Marker3D, emit_light: bool = true) -> void:
	target_marker = marker
	_emit_light = emit_light
	if _initialized and is_on:
		_update_beam()


# Beam rendering

func _update_beam() -> void:
	if not is_on:
		return
	if is_instance_valid(target_marker):
		raycast.target_position = raycast.to_local(target_marker.global_position)
	raycast.force_raycast_update()

	var beam_start := raycast.global_position
	var beam_end := raycast.to_global(raycast.target_position)
	_update_avoidance_area(beam_start, beam_end)
	var start := to_local(beam_start)
	var end := to_local(beam_end)
	if raycast.is_colliding():
		end = to_local(raycast.get_collision_point())

	var direction := end - start
	var beam_length := direction.length()
	beam_mesh.visible = beam_length > 0.0001
	_beam_light.visible = beam_mesh.visible and _emit_light
	if not beam_mesh.visible:
		return
	beam_mesh.position = (start + end) * 0.5
	beam_mesh.quaternion = Quaternion(Vector3.UP, direction / beam_length)
	beam_mesh.scale = Vector3(_beam_width.x, beam_length / _mesh_height, _beam_width.y)
	if _beam_light.visible:
		_beam_light.position = beam_mesh.position
		_beam_light.omni_range = maxf(beam_length * 0.5 + 1.5, 2.5)


# Avoidance and fighter contact

func _update_avoidance_area(start: Vector3, end: Vector3) -> void:
	# Keep the full barrier detectable even when the visible beam hits a fighter.
	var segment := end - start
	var horizontal := Vector3(segment.x, 0.0, segment.z)
	var area_basis := Basis.IDENTITY if horizontal.is_zero_approx() else Basis.looking_at(horizontal)
	var height := AVOIDANCE_HEIGHT_BELOW + AVOIDANCE_HEIGHT_ABOVE + absf(segment.y)
	var size := Vector3(AVOIDANCE_WIDTH, height, maxf(AVOIDANCE_WIDTH, horizontal.length()))
	var center := (start + end) * 0.5
	center.y += (AVOIDANCE_HEIGHT_ABOVE - AVOIDANCE_HEIGHT_BELOW) * 0.5
	_avoidance_area.global_transform = Transform3D(area_basis, center)
	if not _avoidance_shape.size.is_equal_approx(size):
		_avoidance_shape.size = size


func get_contacting_fighters() -> Array[CharacterBody3D]:
	var fighters: Array[CharacterBody3D] = []
	# One query per side, even when a fighter splits the two visible beams.
	if not is_on or not _emit_light or not is_instance_valid(target_marker):
		return fighters
	var start := raycast.global_position
	var end := target_marker.global_position
	var segment := end - start
	var length := segment.length()
	if is_zero_approx(length):
		return fighters

	_contact_shape.size = Vector3(_beam_width.x, length, _beam_width.y)
	var basis := Basis(Quaternion(Vector3.UP, segment / length))
	_contact_query.transform = Transform3D(basis, (start + end) * 0.5)
	for hit in get_world_3d().direct_space_state.intersect_shape(_contact_query):
		var fighter := hit.collider as CharacterBody3D
		if fighter != null and fighter.is_in_group(&"fighter") and fighter.is_alive():
			fighters.append(fighter)
	return fighters
