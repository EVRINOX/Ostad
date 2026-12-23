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
var terrain := TerrainGrid.new()
var _bridges: Dictionary = {}
var _road_cache: Dictionary = {}
var _footprints: Dictionary = {}
var _pois: Dictionary = {}
var _rails: Dictionary = {}
var _packed_index: Dictionary = {}
var _clearance_index: Dictionary = {}
var controls: StreetControls
var _city_details: CityDetails
var _city_mode: bool = false
var _rail_mat: StandardMaterial3D = Geometry.material(Color.WHITE,0.82)
var _scenery: StreetScenery
var _shop: StandardMaterial3D = Geometry.textured_material(preload("res://assets/textures/shopfront.png"))
var _water_material: StandardMaterial3D = Geometry.material(Color("#547d80"),0.35)
var _ground_material: StandardMaterial3D = Geometry.textured_material(preload("res://assets/textures/ground.png"),0.95)
var _directory: String
var _available: Dictionary = {}
var _loaded: Dictionary = {}
var _asphalt: StandardMaterial3D = Geometry.textured_material(preload("res://assets/textures/road_albedo.jpg"),0.94)
var _paving: StandardMaterial3D = Geometry.textured_material(preload("res://assets/textures/paving_albedo.jpg"),0.93)
var _photo_wall: StandardMaterial3D = Geometry.textured_material(preload("res://assets/textures/painted_wall.jpg"))
var _brick: StandardMaterial3D = Geometry.textured_material(preload("res://assets/textures/weathered_brick.jpg"))
var _shutter: StandardMaterial3D = Geometry.textured_material(preload("res://assets/textures/shop_shutter.jpg"))
var _glass: StandardMaterial3D = Geometry.material(Color("#37454a"),0.38)
var _wall: StandardMaterial3D = Geometry.textured_material(preload("res://assets/textures/facade.png"))
var _marking: StandardMaterial3D = Geometry.material(Color("#b9b4a0"),0.98)
var _roof: StandardMaterial3D = Geometry.textured_material(preload("res://assets/textures/concrete.png"))

func _ready() -> void:
	_scenery = StreetScenery.new()
	add_child(_scenery)
	_city_details = CityDetails.new()
	add_child(_city_details)
	controls = StreetControls.new()
	add_child(controls)

func open_region(directory: String) -> bool:
	_shop.cull_mode = BaseMaterial3D.CULL_DISABLED
	_asphalt.cull_mode = BaseMaterial3D.CULL_DISABLED
	_asphalt.normal_enabled = true
	_asphalt.normal_texture = preload("res://assets/textures/road_normal.jpg")
	_asphalt.normal_scale = 0.48
	_paving.cull_mode = BaseMaterial3D.CULL_DISABLED
	_wall.cull_mode = BaseMaterial3D.CULL_DISABLED
	_roof.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ground_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_water_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_marking.cull_mode = BaseMaterial3D.CULL_DISABLED
	_wall.vertex_color_use_as_albedo = true
	for mat in [_photo_wall,_brick,_shutter,_glass]:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.vertex_color_use_as_albedo = true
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
	_bridges.clear()
	_road_cache.clear()
	_footprints.clear()
	_pois.clear()
	_rails.clear()
	_packed_index.clear()
	_clearance_index.clear()
	controls.open(directory)
	_city_mode = false
	_city_details.reset()
	if _scenery != null:
		_scenery.reset()
	_available.clear()
	chunk_size = size
	_directory = directory
	if parsed.get("packed_tiles") is String:
		var index: Variant = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(parsed["packed_tiles"])))
		if not index is Dictionary:
			return false
		_packed_index = index
		_city_mode = true
		var patch_path := directory.path_join("building_clearance_index.json")
		if FileAccess.file_exists(patch_path):
			var patches: Variant = JSON.parse_string(FileAccess.get_file_as_string(patch_path))
			if patches is Dictionary:
				_clearance_index = patches.get("index",{})
	_rail_mat.vertex_color_use_as_albedo = true
	_rail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	attribution = String(parsed.get("attribution",""))
	if terrain.open(directory.path_join("elevation.json")):
		attribution += "\nElevation: Mapzen / AWS Terrain Tiles (SRTM)"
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
			if _available.has(filename) or (terrain.available() and bounds_m.intersects(Rect2(Vector2(tile)*chunk_size,Vector2.ONE*chunk_size))):
				wanted[tile] = filename
	for tile in _loaded.keys():
		if not wanted.has(tile):
			_loaded[tile].process_mode = Node.PROCESS_MODE_DISABLED
			remove_child(_loaded[tile])
			_loaded[tile].queue_free()
			_loaded.erase(tile)
			_bridges.erase(tile)
			_road_cache.erase(tile)
			_footprints.erase(tile)
			_pois.erase(tile)
			_rails.erase(tile)
	for tile in wanted:
		if not _loaded.has(tile):
			var node := _build_chunk(tile,wanted[tile])
			if node != null:
				_loaded[tile] = node
	refresh_scenery(region_position)

func refresh_scenery(center: Vector2) -> void:
	_city_details.driver_position = center
	if _scenery == null or _scenery._center.distance_to(center) < 65.0:
		return
	var footprints: Array = []
	for values: Array in _footprints.values():
		for polygon: PackedVector2Array in values:
			if not polygon.is_empty() and polygon[0].distance_to(center)<230:
				footprints.append(polygon)
	var roads: Array[Dictionary] = []
	for road in active_roads():
		if Geometry2D.get_closest_point_to_segment(center,road["a"],road["b"]).distance_to(center)<210:
			roads.append(road)
	_scenery.refresh(center,roads,footprints,terrain,bounds_m)
	if _city_mode:
		var poi: Array = []
		for points in _pois.values():
			poi.append_array(points)
		_city_details.refresh(center,roads,footprints,poi,terrain,_scenery)
		controls.refresh(center,roads,footprints,terrain,_scenery)

func loaded_count() -> int:
	return _loaded.size()

func _read_tile(filename: String) -> Variant:
	if _packed_index.has(filename):
		var entry: Array = _packed_index[filename]
		if entry.size() != 4 or int(entry[2]) <= 0 or int(entry[3]) > 8_000_000:
			return null
		var file := FileAccess.open(_directory.path_join("tiles_%03d.bin" % int(entry[0])),FileAccess.READ)
		if file == null or int(entry[1])+int(entry[2]) > file.get_length():
			return null
		file.seek(int(entry[1]))
		var bytes := file.get_buffer(int(entry[2])).decompress(int(entry[3]),FileAccess.COMPRESSION_DEFLATE)
		return JSON.parse_string(bytes.get_string_from_utf8()) if not bytes.is_empty() else null
	var path := _directory.path_join(filename)
	return JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else {"roads":[],"buildings":[]}

func _clear_buildings(filename: String, buildings: Array) -> Array:
	if not _clearance_index.has(filename):
		return buildings
	var entry: Array = _clearance_index[filename]
	var file := FileAccess.open(_directory.path_join("clearance_%03d.bin" % int(entry[0])),FileAccess.READ)
	if file == null or int(entry[1])+int(entry[2]) > file.get_length():
		return buildings
	file.seek(int(entry[1]))
	var bytes := file.get_buffer(int(entry[2])).decompress(int(entry[3]),FileAccess.COMPRESSION_DEFLATE)
	var patches: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not patches is Dictionary:
		return buildings
	var result: Array = []
	for building in buildings:
		var key := String(building.get("way",""))
		if not patches.has(key):
			result.append(building)
			continue
		for ring in patches[key]:
			var part: Dictionary = building.duplicate()
			part["footprint"] = ring
			result.append(part)
	return result

func _build_chunk(tile: Vector2i, filename: String) -> Node3D:
	var data: Variant = _read_tile(filename)
	if not data is Dictionary or not data.get("roads") is Array:
		return null
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count: int = 0
	var sidewalks := SurfaceTool.new()
	sidewalks.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sidewalk_count: int = 0
	var markings := SurfaceTool.new()
	markings.begin(Mesh.PRIMITIVE_TRIANGLES)
	var marking_count: int = 0
	var bridge_surface := SurfaceTool.new()
	bridge_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bridge_count: int = 0
	var tile_origin := Vector2(tile)*chunk_size
	_bridges[tile] = []
	_road_cache[tile] = []
	_pois[tile] = []
	_rails[tile] = []
	for item in data.get("pois",[]):
		if item.get("p") is Array and item["p"].size() == 2:
			_pois[tile].append({"id":item["id"],"p":Vector2(float(item["p"][0]),float(item["p"][1]))+tile_origin,
				"kind":item["kind"],"name":item["name"],"bn":item.get("bn","")})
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
		_road_cache[tile].append({"a":a+tile_origin,"b":b+tile_origin,
			"width":side.length()*2.0,"oneway":String(road.get("oneway","unknown")),
			"class":String(road.get("class","residential")),"bridge":bool(road.get("bridge",false)),
			"name":String(road.get("name",""))})
		var offset: Array = road.get("deck_offset",[0.0,0.0])
		var bridge: bool = bool(road.get("bridge",false))
		if bridge:
			_bridges[tile].append({"a":a+tile_origin,"b":b+tile_origin,"width":side.length(),"offset":offset})
		var parts: int = maxi(1,ceili(a.distance_to(b)/(10.0 if _city_mode and not bridge else 5.0))) if terrain.available() or bridge else 1
		for part in parts:
			var t0: float = float(part)/parts
			var t1: float = float(part+1)/parts
			var p0 := a.lerp(b,t0)
			var p1 := a.lerp(b,t1)
			var h0: float = lerpf(float(offset[0]),float(offset[1]),t0)
			var h1: float = lerpf(float(offset[0]),float(offset[1]),t1)
			var vertices: Array[Vector2] = [p0-side,p1-side,p0+side,p0+side,p1-side,p1+side]
			for i in vertices.size():
				var v: Vector2 = vertices[i]
				surface.set_normal(Vector3.UP)
				surface.set_uv((v+tile_origin)/3.0)
				surface.add_vertex(Vector3(v.x,terrain.height_at(v+tile_origin)+0.16+(h1 if i in [1,4,5] else h0),v.y))
				count += 1
			if not bridge and road.get("class") in ["secondary","primary","tertiary"] and side.length()>=2.8:
				for sign_value in [-1.0,1.0]:
					var inner := side*float(sign_value)
					var outer := inner+inner.normalized()*1.1
					for v: Vector2 in [p0+inner,p1+inner,p0+outer,p0+outer,p1+inner,p1+outer]:
						sidewalks.set_normal(Vector3.UP)
						sidewalks.set_uv((v+tile_origin)/1.8)
						sidewalks.add_vertex(Vector3(v.x,terrain.height_at(v+tile_origin)+0.28,v.y))
						sidewalk_count += 1
					# The raised edge is visual only; do not put collision barriers across mapped intersections.
					var v0 := p0+inner
					var v1 := p1+inner
					var curb0 := Vector3(v0.x,terrain.height_at(v0+tile_origin)+0.16,v0.y)
					var curb1 := Vector3(v1.x,terrain.height_at(v1+tile_origin)+0.16,v1.y)
					var n := -inner.normalized()
					for v: Vector3 in [curb0,curb1,curb0+Vector3.UP*0.12,curb0+Vector3.UP*0.12,curb1,curb1+Vector3.UP*0.12]:
						sidewalks.set_normal(Vector3(n.x,0,n.y))
						sidewalks.set_uv(Vector2(v.x+v.z,v.y)/1.8)
						sidewalks.add_vertex(v)
						sidewalk_count += 1
			if bridge:
				for sign in [-1.0,1.0]:
					var left := p0+side*float(sign)
					var right := p1+side*float(sign)
					var l := Vector3(left.x,terrain.height_at(left+tile_origin)+h0-0.35,left.y)
					var r := Vector3(right.x,terrain.height_at(right+tile_origin)+h1-0.35,right.y)
					for vertex: Vector3 in [l,r,l+Vector3.UP*1.25,l+Vector3.UP*1.25,r,r+Vector3.UP*1.25]:
						bridge_surface.set_normal(Vector3(side.normalized().x,0,side.normalized().y)*float(sign))
						bridge_surface.set_uv(Vector2(vertex.x,vertex.y)/2.0)
						bridge_surface.add_vertex(vertex)
						bridge_count += 1
		if bridge and absf(b.y-a.y) > 0.01:
			var low_z: float = minf(a.y,b.y)+tile_origin.y
			var high_z: float = maxf(a.y,b.y)+tile_origin.y
			for pier in range(ceili(low_z/100.0),ceili(high_z/100.0)):
				var t: float = (float(pier)*100.0-tile_origin.y-a.y)/(b.y-a.y)
				var lift: float = lerpf(float(offset[0]),float(offset[1]),t)
				if lift > 4.0:
					var point := a.lerp(b,t)
					bridge_count += _bridge_pier(bridge_surface,point,terrain.height_at(point+tile_origin),lift)
		if float(road.get("width",5.0)) >= 6.5:
			var length: float = a.distance_to(b)
			var direction := (b-a).normalized()
			var lateral := direction.orthogonal()*0.07
			for dash in range(0,int(length),8):
				var from := a+direction*float(dash)
				var to := a+direction*minf(float(dash)+3.0,length)
				if from.distance_to(to)<0.2:
					continue
				for v in [from-lateral,to-lateral,from+lateral,from+lateral,to-lateral,to+lateral]:
					markings.set_normal(Vector3.UP)
					var along: float = clampf((v-a).dot(direction)/length,0.0,1.0)
					markings.add_vertex(Vector3(v.x,terrain.height_at(v+tile_origin)+0.18+lerpf(float(offset[0]),float(offset[1]),along),v.y))
					marking_count += 1
	var chunk := Node3D.new()
	chunk.position = Vector3(tile.x*chunk_size,0,tile.y*chunk_size)
	if terrain.available():
		var ground := MeshInstance3D.new()
		ground.name = "Terrain"
		ground.mesh = terrain.build_mesh(tile_origin,chunk_size)
		ground.material_override = _ground_material
		ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if ground.mesh != null:
			chunk.add_child(ground)
		else:
			ground.free()
		if not terrain.water_rows.is_empty():
			var water_mesh: ArrayMesh = terrain.build_mesh(tile_origin,chunk_size,true)
			if water_mesh != null:
				var water := MeshInstance3D.new()
				water.name = "Water"
				water.mesh = water_mesh
				water.material_override = _water_material
				water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				chunk.add_child(water)
	if bridge_count > 0:
		var deck := MeshInstance3D.new()
		deck.name = "BridgeEdges"
		bridge_surface.index()
		deck.mesh = bridge_surface.commit()
		deck.material_override = _roof
		chunk.add_child(deck)
		deck.create_trimesh_collision()
	if count > 0:
		var roads := MeshInstance3D.new()
		roads.name = "Roads"
		surface.generate_tangents()
		surface.index()
		roads.mesh = surface.commit()
		roads.material_override = _asphalt
		chunk.add_child(roads)
	if sidewalk_count > 0:
		var sidewalk := MeshInstance3D.new()
		sidewalk.name = "Sidewalks"
		sidewalks.index()
		sidewalk.mesh = sidewalks.commit()
		sidewalk.material_override = _paving
		sidewalk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk.add_child(sidewalk)
	if marking_count > 0:
		var lane_markings := MeshInstance3D.new()
		lane_markings.name = "LaneMarkings"
		markings.index()
		lane_markings.mesh = markings.commit()
		lane_markings.material_override = _marking
		lane_markings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk.add_child(lane_markings)
	if data.get("buildings") is Array:
		_add_buildings(chunk,_clear_buildings(filename,data["buildings"]))
	if data.get("water") is Array and not data["water"].is_empty():
		_add_water(chunk,data["water"],tile_origin)
	if data.get("rails") is Array and not data["rails"].is_empty():
		_add_railway(chunk,data["rails"],tile_origin,tile)
	if chunk.get_child_count() == 0:
		chunk.free()
		return null
	add_child(chunk)
	return chunk

func _add_water(chunk: Node3D, features: Array, origin: Vector2) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count: int = 0
	for feature in features:
		var polygon := PackedVector2Array()
		for pair in feature.get("footprint",[]):
			polygon.append(Vector2(float(pair[0]),float(pair[1])))
		var indices := Geometry2D.triangulate_polygon(polygon)
		for i in indices:
			var point := polygon[i]
			surface.set_normal(Vector3.UP)
			surface.add_vertex(Vector3(point.x,terrain.height_at(point+origin)+0.08,point.y))
			count += 1
	if count > 0:
		surface.index()
		var mesh := MeshInstance3D.new()
		mesh.name = "MappedWater"
		mesh.mesh = surface.commit()
		mesh.material_override = _water_material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk.add_child(mesh)

func _add_buildings(chunk: Node3D, buildings: Array) -> void:
	var walls := SurfaceTool.new()
	var roofs := SurfaceTool.new()
	var shops := SurfaceTool.new()
	var brick := SurfaceTool.new()
	brick.begin(Mesh.PRIMITIVE_TRIANGLES)
	var glass := SurfaceTool.new()
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var brick_count: int = 0
	var glass_count: int = 0
	var wall_count: int = 0
	shops.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shop_count: int = 0
	var tile_origin := Vector2(chunk.position.x,chunk.position.z)
	var tile := Vector2i((tile_origin/chunk_size).round())
	_footprints[tile] = []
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
		var world_polygon := PackedVector2Array()
		for point in polygon:
			world_polygon.append(point+tile_origin)
		_footprints[tile].append(world_polygon)
		var base: float = terrain.height_at(polygon[0]+Vector2(chunk.position.x,chunk.position.z))
		var shades: Array[Color] = [Color("#ffffff"),Color("#d5c3a9"),Color("#cbc9c0"),Color("#b5aba0"),Color("#e1dbcf")]
		var shade: Color = shades[posmod(String(item.get("way","")).hash(),shades.size())]
		for index in indices:
			var point: Vector2 = polygon[index]
			roofs.set_normal(Vector3.UP)
			roofs.set_uv(point/4.0)
			roofs.add_vertex(Vector3(point.x,base+height,point.y))
		var clockwise: bool = Geometry2D.is_polygon_clockwise(polygon)
		for i in polygon.size():
			var a: Vector2 = polygon[i]
			var b: Vector2 = polygon[(i+1)%polygon.size()]
			var normal2 := (b-a).orthogonal().normalized() * (1.0 if not clockwise else -1.0)
			var length: float = a.distance_to(b)
			var commercial: bool = false
			if _city_mode:
				commercial = length >= 2.8 and height>=3.0 and (item.has("shop") or item.get("type") in ["retail","commercial"])
			elif length >= 2.8 and height>=3.0 and posmod(String(item.get("way","")).hash(),3) != 0:
				var mid := (a+b)*0.5+tile_origin
				for road: Dictionary in _road_cache.get(tile,[]):
					if road["class"] in ["secondary","primary","tertiary"] and Geometry2D.get_closest_point_to_segment(mid,road["a"],road["b"]).distance_to(mid) < 18.0:
						commercial = true
						break
			var lower: float = minf(height,3.0) if commercial else 0.0
			if commercial:
				_add_facade(shops,a,b,base,base+lower,length/5.0,1.0,normal2,Color.WHITE)
				shop_count += 6
			if height > lower:
				var use_brick := _city_mode and posmod(String(item.get("way","")).hash(),5)==0
				var target := brick if use_brick else walls
				_add_facade(target,a,b,base+lower,base+height,length/2.5,(height-lower)/2.5,normal2,shade)
				if use_brick:
					brick_count+=6
				else:
					wall_count+=6
				# Original architectural modules over photographic surfaces, not baked AI facade patterns.
				if _city_mode and length>2.6 and height-lower>=2.8 and item.get("type") not in ["shed","garage","warehouse"]:
					var columns := mini(10,maxi(1,floori(length/2.8)))
					var floors := mini(12,floori((height-lower)/2.8))
					for floor_index in floors:
						for column in columns:
							var u := (float(column)+.5)/columns
							var middle := a.lerp(b,u)+normal2*.035
							var half_width := (b-a).normalized()*minf(.65,length/columns*.29)
							var bottom := base+lower+float(floor_index)*2.8+.85
							_add_facade(glass,middle-half_width,middle+half_width,bottom,minf(base+height-.15,bottom+1.18),1,1,normal2,Color.WHITE)
							glass_count+=6
		count += 1
	if count == 0:
		return
	var wall_mesh := MeshInstance3D.new()
	wall_mesh.name = "BuildingWalls"
	var combined := ArrayMesh.new()
	if wall_count>0:
		walls.index()
		walls.set_material(_photo_wall if _city_mode else _wall)
		walls.commit(combined)
	if brick_count>0:
		brick.index()
		brick.set_material(_brick)
		brick.commit(combined)
	wall_mesh.mesh = combined
	if shop_count > 0:
		shops.index()
		shops.set_material(_shutter if _city_mode else _shop)
		shops.commit(wall_mesh.mesh)
	chunk.add_child(wall_mesh)
	wall_mesh.create_trimesh_collision()
	# Decorative window panes never participate in the physics mesh.
	if glass_count>0:
		glass.index()
		var windows := MeshInstance3D.new()
		windows.name = "FacadeWindows"
		windows.mesh = glass.commit()
		windows.material_override = _glass
		windows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		windows.visibility_range_end = 170.0
		chunk.add_child(windows)
	var roof_mesh := MeshInstance3D.new()
	roof_mesh.name = "BuildingRoofs"
	roofs.index()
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
	var stats: Dictionary = {"tiles":_loaded.size(),"world_meshes":0,"triangles":0,"vertices":0}
	for chunk: Node3D in _loaded.values():
		for child in chunk.get_children():
			if child is MeshInstance3D and child.mesh is ArrayMesh:
				stats["world_meshes"] += 1
				var mesh: ArrayMesh = child.mesh
				for i in mesh.get_surface_count():
					var indices: int = mesh.surface_get_array_index_len(i)
					stats["vertices"] += mesh.surface_get_array_len(i)
					stats["triangles"] += (indices if indices > 0 else mesh.surface_get_array_len(i))/3
	return stats

func surface_height(xz: Vector2) -> float:
	var ground: float = terrain.height_at(xz)
	var nearest: float = INF
	var lift: float = 0.0
	var cell := Vector2i((xz/chunk_size).floor())
	var local: Vector2 = xz-Vector2(cell)*chunk_size
	var nearby: Array[Vector2i] = [cell]
	for dx in [-1,0,1]:
		for dz in [-1,0,1]:
			if dx == 0 and dz == 0:
				continue
			if (dx == -1 and local.x > 16.0) or (dx == 1 and local.x < chunk_size-16.0) or (dz == -1 and local.y > 16.0) or (dz == 1 and local.y < chunk_size-16.0):
				continue
			nearby.append(cell+Vector2i(dx,dz))
	for tile in nearby:
		for road: Dictionary in _bridges.get(tile,[]):
			var a: Vector2 = road["a"]
			var b: Vector2 = road["b"]
			var point := Geometry2D.get_closest_point_to_segment(xz,a,b)
			var dist: float = point.distance_to(xz)
			if dist <= float(road["width"])+0.3 and dist < nearest:
				nearest = dist
				lift = lerpf(float(road["offset"][0]),float(road["offset"][1]),a.distance_to(point)/a.distance_to(b))
	return ground+lift+0.16 if terrain.available() or nearest < INF else ground


func can_drive_at(xz: Vector2) -> bool:
	return not terrain.is_water(xz) or surface_height(xz)-terrain.height_at(xz) > 0.5

func active_roads() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for roads: Array in _road_cache.values():
		for road: Dictionary in roads:
			result.append(road)
	return result

func _bridge_pier(surface: SurfaceTool, point: Vector2, base: float, height: float) -> int:
	var corners: Array[Vector2] = [Vector2(-1.1,-1.1),Vector2(1.1,-1.1),Vector2(1.1,1.1),Vector2(-1.1,1.1)]
	for i in corners.size():
		var a := point+corners[i]
		var b := point+corners[(i+1)%corners.size()]
		var normal := (b-a).orthogonal().normalized()
		for v: Vector3 in [Vector3(a.x,base,a.y),Vector3(b.x,base,b.y),Vector3(a.x,base+height,a.y),
				Vector3(a.x,base+height,a.y),Vector3(b.x,base,b.y),Vector3(b.x,base+height,b.y)]:
			surface.set_normal(Vector3(normal.x,0.0,normal.y))
			surface.set_uv(Vector2(v.x,v.y)/3.0)
			surface.add_vertex(v)
	return 24

func _add_facade(surface: SurfaceTool, a: Vector2, b: Vector2, low: float, high: float, u: float, v: float, normal: Vector2, shade: Color) -> void:
	var points := [Vector3(a.x,low,a.y),Vector3(b.x,low,b.y),Vector3(a.x,high,a.y),Vector3(a.x,high,a.y),Vector3(b.x,low,b.y),Vector3(b.x,high,b.y)]
	var uv := [Vector2(0,v),Vector2(u,v),Vector2.ZERO,Vector2.ZERO,Vector2(u,v),Vector2(u,0)]
	for i in points.size():
		surface.set_normal(Vector3(normal.x,0,normal.y))
		surface.set_color(shade)
		surface.set_uv(uv[i])
		surface.add_vertex(points[i])

func _add_railway(chunk: Node3D, rails: Array, origin: Vector2, tile: Vector2i) -> void:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count: int = 0
	for rail in rails:
		var a := Vector2(float(rail["a"][0]),float(rail["a"][1]))
		var b := Vector2(float(rail["b"][0]),float(rail["b"][1]))
		if a.distance_to(b)<0.1:
			continue
		var h: float = float(rail["height"])
		_rails[tile].append({"a":a+origin,"b":b+origin,"height":h})
		var length: float = a.distance_to(b)
		var mid := (a+b)*0.5
		var level: float = terrain.height_at(mid+origin)+h
		var along := (b-a).normalized()
		var side := along.orthogonal()
		# OSM gives the guideway alignment, not engineering dimensions.
		_rail_box(mesh,mid,along,3.2,length,level-0.9,level,Color("#bdbbb0"))
		for sign_value in [-1.0,1.0]:
			_rail_box(mesh,mid+side*float(sign_value)*0.72,along,0.12,length,level,level+0.12,Color("#51565b"))
			_rail_box(mesh,mid+side*float(sign_value)*1.42,along,0.22,length,level,level+0.6,Color("#989d9b"))
		# Global spacing prevents a pier on every short OSM segment.
		var axis: int = 0 if absf(along.x)>absf(along.y) else 1
		var low: float = minf(a[axis],b[axis])+origin[axis]
		var high: float = maxf(a[axis],b[axis])+origin[axis]
		for n in range(ceili(low/45.0),ceili(high/45.0)):
			var t: float = (n*45.0-origin[axis]-a[axis])/(b[axis]-a[axis])
			var p := a.lerp(b,t)
			_rail_box(mesh,p,along,1.4,1.6,terrain.height_at(p+origin),level-0.9,Color("#a3a29b"))
		count += 1
	if count == 0:
		return
	var node := MeshInstance3D.new()
	node.name = "ElevatedRail"
	mesh.index()
	node.mesh = mesh.commit()
	node.material_override = _rail_mat
	chunk.add_child(node)

func _rail_box(mesh: SurfaceTool, center: Vector2, along: Vector2, width: float, length: float, lo: float, hi: float, tint: Color) -> void:
	if hi <= lo:
		return
	var side := along.orthogonal()*width*0.5
	var half := along*length*0.5
	var p: Array[Vector2] = [center-half-side,center+half-side,center+half+side,center-half+side]
	mesh.set_color(tint)
	mesh.set_normal(Vector3.UP)
	for i in [0,1,2,0,2,3]:
		mesh.add_vertex(Vector3(p[i].x,hi,p[i].y))
	for i in 4:
		var a := p[i]
		var b := p[(i+1)%4]
		var n := (b-a).orthogonal().normalized()
		mesh.set_normal(Vector3(n.x,0,n.y))
		for v in [Vector3(a.x,lo,a.y),Vector3(b.x,lo,b.y),Vector3(a.x,hi,a.y),Vector3(a.x,hi,a.y),Vector3(b.x,lo,b.y),Vector3(b.x,hi,b.y)]:
			mesh.add_vertex(v)
