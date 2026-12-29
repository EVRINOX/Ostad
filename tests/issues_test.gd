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
		map._command("+")
	assert(map.zoom == 12.0)
	for i in 10:
		map._command("−")
	assert(map.zoom == 1.0)
	assert(AudioServer.get_bus_index("Voice") >= 0 and AudioServer.get_bus_index("Vehicle") >= 0)
	scene.sky.set_weather(1)
	assert(scene.sky.raining and scene.sky._drops.emitting)
	scene.sky.set_weather(0)
	assert(not scene.sky.raining)
	scene._perform_action()
	assert(scene.player.condition == 100.0 and not scene.needs_repair())
	# Several passengers on the bus (#11): capacity, separate drop-offs, save and restore.
	var d: Dispatcher = scene.dispatch
	var here := Vector2(scene.player.position.x,scene.player.position.z)
	d.seed_with(3)
	d.set_vehicle("bus")
	d.refresh(here,Vector2(0,-1))
	var first: Dispatcher.Rider = d.riders[0]
	d.accept(first)
	d.board_group(first,3)
	assert(d.aboard() == 3)
	assert(d.restore(d.snapshot()) and d.aboard() == 3)
	for left in [2,1,0]:
		d.finish()
		assert(d.aboard() == left)
	# Company routes (#12): riders and AI buses stay on them.
	d.clear()
	assert(d.lines.cells.size() == 3)
	for cells: Dictionary in d.lines.cells:
		assert(cells.size() > 100)
	scene._set_service(1)
	d.line = 1
	d.refresh(here,Vector2(0,-1))
	assert(not d.riders.is_empty())
	for rider in d.riders:
		assert(d.lines.near(1,rider.at) and rider.to_name in BusLines.LINES[1]["stops"])
	for i in 900:
		await physics_frame
	for car: Dictionary in scene.traffic.cars:
		if car.has("company"):
			assert(d.lines.near(int(car["company"]),car["position"]))
	# Police (#10): walls are ignored, a vehicle hit is fined once stopped, fleeing doubles it.
	var police: Police = scene.police
	police.cancel()
	var wall := Node.new()
	police.report(wall)
	assert(not police.chasing)
	wall.set_meta("traffic_slot",0)
	var money: int = scene.shift.wallet_bdt
	police.tick(0.1,Vector3.ZERO,0.0)
	police.report(wall)
	assert(police.chasing)
	police.tick(0.1,Vector3.ZERO,0.0)
	assert(not police.chasing and scene.shift.wallet_bdt == money-Police.VEHICLE_FINE)
	police.report(wall)
	police.tick(0.1,Vector3(500,0,0),10.0)
	assert(scene.shift.wallet_bdt == money-Police.VEHICLE_FINE*3)
	wall.free()
	# Every listed place has a Bangla name and is announced on arrival.
	for place: Dictionary in d.places:
		assert(not String(place["bn"]).is_empty())
	scene._announce_place(d.places[-1]["at"])
	assert(scene._here_name == d.places[-1]["name"])
	# Every rentable vehicle loads; box-built ones have four turning wheels.
	for profile in VehicleCatalog.VEHICLES:
		assert(scene.player.configure_vehicle(profile["id"]))
		if profile.has("build"):
			assert(scene.player._wheels.count() == 4)
		d.set_vehicle(profile["id"])
		assert(Dispatcher.VEHICLE_RATE.has(profile["id"]))
	print("issues test passed")
	quit()
