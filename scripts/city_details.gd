class_name CityDetails
extends Node3D

# All visible names come from OSM; human models come from the original artist pack.
const MAX_SIGNS: int = 10
const MAX_PEOPLE: int = 28
const SIGN_FONT := preload("res://assets/fonts/NotoSansBengali-Regular.ttf")
var driver_position := Vector2.INF
var low_graphics := false
var _walks: Array[Dictionary] = []
var _terrain: TerrainGrid
var signs: Array[Node3D] = []
var people: Array[PassengerVisual] = []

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
	for i in MAX_PEOPLE:
		var person := PassengerVisual.new()
		add_child(person)
		person.choose(i)
		person.hide()
		# Solid enough to stop a vehicle; follows the walking animation.
		var body := StaticBody3D.new()
		var collision := CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.25
		capsule.height = 1.7
		collision.shape = capsule
		collision.position.y = 0.85
		collision.disabled = true
		body.add_child(collision)
		person.add_child(body)
		person.visibility_changed.connect(func(): collision.set_deferred("disabled",not person.visible))
		people.append(person)

func reset() -> void:
	_walks.clear()
	for sign in signs:
		sign.hide()
	for person in people:
		person.hide()

func refresh(center: Vector2, roads: Array[Dictionary], footprints: Array, pois: Array, terrain: TerrainGrid, scenery: StreetScenery, islands: Array[Dictionary] = []) -> void:
	reset()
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
	_terrain = terrain
	nearby_roads.sort_custom(func(a: Dictionary,b: Dictionary):
		return Geometry2D.get_closest_point_to_segment(center,a["a"],a["b"]).distance_to(center)<Geometry2D.get_closest_point_to_segment(center,b["a"],b["b"]).distance_to(center))
	var accepted: Array[Vector2] = []
	var person_index: int = 0
	var budget := 14 if low_graphics else MAX_PEOPLE
	for road in nearby_roads:
		if person_index>=budget:
			break
		if road["class"] not in ["primary","secondary","tertiary","residential"] or road["a"].distance_to(road["b"])<7:
			continue
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var direction := (b-a).normalized()
		var edge := direction.orthogonal()
		for fraction in [.35,.65]:
			for sign_value in [-1.0,1.0]:
				if person_index>=budget:
					break
				var point: Vector2 = a.lerp(b,fraction)+edge*float(sign_value)*(float(road["width"])*.5+.8)
				if point.distance_to(center)>95 or terrain.is_water(point) or not scenery._clear(point,nearby_roads,near_buildings,.2):
					continue
				var clear := not StreetScenery._on_island(point,islands)
				for other in accepted:
					if other.distance_to(point)<3.2:
						clear=false
						break
				if not clear:
					continue
				var start := point
				var end := point
				var max_leg := minf(10.0,a.distance_to(b)*.25)
				for d in range(1,floori(max_leg)+1):
					var candidate := point-direction*d
					if terrain.is_water(candidate) or not scenery._clear(candidate,nearby_roads,near_buildings,.22):
						break
					start=candidate
				for d in range(1,floori(max_leg)+1):
					var candidate := point+direction*d
					if terrain.is_water(candidate) or not scenery._clear(candidate,nearby_roads,near_buildings,.22):
						break
					end=candidate
				if start.distance_to(end)<2.0:
					continue
				accepted.append(point)
				var person := people[person_index]
				person.position=Vector3(point.x,terrain.height_at(point)+.26,point.y)
				person.rotation.y=atan2(direction.x,direction.y)
				person.show()
				person.set_motion(true,1.0)
				_walks.append({"person":person,"a":start,"b":end,"toward_b":person_index%2==0,"pace":1.05+float(person_index%4)*.12})
				person_index+=1

func _process(delta: float) -> void:
	if _terrain == null:
		return
	for walk in _walks:
		var person: PassengerVisual = walk["person"]
		var point := Vector2(person.position.x,person.position.z)
		var destination: Vector2 = walk["b"] if walk["toward_b"] else walk["a"]
		var pace: float = walk["pace"]
		if point.distance_to(driver_position)<2.5:
			person.set_motion(false)
			continue
		if point.distance_to(destination)<.1:
			walk["toward_b"]=not walk["toward_b"]
			continue
		var direction := point.direction_to(destination)
		point=point.move_toward(destination,pace*delta)
		person.position=Vector3(point.x,_terrain.height_at(point)+.26,point.y)
		person.rotation.y=lerp_angle(person.rotation.y,atan2(direction.x,direction.y),minf(1.0,delta*8))
		person.set_motion(true,pace/1.2)
