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
var _greens: Array[Color] = [Color("#617848"),Color("#466534"),Color("#7c8c51"),Color("#385536")]

func _ready() -> void:
	_shelter = preload("res://assets/scenery/bus_shelter.glb").instantiate() as Node3D
	add_child(_shelter)
	_shelter.hide()
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.13
	trunk.bottom_radius = 0.22
	trunk.height = 3.2
	trunk.radial_segments = 7
	trunk.rings = 1
	_trunks = _batch(trunk,MAX_TREES,Color("#77624c"),false)
	var crown := SphereMesh.new()
	crown.radius = 1.7
	crown.height = 3.0
	crown.radial_segments = 12
	crown.rings = 4
	_leaves = _batch(crown,MAX_TREES*5,Color.WHITE,true)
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

func _batch(mesh: Mesh, count: int, tint: Color, colors: bool) -> MultiMesh:
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_colors = colors
	instances.mesh = mesh
	instances.instance_count = count
	instances.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = instances
	var material := Geometry.material(tint)
	material.vertex_color_use_as_albedo = colors
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if colors else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return instances

func reset() -> void:
	if _shelter != null:
		_shelter.hide()
	_center = Vector2(INF,INF)
	for mesh in [_trunks,_leaves,_poles,_heads]:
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

func refresh(center: Vector2, roads: Array[Dictionary], buildings: Array, terrain: TerrainGrid, bounds: Rect2) -> void:
	if _center.distance_to(center) < 65.0 or _trunks == null:
		return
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
				break
	var accepted: Array[Vector2] = []
	var trees: int = 0
	var lights: int = 0
	for data in candidates:
		if trees >= MAX_TREES and lights >= MAX_LIGHTS:
			break
		var point: Vector2 = data["point"]
		var near: bool = _shelter.visible and point.distance_to(Vector2(_shelter.position.x,_shelter.position.z)) < 5.0
		for other in accepted:
			if other.distance_to(point)<10.0:
				near = true
				break
		if near or not _clear(point,roads,buildings,0.65):
			continue
		accepted.append(point)
		var base := Vector3(point.x,terrain.height_at(point),point.y)
		var hash_value: int = abs(hash(Vector2i(point.round())))
		if hash_value%3 == 0 and lights < MAX_LIGHTS:
			_poles.set_instance_transform(lights,Transform3D(Basis.IDENTITY,base+Vector3.UP*2.9))
			var side: Vector2 = data["side"]
			var angle: float = atan2(side.y,side.x)
			_heads.set_instance_transform(lights,Transform3D(Basis(Vector3.UP,-angle),base+Vector3(-side.x*0.35,5.75,-side.y*0.35)))
			lights += 1
		elif trees < MAX_TREES:
			var scale_value: float = 0.75+float(hash_value%40)/100.0
			var trunk_basis := Basis.IDENTITY.scaled(Vector3(1.0,scale_value,1.0))
			_trunks.set_instance_transform(trees,Transform3D(trunk_basis,base+Vector3.UP*1.6*scale_value))
			for j in 5:
				var angle: float = float(j)*TAU/4.0+float(hash_value%12)*0.3
				var shift := Vector3(cos(angle)*1.0,3.45+float(j%2)*0.35,sin(angle)*1.0)*scale_value
				if j == 4:
					shift = Vector3(0,4.55,0)*scale_value
				var leaf_basis := Basis(Vector3.UP,angle).scaled(Vector3(0.85+float(j%2)*0.15,0.8,0.85)*scale_value)
				_leaves.set_instance_transform(trees*5+j,Transform3D(leaf_basis,base+shift))
				_leaves.set_instance_color(trees*5+j,_greens[(hash_value+j)%_greens.size()])
			trees += 1
	_trunks.visible_instance_count = trees
	_leaves.visible_instance_count = trees*5
	_poles.visible_instance_count = lights
	_heads.visible_instance_count = lights
