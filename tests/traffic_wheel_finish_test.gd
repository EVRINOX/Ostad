extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var traffic := TrafficAI.new()
	var checked := 0
	for key: String in TrafficAI.MODELS:
		if key == "cng":
			continue
		var original := (TrafficAI.MODELS[key] as PackedScene).instantiate()
		var body := traffic._borrow(key)
		for wheel: MeshInstance3D in body.node.find_children("wheel_*","MeshInstance3D",true,false):
			if not wheel.name.begins_with("wheel_front") and not wheel.name.begins_with("wheel_rear"):
				continue
			var before := original.find_child(wheel.name,true,false) as MeshInstance3D
			assert(before != null and wheel.position.is_equal_approx(before.position))
			assert(wheel.mesh.has_meta("realistic_traffic_wheel"))
			assert(wheel.mesh.get_surface_count() == 1)
			assert(wheel.mesh.surface_get_array_index_len(0)/3 <= 480)
			var bounds := wheel.mesh.get_aabb()
			assert(absf(bounds.size.x-before.mesh.get_aabb().size.x)<0.002)
			assert(absf(bounds.size.y-wheel.position.y*2.0)<0.002)
			assert(wheel.mesh.surface_get_material(0) is ShaderMaterial)
			checked += 1
		var far := body.node.find_child("wheels_static",true,false) as Node3D
		assert(far != null)
		body.rig.set_near(false)
		assert(far.visible)
		body.rig.set_near(true)
		body.node.free()
		original.free()
	assert(checked > 100)
	for kind in ["rickshaw","motorbike"]:
		var model := TwoWheeler.create(kind)
		for wheel: MeshInstance3D in model._wheels:
			assert(wheel.get_active_material(0) is ShaderMaterial)
		model.free()
	var body := traffic._borrow("cng")
	assert(body.rig.count() == 3)
	assert(body.node.find_children("Tyre","MeshInstance3D",true,false).size() == 3)
	for tyre: MeshInstance3D in body.node.find_children("Tyre","MeshInstance3D",true,false):
		assert(tyre.mesh.has_meta("realistic_traffic_wheel"))
	body.node.free()
	traffic.free()
	var scenery := StreetScenery.new()
	root.add_child(scenery)
	await process_frame
	assert(scenery._solid_owners.size() == StreetScenery.MAX_TREES+StreetScenery.MAX_LIGHTS)
	assert(scenery._solid_body.get_child_count() == 1)
	scenery._place_solid(0,Vector3(10,0,10))
	await process_frame
	await physics_frame
	assert(not scenery._solid_body.is_shape_owner_disabled(scenery._solid_owners[0]))
	var ray := PhysicsRayQueryParameters3D.create(Vector3(9,1.5,10),Vector3(11,1.5,10))
	var hit := scenery.get_world_3d().direct_space_state.intersect_ray(ray)
	assert(hit.get("collider") == scenery._solid_body)
	scenery._disable_solid(0)
	await process_frame
	await physics_frame
	assert(scenery.get_world_3d().direct_space_state.intersect_ray(ray).is_empty())
	print("PASS: ",checked," fitted traffic wheel meshes, retained spoke wheels, near/far LOD and node-free roadside shape collision")
	quit()
