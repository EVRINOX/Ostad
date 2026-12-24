extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	assert(scene.stream.region_name == "Dhaka city")
	assert(scene.stream.terrain.available())
	assert(scene.stream._packed_index.size() > 5000)
	assert(scene.stream.loaded_count() > 0 and scene.stream.loaded_count() <= 9)
	assert(scene._routes.size() == 9)
	assert(scene._routes[0]["pickup_name"] == "Nilkhet")
	assert(scene._routes[0]["dropoff_name"] == "Science Lab")
	assert(scene.stream.active_roads().size() > 100)
	var initial: Dictionary = scene.stream.render_budget()
	print("DHAKA INITIAL BUDGET ",initial)
	scene.hud._rent_button.pressed.emit()
	assert(scene.shift.active)
	var start: Vector3 = scene.player.position
	for frame in 1200:
		if scene.passenger_onboard:
			break
		var difference: Vector3 = scene.pickup-scene.player.position
		var local: Vector3 = scene.player.global_basis.inverse()*difference
		Input.action_release("accelerate")
		Input.action_release("brake")
		Input.action_release("steer_left")
		Input.action_release("steer_right")
		if Vector2(difference.x,difference.z).length()<13.0:
			Input.action_press("brake")
		else:
			if scene.player.speed_mps<6.5:
				Input.action_press("accelerate")
			if absf(local.x)>1.1:
				Input.action_press("steer_right" if local.x>0 else "steer_left")
		await physics_frame
	for key in ["accelerate","brake","steer_left","steer_right"]:
		Input.action_release(key)
	assert(start.distance_to(scene.player.position)>40.0)
	assert(scene.passenger_onboard)
	await process_frame
	await process_frame
	assert(scene._nav_path.size() > 20)
	assert(scene._nav_remaining > 900.0 and scene._nav_remaining < 2500.0)
	scene.hud.map_button.pressed.emit()
	await process_frame
	assert(scene.hud._overview.visible and scene.hud._overview.map != null)
	assert(scene.player.input_locked)
	scene.hud.map_button.pressed.emit()
	assert(not scene.player.input_locked)
	var rail_found: bool = false
	var tiles: int = 0
	# Test representative chunks all along the real route; never retain >9.
	var path: PackedVector2Array = scene._routes[0]["path"]
	for i in range(0,path.size(),4):
		scene.stream.update_center(path[i])
		assert(scene.stream.loaded_count() <= 9 and scene.stream.loaded_count() > 0)
		tiles += 1
		for values: Array in scene.stream._rails.values():
			if not values.is_empty():
				rail_found = true
		await process_frame
	scene.player.position = scene.dropoff
	scene._update_tiles()
	scene._perform_action()
	assert(not scene.passenger_onboard and scene.shift.fares_bdt == 300)
	assert(scene._route_index == 1)
	assert(scene._routes[1]["dropoff_name"] == "Kalabagan")
	assert(scene.player.audio._engine.stream is AudioStreamOggVorbis)
	scene.player.audio.update_speed(0,false,"bus",true)
	assert(scene.player.audio._vehicle_id == "bus")
	scene.player.audio.set_muted(true)
	assert(scene.player.audio._engine.volume_db <= -70)
	print("PASS: Dhaka real route, packed tile streaming, rental, passenger payment, full city overview, recorded audio; ",tiles," sample positions; elevated alignment along sampled route: ",rail_found)
	quit()
