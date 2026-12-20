class_name PassengerVisual
extends Node3D

const MODELS: Array[PackedScene] = [
	preload("res://assets/people/passenger_01.glb"),
	preload("res://assets/people/passenger_04.glb"),
	preload("res://assets/people/passenger_07.glb"),
	preload("res://assets/people/passenger_12.glb")
]
var _index: int = -1

func _ready() -> void:
	choose(0)

func choose(index: int) -> void:
	index = posmod(index,MODELS.size())
	if index == _index:
		return
	_index = index
	for child in get_children():
		remove_child(child)
		child.queue_free()
	add_child(MODELS[index].instantiate())
