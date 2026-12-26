extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	scene.region_path = "res://world/regions/dhaka_university"
	root.add_child(scene)
	var stats: Dictionary = scene.stream.render_budget()
	assert(stats["tiles"] <= 9)
	assert(stats["world_meshes"] <= 54)
	assert(stats["triangles"] < 40000)
	assert(stats["vertices"] < stats["triangles"]*3)
	assert(scene.stream._scenery.tree_spots.size() > 0 and scene.stream._scenery.tree_spots.size() <= StreetScenery.MAX_TREES)
	assert(scene.stream._scenery.lamp_spots.size() <= StreetScenery.MAX_LIGHTS)
	assert(scene.stream._scenery._shelter.visible)
	assert(scene.stream._scenery._shelter.get_child_count() > 0)
	for name in ["asphalt","facade","concrete","ground"]:
		var texture: Texture2D = load("res://assets/textures/%s.png" % name)
		assert(texture.get_size() == Vector2(256,256))
	scene.hud._toggle_graphics()
	assert(not scene.get_node("Sun").shadow_enabled)
	assert(is_equal_approx(root.scaling_3d_scale,0.75))
	assert(scene.traffic.cars.size() <= 4)
	assert(scene.player.get_node("SpringArm3D/Camera3D").far == 240.0)
	scene.hud._toggle_graphics()
	assert(scene.get_node("Sun").shadow_enabled)
	assert(is_equal_approx(root.scaling_3d_scale,1.0))
	print("PASS: bounded pilot geometry budget: ",stats)
	for region in ["padma_bridge","chattogram"]:
		assert(scene.stream.open_region("res://world/regions/"+region))
		scene.stream.update_center(scene.stream.spawn_xz)
		var regional: Dictionary = scene.stream.render_budget()
		assert(regional["tiles"] <= 9 and regional["world_meshes"] <= 72)
		assert(regional["triangles"] < 120000)
		assert(regional["vertices"] < regional["triangles"]*3)
		print("PASS: ",region," budget ",regional)
	assert(scene.stream.open_region("res://world/regions/dhaka_city"))
	scene.stream.update_center(scene.stream.spawn_xz)
	var city: Dictionary = scene.stream.render_budget()
	print("dhaka_city budget ",city)
	assert(city["triangles"] < 110000 and city["near_only"] < 130000)
	quit()
