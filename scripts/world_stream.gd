class_name WorldStream
extends Node3D

const VIEW_RADIUS: int = 1
var chunk_size: float = 500.0
var attribution: String = ""
var spawn_xz: Vector2 = Vector2.ZERO
var spawn_yaw: float = 0.0
var source_name: String = ""
var region_name: String = ""
var bounds_m: Rect2 = Rect2()
var _directory: String
var _available: Dictionary = {}
var _loaded: Dictionary = {}
var _asphalt: StandardMaterial3D = Geometry.textured_material(preload("res://assets/textures/asphalt.png"))
var _wall: StandardMaterial3D = Geometry.textured_material(preload("res://assets/textures/facade.png"))
var _marking: StandardMaterial3D = Geometry.material(Color("#b9b4a0"),0.98)
var _roof: StandardMaterial3D = Geometry.textured_material(preload("res://assets/textures/concrete.png"))

func open_region(directory: String) -> bool:
	_asphalt.cull_mode = BaseMaterial3D.CULL_DISABLED
	_wall.cull_mode = BaseMaterial3D.CULL_DISABLED
	_roof.cull_mode = BaseMaterial3D.CULL_DISABLED
	_marking.cull_mode = BaseMaterial3D.CULL_DISABLED
	_wall.vertex_color_use_as_albedo = true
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
	region_name = String(parsed.get("region","Unknown region"))
	bounds_m = Rect2()
	var extent: Variant = parsed.get("bounds_m")
	if extent is Array and extent.size() == 4:
		var start := Vector2(float(extent[0]),float(extent[1]))
		var end := Vector2(float(extent[2]),float(extent[3]))
		if start.is_finite() and end.is_finite() and end.x > start.x and end.y > start.y:
			bounds_m = Rect2(start,end-start)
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
	var markings := SurfaceTool.new()
	markings.begin(Mesh.PRIMITIVE_TRIANGLES)
	var marking_count: int = 0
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
			surface.set_uv((v + Vector2(tile)*chunk_size)/4.0)
			surface.add_vertex(Vector3(v.x,0.04,v.y))
			count += 1
		if float(road.get("width",5.0)) >= 6.5:
			var length: float = a.distance_to(b)
			var direction := (b-a).normalized()
			var lateral := direction.orthogonal()*0.07
			for offset in range(0,int(length),8):
				var from := a+direction*float(offset)
				var to := a+direction*minf(float(offset)+3.0,length)
				if from.distance_to(to)<0.2:
					continue
				for v in [from-lateral,to-lateral,from+lateral,from+lateral,to-lateral,to+lateral]:
					markings.set_normal(Vector3.UP)
					markings.add_vertex(Vector3(v.x,0.052,v.y))
					marking_count += 1
	var chunk := Node3D.new()
	chunk.position = Vector3(tile.x*chunk_size,0,tile.y*chunk_size)
	if count > 0:
		var roads := MeshInstance3D.new()
		roads.name = "Roads"
		roads.mesh = surface.commit()
		roads.material_override = _asphalt
		chunk.add_child(roads)
	if marking_count > 0:
		var lane_markings := MeshInstance3D.new()
		lane_markings.name = "LaneMarkings"
		lane_markings.mesh = markings.commit()
		lane_markings.material_override = _marking
		lane_markings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk.add_child(lane_markings)
	if data.get("buildings") is Array:
		_add_buildings(chunk,data["buildings"])
	if chunk.get_child_count() == 0:
		chunk.free()
		return null
	add_child(chunk)
	return chunk

func _add_buildings(chunk: Node3D, buildings: Array) -> void:
	var walls := SurfaceTool.new()
	var roofs := SurfaceTool.new()
	walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	roofs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count: int = 0
	for item in buildings:
		if not item is Dictionary or not item.get("footprint") is Array:
			continue
		var polygon := PackedVector2Array()
		for pair in item["footprint"]:
			if pair is Array and pair.size() == 2:
				var point := Vector2(float(pair[0]),float(pair[1]))
				if point.is_finite():
					polygon.append(point)
		if polygon.size() < 3:
			continue
		var indices := Geometry2D.triangulate_polygon(polygon)
		if indices.is_empty():
			continue
		var height: float = clampf(float(item.get("height",5.5)),2.5,100.0)
		var shades: Array[Color] = [Color("#ffffff"),Color("#d5c3a9"),Color("#cbc9c0"),Color("#b5aba0"),Color("#e1dbcf")]
		var shade: Color = shades[posmod(String(item.get("way","")).hash(),shades.size())]
		for index in indices:
			var point: Vector2 = polygon[index]
			roofs.set_normal(Vector3.UP)
			roofs.set_uv(point/4.0)
			roofs.add_vertex(Vector3(point.x,height,point.y))
		for i in polygon.size():
			var a: Vector2 = polygon[i]
			var b: Vector2 = polygon[(i+1)%polygon.size()]
			var normal2 := (b-a).orthogonal().normalized()
			var length: float = a.distance_to(b)
			var vertices := [Vector3(a.x,0,a.y),Vector3(b.x,0,b.y),Vector3(a.x,height,a.y),Vector3(a.x,height,a.y),Vector3(b.x,0,b.y),Vector3(b.x,height,b.y)]
			var uvs := [Vector2.ZERO,Vector2(length/3.0,0),Vector2(0,height/3.0),Vector2(0,height/3.0),Vector2(length/3.0,0),Vector2(length/3.0,height/3.0)]
			for j in vertices.size():
				walls.set_normal(Vector3(normal2.x,0,normal2.y))
				walls.set_color(shade)
				walls.set_uv(uvs[j])
				walls.add_vertex(vertices[j])
		count += 1
	if count == 0:
		return
	var wall_mesh := MeshInstance3D.new()
	wall_mesh.name = "BuildingWalls"
	wall_mesh.mesh = walls.commit()
	wall_mesh.material_override = _wall
	chunk.add_child(wall_mesh)
	wall_mesh.create_trimesh_collision()
	var roof_mesh := MeshInstance3D.new()
	roof_mesh.name = "BuildingRoofs"
	roof_mesh.mesh = roofs.commit()
	roof_mesh.material_override = _roof
	chunk.add_child(roof_mesh)

func building_mesh_count() -> int:
	var total: int = 0
	for chunk: Node3D in _loaded.values():
		if chunk.has_node("BuildingWalls"):
			total += 1
	return total

func keep_in_region(vehicle: DriverVehicle) -> bool:
	if not bounds_m.has_area():
		return false
	var position_xz := Vector2(vehicle.position.x,vehicle.position.z)
	var limit := bounds_m.grow(-5.0)
	var clamped := position_xz.clamp(limit.position,limit.end)
	if clamped.is_equal_approx(position_xz):
		return false
	vehicle.position.x = clamped.x
	vehicle.position.z = clamped.y
	vehicle.reset_drive()
	return true

func render_budget() -> Dictionary:
	var stats: Dictionary = {"tiles":_loaded.size(),"world_meshes":0,"triangles":0}
	for chunk: Node3D in _loaded.values():
		for child in chunk.get_children():
			if child is MeshInstance3D and child.mesh is ArrayMesh:
				stats["world_meshes"] += 1
				var mesh: ArrayMesh = child.mesh
				for i in mesh.get_surface_count():
					var indices: int = mesh.surface_get_array_index_len(i)
					stats["triangles"] += (indices if indices > 0 else mesh.surface_get_array_len(i))/3
	return stats
