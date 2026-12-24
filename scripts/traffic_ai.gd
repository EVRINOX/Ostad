class_name TrafficAI
extends Node3D

const MAX_CARS: int = 22
const SPAWN_MIN: float = 30.0
const SPAWN_MAX: float = 140.0
const DESPAWN_DISTANCE: float = 180.0
const CNG_MODEL := preload("res://assets/vehicles/cng_traffic.glb")
const BUS_MODEL := preload("res://assets/vehicles/bus.glb")
const CNG_SIZE := Vector3(1.4,1.8,2.66)
const BUS_SIZE := Vector3(2.47,3.75,8.7)
var stream: WorldStream
var player: DriverVehicle
var limit: int = 8
var cars: Array[Dictionary] = []
var edges: Dictionary = {}
var outgoing: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _visuals: Array[Node3D] = []
var _colliders: Array[AnimatableBody3D] = []
var _respawn: float = 0.0

func _ready() -> void:
	_rng.seed = 1842026
	for n in MAX_CARS:
		var visual := Node3D.new()
		visual.add_child(CNG_MODEL.instantiate())
		visual.add_child(BUS_MODEL.instantiate())
		for part in visual.find_children("*","MeshInstance3D",true,false):
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual.hide()
		add_child(visual)
		_visuals.append(visual)
		var collider := AnimatableBody3D.new()
		collider.set_meta("traffic_slot",n)
		collider.collision_layer = 1
		collider.collision_mask = 0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = CNG_SIZE
		shape.shape = box
		shape.disabled = true
		collider.add_child(shape)
		add_child(collider)
		_colliders.append(collider)

func configure(world: WorldStream, driver: DriverVehicle) -> void:
	stream = world
	player = driver
	limit = MAX_CARS if stream._city_mode else 8
	if not player.impact.is_connected(_on_impact):
		player.impact.connect(_on_impact)
	cars.clear()
	rebuild()

func _key(point: Vector2) -> String:
	return "%d:%d" % [roundi(point.x*10.0),roundi(point.y*10.0)]

func _add_edge(a: Vector2, b: Vector2, width: float, road_class: String, bridge: bool = false) -> void:
	var length: float = a.distance_to(b)
	if length < 0.1:
		return
	var start: String = _key(a)
	var end: String = _key(b)
	var id: String = start+">"+end
	if edges.has(id):
		return
	var speed: float = 10.0 if road_class in ["motorway","trunk","primary"] else 6.0
	var edge: Dictionary = {"id":id,"a":a,"b":b,"start":start,"end":end,
		"length":length,"width":width,"lane":clampf(width*0.22,0.6,1.6),"speed":speed,"bridge":bridge}
	edges[id] = edge
	if not outgoing.has(start):
		outgoing[start] = []
	outgoing[start].append(id)

func rebuild() -> void:
	edges.clear()
	outgoing.clear()
	if stream == null:
		return
	for road: Dictionary in stream.active_roads():
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var one_way: String = road["oneway"]
		var cls: String = road["class"]
		var width: float = road["width"]
		if one_way != "-1":
			_add_edge(a,b,width,cls,road["bridge"])
		if one_way not in ["yes","1","true"] and not (one_way == "unknown" and cls in ["motorway","motorway_link"]):
			_add_edge(b,a,width,cls,road["bridge"])
	var retained: Array[Dictionary] = []
	for car in cars:
		if edges.has(car["edge"]["id"]):
			car["edge"] = edges[car["edge"]["id"]]
			retained.append(car)
	cars = retained
	_refill()
	_render()

func set_low_graphics(low: bool) -> void:
	limit = (10 if low else MAX_CARS) if stream != null and stream._city_mode else (4 if low else 8)
	while cars.size() > limit:
		cars.pop_back()
	_render()

func _lane_position(edge: Dictionary, distance: float) -> Vector2:
	var a: Vector2 = edge["a"]
	var b: Vector2 = edge["b"]
	var direction: Vector2 = (b-a).normalized()
	# Bangladesh drives on the left side.
	return a+direction*distance+direction.orthogonal()*float(edge["lane"])

func _player_xz() -> Vector2:
	return Vector2(player.position.x,player.position.z)

func _refill() -> void:
	if player == null or cars.size() >= limit:
		return
	var candidates: Array = []
	for edge in edges.values():
		if float(edge["width"]) >= 3.5 and Geometry2D.get_closest_point_to_segment(_player_xz(),edge["a"],edge["b"]).distance_to(_player_xz())<SPAWN_MAX:
			candidates.append(edge)
	if candidates.is_empty():
		return
	for attempt in 120:
		if cars.size() >= limit:
			break
		var edge: Dictionary = candidates[_rng.randi_range(0,candidates.size()-1)]
		var distance: float = float(edge["length"])*_rng.randf_range(0.15,0.85)
		var point: Vector2 = _lane_position(edge,distance)
		var gap: float = point.distance_to(_player_xz())
		if gap < SPAWN_MIN or gap > SPAWN_MAX or not stream.can_drive_at(point):
			continue
		var clear: bool = true
		for car in cars:
			if point.distance_to(car["position"]) < 10.0:
				clear = false
		if clear:
			cars.append({"edge":edge,"distance":distance,"position":point,"speed":0.0,"impact_pause":0.0,"bus": float(edge["width"]) >= 10.0 and float(edge["length"]) >= 16.0 and _rng.randf()<0.25})

func _ahead_blocked(position_xz: Vector2, direction: Vector2, other: Vector2) -> bool:
	var delta: Vector2 = other-position_xz
	return delta.dot(direction) > 0.0 and delta.dot(direction) < 12.0 and absf(delta.dot(direction.orthogonal())) < 2.0

func _outline(point: Vector2, forward: Vector2, length: float) -> Array[Vector2]:
	# Long vehicles must be avoided at the nose and tail, not only at their centre.
	if length < 4.0:
		return [point]
	return [point,point+forward*(length*0.5-0.8),point-forward*(length*0.5-0.8)]

func _crowding(point: Vector2, forward: Vector2, bus: bool, other: Dictionary) -> float:
	# How deep two bodies overlap, using a row of discs per vehicle. Zero or less means clear.
	var spots: Array = [-3.3,-1.1,1.1,3.3] if bus else [-0.6,0.6]
	var theirs: Array = [-3.3,-1.1,1.1,3.3] if other["bus"] else [-0.6,0.6]
	var reach: float = (1.3 if bus else 0.85)+(1.3 if other["bus"] else 0.85)
	var other_forward := _heading(other)
	var deepest: float = -INF
	for a: float in spots:
		for b: float in theirs:
			deepest = maxf(deepest,reach-(point+forward*a).distance_to(Vector2(other["position"])+other_forward*b))
	return deepest

func _would_hit(car: Dictionary, point: Vector2, forward: Vector2) -> bool:
	for other in cars:
		if is_same(other,car) or point.distance_squared_to(other["position"]) > 110.0:
			continue
		var depth := _crowding(point,forward,car["bus"],other)
		if depth > 0.0 and depth > _crowding(car["position"],_heading(car),car["bus"],other)-0.0005:
			return true
	return false

func vehicles() -> Array:
	# Everything on wheels, in the form the pedestrians need.
	var result: Array = []
	for car in cars:
		var size: Vector3 = BUS_SIZE if car["bus"] else CNG_SIZE
		result.append({"at":car["position"],"forward":_heading(car),"half":Vector2(size.x,size.z)*0.5,"speed":car["speed"]})
	if player != null:
		var forward := Vector2(-player.global_basis.z.x,-player.global_basis.z.z).normalized()
		var size: Vector3 = player.body_size()
		result.append({"at":_player_xz(),"forward":forward*(1.0 if player.speed_mps >= 0.0 else -1.0),"half":Vector2(size.x,size.z)*0.5,"speed":absf(player.speed_mps)})
	return result

func _heading(car: Dictionary) -> Vector2:
	return Vector2.from_angle(float(car["yaw"])) if car.has("yaw") else (Vector2(car["edge"]["b"])-Vector2(car["edge"]["a"])).normalized()

func _physics_people(delta: float) -> void:
	var crowd := stream.crowd()
	if crowd != null:
		crowd.tick(delta,_player_xz(),vehicles())

func _advance(car: Dictionary, delta: float) -> bool:
	var edge: Dictionary = car["edge"]
	var direction: Vector2 = (Vector2(edge["b"])-Vector2(edge["a"])).normalized()
	var position_xz: Vector2 = car["position"]
	var nose: Vector2 = position_xz+direction*(3.2 if car["bus"] else 0.0)
	var blocked: bool = false
	var player_forward := Vector2(-player.global_basis.z.x,-player.global_basis.z.z).normalized()
	for spot in _outline(_player_xz(),player_forward,player.body_size().z):
		blocked = blocked or _ahead_blocked(nose,direction,spot)
	for other in cars:
		if is_same(other,car) or position_xz.distance_squared_to(other["position"]) > 500.0:
			continue
		for spot in _outline(other["position"],_heading(other),BUS_SIZE.z if other["bus"] else CNG_SIZE.z):
			if _ahead_blocked(nose,direction,spot):
				# Two vehicles that see each other would wait for ever; the lower slot goes first.
				if _ahead_blocked(other["position"],_heading(other),position_xz) and cars.find(car) < cars.find(other) and position_xz.distance_to(other["position"]) > 4.5:
					continue
				blocked = true
	var crowd := stream.crowd()
	if crowd != null:
		for person in crowd.in_road:
			var to: Vector2 = person-nose
			var ahead := to.dot(direction)
			if ahead > 0.0 and ahead < 9.0 and absf(to.dot(direction.orthogonal())) < 2.1:
				blocked = true
	var target: float = 0.0 if blocked else float(edge["speed"])
	if stream.controls != null:
		target = stream.controls.limit_speed(position_xz,direction,target,6.5 if car["bus"] else 4.0)
	car["impact_pause"] = maxf(0.0,float(car.get("impact_pause",0.0))-delta)
	if car["impact_pause"]>0.0:
		target=0.0
	# Give crossing traffic room at junctions.
	var end: Vector2 = edge["b"]
	if position_xz.distance_to(end)<7.0:
		for other in cars:
			if is_same(other,car):
				continue
			var gap := Vector2(other["position"]).distance_to(end)
			if gap < 3.0:
				target = minf(target,2.0)
			# Crossing streams: whoever is nearer the junction takes it.
			if gap < 6.0 and gap < position_xz.distance_to(end) and absf(_heading(other).dot(direction)) < 0.7:
				target = 0.0
	car["speed"] = move_toward(float(car["speed"]),target,5.0*delta)
	var distance: float = float(car["distance"])+float(car["speed"])*delta
	# Carry progress across short mapped segments; do not jump gaps.
	for hop in 16:
		if distance < float(edge["length"]):
			break
		distance -= float(edge["length"])
		var choices: Array[String] = []
		for id: String in outgoing.get(edge["end"],[]):
			if edges[id]["end"] != edge["start"] and (not car["bus"] or float(edges[id]["width"]) >= 8.0):
				choices.append(id)
		if choices.is_empty():
			return false
		edge = edges[choices[_rng.randi_range(0,choices.size()-1)]]
	var along: Vector2 = Vector2(edge["b"])-Vector2(edge["a"])
	var yaw := lerp_angle(float(car.get("yaw",along.angle())),along.angle(),minf(1.0,delta*(2.5 if car["bus"] else 4.5)*maxf(0.3,float(car["speed"])/6.0)))
	var step := _lane_position(edge,minf(distance,float(edge["length"])))
	if float(car["speed"]) > 0.05 and _would_hit(car,step,Vector2.from_angle(yaw)):
		# Never drive into another body. A knot that does not clear is thinned out of the driver's sight.
		car["speed"] = 0.0
		car["jam"] = float(car.get("jam",0.0))+delta*4.0
		return float(car["jam"]) < 5.0 or position_xz.distance_to(_player_xz()) < 45.0
	car["jam"] = maxf(0.0,float(car.get("jam",0.0))-delta)
	car["edge"] = edge
	car["distance"] = minf(distance,float(edge["length"]))
	car["position"] = step
	car["yaw"] = yaw
	return Vector2(car["position"]).distance_to(_player_xz()) < DESPAWN_DISTANCE

func _physics_process(delta: float) -> void:
	if player == null or stream == null:
		return
	var retained: Array[Dictionary] = []
	for car in cars:
		if _advance(car,delta):
			retained.append(car)
	cars = retained
	_physics_people(delta)
	_respawn += delta
	if _respawn >= 1.0:
		_respawn = 0.0
		_refill()
	_render()

func _on_impact(severity: float, collider: Object) -> void:
	if severity<2.5 or not is_instance_valid(collider) or not collider.has_meta("traffic_slot"):
		return
	var slot := int(collider.get_meta("traffic_slot"))
	if slot>=0 and slot<cars.size():
		cars[slot]["impact_pause"]=2.0
		cars[slot]["speed"]=0.0

func _render() -> void:
	if _visuals.is_empty():
		return
	for i in MAX_CARS:
		var visual: Node3D = _visuals[i]
		var collision := _colliders[i].get_child(0) as CollisionShape3D
		visual.visible = i < cars.size()
		if collision.disabled != (i >= cars.size()):
			collision.set_deferred("disabled",i >= cars.size())
		if i >= cars.size():
			continue
		var car: Dictionary = cars[i]
		var point: Vector2 = car["position"]
		var direction: Vector2 = _heading(car)
		var basis := Basis.looking_at(Vector3(direction.x,0.0,direction.y))
		var position_3d := Vector3(point.x,stream.surface_height(point) if car["edge"].get("bridge",false) else stream.surface_near(point,stream.terrain.height_at(point)),point.y)
		var is_bus: bool = car["bus"]
		var size: Vector3 = BUS_SIZE if is_bus else CNG_SIZE
		visual.get_child(0).visible = not is_bus
		visual.get_child(1).visible = is_bus
		visual.transform = Transform3D(basis,position_3d)
		if collision.shape.size != size:
			collision.shape.set_deferred("size",size)
		_colliders[i].transform = Transform3D(basis,position_3d+Vector3.UP*size.y*0.5)
