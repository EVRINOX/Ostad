class_name QuadMesh3D
extends RefCounted

# Indexed triangle buffer for one material. Far cheaper than SurfaceTool for thousands of quads.
var points := PackedVector3Array()
var normals := PackedVector3Array()
var uvs := PackedVector2Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, tint := Color.WHITE, far_tint: Variant = null) -> void:
	# a-b is the near edge, c-d the far edge (a below/next to c). far_tint colours c and d.
	var i := points.size()
	points.append_array([a,b,c,d])
	normals.append_array([normal,normal,normal,normal])
	uvs.append_array([ua,ub,uc,ud])
	var end: Color = tint if far_tint == null else far_tint
	colors.append_array([tint,tint,end,end])
	# Godot's front faces wind clockwise; callers only state which way the face looks.
	if (b-a).cross(c-a).dot(normal) > 0.0:
		indices.append_array([i,i+2,i+1,i+2,i+3,i+1])
	else:
		indices.append_array([i,i+1,i+2,i+2,i+1,i+3])

func fan(center: Vector3, rim: PackedVector3Array, uv_scale: float, origin: Vector2) -> void:
	var first := points.size()
	points.append(center)
	points.append_array(rim)
	for p in PackedVector3Array([center])+rim:
		normals.append(Vector3.UP)
		uvs.append((Vector2(p.x,p.z)+origin)*uv_scale)
		colors.append(Color.WHITE)
	var flip := (rim[0]-center).cross(rim[1]-center).y > 0.0
	for i in rim.size():
		var p := first+1+i
		var q := first+1+(i+1)%rim.size()
		indices.append_array([first,q,p] if flip else [first,p,q])

func empty() -> bool:
	return indices.is_empty()

func commit(mesh: ArrayMesh, material: Material, tangents: bool = false) -> void:
	if empty():
		return
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = points
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_TEX_UV] = uvs
	data[Mesh.ARRAY_COLOR] = colors
	data[Mesh.ARRAY_INDEX] = indices
	if tangents:
		# All tangent-space users are ground planes with world-aligned UVs.
		var basis := PackedFloat32Array()
		basis.resize(points.size()*4)
		for i in points.size():
			basis[i*4] = 1.0
			basis[i*4+3] = -1.0
		data[Mesh.ARRAY_TANGENT] = basis
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	mesh.surface_set_material(mesh.get_surface_count()-1,material)
