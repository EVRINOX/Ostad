@tool
extends EditorScenePostImport

# Keep the source models intact. Walker and officer sheets are identical to
# the corresponding seated passengers after ETC2 import.
func _post_import(scene: Node) -> Object:
	var file := get_source_file().get_file()
	for node: MeshInstance3D in scene.find_children("*","MeshInstance3D",true,false):
		var mesh := node.mesh as ArrayMesh
		if mesh == null:
			continue
		if file == "dump_truck.glb":
			if mesh.get_surface_count() == 25:
				node.mesh = _body(mesh)
			continue
		var id := "04" if file == "traffic_officer.glb" else file.get_basename().right(2)
		var number: int = {"01":2,"04":4,"07":8,"12":12}[id]
		var path := "res://assets/people/passenger_%s_Material_%d_baseColor.jpg" % [id,number]
		for i in mesh.get_surface_count():
			var mat := mesh.surface_get_material(i) as StandardMaterial3D
			if mat != null and mat.albedo_texture != null:
				mat.albedo_texture = load(path)
	return scene

func _body(mesh: ArrayMesh) -> ArrayMesh:
	# The artist uses several names for the same opaque finish. Preserve
	# separate glass, wheels, UV sets, tangents and material properties.
	var groups: Dictionary = {}
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as StandardMaterial3D
		if mat == null or mat.albedo_texture == null:
			return mesh
		var key := [mat.albedo_texture,mat.albedo_color,mat.metallic,mat.roughness,mat.cull_mode,mesh.surface_get_format(i)]
		if mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			key.append(i)
		if not groups.has(key):
			groups[key] = []
		groups[key].append(i)
	var combined := ImporterMesh.new()
	for group: Array in groups.values():
		var first: int = group[0]
		var arrays := mesh.surface_get_arrays(first)
		for i in group.slice(1):
			var src := mesh.surface_get_arrays(i)
			var base: int = arrays[Mesh.ARRAY_VERTEX].size()
			for index in src[Mesh.ARRAY_INDEX]:
				arrays[Mesh.ARRAY_INDEX].append(base+index)
			for slot in Mesh.ARRAY_INDEX:
				if src[slot] != null:
					arrays[slot].append_array(src[slot])
		combined.add_surface(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},mesh.surface_get_material(first),mesh.surface_get_name(first),mesh.surface_get_format(first))
	combined.generate_lods(60.0,25.0,[])
	var result := combined.get_mesh()
	result.shadow_mesh = mesh.shadow_mesh
	return result
