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
	print("PASS: exported resource pack boots real map and loads five vehicle assets")
	quit()
