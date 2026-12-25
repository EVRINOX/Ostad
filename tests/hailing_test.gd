extends SceneTree

# Turning wheels, people hailing and boarding, automatic lamps with a manual switch, street lamps.

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.hud._rent_button.pressed.emit()
	var player: DriverVehicle = scene.player
	# Every model rolls: right number of wheels, right direction, one turn per circumference.
	var wheels := {"cng":3,"bus":4,"dump_truck":6}
	for id: String in wheels:
		assert(player.configure_vehicle(id))
		assert(player._wheels.count() == wheels[id])
	player.configure_vehicle("cng")
	for kind: String in TrafficAI.MODELS:
		var body: Node3D = TrafficAI.MODELS[kind].instantiate()
		var rig := WheelRig.of(body)
		assert(rig.count() >= 3)
		rig.turn(0.1,0.2)
		assert(rig._front[0].rotation.x < 0.0 and is_equal_approx(rig._front[0].rotation.y,0.2) and rig._rear[0].rotation.y == 0.0)
		rig.set_near(false)
		assert(rig._static[0].visible and not rig._front[0].visible)
		body.free()
	# Lamps: on at dusk, the switch wins until the next change of light.
	scene.sky.set_mode(DayCycle.Part.NOON,DayCycle.SUMMER)
	assert(not player.lights_on and not player._headlamp.visible)
	scene.sky.set_mode(DayCycle.Part.NIGHT,DayCycle.SUMMER)
	assert(player.lights_on and player._headlamp.visible)
	Input.action_press("lights")
	await physics_frame
	await physics_frame
	Input.action_release("lights")
	scene.sky.apply()
	assert(not player.lights_on)
	for i in 3:
		await physics_frame
	print("lamps lit ",scene.traffic._glows.visible_instance_count," vehicles ",scene.traffic.cars.size())
	assert(scene.traffic._glows.visible_instance_count > 20)
	scene.sky.set_mode(DayCycle.Part.NOON,DayCycle.SUMMER)
	await physics_frame
	await physics_frame
	assert(not player.lights_on and scene.traffic._glows.visible_instance_count == 0)
	# Street lamps are plentiful, spaced and off the carriageway.
	var lamps: Array[Vector3] = scene.stream._scenery.lamp_spots
	print("street lamps ",lamps.size())
	assert(lamps.size() > 14)
	for i in lamps.size():
		assert(not scene.stream._network.on_carriageway(Vector2(lamps[i].x,lamps[i].z),0.0))
		for j in range(i+1,lamps.size()):
			assert(lamps[i].distance_to(lamps[j]) > StreetScenery.LAMP_GAP-1.0)
	# People wave; some rickshaw or auto stops and the person gets in.
	var crowd: PedestrianCrowd = scene.stream.crowd()
	var hailed: int = 0
	var boarding: int = 0
	var taken: int = 0
	var clash: int = 0
	var watched: Dictionary = {}
	for frame in 12000:
		await physics_frame
		for walker in crowd.walkers:
			if walker.live and walker.state == PedestrianCrowd.STROLL:
				walker.timer = minf(walker.timer,3.0)
			if walker.live and walker.state == PedestrianCrowd.HAILING:
				hailed += 1
			if walker.live and walker.state == PedestrianCrowd.BOARDING:
				if not watched.has(walker):
					boarding += 1
					watched[walker] = walker.ride
				if float(walker.ride.get("speed",0.0)) > 0.6:
					clash += 1
			elif watched.has(walker):
				if bool(watched[walker].get("fare",false)) and not walker.live:
					taken += 1
				watched.erase(walker)
	print("hailing frames ",hailed," boarding ",boarding," taken ",taken," moving while boarding ",clash," calls ",scene.calls.heard)
	if hailed > 300 and taken >= 2 and clash == 0 and scene.calls.heard >= 2:
		print("PASS: wheels turn, people hail and board, lamps switch themselves and by hand")
		quit()
	else:
		push_error("Hailing does not work")
		quit(1)
