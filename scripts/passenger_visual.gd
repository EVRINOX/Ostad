class_name PassengerVisual
extends Node3D

const MODELS: Array[PackedScene] = [
	preload("res://assets/people/walker_01.glb"),
	preload("res://assets/people/walker_04.glb"),
	preload("res://assets/people/walker_07.glb"),
	preload("res://assets/people/walker_12.glb")
]
var _index: int = -1
var _animation: AnimationPlayer
var _model: Node

func _ready() -> void:
	choose(0)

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
	for node in model.find_children("*","AnimationPlayer",true,false):
		_animation = node as AnimationPlayer
		for label in ["Walk","Idle"]:
			if _animation.has_animation(label):
				_animation.get_animation(label).loop_mode = Animation.LOOP_LINEAR
		break
	set_motion(false)

func set_motion(moving: bool, pace: float = 1.0) -> void:
	if not is_instance_valid(_animation):
		return
	var label := "Walk" if moving else "Idle"
	if _animation.has_animation(label):
		if _animation.current_animation != label:
			_animation.play(label,0.15)
			_animation.seek(fposmod(float(get_instance_id())*.131,_animation.get_animation(label).length),true)
		_animation.speed_scale = pace if moving else 1.0
