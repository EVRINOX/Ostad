class_name WheelRig
extends RefCounted

# Finds the wheels split off by tools/split_wheels.py, rolls them with the road and steers the front axle.
var _front: Array[Node3D] = []
var _rear: Array[Node3D] = []
var _static: Array[Node3D] = []
# Bodies from tools/build_vehicles.py: their wheels_static is a complete light vehicle, so the rest hides.
var _full: Array[Node3D] = []
var _rest: Array[Transform3D] = []

# Apply body travel about the chassis, leaving both wheel pivots on the road.
func suspend(offset: Transform3D) -> void:
	if not _near:
		return
	if _rest.is_empty():
		for part in _full:
			_rest.append(part.transform)
	for i in _full.size():
		_full[i].transform = offset*_rest[i]

var _shade: Array[GeometryInstance3D] = []
var _near: bool = true
var _settled: bool = false

static func of(model: Node, light: Node3D = null) -> WheelRig:
	# light: a complete simple model to show instead from afar.
	var rig := WheelRig.new()
	for node: Node in model.find_children("wheel*","Node3D",true,false):
		var part := node as Node3D
		if part.name.begins_with("wheels_static"):
			rig._static.append(part)
		elif part.name.begins_with("wheel_front"):
			rig._front.append(part)
		elif part.name.begins_with("wheel_rear"):
			rig._rear.append(part)
	if light != null:
		for part in rig._static:
			part.hide()
		rig._static.assign([light])
		model.add_child(light)
	for label in ["body","people","CNG","Crew"]:
		var part := model.find_child(label,true,false) as Node3D
		if part != null and not rig._static.is_empty():
			rig._full.append(part)
	if not rig._full.is_empty():
		# Close up the light version stays as the shadow, which nobody can tell apart.
		for part in rig._static:
			rig._shade.append_array(_meshes(part))
		for part in rig._full+rig._front+rig._rear:
			for mesh in _meshes(part):
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.set_near(true)
	return rig

static func _meshes(part: Node3D) -> Array[GeometryInstance3D]:
	var result: Array[GeometryInstance3D] = []
	if part is GeometryInstance3D:
		result.append(part)
	result.append_array(part.find_children("*","GeometryInstance3D",true,false))
	return result

func count() -> int:
	return _front.size()+_rear.size()

func is_near() -> bool:
	return _near

func set_near(near: bool) -> void:
	# From afar one fixed set of wheels saves four to six draw calls per vehicle.
	if near == _near and _settled:
		return
	_settled = true
	_near = near
	for part in _static:
		part.visible = not near or not _shade.is_empty()
	for mesh in _shade:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if near else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for part in _front+_rear+_full:
		part.visible = near

func turn(metres: float, steer: float) -> void:
	# metres: distance rolled, forwards positive. steer: front wheel angle, left positive.
	if not _near:
		return
	for part in _front:
		part.rotation = Vector3(-fposmod(metres/part.position.y,TAU),steer,0.0)
	for part in _rear:
		part.rotation.x = -fposmod(metres/part.position.y,TAU)

# Traffic wheels steer around a common centre. Each tyre travels its own arc.
# Build the basis explicitly so rolling through a full turn never tilts the steering axis.
var _traffic_id := -1
var _travel := 0.0
var _angles := PackedFloat32Array()

func turn_traffic(vehicle_id: int, metres: float, curvature: float, span: float) -> void:
	# A pooled body starts a new odometer when it changes cars.
	var step := metres-_travel if vehicle_id == _traffic_id else 0.0
	_traffic_id = vehicle_id
	_travel = metres
	if not _near:
		return
	if _angles.is_empty():
		_angles.resize(count())
	var i := 0
	for part in _front:
		var along := 1.0-part.position.x*curvature
		var across := span*curvature
		var yaw := -atan2(across,along)
		var distance := step*sqrt(along*along+across*across)
		_angles[i] = fposmod(_angles[i]-distance/part.position.y,TAU)
		part.basis = Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,_angles[i])
		i += 1
	for part in _rear:
		var distance := step*(1.0-part.position.x*curvature)
		_angles[i] = fposmod(_angles[i]-distance/part.position.y,TAU)
		part.basis = Basis(Vector3.RIGHT,_angles[i])
		i += 1
