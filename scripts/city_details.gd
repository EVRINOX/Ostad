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
# Boards still to be lettered: [slot, text, place, turn]. Shaping Bangla text is slow, so one per frame.
var _lettering: Array = []

func _ready() -> void:
	for i in MAX_SIGNS:
		var sign := Node3D.new()
		add_child(sign)
		sign.hide()
		signs.append(sign)
	crowd = PedestrianCrowd.new()
	add_child(crowd)

func reset() -> void:
	crowd.reset()
	_hide_signs()

func _hide_signs() -> void:
	_lettering.clear()
	for sign in signs:
		sign.hide()

func _process(_delta: float) -> void:
	if not _lettering.is_empty():
		_letter(_lettering.pop_front())

func _letter(job: Array) -> void:
	var sign: Node3D = signs[job[0]]
	if sign.get_meta("title","") != job[1] or not is_equal_approx(float(sign.get_meta("width",0.0)),float(job[4])):
		for child in sign.get_children():
			sign.remove_child(child)
			child.queue_free()
		var width: float = job[4]
		var trim := Geometry.box(sign,Vector3.ZERO,Vector3(width+0.10,0.68,0.10),Geometry.material(Color("5b625e"),0.55,0.25))
		var plate := Geometry.box(sign,Vector3(0,0,0.06),Vector3(width,0.60,0.035),Geometry.material(Color("244f41"),0.62,0.15))
		# Arbitrary OSM Bengali strings can contain self-intersecting font
		# outlines that Godot TextMesh cannot extrude. Use shaped font glyphs
		# over the physical board; retain extruded geometry for vetted assets.
		var letters := mapped_letters(job[1],width)
		letters.position.z = 0.086
		sign.add_child(letters)
		for instance in [trim,plate,letters]:
			instance.visibility_range_end = 100.0
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sign.set_meta("title",job[1])
		sign.set_meta("width",width)
	sign.position = job[2]
	sign.rotation.y = job[3]
	sign.show()

static func mapped_letters(title: String, width: float) -> Label3D:
	var line := TextLine.new()
	line.add_string(title,SIGN_FONT,64)
	var size := line.get_size()
	var letters := Label3D.new()
	letters.text = title
	letters.font = SIGN_FONT
	letters.font_size = 64
	letters.outline_size = 0
	letters.pixel_size = minf(width*0.88/maxf(size.x,1.0),0.40/maxf(size.y,1.0))
	letters.modulate = Color("f0efdc")
	letters.shaded = true
	letters.double_sided = false
	letters.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	return letters

func refresh(center: Vector2, roads: Array[Dictionary], footprints: Array, pois: Array, terrain: TerrainGrid, _scenery: StreetScenery, spread: bool = false) -> void:
	var wanted: Array = []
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
		if poi["kind"] not in ["tree","bus_stop","taxi","ferry_terminal","station","traffic_signals","crossing","bench","toilets","parking","shelter","boat_rental"] and poi["p"].distance_to(center)<100:
			candidates.append(poi)
	candidates.sort_custom(func(a: Dictionary,b: Dictionary):
		if bool(a.get("important",false)) != bool(b.get("important",false)):
			return bool(a.get("important",false))
		return a["p"].distance_to(center)<b["p"].distance_to(center))
	var count: int = 0
	for poi in candidates.slice(0,24):
		if count >= MAX_SIGNS:
			break
		var point: Vector2 = poi["p"]
		var best := INF
		var facing := Vector2.ZERO
		var facade := Vector2.ZERO
		var frontage := 0.0
		for polygon: PackedVector2Array in near_buildings:
			if polygon[0].distance_to(point)> (150.0 if poi.get("important",false) else 65.0) or not Geometry2D.is_point_in_polygon(point,polygon):
				continue
			for i in polygon.size():
				var a: Vector2 = polygon[i]
				var b: Vector2 = polygon[(i+1)%polygon.size()]
				if a.distance_to(b)<2.0:
					continue
				var wall := Geometry2D.get_closest_point_to_segment(point,a,b)
				var gap := point.distance_to(wall)
				if gap >= best:
					continue
				var middle := (a+b)*0.5
				for road in nearby_roads:
					var road_point := Geometry2D.get_closest_point_to_segment(wall,road["a"],road["b"])
					var dist: float = road_point.distance_to(wall)
					if dist > (110.0 if poi.get("important",false) else 28.0) or dist < 1.0:
						continue
					var score := gap+dist*0.25
					if score >= best:
						continue
					var normal := (b-a).orthogonal().normalized()
					if normal.dot(road_point-middle)<0.0:
						normal = -normal
					if Geometry2D.is_point_in_polygon(middle+normal*0.5,polygon):
						continue
					best=score
					facade=middle+normal*0.14
					frontage=a.distance_to(b)
					facing=normal
		if not is_finite(best):
			continue
		var text: String = String(poi["bn"]).strip_edges() if not String(poi["bn"]).strip_edges().is_empty() else String(poi["name"]).strip_edges()
		if text.strip_edges().is_empty():
			continue
		var width := minf(frontage*0.86,clampf(text.length()*0.22,1.5,9.0 if poi.get("important",false) else 5.5))
		var occupied := false
		for previous in wanted:
			if Vector2(previous[2].x,previous[2].z).distance_to(facade) < maxf(width,float(previous[4]))*0.72:
				occupied = true
				break
		if occupied:
			continue
		wanted.append([-1,text,Vector3(facade.x,terrain.height_at(facade)+2.45,facade.y),atan2(facing.x,facing.y),width])
		count += 1
	# A board that is still wanted stays exactly where it is.
	_lettering.clear()
	var kept: Dictionary = {}
	for job: Array in wanted:
		for slot in signs.size():
			if not kept.has(slot) and signs[slot].visible and signs[slot].get_meta("title","") == job[1] and is_equal_approx(float(signs[slot].get_meta("width",0.0)),float(job[4])) and signs[slot].position.distance_to(job[2]) < 0.1:
				kept[slot] = true
				job[0] = slot
				break
	var next: int = 0
	for job: Array in wanted:
		if job[0] >= 0:
			continue
		while kept.has(next):
			next += 1
		kept[next] = true
		signs[next].hide()
		job[0] = next
		_lettering.append(job)
	for slot in signs.size():
		if not kept.has(slot):
			signs[slot].hide()
	if not spread:
		while not _lettering.is_empty():
			_letter(_lettering.pop_front())

