class_name Geometry
extends RefCounted

static func material(tint: Color, roughness: float = 0.9, metallic: float = 0.0) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = tint
	result.roughness = roughness
	result.metallic = metallic
	return result

static func box(parent: Node3D, pos: Vector3, dimensions: Vector3, mat: Material, collides: bool = false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	mesh.material = mat
	var instance := MeshInstance3D.new()
	instance.position = pos
	instance.mesh = mesh
	parent.add_child(instance)
	if collides:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var bounds := BoxShape3D.new()
		bounds.size = dimensions
		shape.shape = bounds
		body.add_child(shape)
		instance.add_child(body)
	return instance

static func cylinder(parent: Node3D, pos: Vector3, radius: float, length: float, mat: Material, rotation: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 16
	mesh.material = mat
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	instance.rotation_degrees = rotation
	parent.add_child(instance)
	return instance

static func textured_material(texture: Texture2D, roughness: float = 0.92, uv_scale: float = 1.0) -> StandardMaterial3D:
	var mat := material(Color.WHITE,roughness)
	mat.albedo_texture = texture
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.uv1_scale = Vector3(uv_scale,uv_scale,1.0)
	return mat
