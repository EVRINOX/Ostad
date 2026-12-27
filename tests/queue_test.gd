extends SceneTree

# Synthetic level road. Keep the blocker fixed and test actual wheel motion.
var traffic := TrafficAI.new()
var road: Dictionary
var follower: Dictionary
var blocker: Dictionary

func _initialize() -> void:
	call_deferred("_run")

func _reset(width: float, gap: float) -> void:
	traffic.cars.clear()
	traffic.edges.clear()
	traffic.outgoing.clear()
	traffic.incoming.clear()
	traffic.junctions.forget()
	traffic._tile_edges[Vector2i.ZERO] = []
	traffic._add_edge(Vector2i.ZERO,Vector2.ZERO,Vector2(160,0),width,"primary",false,true)
	road = traffic.edges.values()[0]
	follower = traffic.make_car("sedan",road,40.0,0)
	blocker = traffic.make_car("sedan",road,44.95+gap,0)
	traffic.cars.append(follower)
	traffic.cars.append(blocker)
	traffic._all = traffic.cars
	traffic._index_traffic()

func _drive(ticks: int) -> float:
	var lowest := 40.0
	for i in ticks:
		traffic._tick += 1
		var from: Vector2 = follower["position"]
		var kept := traffic._advance(follower,1.0/60.0)
		assert(kept and from.distance_to(follower["position"]) < 0.4)
		assert(traffic._overlap(follower["position"],traffic._heading(follower),follower["size"],blocker) <= 0.001)
		lowest = minf(lowest,follower["position"].x)
	return lowest

func _run() -> void:
	root.add_child(traffic)
	traffic.set_physics_process(false)
	traffic.player = load("res://scenes/vehicle.tscn").instantiate()
	root.add_child(traffic.player)
	traffic.player.position = Vector3(15,0,0)
	traffic.stream = WorldStream.new()
	root.add_child(traffic.stream)
	_reset(3.5,1.0)
	assert(_drive(300) == 40.0 and follower["lane"] == 0)
	_reset(7.0,0.5)
	var tail := traffic.make_car("sedan",road,34.7,0)
	traffic.cars.append(tail)
	traffic._index_traffic()
	assert(_drive(300) == 40.0)
	traffic.cars.pop_back()
	traffic._index_traffic()
	var low := _drive(780)
	print("queue ",low," to ",follower["position"]," lane ",follower["lane"])
	assert(low > 37.7 and low < 39.0 and follower["position"].x > 53.0)
	print("PASS: waits in lane, checks tail, backs and passes a stopped car")
	# A red light must hold even when the player keeps asking for space.
	_reset(7.0,0.5)
	traffic.edges.clear()
	traffic.outgoing.clear()
	traffic.incoming.clear()
	traffic._tile_edges[Vector2i.ZERO] = []
	for street: Array in [[Vector2.ZERO,Vector2(52,0)],[Vector2(52,0),Vector2(160,0)],[Vector2(52,-90),Vector2(52,0)],[Vector2(52,0),Vector2(52,90)],[Vector2(52,90),Vector2(52,0)],[Vector2(52,0),Vector2(52,-90)]]:
		traffic._add_edge(Vector2i.ZERO,street[0],street[1],7.0,"primary",false,street[0].y == street[1].y)
	traffic.junctions.forget()
	traffic.cars.clear()
	road = traffic.edges.values()[0]
	follower = traffic.make_car("sedan",road,40.0,0)
	blocker = traffic.make_car("sedan",road,45.45,0)
	traffic.cars.append(follower)
	traffic.cars.append(blocker)
	traffic._all = traffic.cars
	traffic._index_traffic()
	var junction := traffic.junctions.at(road["end"])
	junction.signalled = true
	junction.state = Junctions.GREEN
	junction.phase = 1-int(junction.approach[road["id"]])
	assert(traffic.junctions.light(junction,road["id"]) == Junctions.RED)
	traffic.player.rotation.y = -PI/2
	traffic.player.position = Vector3(30,0,-1.75)
	traffic._hear_horn()
	assert(follower.has("yield_at"))
	assert(_drive(240) == 40.0 and follower["position"].x == 40.0)
	traffic.junctions.forget()
	# The first attempt is blocked. Open a gap after the horn has sounded.
	_reset(7.0,0.5)
	follower = traffic.make_car("sedan",road,40.0,1)
	traffic.cars[0] = follower
	traffic._index_traffic()
	traffic.player.position.z = 1.75
	traffic._hear_horn()
	traffic._tick += 50
	traffic._give_way(follower)
	assert(follower["lane"] == 1 and follower.get("retry_yield",false))
	blocker["position"] = Vector2(80,-1.75)
	traffic._index_traffic()
	traffic._tick += 25
	var before := Vector2(follower["position"])
	traffic._give_way(follower)
	assert(follower["lane"] == 0 and Vector2(follower["position"]).distance_to(before) < 0.001)
	# A pedestrian or the player's nose behind a car vetoes reversing.
	_reset(7.0,0.5)
	traffic.player.position = Vector3(35,0,-1.75)
	assert(not traffic._rear_clear(follower,2.2))
	traffic.player.position.x = 20
	traffic.stream._city_mode = true
	var walker := traffic.stream.crowd().walkers[0]
	walker.live = true
	walker.at = Vector2(36,-1.75)
	assert(not traffic._rear_clear(follower,2.2))
	walker.live = false
	assert(traffic._rear_clear(follower,2.2))
	# An impact gives the driver time to brake before recovery.
	traffic._seat_cars()
	traffic._on_impact(4.0,traffic._colliders[follower["slot"]])
	assert(follower["impact_pause"] > 0.0)
	assert(_drive(55) == 40.0 and follower["position"].x == 40.0)
	assert(_drive(750) < 39.0 and follower["position"].x > 53.0)
	# Two noses meet at a right angle. One driver yields and the other
	# crosses before the yielding driver comes forward again.
	_reset(3.5,0.0)
	traffic._add_edge(Vector2i.ZERO,Vector2(43.45,-43.45),Vector2(43.45,120),3.5,"primary",false,true)
	blocker = traffic.make_car("sedan",traffic.edges.values()[1],40.0,0)
	traffic.cars[1] = blocker
	var reversed := {}
	for frame in 750:
		traffic._tick += 1
		traffic._index_traffic()
		for car in traffic.cars:
			var kept := traffic._advance(car,1.0/60.0)
			assert(kept)
			if car.has("back_left"):
				reversed[car["uid"]] = true
		assert(traffic._overlap(follower["position"],traffic._heading(follower),follower["size"],blocker) <= 0.001)
	print("crossing ",follower["position"]," ",blocker["position"]," backed ",reversed)
	assert(reversed.size() == 1 and follower["position"].x > 48.0 and blocker["position"].y > 6.0)
	var buses := 0
	var autos := 0
	for i in 5000:
		var kind := traffic._pick_kind(10.0,true)
		buses += int(kind in ["city_bus","bus"])
		autos += int(kind == "cng")
		assert(traffic._pick_kind(5.5) not in ["city_bus","bus"])
	print("wide road draws: buses ",buses," CNGs ",autos)
	assert(buses > autos*1.6 and autos > 150)
	print("PASS: red signal, horn retry, protected reversing, impact recovery and vehicle mix")
	# Each rental can stop a fast approach, including coasting between AI decisions.
	for id in ["cng","bus","dump_truck"]:
		_reset(3.5,1.0)
		traffic.cars.pop_back()
		traffic._all = traffic.cars
		traffic._index_traffic()
		assert(traffic.player.configure_vehicle(id))
		traffic.player.rotation.y = -PI*0.5
		traffic.player.position = Vector3(55,0,0)
		follower.speed = 12.0
		var stop: float = 55.0-(traffic.player.body_size().z+follower["size"].z)*0.5
		for i in 150:
			traffic._tick += 1
			traffic._clock += 1.0/60.0
			if i%3 == 0:
				traffic._advance(follower,1.0/60.0,3.0/60.0)
			else:
				traffic._coast(follower,1.0/60.0)
			assert(follower.position.x < stop-0.3)
		assert(follower.speed < 0.1)
	traffic._clock += 20.0
	traffic._warn(follower)
	assert(follower.dip > traffic._clock)
	var pulse: float = follower.dip
	traffic._clock += 0.5
	traffic._warn(follower)
	assert(follower.dip == pulse)
	traffic._suspension(follower,0.0,0.0)
	traffic._clock += 1.0/60.0
	var rise := traffic._suspension(follower,0.05,0.01)
	assert(rise.origin.y < 0.0)
	for i in 90:
		traffic._clock += 1.0/60.0
		rise = traffic._suspension(follower,0.0,0.0)
	assert(absf(rise.origin.y) < 0.001)
	print("PASS: protected all three rentals, dipped lamps on cooldown and suspension settled")
	quit()
