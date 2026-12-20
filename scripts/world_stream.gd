class_name WorldStream
extends Node3D

const VIEW_RADIUS: int = 1
var chunk_size: float = 500.0
var attribution: String = ""
var spawn_xz: Vector2 = Vector2.ZERO
var spawn_yaw: float = 0.0
var source_name: String = ""
var _directory: String
var _available: Dictionary = {}
var _loaded: Dictionary = {}
var _asphalt: StandardMaterial3D = Geometry.material(Color("#393b3b"))

func open_region(directory: String) -> bool:
	_asphalt.cull_mode = BaseMaterial3D.CULL_DISABLED
	var path: String = directory.path_join("manifest.json")
	if not FileAccess.file_exists(path):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or parsed.get("version") != 1:
		return false
	var size: float = float(parsed.get("chunk_m",0))
	if size < 100 or size > 2000 or not parsed.get("tiles") is Array:
		return false
	for child in _loaded.values():
		child.queue_free()
	_loaded.clear()
	_available.clear()
	chunk_size = size
	_directory = directory
	attribution = String(parsed.get("attribution",""))
	source_name = String(parsed.get("source","Unknown source"))
	spawn_xz = Vector2.ZERO
	spawn_yaw = 0.0
	var spawn: Variant = parsed.get("spawn")
	if spawn is Dictionary and spawn.get("xz") is Array and spawn["xz"].size() == 2:
		spawn_xz = Vector2(float(spawn["xz"][0]),float(spawn["xz"][1]))
		spawn_yaw = float(spawn.get("yaw",0.0))
	for filename in parsed["tiles"]:
		_available[String(filename)] = true
	return true

func update_center(region_position: Vector2) -> void:
	var center := Vector2i(floori(region_position.x / chunk_size),floori(region_position.y / chunk_size))
	var wanted: Dictionary = {}
	for dx in range(-VIEW_RADIUS,VIEW_RADIUS+1):
		for dz in range(-VIEW_RADIUS,VIEW_RADIUS+1):
			var tile := center + Vector2i(dx,dz)
			var filename := "%d_%d.json" % [tile.x,tile.y]
			if _available.has(filename):
				wanted[tile] = filename
	for tile in _loaded.keys():
		if not wanted.has(tile):
			_loaded[tile].queue_free()
			_loaded.erase(tile)
	for tile in wanted:
		if not _loaded.has(tile):
			var node := _build_chunk(tile,wanted[tile])
			if node != null:
				_loaded[tile] = node

func loaded_count() -> int:
	return _loaded.size()

func _build_chunk(tile: Vector2i, filename: String) -> Node3D:
	var path := _directory.path_join(filename)
	if not FileAccess.file_exists(path):
		return null
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not data.get("roads") is Array:
		return null
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count: int = 0
	for road in data["roads"]:
		if not road is Dictionary or not road.get("a") is Array or not road.get("b") is Array:
			continue
		if road["a"].size() != 2 or road["b"].size() != 2:
			continue
		var a := Vector2(float(road["a"][0]),float(road["a"][1]))
		var b := Vector2(float(road["b"][0]),float(road["b"][1]))
		if not a.is_finite() or not b.is_finite() or a.distance_to(b) < 0.001:
			continue
		var side: Vector2 = (b-a).normalized().orthogonal() * clampf(float(road.get("width",5.0))/2,1.0,15.0)
		for v in [a-side,b-side,a+side,a+side,b-side,b+side]:
			surface.set_normal(Vector3.UP)
			surface.add_vertex(Vector3(v.x,0.04,v.y))
			count += 1
	if count == 0:
		return null
	var instance := MeshInstance3D.new()
	instance.mesh = surface.commit()
	instance.material_override = _asphalt
	instance.position = Vector3(tile.x*chunk_size,0,tile.y*chunk_size)
	add_child(instance)
	return instance
