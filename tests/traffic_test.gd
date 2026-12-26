extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	scene.region_path = "res://world/regions/dhaka_university"
	root.add_child(scene)
	var traffic: TrafficAI = scene.traffic
	assert(traffic.cars.size() > 0 and traffic.cars.size() <= TrafficAI.MAX_CARS)
	for road: Dictionary in scene.stream.active_roads():
		if road["oneway"] in ["yes","1","true"]:
			var a: String = traffic._key(road["a"])
			var b: String = traffic._key(road["b"])
			assert(traffic.edges.has(a+">"+b))
	var first: Dictionary = traffic.cars[0]
	var start: Vector2 = first["position"]
	for i in 45:
		await physics_frame
	assert(Vector2(first["position"]).distance_to(start) > 0.1)
	assert(traffic._ahead_blocked(Vector2.ZERO,Vector2.RIGHT,Vector2(5,0)))
	assert(not traffic._ahead_blocked(Vector2.ZERO,Vector2.RIGHT,Vector2(-5,0)))
	traffic.set_low_graphics(true)
	assert(traffic.cars.size() <= 4)
	var shown: int = 0
	for i in TrafficAI.MAX_CARS:
		shown += 1 if traffic._visuals[i].visible else 0
	assert(shown == traffic.cars.size())
	for car: Dictionary in traffic.cars:
		var slot: int = car["slot"]
		assert(traffic._visuals[slot].visible and traffic._visuals[slot].get_child_count() == 1 and traffic._bodies[slot].model_key == car["model_key"])
	var kinds: Dictionary = {}
	for i in 400:
		kinds[traffic._pick_kind(12.0)] = true
	assert(kinds.size() == TrafficAI.MIX.size())
	var test: Dictionary = {"a":Vector2.ZERO,"b":Vector2(0,-10),"lane":1.0}
	assert(traffic._lane_position(test,5.0).x < 0.0)
	print("PASS: bounded left-hand traffic, one-way graph, movement, braking checks and pooled artist models")
	quit()
