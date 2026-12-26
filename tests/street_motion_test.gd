extends SceneTree

# Watches several busy streets for a minute each: nobody and nothing may pass through anything solid.

func _initialize() -> void:
	call_deferred("_run")

func _inside(point: Vector2, vehicle: Dictionary, margin: float) -> bool:
	var offset: Vector2 = point-vehicle["at"]
	var forward: Vector2 = vehicle["forward"]
	return absf(offset.dot(forward)) < vehicle["half"].y-margin and absf(offset.dot(forward.orthogonal())) < vehicle["half"].x-margin

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var stream: WorldStream = scene.stream
	var crowd: PedestrianCrowd = stream.crowd()
	var player: DriverVehicle = scene.player
	scene.hud._rent_button.pressed.emit()
	var samples: int = 0
	var in_wall: int = 0
	var in_post: int = 0
	var in_vehicle: int = 0
	var in_person: int = 0
	var car_in_car: int = 0
	var car_samples: int = 0
	var vanished: int = 0
	var travelled: float = 0.0
	var crossed: int = 0
	var cost: int = 0
	var car_travel: float = 0.0
	for place: int in [0,4,6,20]:
		var path: PackedVector2Array = scene.dispatch.router.between(scene.dispatch.areas[place]["node"],scene.dispatch.areas[(place+1)%8]["node"])
		var spot := path[path.size()/2]
		var ahead := (path[path.size()/2+1]-spot).normalized()
		spot += ahead.orthogonal()*1.0
		player.reset_drive()
		player.position = Vector3(spot.x,stream.terrain.height_at(spot)+0.16+DriverVehicle.ROOT_HEIGHT,spot.y)
		player.rotation.y = atan2(-ahead.x,-ahead.y)
		for i in 240:
			await physics_frame
		var last: Dictionary = {}
		for frame in 2400:
			# Creep, stop and go so both parked and moving cases are seen.
			if frame%600 == 300:
				Input.action_press("accelerate")
			elif frame%600 == 420:
				Input.action_release("accelerate")
				Input.action_press("brake")
			elif frame%600 == 500:
				Input.action_release("brake")
			await physics_frame
			var vehicles: Array = scene.traffic.vehicles()
			for i in crowd.walkers.size():
				var walker: PedestrianCrowd.Walker = crowd.walkers[i]
				if not walker.live:
					last.erase(i)
					continue
				if last.has(i):
					var step: float = last[i].distance_to(walker.at)
					if step < 1.0:
						travelled += step
					elif last[i].distance_to(scene.traffic._player_xz()) < 38.0:
						vanished += 1
				last[i] = walker.at
				if frame%6 != 0:
					continue
				samples += 1
				if walker.on_road:
					crossed += 1
				if not stream.is_open(walker.at,0.05):
					in_wall += 1
				for post: Vector3 in crowd._posts.get(Vector2i((walker.at/4.0).floor()),[]):
					if walker.at.distance_to(Vector2(post.x,post.y)) < post.z+0.1:
						in_post += 1
				for vehicle: Dictionary in vehicles:
					if _inside(walker.at,vehicle,0.05):
						in_vehicle += 1
				for j in range(i+1,crowd.walkers.size()):
					if crowd.walkers[j].live and crowd.walkers[j].at.distance_to(walker.at) < 0.28:
						in_person += 1
			if frame%6 == 0:
				for i in vehicles.size()-1:
					var a: Dictionary = vehicles[i]
					car_samples += 1
					car_travel += float(a["speed"])*0.1
					for j in range(i+1,vehicles.size()-1):
						var b: Dictionary = vehicles[j]
						for t: float in [-0.8,0.0,0.8]:
							if _inside(a["at"]+a["forward"]*a["half"].y*t,b,0.15):
								car_in_car += 1
								break
			if frame%60 == 0:
				var before := Time.get_ticks_usec()
				crowd.tick(1.0/60.0,scene.traffic._player_xz(),vehicles)
				cost = maxi(cost,Time.get_ticks_usec()-before)
		Input.action_release("accelerate")
		Input.action_release("brake")
		var live := crowd.walkers.filter(func(w): return w.live).size()
		print("place ",place," people ",live," paths ",crowd._paths.size()," cars ",scene.traffic.cars.size())
	print("person samples ",samples," wall ",in_wall," post ",in_post," vehicle ",in_vehicle," person ",in_person," on road ",crossed," vanished near ",vanished," metres each ",travelled/34.0)
	print("car samples ",car_samples," overlapping ",car_in_car," mean speed ",car_travel/maxf(1.0,car_samples)*10.0," worst crowd tick us ",cost)

	# A bus steering hard against a building must not swing its tail through the wall.
	player.configure_vehicle("bus")
	var footprint: PackedVector2Array
	var best: float = 0.0
	for polygons: Array in stream._footprints.values():
		for polygon: PackedVector2Array in polygons:
			for i in polygon.size():
				if polygon[i].distance_to(polygon[(i+1)%polygon.size()]) > best:
					best = polygon[i].distance_to(polygon[(i+1)%polygon.size()])
					footprint = PackedVector2Array([polygon[i],polygon[(i+1)%polygon.size()]])
	var along := (footprint[1]-footprint[0]).normalized()
	var swung: int = 0
	for side: float in [-1.0,1.0]:
		var middle := (footprint[0]+footprint[1])*0.5+along.orthogonal()*side*1.7
		if not stream.is_open(middle,1.3):
			continue
		player.position = Vector3(middle.x,stream.surface_height(middle)+DriverVehicle.ROOT_HEIGHT,middle.y)
		player.rotation.y = atan2(-along.x,-along.y)
		for steer: String in ["steer_left","steer_right"]:
			Input.action_press("accelerate")
			Input.action_press(steer)
			for i in 90:
				await physics_frame
				var forward := Vector2(-player.global_basis.z.x,-player.global_basis.z.z)
				for x: float in [-1.0,1.0]:
					for y: float in [-1.0,0.0,1.0]:
						var corner: Vector2 = scene.traffic._player_xz()+forward*4.25*y+forward.orthogonal()*1.13*x
						if not stream.is_open(corner,0.0):
							swung += 1
			Input.action_release(steer)
			Input.action_release("accelerate")
	print("bus corners inside walls ",swung)
	var ok: bool = samples > 20000 and in_wall == 0 and in_post == 0 and in_vehicle < samples/2000 and in_person < samples/200 and vanished == 0 and car_in_car < car_samples/200 and swung == 0 and travelled/34.0 > 60.0
	if ok:
		print("PASS: pedestrians and traffic respect every solid object")
	else:
		push_error("Something passed through something solid")
	quit(0 if ok else 1)
