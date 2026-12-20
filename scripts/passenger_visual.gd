class_name PassengerVisual
extends Node3D

var _arm: Node3D
var _time: float = 0.0

func _ready() -> void:
	var skin := Geometry.material(Color("#91694e"),0.98)
	var shirt := Geometry.material(Color("#b2c9a0"),0.88)
	var trousers := Geometry.material(Color("#313e48"),0.94)
	var shoes := Geometry.material(Color("#292925"))
	var hair := Geometry.material(Color("#292724"))
	Geometry.box(self,Vector3(0,1.11,0),Vector3(0.38,0.58,0.25),shirt)
	var head := SphereMesh.new()
	head.radius = 0.13
	head.height = 0.25
	head.radial_segments = 12
	head.rings = 6
	var face := MeshInstance3D.new()
	face.mesh = head
	face.material_override = skin
	face.position = Vector3(0,1.56,0)
	add_child(face)
	var cap := SphereMesh.new()
	cap.radius = 0.134
	cap.height = 0.12
	cap.radial_segments = 12
	cap.rings = 4
	var top := MeshInstance3D.new()
	top.mesh = cap
	top.material_override = hair
	top.position = Vector3(0,1.65,0)
	add_child(top)
	for x in [-0.10,0.10]:
		Geometry.box(self,Vector3(x,0.46,0),Vector3(0.17,0.72,0.19),trousers)
		Geometry.box(self,Vector3(x,0.08,-0.04),Vector3(0.19,0.14,0.28),shoes)
	Geometry.box(self,Vector3(-0.24,1.08,0),Vector3(0.12,0.45,0.14),shirt)
	_arm = Node3D.new()
	_arm.position = Vector3(0.23,1.36,0)
	add_child(_arm)
	Geometry.box(_arm,Vector3(0,-0.16,0),Vector3(0.13,0.32,0.14),shirt)
	Geometry.box(_arm,Vector3(0,-0.37,0),Vector3(0.10,0.16,0.10),skin)
	Geometry.box(self,Vector3(-0.25,0.84,0.15),Vector3(0.24,0.28,0.15),Geometry.material(Color("#815d3f")))

func _process(delta: float) -> void:
	if visible:
		_time += delta
		_arm.rotation.z = -1.8+sin(_time*4.0)*0.24
