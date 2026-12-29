class_name SimpleVehicle
extends RefCounted

# Box-built stand-ins until real Leguna and Chander gari models exist. Nose faces -Z.
static func build(id: String) -> Node3D:
	var root := Node3D.new()
	var leguna := id == "leguna"
	var paint := Color("#1f5fa8") if leguna else Color("#3f6b3a")
	var dark := Color("#22262a")
	var half := 2.1 if leguna else 2.2
	_box(root,Vector3(1.75,0.55,half*2.0),Vector3(0,0.75,0),paint)
	if leguna:
		_box(root,Vector3(1.75,0.9,1.0),Vector3(0,1.45,-1.55),paint)
		_box(root,Vector3(1.6,0.5,0.04),Vector3(0,1.6,-2.07),Color("#8fb8c8"))
		_box(root,Vector3(1.8,0.1,4.2),Vector3(0,2.2,0),Color("#e8e4d8"))
	else:
		# Open jeep: long bonnet, windscreen frame, roll bars.
		_box(root,Vector3(1.3,0.35,1.3),Vector3(0,1.2,-1.5),paint)
		_box(root,Vector3(1.7,0.5,0.06),Vector3(0,1.55,-0.8),Color("#8fb8c8"))
		_box(root,Vector3(1.8,0.08,0.08),Vector3(0,2.05,0.3),dark)
	for side in [-0.82,0.82]:
		_box(root,Vector3(0.08,0.4,2.4),Vector3(side,1.2,0.75),paint)
		_box(root,Vector3(0.35,0.1,2.3),Vector3(side*0.72,1.15,0.75),dark)
		for z in ([-1.05,0.3,1.95] if leguna else [0.3,1.9]):
			_box(root,Vector3(0.07,1.2 if leguna else 0.8,0.07),Vector3(side,1.6 if leguna else 1.65,z),dark)
	for end: Array in [["front",-half+0.65],["rear",half-0.65]]:
		for side in [-0.82,0.82]:
			var wheel := Node3D.new()
			wheel.name = "wheel_%s_%s" % [end[0],"l" if side < 0 else "r"]
			wheel.position = Vector3(side,0.38,end[1])
			root.add_child(wheel)
			for part: Array in [[0.38,0.24,dark],[0.19,0.26,Color("#b8bcc0")]]:
				var disc := CylinderMesh.new()
				disc.top_radius = part[0]
				disc.bottom_radius = part[0]
				disc.height = part[1]
				var mesh := _mesh(wheel,disc,Vector3.ZERO,part[2])
				mesh.rotation.z = PI/2.0
	return root

static func _box(to: Node3D, size: Vector3, at: Vector3, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	_mesh(to,box,at,color)

static func _mesh(to: Node3D, shape: Mesh, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.roughness = 0.6
	mesh.mesh = shape
	mesh.material_override = paint
	mesh.position = at
	to.add_child(mesh)
	return mesh
