class_name MarketStalls
extends Node3D

# Hawkers crowding the kerbs of the busiest bazars. Illustrative, visual only.
const MARKETS: Array = ["New Market","Gulistan"]
const REACH: float = 140.0
const LIMIT: int = 60
const CLOTH: Array = ["#c8412f","#2f6fb5","#e0a526","#2e8a57","#8a3f8f"]
var _at := Vector2.INF
var _parts: Array = []

func update(stream: WorldStream, places: Array, here: Vector2) -> void:
	for place: Dictionary in places:
		if place["name"] in MARKETS and here.distance_to(place["at"]) < REACH+60.0:
			if _at != place["at"] or get_child_count() == 0:
				_at = place["at"]
				_build(stream)
			return

func _build(stream: WorldStream) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	if _parts.is_empty():
		for size: Vector3 in [Vector3(1.3,0.8,0.8),Vector3(1.8,0.08,1.4),Vector3(1.1,0.25,0.6)]:
			var box := BoxMesh.new()
			box.size = size
			_parts.append(box)
	var random := RandomNumberGenerator.new()
	random.seed = hash(_at)
	var made := 0
	for road: Dictionary in stream.active_roads():
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		if road["bridge"] or float(road["width"]) < 6.0 or Geometry2D.get_closest_point_to_segment(_at,a,b).distance_to(_at) > REACH:
			continue
		var way := (b-a).normalized()
		for i in int(a.distance_to(b)/7.0):
			for side in [-1.0,1.0]:
				var spot: Vector2 = a+way*(i*7.0+3.0)+way.orthogonal()*side*(float(road["width"])*0.5+0.9)
				if made >= LIMIT or spot.distance_to(_at) > REACH or stream.can_drive_at(spot) and random.randf() < 0.7:
					continue
				_stall(spot,way,Color(CLOTH[random.randi_range(0,CLOTH.size()-1)]))
				made += 1

func _stall(spot: Vector2, way: Vector2, cloth: Color) -> void:
	var stall := Node3D.new()
	stall.position = Vector3(spot.x,0,spot.y)
	stall.rotation.y = -way.angle()
	add_child(stall)
	for part: Array in [[0,0.4,Color("#7a5a3a")],[1,2.1,cloth],[2,0.95,cloth.lightened(0.4)]]:
		var mesh := MeshInstance3D.new()
		mesh.mesh = _parts[part[0]]
		mesh.position.y = part[1]
		var paint := StandardMaterial3D.new()
		paint.albedo_color = part[2]
		mesh.material_override = paint
		stall.add_child(mesh)
