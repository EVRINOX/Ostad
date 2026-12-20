extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	assert(scene.stream.region_name == "Dhaka University / Nilkhet")
	assert(scene.stream.loaded_count()>0)
	for id in ["cng","laguna","pickup","bus","electric_sedan"]:
		assert(scene.player.configure_vehicle(id))
	for folder in ["padma_bridge","chattogram"]:
		assert(scene.stream.open_region("res://world/regions/"+folder))
		scene.stream.update_center(scene.stream.spawn_xz)
		assert(scene.stream.terrain.available() and scene.stream.loaded_count()>0)
	print("PASS: exported resource pack boots all three real maps and five development vehicle assets")
	quit()
