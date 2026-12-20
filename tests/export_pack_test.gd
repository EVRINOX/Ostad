extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	assert(scene.stream.region_name == "Dhaka University / Nilkhet")
	assert(scene.stream.loaded_count()>0)
	assert(FileAccess.file_exists("res://assets/ATTRIBUTION.txt"))
	assert(FileAccess.get_file_as_string("res://assets/ATTRIBUTION.txt").contains("asrafullislamsiam"))
	for profile in VehicleCatalog.VEHICLES:
		assert(scene.player.configure_vehicle(profile["id"]))
	for folder in ["padma_bridge","chattogram"]:
		assert(scene.stream.open_region("res://world/regions/"+folder))
		scene.stream.update_center(scene.stream.spawn_xz)
		assert(scene.stream.terrain.available() and scene.stream.loaded_count()>0)
	print("PASS: exported resource pack boots all three real maps and three licensed vehicle assets and credits")
	quit()
