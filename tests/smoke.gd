extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	scene.region_path = "res://world/regions/dhaka_university"
	root.add_child(scene)
	var vehicle: DriverVehicle = scene.get_node("Vehicle")
	scene._perform_action()
	await process_frame
	var frames: int = 0
	var start: Vector3 = vehicle.position
	Input.action_press("accelerate")
	while frames < 50:
		await physics_frame
		frames += 1
	Input.action_release("accelerate")
	if vehicle.distance_m <= 0.1 or vehicle.position.distance_to(start) <= 0.1:
		push_error("Vehicle did not move")
		quit(1)
		return
	var moving_speed: float = vehicle.speed_mps
	Input.action_press("brake")
	for i in 40:
		await physics_frame
	Input.action_release("brake")
	if vehicle.speed_mps >= moving_speed:
		push_error("Brake did not reduce speed")
		quit(1)
		return
	print("PASS: scene, driving, distance, brake")
	quit()
