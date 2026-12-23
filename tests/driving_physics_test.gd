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
	assert(player.configure_vehicle("cng"))
	player.ground_height = func(p: Vector2): return 4.0 if p.y < -0.6 else 0.0
	player.position = Vector3(0,DriverVehicle.ROOT_HEIGHT,0)
	Input.action_press("accelerate")
	await _ticks(90)
	assert(player.position.z >= -0.61 and absf(player.position.y-DriverVehicle.ROOT_HEIGHT)<0.05)
	Input.action_release("accelerate")
	player.reset_drive()
	player.ground_height = Callable()
	player.position = Vector3(0,DriverVehicle.ROOT_HEIGHT,0)
	var wall_root := Node3D.new()
	root.add_child(wall_root)
	Geometry.box(wall_root,Vector3(0,1,-4),Vector3(5,4,0.5),Geometry.material(Color.WHITE),true)
	Input.action_press("accelerate")
	await _ticks(140)
	Input.action_release("accelerate")
	assert(player.position.z > -3.0, "Vehicle penetrated the wall")
	assert(absf(player.speed_mps) < 0.1)
	assert(player.condition < 100.0, "Impact must lower vehicle condition")
	print("PASS: stationary steering, forward/reverse braking, conflicting pedals, slope, fleet handling, deck discontinuity and wall collision")
	quit()

func _ticks(count: int) -> void:
	for i in count:
		await physics_frame
