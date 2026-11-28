extends Node3D

const RingBarrier = preload("res://scripts/ring_barrier.gd")
const FLOOR_DAMAGE := 999999.0
const FLOOR_CLEARANCE := 0.25

@export var fighting_zone: Area3D
@export var ring_barrier: RingBarrier
@export var floor_hazard: Area3D
@export_range(0, 7, 1, "or_greater") var enemy_count := 1
@export_range(0.0, 10.0, 0.1, "or_greater") var activation_delay := 2.0
@export_range(0.0, 20.0, 0.1, "or_greater") var lift_height := 14.0
@export_range(0.1, 15.0, 0.1, "or_greater") var lift_duration := 8.0

var player: CharacterBody3D

var _elapsed := 0.0
var _enabled := false
var _floor_hazard_active := false
var _hazards_disarmed := false


# Ring setup and activation checks

func _ready() -> void:
	if floor_hazard != null:
		floor_hazard.body_entered.connect(_on_floor_hazard_entered)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player) or not fighting_zone.monitoring or not fighting_zone.overlaps_body(player):
		_elapsed = 0.0
		return

	var fighter_count := 0
	for body in fighting_zone.get_overlapping_bodies():
		if body.is_in_group(&"fighter") and not body.is_queued_for_deletion():
			fighter_count += 1

	if fighter_count != enemy_count + 1:
		_elapsed = 0.0
		return

	_elapsed += delta
	if _elapsed >= activation_delay:
		enable()


# Ring lift

func enable() -> void:
	if _enabled or _hazards_disarmed:
		return
	_enabled = true
	set_physics_process(false)
	ring_barrier.enable()

	var lift := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	lift.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	lift.tween_method(_update_lift.bind(global_position.y, ring_barrier.global_position.y), 0.0, lift_height, lift_duration)


func _update_lift(offset: float, ring_y: float, barrier_y: float) -> void:
	global_position.y = ring_y + offset
	if not is_ancestor_of(ring_barrier):
		ring_barrier.global_position.y = barrier_y + offset
	if floor_hazard != null and not _floor_hazard_active and not _hazards_disarmed and offset >= FLOOR_CLEARANCE:
		_floor_hazard_active = true
		floor_hazard.set_deferred("monitoring", true)


# Floor hazard and shutdown

func disarm_hazards() -> void:
	_hazards_disarmed = true
	set_physics_process(false)
	ring_barrier.disable()
	if floor_hazard != null:
		floor_hazard.set_deferred("monitoring", false)


func _on_floor_hazard_entered(body: Node3D) -> void:
	_damage_floor_contact.call_deferred(body)


func _damage_floor_contact(body: Node3D) -> void:
	if not _hazards_disarmed and is_instance_valid(body) and body.is_in_group(&"fighter"):
		body.take_hit(FLOOR_DAMAGE)
