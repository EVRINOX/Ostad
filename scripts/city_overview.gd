class_name CityOverview
extends Control

var map: Texture2D
var extent := Rect2()
var driver := Vector2.ZERO
var target := Vector2.ZERO
var route := PackedVector2Array()
var active: bool = false
var target_name := ""
var places: Array = []
const MAX_ZOOM: float = 32.0
var zoom: float = 8.0
var _shown: float = 8.0
var _heading: float = 0.0
var _roads: Array = []

func _ready() -> void:
	clip_contents = true
	for step: Array in [["+",2.0,0],["−",0.5,1]]:
		var button := Button.new()
		button.name = "ZoomIn" if step[2] == 0 else "ZoomOut"
		button.text = step[0]
		button.size = Vector2(64,64)
		button.add_theme_font_size_override("font_size",32)
		button.pressed.connect(zoom_by.bind(step[1]))
		add_child(button)
	resized.connect(_place_buttons)
	_place_buttons()

func _place_buttons() -> void:
	$ZoomIn.position = Vector2(size.x-76,size.y-150)
	$ZoomOut.position = Vector2(size.x-76,size.y-76)

func zoom_by(factor: float) -> void:
	zoom = clampf(zoom*factor,1.0,MAX_ZOOM)

func _process(delta: float) -> void:
	if visible and not is_equal_approx(_shown,zoom):
		_shown = lerpf(_shown,zoom,minf(1.0,delta*10.0))
		queue_redraw()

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
	_roads = stream.active_roads()
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#101a1d"))
	if map == null or extent.size.x<=0 or extent.size.y<=0:
		draw_string(ThemeDB.fallback_font,Vector2(16,35),"City overview not available in this region.",HORIZONTAL_ALIGNMENT_LEFT,-1,20,Color.WHITE)
		return
	var factor: float = minf(size.x/extent.size.x,size.y/extent.size.y)*_shown
	# Zoomed out shows the whole city; zoomed in keeps the driver centred.
	var focus: Vector2 = extent.get_center().lerp(driver,clampf(_shown-1.0,0.0,1.0))
	var at := func(p: Vector2) -> Vector2: return size*0.5+(p-focus)*factor
	draw_texture_rect(map,Rect2(at.call(extent.position),extent.size*factor),false)
	if _shown >= 4.0:
		for road: Dictionary in _roads:
			draw_line(at.call(road["a"]),at.call(road["b"]),Color("#aebdb6"),clampf(float(road["width"])*factor,1.5,14.0))
	var font := ThemeDB.fallback_font
	var named := {}
	if _shown >= 8.0:
		for road: Dictionary in _roads:
			var title: String = road.get("name","")
			var middle: Vector2 = at.call((road["a"]+road["b"])*0.5)
			if not title.is_empty() and not named.has(title) and Rect2(Vector2.ZERO,size).has_point(middle):
				named[title] = true
				draw_string_outline(font,middle,title,HORIZONTAL_ALIGNMENT_LEFT,-1,15,5,Color("#101a1d"))
				draw_string(font,middle,title,HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("#e8eeea"))
	if _shown >= 2.0:
		for area: Dictionary in places:
			var spot: Vector2 = at.call(area["at"])
			draw_circle(spot,4.0,Color("#8fd3ff"))
			draw_string_outline(font,spot+Vector2(7,-5),area["name"],HORIZONTAL_ALIGNMENT_LEFT,-1,17,6,Color("#101a1d"))
			draw_string(font,spot+Vector2(7,-5),area["name"],HORIZONTAL_ALIGNMENT_LEFT,-1,17,Color("#8fd3ff"))
	if active and route.size()>1:
		var line := PackedVector2Array()
		for p in route:
			line.append(at.call(p))
		draw_polyline(line,Color("#b9eb82"),5.0,true)
	if active:
		var mark: Vector2 = (at.call(target) as Vector2).clamp(Vector2(20,48),size-Vector2(100,20))
		draw_circle(mark,10.0,Color("#f9d064"))
		draw_string_outline(ThemeDB.fallback_font,mark+Vector2(14,6),target_name,HORIZONTAL_ALIGNMENT_LEFT,-1,18,6,Color("#101a1d"))
		draw_string(ThemeDB.fallback_font,mark+Vector2(14,6),target_name,HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color("#f9d064"))
	var here: Vector2 = at.call(driver)
	var arrow := PackedVector2Array()
	for p: Vector2 in [Vector2(0,-18),Vector2(12,12),Vector2(0,5),Vector2(-12,12)]:
		arrow.append(here+p.rotated(-_heading))
	draw_circle(here,18.0,Color("#1b7e77"))
	draw_colored_polygon(arrow,Color.WHITE)
	draw_string(ThemeDB.fallback_font,Vector2(15,26),"DHAKA  ·  NORTH ↑",HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color.WHITE)
