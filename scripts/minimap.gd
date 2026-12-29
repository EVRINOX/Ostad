class_name DrivingMinimap
extends Control

const MAP_SCALE: float = 0.55
const INSET: float = 8.0
var stations: Array[Dictionary] = []
var places: Array[Dictionary] = []
var _path := PackedVector2Array()
var others := PackedVector2Array()
var _near: Array[Dictionary] = []
var _revision := -1
var _anchor := Vector2.INF
var _radius := 0.0
var _roads: Array[Dictionary] = []
var _center := Vector2.ZERO
var _heading: float = 0.0
var _target := Vector2.ZERO
var _has_target: bool = false
var _refresh_in: float = 0.0

func update_map(stream: WorldStream, player: DriverVehicle, target: Vector3, has_target: bool, delta: float, path := PackedVector2Array()) -> void:
	if not visible or stream == null:
		return
	_refresh_in -= delta
	if _refresh_in > 0.0:
		return
	_refresh_in = 0.15
	_center = Vector2(player.global_position.x,player.global_position.z)
	_heading = player.global_rotation.y
	_target = Vector2(target.x,target.z)
	_has_target = has_target
	_path = path
	_roads.clear()
	var range_m: float = maxf(size.x,size.y)/MAP_SCALE*0.75
	# The extra ring covers the full distance we can move before rebuilding.
	if _revision != stream.road_revision or _radius != range_m or _anchor.distance_to(_center) > 45.0:
		_anchor = _center
		_radius = range_m
		_revision = stream.road_revision
		_near.clear()
		for road in stream.active_roads():
			if Geometry2D.get_closest_point_to_segment(_center,road["a"],road["b"]).distance_to(_center) <= range_m+45.0:
				_near.append(road)
	for road in _near:
		if Geometry2D.get_closest_point_to_segment(_center,road["a"],road["b"]).distance_to(_center) <= range_m:
			_roads.append(road)
	queue_redraw()

func _map_point(p: Vector2) -> Vector2:
	return size*0.5 + (p-_center)*MAP_SCALE

func _draw() -> void:
	var background := StyleBoxFlat.new()
	background.bg_color = Color("#182c29")
	background.border_color = Color(0.68,0.76,0.66,0.4)
	background.set_border_width_all(1)
	background.set_corner_radius_all(12)
	draw_style_box(background,Rect2(Vector2.ZERO,size))
	var bounds := Rect2(Vector2.ONE*INSET,size-Vector2.ONE*INSET*2)
	var corners := [bounds.position,Vector2(bounds.end.x,bounds.position.y),bounds.end,Vector2(bounds.position.x,bounds.end.y)]
	for road in _roads:
		var a := _map_point(road["a"])
		var b := _map_point(road["b"])
		var segment := PackedVector2Array()
		if bounds.has_point(a):
			segment.append(a)
		if bounds.has_point(b):
			segment.append(b)
		for i in 4:
			if segment.size() >= 2:
				break
			var hit: Variant = Geometry2D.segment_intersects_segment(a,b,corners[i],corners[(i+1)%4])
			if hit is Vector2 and (segment.is_empty() or segment[0].distance_to(hit)>0.01):
				segment.append(hit)
		if segment.size() == 2:
			var width: float = clampf(float(road["width"])*MAP_SCALE,1.0,5.0)
			var tone := Color("#92a49b") if road["class"] in ["primary","secondary","tertiary","motorway","trunk"] else Color("#526b62")
			draw_line(segment[0],segment[1],tone,width,true)
	for station in stations:
		var pin := _map_point(station.gate)
		if bounds.grow(-9).has_point(pin):
			draw_circle(pin,8.0,Color("#128559"))
			draw_string(ThemeDB.fallback_font,pin+Vector2(-4,5),"C",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color.WHITE)
	for place in places:
		var pin := _map_point(place.at)
		if not bounds.grow(-6).has_point(pin):
			continue
		var wide := ThemeDB.fallback_font.get_string_size(place.name,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
		var from := Vector2(clampf(pin.x-wide*0.5,bounds.position.x+4,maxf(bounds.end.x-wide-4,bounds.position.x+4)),clampf(pin.y-7,bounds.position.y+14,bounds.end.y-4))
		draw_string_outline(ThemeDB.fallback_font,from,place.name,HORIZONTAL_ALIGNMENT_LEFT,-1,12,4,Color("#182c29"))
		draw_string(ThemeDB.fallback_font,from,place.name,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("#f3e9c8"))
	if _has_target:
		for i in _path.size()-1:
			var a := _map_point(_path[i])
			var b := _map_point(_path[i+1])
			var hit_points := PackedVector2Array()
			if bounds.has_point(a):
				hit_points.append(a)
			if bounds.has_point(b):
				hit_points.append(b)
			for j in 4:
				if hit_points.size() >= 2:
					break
				var hit: Variant = Geometry2D.segment_intersects_segment(a,b,corners[j],corners[(j+1)%4])
				if hit is Vector2 and (hit_points.is_empty() or hit_points[0].distance_to(hit)>0.01):
					hit_points.append(hit)
			if hit_points.size()==2:
				draw_line(hit_points[0],hit_points[1],Color("#c6ed83"),3.0,true)
		var mark := _map_point(_target).clamp(bounds.position+Vector2.ONE*5,bounds.end-Vector2.ONE*5)
		draw_circle(mark,6,Color("#eff5ac"))
		draw_circle(mark,2.5,Color("#20332b"))
	for spot in others:
		var at := _map_point(spot).clamp(bounds.position+Vector2.ONE*5,bounds.end-Vector2.ONE*5)
		draw_circle(at,4.0,Color("#f4b942"))
	var pos := size*0.5
	var points := PackedVector2Array([Vector2(0,-10),Vector2(7,7),Vector2(0,3),Vector2(-7,7)])
	for i in points.size():
		points[i] = pos+points[i].rotated(-_heading)
	draw_colored_polygon(points,Color("#f7faf6"))
	draw_string(ThemeDB.fallback_font,Vector2(12,23),"N",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("#f4f1e7"))
