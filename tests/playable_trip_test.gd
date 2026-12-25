extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	scene.region_path = "res://world/regions/dhaka_university"
	root.add_child(scene)
	await process_frame
	var player: DriverVehicle = scene.player
	assert(scene.hud._garage.visible)
	assert(scene.hud.inventory_button.visible)
	# Real GUI signal path, then drive using only input actions, including auto-boarding.
	scene.hud._rent_button.pressed.emit()
	assert(scene.shift.active and not scene.hud._garage.visible)
	assert(not player.input_locked)
	await process_frame
	assert(scene._rider.visible)
	var start: Vector3 = player.position
	if not await _drive(scene,scene.pickup,true):
		push_error("Could not reach/board first rider with drive inputs. "+str(player.position))
		quit(1)
		return
	assert(scene.passenger_onboard and not scene._rider.visible)
	assert(player.distance_m > 100.0)
	var fare: int = scene.shift.fares_bdt
	if not await _drive(scene,scene.dropoff,false):
		push_error("Could not deliver rider with drive inputs. "+str(player.position))
		quit(1)
		return
	assert(scene.shift.fares_bdt == fare+300)
	assert(not scene.passenger_onboard)
	scene.hud.inventory_button.pressed.emit()
	assert(scene.hud._garage.visible and scene.hud._early_button.visible)
	assert(scene.hud._rent_button.disabled)
	scene.hud._inspect_vehicle("bus")
	assert(player.vehicle_id == "cng" and scene.hud._inspect == "bus")
	var fee: int = scene._recovery_fee()
	assert(fee > 0)
	scene._end_early()
	assert(not scene.shift.active and scene.hud._garage.visible)
	assert(scene.shift.wallet_bdt == -500-fee)
	scene.hud._inspect_vehicle("bus")
	assert(player.vehicle_id == "bus")
	scene.hud._rent_button.pressed.emit()
	assert(scene.shift.active and player.vehicle_id == "bus")
	print("PASS: drove actual Nilkhet road ",start," to pickup/drop-off; earned fare, reopened inventory, returned and rented bus")
	quit()

func _drive(scene: Node3D, target: Vector3, onboard: bool) -> bool:
	var player: DriverVehicle = scene.player
	for i in 2000:
		await physics_frame
		if scene.passenger_onboard == onboard:
			_release()
			return true
		var distance: float = scene._distance_to(target)
		var dir := player.global_basis.inverse()*(_aim(scene,target)-player.global_position)
		var angle: float = atan2(dir.x,-dir.z)
		Input.action_release("steer_left")
		Input.action_release("steer_right")
		if absf(angle)>0.035 and distance>10.0:
			Input.action_press("steer_right" if angle>0 else "steer_left",clampf(absf(angle)*2.0,0.0,1.0))
		if distance < 13.5 or _car_ahead(scene):
			Input.action_release("accelerate")
			Input.action_press("brake")
		else:
			Input.action_release("brake")
			if player.speed_mps<8.0:
				Input.action_press("accelerate")
			else:
				Input.action_release("accelerate")
		if i%300 == 0:
			print("Trip distance: ",distance," speed: ",player.speed_mps)
	_release()
	return false

func _aim(scene: Node3D, target: Vector3) -> Vector3:
	# Look fifteen metres ahead and keep to the street there instead of cutting the bend.
	var player: DriverVehicle = scene.player
	var here := Vector2(player.position.x,player.position.z)
	var goal := Vector2(target.x,target.z)
	if here.distance_to(goal) < 24.0:
		return target
	var ahead := here+here.direction_to(goal)*15.0
	var best := ahead
	var nearest: float = 9.0
	for road: Dictionary in scene.stream.active_roads():
		var on := Geometry2D.get_closest_point_to_segment(ahead,road["a"],road["b"])
		if float(road["width"]) >= 5.0 and on.distance_to(ahead) < nearest:
			nearest = on.distance_to(ahead)
			best = on
	return Vector3(best.x,target.y,best.y)

func _car_ahead(scene: Node3D) -> bool:
	# Follow slower traffic like a driver would instead of pushing it along.
	var player: DriverVehicle = scene.player
	for car: Dictionary in scene.traffic.cars:
		var at: Vector2 = car["position"]
		var gap := player.global_basis.inverse()*(Vector3(at.x,player.position.y,at.y)-player.position)
		var clear: float = 2.8+TrafficAI.SIZES[car["kind"]].z*0.5
		var reach: float = clear+maxf(0.0,player.speed_mps-float(car["speed"]))*1.2
		if gap.z < 0.0 and -gap.z < reach and absf(gap.x) < TrafficAI.SIZES[car["kind"]].x*0.5+1.1:
			return true
	return false

func _release() -> void:
	for action in ["accelerate","reverse","brake","steer_left","steer_right"]:
		Input.action_release(action)
