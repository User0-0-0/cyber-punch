extends Node3D

signal avoidance_changed(direction: Vector3)

const CLEAR_DELAY := 0.15

var _rays: Array[RayCast3D] = []
var _direction := Vector3.ZERO
var _clear_time_left := 0.0


# Probe setup and physics update

func _ready() -> void:
	var fighter := get_parent() as CollisionObject3D
	for child in get_children():
		var ray := child as RayCast3D
		if ray != null:
			ray.add_exception(fighter)
			_rays.append(ray)


func _physics_process(delta: float) -> void:
	var steering := Vector3.ZERO
	var closest_direction := Vector3.ZERO
	var closest_distance := INF
	for ray in _rays:
		if not ray.is_colliding():
			continue
		var distance := ray.global_position.distance_to(ray.get_collision_point())
		var away := _get_away_direction(ray)
		steering += away * (1.1 - distance / ray.target_position.length())
		if distance < closest_distance:
			closest_distance = distance
			closest_direction = away

	if not closest_direction.is_zero_approx():
		_clear_time_left = CLEAR_DELAY
	elif _clear_time_left > 0.0:
		_clear_time_left -= delta
		return

	var next_direction := closest_direction if steering.is_zero_approx() else steering.normalized()
	if not _direction.is_equal_approx(next_direction):
		_direction = next_direction
		avoidance_changed.emit(_direction)


# Avoidance direction

func _get_away_direction(ray: RayCast3D) -> Vector3:
	var away := ray.get_collision_normal()
	if away.is_zero_approx():
		# Rays that start inside a volume have no collision normal.
		var obstacle := ray.get_collider() as Node3D
		if obstacle != null:
			away = ray.global_position - obstacle.global_position
			if obstacle is Area3D:
				var side := -1.0 if away.dot(obstacle.global_basis.x) < 0.0 else 1.0
				away = obstacle.global_basis.x * side
	away.y = 0.0
	if away.is_zero_approx():
		away = -(ray.global_basis * ray.target_position)
	return away.normalized()
