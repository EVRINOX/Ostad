class_name PassengerVisual
extends Node3D

const MODELS: Array[PackedScene] = [
	preload("res://assets/people/walker_01.glb"),
	preload("res://assets/people/walker_04.glb"),
	preload("res://assets/people/walker_07.glb"),
	preload("res://assets/people/walker_12.glb")
]
# Ground covered by one full cycle of each gait; playback speed is tied to it so feet do not skate.
const WALK_STRIDE: float = 1.2
const RUN_STRIDE: float = 2.3
static var _libraries: Dictionary = {}
var _index: int = -1
var _animation: AnimationPlayer
var _model: Node
var hailing: bool = false
# Poses are worked out here rather than by the player itself: every frame close by, less often
# far away, and not at all while hidden or behind the camera.
const SHADOW_VIEW: float = 30.0
var _owed: float = 0.0
var _beat: int = 0
var _casters: Array[GeometryInstance3D] = []
var _casting: bool = true

func _ready() -> void:
	choose(0)
	_beat = get_index()
	set_process(is_visible_in_tree())

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		set_process(is_visible_in_tree())

func _process(delta: float) -> void:
	_owed += delta
	_beat += 1
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var away := camera.global_position.distance_to(global_position)
		if (away < SHADOW_VIEW) != _casting:
			_casting = not _casting
			for part in _casters:
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _casting else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if away > 25.0 and _beat%(2 if away < 50.0 else 4) != 0:
			return
		if away > 4.0 and not camera.is_position_in_frustum(global_position+Vector3.UP) and not camera.is_position_in_frustum(global_position+Vector3.UP*1.9) and not camera.is_position_in_frustum(global_position):
			return
	if is_instance_valid(_animation):
		_animation.advance(_owed)
	_owed = 0.0

func choose(index: int) -> void:
	index = posmod(index,MODELS.size())
	if index == _index:
		return
	_index = index
	# Only the figure is swapped; owners may attach collision bodies beside it.
	if is_instance_valid(_model):
		remove_child(_model)
		_model.queue_free()
	var model := MODELS[index].instantiate()
	_model = model
	add_child(model)
	move_child(model,0)
	_casters.assign(model.find_children("*","GeometryInstance3D",true,false))
	_casting = true
	for node in model.find_children("*","AnimationPlayer",true,false):
		_animation = node as AnimationPlayer
		_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		if not _libraries.has(index):
			_libraries[index] = Gait.build(model,_animation)
		if _animation.has_animation_library("gait"):
			_animation.remove_animation_library("gait")
		_animation.add_animation_library("gait",_libraries[index])
		_animation.set_blend_time("gait/Idle","gait/Walk",0.3)
		_animation.set_blend_time("gait/Walk","gait/Idle",0.35)
		break
	set_speed(0.0)

func set_speed(speed: float) -> void:
	if not is_instance_valid(_animation):
		return
	if hailing and speed < 0.12:
		if _animation.current_animation != "gait/Hail":
			_animation.play("gait/Hail",0.3)
			_animation.speed_scale = 0.92+fposmod(float(get_instance_id())*.017,0.2)
		return
	var label := "gait/Idle" if speed < 0.12 else ("gait/Run" if speed > 2.1 else "gait/Walk")
	if _animation.current_animation != label:
		_animation.play(label,0.25)
		# People out of step with each other.
		if label == "gait/Idle":
			_animation.seek(fposmod(float(get_instance_id())*.131,_animation.get_animation(label).length),true)
	_animation.speed_scale = 1.0 if speed < 0.12 else (speed/RUN_STRIDE if speed > 2.1 else maxf(0.35,speed/WALK_STRIDE))

func hail(calling: bool) -> void:
	if hailing == calling:
		return
	hailing = calling
	set_speed(0.0)

func set_motion(moving: bool, pace: float = 1.0) -> void:
	set_speed(1.2*pace if moving else 0.0)
