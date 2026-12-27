extends SceneTree

# Vehicles are whole: lamps, indicators on the right side, crews, plates; rickshaws keep their pace;
# the day turns slowly; nothing stands on the ground between two carriageways.

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.hud._rent_button.pressed.emit()
	var traffic: TrafficAI = scene.traffic
	var stream: WorldStream = scene.stream
	for kind: String in TrafficAI.SIZES:
		var key: String = TrafficAI.VARIANTS[kind][0] if TrafficAI.VARIANTS.has(kind) else kind
		assert(TrafficAI.DRIVE.has(kind) and (kind == "rickshaw" or TrafficAI.LAMPS.has(key)))
		var body: TrafficAI.Body = traffic._borrow(key)
		if not kind in ["rickshaw","motorbike","cng"]:
			assert(body.rig.count() >= 4 and not body.lit.is_empty())
			var size: Vector3 = TrafficAI.GEOMETRY.get(key,TrafficAI.SIZES[kind])
			var seen := body.lit[0].mesh.get_aabb().size
			# Mirrors stand out at the sides; length must match the space traffic keeps for it.
			assert(absf(seen.z-size.z) < 0.35 and seen.x < size.x+0.8)
			var shell := body.lit[0]
			assert(shell.mesh.get_surface_count() > 0)
			var codes := {}
			for surface in shell.mesh.get_surface_count():
				assert(shell.get_active_material(surface) != null)
				var arrays := shell.mesh.surface_get_arrays(surface)
				if arrays[Mesh.ARRAY_TEX_UV2] != null:
					for uv: Vector2 in arrays[Mesh.ARRAY_TEX_UV2]:
						codes[roundi(uv.x)] = true
						if roundi(uv.x) in [5,6] and uv.y > 0.05 and uv.y < 0.86:
							# The indicator shares the lens; its place there says which side.
							codes[7 if uv.y < 0.47 else 8] = true
			if codes.has(14) and codes.has(15):
				# Lamps on the texture sheet carry their own indicators.
				codes.merge({5:true,6:true,7:true,8:true})
			# Bus livery shader encodes transparent panes in the authored
			# sheet (17/19/20), not the old separate glass material (3).
			assert(codes.has(3) or codes.has(17) or codes.has(19) or codes.has(20))
			assert(codes.has_all([5,6,7,8]))
		body.node.free()
	assert(TrafficAI.VARIANTS["city_bus"].size() == 13)
	for company: String in TrafficAI.VARIANTS["city_bus"]:
		assert(ResourceLoader.exists("res://assets/traffic/buses/%s.jpg" % company))
	# Rickshaws amble as before, everything else got quicker.
	assert(is_equal_approx(TrafficAI.DRIVE["rickshaw"][3],0.42) and is_equal_approx(TrafficAI.DRIVE["sedan"][3],1.28))
	var turns: Dictionary = {-1:0,1:0}
	var wrong: int = 0
	var blinking: int = 0
	for i in 3000:
		await physics_frame
		blinking = maxi(blinking,traffic._flashes.visible_instance_count)
		if i%6 != 0:
			continue
		for car: Dictionary in traffic.cars:
			var legs: Array = car["legs"]
			var leg := int(car["leg"])
			if car["kind"] == "rickshaw" or car.has("call") or leg+1 >= legs.size() or float(car["speed"]) < 1.0 or (car["kind"] == "city_bus" and float(car["halt"]) < 2.0):
				continue
			var bend := LanePath.heading(legs[leg]).angle_to(LanePath.heading(legs[leg+1]))
			var left := float(legs[leg]["edge"]["length"])-float(car["distance"])
			if absf(bend) > 0.7 and left < 10.0 and left > 2.0:
				turns[int(signf(bend))] += 1
				if int(car.get("blink",0)) != int(signf(bend)):
					wrong += 1
	print("turning samples ",turns," without the right indicator ",wrong," most flashes at once ",blinking)
	assert(turns[-1]+turns[1] > 60 and wrong*20 < turns[-1]+turns[1] and blinking > 0)
	# The player's own indicators light the right side only.
	var player: DriverVehicle = scene.player
	for id: String in ["cng","bus","dump_truck"]:
		player.configure_vehicle(id)
		player.indicate(1)
		var lit: bool = false
		for i in 40:
			await physics_frame
			lit = lit or player._flashers[0].visible or player._flashers[1].visible
			assert(not (player._flashers[0].visible and player._flashers[1].visible))
		assert(player.indicator == 1 and lit)
		player.indicate(0)
		assert(player.indicator == 0)
	assert(DayCycle.PART_SECONDS >= 480.0)
	# No building, invented or mapped, on a central island.
	var checked: int = 0
	for place in [0,6,14,20]:
		var spot: Vector2 = scene.dispatch.areas[place]["at"]
		stream.update_center(spot)
		for tile: Vector2i in stream._loaded:
			for road: RoadNetwork.Road in stream.network().roads(tile):
				if road.bridge or not road.major or road.flow == 0 or road.length < 8.0:
					continue
				var gap := stream.network().twin_gap(road,road.length*0.5)
				if gap > 3.0 and gap < RoadNetwork.MAX_ISLAND:
					checked += 1
					var middle := road.at(road.length*0.5,-float(road.flow)*(road.half+gap*0.5))
					assert(stream.is_open(middle,0.2) or stream.is_open(road.at(road.length*0.5,float(road.flow)*(road.half+gap*0.5)),0.2))
	print("island spots checked ",checked)
	assert(checked > 20)
	print("PASS: complete vehicles, indicators, steady rickshaws, slower day and clear islands")
	quit()
