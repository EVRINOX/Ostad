extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var truck := preload("res://assets/vehicles/dump_truck.glb").instantiate()
	var matched := false
	for part: MeshInstance3D in truck.find_children("*","MeshInstance3D",true,false):
		if part.mesh.get_surface_count() > 10:
			matched = true
			assert(part.mesh.get_surface_count() <= 20)
			assert(part.mesh.get_faces().size() == 28302)
	assert(matched)
	truck.free()
	for id: String in ["01","04","07","12","officer"]:
		var file := "walker_"+id if id != "officer" else "traffic_officer"
		var model: Node = load("res://assets/people/"+file+".glb").instantiate()
		var passenger := "04" if id == "officer" else id
		var shared := false
		for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
			for i in part.mesh.get_surface_count():
				var mat := part.mesh.surface_get_material(i) as StandardMaterial3D
				if mat != null and mat.albedo_texture != null:
					assert(mat.albedo_texture.resource_path.contains("passenger_"+passenger+"_"))
					shared = true
		assert(shared)
		model.free()
	var pacer := FramePacer.new()
	root.add_child(pacer)
	pacer.automatic = true
	pacer.begin(false)
	for frame in 60:
		pacer._process(1.0/60.0)
	for frame in 72:
		pacer._process(0.22 if frame%18 == 0 else 1.0/60.0)
	assert(pacer.step == 0)
	for frame in 80:
		pacer._process(0.030)
	assert(pacer.step > 0)
	print("PASS: truck geometry, shared people textures and transient vs sustained load")
	quit()
