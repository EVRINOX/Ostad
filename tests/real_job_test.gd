extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	scene.region_path = "res://world/regions/dhaka_university"
	root.add_child(scene)
	var player: DriverVehicle = scene.get_node("Vehicle")
	assert(scene.stream.region_name == "Dhaka University / Nilkhet")
	assert(player.position.distance_to(scene.garage) < 0.1)
	scene._perform_action()
	assert(scene.shift.active)
	player.position = scene.pickup
	scene._perform_action()
	assert(scene.passenger_onboard)
	player.position = scene.dropoff
	scene._perform_action()
	assert(not scene.passenger_onboard and scene.shift.fares_bdt == 300)
	scene.shift.complete_trip(600)
	player.position = scene.garage
	scene._perform_action()
	assert(scene.shift.wallet_bdt == 100 and not scene.shift.active)
	scene._perform_action()
	await process_frame
	Input.action_press("reverse")
	for i in 20:
		await physics_frame
	Input.action_release("reverse")
	assert(player.speed_mps < 0.0)
	player.position.x = 9999.0
	assert(scene.stream.keep_in_region(player))
	assert(scene.stream.bounds_m.has_point(Vector2(player.position.x,player.position.z)))
	print("PASS: real-map rental, simulated job stops, settlement and reverse")
	quit()
