extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node3D = load("res://scenes/map_preview.tscn").instantiate()
	root.add_child(scene)
	var stream: WorldStream = scene.get_node("Stream")
	assert(stream.region_name == "Dhaka University / Nilkhet")
	assert(stream.attribution.contains("OpenStreetMap contributors"))
	assert(stream.loaded_count() > 0 and stream.loaded_count() <= 9)
	assert(stream.building_mesh_count() > 0)
	print("PASS: real Dhaka region, attribution, road tiles and buildings")
	quit()
