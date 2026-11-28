extends AnimationTree


const STRIKE_REWIND_SPEED := 1.6
const STRIKE_POSE_HOLD_SECONDS := 0.5
const HEAVY_ATTACK_COOLDOWN := 3.0
const ATTACK_ACTIONS: Array[StringName] = [&"basic_attack_1", &"basic_attack_2", &"heavy_attack"]

signal strike_pose_released
signal strike_rewind_finished

@export var style: GameManager.Martial_arts = GameManager.Martial_arts.BOXING:
	get:
		return _style
	set(value):
		if state_machine == null:
			_style = value
		else:
			set_style(value)

@onready var animation_player: AnimationPlayer = get_node(anim_player)

var state_machine: AnimationNodeStateMachine
var playback: AnimationNodeStateMachinePlayback
var _style: GameManager.Martial_arts = GameManager.Martial_arts.BOXING
var _strike_rewind: Tween
var _holding_strike_pose := false
var _heavy_attack_cooldown_left := 0.0


# Initialization and cooldowns

func _ready() -> void:
	if animation_player.has_animation_library(&""):
		animation_player.remove_animation_library(&"")
	for library_name in GameManager.ANIMATION_LIBRARIES:
		if not animation_player.has_animation_library(library_name):
			animation_player.add_animation_library(library_name, GameManager.ANIMATION_LIBRARIES[library_name])
	tree_root = tree_root.duplicate(true)
	var blend_tree := tree_root as AnimationNodeBlendTree
	state_machine = blend_tree.get_node(&"StateMachine") as AnimationNodeStateMachine
	playback = get("parameters/StateMachine/playback")
	if not set_style(style):
		set_style(GameManager.Martial_arts.BOXING)


func _physics_process(delta: float) -> void:
	_heavy_attack_cooldown_left = maxf(0.0, _heavy_attack_cooldown_left - delta)


# Fighting styles

func set_style(new_style: GameManager.Martial_arts) -> bool:
	if state_machine == null:
		_style = new_style
		return true
	var mapping := GameManager.get_style_animations(new_style)
	if mapping.is_empty():
		return false
	for action in mapping:
		if not state_machine.has_node(action) or not state_machine.get_node(action) is AnimationNodeAnimation:
			push_error("AnimationTree is missing action: %s" % action)
			return false
		if not animation_player.has_animation(mapping[action]):
			push_error("AnimationPlayer is missing clip: %s" % mapping[action])
			return false
	active = false
	for action in mapping:
		var animation_node := state_machine.get_node(action) as AnimationNodeAnimation
		animation_node.animation = mapping[action]
	_style = new_style
	active = true
	playback.start(&"neutral_idle")
	return true


# Animation playback

func play_locomotion(in_combat: bool, moving: bool) -> void:
	if playback == null:
		return
	var action: StringName
	if in_combat:
		action = &"combat_walk" if moving else &"idle"
	else:
		action = &"walk" if moving else &"neutral_idle"
	playback.travel(action)


func play_action(action: StringName, immediate := false) -> bool:
	if playback == null or not state_machine.has_node(action):
		return false
	if not state_machine.get_node(action) is AnimationNodeAnimation:
		return false
	if action == &"heavy_attack":
		if not is_heavy_attack_ready():
			return false
		_heavy_attack_cooldown_left = HEAVY_ATTACK_COOLDOWN
	if immediate:
		# At the finish marker, start directly so repeated inputs can replay the same clip.
		playback.start(action)
	else:
		playback.travel(action)
	return true


func stop_action() -> void:
	playback.travel(&"idle")


func interrupt_action() -> void:
	if _strike_rewind != null:
		_strike_rewind.kill()
		_finish_strike_rewind()
	else:
		playback.start(&"idle")


func is_heavy_attack_ready() -> bool:
	return is_zero_approx(_heavy_attack_cooldown_left)


func get_current_action() -> StringName:
	if playback == null:
		return &""
	return playback.get_current_node()


func get_current_animation_name() -> StringName:
	var action := get_current_action()
	if action.is_empty():
		return &""
	if action == &"combat_walk":
		action = &"idle"
	var animation_node := state_machine.get_node(action) as AnimationNodeAnimation
	return animation_node.animation if animation_node != null else &""


func is_playing_attack() -> bool:
	return get_current_action() in ATTACK_ACTIONS


func is_action_blending() -> bool:
	return playback != null and not playback.get_fading_from_node().is_empty()


# Hit freeze and rewind

func rewind_strike() -> void:
	var clip := get_current_animation_name()
	if not active or not animation_player.has_animation(clip):
		return

	var hit_position := playback.get_current_play_position()
	active = false
	animation_player.pause()
	animation_player.assigned_animation = clip
	# Sample poses without replaying the strike's method tracks.
	animation_player.seek(hit_position, true, true)
	_holding_strike_pose = true
	_strike_rewind = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_strike_rewind.tween_interval(STRIKE_POSE_HOLD_SECONDS)
	_strike_rewind.tween_callback(_release_strike_pose)
	_strike_rewind.tween_method(animation_player.seek.bind(true, true), hit_position, 0.0, hit_position / STRIKE_REWIND_SPEED)
	_strike_rewind.tween_callback(_finish_strike_rewind)
	await strike_rewind_finished


func is_holding_strike_pose() -> bool:
	return _holding_strike_pose


func _release_strike_pose() -> void:
	if _holding_strike_pose:
		_holding_strike_pose = false
		strike_pose_released.emit()


func _finish_strike_rewind() -> void:
	_strike_rewind = null
	playback.start(&"idle")
	active = true
	_release_strike_pose()
	strike_rewind_finished.emit()
