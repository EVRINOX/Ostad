extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	scene.region_path = "res://world/regions/dhaka_university"
	root.add_child(scene)
	var player: DriverVehicle = scene.get_node("Vehicle")
	assert(VehicleCatalog.VEHICLES.size() == 3)
	assert(not player.configure_vehicle("not_a_vehicle"))
	for profile in VehicleCatalog.VEHICLES:
		scene._select_vehicle(profile["id"])
		assert(player.vehicle_id == profile["id"])
		assert(player.max_speed_mps == profile["speed"])
		assert(player.get_node("Model").get_child_count() == 1)
		assert(player.get_node("CollisionShape3D").shape.size == profile["size"])
	scene._select_vehicle("dump_truck")
	scene._perform_action()
	assert(scene.shift.active and scene.shift.rent_bdt == 950)
	scene._select_vehicle("bus")
	assert(player.vehicle_id == "dump_truck")
	assert(scene.shift.complete_trip(1500))
	assert(scene.shift.settle())
	assert(scene.shift.wallet_bdt == 550)
	for id in ["laguna","pickup","electric_sedan"]:
		assert(VehicleCatalog.get_vehicle(id).is_empty())
		assert(not player.configure_vehicle(id))
	# The owner-supplied truck uses the cargo flow, and all passenger variants load.
	scene._select_vehicle("dump_truck")
	scene._perform_action()
	player.position = scene.pickup
	scene._perform_action()
	assert(scene.passenger_onboard and not scene._cargo.visible)
	player.position = scene.dropoff
	scene._perform_action()
	assert(not scene.passenger_onboard and scene.shift.fares_bdt == 400)
	for i in PassengerVisual.MODELS.size():
		scene._rider.choose(i)
		assert(scene._rider.get_child_count() == 1)
	# Legacy rental migration does not discard earnings or impose an unexpected debt.
	var old := ShiftLedger.new()
	assert(old.rent(900))
	assert(old.complete_trip(350))
	old.wallet_bdt = 75
	scene._restore_state({"version":1,"ledger":old.snapshot(),"vehicle":"laguna"})
	assert(not scene.shift.active and scene.shift.wallet_bdt == 425)
	assert(scene.shift.fares_bdt == 0)
	print("PASS: three licensed inventory models, profiles, rental prices, locked active shift")
	quit()
