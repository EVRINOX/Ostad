extends SceneTree

# Signals release one phase at a time for five or ten seconds, posts stand clear of the carriageway,
# and a busy junction keeps moving on its own.

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.hud._rent_button.pressed.emit()
	await process_frame
	scene.set_process(false)
	var traffic: TrafficAI = scene.traffic
	var stream: WorldStream = scene.stream
	var route: PackedVector2Array = scene.dispatch.router.between(scene.dispatch.areas[13]["node"],scene.dispatch.areas[6]["node"])
	var place: Vector2 = route[route.size()/3]
	stream.update_center(place)
	# Parked out of the way, so only the traffic itself is under test.
	var aside := place
	for i in 400:
		aside = place+Vector2.from_angle(i*0.7)*(6.0+i*0.1)
		if not stream.network().on_carriageway(aside,2.5):
			break
	scene.player.position = Vector3(aside.x,stream.terrain.height_at(aside)+1.0,aside.y)
	scene.player.set_physics_process(false)
	traffic.rebuild()
	traffic.cars.clear()
	var still: Dictionary = {}
	var stuck: Dictionary = {}
	var standing: int = 0
	var samples: int = 0
	var since: Dictionary = {}
	var greens: Dictionary = {}
	for frame in 110*60:
		await physics_frame
		for junction in traffic.junctions.all:
			if not junction.signalled:
				continue
			var key := junction.center
			var open: int = 0
			var phases: Dictionary = {}
			for edge in junction.entries:
				if traffic.junctions.light(junction,edge["id"]) == Junctions.GREEN:
					phases[junction.approach[edge["id"]]] = true
			open = phases.size()
			assert(open <= 1)
			var now: int = phases.keys()[0] if open == 1 else -1
			if now != since.get(key,[-2,0])[0]:
				var before: Array = since.get(key,[-2,0])
				if before[0] >= 0 and before.size() > 2:
					greens[key] = greens.get(key,[])+[[(frame-before[1])/60.0,junction.greens[before[0]]]]
				since[key] = [now,frame,true] if since.has(key) else [now,frame]
		if frame < 600 or frame%30 != 0:
			continue
		for car: Dictionary in traffic.cars:
			var id := int(car["uid"])
			samples += 1
			standing += int(float(car["speed"]) < 0.3)
			still[id] = float(still.get(id,0.0))+0.5 if float(car["speed"]) < 0.3 else 0.0
			if float(still[id]) > 75.0:
				stuck[id] = car["position"]
	var turns: int = 0
	for key: Vector2 in greens:
		for turn: Array in greens[key]:
			turns += 1
			# Never cut short; an empty cross street lets it run on.
			assert(turn[1] in [5.0,10.0] and turn[0] > float(turn[1])-0.2)
	print("signal turns ",turns," standing ",snappedf(100.0*standing/samples,0.1),"% stuck ",stuck)
	assert(turns >= 5 and standing*100 < samples*45 and stuck.size() <= 2)
	var controls := stream.controls
	assert(controls.standing.size() >= 3)
	for id: String in controls.standing:
		var post: Dictionary = controls.standing[id]
		assert(not controls._on_road(post["at"],0.1) and stream.is_open(post["at"],0.0))
		assert(Vector2(post["at"]).distance_to(post["line"]) < 18.0)
	print("PASS: five and ten second turns, clear posts and a junction that empties itself")
	quit()
