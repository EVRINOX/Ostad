class_name ChargingYard
extends Node3D

# Autos turn in from the road, charge in a bay for a while, back out and rejoin the traffic.
const POOL: int = 12
var traffic: TrafficAI
var cars: Array[Dictionary] = []
var _bodies: Array[Node3D] = []
var _rigs: Array[WheelRig] = []
var _solids: Array[AnimatableBody3D] = []
var _revision := -1
var _known: Dictionary = {}
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.seed = 4242
	for i in POOL:
		var body: Node3D = TrafficAI.MODELS["cng"].instantiate()
		add_child(body)
		body.hide()
		_bodies.append(body)
		_rigs.append(TrafficAI.finish_cng(body,false))
		var solid := AnimatableBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = TrafficAI.SIZES["cng"]
		shape.shape = box
		shape.disabled = true
		solid.add_child(shape)
		add_child(solid)
		_solids.append(solid)

func reset() -> void:
	cars.clear()
	_known.clear()
	_revision = -1

func _bay_free(station: Dictionary, bay: int) -> bool:
	for car in cars:
		if car["station"]["center"] == station["center"] and int(car["bay"]) == bay:
			return false
	return true

func _free_bay(station: Dictionary) -> int:
	# The first bay always stays open for the player.
	var options: Array[int] = []
	for i in range(1,station["bays"].size()):
		if _bay_free(station,i):
			options.append(i)
	return options[_rng.randi_range(0,options.size()-1)] if not options.is_empty() else -1

func _park(station: Dictionary, bay: int, wait: float) -> void:
	var facing: Vector2 = -station["facing"]
	cars.append({"kind":"cng","station":station,"bay":bay,"position":station["bays"][bay],"yaw":facing.angle(),"speed":0.0,"state":"charge","wait":wait,"path":[],"reverse":false})

func consider(car: Dictionary) -> void:
	# Called for moving traffic: an auto passing the gate may pull in.
	if car["kind"] != "cng" or cars.size() >= POOL or car.has("skip"):
		return
	for station: Dictionary in _known.values():
		var gate: Vector2 = station["gate"]
		var at: Vector2 = car["position"]
		if at.distance_to(gate) > 9.0:
			continue
		var forward := Vector2.from_angle(float(car["yaw"]))
		if forward.orthogonal().dot(-station["facing"]) < 0.5:
			continue
		var bay := _free_bay(station)
		if bay < 0 or _rng.randf() > 0.45:
			car["skip"] = true
			return
		var stop: Vector2 = station["bays"][bay]
		car["parked"] = true
		cars.append({"kind":"cng","station":station,"bay":bay,"position":at,"yaw":car["yaw"],"speed":car["speed"],"state":"enter","wait":0.0,
			"path":[gate+forward*2.0-station["facing"]*2.5,stop+station["facing"]*3.6,stop],"reverse":false})
		return

func tick(delta: float) -> void:
	if _revision != traffic.stream.station_revision:
		_discover()
		_revision = traffic.stream.station_revision
	var here := traffic._player_xz()
	var kept: Array[Dictionary] = []
	for car in cars:
		if car["station"]["center"].distance_to(here) > 260.0:
			continue
		if _step(car,delta):
			kept.append(car)
	cars = kept
	_render()

func _discover() -> void:
	var present: Dictionary = {}
	for station: Dictionary in traffic.stream.gather("_stations"):
		present[station["center"]] = station
		if not _known.has(station["center"]):
			for bay in range(1,station["bays"].size()):
				if cars.size() < POOL-2 and _rng.randf() < 0.6:
					_park(station,bay,_rng.randf_range(5.0,60.0))
	_known = present

func _step(car: Dictionary, delta: float) -> bool:
	var at: Vector2 = car["position"]
	match car["state"]:
		"charge":
			car["wait"] = float(car["wait"])-delta
			if float(car["wait"]) <= 0.0:
				var out: Vector2 = car["station"]["facing"]
				car["path"] = [at+out*4.2]
				car["reverse"] = true
				car["state"] = "back"
			return true
	var path: Array = car["path"]
	if path.is_empty():
		match car["state"]:
			"enter":
				car["state"] = "charge"
				car["speed"] = 0.0
				car["wait"] = _rng.randf_range(20.0,70.0)
			"back":
				var way := _way_out(car["station"])
				if way.is_empty():
					return at.distance_to(traffic._player_xz()) < 60.0
				car["merge"] = way
				car["path"] = [car["station"]["gate"]-car["station"]["facing"]*3.0,way["point"]]
				car["reverse"] = false
				car["state"] = "leave"
			"leave":
				var way: Dictionary = car["merge"]
				if traffic.edges.has(way["edge"]["id"]):
					var joined := traffic.make_car("cng",traffic.edges[way["edge"]["id"]],way["distance"],0)
					joined.merge({"position":at,"speed":1.5,"yaw":car["yaw"],"skip":true},true)
					traffic._plan(joined)
					traffic.cars.append(joined)
				return false
		return true
	var goal: Vector2 = path[0]
	var to := goal-at
	var heading := Vector2.from_angle(float(car["yaw"]))
	var wanted := (-to if car["reverse"] else to).normalized()
	if to.length() < 0.35:
		path.pop_front()
		return true
	var yaw := lerp_angle(float(car["yaw"]),wanted.angle(),minf(1.0,delta*2.6))
	var pace: float = (1.3 if car["reverse"] else 2.6)*clampf(1.2-absf(angle_difference(yaw,wanted.angle())),0.25,1.0)
	var step := at+to.normalized()*minf(pace*delta,to.length())
	if to.length() <= 1.0 and car.state == "enter":
		yaw = lerp_angle(yaw,(-car["station"]["facing"]).angle(),minf(1.0,delta*3.0))
	if _blocked(car,step,Vector2.from_angle(yaw)):
		car["speed"] = 0.0
		return true
	car["position"] = step
	car["rolled"] = float(car.get("rolled",0.0))+at.distance_to(step)*(-1.0 if car["reverse"] else 1.0)
	car["yaw"] = yaw
	car["speed"] = pace
	return heading != Vector2.ZERO

func _blocked(car: Dictionary, step: Vector2, forward: Vector2) -> bool:
	for other: Dictionary in cars+traffic.cars:
		if is_same(other,car) or step.distance_squared_to(other["position"]) > 90.0:
			continue
		var size := TrafficAI._dimensions(other)
		var way := traffic._heading(other)
		var box := TrafficAI._penetration(other.position-step,forward,TrafficAI.SIZES.cng,way,size)
		if box > -0.2 and box >= TrafficAI._penetration(other.position-car.position,traffic._heading(car),TrafficAI.SIZES.cng,way,size):
			return true
		var depth := traffic._crowding(step,forward,"cng",other)
		if depth > 0.0 and depth > traffic._crowding(car["position"],Vector2.from_angle(float(car["yaw"])),"cng",other)-0.0005:
			return true
	var player := traffic.player
	var body := player.body_size()
	var offset := step-traffic._player_xz()
	var ahead := Vector2(-player.global_basis.z.x,-player.global_basis.z.z).normalized()
	return TrafficAI._penetration(offset,forward,TrafficAI.SIZES.cng,ahead,body) > -0.34

func _way_out(station: Dictionary) -> Dictionary:
	var gate: Vector2 = station["gate"]
	var best: Dictionary = {}
	var score := INF
	for edge: Dictionary in traffic.edges.values():
		var a: Vector2 = edge["a"]
		var forward := (Vector2(edge["b"])-a).normalized()
		if forward.orthogonal().dot(-station["facing"]) < 0.5 or edge["bridge"]:
			continue
		var along := (gate-a).dot(forward)+7.0
		if along < 0.0 or along > float(edge["length"]):
			continue
		var side := traffic.lane_side(edge,0)
		var point := traffic._spot(edge,along,side)
		if point.distance_to(gate) < minf(score,16.0):
			score = point.distance_to(gate)
			best = {"edge":edge,"distance":along,"side":side,"point":point}
	return best

func _render() -> void:
	for i in POOL:
		var shape := _solids[i].get_child(0) as CollisionShape3D
		var used := i < cars.size()
		_bodies[i].visible = used
		if shape.disabled == used:
			shape.set_deferred("disabled",not used)
		if not used:
			continue
		var at: Vector2 = cars[i]["position"]
		var forward := Vector2.from_angle(float(cars[i]["yaw"]))
		var car := cars[i]
		if at != car.get("ground_point",Vector2.INF) or car["ground_revision"] != traffic.stream.road_revision:
			car["ground_point"] = at
			car["ground_revision"] = traffic.stream.road_revision
			car["floor_height"] = traffic.stream.surface_near(at)
		var ground: float = car["floor_height"]
		var pose := Transform3D(Basis.looking_at(Vector3(forward.x,0,forward.y)),Vector3(at.x,ground,at.y))
		_bodies[i].transform = pose
		_rigs[i].set_near(at.distance_squared_to(traffic._player_xz()) < TrafficAI.WHEEL_VIEW*TrafficAI.WHEEL_VIEW)
		_rigs[i].turn(float(cars[i].get("rolled",0.0)),0.0)
		_solids[i].transform = Transform3D(pose.basis,pose.origin+Vector3.UP*0.9)
