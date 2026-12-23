class_name CityOverview
extends Control

var map: Texture2D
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
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#101a1d"))
	if map == null or extent.size.x<=0 or extent.size.y<=0:
		draw_string(ThemeDB.fallback_font,Vector2(16,35),"City overview not available in this region.",HORIZONTAL_ALIGNMENT_LEFT,-1,20,Color.WHITE)
		return
	var factor: float = minf(size.x/extent.size.x,size.y/extent.size.y)
	var rect := Rect2((size-extent.size*factor)*0.5,extent.size*factor)
	draw_texture_rect(map,rect,false)
	if route.size()>1:
		var line := PackedVector2Array()
		for p in route:
			line.append(rect.position+(p-extent.position)*factor)
		draw_polyline(line,Color("#b9eb82"),3.0,true)
	if active:
		draw_circle(rect.position+(target-extent.position)*factor,6.0,Color("#f9d064"))
	draw_circle(rect.position+(driver-extent.position)*factor,8.0,Color("#f7f7f4"))
	draw_circle(rect.position+(driver-extent.position)*factor,4.5,Color("#1b7e77"))
	draw_string(ThemeDB.fallback_font,Vector2(15,26),"DHAKA  ·  NORTH ↑",HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color.WHITE)
