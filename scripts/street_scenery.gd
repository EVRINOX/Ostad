class_name StreetScenery
extends Node3D

const MAX_TREES: int = 36
const MAX_LIGHTS: int = 24
var _trunks: MultiMesh
var _leaves: MultiMesh
var _poles: MultiMesh
var _heads: MultiMesh
var _shelter: Node3D
var _center := Vector2(INF,INF)
const MAX_BUSHES: int = 90
var stale: bool = false
var _bushes: MultiMesh
var _solids: Array[CollisionShape3D] = []
var _shelter_solid: CollisionShape3D
const MAX_SKIPS: int = 6
var _skips: Array[Node3D] = []
var _greens: Array[Color] = [Color("#b3b994"),Color("#97a57f"),Color("#bcb78c"),Color("#879a78")]

func _ready() -> void:
	_shelter = preload("res://assets/scenery/bus_shelter.glb").instantiate() as Node3D
	add_child(_shelter)
	_shelter.hide()
	var leaf := ShaderMaterial.new()
	leaf.shader = preload("res://assets/foliage.gdshader")
	leaf.set_shader_parameter("leaves",preload("res://assets/textures/leaves.png"))
	_trunks = _batch(_trunk_mesh(),MAX_TREES,Color("#6d5f50"),false)
	_leaves = _batch(_foliage_mesh([Vector3(0.9,-0.1,0.4),Vector3(-0.95,0.15,0.5),Vector3(0.05,0.0,-1.05),Vector3(0.1,1.0,0.05),Vector3(-0.2,-0.35,-0.1)],17,Vector3(1.2,0.85,1.2),0.68,7),MAX_TREES,Color.WHITE,true,leaf)
	_bushes = _batch(_foliage_mesh([Vector3.ZERO],13,Vector3(0.5,0.26,0.5),0.42,19),MAX_BUSHES,Color.WHITE,true,leaf)
	var solid := StaticBody3D.new()
	solid.name = "RoadsideSolids"
	add_child(solid)
	for i in MAX_TREES+MAX_LIGHTS:
		var node := CollisionShape3D.new()
		var post := CylinderShape3D.new()
		post.radius = 0.26 if i < MAX_TREES else 0.14
		post.height = 3.0
		node.shape = post
		node.disabled = true
		solid.add_child(node)
		_solids.append(node)
	_shelter_solid = CollisionShape3D.new()
	var bench := BoxShape3D.new()
	bench.size = Vector3(5.5,2.6,0.6)
	_shelter_solid.shape = bench
	_shelter_solid.disabled = true
	solid.add_child(_shelter_solid)
	for i in MAX_SKIPS:
		var skip := preload("res://assets/traffic/dumpster.glb").instantiate() as Node3D
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.9,1.4,1.2)
		shape.shape = box
		shape.position.y = 0.7
		shape.disabled = true
		body.add_child(shape)
		skip.add_child(body)
		skip.visibility_changed.connect(func(): shape.set_deferred("disabled",not skip.visible))
		add_child(skip)
		skip.hide()
		_skips.append(skip)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.04
	pole.bottom_radius = 0.09
	pole.height = 5.8
	pole.radial_segments = 7
	pole.rings = 1
	_poles = _batch(pole,MAX_LIGHTS,Color("#666e66"),false)
	var head := BoxMesh.new()
	head.size = Vector3(0.7,0.12,0.22)
	_heads = _batch(head,MAX_LIGHTS,Color("#b6bab1"),false)

func _limb(target: QuadMesh3D, from: Vector3, to: Vector3, wide: float, thin: float) -> void:
	var axis := (to-from).normalized()
	var side := axis.cross(Vector3.FORWARD).normalized()
	var front := axis.cross(side)
	const SIDES := 6
	for i in SIDES:
		var d0 := side*cos(TAU*i/SIDES)+front*sin(TAU*i/SIDES)
		var d1 := side*cos(TAU*(i+1)/SIDES)+front*sin(TAU*(i+1)/SIDES)
		target.quad(from+d0*wide,from+d1*wide,to+d0*thin,to+d1*thin,(d0+d1).normalized(),Vector2(float(i)/SIDES,1),Vector2(float(i+1)/SIDES,1),Vector2(float(i)/SIDES,0),Vector2(float(i+1)/SIDES,0))

func _trunk_mesh() -> ArrayMesh:
	var wood := QuadMesh3D.new()
	_limb(wood,Vector3(0,-0.6,0),Vector3(0.08,2.5,0.05),0.21,0.15)
	for fork: Vector3 in [Vector3(1.0,4.0,0.4),Vector3(-0.8,4.2,0.6),Vector3(0.1,4.4,-0.9)]:
		_limb(wood,Vector3(0.08,2.35,0.05),fork,0.12,0.04)
	var mesh := ArrayMesh.new()
	wood.commit(mesh,null)
	return mesh

func _foliage_mesh(lobes: Array[Vector3], cards: int, radius: Vector3, card_size: float, seed_value: int) -> ArrayMesh:
	# Leaf-spray cards through a few overlapping lobes; the uneven outline reads as a rain tree, not a ball.
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var spray := QuadMesh3D.new()
	for lobe in lobes:
		var swell := random.randf_range(0.85,1.15)
		for i in cards:
			var height := 1.0-2.0*(float(i)+0.5)/cards
			var turn := float(i)*2.39996+lobe.x*5.0
			var ring := sqrt(1.0-height*height)
			var outward := Vector3(cos(turn)*ring,height,sin(turn)*ring)
			var center := lobe+outward*radius*swell*random.randf_range(0.45,1.0)
			var facing := (outward+Vector3(random.randf_range(-0.7,0.7),random.randf_range(-0.7,0.7),random.randf_range(-0.7,0.7))).normalized()
			var u := facing.cross(Vector3.UP if absf(facing.y) < 0.9 else Vector3.RIGHT).normalized().rotated(facing,random.randf()*TAU)*card_size*random.randf_range(0.7,1.15)
			var v := facing.cross(u.normalized())*u.length()
			var light := lerpf(0.55,1.0,clampf((center.y+1.0)*0.5,0.0,1.0))
			spray.quad(center-u-v,center+u-v,center-u+v,center+u+v,(center+outward*0.6+Vector3.UP*0.5).normalized(),Vector2(0,1),Vector2.ONE,Vector2.ZERO,Vector2(1,0),Color(light,light,light*0.94))
	var mesh := ArrayMesh.new()
	spray.commit(mesh,null)
	return mesh

func _batch(mesh: Mesh, count: int, tint: Color, colors: bool, custom: Material = null) -> MultiMesh:
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_colors = colors
	instances.mesh = mesh
	instances.instance_count = count
	instances.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = instances
	node.material_override = custom if custom != null else Geometry.material(tint)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if colors else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return instances

func reset() -> void:
	if _shelter != null:
		_shelter.hide()
	_center = Vector2(INF,INF)
	for node in _solids:
		node.set_deferred("disabled",true)
	if _shelter_solid != null:
		_shelter_solid.set_deferred("disabled",true)
	for mesh in [_trunks,_leaves,_poles,_heads,_bushes]:
		if mesh != null:
			mesh.visible_instance_count = 0

func _clear(point: Vector2, roads: Array[Dictionary], buildings: Array, clearance: float) -> bool:
	for road in roads:
		if Geometry2D.get_closest_point_to_segment(point,road["a"],road["b"]).distance_to(point) < float(road["width"])*0.5+clearance:
			return false
	for polygon: PackedVector2Array in buildings:
		if polygon.is_empty() or polygon[0].distance_to(point)>75.0:
			continue
		if Geometry2D.is_point_in_polygon(point,polygon):
			return false
		for i in polygon.size():
			if Geometry2D.get_closest_point_to_segment(point,polygon[i],polygon[(i+1)%polygon.size()]).distance_to(point) < clearance:
				return false
	return true

func refresh(center: Vector2, roads: Array[Dictionary], buildings: Array, terrain: TerrainGrid, bounds: Rect2, islands: Array[Dictionary] = []) -> void:
	if (not stale and _center.distance_to(center) < 65.0) or _trunks == null:
		return
	stale = false
	_center = center
	var candidates: Array[Dictionary] = []
	for road in roads:
		if road["class"] not in ["primary","secondary","tertiary","residential"] or road.get("bridge",false):
			continue
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var length: float = a.distance_to(b)
		if length < 8.0 or Geometry2D.get_closest_point_to_segment(center,a,b).distance_to(center)>180.0:
			continue
		var side := (b-a).normalized().orthogonal()
		for i in maxi(1, floori(length/22.0)):
			var mid := a.lerp(b,(float(i)+0.5)/maxf(1.0,floorf(length/22.0)))
			for sign_value in [-1.0,1.0]:
				var point: Vector2 = mid+side*float(sign_value)*(float(road["width"])*0.5+2.2)
				if bounds.has_area() and not bounds.has_point(point):
					continue
				if not terrain.is_water(point) and point.distance_to(center)<170.0:
					candidates.append({"point":point,"dist":point.distance_to(center),"side":side*float(sign_value),"width":road["width"]})
	candidates.sort_custom(func(a: Dictionary,b: Dictionary): return a["dist"] < b["dist"])
	if not _shelter.visible:
		for data in candidates:
			if float(data["width"]) < 6.0:
				continue
			var side: Vector2 = data["side"]
			if _on_island(data["point"],islands):
				continue
			var spot: Vector2 = data["point"]+side*0.7
			var along := side.orthogonal()
			var clear := true
			for x in [-3.5,0.0,3.5]:
				for z in [-0.85,0.85]:
					var corner: Vector2 = spot+along*float(x)+side*float(z)
					if not bounds.has_point(corner) or terrain.is_water(corner) or not _clear(corner,roads,buildings,0.25):
						clear = false
			if clear:
				_shelter.position = Vector3(spot.x,terrain.height_at(spot),spot.y)
				_shelter.rotation.y = atan2(side.x,side.y)
				_shelter.show()
				_shelter_solid.position = _shelter.position+Vector3(side.x*0.7,1.3,side.y*0.7)
				_shelter_solid.rotation.y = _shelter.rotation.y
				_shelter_solid.set_deferred("disabled",false)
				break
	# Roadside verges first exclude the islands, which get their own evenly spaced planting.
	var verge: Array[Dictionary] = []
	for data in candidates:
		if not _on_island(data["point"],islands):
			verge.append(data)
	var planting: Array[Dictionary] = []
	for island in islands:
		var a: Vector2 = island["a"]
		var b: Vector2 = island["b"]
		var middle := (a+b)*0.5
		if middle.distance_to(center) < 170.0 and float(island["gap"]) > 1.0:
			planting.append({"point":middle,"dist":middle.distance_to(center),"side":(b-a).normalized().orthogonal(),"gap":island["gap"]})
	planting.sort_custom(func(a: Dictionary,b: Dictionary): return a["dist"] < b["dist"])
	var accepted: Array[Vector2] = []
	var trees: int = 0
	var lights: int = 0
	var bushes: int = 0
	for group in [planting,verge]:
		var island_group: bool = group == planting
		for data: Dictionary in group:
			var point: Vector2 = data["point"]
			var hash_value: int = absi(hash(Vector2i(point.round())))
			var base := Vector3(point.x,terrain.height_at(point)+(0.36 if island_group else 0.0),point.y)
			if island_group and bushes < MAX_BUSHES and float(data["gap"]) > 1.3:
				var spread := Basis(Vector3.UP,float(hash_value%62)*0.1).scaled(Vector3.ONE*(0.8+float(hash_value%5)*0.09))
				_bushes.set_instance_transform(bushes,Transform3D(spread,base+Vector3.UP*0.3))
				_bushes.set_instance_color(bushes,_greens[hash_value%_greens.size()])
				bushes += 1
			var near: bool = _shelter.visible and point.distance_to(Vector2(_shelter.position.x,_shelter.position.z)) < 5.0
			for other in accepted:
				if other.distance_to(point) < (12.0 if island_group else 10.0):
					near = true
					break
			if near or not _clear(point,roads,buildings,0.35 if island_group else 0.65):
				continue
			var lamp: bool = hash_value%3 == 0 or (island_group and float(data["gap"]) < 2.0)
			if lamp and lights < MAX_LIGHTS:
				accepted.append(point)
				_poles.set_instance_transform(lights,Transform3D(Basis.IDENTITY,base+Vector3.UP*2.9))
				var side: Vector2 = data["side"]
				var angle: float = atan2(side.y,side.x)
				var shift: float = 0.0 if island_group else 0.35
				_heads.set_instance_transform(lights,Transform3D(Basis(Vector3.UP,-angle).scaled_local(Vector3(2.6 if island_group else 1.0,1,1)),base+Vector3(-side.x*shift,5.75,-side.y*shift)))
				_place_solid(MAX_TREES+lights,base)
				lights += 1
			elif not lamp and trees < MAX_TREES and not _overhangs(point,buildings):
				accepted.append(point)
				var size: float = (0.72 if island_group else 0.85)+float(hash_value%40)/110.0
				var turn := Basis(Vector3.UP,float(hash_value%628)*0.01).scaled(Vector3(size,size*(0.95+float(hash_value%7)*0.03),size))
				_trunks.set_instance_transform(trees,Transform3D(turn,base))
				_leaves.set_instance_transform(trees,Transform3D(turn,base+Vector3.UP*4.35*size))
				_leaves.set_instance_color(trees,_greens[hash_value%_greens.size()])
				_place_solid(trees,base)
				trees += 1
	for i in MAX_TREES:
		if i >= trees:
			_solids[i].set_deferred("disabled",true)
	for i in MAX_LIGHTS:
		if i >= lights:
			_solids[MAX_TREES+i].set_deferred("disabled",true)
	_trunks.visible_instance_count = trees
	_leaves.visible_instance_count = trees
	_bushes.visible_instance_count = bushes
	_poles.visible_instance_count = lights
	_heads.visible_instance_count = lights

func place_skips(center: Vector2, dumps: Array, terrain: TerrainGrid) -> void:
	dumps.sort_custom(func(a: Dictionary,b: Dictionary): return a["at"].distance_to(center) < b["at"].distance_to(center))
	for i in MAX_SKIPS:
		_skips[i].visible = i < dumps.size() and dumps[i]["at"].distance_to(center) < 200.0
		if _skips[i].visible:
			var at: Vector2 = dumps[i]["at"]
			_skips[i].position = Vector3(at.x,terrain.height_at(at)+0.02,at.y)
			_skips[i].rotation.y = float(dumps[i]["yaw"])

func posts() -> Array[Vector3]:
	# x, z and radius of everything round and solid beside the road.
	var result: Array[Vector3] = []
	for i in _trunks.visible_instance_count:
		var spot := _solids[i].position
		result.append(Vector3(spot.x,spot.z,0.26))
	for i in _poles.visible_instance_count:
		var spot := _solids[MAX_TREES+i].position
		result.append(Vector3(spot.x,spot.z,0.14))
	if _shelter.visible:
		var along := Vector2.from_angle(-_shelter.rotation.y)
		for step in [-2.2,-1.1,0.0,1.1,2.2]:
			var spot := Vector2(_shelter_solid.position.x,_shelter_solid.position.z)+along*float(step)
			result.append(Vector3(spot.x,spot.y,0.7))
	return result

func _place_solid(index: int, base: Vector3) -> void:
	_solids[index].position = base+Vector3.UP*1.5
	_solids[index].set_deferred("disabled",false)

func _overhangs(point: Vector2, buildings: Array) -> bool:
	# Keep crowns out of walls.
	for polygon: PackedVector2Array in buildings:
		if polygon.is_empty() or polygon[0].distance_to(point) > 75.0:
			continue
		for i in polygon.size():
			if Geometry2D.get_closest_point_to_segment(point,polygon[i],polygon[(i+1)%polygon.size()]).distance_to(point) < 1.7:
				return true
	return false

static func _on_island(point: Vector2, islands: Array[Dictionary]) -> bool:
	for island in islands:
		if Geometry2D.get_closest_point_to_segment(point,island["a"],island["b"]).distance_to(point) < maxf(0.6,float(island["gap"])*0.5+0.3):
			return true
	return false
