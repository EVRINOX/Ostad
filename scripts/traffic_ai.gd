class_name TrafficAI
extends Node3D

const MAX_CARS: int = 8
const SPAWN_MIN: float = 30.0
const SPAWN_MAX: float = 140.0
const DESPAWN_DISTANCE: float = 180.0
const COLORS: Array[Color] = [Color("#c9c5b9"),Color("#5b7072"),Color("#8e3831"),Color("#b6a16b"),Color("#36434d")]
var stream: WorldStream
var player: DriverVehicle
var limit: int = MAX_CARS
var cars: Array[Dictionary] = []
var edges: Dictionary = {}
var outgoing: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _body: MultiMesh
var _cabin: MultiMesh
var _wheels: MultiMesh
var _colliders: Array[AnimatableBody3D] = []
var _respawn: float = 0.0

func _ready() -> void:
	_rng.seed = 1842026
	var body := BoxMesh.new()
	body.size = Vector3(1.65,0.72,3.2)
	_body = _batch(body,MAX_CARS,Color.WHITE,true)
	var cabin := BoxMesh.new()
	cabin.size = Vector3(1.4,0.6,1.6)
	_cabin = _batch(cabin,MAX_CARS,Color("#36464c"),false)
	var wheel := CylinderMesh.new()
	wheel.top_radius = 0.31
	wheel.bottom_radius = 0.31
	wheel.height = 0.23
	wheel.radial_segments = 8
	wheel.rings = 1
	_wheels = _batch(wheel,MAX_CARS*4,Color("#252726"),false)
	for n in MAX_CARS:
		var collider := AnimatableBody3D.new()
		collider.collision_layer = 1
		collider.collision_mask = 0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.65,1.6,3.2)
		shape.shape = box
		shape.disabled = true
		collider.add_child(shape)
		add_child(collider)
		_colliders.append(collider)

func _batch(mesh: Mesh, count: int, color: Color, colored: bool) -> MultiMesh:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = colored
	multimesh.mesh = mesh
	multimesh.instance_count = count
	multimesh.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	var material := Geometry.material(color,0.75)
	material.vertex_color_use_as_albedo = colored
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return multimesh

func configure(world: WorldStream, driver: DriverVehicle) -> void:
	stream = world
	player = driver
	cars.clear()
	rebuild()

func _key(point: Vector2) -> String:
	return "%d:%d" % [roundi(point.x*10.0),roundi(point.y*10.0)]

func _add_edge(a: Vector2, b: Vector2, width: float, road_class: String) -> void:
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
		"length":length,"lane":clampf(width*0.22,0.6,1.6),"speed":speed}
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
			_add_edge(a,b,width,cls)
		if one_way not in ["yes","1","true"] and not (one_way == "unknown" and cls in ["motorway","motorway_link"]):
			_add_edge(b,a,width,cls)
	var retained: Array[Dictionary] = []
	for car in cars:
		if edges.has(car["edge"]["id"]):
			car["edge"] = edges[car["edge"]["id"]]
			retained.append(car)
	cars = retained
	_refill()
	_render()

func set_low_graphics(low: bool) -> void:
	limit = 4 if low else MAX_CARS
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
	var candidates: Array = edges.values()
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
			if point.distance_to(car["position"]) < 8.0:
				clear = false
		if clear:
			cars.append({"edge":edge,"distance":distance,"position":point,"speed":0.0,"color":_rng.randi_range(0,COLORS.size()-1)})

func _ahead_blocked(position_xz: Vector2, direction: Vector2, other: Vector2) -> bool:
	var delta: Vector2 = other-position_xz
	return delta.dot(direction) > 0.0 and delta.dot(direction) < 12.0 and absf(delta.dot(direction.orthogonal())) < 2.0

func _advance(car: Dictionary, delta: float) -> bool:
	var edge: Dictionary = car["edge"]
	var direction: Vector2 = (Vector2(edge["b"])-Vector2(edge["a"])).normalized()
	var position_xz: Vector2 = car["position"]
	var blocked: bool = _ahead_blocked(position_xz,direction,_player_xz())
	for other in cars:
		if not is_same(other,car) and _ahead_blocked(position_xz,direction,other["position"]):
			blocked = true
	var target: float = 0.0 if blocked else float(edge["speed"])
	car["speed"] = move_toward(float(car["speed"]),target,5.0*delta)
	var distance: float = float(car["distance"])+float(car["speed"])*delta
	# Carry progress across short mapped segments; do not jump gaps.
	for hop in 16:
		if distance < float(edge["length"]):
			break
		distance -= float(edge["length"])
		var choices: Array[String] = []
		for id: String in outgoing.get(edge["end"],[]):
			if edges[id]["end"] != edge["start"]:
				choices.append(id)
		if choices.is_empty():
			return false
		edge = edges[choices[_rng.randi_range(0,choices.size()-1)]]
	car["edge"] = edge
	car["distance"] = minf(distance,float(edge["length"]))
	car["position"] = _lane_position(edge,car["distance"])
	return Vector2(car["position"]).distance_to(_player_xz()) < DESPAWN_DISTANCE

func _physics_process(delta: float) -> void:
	if player == null or stream == null:
		return
	var retained: Array[Dictionary] = []
	for car in cars:
		if _advance(car,delta):
			retained.append(car)
	cars = retained
	_respawn += delta
	if _respawn >= 1.0:
		_respawn = 0.0
		_refill()
	_render()

func _render() -> void:
	if _body == null:
		return
	_body.visible_instance_count = cars.size()
	_cabin.visible_instance_count = cars.size()
	_wheels.visible_instance_count = cars.size()*4
	for i in MAX_CARS:
		var collision := _colliders[i].get_child(0) as CollisionShape3D
		if collision.disabled != (i >= cars.size()):
			collision.set_deferred("disabled",i >= cars.size())
		if i >= cars.size():
			continue
		var car: Dictionary = cars[i]
		var point: Vector2 = car["position"]
		var edge: Dictionary = car["edge"]
		var direction: Vector2 = (Vector2(edge["b"])-Vector2(edge["a"])).normalized()
		var basis := Basis.looking_at(Vector3(direction.x,0.0,direction.y))
		var position_3d := Vector3(point.x,stream.surface_height(point),point.y)
		_body.set_instance_transform(i,Transform3D(basis,position_3d+Vector3.UP*0.72))
		_body.set_instance_color(i,COLORS[int(car["color"])])
		_cabin.set_instance_transform(i,Transform3D(basis,position_3d+Vector3.UP*1.33))
		var j: int = 0
		for x in [-0.78,0.78]:
			for z in [-1.0,1.0]:
				var wheel_pos := position_3d+basis*Vector3(float(x),0.31,float(z))
				_wheels.set_instance_transform(4*i+j,Transform3D(basis*Basis(Vector3.BACK,PI/2),wheel_pos))
				j += 1
		_colliders[i].transform = Transform3D(basis,position_3d+Vector3.UP*0.8)
