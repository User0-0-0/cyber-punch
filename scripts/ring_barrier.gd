extends Node3D

const Barrier = preload("res://scripts/barrier.gd")
const Laser = preload("res://scripts/laser.gd")

var _lasers: Array[Laser] = []
var _contact_seconds: Dictionary[CharacterBody3D, float] = {}

@export var marker_1: Marker3D
@export var marker_2: Marker3D
@export var marker_3: Marker3D
@export var marker_4: Marker3D


# Initialization and laser damage

func _ready() -> void:
	arrange_barriers()
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	var contacts: Dictionary[CharacterBody3D, float] = {}
	for laser in _lasers:
		for fighter in laser.get_contacting_fighters():
			if contacts.has(fighter):
				continue
			var previous: float = _contact_seconds.get(fighter, 0.0)
			var elapsed := previous + delta
			contacts[fighter] = elapsed
			var second := floori(elapsed + 0.0001)
			if second > floori(previous + 0.0001):
				fighter.take_hit((1.0 + floorf((second - 1) / 2.0)) * GameManager.general.laser_damage_multiplier)
				if not is_physics_processing():
					return
	_contact_seconds = contacts


# Barrier activation

func enable() -> void:
	for child in get_children():
		if child is Barrier:
			child.switch(true)
	_lasers.clear()
	for node in find_children("Laser", "Node3D", true, false):
		if node is Laser:
			_lasers.append(node)
	set_physics_process(true)


func disable() -> void:
	for child in get_children():
		if child is Barrier:
			child.switch(false)
	_contact_seconds.clear()
	set_physics_process(false)


# Barrier placement and laser aiming

func arrange_barriers() -> void:
	var markers: Array[Marker3D] = [marker_1, marker_2, marker_3, marker_4]
	for marker in markers:
		if not is_instance_valid(marker):
			push_warning("Ring barrier: assign all four Marker3D references.")
			return

	var template := get_node_or_null("barrier") as Node3D
	if template == null:
		push_error("Ring barrier: missing child node 'barrier'.")
		return

	var center := Vector3.ZERO
	for marker in markers:
		center += marker.global_position
	center /= float(markers.size())

	var barriers: Array[Node3D] = []
	for index in range(markers.size()):
		var barrier_name := "barrier" if index == 0 else "barrier%d" % (index + 1)
		var barrier := get_node_or_null(barrier_name) as Node3D
		if barrier == null:
			barrier = template.duplicate() as Node3D
			barrier.name = barrier_name
			add_child(barrier)

		if barrier != template:
			for child in template.get_children():
				if not barrier.has_node(NodePath(child.name)):
					barrier.add_child(child.duplicate())

		var local_forward := _get_muzzle_bisector(barrier)
		var inward := center - markers[index].global_position
		inward.y = 0.0
		if not inward.is_zero_approx():
			var yaw := atan2(inward.x, inward.z) - atan2(local_forward.x, local_forward.z)
			var world_scale := barrier.global_basis.get_scale()
			barrier.global_basis = Basis(Vector3.UP, yaw).scaled(world_scale)

		barrier.global_position = markers[index].global_position
		var base := barrier.get_node_or_null("MeshInstance3D") as MeshInstance3D
		if base != null and base.mesh != null:
			var base_bounds: AABB = base.transform * base.get_aabb()
			var bottom_offset := barrier.global_basis * Vector3(0.0, base_bounds.position.y, 0.0)
			barrier.global_position -= bottom_offset
		barriers.append(barrier)

	_aim_muzzles(barriers)


func _get_muzzle_bisector(barrier: Node3D) -> Vector3:
	var forward := Vector3.ZERO
	var muzzles := barrier.get_node_or_null("laser_muzzles")
	if muzzles != null:
		for child in muzzles.get_children():
			if child is Marker3D:
				var offset := barrier.to_local(child.global_position)
				offset.y = 0.0
				if not offset.is_zero_approx():
					forward += offset.normalized()
	if forward.is_zero_approx():
		return Vector3.FORWARD
	return forward.normalized()


func _aim_muzzles(barriers: Array[Node3D]) -> void:
	for barrier in barriers:
		var muzzles := barrier.get_node_or_null("laser_muzzles")
		if muzzles == null:
			continue
		var laser_targets: Dictionary = {}
		for child in muzzles.get_children():
			if not child is Marker3D:
				continue
			var muzzle := child as Marker3D
			var partner: Marker3D = null
			var nearest_distance := INF
			for other in barriers:
				if other == barrier:
					continue
				var other_muzzles := other.get_node_or_null("laser_muzzles")
				if other_muzzles == null:
					continue
				for candidate in other_muzzles.get_children():
					if candidate is Marker3D:
						var distance := muzzle.global_position.distance_squared_to(candidate.global_position)
						if distance > 0.000001 and distance < nearest_distance:
							nearest_distance = distance
							partner = candidate
			if partner != null:
				var direction := partner.global_position - muzzle.global_position
				var up := Vector3.FORWARD if abs(direction.normalized().dot(Vector3.UP)) > 0.999 else Vector3.UP
				muzzle.look_at(partner.global_position, up)
				laser_targets[muzzle] = partner
		if barrier.has_method("set_laser_targets"):
			barrier.call("set_laser_targets", laser_targets)
