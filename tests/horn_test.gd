extends SceneTree

# The horn answers at once and holds; drivers ahead make room; the indicators obey their buttons.

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for id: String in VehicleAudio.HORNS:
		var note: AudioStreamWAV = VehicleAudio.HORNS[id]
		assert(note.format == AudioStreamWAV.FORMAT_16_BITS)
		var loudest: int = 0
		for i in note.mix_rate/50:
			loudest = maxi(loudest,absi(note.data.decode_s16(i*2)))
		# Well under way within a fiftieth of a second: no silent lead-in.
		assert(loudest > 6000)
		assert(VehicleAudio.HORN_LOOPS[id][1] < note.data.size()/2)
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var player: DriverVehicle = scene.player
	player.power_available = true
	player.input_locked = false
	scene.set_process(false)
	# The press itself starts the horn, before any physics step has run.
	var key := InputEventKey.new()
	key.physical_keycode = KEY_H
	key.pressed = true
	root.push_input(key)
	assert(player.honking())
	key = key.duplicate()
	key.pressed = false
	root.push_input(key)
	assert(not player.honking())
	await _indicators(player)
	var moved: Array[float] = []
	var eased: int = 0
	var tried: int = 0
	var traffic: TrafficAI = scene.traffic
	var stream: WorldStream = scene.stream
	stream.crowd().process_mode = Node.PROCESS_MODE_DISABLED
	for place: int in [0,2,4,6,9,13]:
		var route: PackedVector2Array = scene.dispatch.router.between(scene.dispatch.areas[place]["node"],scene.dispatch.areas[(place+1)%8]["node"])
		var spot := route[route.size()/3]
		stream.update_center(spot)
		await physics_frame
		traffic.rebuild()
		for kind: String in ["sedan","cng"]:
			var best: Dictionary = {}
			for edge: Dictionary in traffic.edges.values():
				if edge["one_way"] and traffic.lanes(edge) >= 2 and float(edge["length"]) > 45.0 and not edge["bridge"] and (best.is_empty() or Vector2(edge["a"]).distance_to(spot) < Vector2(best["a"]).distance_to(spot)):
					best = edge
			if best.is_empty():
				continue
			var shifts: Array[float] = []
			for honk: bool in [false,true]:
				traffic.cars.clear()
				var car := traffic.make_car(kind,best,16.0,1)
				car["temper"] = 1.0
				traffic.cars.append(car)
				var way := (Vector2(best["b"])-Vector2(best["a"])).normalized()
				var start: float = car["side"]
				var gap: float = 0.0
				if honk:
					Input.action_press("horn")
				for i in 210:
					traffic._respawn = 0.0
					# The player sits on its tail.
					var behind: Vector2 = Vector2(car["position"])-way*8.0
					player.position = Vector3(behind.x,player.position.y,behind.y)
					player.rotation.y = atan2(-way.x,-way.y)
					player.speed_mps = 0.0
					await physics_frame
					if traffic.cars.is_empty() or not is_same(car["edge"],best):
						break
					gap = maxf(gap,(Vector2(car["position"])-Vector2(best["a"])).dot(way.orthogonal())-start)
				Input.action_release("horn")
				await physics_frame
				shifts.append(gap)
			tried += 1
			moved.append(shifts[1]-shifts[0])
			eased += int(shifts[1] > shifts[0]+0.6)
	print("sideways after the horn ",moved)
	assert(tried >= 6 and eased*4 >= tried*3)
	print("PASS: instant held horn, traffic giving way and indicator buttons")
	quit()

func _indicators(player: DriverVehicle) -> void:
	for side: int in [-1,1]:
		var action := "indicate_left" if side < 0 else "indicate_right"
		Input.action_press(action)
		await physics_frame
		await physics_frame
		Input.action_release(action)
		assert(player.indicator == side)
		for i in 200:
			await physics_frame
		# Steering a little does not cancel it, pressing again does.
		assert(player.indicator == side)
		Input.action_press(action)
		await physics_frame
		await physics_frame
		Input.action_release(action)
		assert(player.indicator == 0)
	# It cancels by itself once the turn is made.
	player.indicate(1)
	player._turned = 1.2
	await physics_frame
	await physics_frame
	assert(player.indicator == 0)
