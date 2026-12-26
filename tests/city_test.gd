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
	assert(scene.stream.active_roads().size() > 100)
	assert(scene.dispatch.areas.size() == 30 and scene.dispatch.stations.size() > 60)
	print("DHAKA INITIAL BUDGET ",scene.stream.render_budget())
	scene.dispatch.seed_with(3)
	scene.hud._rent_button.pressed.emit()
	assert(scene.shift.active)
	# Every named area is reachable from the garage and back along legal directions.
	var home: int = scene.dispatch.router.nearest_stand(Vector2(scene.garage.x,scene.garage.z))
	for area: Dictionary in scene.dispatch.areas:
		assert(scene.dispatch.router.between(home,area["node"]).size() > 0)
		assert(scene.dispatch.router.between(area["node"],home).size() > 0)
	await process_frame
	await process_frame
	assert(scene._nav_path.size() > 1)
	var start: Vector3 = scene.player.position
	for frame in 420:
		var to: Vector2 = scene._nav_next-Vector2(scene.player.position.x,scene.player.position.z)
		var local: Vector3 = scene.player.global_basis.inverse()*Vector3(to.x,0,to.y)
		Input.action_release("steer_left")
		Input.action_release("steer_right")
		if scene.player.speed_mps < 6.0:
			Input.action_press("accelerate")
		else:
			Input.action_release("accelerate")
		if absf(local.x) > 0.8:
			Input.action_press("steer_right" if local.x > 0 else "steer_left")
		await physics_frame
	for key in ["accelerate","steer_left","steer_right"]:
		Input.action_release(key)

	assert(start.distance_to(scene.player.position) > 25.0)
	scene.hud.map_button.pressed.emit()
	# The image is picked up by the HUD tick after the one that opens the panel.
	await process_frame
	await process_frame
	await process_frame
	assert(scene.hud._overview.visible and scene.hud._overview.map != null)
	assert(scene.player.input_locked)
	scene.hud.map_button.pressed.emit()
	assert(not scene.player.input_locked)
	var path: PackedVector2Array = scene.dispatch.router.between(home,scene.dispatch.areas[17]["node"])
	var rail_found: bool = false
	var tiles: int = 0
	for i in range(0,path.size(),25):
		scene.stream.update_center(path[i])
		assert(scene.stream.loaded_count() <= 9 and scene.stream.loaded_count() > 0)
		tiles += 1
		for values: Array in scene.stream._rails.values():
			if not values.is_empty():
				rail_found = true
		await process_frame
	assert(scene.player.audio._engine.stream is AudioStreamOggVorbis)
	scene.player.audio.update_speed(0,false,"bus",true)
	assert(scene.player.audio._vehicle_id == "bus")
	scene.player.audio.set_muted(true)
	assert(scene.player.audio._engine.volume_db <= -70)
	print("PASS: Dhaka routing to 30 areas, packed tile streaming, city overview, recorded audio; ",tiles," sample positions; metro seen: ",rail_found)
	quit()
