extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node3D = load("res://scenes/map_preview.tscn").instantiate()
	root.add_child(scene)
	var stream: WorldStream = scene.stream
	assert(stream.terrain.available())
	assert(stream.terrain.height_at(Vector2.ZERO) > 0.0)
	scene._open_region("res://world/regions/chattogram")
	assert(stream.terrain.available())
	var min_h: float = INF
	var max_h: float = -INF
	for row: Array in stream.terrain.rows:
		for h: float in row:
			min_h = minf(min_h,h)
			max_h = maxf(max_h,h)
	assert(max_h-min_h > 20.0)
	assert(absf(scene.player.position.y-DriverVehicle.ROOT_HEIGHT-stream.surface_height(stream.spawn_xz)) < 0.01)
	scene._open_region("res://world/regions/padma_bridge")
	assert(stream.loaded_count() <= 9)
	assert(not stream.terrain.water_rows.is_empty())
	var found: bool = false
	for tile in stream._bridges:
		for road: Dictionary in stream._bridges[tile]:
			var mid: Vector2 = (road["a"]+road["b"])*0.5
			if float(road["offset"][0]) > 4.0 and float(road["offset"][1]) > 4.0:
				assert(stream.surface_height(mid)-stream.terrain.height_at(mid) > 4.0)
				assert(stream.can_drive_at(mid))
				found = true
	assert(found)
	var blocked_water: bool = false
	for z in stream.terrain.depth-1:
		for x in stream.terrain.width-1:
			var point: Vector2 = stream.terrain.origin+Vector2(x+0.5,z+0.5)*stream.terrain.step_m
			if stream.terrain.is_water(point) and not stream.can_drive_at(point):
				blocked_water = true
				break
		if blocked_water:
			break
	assert(blocked_water)
	scene.player.position.x = stream.spawn_xz.x
	scene.player.position.z = stream.spawn_xz.y
	await physics_frame
	await physics_frame
	assert(absf(scene.player.position.y-DriverVehicle.ROOT_HEIGHT-stream.surface_height(Vector2(scene.player.position.x,scene.player.position.z))) < 0.05)
	print("PASS: real terrain range, mapped bridge decks, region switching and vehicle height")
	quit()
