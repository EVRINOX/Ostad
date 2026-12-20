extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node3D = load("res://scenes/map_preview.tscn").instantiate()
	root.add_child(scene)
	var stream: WorldStream = scene.get_node("Stream")
	var player: DriverVehicle = scene.get_node("Vehicle")
	assert(stream.loaded_count() > 0 and stream.loaded_count() <= 9)
	assert(Vector2(player.position.x,player.position.z).distance_to(stream.spawn_xz) < 0.1)
	Input.action_press("accelerate")
	for i in 30:
		await physics_frame
	Input.action_release("accelerate")
	assert(player.distance_m > 0.1)
	print("PASS: road preview spawn and driving")
	quit()
