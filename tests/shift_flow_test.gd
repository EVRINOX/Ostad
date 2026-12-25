extends SceneTree

# An open rental day on the real Dhaka graph: many riders, bargaining, live routes, charging, garage.

var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error("FAILED: "+what)

func _put(scene: Node3D, spot: Vector2, forward := Vector2.RIGHT) -> void:
	scene.player.reset_drive()
	scene.player.position = scene._ground_point(spot)
	scene.player.rotation.y = atan2(-forward.x,-forward.y)

func _frames(count: int) -> void:
	for i in count:
		await process_frame

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var shift: ShiftLedger = scene.shift
	var dispatch: Dispatcher = scene.dispatch
	dispatch.seed_with(11)
	scene.traffic.set_physics_process(false)
	scene.hud._rent_button.pressed.emit()
	await _frames(5)
	_check(dispatch.riders.size() >= 3,"several riders wait at once")
	var places: Dictionary = {}
	for rider in dispatch.riders:
		places[rider.at] = true
		_check(rider.offer < rider.fair*0.95 and rider.limit > rider.offer,"first offer leaves room to bargain")
		_check(rider.distance > 700.0 and rider.distance < 5300.0,"trip length suits a short session")
	_check(places.size() == dispatch.riders.size(),"riders stand in different places")
	var before: Dispatcher.Rider = dispatch.selected()
	scene.hud.next_rider_requested.emit()
	_check(dispatch.selected() != before,"player can choose another rider")

	var trips: int = 0
	var driven: float = 0.0
	while not shift.can_settle() and trips < 9:
		var rider: Dispatcher.Rider = dispatch.selected()
		if rider == null:
			await _frames(120)
			continue
		await _frames(3)
		driven += CityRouter.length(scene._nav_path)
		_put(scene,rider.at,rider.facing)
		await _frames(5)
		_check(scene._talking == rider and scene.hud._bargain.visible,"stopping beside a rider opens the bargain")
		var offer: int = rider.offer
		scene.hud.fare_answered.emit(1)
		await _frames(2)
		if not scene.passenger_onboard and scene._talking == rider:
			_check(rider.offer >= offer,"a refused ask never lowers the offer")
			scene.hud.fare_answered.emit(0)
			await _frames(2)
		if not scene.passenger_onboard:
			continue
		_check(dispatch.trip.offer >= offer,"agreed fare is at least the first offer")
		var fare: int = dispatch.trip.offer
		var earned: int = shift.fares_bdt
		await _frames(3)
		_check(scene._nav_path.size() > 3,"route to the destination exists")
		driven += CityRouter.length(scene._nav_path)
		var home: int = trips
		_put(scene,dispatch.trip.drop)
		await _frames(60)
		_check(not scene.passenger_onboard and shift.fares_bdt == earned+fare,"agreed fare is paid at the destination")
		trips = home+1
	print("trips ",trips," route metres ",roundi(driven)," fares ",shift.fares_bdt)
	_check(trips >= 2 and trips <= 6 and driven < 22000.0,"rent takes a handful of trips")

	# Greedy bargaining ends with the rider leaving.
	await _frames(100)
	var hard: Dispatcher.Rider = dispatch.riders[0]
	var asked: int = 0
	for i in 5:
		if dispatch.ask(hard,hard.limit+200) < 0:
			asked = i+1
			break
	_check(asked == 3 and hard not in dispatch.riders,"three greedy asks lose the rider")

	# A flat battery crawls, and a charging station refills it for money.
	shift.record_distance(200000.0)
	await _frames(3)
	_check(scene.player.limp and scene.player.power_available,"flat battery limps")
	scene.hud.station_requested.emit()
	await _frames(3)
	_check(scene._to_station and scene._nav_path.size() > 1,"route leads to a charging station")
	_put(scene,scene._station["center"]+scene._station["facing"]*2.0)
	var wallet: int = shift.wallet_bdt
	for i in 240:
		await process_frame
	_check(shift.remaining_charge() > 0.2 and shift.wallet_bdt < wallet,"station charges the battery and bills for it")
	_check(not scene.player.limp,"full speed is back")
	_put(scene,scene._station["center"]+scene._station["facing"]*60.0)
	await _frames(5)
	_check(not scene._charging and not scene._to_station,"driving off unplugs")

	scene.hud.return_requested.emit()
	await _frames(4)
	_check(scene.hud._route_text.text.contains("garage") and scene._nav_path.size() > 1,"route leads home")
	_check(scene._recovery_fee() > 100,"abandoning the vehicle costs extra")
	_put(scene,Vector2(scene.garage.x,scene.garage.z))
	await _frames(3)
	var expected: int = shift.wallet_bdt+shift.fares_bdt-shift.rent_bdt
	if shift.can_settle():
		scene._perform_action()
		_check(not shift.active and shift.wallet_bdt == expected,"driving back settles without a fee")
	else:
		_check(false,"rent stays covered after charging")
	if failures == 0:
		print("PASS: several riders, bargaining, live routing, paid charging stations and garage return")
	quit(1 if failures else 0)
