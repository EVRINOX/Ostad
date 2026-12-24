extends SceneTree

# Garage return, recovery fee, trip length and flat-battery behaviour on the real Dhaka map.

var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error("FAILED: "+what)

func _put(scene: Node3D, spot: Vector3) -> void:
	scene.player.reset_drive()
	scene.player.position = spot
	scene._last_odometer = scene.player.distance_m

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var shift: ShiftLedger = scene.shift
	scene.hud._rent_button.pressed.emit()
	var day: float = 0.0
	for trip in 3:
		var route: Dictionary = scene._routes[scene._route_index]
		var gap: float = Vector2(route["pickup"].x-route["dropoff"].x,route["pickup"].z-route["dropoff"].z).length()
		_check(gap > 300.0,"trip has a real distance")
		for leg in ["approach","path"]:
			for i in route[leg].size()-1:
				day += route[leg][i].distance_to(route[leg][i+1])
		_put(scene,scene.pickup)
		for i in 60:
			await process_frame
			if scene.passenger_onboard:
				break
		_check(scene.passenger_onboard,"rider boards when the vehicle stops at the pickup")
		if trip == 2:
			scene.hud.return_requested.emit()
			_check(scene._returning,"garage return can be queued with a passenger aboard")
		_put(scene,scene.dropoff)
		var paid: int = shift.fares_bdt
		for i in 60:
			await process_frame
			if not scene.passenger_onboard:
				break
		_check(shift.fares_bdt == paid+300,"fare paid")
		_check(scene._distance_to(scene.pickup) > scene.STOP_RADIUS+20.0,"next rider waits further on")
		for i in 90:
			await process_frame
		_check(not scene.passenger_onboard,"nobody boards while parked at the drop-off")
	print("three trips including approaches: %d m" % roundi(day))
	_check(day < 7000.0,"rent can be earned in a short session")
	_check(shift.can_settle() and scene._returning,"rent covered and heading home")
	_check(scene.hud._route_text.text.contains("garage"),"HUD guides to the garage")
	_check(scene._nav_path.size() > 3,"green route leads back")
	var fee: int = scene._recovery_fee()
	_check(fee > 150,"abandoning the vehicle far away costs extra")
	_put(scene,scene.garage)
	_check(scene._recovery_fee() == 0,"no recovery fee at the garage")
	scene._perform_action()
	_check(not shift.active and shift.wallet_bdt == 100,"driving back settles without a fee")

	# Flat battery.
	scene.hud._rent_button.pressed.emit()
	scene._set_route(3)
	_put(scene,Vector3(scene.pickup.x,scene.pickup.y,scene.pickup.z)+Vector3(0,0,0))
	var away: Vector2 = scene._routes[3]["path"][6]
	_put(scene,Vector3(away.x,scene.stream.surface_height(away)+0.87,away.y))
	shift.record_distance(200000.0)
	await process_frame
	await process_frame
	_check(scene.player.limp and scene.player.power_available,"empty battery limps instead of stopping dead")
	_check(scene.hud.action_button.text.begins_with("CALL CHARGER"),"charger offered when stopped")
	var wallet: int = shift.wallet_bdt
	scene._perform_action()
	await process_frame
	_check(absf(shift.remaining_charge()-0.25) < 0.01 and shift.wallet_bdt == wallet-150,"charger adds range for money")
	_check(not scene.player.limp,"full speed is back")
	if failures == 0:
		print("PASS: short day, separate stops, queued garage return, recovery fee and roadside charging")
	quit(1 if failures else 0)
