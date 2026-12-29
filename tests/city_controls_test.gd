extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _tap(point: Vector2, touch: bool) -> void:
	for down in [true,false]:
		if touch:
			var finger := InputEventScreenTouch.new()
			finger.position = point
			finger.pressed = down
			root.push_input(finger,true)
		else:
			var click := InputEventMouseButton.new()
			click.position = point
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = down
			root.push_input(click,true)

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var hud: CanvasLayer = scene.hud
	hud._rent_button.pressed.emit()
	await process_frame
	await process_frame
	var map: CityOverview = hud._overview
	var mini: Control = hud._minimap
	print("stations ",map.stations.size()," new ",scene.stream.extra_stations.size())
	assert(map.stations.size() == 120 and scene.stream.extra_stations.size() == 12)
	for touch in [false,true]:
		_tap(mini.global_position+mini.size*0.5,touch)
		await process_frame
		await process_frame
		print("touch ",touch," open ",map.visible)
		assert(map.visible and scene.player.input_locked and map.map != null)
		assert(map.driver.distance_to(Vector2(scene.player.position.x,scene.player.position.z)) < 1.0)
		map._command("Me")
		var yard: Dictionary = scene.stream.extra_stations[0]
		_tap(map.global_position+map._pin(yard.center),false)
		await process_frame
		assert(not map.visible and scene._to_station and scene._station.center == yard.center)
		assert(not scene.player.input_locked)
		scene._toggle_station()
	var points: Array[Vector2] = []
	for tile in scene.stream._loaded.values():
		for node in tile.get_children():
			if node.get_meta("local_environment","") == "tea_stall":
				var here := Vector2(node.global_position.x,node.global_position.z)
				for other in points:
					assert(here.distance_to(other) >= 99.99)
				points.append(here)
	print("tea shops ",points.size())
	assert(points.size() > 1)
	for yard in scene.stream.extra_stations:
		scene.stream.update_center(yard.center)
		var found := false
		for station in scene.stream.gather("_stations"):
			if station.center.distance_to(yard.center) < 0.1:
				found = true
				break
		assert(found)
	print("PASS: minimap, selected charging route, spaced tea shops and new physical yards")
	quit()

