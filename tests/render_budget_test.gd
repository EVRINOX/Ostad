extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	var stats: Dictionary = scene.stream.render_budget()
	assert(stats["tiles"] <= 9)
	assert(stats["world_meshes"] <= 36)
	assert(stats["triangles"] < 40000)
	for name in ["asphalt","facade","concrete","ground"]:
		var texture: Texture2D = load("res://assets/textures/%s.png" % name)
		assert(texture.get_size() == Vector2(256,256))
	scene.hud._toggle_graphics()
	assert(not scene.get_node("Sun").shadow_enabled)
	assert(scene.player.get_node("SpringArm3D/Camera3D").far == 240.0)
	scene.hud._toggle_graphics()
	assert(scene.get_node("Sun").shadow_enabled)
	print("PASS: bounded pilot geometry budget: ",stats)
	quit()
