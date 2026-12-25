extends SceneTree

# Traffic must move like vehicles: no jumps between lanes, no turning on the spot, wheels on the road.

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.hud._rent_button.pressed.emit()
	var traffic: TrafficAI = scene.traffic
	var stream: WorldStream = scene.stream
	var samples: int = 0
	var jumps: int = 0
	var spins: int = 0
	var turning: int = 0
	var off_road: int = 0
	var checked: int = 0
	var kinds: Dictionary = {}
	for place: int in [0,4,20]:
		var path: PackedVector2Array = scene.dispatch.router.between(scene.dispatch.areas[place]["node"],scene.dispatch.areas[(place+1)%8]["node"])
		var spot := path[path.size()/2]
		scene.player.reset_drive()
		scene.player.position = Vector3(spot.x,stream.terrain.height_at(spot)+1.0,spot.y)
		for i in 200:
			await physics_frame
		var last: Dictionary = {}
		for frame in 1300:
			await physics_frame
			var now: Dictionary = {}
			for car: Dictionary in traffic.cars:
				var at: Vector2 = car["position"]
				var yaw: float = car["yaw"]
				now[car["uid"]] = [at,yaw]
				kinds[car["kind"]] = true
				if last.has(car["uid"]):
					samples += 1
					var moved: float = at.distance_to(last[car["uid"]][0])*60.0
					var rate := absf(angle_difference(last[car["uid"]][1],yaw))*60.0
					if moved > float(car["speed"])*1.4+0.5:
						jumps += 1
					# Turning needs forward motion: never tighter than the kind's own radius.
					if rate > moved/(float(TrafficAI.DRIVE[car["kind"]][1])*0.8)+0.02:
						spins += 1
					turning += 1 if rate > 0.25 else 0
				if frame%10 == 0:
					checked += 1
					var forward := Vector2.from_angle(yaw)
					var size: Vector3 = TrafficAI.SIZES[car["kind"]]
					for corner: Vector2 in [Vector2(0.38,0.45),Vector2(0.38,-0.45),Vector2(-0.38,0.45),Vector2(-0.38,-0.45)]:
						if not stream._network.on_carriageway(at+forward*size.z*corner.x+forward.orthogonal()*size.x*corner.y,0.4):
							off_road += 1
							break
			last = now
	print("samples ",samples," jumps ",jumps," spins ",spins," turning ",turning," off road ",off_road," of ",checked," kinds ",kinds.size())
	# Every part of the day and both seasons apply cleanly and survive a save.
	var sky: DayCycle = scene.sky
	var labels: Dictionary = {}
	for season in 2:
		for part in 4:
			sky.set_mode(part,season)
			labels[sky.label()] = true
	var saved := sky.save()
	sky.set_mode(-1,DayCycle.SUMMER)
	assert(sky.running)
	sky.restore(saved)
	assert(labels.size() == 8 and sky.part == DayCycle.Part.NIGHT and sky.season == DayCycle.WINTER and is_equal_approx(sky.dark,1.0))
	if samples > 80000 and jumps == 0 and spins == 0 and turning > 1500 and off_road < checked/100 and kinds.has("rickshaw") and kinds.has("motorbike"):
		print("PASS: traffic steers through junctions; four parts of the day and two seasons")
		quit()
	else:
		push_error("Traffic does not move like vehicles")
		quit(1)
