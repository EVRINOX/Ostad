extends SceneTree

# Physically drives a CNG up, along and down real flyovers, then along the road underneath.

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	scene.traffic.set_physics_process(false)
	scene.traffic.limit = 0
	scene.traffic.cars.clear()
	scene.traffic.yard.reset()
	scene.traffic._render()
	scene.stream.crowd().process_mode = Node.PROCESS_MODE_DISABLED
	var stream: WorldStream = scene.stream
	var player: DriverVehicle = scene.player
	player.power_available = true
	player.input_locked = false
	player.bump_height = Callable()
	var climbed: int = 0
	var passed_under: int = 0
	var stuck: Array[String] = []
	for pair: Array in [[5,20],[20,21],[13,22],[18,20],[26,24],[7,25]]:
		var path: PackedVector2Array = scene.dispatch.router.between(scene.dispatch.areas[pair[0]]["node"],scene.dispatch.areas[pair[1]]["node"])
		# Find the stretch that uses a deck.
		var along: float = 0.0
		var first: int = -1
		var last: int = -1
		for i in path.size():
			if i%6 == 0:
				stream.update_center(path[i])
			if stream.surface_height(path[i])-stream.terrain.height_at(path[i]) > 3.0:
				var next := path[mini(i+1,path.size()-1)]
				var on_deck: bool = false
				for road: RoadNetwork.Road in stream.network().near(path[i]):
					if road.bridge and Geometry2D.get_closest_point_to_segment(path[i],road.a,road.b).distance_to(path[i]) < 0.2 and absf(road.dir.dot((next-path[i]).normalized())) > 0.95:
						on_deck = true
				if on_deck:
					first = i if first < 0 else first
					last = i
		if first < 0:
			continue
		var start := first
		while start > 0 and along < 160.0:
			along += path[start].distance_to(path[start-1])
			start -= 1
		var finish := mini(path.size()-1,last+4)
		var line := path.slice(start,finish+1)
		var direction := (line[1]-line[0]).normalized()
		stream.update_center(line[0])
		await physics_frame
		await physics_frame
		player.reset_drive()
		player.position = Vector3(line[0].x,stream.terrain.height_at(line[0])+0.16+DriverVehicle.ROOT_HEIGHT,line[0].y)
		player.rotation.y = atan2(-direction.x,-direction.y)
		var highest: float = 0.0
		var target: int = 1
		var still: float = 0.0
		var limit := int(CityRouter.length(line)/5.0*60.0)+900
		for frame in limit:
			var here := Vector2(player.position.x,player.position.z)
			while target < line.size()-1 and here.distance_to(line[target]) < 5.0:
				target += 1
			if target == line.size()-1 and here.distance_to(line[target]) < 7.0:
				break
			# Pure pursuit a few metres ahead on the line.
			var spot := line[target]
			var near := Geometry2D.get_closest_point_to_segment(here,line[target-1],line[target])
			spot = near.move_toward(line[target],6.0)
			var local := player.global_basis.inverse()*Vector3(spot.x-here.x,0,spot.y-here.y)
			for key in ["steer_left","steer_right","accelerate"]:
				Input.action_release(key)
			var angle := atan2(local.x,-local.z)
			if absf(angle) > 0.02:
				Input.action_press("steer_right" if angle > 0.0 else "steer_left",clampf(absf(angle)*2.5,0.0,1.0))
			if player.speed_mps < 9.0:
				Input.action_press("accelerate")
			if frame%12 == 0:
				stream.update_center(here,true)
			await physics_frame
			highest = maxf(highest,player.position.y-DriverVehicle.ROOT_HEIGHT-stream.terrain.height_at(here))
			still = still+1.0 if player.speed_mps < 0.6 else 0.0
			if still > 150.0:
				stuck.append("%s at %s lift %.1f" % [str(pair),here,player.position.y-DriverVehicle.ROOT_HEIGHT-stream.terrain.height_at(here)])
				break
		for key in ["steer_left","steer_right","accelerate"]:
			Input.action_release(key)
		var end_gap := Vector2(player.position.x,player.position.z).distance_to(line[-1])
		print(pair," deck height reached ",snappedf(highest,0.1)," over ",roundi(CityRouter.length(line))," m, end gap ",snappedf(end_gap,0.1))
		if end_gap >= 7.0:
			stuck.append("%s incomplete route: %.1f m remaining" % [str(pair),end_gap])
		if highest > 4.0:
			climbed += 1
		# Straight along a surface road that runs below a deck.
		for road: RoadNetwork.Road in stream.network().roads(Vector2i((line[line.size()/2]/250.0).floor())):
			if road.bridge or road.length < 14.0 or not stream.network().road_below(road.at(road.length*0.5,0.0),5.0,0.0) or passed_under >= 4:
				continue
			var above: bool = false
			for other: RoadNetwork.Road in stream.network().near(road.at(road.length*0.5,0.0)):
				above = above or (other.bridge and minf(other.lift.x,other.lift.y) > 4.0 and Geometry2D.get_closest_point_to_segment(road.at(road.length*0.5,0.0),other.a,other.b).distance_to(road.at(road.length*0.5,0.0)) < other.half-0.5)
			if not above:
				continue
			var from := road.at(1.0,0.0)
			player.reset_drive()
			player.position = Vector3(from.x,stream.terrain.height_at(from)+0.16+DriverVehicle.ROOT_HEIGHT,from.y)
			player.rotation.y = atan2(-road.dir.x,-road.dir.y)
			player.speed_mps = 6.0
			Input.action_press("accelerate")
			for i in int((road.length-3.0)/8.0*60.0):
				await physics_frame
			Input.action_release("accelerate")
			var end := Vector2(player.position.x,player.position.z)
			var lift := player.position.y-DriverVehicle.ROOT_HEIGHT-stream.terrain.height_at(end)
			if end.distance_to(from) > road.length*0.5 and lift < 1.0:
				passed_under += 1
			else:
				stuck.append("under deck at %s moved %.1f lift %.1f" % [from,end.distance_to(from),lift])
			break
	for line in stuck:
		print("STUCK ",line)
	print("climbed ",climbed," passed under ",passed_under)
	if stuck.is_empty() and climbed >= 3 and passed_under >= 1:
		print("PASS: flyovers can be climbed, crossed, descended and driven under")
		quit()
	else:
		push_error("Flyover driving failed")
		quit(1)
