extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var player: DriverVehicle = load("res://scenes/vehicle.tscn").instantiate()
	root.add_child(player)
	player.position = Vector3(0,DriverVehicle.ROOT_HEIGHT,0)
	await physics_frame
	Input.action_press("steer_right")
	await _ticks(20)
	assert(is_zero_approx(player.rotation.y))
	Input.action_press("accelerate")
	await _ticks(60)
	assert(player.speed_mps > 0.0 and player.rotation.y < -0.05)
	assert(player.distance_m > 0.5)
	Input.action_release("steer_right")
	Input.action_release("accelerate")
	Input.action_press("reverse")
	await _ticks(10)
	assert(player.speed_mps > 0.0, "Reverse must brake a moving vehicle before changing direction.")
	await _ticks(70)
	assert(player.speed_mps < -0.1)
	Input.action_press("accelerate")
	await _ticks(60)
	assert(absf(player.speed_mps)<0.01)
	Input.action_release("accelerate")
	Input.action_release("reverse")
	player.ground_height = func(p: Vector2): return p.y*0.07
	player.position = Vector3(0,DriverVehicle.ROOT_HEIGHT,0)
	player.rotation.y = 0.0
	await _ticks(35)
	assert(absf(player.get_node("Model").rotation.x) > 0.03)
	assert(absf(player.position.y-DriverVehicle.ROOT_HEIGHT)<0.01)
	assert(player.configure_vehicle("bus"))
	assert(player._wheelbase > 5.0)
	assert(player.configure_vehicle("dump_truck"))
	print("PASS: stationary steering, forward/reverse braking, conflicting pedals, slope and fleet handling")
	quit()

func _ticks(count: int) -> void:
	for i in count:
		await physics_frame
