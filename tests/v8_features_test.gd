extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var traffic := TrafficAI.new()
	var alley := {"width":5.0,"one_way":false,"busy":false,"road_class":"residential","lane_count":2,"bridge":false}
	var broad := {"width":11.0,"one_way":false,"busy":true,"road_class":"primary","lane_count":2,"bridge":false}
	assert(not traffic._class_allowed(alley,"city_bus",2.63))
	assert(not traffic._class_allowed(alley,"truck",2.47))
	assert(traffic._class_allowed(broad,"city_bus",2.63))
	var car := {"size":Vector3(2.44,3.3,11.1),"position":Vector2.ZERO,"yaw":0.0}
	# A negative requested clearance must not permit new body penetration.
	assert(traffic._closing(car,Vector2(0,0.4),Vector2.RIGHT,Vector2(0,2.65),Vector2.RIGHT,Vector3(2.44,3.3,11.1),-3.0))
	traffic.free()
	var ledger := ShiftLedger.new()
	assert(ledger.rent())
	var wallet := ledger.wallet_bdt
	assert(ledger.repair_vehicle(75.0) == 75 and ledger.wallet_bdt == wallet-75)
	assert(ledger.repair_vehicle(100.0) == 0)
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var stream: WorldStream = scene.stream
	assert(not stream.station_driveways.is_empty())
	var inspected := 0
	var potholes := 0
	var zebra := 0
	# Check city stations, mapped campuses and representative road tiles.
	for area: int in [0,6,9,13,20]:
		stream.update_center(scene.dispatch.areas[area].at)
		for pit: Dictionary in stream.gather("_potholes"):
			assert(stream.pothole_at(pit.at) < -0.025)
			assert(pit.depth <= 0.075 and pit.radius <= 0.63)
			potholes += 1
		for path: Dictionary in stream.walkways():
			if path.crossing:
				assert(not path.road.bridge)
				zebra += 1
		for station: Dictionary in stream.station_driveways:
			if station.gate.distance_to(scene.dispatch.areas[area].at) > 250.0:
				continue
			var test_mesher := StreetMesher.new(stream.network(),stream.terrain,Vector2.ZERO)
			test_mesher.driveways.append(station)
			assert(test_mesher.driveway_at(station.gate))
			assert(not test_mesher.driveway_at(station.gate+station.facing*12.0))
			inspected += 1
	assert(inspected > 0 and potholes > 0 and zebra > 0)
	print("PASS: size-aware bus admission, no negative overlap allowance, repair billing, ",inspected," station gates, ",potholes," potholes, ",zebra," zebra segments")
	# Named anchors must survive streamed geometry and sign generation; no invented map IDs.
	for anchor: Array in [
		["w296799763",Vector2(370,-633)],["w223071218",Vector2(435,-180)],
		["w296798802",Vector2(500,-595)],["w1036301057",Vector2(815,820)],
		["w1239676644",Vector2(3496.48,-4454.1)],["w1238985984",Vector2(3620,-3940)],
		["w263802748",Vector2(-850.8,-2221.4)],["w464663187",Vector2(-2855.0,-7861.8)],
		["w380529177",Vector2(-756.7,-245.6)],["w345028439",Vector2(-712.4,-279.2)]]:
		stream.update_center(anchor[1])
		var found := false
		for poi: Dictionary in stream.gather("_pois"):
			if poi.id == anchor[0] and poi.get("important",false):
				for polygon: PackedVector2Array in stream.gather("_footprints"):
					if Geometry2D.is_point_in_polygon(poi.p,polygon):
						found = true
						break
		if not found:
			push_error("Missing streamed institutional geometry: "+anchor[0])
			quit(1)
			return
	var workshop: Dictionary = scene.dispatch.stations[0]
	stream.update_center(workshop.center)
	if not scene.shift.active:
		assert(scene.shift.rent())
	scene.player.condition = 75.0
	scene.player.speed_mps = 0.0
	scene.player.position = Vector3(workshop.center.x,stream.surface_height(workshop.center)+DriverVehicle.ROOT_HEIGHT,workshop.center.y)
	assert(not scene._repair_station(workshop.center).is_empty())
	var balance: int = scene.shift.wallet_bdt
	scene._perform_action()
	assert(scene.player.condition == 100.0 and scene.shift.wallet_bdt == balance-75)
	print("PASS: ten landmark anchors with geometry and repair action in mapped station")
	quit()
