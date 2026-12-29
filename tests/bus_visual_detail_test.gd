extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var lengths := {"local_number6":10.01,"city_turag":11.14,"highway_ena":12.44,"scania":13.80}
	var budget := {"local_number6":18000,"city_turag":15500,"highway_ena":15500,"scania":11500}
	var traffic := TrafficAI.new()
	root.add_child(traffic)
	traffic.set_physics_process(false)
	for key: String in lengths:
		var model: Node = TrafficAI.MODELS[key].instantiate()
		var body: MeshInstance3D = model.get_node("body")
		assert(body.mesh.get_surface_count() == 1)
		var bounds := body.mesh.get_aabb().size
		assert(absf(bounds.z-float(lengths[key])) < 0.4)
		assert(bounds.x <= TrafficAI.model_width(key,TrafficAI.GEOMETRY[key].x)+0.015)
		assert(body.mesh.get_faces().size()/3 < int(budget[key]))
		var arrays := body.mesh.surface_get_arrays(0)
		var dark_vertices := 0
		for k in arrays[Mesh.ARRAY_VERTEX].size():
			if roundi(arrays[Mesh.ARRAY_TEX_UV2][k].x) == 1 and arrays[Mesh.ARRAY_VERTEX][k].z < -bounds.z*0.37 and arrays[Mesh.ARRAY_VERTEX][k].y > 1.2:
				dark_vertices += 1
		assert(dark_vertices >= 40) # Physical windshield hardware shares original surface.
		assert(model.find_children("wheel_front*","MeshInstance3D",true,false).size() == 2)
		model.free()
	assert(traffic.fits_lane({"width":7.8,"one_way":true,"bridge":false,"lane_count":2},TrafficAI.class_width("city_bus")))
	assert(not traffic.fits_lane({"width":6.2,"one_way":true,"bridge":false,"lane_count":2},TrafficAI.class_width("coach")))
	traffic.free()
	print("PASS: four original bus meshes, physical hardware, unchanged material count and wheels, actual envelope clearance")
	quit()
