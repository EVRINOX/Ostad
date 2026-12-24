class_name CityDetails
extends Node3D

# All visible names come from OSM; human models come from the original artist pack.
const MAX_SIGNS: int = 10
const SIGN_FONT := preload("res://assets/fonts/NotoSansBengali-Regular.ttf")
var driver_position := Vector2.INF
var low_graphics := false:
	set(value):
		low_graphics = value
		if crowd != null:
			crowd.set_low_graphics(value)
var crowd: PedestrianCrowd
var signs: Array[Node3D] = []

func _ready() -> void:
	var plate_material := Geometry.material(Color("#244f41"),0.83)
	for i in MAX_SIGNS:
		var sign := Node3D.new()
		add_child(sign)
		Geometry.box(sign,Vector3.ZERO,Vector3(1,0.62,0.055),plate_material)
		var text := Label3D.new()
		text.font = SIGN_FONT
		text.font_size = 40
		text.pixel_size = 0.012
		text.position.z = 0.035
		text.modulate = Color("#f0efdc")
		text.outline_size = 2
		sign.add_child(text)
		sign.hide()
		signs.append(sign)
	crowd = PedestrianCrowd.new()
	add_child(crowd)

func reset() -> void:
	crowd.reset()
	_hide_signs()

func _hide_signs() -> void:
	for sign in signs:
		sign.hide()

func refresh(center: Vector2, roads: Array[Dictionary], footprints: Array, pois: Array, terrain: TerrainGrid, _scenery: StreetScenery) -> void:
	_hide_signs()
	var nearby_roads: Array[Dictionary] = []
	for road in roads:
		if not road["bridge"] and Geometry2D.get_closest_point_to_segment(center,road["a"],road["b"]).distance_to(center)<110:
			nearby_roads.append(road)
	var near_buildings: Array = []
	for polygon: PackedVector2Array in footprints:
		if not polygon.is_empty() and polygon[0].distance_to(center)<150:
			near_buildings.append(polygon)
	var candidates: Array = []
	for poi in pois:
		if poi["kind"] != "tree" and poi["p"].distance_to(center)<100:
			candidates.append(poi)
	candidates.sort_custom(func(a: Dictionary,b: Dictionary): return a["p"].distance_to(center)<b["p"].distance_to(center))
	var count: int = 0
	for poi in candidates.slice(0,24):
		if count >= MAX_SIGNS:
			break
		var point: Vector2 = poi["p"]
		var best := INF
		var facing := Vector2.ZERO
		var facade := Vector2.ZERO
		for polygon: PackedVector2Array in near_buildings:
			if polygon[0].distance_to(point)>45:
				continue
			for i in polygon.size():
				var a: Vector2 = polygon[i]
				var b: Vector2 = polygon[(i+1)%polygon.size()]
				if a.distance_to(b)<2.0:
					continue
				var wall := Geometry2D.get_closest_point_to_segment(point,a,b)
				var middle := (a+b)*0.5
				for road in nearby_roads:
					var road_point := Geometry2D.get_closest_point_to_segment(wall,road["a"],road["b"])
					var dist: float = road_point.distance_to(wall)
					if dist > 28.0 or dist < 1.0:
						continue
					var normal := (b-a).orthogonal().normalized()
					if normal.dot(road_point-middle)<0.0:
						normal = -normal
					if Geometry2D.is_point_in_polygon(middle+normal*0.5,polygon):
						continue
					var score: float = point.distance_to(wall)+dist*0.25
					if score<best and point.distance_to(wall)<15.0:
						best=score
						facade=middle+normal*0.09
						facing=normal
		if not is_finite(best):
			continue
		var sign: Node3D = signs[count]
		var label := sign.get_child(1) as Label3D
		var text: String = String(poi["bn"]) if not String(poi["bn"]).is_empty() else String(poi["name"])
		label.text = text.left(32)
		var plate := sign.get_child(0) as MeshInstance3D
		var width: float = clampf(label.text.length()*0.23,1.5,5.5)
		(plate.mesh as BoxMesh).size.x = width
		sign.position = Vector3(facade.x,terrain.height_at(facade)+2.45,facade.y)
		sign.rotation.y = atan2(facing.x,facing.y)
		sign.show()
		count += 1
