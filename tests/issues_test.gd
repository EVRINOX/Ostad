extends SceneTree

# Damage return (#7), map zoom (#5), audio buses (#3) and rain.

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.hud._rent_button.pressed.emit()
	scene.player.condition = 10.0
	for i in 3:
		await process_frame
	assert(scene.needs_repair() and scene._returning)
	scene._toggle_return()
	for i in 3:
		await process_frame
	assert(scene._returning)
	assert(scene.hud._overview.target_name == "GARAGE")
	var map: CityOverview = scene.hud._overview
	for i in 10:
		map.zoom_by(2.0)
	assert(map.zoom == CityOverview.MAX_ZOOM)
	for i in 10:
		map.zoom_by(0.5)
	assert(map.zoom == 1.0)
	assert(AudioServer.get_bus_index("Voice") >= 0 and AudioServer.get_bus_index("Vehicle") >= 0)
	scene.sky.set_weather(1)
	assert(scene.sky.raining and scene.sky._drops.emitting)
	scene.sky.set_weather(0)
	assert(not scene.sky.raining)
	scene._perform_action()
	assert(scene.player.condition == 100.0 and not scene.needs_repair())
	print("issues test passed")
	quit()
