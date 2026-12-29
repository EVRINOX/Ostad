class_name CityOverview
extends Control

signal station_selected(station: Dictionary)
signal closed

# Every name on the map, the important ones first.
var labels: Array[Dictionary] = []
var stations: Array[Dictionary] = []
var zoom := 1.0
var _pan := Vector2.ZERO
var _down := Vector2.ZERO
var _origin := Vector2.ZERO
var _drag := false
var map: Texture2D
var target_name := ""
var _heading: float = 0.0

func _ready() -> void:
	clip_contents = true
	var bar := HBoxContainer.new()
	bar.position = Vector2(12,44)
	add_child(bar)
	for label in ["Close","−","+","Me"]:
		var button := Button.new()
		button.text = label
		button.custom_minimum_size = Vector2(56,48)
		bar.add_child(button)
		button.pressed.connect(_command.bind(label))
	visibility_changed.connect(func():
		_pan = Vector2.ZERO
		_drag = false)

func name_map(areas: Array[Dictionary], places: Array[Dictionary]) -> void:
	# A place given for the map replaces the rough centre of the area of that name.
	labels.clear()
	var known := {}
	for place in places:
		known[place.name] = true
		labels.append(place)
	for area in areas:
		if not known.has(area.name):
			labels.append({"name":area.name,"at":area.at,"rank":1})
	labels.sort_custom(func(a: Dictionary, b: Dictionary): return int(a.rank) < int(b.rank))
	queue_redraw()

func _command(label: String) -> void:
	if label == "Close":
		closed.emit()
		return
	if label == "Me":
		zoom = 5.0
		_pan = (extent.get_center()-driver)*_scale()
	else:
		var old := zoom
		zoom = clampf(zoom*(1.6 if label == "+" else 0.625),1.0,12.0)
		_pan *= zoom/old
	_bound_pan()

func _bound_pan() -> void:
	var limit := extent.size*_scale()*0.5
	_pan = _pan.clamp(-limit,limit)
	queue_redraw()

func _scale() -> float:
	return zoom*minf(size.x/maxf(1,extent.size.x),size.y/maxf(1,extent.size.y))

func _pin(at: Vector2) -> Vector2:
	return size*0.5+_pan+(at-extent.get_center())*_scale()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _drag:
		_pan = _origin+event.position-_down
		_bound_pan()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_down = event.position
			_origin = _pan
			_drag = true
			return
		if not _drag:
			return
		_drag = false
		if _down.distance_to(event.position) > 9.0:
			return
		var best := 17.0
		var selected := {}
		for station in stations:
			var d := _pin(station.center).distance_to(event.position)
			if d < best:
				selected = station
				best = d
		if not selected.is_empty():
			station_selected.emit(selected)

var extent := Rect2()
var driver := Vector2.ZERO
var target := Vector2.ZERO
var route := PackedVector2Array()
var active: bool = false
func update_map(stream: WorldStream, player: DriverVehicle, destination: Vector3, path: PackedVector2Array, has_target: bool) -> void:
	if not visible or stream == null:
		return
	if map == null:
		var filename: String = stream._directory.path_join("overview.png")
		if ResourceLoader.exists(filename):
			map = load(filename) as Texture2D
	extent = stream.bounds_m
	driver = Vector2(player.position.x,player.position.z)
	target = Vector2(destination.x,destination.z)
	route = path
	active = has_target
	_heading = player.global_rotation.y
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#101a1d"))
	if map == null or extent.size.x<=0 or extent.size.y<=0:
		draw_string(ThemeDB.fallback_font,Vector2(16,35),"City overview not available in this region.",HORIZONTAL_ALIGNMENT_LEFT,-1,20,Color.WHITE)
		return
	var factor := _scale()
	var rect := Rect2(_pan+(size-extent.size*factor)*0.5,extent.size*factor)
	draw_texture_rect(map,rect,false)
	for station in stations:
		var pin := _pin(station.center)
		draw_circle(pin,5.0,Color("#0d4134"))
		draw_circle(pin,3.4,Color("#63ebb0"))
	if route.size()>1:
		var line := PackedVector2Array()
		for p in route:
			line.append(rect.position+(p-extent.position)*factor)
		draw_polyline(line,Color("#b9eb82"),3.0,true)
	var nearest := ""
	var distance := INF
	var used: Array[Rect2] = [Rect2(0,0,268,98),Rect2(0,size.y-40,size.x,40)]
	for area in labels:
		var d := driver.distance_to(area.at)
		if d < distance:
			nearest = area.name
			distance = d
		var pos := _pin(area.at)
		var width := ThemeDB.fallback_font.get_string_size(area.name,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x
		# Beside its dot, to the right or, where that is taken, to the left.
		for corner: Vector2 in [Vector2(6,-10),Vector2(-width-14,-10),Vector2(6,-20),Vector2(6,0),Vector2(-width-14,-20),Vector2(-width-14,0)]:
			var box := Rect2(pos+corner,Vector2(width+8,20))
			if not Rect2(Vector2.ZERO,size).encloses(box) or used.any(func(r: Rect2): return r.intersects(box)):
				continue
			used.append(box)
			used.append(Rect2(pos-Vector2(3,3),Vector2(6,6)))
			draw_circle(pos,3.5,Color("#101a1d"))
			draw_circle(pos,2.2,Color("#f3e9c8"))
			draw_rect(box,Color(0.04,0.09,0.1,0.82))
			draw_string(ThemeDB.fallback_font,box.position+Vector2(4,15),area.name,HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color.WHITE)
			break
	if not nearest.is_empty():
		draw_rect(Rect2(0,size.y-38,size.x,38),Color("#101a1d"))
		draw_string(ThemeDB.fallback_font,Vector2(16,size.y-13),"You · %s (%d m)     Green · tap to route to charger (Tk 2/%%)     Gold · target" % [nearest,roundi(distance)],HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color.WHITE)
	if active:
		var mark := _pin(target).clamp(Vector2(20,110),size-Vector2(100,60))
		draw_circle(mark,8.0,Color("#f9d064"))
		draw_string_outline(ThemeDB.fallback_font,mark+Vector2(12,22),target_name,HORIZONTAL_ALIGNMENT_LEFT,-1,18,6,Color("#101a1d"))
		draw_string(ThemeDB.fallback_font,mark+Vector2(12,22),target_name,HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color("#f9d064"))
	var here := _pin(driver)
	var arrow := PackedVector2Array()
	for p: Vector2 in [Vector2(0,-14),Vector2(9,10),Vector2(0,4),Vector2(-9,10)]:
		arrow.append(here+p.rotated(-_heading))
	draw_circle(here,14.0,Color("#1b7e77"))
	draw_colored_polygon(arrow,Color.WHITE)
