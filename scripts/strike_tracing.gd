extends Node


signal able_to_proceed
signal strike_collision(zone: CombatZone, progress_percent: float, attack_action: StringName)

const FighterAnimationTree := preload("res://scripts/animation_control.gd")
const KNOCKBACK_HEIGHT_FRACTION := 0.25
const BLOCK_KNOCKBACK_MULTIPLIER := 0.5
const KNOCKBACK_DURATION := 0.15
const BODY_PUNCH := preload("res://assets/audio/combat/body_punch.wav")
const AIR_PUNCH := preload("res://assets/audio/combat/air_punch.wav")

@onready var _fighter := get_parent() as CharacterBody3D
@onready var sweep: ShapeCast3D = get_node_or_null("../ShapeCast3D")
@onready var animation_tree: FighterAnimationTree = $"../AnimationTree"
@onready var skeleton: Skeleton3D = $"../player_animatinos/metarig/Skeleton3D"
@onready var _body_punch := _create_punch_audio("BodyPunch", BODY_PUNCH)
@onready var _air_punch := _create_punch_audio("AirPunch", AIR_PUNCH)

@onready var fists: Dictionary[StringName, Marker3D] = {
	&"left": skeleton.get_node("BoneAttachment3D5/LeftFirstPoint_Fist"),
	&"right": skeleton.get_node("BoneAttachment3D6/RightFirstPoint_Fist"),
}
@onready var feet: Dictionary[StringName, Marker3D] = {
	&"left": skeleton.get_node("LeftFootAttachment/LeftFootPoint"),
	&"right": skeleton.get_node("RightFootAttachment/RightFootPoint"),
}
@onready var knees: Dictionary[StringName, Marker3D] = {
	&"left": skeleton.get_node("LeftKneeAttachment/LeftKneePoint"),
	&"right": skeleton.get_node("RightKneeAttachment/RightKneePoint"),
}
@onready var elbows: Dictionary[StringName, Marker3D] = {
	&"left": skeleton.get_node("BoneAttachment3D3/LeftElbowPoint"),
	&"right": skeleton.get_node("BoneAttachment3D4/RightElbowPoint"),
}

@onready var attack_strikers: Dictionary[StringName, Marker3D] = {
	&"boxing/jab": fists[&"left"],
	&"boxing/cross": fists[&"right"],
	&"boxing/uppercut": fists[&"left"],
	&"muay_thai/elbow_hit": elbows[&"left"],
	&"muay_thai/knee_kick": knees[&"right"],
	&"muay_thai/roundhouse_kick": feet[&"right"],
	&"taekwondo/mid_kick": feet[&"right"],
	&"taekwondo/back_kick": feet[&"right"],
	&"taekwondo/tornado_kick": feet[&"right"],
	&"karate/forward_fist_hit": fists[&"right"],
	&"karate/forward_foot_kick": feet[&"right"],
	&"karate/fly_kick": feet[&"right"],
	&"kung_fu/axe_kick": feet[&"right"],
	&"kung_fu/long_hit": fists[&"left"],
	&"kung_fu/spin_kick": feet[&"left"],
	&"kickboxing/side_hit": fists[&"left"],
	&"kickboxing/low_kick": feet[&"right"],
	&"kickboxing/body_kick": feet[&"right"],
}

var strike_active := false
var _rewinding_after_hit := false
var _strike_window := Vector2.ZERO
var _strike_action: StringName
var striker: Marker3D
var previous_position: Vector3 = Vector3.ZERO
var _knockback_velocity := Vector3.ZERO
var _knockback_time_left := 0.0


# Physics update

func _physics_process(_delta: float) -> void:
	if strike_active:
		update_sweep()



# Strike timing and animation callbacks

func begin_strike(hand: String = "") -> void:
	if _rewinding_after_hit:
		return
	if _fighter.has_method("can_begin_strike") and not _fighter.can_begin_strike():
		return
	var action := animation_tree.get_current_action()
	if action not in FighterAnimationTree.ATTACK_ACTIONS:
		return
	var clip := animation_tree.get_current_animation_name()
	striker = attack_strikers.get(clip) if hand.is_empty() else fists.get(StringName(hand))
	if striker == null:
		return
	var window := _get_strike_window(animation_tree.animation_player.get_animation(clip))
	if window.y <= window.x:
		push_error("Invalid strike window in animation '%s'." % clip)
		return
	_strike_window = window
	_strike_action = action
	previous_position = striker.global_position
	strike_active = true


func end_strike() -> void:
	if not strike_active:
		return
	# Check the final step before closing the strike window.
	update_sweep()
	if not strike_active:
		return
	cancel_strike()
	_air_punch.global_position = striker.global_position
	_air_punch.play()


func cancel_strike() -> void:
	strike_active = false


func finish_attack() -> void:
	if not _rewinding_after_hit:
		able_to_proceed.emit()


func _get_strike_window(animation: Animation) -> Vector2:
	var animation_root := animation_tree.get_node(animation_tree.root_node)
	var track := animation.find_track(animation_root.get_path_to(self), Animation.TYPE_METHOD)
	if track < 0 or not animation.track_is_enabled(track):
		return Vector2.ZERO

	var start := -1.0
	for key in range(animation.track_get_key_count(track)):
		var time := animation.track_get_key_time(track, key)
		match animation.method_track_get_name(track, key):
			&"begin_strike":
				start = time
			&"end_strike":
				if start >= 0.0 and time > start:
					return Vector2(start, time)
	return Vector2.ZERO


# Collision detection and recovery

func update_sweep() -> void:
	if striker == null or sweep == null or _rewinding_after_hit:
		return
	var current_position := striker.global_position

	sweep.global_position = previous_position
	sweep.target_position = sweep.to_local(current_position)
	sweep.force_shapecast_update()

	previous_position = current_position

	if not sweep.is_colliding():
		return

	var attacker := get_parent()
	var target_group := &"enemy" if attacker.is_in_group(&"player") else &"player"
	for collision_index in range(sweep.get_collision_count()):
		var zone := sweep.get_collider(collision_index) as CombatZone
		if zone == null or not is_instance_valid(zone.fighter):
			continue
		if zone.fighter == attacker or not zone.fighter.is_in_group(target_group):
			continue
		if zone.fighter.has_method(&"is_alive") and not zone.fighter.is_alive():
			continue
		if zone.kind == CombatZone.Kind.FOREARM and not zone.fighter.is_blocking():
			continue

		_recover_from_hit(zone, sweep.get_collision_point(collision_index))
		return


func _recover_from_hit(zone: CombatZone, hit_position: Vector3) -> void:
	var animation_time := animation_tree.playback.get_current_play_position()
	var fraction := inverse_lerp(_strike_window.x, _strike_window.y, animation_time)
	var progress_percent := clampf(fraction, 0.0, 1.0) * 100.0
	_rewinding_after_hit = true
	cancel_strike()
	_body_punch.global_position = hit_position
	_body_punch.play()
	strike_collision.emit(zone, progress_percent, _strike_action)
	await animation_tree.rewind_strike()
	_rewinding_after_hit = false
	finish_attack()


# Knockback and movement

func start_knockback(attacker: CharacterBody3D, blocked: bool, multiplier := 1.0) -> void:
	if not is_instance_valid(attacker):
		return
	var direction := _fighter.global_position - attacker.global_position
	direction.y = 0.0
	var attacker_is_player := attacker.is_in_group(&"player")
	if direction.is_zero_approx():
		direction = -attacker.global_basis.z if attacker_is_player else attacker.global_basis.z
		direction.y = 0.0
	var player := attacker if attacker_is_player else _fighter
	var collider: CollisionShape3D = player.get_node("CollisionShape3D")
	var player_height := (collider.shape as BoxShape3D).size.y * collider.global_basis.y.length()
	var distance := player_height * KNOCKBACK_HEIGHT_FRACTION * multiplier
	if blocked:
		distance *= BLOCK_KNOCKBACK_MULTIPLIER
	_knockback_velocity = direction.normalized() * (distance / KNOCKBACK_DURATION)
	_knockback_time_left = KNOCKBACK_DURATION


func stop_knockback() -> void:
	_knockback_time_left = 0.0


func move_fighter(delta: float) -> void:
	if _knockback_time_left <= 0.0:
		_fighter.move_and_slide()
		return
	var step_time := minf(delta, _knockback_time_left)
	var horizontal := _knockback_velocity * (step_time / delta)
	_knockback_time_left -= step_time
	_fighter.velocity.x = horizontal.x
	_fighter.velocity.z = horizontal.z
	_fighter.move_and_slide()
	_fighter.velocity.x = 0.0
	_fighter.velocity.z = 0.0


# Combat audio setup

func _create_punch_audio(player_name: String, stream: AudioStream) -> AudioStreamPlayer3D:
	var audio := AudioStreamPlayer3D.new()
	audio.name = player_name
	audio.stream = stream
	audio.bus = &"SFX"
	audio.max_polyphony = 2
	add_child(audio)
	return audio
