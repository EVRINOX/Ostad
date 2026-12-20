extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	var player: DriverVehicle = scene.get_node("Vehicle")
	assert(VehicleCatalog.VEHICLES.size() == 5)
	assert(not player.configure_vehicle("not_a_vehicle"))
	for profile in VehicleCatalog.VEHICLES:
		scene._select_vehicle(profile["id"])
		assert(player.vehicle_id == profile["id"])
		assert(player.max_speed_mps == profile["speed"])
		assert(player.get_node("Model").get_child_count() == 1)
		assert(player.get_node("CollisionShape3D").shape.size == profile["size"])
	scene._select_vehicle("laguna")
	scene._perform_action()
	assert(scene.shift.active and scene.shift.rent_bdt == 900)
	scene._select_vehicle("bus")
	assert(player.vehicle_id == "laguna")
	assert(scene.shift.complete_trip(1500))
	assert(scene.shift.settle())
	assert(scene.shift.wallet_bdt == 600)
	print("PASS: five loadable development inventory models, profiles, rental prices, locked active shift")
	quit()
