extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.hud._rent_button.pressed.emit()
	await process_frame
	var stream: WorldStream = scene.stream
	var player: DriverVehicle = scene.player
	scene.traffic.set_physics_process(false)
	var found := false
	for list: Dictionary in stream._kerbs.values():
		for cell: Vector2i in list:
			for k: Array in list[cell]:
				if float(k[2]) > 12.0:
					var middle: Vector2 = k[0]+k[1]*minf(6.0,float(k[2])*0.5)
					if stream.sidewalk_rise_at(middle+k[3]*0.5) > 0.1:
						found = true
						break
	assert(found)
	# Isolate the controller from buildings/traffic while exercising the same
	# 0.15 m curb height, travel, and actual three vehicle configurations.
	scene.queue_free()
	await process_frame
	player = load("res://scenes/vehicle.tscn").instantiate()
	root.add_child(player)
	player.kerb_shift = Callable()
	player.drive_allowed = func(_p: Vector2): return true
	player.ground_height = func(p: Vector2): return StreetMesher.FOOTPATH_RISE*smoothstep(0.0,0.12,p.x)
	player.sidewalk_height = player.ground_height
	player.bump_height = func(_p: Vector2): return 0.0
	player.input_locked = false
	player.power_available = true
	var jerk := [0]
	player.jolted.connect(func(_speed: float): jerk[0] += 1)
	for id: String in ["cng","bus","dump_truck"]:
		player.configure_vehicle(id)
		player.reset_drive()
		player.position = Vector3(-2.0,DriverVehicle.ROOT_HEIGHT,0.0)
		player.rotation.y = -PI*0.5
		var before: int = jerk[0]
		Input.action_press("accelerate")
		for tick in 175:
			await physics_frame
		Input.action_release("accelerate")
		assert(player.position.x > 1.0 and player.position.y > DriverVehicle.ROOT_HEIGHT+0.12)
		assert(jerk[0] > before)
		print("Mounted curb: ",id," x=",player.position.x," height=",player.position.y)
	print("PASS: actual city kerb sample, all three vehicle controllers mount curb and emit suspension jolt")
	quit()
