class_name TrafficAI
extends Node3D

const MAX_CARS: int = 36
const LOW_CARS: int = 16
const SPAWN_MIN: float = 30.0
const SPAWN_MAX: float = 140.0
const DESPAWN_DISTANCE: float = 180.0
const SIZES := {
	"cng":Vector3(1.4,1.8,2.66),"sedan":Vector3(1.8,1.48,4.45),"hatchback":Vector3(1.8,1.55,3.95),"suv":Vector3(2.05,2.04,4.75),"pickup":Vector3(2.0,1.71,5.2),
	"city_bus":Vector3(2.1,2.8,9.4),"bus":Vector3(2.47,3.75,8.7),"truck":Vector3(2.7,3.31,7.33),"ambulance":Vector3(2.1,2.27,5.9)}
const MODELS := {
	"cng":preload("res://assets/vehicles/cng_traffic.glb"),"sedan":preload("res://assets/traffic/sedan.glb"),"hatchback":preload("res://assets/traffic/hatchback.glb"),
	"suv":preload("res://assets/traffic/suv.glb"),"pickup":preload("res://assets/traffic/pickup.glb"),"city_bus":preload("res://assets/traffic/city_bus.glb"),
	"bus":preload("res://assets/vehicles/bus.glb"),"truck":preload("res://assets/traffic/truck.glb"),"ambulance":preload("res://assets/traffic/ambulance.glb")}
# Share of traffic and the narrowest road each kind uses.
const MIX: Array = [["cng",30,3.4],["sedan",24,4.6],["hatchback",12,4.6],["suv",6,4.9],["pickup",7,4.9],["city_bus",13,6.0],["bus",3,8.5],["truck",4,6.0],["ambulance",1,4.9]]
const MAX_TRUCKS: int = 3
const CAR_PAINT: Array[Color] = [Color("#e8e8e4"),Color("#dfe1e0"),Color("#c3c6c6"),Color("#8d9292"),Color("#33373a"),Color("#26292c"),Color("#7c1f24"),Color("#2f4058"),Color("#d9d2bf"),Color("#5b6459")]
const BUS_PAINT: Array[Color] = [Color("#a5463c"),Color("#3f6d8f"),Color("#4d7a4a"),Color("#c39a3f"),Color("#c9c4b4"),Color("#7a5a86")]
const BOARDS := preload("res://assets/textures/bus_boards.jpg")
var stream: WorldStream
var player: DriverVehicle
var limit: int = 8
var cars: Array[Dictionary] = []
var edges: Dictionary = {}
var outgoing: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _visuals: Array[Node3D] = []
# Slot -> kind -> model, created the first time a slot needs that kind.
var _bodies: Array[Dictionary] = []
var _paints: Dictionary = {}
var yard: ChargingYard
var _colliders: Array[AnimatableBody3D] = []
var _respawn: float = 0.0

func _ready() -> void:
	_rng.seed = 1842026
	for n in MAX_CARS:
		var visual := Node3D.new()
		_bodies.append({})
		visual.hide()
		add_child(visual)
		_visuals.append(visual)
		var collider := AnimatableBody3D.new()
		collider.set_meta("traffic_slot",n)
		collider.collision_layer = 1
		collider.collision_mask = 0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = SIZES["cng"]
		shape.shape = box
		shape.disabled = true
		collider.add_child(shape)
		add_child(collider)
		_colliders.append(collider)
	yard = ChargingYard.new()
	yard.traffic = self
	add_child(yard)

func configure(world: WorldStream, driver: DriverVehicle) -> void:
	stream = world
	player = driver
	limit = MAX_CARS if stream._city_mode else 8
	if not player.impact.is_connected(_on_impact):
		player.impact.connect(_on_impact)
	cars.clear()
	yard.reset()
	rebuild()

func _key(point: Vector2) -> String:
	return "%d:%d" % [roundi(point.x*10.0),roundi(point.y*10.0)]

func _add_edge(a: Vector2, b: Vector2, width: float, road_class: String, bridge: bool = false, one_way: bool = false) -> void:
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
		"length":length,"width":width,"lane":clampf(width*0.22,0.6,1.6),"speed":speed,"bridge":bridge,"one_way":one_way,"busy":road_class in ["trunk","primary","secondary","tertiary"],"bumps":[]}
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
			_add_edge(a,b,width,cls,road["bridge"],one_way in ["yes","1","true"])
		if one_way not in ["yes","1","true"] and not (one_way == "unknown" and cls in ["motorway","motorway_link"]):
			_add_edge(b,a,width,cls,road["bridge"],one_way == "-1")
	for bump: Dictionary in stream.gather("_bumps"):
		for edge: Dictionary in edges.values():
			var along: float = (bump["at"]-edge["a"]).dot((Vector2(edge["b"])-Vector2(edge["a"])).normalized())
			if along > 0.0 and along < float(edge["length"]) and Geometry2D.get_closest_point_to_segment(bump["at"],edge["a"],edge["b"]).distance_to(bump["at"]) < 0.4:
				edge["bumps"].append(along)
	var retained: Array[Dictionary] = []
	for car in cars:
		if edges.has(car["edge"]["id"]):
			car["edge"] = edges[car["edge"]["id"]]
			retained.append(car)
	cars = retained
	_refill()
	_render()

func set_low_graphics(low: bool) -> void:
	limit = (LOW_CARS if low else MAX_CARS) if stream != null and stream._city_mode else (4 if low else 8)
	while cars.size() > limit:
		cars.pop_back()
	_render()

func lanes(edge: Dictionary) -> int:
	var usable: float = float(edge["width"])*(1.0 if edge["one_way"] else 0.5)
	return maxi(1,floori((usable+0.4)/3.05))

func lane_side(edge: Dictionary, lane: int) -> float:
	# Distance left of the centre line for a lane counted from the kerb.
	var usable: float = float(edge["width"])*(1.0 if edge["one_way"] else 0.5)
	var each := usable/lanes(edge)
	return float(edge["width"])*0.5-each*(clampi(lane,0,lanes(edge)-1)+0.5)

func _spot(edge: Dictionary, distance: float, side: float) -> Vector2:
	var a: Vector2 = edge["a"]
	var direction: Vector2 = (Vector2(edge["b"])-a).normalized()
	return a+direction*distance+direction.orthogonal()*side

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
	var main_roads: Array = []
	for edge in edges.values():
		if float(edge["width"]) >= 3.5 and Geometry2D.get_closest_point_to_segment(_player_xz(),edge["a"],edge["b"]).distance_to(_player_xz())<SPAWN_MAX:
			candidates.append(edge)
			if edge["busy"]:
				main_roads.append(edge)
	if candidates.is_empty():
		return
	for attempt in 120:
		if cars.size() >= limit:
			break
		# Most vehicles keep to the main roads.
		var pool: Array = main_roads if not main_roads.is_empty() and _rng.randf() < 0.8 else candidates
		var edge: Dictionary = pool[_rng.randi_range(0,pool.size()-1)]
		var distance: float = float(edge["length"])*_rng.randf_range(0.15,0.85)
		var kind := _pick_kind(float(edge["width"]))
		var lane := _rng.randi_range(0,lanes(edge)-1)
		if kind in ["city_bus","bus","truck","cng"] and _rng.randf() < 0.7:
			lane = 0
		var side := lane_side(edge,lane)
		var point: Vector2 = _spot(edge,distance,side)
		var gap: float = point.distance_to(_player_xz())
		if gap < SPAWN_MIN or gap > SPAWN_MAX or not stream.can_drive_at(point):
			continue
		var clear: bool = true
		for car in cars:
			if point.distance_to(car["position"]) < 10.0:
				clear = false
		if clear:
			cars.append({"edge":edge,"distance":distance,"position":point,"speed":0.0,"impact_pause":0.0,"kind":kind,"lane":lane,"side":side,
				"paint":_rng.randi_range(0,59),"temper":_rng.randf_range(0.82,1.15),"halt":_rng.randf_range(12.0,45.0),"yaw":(Vector2(edge["b"])-Vector2(edge["a"])).angle()})

func _pick_kind(width: float) -> String:
	var total: int = 0
	for entry: Array in MIX:
		if width >= float(entry[2]):
			total += int(entry[1])
	var pick := _rng.randi_range(0,maxi(0,total-1))
	for entry: Array in MIX:
		if width < float(entry[2]):
			continue
		pick -= int(entry[1])
		if pick < 0:
			if entry[0] == "truck" and cars.filter(func(car): return car["kind"] == "truck").size() >= MAX_TRUCKS:
				return "sedan"
			return entry[0]
	return "cng"

func _ahead_blocked(position_xz: Vector2, direction: Vector2, other: Vector2) -> bool:
	var delta: Vector2 = other-position_xz
	return delta.dot(direction) > 0.0 and delta.dot(direction) < 12.0 and absf(delta.dot(direction.orthogonal())) < 2.0

func _outline(point: Vector2, forward: Vector2, length: float) -> Array[Vector2]:
	# Long vehicles must be avoided at the nose and tail, not only at their centre.
	if length < 4.0:
		return [point]
	return [point,point+forward*(length*0.5-0.8),point-forward*(length*0.5-0.8)]

func _crowding(point: Vector2, forward: Vector2, kind: String, other: Dictionary) -> float:
	# How deep two bodies overlap, using a row of discs per vehicle. Zero or less means clear.
	var mine: Vector3 = SIZES[kind]
	var its: Vector3 = SIZES[other["kind"]]
	var reach: float = mine.x*0.5+its.x*0.5+0.16
	var other_forward := _heading(other)
	var deepest: float = -INF
	for a in _discs(mine):
		for b in _discs(its):
			deepest = maxf(deepest,reach-(point+forward*a).distance_to(Vector2(other["position"])+other_forward*b))
	return deepest

static func _discs(size: Vector3) -> PackedFloat32Array:
	var reach := maxf(0.0,size.z*0.5-size.x*0.5)
	var count := maxi(2,ceili(reach*2.0/(size.x*0.95))+1)
	var result := PackedFloat32Array()
	for i in count:
		result.append(lerpf(-reach,reach,float(i)/(count-1)))
	return result

func _would_hit(car: Dictionary, point: Vector2, forward: Vector2) -> bool:
	for other in cars+yard.cars:
		if is_same(other,car) or point.distance_squared_to(other["position"]) > 110.0:
			continue
		var depth := _crowding(point,forward,car["kind"],other)
		if depth > 0.0 and depth > _crowding(car["position"],_heading(car),car["kind"],other)-0.0005:
			return true
	return false

func vehicles() -> Array:
	# Everything on wheels, in the form the pedestrians need.
	var result: Array = []
	for car in cars+yard.cars:
		var size: Vector3 = SIZES[car["kind"]]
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
	var size: Vector3 = SIZES[car["kind"]]
	var nose: Vector2 = position_xz+direction*maxf(0.0,size.z*0.5-1.4)
	var blocked: bool = false
	var player_forward := Vector2(-player.global_basis.z.x,-player.global_basis.z.z).normalized()
	for spot in _outline(_player_xz(),player_forward,player.body_size().z):
		blocked = blocked or _ahead_blocked(nose,direction,spot)
	for other in cars:
		if is_same(other,car) or position_xz.distance_squared_to(other["position"]) > 500.0:
			continue
		for spot in _outline(other["position"],_heading(other),SIZES[other["kind"]].z):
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
	var target: float = 0.0 if blocked else float(edge["speed"])*float(car["temper"])*(0.8 if size.z > 7.0 else 1.0)
	if stream.controls != null:
		target = stream.controls.limit_speed(position_xz,direction,target,size.z*0.5+2.7)
	car["impact_pause"] = maxf(0.0,float(car.get("impact_pause",0.0))-delta)
	if car["impact_pause"]>0.0:
		target=0.0
	for along: float in edge["bumps"]:
		var ahead := along-float(car["distance"])
		if ahead > -1.0 and ahead < 11.0:
			target = minf(target,2.6+maxf(0.0,ahead-2.0)*0.45)
	# Local buses pull up wherever somebody waves.
	if car["kind"] == "city_bus" and int(car["lane"]) == 0:
		car["halt"] = float(car["halt"])-delta
		if float(car["halt"]) < 0.0:
			target = 0.0
			if float(car["halt"]) < -5.5:
				car["halt"] = _rng.randf_range(18.0,50.0)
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
			if edges[id]["end"] != edge["start"] and (size.z < 6.5 or float(edges[id]["width"]) >= 6.0):
				choices.append(id)
		if choices.is_empty():
			return false
		edge = edges[choices[_rng.randi_range(0,choices.size()-1)]]
	var along: Vector2 = Vector2(edge["b"])-Vector2(edge["a"])
	var yaw := lerp_angle(float(car.get("yaw",along.angle())),along.angle(),minf(1.0,delta*(2.6 if size.z > 6.5 else 4.5)*maxf(0.3,float(car["speed"])/6.0)))
	var side := move_toward(float(car["side"]),lane_side(edge,int(car["lane"])),delta*0.9*clampf(float(car["speed"])/3.0,0.0,1.0))
	var step := _spot(edge,minf(distance,float(edge["length"])),side)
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
	car["side"] = side
	yard.consider(car)
	return Vector2(car["position"]).distance_to(_player_xz()) < DESPAWN_DISTANCE

func _physics_process(delta: float) -> void:
	if player == null or stream == null:
		return
	var retained: Array[Dictionary] = []
	for car in cars:
		if _advance(car,delta) and not car.has("parked"):
			retained.append(car)
	cars = retained
	yard.tick(delta)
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
		var size: Vector3 = SIZES[car["kind"]]
		_dress(i,car)
		visual.transform = Transform3D(basis,position_3d)
		if collision.shape.size != size:
			collision.shape.set_deferred("size",size)
		_colliders[i].transform = Transform3D(basis,position_3d+Vector3.UP*size.y*0.5)

func _dress(slot: int, car: Dictionary) -> void:
	# Show the right body in this slot, painted once per vehicle.
	var kind: String = car["kind"]
	var bodies := _bodies[slot]
	if not bodies.has(kind):
		var body: Node3D = MODELS[kind].instantiate()
		_visuals[slot].add_child(body)
		for part: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
			if kind == "cng":
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if kind == "truck":
			for part: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
				var tinted := StandardMaterial3D.new()
				tinted.vertex_color_use_as_albedo = true
				tinted.vertex_color_is_srgb = true
				tinted.roughness = 0.85
				tinted.cull_mode = BaseMaterial3D.CULL_DISABLED
				part.material_override = tinted
		if kind == "city_bus":
			_add_boards(body)
		bodies[kind] = body
	for name: String in bodies:
		bodies[name].visible = name == kind
	var stamp := "%s:%d" % [kind,car["paint"]]
	if _visuals[slot].get_meta("stamp","") == stamp:
		return
	_visuals[slot].set_meta("stamp",stamp)
	var palette: Array[Color] = BUS_PAINT if kind == "city_bus" else CAR_PAINT
	if kind not in ["sedan","hatchback","suv","pickup","city_bus"]:
		return
	var tone: Color = palette[int(car["paint"])%palette.size()]
	for part: MeshInstance3D in bodies[kind].find_children("*","MeshInstance3D",true,false):
		for surface in part.mesh.get_surface_count():
			var source := part.mesh.surface_get_material(surface) as StandardMaterial3D
			if source == null or source.resource_name != "body":
				continue
			var key := kind+str(palette.find(tone))
			if not _paints.has(key):
				var paint := source.duplicate() as StandardMaterial3D
				paint.albedo_color = tone
				paint.metallic_specular = 0.55
				paint.roughness = 0.9 if kind == "city_bus" else 0.42
				_paints[key] = paint
			part.set_surface_override_material(surface,_paints[key])
	if kind == "city_bus":
		for board: MeshInstance3D in bodies[kind].find_children("Board*","MeshInstance3D",true,false):
			(board.material_override as StandardMaterial3D).uv1_offset.y = float(int(car["paint"])%4)*0.25

func _add_boards(body: Node3D) -> void:
	# Route boards above the windscreen and along both sides.
	var material := StandardMaterial3D.new()
	material.albedo_texture = BOARDS
	material.uv1_scale = Vector3(1,0.25,1)
	material.roughness = 0.95
	for place: Array in [[Vector3(0,2.42,-4.6),Vector2(1.5,0.24),PI],[Vector3(-1.02,1.02,0.6),Vector2(3.6,0.44),-PI*0.5],[Vector3(1.02,1.02,0.6),Vector2(3.6,0.44),PI*0.5]]:
		var board := MeshInstance3D.new()
		board.name = "Board"
		var plate := QuadMesh.new()
		plate.size = place[1]
		board.mesh = plate
		board.material_override = material
		board.position = place[0]
		board.rotation.y = place[2]
		board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(board,true)
