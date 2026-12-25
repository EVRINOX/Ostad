class_name WheelRig
extends RefCounted

# Finds the wheels split off by tools/split_wheels.py, rolls them with the road and steers the front axle.
var _front: Array[Node3D] = []
var _rear: Array[Node3D] = []
var _static: Array[Node3D] = []
var _near: bool = true

static func of(model: Node) -> WheelRig:
	var rig := WheelRig.new()
	for node: Node in model.find_children("wheel*","Node3D",true,false):
		var part := node as Node3D
		if part.name.begins_with("wheels_static"):
			rig._static.append(part)
		elif part.name.begins_with("wheel_front"):
			rig._front.append(part)
		elif part.name.begins_with("wheel_rear"):
			rig._rear.append(part)
	rig.set_near(true)
	return rig

func count() -> int:
	return _front.size()+_rear.size()

func set_near(near: bool) -> void:
	# From afar one fixed set of wheels saves four to six draw calls per vehicle.
	if near == _near and not _static.is_empty() and _static[0].visible != near:
		return
	_near = near
	for part in _static:
		part.visible = not near
	for part in _front+_rear:
		part.visible = near

func turn(metres: float, steer: float) -> void:
	# metres: distance rolled, forwards positive. steer: front wheel angle, left positive.
	if not _near:
		return
	for part in _front:
		part.rotation = Vector3(-fposmod(metres/part.position.y,TAU),steer,0.0)
	for part in _rear:
		part.rotation.x = -fposmod(metres/part.position.y,TAU)
