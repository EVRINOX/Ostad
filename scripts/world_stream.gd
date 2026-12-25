class_name WorldStream
extends Node3D

signal tiles_changed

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
var _water_material: StandardMaterial3D = Geometry.material(Color("#547d80"),0.35)
var _ground_material: StandardMaterial3D = _tinted(preload("res://assets/textures/ground.png"),0.95)
var _directory: String
var _available: Dictionary = {}
var _loaded: Dictionary = {}
var _asphalt: StandardMaterial3D = Geometry.textured_material(preload("res://assets/textures/road_albedo.jpg"),0.94)
var _paving: StandardMaterial3D = _tinted(preload("res://assets/textures/paving_albedo.jpg"),0.93)
var _marking: StandardMaterial3D = Geometry.material(Color("#b7b4a8"),0.98)
var _kerb: StandardMaterial3D = _tinted(preload("res://assets/textures/kerb_paint.jpg"),0.9)
var _planting: StandardMaterial3D = Geometry.textured_material(preload("res://assets/textures/ground_dust.jpg"),0.98)
var _dust: StandardMaterial3D = _tinted(preload("res://assets/textures/ground_dust.jpg"),0.97)
var _roof: StandardMaterial3D = _tinted(preload("res://assets/textures/concrete.png"))
var _plain: StandardMaterial3D = _tinted(preload("res://assets/textures/wall_plaster.jpg"))
var _plaster: ShaderMaterial = _front("facade_plaster")
var _brick: ShaderMaterial = _front("facade_brick")
var _office: ShaderMaterial = _front("facade_office")
var _shops: ShaderMaterial = _front("shop_bays",Vector2(14.0,10.8),Vector2(4,3),0.8)
var _apartment: ShaderMaterial = _front("facade_apartment")
var _school: ShaderMaterial = _front("facade_school")
var _mosque: ShaderMaterial = _front("facade_mosque")
var _signs: StandardMaterial3D = _tinted(preload("res://assets/textures/landmark_signs.jpg"))
var _hospital: ShaderMaterial = _front("facade_hospital")
var _heap: StandardMaterial3D = _tinted(preload("res://assets/textures/litter_heap.jpg"),0.95)
var _litter: StandardMaterial3D = _tinted(preload("res://assets/textures/litter.png"),0.95)
var _rail_steel: StandardMaterial3D = _tinted(preload("res://assets/textures/balcony_rail.png"),0.7)
var _tank: StandardMaterial3D = Geometry.material(Color("#1d1f20"),0.6)
# Parsed tiles are kept one ring beyond the visible ones so geometry matches across seams.
var _tile_data: Dictionary = {}
var _network := RoadNetwork.new()
var _islands: Dictionary = {}
var _queue: Array[Vector2i] = []
# Tiles whose streets are up but whose buildings are still to come: tile -> [chunk, StreetMesher].
var _unfinished: Dictionary = {}
var _solids: Dictionary = {}
var _walkways: Dictionary = {}
var _infill: Dictionary = {}
var _deck_heights: Dictionary = {}
# Per tile: speed breakers, rubbish skips, charging forecourts and slim posts.
var _bumps: Dictionary = {}
var _dumps: Dictionary = {}
var _stations: Dictionary = {}
var _slim_posts: Dictionary = {}

static func _tinted(texture: Texture2D, roughness: float = 0.92) -> StandardMaterial3D:
	var mat := Geometry.textured_material(texture,roughness)
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.metallic_specular = 0.12
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat

static func _front(sheet: String, metres := Vector2(6,6), cells := Vector2(2,2), lit: float = 0.42) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/facade.gdshader")
	mat.set_shader_parameter("albedo_map",load("res://assets/textures/%s.jpg" % sheet))
	mat.set_shader_parameter("relief_map",load("res://assets/textures/%s_relief.png" % sheet))
	mat.set_shader_parameter("metres",metres)
	mat.set_shader_parameter("cells",cells)
	mat.set_shader_parameter("lit_share",lit)
	if sheet == "shop_bays":
		mat.set_shader_parameter("stain",0.1)
	return mat

func set_daylight(dark: float, season: int) -> void:
	_signs.emission_energy_multiplier = dark*0.75
	_planting.albedo_color = Color("#a39a68") if season == DayCycle.WINTER else Color("#7f9c4c")
	if _scenery != null:
		_scenery.set_dark(dark)

func _ready() -> void:
	_scenery = StreetScenery.new()
	add_child(_scenery)
	_city_details = CityDetails.new()
	add_child(_city_details)
	controls = StreetControls.new()
	add_child(controls)

func open_region(directory: String) -> bool:
	_asphalt.cull_mode = BaseMaterial3D.CULL_DISABLED
	_asphalt.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_asphalt.normal_enabled = true
	_asphalt.metallic_specular = 0.08
	_asphalt.albedo_color = Color("#c4c6ca")
	_marking.metallic_specular = 0.1
	_asphalt.normal_texture = preload("res://assets/textures/road_normal.jpg")
	_asphalt.normal_scale = 0.48
	_water_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_marking.cull_mode = BaseMaterial3D.CULL_DISABLED
	_signs.emission_enabled = true
	_signs.emission_texture = _signs.albedo_texture
	_signs.emission_energy_multiplier = 0.0
	_rail_steel.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_rail_steel.alpha_scissor_threshold = 0.4
	_planting.metallic_specular = 0.05
	_dust.albedo_color = Color("#cfc8bb")
	_dust.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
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
	_islands.clear()
	_tile_data.clear()
	_network.clear()
	_queue.clear()
	_unfinished.clear()
	_solids.clear()
	_walkways.clear()
	_infill.clear()
	_deck_heights.clear()
	for store: Dictionary in [_bumps,_dumps,_stations,_slim_posts]:
		store.clear()
	_litter.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_litter.alpha_scissor_threshold = 0.5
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
		var decks_path := directory.path_join("deck_heights.json")
		if FileAccess.file_exists(decks_path):
			var decks: Variant = JSON.parse_string(FileAccess.get_file_as_string(decks_path))
			if decks is Dictionary:
				_deck_heights = decks.get("tiles",{})
		var plots_path := directory.path_join("infill_index.json")
		if FileAccess.file_exists(plots_path):
			var plots: Variant = JSON.parse_string(FileAccess.get_file_as_string(plots_path))
			if plots is Dictionary and int(plots.get("record_bytes",0)) == 10:
				_infill = plots.get("index",{})
	_rail_mat.vertex_color_use_as_albedo = true
	_rail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ground_material.albedo_texture = preload("res://assets/textures/ground_dust.jpg") if _city_mode else preload("res://assets/textures/ground.png")
	# SRTM samples include rooftops and noise; Dhaka's streets are nearly flat.
	terrain.smoothing = 3 if _city_mode else 0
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

func update_center(region_position: Vector2, spread: bool = false) -> void:
	var center := Vector2i(floori(region_position.x / chunk_size),floori(region_position.y / chunk_size))
	var wanted: Dictionary = {}
	for dx in range(-VIEW_RADIUS,VIEW_RADIUS+1):
		for dz in range(-VIEW_RADIUS,VIEW_RADIUS+1):
			var tile := center + Vector2i(dx,dz)
			if _exists(tile):
				wanted[tile] = _filename(tile)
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
			_islands.erase(tile)
			_solids.erase(tile)
			_walkways.erase(tile)
			_unfinished.erase(tile)
			for store: Dictionary in [_bumps,_dumps,_stations,_slim_posts]:
				store.erase(tile)
	for tile: Vector2i in _tile_data.keys():
		if maxi(absi(tile.x-center.x),absi(tile.y-center.y)) > VIEW_RADIUS+1:
			_tile_data.erase(tile)
			_network.remove_tile(tile)
	_queue.clear()
	for tile: Vector2i in wanted:
		if not _loaded.has(tile):
			_queue.append(tile)
	# While driving, new tiles appear a full tile ahead, so one per frame is soon enough.
	if not spread or not _loaded.has(center):
		while not _queue.is_empty():
			_build_next()
		for tile: Vector2i in _unfinished.keys():
			_finish(tile)
	refresh_scenery(region_position)

func _filename(tile: Vector2i) -> String:
	return "%d_%d.json" % [tile.x,tile.y]

func _exists(tile: Vector2i) -> bool:
	return _available.has(_filename(tile)) or (terrain.available() and bounds_m.intersects(Rect2(Vector2(tile)*chunk_size,Vector2.ONE*chunk_size)))

func _build_next() -> void:
	var tile: Vector2i = _queue.pop_front()
	var node := _build_chunk(tile)
	if node != null:
		_loaded[tile] = node

func _finish(tile: Vector2i) -> void:
	var chunk: Node3D = _unfinished[tile][0]
	var streets: StreetMesher = _unfinished[tile][1]
	_unfinished.erase(tile)
	var buildings: Variant = _tile_data.get(tile,{}).get("buildings")
	_add_buildings(chunk,_clear_buildings(_filename(tile),buildings) if buildings is Array else [])
	streets.add_heaps(is_open)
	_dumps[tile] = streets.dumps
	if not streets.heap.empty():
		var mesh := ArrayMesh.new()
		streets.heap.commit(mesh,_heap)
		var pile := MeshInstance3D.new()
		pile.name = "RubbishHeaps"
		pile.mesh = mesh
		chunk.add_child(pile)
	_walkways[tile] = streets.walkways(func(point: Vector2): return is_open(point,0.32))

func _process(_delta: float) -> void:
	if not _unfinished.is_empty():
		_finish(_unfinished.keys()[0])
		if _queue.is_empty() and _unfinished.is_empty() and _scenery != null:
			_scenery.stale = true
		tiles_changed.emit()
		return
	if _queue.is_empty():
		return
	# Parse at most one missing neighbour per frame, then build; both are tens of milliseconds on a phone.
	for near in _neighbourhood(_queue[0]):
		if not _tile_data.has(near) and _exists(near):
			_load_data(near)
			return
	_build_next()
	tiles_changed.emit()

func _neighbourhood(tile: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for dx in [-1,0,1]:
		for dz in [-1,0,1]:
			result.append(tile+Vector2i(dx,dz))
	return result

func _load_data(tile: Vector2i) -> void:
	if _tile_data.has(tile) or not _exists(tile):
		return
	var data: Variant = _read_tile(_filename(tile))
	_tile_data[tile] = data if data is Dictionary else {}
	var items: Variant = _tile_data[tile].get("roads")
	if items is Array:
		# One continuous profile per flyover; see tools/build_deck_heights.py.
		var heights: Dictionary = _deck_heights.get(_filename(tile),{})
		for index: String in heights:
			items[int(index)]["deck_offset"] = heights[index]
	_network.add_tile(tile,items if items is Array else [],Vector2(tile)*chunk_size)

func refresh_scenery(center: Vector2) -> void:
	_city_details.driver_position = center
	if _scenery == null or (not _scenery.stale and _scenery._center.distance_to(center) < 65.0):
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
	_scenery.refresh(center,roads,footprints,terrain,bounds_m,active_islands())
	_scenery.place_skips(center,gather("_dumps"),terrain)
	if _city_mode:
		var poi: Array = []
		for points in _pois.values():
			poi.append_array(points)
		_city_details.refresh(center,roads,footprints,poi,terrain,_scenery)
		controls.refresh(center,roads,footprints,terrain,_scenery)
		_city_details.crowd.rebuild(self,center,_scenery.posts()+controls.posts()+_loose_posts())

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

func _build_chunk(tile: Vector2i) -> Node3D:
	for near in _neighbourhood(tile):
		_load_data(near)
	var data: Dictionary = _tile_data.get(tile,{})
	if not data.get("roads") is Array:
		return null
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
	var chunk := Node3D.new()
	chunk.position = Vector3(tile.x*chunk_size,0,tile.y*chunk_size)
	if terrain.available():
		var ground := MeshInstance3D.new()
		ground.name = "Terrain"
		ground.mesh = terrain.build_mesh(tile_origin,chunk_size,false,_city_mode)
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
	var streets := _add_streets(chunk,tile,tile_origin)
	if data.get("water") is Array and not data["water"].is_empty():
		_add_water(chunk,data["water"],tile_origin)
	if data.get("rails") is Array and not data["rails"].is_empty():
		_add_railway(chunk,data["rails"],tile_origin,tile)
	if chunk.get_child_count() == 0 and (not data.get("buildings") is Array or data["buildings"].is_empty()):
		chunk.free()
		return null
	add_child(chunk)
	_unfinished[tile] = [chunk,streets]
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

func _add_streets(chunk: Node3D, tile: Vector2i, tile_origin: Vector2) -> StreetMesher:
	for near in _neighbourhood(tile):
		_network.miter(near)
	var streets := StreetMesher.new(_network,terrain,tile_origin)
	for item in controls.mapped:
		var point := Vector2(float(item["p"][0]),float(item["p"][1]))
		if point.distance_to(tile_origin+Vector2.ONE*chunk_size*0.5) < chunk_size:
			streets.signals.append(point)
	streets.build(tile)
	_add_piers(streets,tile)
	_islands[tile] = streets.islands
	_bumps[tile] = streets.bumps
	var mesh := ArrayMesh.new()
	streets.asphalt.commit(mesh,_asphalt,true)
	streets.paint.commit(mesh,_marking)
	streets.paving.commit(mesh,_paving)
	streets.kerb.commit(mesh,_kerb)
	streets.planting.commit(mesh,_planting)
	streets.dust.commit(mesh,_dust)
	streets.deck.commit(mesh,_plain)
	streets.litter.commit(mesh,_litter)
	if mesh.get_surface_count() == 0:
		return streets
	var node := MeshInstance3D.new()
	node.name = "Streets"
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(node)
	_add_barrier(chunk,"IslandBarrier",streets.barrier)
	return streets

func _add_barrier(chunk: Node3D, title: String, faces: PackedVector3Array) -> void:
	if faces.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = title
	var collision := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	collision.shape = shape
	body.add_child(collision)
	chunk.add_child(body)

func _add_buildings(chunk: Node3D, buildings: Array) -> void:
	var tile_origin := Vector2(chunk.position.x,chunk.position.z)
	var tile := Vector2i((tile_origin/chunk_size).round())
	var blocks := BuildingMesher.new(_network,terrain,tile_origin)
	blocks.detailed = _city_mode
	for item in buildings:
		if item is Dictionary and item.get("footprint") is Array:
			blocks.add(item)
	_add_plots(tile,blocks)
	_footprints[tile] = blocks.footprints
	var solids := SolidIndex.new()
	for polygon in blocks.footprints+blocks.walls:
		solids.add(polygon)
	_solids[tile] = solids
	_stations[tile] = blocks.stations
	_slim_posts[tile] = blocks.posts
	if blocks.footprints.is_empty() and blocks.stations.is_empty():
		return
	var mesh := ArrayMesh.new()
	blocks.plaster.commit(mesh,_plaster)
	blocks.brick.commit(mesh,_brick)
	blocks.office.commit(mesh,_office)
	blocks.plain.commit(mesh,_plain)
	blocks.shops.commit(mesh,_shops)
	blocks.apartment.commit(mesh,_apartment)
	blocks.school.commit(mesh,_school)
	blocks.mosque.commit(mesh,_mosque)
	blocks.signs.commit(mesh,_signs)
	blocks.hospital.commit(mesh,_hospital)
	blocks.paving.commit(mesh,_paving)
	blocks.dark.commit(mesh,_tank)
	blocks.rail.commit(mesh,_rail_steel)
	blocks.roofs.commit(mesh,_roof)
	var node := MeshInstance3D.new()
	node.name = "Buildings"
	node.mesh = mesh
	chunk.add_child(node)
	for key: Vector2i in blocks.fine:
		var pieces: Array = blocks.fine[key]
		var small := ArrayMesh.new()
		pieces[0].commit(small,_plain)
		pieces[1].commit(small,_rail_steel)
		pieces[2].commit(small,_tank)
		if small.get_surface_count() == 0:
			continue
		var block := MeshInstance3D.new()
		block.name = "StreetFront"
		block.mesh = small
		block.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		block.visibility_range_end = 120.0
		block.visibility_range_end_margin = 8.0
		chunk.add_child(block)
	_add_barrier(chunk,"BuildingBarrier",blocks.barrier)

func _add_plots(tile: Vector2i, blocks: BuildingMesher) -> void:
	# Illustrative buildings on frontage that OpenStreetMap leaves empty; see tools/build_infill.py.
	var entry: Variant = _infill.get(_filename(tile))
	if not entry is Array:
		return
	var file := FileAccess.open(_directory.path_join("infill.bin"),FileAccess.READ)
	if file == null:
		return
	file.seek(int(entry[0]))
	var data := file.get_buffer(int(entry[1])*10)
	for i in data.size()/10:
		var at := i*10
		var center := Vector2(data.decode_s16(at),data.decode_s16(at+2))*0.1+Vector2(tile)*chunk_size
		blocks.add_plot(center,Vector2.from_angle(data.decode_u16(at+4)/65536.0*TAU),data[at+6]*0.25,data[at+7]*0.25,data[at+8],data[at+9])

func is_open(point: Vector2, margin: float) -> bool:
	# False inside or within margin of any building or boundary wall.
	var cell := Vector2i((point/chunk_size).floor())
	for tile in _neighbourhood(cell):
		if _solids.has(tile):
			if tile != cell and not Rect2(Vector2(tile)*chunk_size,Vector2.ONE*chunk_size).grow(30.0).has_point(point):
				continue
			if not _solids[tile].clear(point,margin):
				return false
	return true

func walkways() -> Array:
	var result: Array = []
	for items: Array in _walkways.values():
		result.append_array(items)
	return result

func _loose_posts() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for post: Vector3 in gather("_slim_posts"):
		result.append(post)
	for dump: Dictionary in gather("_dumps"):
		for step: float in [-0.5,0.5,1.7]:
			var spot: Vector2 = dump["at"]+dump["along"]*step
			result.append(Vector3(spot.x,spot.y,1.1 if step > 1.0 else 0.75))
	return result

func crowd() -> PedestrianCrowd:
	return _city_details.crowd if _city_mode else null

func network() -> RoadNetwork:
	return _network

func building_mesh_count() -> int:
	var total: int = 0
	for chunk: Node3D in _loaded.values():
		if chunk.has_node("Buildings"):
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
	var stats: Dictionary = {"tiles":_loaded.size(),"world_meshes":0,"triangles":0,"vertices":0,"near_only":0}
	for chunk: Node3D in _loaded.values():
		for child in chunk.get_children():
			if child is MeshInstance3D and child.mesh is ArrayMesh:
				var mesh: ArrayMesh = child.mesh
				if child.visibility_range_end > 0.0:
					# Culled beyond its range, so it is counted apart from what is always there.
					for i in mesh.get_surface_count():
						stats["near_only"] += mesh.surface_get_array_index_len(i)/3
					continue
				stats["world_meshes"] += 1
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


func surface_near(xz: Vector2, level: float) -> float:
	# Roads can pass over each other. Take the highest surface a wheel could roll onto from the current
	# level, so ramps are climbed; if none is that close, stay with the nearest one.
	# Where a ramp peels away from a surface road, the centre line the vehicle is closest to decides.
	const STEP := 0.9
	var surface_road: float = INF
	for road: RoadNetwork.Road in _network.near(xz):
		if not road.bridge:
			var away := Geometry2D.get_closest_point_to_segment(xz,road.a,road.b).distance_to(xz)
			if away < road.half:
				surface_road = minf(surface_road,away)
	var ground: float = terrain.height_at(xz)
	var best: float = ground+0.16 if terrain.available() or not _bridges.get(Vector2i((xz/chunk_size).floor()),[]).is_empty() else ground
	var cell := Vector2i((xz/chunk_size).floor())
	for tile in _neighbourhood(cell):
		if tile != cell and not Rect2(Vector2(tile)*chunk_size,Vector2.ONE*chunk_size).grow(16.0).has_point(xz):
			continue
		for road: Dictionary in _bridges.get(tile,[]):
			var a: Vector2 = road["a"]
			var b: Vector2 = road["b"]
			var point := Geometry2D.get_closest_point_to_segment(xz,a,b)
			if point.distance_to(xz) > float(road["width"])+0.3:
				continue
			var deck: float = ground+0.16+lerpf(float(road["offset"][0]),float(road["offset"][1]),a.distance_to(point)/a.distance_to(b))
			var reachable: bool = absf(deck-level) <= STEP
			if deck-ground < 1.4 and surface_road < point.distance_to(xz)-0.05 and absf(ground+0.16-level) <= 1.3:
				continue
			var held: bool = absf(best-level) <= STEP
			if (reachable and (not held or deck > best)) or (not reachable and not held and absf(deck-level) < absf(best-level)):
				best = deck
	return best+(bump_at(xz) if best-ground < 1.0 else 0.0)

func bump_at(xz: Vector2) -> float:
	# Rise of the nearest speed breaker under this spot.
	for bump: Dictionary in _bumps.get(Vector2i((xz/chunk_size).floor()),[]):
		var offset: Vector2 = xz-bump["at"]
		var along := absf(offset.dot(bump["dir"]))
		if along < StreetMesher.BUMP_HALF and absf(offset.dot(bump["dir"].orthogonal())) < float(bump["half"]):
			return StreetMesher.BUMP_RISE*cos(along/StreetMesher.BUMP_HALF*PI*0.5)
	return 0.0

func gather(store: String) -> Array:
	var result: Array = []
	for items: Array in (get(store) as Dictionary).values():
		result.append_array(items)
	return result

func can_drive_at(xz: Vector2) -> bool:
	for road: Dictionary in _bridges.get(Vector2i((xz/chunk_size).floor()),[]):
		if Geometry2D.get_closest_point_to_segment(xz,road["a"],road["b"]).distance_to(xz) <= float(road["width"])+0.3:
			return true
	return not terrain.is_water(xz) or surface_height(xz)-terrain.height_at(xz) > 0.5

func active_roads() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for roads: Array in _road_cache.values():
		for road: Dictionary in roads:
			result.append(road)
	return result

func _add_piers(streets: StreetMesher, tile: Vector2i) -> void:
	# Columns every thirty metres of flyover, never in a lane below; the crosshead reaches back under the deck.
	for road: RoadNetwork.Road in _network.roads(tile):
		if not road.bridge or maxf(road.lift.x,road.lift.y) < 3.6:
			continue
		var next := ceilf(road.phase/30.0)*30.0-road.phase
		while next < road.length:
			var point := road.at(next,0.0)
			var level := RoadNetwork.level_at(road,point)
			if level > 3.6:
				for offset: float in [0.0,1.6,-1.6,3.2,-3.2,4.8,-4.8,6.4,-6.4]:
					var foot := road.at(next,offset)
					if _network.road_below(foot,level,0.95) or not is_open(foot,0.8):
						continue
					streets.pier(road,foot,point,level)
					break
			next += 30.0

func active_islands() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for items: Array in _islands.values():
		result.append_array(items)
	return result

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
		_rail_box(mesh,mid,along,3.2,length,level-0.9,level,Color("#9b9a92"))
		for sign_value in [-1.0,1.0]:
			_rail_box(mesh,mid+side*float(sign_value)*0.72,along,0.12,length,level,level+0.12,Color("#51565b"))
			_rail_box(mesh,mid+side*float(sign_value)*1.42,along,0.22,length,level,level+0.6,Color("#858a88"))
		# Global spacing prevents a pier on every short OSM segment.
		var axis: int = 0 if absf(along.x)>absf(along.y) else 1
		var low: float = minf(a[axis],b[axis])+origin[axis]
		var high: float = maxf(a[axis],b[axis])+origin[axis]
		for n in range(ceili(low/45.0),ceili(high/45.0)):
			var t: float = (n*45.0-origin[axis]-a[axis])/(b[axis]-a[axis])
			var p := a.lerp(b,t)
			var foot := _pier_spot(p+origin,side)
			if not foot.is_finite():
				continue
			foot -= origin
			var ground := terrain.height_at(foot+origin)
			_rail_box(mesh,foot,along,1.5,1.7,ground-0.3,level-1.9,Color("#8b8a83"))
			# Hammerhead reaches back under the guideway when the column has to stand clear of traffic.
			var reach := foot.distance_to(p)
			_rail_box(mesh,(foot+p)*0.5,along,4.6+reach,2.0,level-1.9,level-0.9,Color("#929189"))
			var body := StaticBody3D.new()
			var collision := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(1.5,5.0,1.7)
			collision.shape = box
			body.add_child(collision)
			body.position = Vector3(foot.x,ground+2.5,foot.y)
			body.rotation.y = atan2(along.x,along.y)
			chunk.add_child(body)
		count += 1
	if count == 0:
		return
	var node := MeshInstance3D.new()
	node.name = "ElevatedRail"
	mesh.index()
	node.mesh = mesh.commit()
	node.material_override = _rail_mat
	chunk.add_child(node)

func _pier_spot(point: Vector2, side: Vector2) -> Vector2:
	# Metro columns stand in the island or footpath, never in a mapped traffic lane.
	for offset: float in [0.0,1.0,-1.0,2.0,-2.0,3.0,-3.0,4.5,-4.5,6.0,-6.0]:
		var spot := point+side*offset
		if not _network.on_carriageway(spot,0.95):
			return spot
	return Vector2.INF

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
