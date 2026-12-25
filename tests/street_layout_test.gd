extends SceneTree

# Every rental route must stay drivable, and everything solid must actually stop a vehicle.

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	var stream: WorldStream = scene.stream
	var player: DriverVehicle = scene.player
	player.set_physics_process(false)
	scene.traffic.set_physics_process(false)
	stream.crowd().process_mode = Node.PROCESS_MODE_DISABLED
	stream.crowd().limit = 0
	for slot in scene.traffic._colliders:
		slot.get_child(0).disabled = true
	var space := scene.get_world_3d().direct_space_state as PhysicsDirectSpaceState3D
	var box := BoxShape3D.new()
	box.size = Vector3(1.3,1.0,1.3)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.exclude = [player.get_rid()]
	var probes: int = 0
	var blocked: Array[String] = []
	var islands: int = 0
	var trees: int = 0
	var slowest: int = 0
	var names: Array = scene.dispatch.areas
	# A tour of the centre plus the big flyovers.
	var tour := [0,1,4,5,6,7,8,20,21,22,18,13,2,0]
	for index in tour.size()-1:
		for name in ["path"]:
			var path: PackedVector2Array = scene.dispatch.router.between(names[tour[index]]["node"],names[tour[index+1]]["node"])
			var since := INF
			var level: float = stream.terrain.height_at(path[0])
			for i in path.size()-1:
				var length := path[i].distance_to(path[i+1])
				var direction := (path[i+1]-path[i]).normalized()
				var along := 0.0
				while along < length:
					var point := path[i]+direction*along
					if since >= 60.0:
						since = 0.0
						var before := Time.get_ticks_msec()
						stream.update_center(point)
						slowest = maxi(slowest,Time.get_ticks_msec()-before)
						await physics_frame
						await physics_frame
						islands = maxi(islands,stream.active_islands().size())
						trees += stream._scenery._trunks.visible_instance_count
					# Centre of the mapped carriageway, just above any slope in the surface.
					var surface: float = stream.surface_near(point,level)
					if along > 0.0 and absf(surface-level) > 0.9:
						blocked.append("route %d %s jumps %.1f m at %s" % [index,name,surface-level,point])
					level = surface
					query.transform = Transform3D(Basis.IDENTITY,Vector3(point.x,surface+0.95,point.y))
					for hit in space.intersect_shape(query,4):
						blocked.append("route %d %s at %s: %s %s under %s" % [index,name,point,hit["collider"].name,hit["collider"].global_position,hit["collider"].get_parent().name])
					probes += 1
					along += 3.0
					since += 3.0
	for line in blocked.slice(0,40):
		print(line)
	print("probes ",probes," blocked ",blocked.size()," most island pieces ",islands," slowest full rebuild ms ",slowest)
	if not blocked.is_empty() or islands <= 50 or trees <= 1000:
		push_error("A mapped route is obstructed or street furniture is missing")
		quit(1)
		return

	# Drive a CNG at an island, then at a tree trunk.
	stream.update_center(Vector2(-118,9))
	await physics_frame
	player.set_physics_process(true)
	player.power_available = true
	var crossed := 0
	var tried := 0
	for island in stream.active_islands():
		if island["gap"] < 2.0 or tried >= 6:
			continue
		var a: Vector2 = island["a"]
		var b: Vector2 = island["b"]
		var across := (b-a).normalized().orthogonal()
		var middle := (a+b)*0.5
		var start := middle-across*(float(island["gap"])*0.5+2.6)
		if a.distance_to(b) < 2.0 or stream._network.blocked(middle,RoadNetwork.Road.new(),6.0,false,false) and not stream._network.on_carriageway(start,-1.0):
			continue
		tried += 1
		await _charge(player,stream,start,across,70)
		var here := Vector2(player.position.x,player.position.z)
		if (here-middle).dot(across) > 0.0:
			crossed += 1
			print("crossed island at ",middle," gap ",island["gap"])
	if tried <= 2 or crossed > 0:
		push_error("Vehicle drove through a central island (tried %d)" % tried)
		quit(1)
		return
	var trunk: Vector3 = stream._scenery._trunks.get_instance_transform(0).origin
	var clear := Vector2(trunk.x,trunk.z)
	await _charge(player,stream,clear-Vector2(3.4,0),Vector2.RIGHT,70)
	print("tree stop distance ",Vector2(player.position.x,player.position.z).distance_to(clear)," condition ",player.condition)
	if player.position.x >= clear.x:
		push_error("Vehicle drove through a tree")
		quit(1)
		return
	print("PASS: routes clear, islands and trees stop the vehicle")
	quit()

func _charge(player: DriverVehicle, stream: WorldStream, from: Vector2, direction: Vector2, frames: int) -> void:
	player.position = Vector3(from.x,stream.surface_height(from)+DriverVehicle.ROOT_HEIGHT,from.y)
	player.rotation.y = atan2(-direction.x,-direction.y)
	player.speed_mps = 6.0
	Input.action_press("accelerate")
	for i in frames:
		await physics_frame
	Input.action_release("accelerate")
	player.reset_drive()
