extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var images: Dictionary = {}
	for key: String in LocalEnvironment.SIZES:
		var model := LocalEnvironment.make_model(key)
		root.add_child(model)
		var meshes := model.find_children("*", "MeshInstance3D", true, false).filter(func(m): return not m.get_meta("architecture_detail",false))
		assert(meshes.size() == 3)
		var previous_triangles := 3101
		for i in 3:
			var mesh: MeshInstance3D = meshes[i]
			assert(mesh.mesh.get_surface_count() == 1)
			var triangles: int = int(mesh.mesh.surface_get_array_index_len(0) / 3.0)
			assert(triangles > 0 and triangles < previous_triangles)
			previous_triangles = triangles
			var mat := mesh.mesh.surface_get_material(0) as StandardMaterial3D
			assert(mat != null and mat.albedo_texture != null)
			images[mat.albedo_texture.get_instance_id()] = mat.albedo_texture
			assert(mesh.visibility_range_begin == [0.0, 35.0, 90.0][i])
			assert(mesh.visibility_range_end == [35.0, 90.0, 0.0][i])
			var aabb := mesh.get_aabb()
			var size: Vector3 = LocalEnvironment.SIZES[key]
			assert(aabb.size.x <= size.x + 0.01 and aabb.size.z <= size.z + 0.01)
		if LocalFacade.SIGNS.has(key):
			var facade := model.get_node("ArchitecturalFacade") as MeshInstance3D
			var letters := model.get_node("RaisedSignLetters") as MeshInstance3D
			assert(facade.mesh.get_surface_count() >= 1 and facade.mesh.get_surface_count() <= 3)
			var facade_triangles := 0
			for surface in facade.mesh.get_surface_count():
				facade_triangles += int(facade.mesh.surface_get_array_index_len(surface)/3.0)
			assert(facade_triangles < 3500)
			assert(letters.mesh is TextMesh and letters.mesh.get_aabb().size.z > 0.0)
			var triangle_count := 0
			for surface in letters.mesh.get_surface_count():
				triangle_count += int(letters.mesh.surface_get_arrays(surface)[Mesh.ARRAY_INDEX].size()/3.0)
			assert(triangle_count > 0 and triangle_count <= 3500)
			assert(facade.visibility_range_end == 90.0 and letters.visibility_range_end == 90.0)
			var size: Vector3 = LocalEnvironment.SIZES[key]
			var bounds := facade.get_aabb()
			assert(bounds.position.x >= -size.x*0.5 and bounds.end.x <= size.x*0.5)
			assert(bounds.end.z <= size.z*0.5 and bounds.end.y <= size.y)
		if key == "pedestrian_bridge":
			assert(model.get_node("BridgeCollision").get_child_count() > 0)
		model.free()
	assert(images.size() == 1)
	assert(LocalEnvironment.candidates(1, 1, 0).size() == 6)
	assert(LocalEnvironment.candidates(1, 4, 0).size() == 3)
	assert(LocalEnvironment.candidates(6, 1, 0).has("fish_market"))
	assert(LocalEnvironment.candidates(7, 1, 0).is_empty())
	var net := RoadNetwork.new()
	net.add_tile(Vector2i.ZERO,[{"a":[-40, 0], "b":[40, 0], "width":6.0, "class":"secondary"}],Vector2.ZERO)
	var road: RoadNetwork.Road = net.roads(Vector2i.ZERO)[0]
	var solids := SolidIndex.new()
	var height := func(_p: Vector2): return 0.0
	var water := func(_p: Vector2): return false
	assert(LocalEnvironment.bridge_clear(Vector2.ZERO,road,net,solids,height,water))
	solids.add(PackedVector2Array([Vector2(-2,8),Vector2(2,8),Vector2(2,12),Vector2(-2,12)]))
	assert(not LocalEnvironment.bridge_clear(Vector2.ZERO,road,net,solids,height,water))
	print("PASS: 10 local models, 30 visual LODs, one shared image, bounded facade/raised lettering geometry, plot selection, bridge collision and clearance")
	quit()
