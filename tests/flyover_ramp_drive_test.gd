extends SceneTree
# Focused real-data physical driving regression for the three V6 stall locations and the V7 elevated merge.

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var stream := WorldStream.new()
	root.add_child(stream)
	assert(stream.open_region("res://world/regions/dhaka_city"))
	var player: DriverVehicle = load("res://scenes/vehicle.tscn").instantiate()
	root.add_child(player)
	player.ground_height = func(xz: Vector2): return stream.surface_near(xz,player.position.y-DriverVehicle.ROOT_HEIGHT)
	player.drive_allowed = stream.can_drive_at
	player.power_available = true
	player.input_locked = false
	for point: Vector2 in [Vector2(996.8915,-2470.472),Vector2(3815.585,-746.9836),Vector2(3260.448,-1080.293),Vector2(1473.997,-1782.765),Vector2(1418.59,-1761.49)]:
		stream.update_center(point,false)
		await physics_frame
		await physics_frame
		var nearest: RoadNetwork.Road
		var best := INF
		for road: RoadNetwork.Road in stream.network().near(point):
			if not road.bridge:
				continue
			var d := Geometry2D.get_closest_point_to_segment(point,road.a,road.b).distance_to(point)
			if d < best:
				best = d
				nearest = road
		assert(nearest != null)
		var direction := nearest.dir*float(nearest.flow if nearest.flow != 0 else 1)
		player.reset_drive()
		player.position = Vector3(point.x,stream.terrain.height_at(point)+StreetMesher.DECK+RoadNetwork.level_at(nearest,point)+DriverVehicle.ROOT_HEIGHT,point.y)
		player.rotation.y = atan2(-direction.x,-direction.y)
		# A short actual drive follows the mapped direction through the old
		# collision, not a teleport or merely a shape intersection query.
		Input.action_press("accelerate")
		for i in 145:
			await physics_frame
		Input.action_release("accelerate")
		var here := Vector2(player.position.x,player.position.z)
		assert((here-point).dot(direction) > 5.0,"CNG failed to drive past former stall at %s" % point)
		print("Drove former stall ",point," -> ",here)
	print("PASS: physical CNG driving through five formerly blocked ramp approaches")
	quit()
