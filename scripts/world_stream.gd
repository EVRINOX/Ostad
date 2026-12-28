class_name WorldStream
extends Node3D

signal tiles_changed

class TileJob:
	var tile: Vector2i
	var plots := PackedByteArray()
	var shops := {}
	var detail_keys: Array = []
	var detail_cursor := 0
	# Neighbours still to be read.
	var missing: Array[Vector2i] = []
	var read: Array = []
	var data: Dictionary = {}
	var roads: Array[Dictionary] = []
	var bridges: Array[Dictionary] = []
	var pois: Array[Dictionary] = []
	var mapped_sites: Array[PackedVector2Array] = []
	var bridge_approaches: Array[PackedVector2Array] = []
	var streets: StreetMesher
	var models: Array[Dictionary] = []
	var blocks: BuildingMesher
	var solids: SolidIndex
	var walkways: Array[Dictionary] = []
	var kerbs: Dictionary = {}
	var chunk: Node3D
	var land: SurfaceTool
	var water: SurfaceTool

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
var _mapped_sites: Dictionary = {}
var _water_overlay: Dictionary = {}
var _water_ways: Dictionary = {}
var _footbridge_sites: Array = []
var _pois: Dictionary = {}
var _rails: Dictionary = {}
var _packed_index: Dictionary = {}
var _clearance_index: Dictionary = {}
var controls: StreetControls
var _city_details: CityDetails
var _city_mode: bool = false
var _clip_pilot := false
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
var _concrete: StandardMaterial3D = _tinted(preload("res://assets/textures/lane_concrete.jpg"),0.95)
var _apron: StandardMaterial3D = _tinted(preload("res://assets/textures/lane_concrete.jpg"),0.95)
var _drain: StandardMaterial3D = _tinted(preload("res://assets/textures/drain.jpg"),0.95)
var _posters: StandardMaterial3D = _tinted(preload("res://assets/textures/posters.jpg"),0.95)
var _dust: StandardMaterial3D = _tinted(preload("res://assets/textures/ground_dust.jpg"),0.97)
var _roof: StandardMaterial3D = _tinted(preload("res://assets/textures/concrete.png"))
var _plain: StandardMaterial3D = _tinted(preload("res://assets/textures/wall_plaster.jpg"))
var _bridge_mat: ShaderMaterial = _bridge_concrete()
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
# Road segments are indexed one ring beyond the visible tiles so geometry matches across seams.
var _ring: Dictionary = {}
# Hand parsed outer tiles to workers once. Only the main thread owns this cache.
var _prefetched: Dictionary = {}
var road_revision := 0
var _road_list: Array[Dictionary] = []
var _listed_revision := -1
var station_revision := 0
var _network := RoadNetwork.new()
var _islands: Dictionary = {}
var _queue: Array[Vector2i] = []
# One tile at a time is worked out on a background thread. While that runs the road network, the
# solids and the bridges are only read, on either thread; every change waits for it to end.
var _job: TileJob
var _job_id: int = -1
# Streets are shown first, buildings a frame later, balconies and walls to bump into after that.
var _raising: TileJob
var _trimming: TileJob
var _unsettled: bool = false
# The last frame in which this node did something heavy; other heavy work waits for the next.
var _worked: int = -1
var _waiting_center := Vector2.INF
var _stages: Array[Callable] = []
var _solids: Dictionary = {}
var _walkways: Dictionary = {}
# Raised footpaths by tile, then by cell; see StreetMesher.kerbs.
var _kerbs: Dictionary = {}
# Places where the player may drive across the footpath anyway.
var dropped_kerbs: Array[Vector2] = []
var _infill: Dictionary = {}
# Synthetic frontage lots (decimetres) near dispatch stops underserved by the original yards.
const EXTRA_YARDS := [
	Vector2i(-4179,-1094), # Nilkhet
	Vector2i(-14937,-26419), # Dhanmondi 27
	Vector2i(252,-29046), # Farmgate
	Vector2i(-20509,765), # Hazaribagh
	Vector2i(-27899,-35450), # Mohammadpur
	Vector2i(-25176,-44866), # Shyamoli
	Vector2i(15265,-69149), # Banani
	Vector2i(26294,-18076), # Malibagh
	Vector2i(31175,-32361), # Rampura
	Vector2i(36197,-18429), # Khilgaon
	Vector2i(35972,19912), # Sayedabad
	Vector2i(11486,-158313), # Uttara
]
var extra_stations: Array[Dictionary] = []
var station_driveways: Array[Dictionary] = []
var _tea_sites: Dictionary = {}

func _index_yards(directory: String) -> void:
	var file := FileAccess.open(directory.path_join("infill.bin"),FileAccess.READ)
	if file == null:
		return
	for coord: Vector2i in EXTRA_YARDS:
		var center := Vector2(coord)*0.1
		var tile := Vector2i((center/chunk_size).floor())
		if not _infill.has(tile):
			continue
		var entry: PackedInt32Array = _infill[tile]
		file.seek(entry[0])
		var data := file.get_buffer(entry[1]*10)
		for at in range(0,data.size(),10):
			var p := Vector2(tile)*chunk_size+Vector2(data.decode_s16(at),data.decode_s16(at+2))*0.1
			if data[at+8] != 2 or p.distance_squared_to(center) > 0.001:
				continue
			var facing := Vector2.from_angle(data.decode_u16(at+4)*TAU/65536.0)
			var depth := data[at+7]*0.25
			extra_stations.append({"center":p,"facing":facing,"width":data[at+6]*0.25,"depth":depth,"gate":p+facing*(depth*0.5+4.5)})
			break

var _deck_heights: Dictionary = {}
# Mapped buildings that stand between two carriageways; see tools/build_infill.py.
var _hidden: Dictionary = {}
# Per tile: speed breakers, rubbish skips, charging forecourts and slim posts.
var _bumps: Dictionary = {}
var _dumps: Dictionary = {}
var _stations: Dictionary = {}
var _potholes: Dictionary = {}
var _slim_posts: Dictionary = {}

static func _bridge_concrete() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/bridge_concrete.gdshader")
	material.set_shader_parameter("concrete_photo",preload("res://assets/textures/lane_concrete.jpg"))
	return material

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

func _exit_tree() -> void:
	_drop_job()

func _drop_job() -> void:
	if _job_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_job_id)
	_job_id = -1
	_job = null

func open_region(directory: String) -> bool:
	_drop_job()
	_raising = null
	_trimming = null
	_unsettled = false
	_waiting_center = Vector2.INF
	_stages.clear()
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
	_apron.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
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
	_mapped_sites.clear()
	_water_overlay.clear()
	_water_ways.clear()
	_footbridge_sites.clear()
	_pois.clear()
	_rails.clear()
	_islands.clear()
	_ring.clear()
	_prefetched.clear()
	road_revision += 1
	station_revision += 1
	_network.clear()
	_queue.clear()
	_solids.clear()
	_walkways.clear()
	_kerbs.clear()
	_infill.clear()
	_tea_sites.clear()
	extra_stations.clear()
	station_driveways.clear()
	_deck_heights.clear()
	_hidden.clear()
	for store: Dictionary in [_bumps,_dumps,_stations,_slim_posts,_potholes]:
		store.clear()
	_litter.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_litter.alpha_scissor_threshold = 0.5
	_packed_index.clear()
	_clearance_index.clear()
	controls.open(directory)
	_city_mode = false
	_scenery.world = null
	_city_details.reset()
	if _scenery != null:
		_scenery.reset()
	_available.clear()
	chunk_size = size
	_clip_pilot = not parsed.has("packed_tiles") and FileAccess.file_exists(directory.path_join("jobs.json"))
	_directory = directory
	if parsed.get("packed_tiles") is String:
		var index: Variant = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(parsed["packed_tiles"])))
		if not index is Dictionary:
			return false
		_packed_index = _compact(index)
		_city_mode = true
		_scenery.world = self
		var patch_path := directory.path_join("building_clearance_index.json")
		if FileAccess.file_exists(patch_path):
			var patches: Variant = JSON.parse_string(FileAccess.get_file_as_string(patch_path))
			if patches is Dictionary:
				_clearance_index = _compact(patches.get("index",{}))
		var decks_path := directory.path_join("deck_heights.json")
		if FileAccess.file_exists(decks_path):
			var decks: Variant = JSON.parse_string(FileAccess.get_file_as_string(decks_path))
			if decks is Dictionary:
				_deck_heights = _compact(decks.get("tiles",{}),false)
		var hidden_path := directory.path_join("median_buildings.json")
		if FileAccess.file_exists(hidden_path):
			var hidden: Variant = JSON.parse_string(FileAccess.get_file_as_string(hidden_path))
			if hidden is Dictionary:
				for way: String in hidden.get("ways",[]):
					_hidden[way] = true
		var plots_path := directory.path_join("infill_index.json")
		if FileAccess.file_exists(plots_path):
			var plots: Variant = JSON.parse_string(FileAccess.get_file_as_string(plots_path))
			if plots is Dictionary and int(plots.get("record_bytes",0)) == 10:
				_infill = _compact(plots.get("index",{}))
				_index_yards(directory)
	station_driveways.append_array(extra_stations)
	var yards: Variant = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("stations.json"))) if FileAccess.file_exists(directory.path_join("stations.json")) else null
	if yards is Dictionary:
		for raw: Array in yards.get("stations",[]):
			if raw.size() < 5:
				continue
			var facing := Vector2.from_angle(float(raw[2]))
			var center := Vector2(float(raw[0]),float(raw[1]))
			station_driveways.append({"center":center,"facing":facing,"width":float(raw[3]),"depth":float(raw[4]),"gate":center+facing*(float(raw[4])*0.5+4.5)})
	_rail_mat.vertex_color_use_as_albedo = true
	_rail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ground_material.albedo_texture = preload("res://assets/textures/ground_dust.jpg") if _city_mode else preload("res://assets/textures/ground.png")
	# SRTM samples include rooftops and noise; Dhaka's streets are nearly flat.
	terrain.smoothing = 3 if _city_mode else 0
	attribution = String(parsed.get("attribution",""))
	if terrain.open(directory.path_join("elevation.json")):
		attribution += "\nElevation: Mapzen / AWS Terrain Tiles (SRTM)"
	if _city_mode:
		_load_map_overlays(directory)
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
		_available[_tile_of(filename)] = true
	return true

func update_center(region_position: Vector2, spread: bool = false) -> void:
	var center := Vector2i(floori(region_position.x / chunk_size),floori(region_position.y / chunk_size))
	if spread and _loaded.has(center):
		if _job_id >= 0:
			_waiting_center = region_position
			return
	else:
		spread = false
		_drop_job()
	_waiting_center = Vector2.INF
	_unsettled = true
	_raise_buildings()
	_trim_buildings()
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
			road_revision += 1
			station_revision += 1
			for store: Dictionary in [_bridges,_road_cache,_footprints,_mapped_sites,_pois,_rails,_islands,_solids,_walkways,_kerbs,_bumps,_dumps,_stations,_slim_posts,_potholes]:
				store.erase(tile)
	for tile: Vector2i in _ring.keys():
		if maxi(absi(tile.x-center.x),absi(tile.y-center.y)) > VIEW_RADIUS+1:
			_ring.erase(tile)
			_prefetched.erase(tile)
			_network.remove_tile(tile)
	_queue.clear()
	for tile: Vector2i in wanted:
		if not _loaded.has(tile):
			_queue.append(tile)
	# While driving, new tiles appear a full tile ahead, so there is time to work them out in the background.
	if not spread:
		_build_all()
		_unsettled = false
		refresh_scenery(region_position)

static func _tile_of(filename: String) -> Vector2i:
	var parts := filename.get_basename().split("_")
	return Vector2i(int(parts[0]),int(parts[1]))

static func _compact(index: Dictionary, numbers: bool = true) -> Dictionary:
	# Thousands of names and small arrays from JSON take several times the memory of these.
	var result: Dictionary = {}
	for filename: String in index:
		result[_tile_of(filename)] = PackedInt32Array(index[filename]) if numbers else index[filename]
	return result

func _filename(tile: Vector2i) -> String:
	return "%d_%d.json" % [tile.x,tile.y]

func _exists(tile: Vector2i) -> bool:
	return _available.has(tile) or (terrain.available() and bounds_m.intersects(Rect2(Vector2(tile)*chunk_size,Vector2.ONE*chunk_size)))

func busy() -> bool:
	return _job_id >= 0 or _raising != null or _trimming != null or _unsettled or not _queue.is_empty()

func _build_all() -> void:
	# First arrival or a jump across town: every tile at once, on all cores.
	var jobs: Array[TileJob] = []
	for tile in _queue:
		var job := TileJob.new()
		job.tile = tile
		jobs.append(job)
		for near in _neighbourhood(tile):
			_load_data(near)
	_queue.clear()
	if jobs.is_empty():
		return
	for job in jobs:
		_take_data(job)
	for tile: Vector2i in _ring:
		_network.miter(tile)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(func(i: int): _work_out(jobs[i]),jobs.size(),-1,true))
	for job in jobs:
		_solids[job.tile] = job.solids
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(func(i: int): _walk_out(jobs[i]),jobs.size(),-1,true))
	for job in jobs:
		_lay_streets(job)
		if job.chunk != null:
			_raising = job
			_raise_buildings()
			_trim_buildings()

func _work_out(job: TileJob) -> void:
	# Runs on a worker thread: reads shared state, writes only to the job.
	if job.data.is_empty() and _exists(job.tile):
		var parsed: Variant = _read_tile(job.tile)
		if parsed is Dictionary:
			job.data = parsed
	job.solids = SolidIndex.new()
	if not job.data.get("roads") is Array:
		return
	_apply_decks(job.tile,job.data["roads"])
	_list_roads(job)
	_mesh_streets(job)
	if terrain.available():
		var origin := Vector2(job.tile)*chunk_size
		job.land = terrain.prepare_surface(origin,chunk_size,false,_city_mode)
		if not terrain.water_rows.is_empty():
			job.water = terrain.prepare_surface(origin,chunk_size,true)
	var buildings: Variant = job.data.get("buildings")
	_mesh_buildings(job,_clear_buildings(job.tile,buildings) if buildings is Array else [])
	job.data.erase("buildings")
	job.data.erase("roads")

func _walk_out(job: TileJob) -> void:
	if job.streets == null:
		return
	var free := func(point: Vector2,margin: float): return is_open(point,margin,job)
	job.streets.add_walls(free)
	for fence in job.streets.fences:
		job.solids.add(fence)
	job.streets.add_poles(free,job.blocks.footprints)
	job.streets.add_heaps(free)
	job.kerbs = job.streets.kerbs()
	job.walkways = job.streets.walkways(func(point: Vector2): return is_open(point,0.32,job))

func _process(_delta: float) -> void:
	# At most one of these per frame, so none of them is felt as a stutter.
	_worked = Engine.get_process_frames()
	if _raising != null:
		_raise_buildings()
	elif _trimming != null:
		_trim_buildings(true)
	elif _job_id >= 0:
		if WorkerThreadPool.is_task_completed(_job_id):
			_collect_job()
		else:
			_worked = -1
	elif _waiting_center.is_finite():
		update_center(_waiting_center,true)
	elif not _queue.is_empty():
		_start_job(_queue[0])
	elif _unsettled:
		_unsettled = false
		if _scenery != null:
			_scenery.stale = true
		tiles_changed.emit()
	elif not _stages.is_empty():
		(_stages.pop_front() as Callable).call()
	else:
		_worked = -1

func _collect_job() -> void:
	WorkerThreadPool.wait_for_task_completion(_job_id)
	_job_id = -1
	var job := _job
	_job = null
	if not job.missing.is_empty():
		for i in job.missing.size():
			_index_roads(job.missing[i],job.read[i])
		return
	_solids[job.tile] = job.solids
	_lay_streets(job)
	_raising = job if job.chunk != null else null
	_queue.erase(job.tile)
	_unsettled = true

func _start_job(tile: Vector2i) -> void:
	_job = TileJob.new()
	_job.tile = tile
	for near in _neighbourhood(tile):
		if not _ring.has(near) and _exists(near):
			_job.missing.append(near)
	var job := _job
	if not job.missing.is_empty():
		_job_id = WorkerThreadPool.add_task(func():
			for near in job.missing:
				job.read.append(_read_roads(near)))
		return
	_take_data(job)
	_job_id = WorkerThreadPool.add_task(func():
		for near in _neighbourhood(tile):
			_network.miter(near)
		_work_out(job)
		_walk_out(job))

func _neighbourhood(tile: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for dx in [-1,0,1]:
		for dz in [-1,0,1]:
			result.append(tile+Vector2i(dx,dz))
	return result

func _load_data(tile: Vector2i) -> void:
	if not _ring.has(tile) and _exists(tile):
		_index_roads(tile,_read_roads(tile))

func _take_data(job: TileJob) -> void:
	_prepare_plots(job)
	if _prefetched.has(job.tile):
		job.data = _prefetched[job.tile]
		_prefetched.erase(job.tile)

func _read_roads(tile: Vector2i) -> Dictionary:
	var data: Variant = _read_tile(tile)
	if not data is Dictionary or not data.get("roads") is Array:
		return {}
	_apply_decks(tile,data["roads"])
	return data

func _apply_decks(tile: Vector2i, items: Array) -> void:
	# Set the same derived width for the mesher, collision, pedestrian paths and AI.
	if _city_mode:
		for row: Variant in items:
			if row is Dictionary:
				row["render_width"] = RoadNetwork.design_width(row)
	# One continuous profile per flyover; see tools/build_deck_heights.py.
	var heights: Dictionary = _deck_heights.get(tile,{})
	for index: String in heights:
		items[int(index)]["deck_offset"] = heights[index]

func _index_roads(tile: Vector2i, data: Dictionary) -> void:
	# Bound retained JSON to a few incoming rows even on large maps.
	if _prefetched.size() >= 12:
		_prefetched.erase(_prefetched.keys()[0])
	_prefetched[tile] = data
	var items: Array = data.get("roads",[])
	_ring[tile] = true
	_network.add_tile(tile,items,Vector2(tile)*chunk_size)

func refresh_scenery(center: Vector2, spread: bool = false) -> void:
	_city_details.driver_position = center
	if _scenery == null or (not _scenery.stale and _scenery._center.distance_to(center) < 65.0):
		return
	if spread and (busy() or not _stages.is_empty() or _worked == Engine.get_process_frames()):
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
	var steps: Array[Callable] = [
		func():
			_scenery.begin(center,roads,footprints,terrain,bounds_m,active_islands()),
		func():
			_scenery.plant_group(0,center,roads,footprints,terrain,bounds_m),
		func():
			_scenery.plant_group(1,center,roads,footprints,terrain,bounds_m),
		func():
			_scenery.plant_group(2,center,roads,footprints,terrain,bounds_m)
			_scenery.place_skips(center,gather("_dumps"),terrain)]
	if _city_mode:
		steps.append(func():
			var poi: Array = []
			for points in _pois.values():
				poi.append_array(points)
			var mapped: Array = []
			for values: Array in _mapped_sites.values():
				mapped.append_array(values)
			_city_details.refresh(center,roads,mapped,poi,terrain,_scenery,spread))
		steps.append(func():
			controls.survey(center)
			_city_details.crowd.rebuild(self,center,_scenery.posts()+controls.posts()+_loose_posts()))
	if spread:
		# One step per frame; together they would be a visible stutter.
		_stages = steps
		(_stages.pop_front() as Callable).call()
		return
	_stages.clear()
	for step in steps:
		step.call()

func loaded_count() -> int:
	return _loaded.size()

func _read_tile(tile: Vector2i) -> Variant:
	if _packed_index.has(tile):
		var entry: PackedInt32Array = _packed_index[tile]
		if entry.size() != 4 or int(entry[2]) <= 0 or int(entry[3]) > 8_000_000:
			return null
		var file := FileAccess.open(_directory.path_join("tiles_%03d.bin" % int(entry[0])),FileAccess.READ)
		if file == null or int(entry[1])+int(entry[2]) > file.get_length():
			return null
		file.seek(int(entry[1]))
		var bytes := file.get_buffer(int(entry[2])).decompress(int(entry[3]),FileAccess.COMPRESSION_DEFLATE)
		return JSON.parse_string(bytes.get_string_from_utf8()) if not bytes.is_empty() else null
	var path := _directory.path_join(_filename(tile))
	return JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else {"roads":[],"buildings":[]}

# Small, unpacked maps have no offline clearance shards. Apply the same
# square road caps and verge as build_road_clearance.py on the worker.
func _clear_unpacked(tile: Vector2i, buildings: Array) -> Array:
	var origin := Vector2(tile)*chunk_size
	var result: Array = []
	for building: Dictionary in buildings:
		var polygon := PackedVector2Array()
		var roads: Dictionary = {}
		for pair in building.get("footprint",[]):
			if not pair is Array or pair.size() != 2:
				continue
			var p := Vector2(pair[0],pair[1])
			polygon.append(p)
			for road: RoadNetwork.Road in _network.near(p+origin):
				if road.bridge and minf(road.lift.x,road.lift.y) >= 4.5:
					continue
				if Geometry2D.get_closest_point_to_segment(p+origin,road.a,road.b).distance_to(p+origin) < road.half+0.25:
					roads[road] = true
		if roads.is_empty() or polygon.size() < 3:
			result.append(building)
			continue
		var parts := [polygon]
		for road: RoadNetwork.Road in roads:
			var along := road.dir*(road.half+0.25)
			var side := along.orthogonal()
			var a := road.a-origin-along
			var b := road.b-origin+along
			var cut := PackedVector2Array([a-side,a+side,b+side,b-side])
			var next: Array = []
			for part: PackedVector2Array in parts:
				next.append_array(Geometry2D.clip_polygons(part,cut))
			parts = next
		for part: PackedVector2Array in parts:
			if BuildingMesher.area_of(part) < maxf(3.0,BuildingMesher.area_of(polygon)*0.06):
				continue
			var row := building.duplicate()
			var ring: Array = []
			for point in part:
				ring.append([point.x,point.y])
			row["footprint"] = ring
			result.append(row)
	return result

func _clear_buildings(tile: Vector2i, buildings: Array) -> Array:
	if _clip_pilot:
		return _clear_unpacked(tile,buildings)
	if not _clearance_index.has(tile):
		return _clear_design_width(tile,buildings)
	var entry: PackedInt32Array = _clearance_index[tile]
	var file := FileAccess.open(_directory.path_join("clearance_%03d.bin" % int(entry[0])),FileAccess.READ)
	if file == null or int(entry[1])+int(entry[2]) > file.get_length():
		return _clear_design_width(tile,buildings)
	file.seek(int(entry[1]))
	var bytes := file.get_buffer(int(entry[2])).decompress(int(entry[3]),FileAccess.COMPRESSION_DEFLATE)
	var patches: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not patches is Dictionary:
		return _clear_design_width(tile,buildings)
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
	return _clear_design_width(tile,result)

# Refine only the old clearance envelope where a nominal-width arterial was
# widened. This is a runtime visual/collision overlay, not a change to source map.
func _clear_design_width(tile: Vector2i, buildings: Array) -> Array:
	if not _city_mode:
		return buildings
	var origin := Vector2(tile)*chunk_size
	var result: Array = []
	for item: Dictionary in buildings:
		var polygon := PackedVector2Array()
		for pair: Array in item.get("footprint",[]):
			polygon.append(Vector2(float(pair[0]),float(pair[1])))
		if polygon.size() < 3:
			continue
		var world_poly := PackedVector2Array()
		for v: Vector2 in polygon:
			world_poly.append(v+origin)
		if _reserved_plot(world_poly):
			continue
		var roads: Dictionary = {}
		# Sample long footprint edges as well as vertices, so a road cutting
		# an edge cannot escape the corner-only test.
		for i in polygon.size():
			var a := polygon[i]+origin
			var b := polygon[(i+1)%polygon.size()]+origin
			var steps := maxi(1,ceili(a.distance_to(b)/12.0))
			for j in steps+1:
				for road: RoadNetwork.Road in _network.near(a.lerp(b,float(j)/steps)):
					if not road.bridge:
						roads[road] = true
		var parts: Array[PackedVector2Array] = [polygon]
		var changed := false
		for road: RoadNetwork.Road in roads:
			var reach := road.half+0.30
			var along := road.dir*reach
			var side := along.orthogonal()
			var a := road.a-origin-along
			var b := road.b-origin+along
			var cut := PackedVector2Array([a-side,a+side,b+side,b-side])
			var next: Array[PackedVector2Array] = []
			for part: PackedVector2Array in parts:
				if Geometry2D.intersect_polygons(part,cut).is_empty():
					next.append(part)
					continue
				changed = true
				for remain: PackedVector2Array in Geometry2D.clip_polygons(part,cut):
					if BuildingMesher.area_of(remain) >= maxf(3.0,BuildingMesher.area_of(polygon)*0.06):
						next.append(remain)
			parts = next
		if not changed:
			result.append(item)
			continue
		for part: PackedVector2Array in parts:
			var world_part := PackedVector2Array()
			for v: Vector2 in part:
				world_part.append(v+origin)
			if _reserved_plot(world_part):
				continue
			var row := item.duplicate()
			var points: Array = []
			for point: Vector2 in part:
				points.append([point.x,point.y])
			row["footprint"] = points
			result.append(row)
	return result

# Infill is illustrative, so skip only new collisions introduced by a wider
# arterial. Never shrink a storefront or its collision separately.
func _reserved_plot(poly: PackedVector2Array) -> bool:
	var center := Vector2.ZERO
	for v: Vector2 in poly:
		center += v/float(poly.size())
	if _network.in_median(center) or terrain.is_water(center):
		return true
	var reserved := 0
	for i in poly.size():
		var v := poly[i]
		var middle := (v+poly[(i+1)%poly.size()])*0.5
		for sample: Vector2 in [v,middle]:
			if _network.in_median(sample) or terrain.is_water(sample):
				reserved += 1
	return reserved >= 2

func _plot_clear_of_widening(center: Vector2, facing: Vector2, width: float, depth: float) -> bool:
	var side := facing.orthogonal()
	var poly := PackedVector2Array([center-side*width*0.5-facing*depth*0.5,center+side*width*0.5-facing*depth*0.5,center+side*width*0.5+facing*depth*0.5,center-side*width*0.5+facing*depth*0.5])
	if _reserved_plot(poly):
		return false
	var candidates: Dictionary = {}
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i+1)%poly.size()]
		for f: float in [0.0,0.5,1.0]:
			for road: RoadNetwork.Road in _network.near(a.lerp(b,f)):
				if not road.bridge:
					candidates[road] = true
	for road: RoadNetwork.Road in candidates:
		var reach := road.half+0.25
		var along := road.dir*reach
		var across := along.orthogonal()
		var a := road.a-along
		var b := road.b+along
		if not Geometry2D.intersect_polygons(poly,PackedVector2Array([a-across,a+across,b+across,b-across])).is_empty():
			return false
	return true

func _list_roads(job: TileJob) -> void:
	var tile_origin := Vector2(job.tile)*chunk_size
	for item in job.data.get("pois",[]):
		if item.get("p") is Array and item["p"].size() == 2:
			job.pois.append({"id":item["id"],"p":Vector2(float(item["p"][0]),float(item["p"][1]))+tile_origin,
				"kind":item["kind"],"name":item["name"],"bn":item.get("bn","")})
	for road in job.data["roads"]:
		if not road is Dictionary or not road.get("a") is Array or not road.get("b") is Array:
			continue
		if road["a"].size() != 2 or road["b"].size() != 2:
			continue
		var a := Vector2(float(road["a"][0]),float(road["a"][1]))
		var b := Vector2(float(road["b"][0]),float(road["b"][1]))
		if not a.is_finite() or not b.is_finite() or a.distance_to(b) < 0.001:
			continue
		var side: Vector2 = (b-a).normalized().orthogonal() * clampf(float(road.get("render_width",road.get("width",5.0)))/2,1.0,15.0)
		var bridge: bool = bool(road.get("bridge",false))
		job.roads.append({"a":a+tile_origin,"b":b+tile_origin,
			"width":side.length()*2.0,"lane_count":int(road.get("lane_count",0)),"oneway":String(road.get("oneway","unknown")),
			"class":String(road.get("class","residential")),"bridge":bridge,
			"name":String(road.get("name",""))})
		if bridge:
			job.bridges.append({"a":a+tile_origin,"b":b+tile_origin,"width":side.length(),"offset":road.get("deck_offset",[0.0,0.0])})

func _lay_streets(job: TileJob) -> void:
	var tile := job.tile
	var data := job.data
	if job.streets == null:
		_solids.erase(tile)
		return
	var tile_origin := Vector2(tile)*chunk_size
	_bridges[tile] = job.bridges
	_road_cache[tile] = job.roads
	road_revision += 1
	_pois[tile] = job.pois
	_rails[tile] = []
	var chunk := Node3D.new()
	chunk.position = Vector3(tile.x*chunk_size,0,tile.y*chunk_size)
	if terrain.available():
		var ground := MeshInstance3D.new()
		ground.name = "Terrain"
		ground.mesh = job.land.commit() if job.land != null else null
		ground.material_override = _ground_material
		ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if ground.mesh != null:
			chunk.add_child(ground)
		else:
			ground.free()
		if job.water != null:
			var water_mesh: ArrayMesh = job.water.commit()
			if water_mesh != null:
				var water := MeshInstance3D.new()
				water.name = "Water"
				water.mesh = water_mesh
				water.material_override = _water_material
				water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				chunk.add_child(water)
	_add_streets(chunk,job)
	var water_features: Array = []
	for feature: Dictionary in data.get("water",[]):
		if not _water_ways.has(String(feature.get("way",""))):
			water_features.append(feature)
	if not water_features.is_empty():
		_add_water(chunk,water_features,tile_origin)
	if _water_overlay.has(tile):
		_add_water(chunk,_water_overlay[tile],tile_origin,true)
	if data.get("rails") is Array and not data["rails"].is_empty():
		_add_railway(chunk,data["rails"],tile_origin,tile)
	if chunk.get_child_count() == 0 and job.blocks.footprints.is_empty():
		chunk.free()
		return
	add_child(chunk)
	job.chunk = chunk
	_loaded[tile] = chunk

func _load_map_overlays(directory: String) -> void:
	var path := directory.path_join("mapped_water_overlay.json")
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			for way: String in parsed.get("ways",[]):
				_water_ways[way] = true
			for key: String in parsed.get("tiles",{}):
				var bits := key.split("_")
				if bits.size() != 2:
					continue
				var tile := Vector2i(int(bits[0]),int(bits[1]))
				var features: Array = parsed.tiles[key]
				_water_overlay[tile] = features
				for feature: Dictionary in features:
					var ring := PackedVector2Array()
					for pair: Array in feature.get("footprint",[]):
						ring.append(Vector2(float(pair[0]),float(pair[1]))+Vector2(tile)*chunk_size)
					terrain.add_mapped_water(tile,ring,chunk_size)
	var bridge_path := directory.path_join("footbridge_sites.json")
	if FileAccess.file_exists(bridge_path):
		var sites: Variant = JSON.parse_string(FileAccess.get_file_as_string(bridge_path))
		if sites is Dictionary:
			_footbridge_sites = sites.get("sites",[])

func _add_water(chunk: Node3D, features: Array, origin: Vector2, conform: bool = false) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count: int = 0
	for feature in features:
		var polygon := PackedVector2Array()
		for pair in feature.get("footprint",[]):
			polygon.append(Vector2(float(pair[0]),float(pair[1])))
		# Clip the shoreline to each terrain triangle. Both use the same
		# elevation interpolation so the water cannot disappear below ground.
		var parts: Array[PackedVector2Array] = [polygon]
		if conform and terrain.available():
			parts.clear()
			var step := terrain.step_m
			for x in ceili(chunk_size/step):
				for y in ceili(chunk_size/step):
					var a := Vector2(x*step,y*step)
					var b := Vector2(minf(a.x+step,chunk_size),a.y)
					var c := Vector2(a.x,minf(a.y+step,chunk_size))
					var d := Vector2(b.x,c.y)
					for tri: PackedVector2Array in [PackedVector2Array([a,b,c]),PackedVector2Array([c,b,d])]:
						parts.append_array(Geometry2D.intersect_polygons(polygon,tri))
		for part: PackedVector2Array in parts:
			var indices := Geometry2D.triangulate_polygon(part)
			for i in indices:
				var point := part[i]
				surface.set_normal(Vector3.UP)
				surface.add_vertex(Vector3(point.x,terrain.height_at(point+origin)+0.12,point.y))
				count += 1
	if count > 0:
		surface.index()
		var mesh := MeshInstance3D.new()
		mesh.name = "MappedWater"
		mesh.mesh = surface.commit()
		mesh.material_override = _water_material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk.add_child(mesh)

func _mesh_streets(job: TileJob) -> void:
	var tile_origin := Vector2(job.tile)*chunk_size
	var streets := StreetMesher.new(_network,terrain,tile_origin)
	for item in controls.mapped:
		var point := Vector2(float(item["p"][0]),float(item["p"][1]))
		if point.distance_to(tile_origin+Vector2.ONE*chunk_size*0.5) < chunk_size:
			streets.signals.append(point)
	for poi: Dictionary in job.pois:
		if poi.kind == "crossing":
			streets.mapped_crossings.append(poi.p)
	for station: Dictionary in station_driveways:
		if Rect2(tile_origin,Vector2.ONE*chunk_size).grow(40.0).has_point(station.gate):
			streets.driveways.append(station)
	streets.build(job.tile)
	_add_piers(streets,job.tile)
	job.streets = streets

func _add_streets(chunk: Node3D, job: TileJob) -> void:
	var streets := job.streets
	_islands[job.tile] = streets.islands
	_bumps[job.tile] = streets.bumps
	_potholes[job.tile] = streets.potholes
	var mesh := ArrayMesh.new()
	streets.asphalt.commit(mesh,_asphalt,true)
	streets.concrete.commit(mesh,_concrete)
	streets.drain.commit(mesh,_drain)
	streets.paint.commit(mesh,_marking)
	streets.paving.commit(mesh,_paving)
	streets.kerb.commit(mesh,_kerb)
	streets.planting.commit(mesh,_planting)
	streets.fade.commit(mesh,_apron)
	streets.dust.commit(mesh,_dust)
	streets.litter.commit(mesh,_litter)
	if mesh.get_surface_count() == 0:
		return
	var node := MeshInstance3D.new()
	node.name = "Streets"
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(node)
	# The slab used to share a non-shadow-casting street mesh. Separate this
	# existing surface so bridges cast a shadow on the road (one node per tile;
	# no added material pass on tiles without bridges).
	if not streets.deck.empty():
		var bridge_mesh := ArrayMesh.new()
		streets.deck.commit(bridge_mesh,_bridge_mat)
		var bridge_node := MeshInstance3D.new()
		bridge_node.name = "FlyoverStructure"
		bridge_node.mesh = bridge_mesh
		bridge_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		chunk.add_child(bridge_node)
	for pieces: Array in streets.blocks.values():
		var small := ArrayMesh.new()
		pieces[0].commit(small,_plain)
		pieces[1].commit(small,_posters)
		if small.get_surface_count() == 0:
			continue
		var block := MeshInstance3D.new()
		block.name = "LaneSide"
		block.mesh = small
		block.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		block.visibility_range_end = 190.0
		block.visibility_range_end_margin = 8.0
		chunk.add_child(block)
	_add_barrier(chunk,"IslandBarrier",streets.barrier)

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

# Scene instances are created on the main thread. Workers reserve the same outlines
# for road traffic, pedestrians, vegetation and the chunk's static collision mesh.
const CITY_MODELS := {
	"institute": preload("res://assets/scenery/institute.glb"),
	"house_block": preload("res://assets/scenery/house_block.glb"),
	"utility_brick": preload("res://assets/scenery/utility_brick.glb"),
	"vacant_block": preload("res://assets/scenery/vacant_block.glb"),
	"terrace_shop": preload("res://assets/scenery/terrace_shop.glb"),
	"courtyard_house": preload("res://assets/scenery/courtyard_house.glb"),
	"water_drum": preload("res://assets/scenery/water_drum.glb"),
	"steel_barrel": preload("res://assets/scenery/steel_barrel.glb"),
	"street_bin": preload("res://assets/scenery/street_bin.glb"),
	"tea_shop": preload("res://assets/scenery/tea_shop.glb"),
	"24448328": preload("res://assets/scenery/jatiya_sangsad.glb"),
	"941979151": preload("res://assets/scenery/shaheed_minar.glb"),
	"bd_flag": preload("res://assets/scenery/bd_flag.glb"),
	"auto": preload("res://assets/scenery/dhaka_auto.glb"),
	"624024874": preload("res://assets/scenery/lalbagh_mosque.glb"),
	"376290169": preload("res://assets/scenery/motsho_bhaban.glb"),
	"monument": preload("res://assets/scenery/moder_gorob.glb"),
	"rickshaw": preload("res://assets/scenery/parked_rickshaw.glb"),
	"cart": preload("res://assets/scenery/vendor_cart.glb"),
}

func _landmark(job: TileJob, item: Dictionary) -> bool:
	var key := String(item.get("way",""))
	if key not in ["624024874","376290169","24448328","941979151"]:
		return false
	var ring := PackedVector2Array()
	for pair in item["footprint"]:
		ring.append(Vector2(pair[0],pair[1])+job.blocks.origin)
	if key == "24448328":
		# The plinth uses the full outline, including the north wing across the tile line.
		if ring.size() != 179 or not ring[0].is_equal_approx(job.blocks.origin+Vector2(69.759,34.361)):
			return false
		var anchor := job.blocks.origin+Vector2(84,-10)
		_place_model(job,key,anchor,0.0,ring,47.44,true)
		var roof: Vector3 = job.models.back()["position"]
		job.models.append({"key":"bd_flag","position":roof+Vector3.UP*47.44,"yaw":-0.075})
		return true
	if key == "941979151":
		# The mapped way describes the whole square. Only the stepped dais is solid.
		if ring.size() != 10:
			return false
		var site := job.blocks.origin+Vector2(175,124)
		if not Geometry2D.is_point_in_polygon(site,ring):
			return false
		var yaw := deg_to_rad(-138.0)
		var dais := PackedVector2Array()
		for corner: Vector2 in [Vector2(-18,-5),Vector2(18,-5),Vector2(18,9),Vector2(-18,9)]:
			dais.append(site+corner.rotated(-yaw))
		_place_model(job,key,site,yaw,dais,14.45,true)
		var rim := PackedVector3Array()
		for point in ring:
			var local := point-job.blocks.origin
			rim.append(Vector3(local.x,terrain.height_at(point)+0.055,local.y))
		var mid := Vector2(175,110)
		job.blocks.paving.fan(Vector3(mid.x,terrain.height_at(mid+job.blocks.origin)+0.055,mid.y),rim,0.25,job.blocks.origin)
		return true
	# Fall back to ordinary extrusion if road clipping has changed the site.
	if ring.size() != 4:
		return false
	var mosque := key == "624024874"
	var axis := ring[3]-ring[0] if mosque else ring[1]-ring[0]
	var width := 18.26 if mosque else 37.8
	var depth := 8.06 if mosque else 18.07
	if absf(axis.length()-width) > 0.25 or absf(BuildingMesher.area_of(ring)-width*depth) > 3.0:
		return false
	var center := (ring[0]+ring[1]+ring[2]+ring[3])*0.25
	_place_model(job,key,center,PI-axis.angle() if mosque else -axis.angle(),ring,13.0 if mosque else 43.0,true)
	return true

func _place_model(job: TileJob, key: String, center: Vector2, yaw: float, ring: PackedVector2Array, height: float, foundation: bool, model_scale: float = 1.0) -> void:
	var level := terrain.height_at(center)
	if foundation:
		for point in ring:
			level = maxf(level,terrain.height_at(point))
	var local := center-job.blocks.origin
	job.models.append({"key":key,"position":Vector3(local.x,level,local.y),"yaw":yaw,"scale":model_scale})
	job.blocks.reserve_model(ring,level,height,foundation)
	# Earlier reservations are indexed together after infill is complete.
	if key in ["monument","cart","auto","rickshaw"]:
		job.solids.add(ring)

func _street_models(job: TileJob) -> void:
	var interior := Rect2(job.blocks.origin,Vector2.ONE*chunk_size).grow(-12.0)
	var placed := {}
	for poi in job.pois:
		var label := String(poi.name).to_lower()
		var key: String
		if "auto rickshaw" in label or "সিএনজি স্ট্যান্ড" in label or poi.kind == "station" or (poi.kind == "taxi" and "rickshaw" not in label):
			key = "auto"
		elif poi.kind in ["bus_station","marketplace"] or "rickshaw" in label or "রিকশা স্ট্যান্ড" in label:
			key = "rickshaw"
		elif poi.kind == "fast_food" or "tea stall" in label or "চা স্টল" in label:
			key = "cart"
		else:
			continue
		if placed.has(key):
			continue
		var point: Vector2 = poi.p
		var nearest: RoadNetwork.Road
		var distance := 18.0
		var foot := Vector2.ZERO
		for road: RoadNetwork.Road in _network.near(point):
			if road.bridge or road.major:
				continue
			var hit := Geometry2D.get_closest_point_to_segment(point,road.a,road.b)
			if hit.distance_to(point) < distance:
				distance = hit.distance_to(point)
				nearest = road
				foot = hit
		if nearest == null:
			continue
		var side := nearest.dir.orthogonal()
		if side.dot(point-foot) < 0.0:
			side = -side
		var cart := key == "cart"
		var half := Vector2(1.32,0.85) if cart else Vector2(1.19,0.56)
		if key == "auto":
			half = Vector2(1.35,0.72)
		for offset: float in [0.0,3.5,-3.5,7.0,-7.0]:
			var center := foot+side*(nearest.half+2.25+half.y)+nearest.dir*offset
			if not interior.has_point(center) or not job.solids.clear(center,1.8):
				continue
			var level := terrain.height_at(center)
			if terrain.is_water(center) or _network.blocked(center,nearest,2.35):
				continue
			var along := nearest.dir*half.x
			var across := side*half.y
			var ring := PackedVector2Array([center-along-across,center+along-across,center+along+across,center-along+across])
			var clear := true
			for corner in ring:
				if absf(terrain.height_at(corner)-level) > 0.08 or terrain.is_water(corner) or _network.blocked(corner,nearest,1.4):
					clear = false
					break
			if clear:
				var yaw := atan2(-side.x,-side.y)
				_place_model(job,key,center,yaw if cart else yaw+PI*0.5,ring,2.08 if cart else 1.92,false)
				placed[key] = true
				break
		if placed.size() == 3:
			break

func _attach_models(job: TileJob) -> void:
	for entry in job.models:
		var model: Node3D
		if entry.key == "mapped_span_bridge":
			model = LocalEnvironment.make_span_bridge(float(entry.half_span))
		elif LocalEnvironment.SCENES.has(entry.key):
			model = LocalEnvironment.make_model(entry.key)
		else:
			var scene: PackedScene = CITY_MODELS[entry.key]
			model = scene.instantiate() as Node3D
		model.position = entry.position
		model.scale = Vector3.ONE*float(entry.get("scale",1.0))
		model.rotation.y = entry.yaw
		if entry.key in ["rickshaw","cart","monument","auto","water_drum","street_bin","steel_barrel"]:
			for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
				mesh.visibility_range_end = 135.0 if entry.key == "monument" else 72.0
				mesh.visibility_range_end_margin = 6.0
		job.chunk.add_child(model)

# Named campus/hospital anchor footprints from the bundled OSM extract.
# Only the existing mapped footprint is restyled; its dimensions are not replaced.
const INSTITUTION_ANCHORS := {
	"263802748":["Square Hospitals","hospital","স্কয়ার হাসপাতাল"],
	"464663187":["National Heart Foundation Hospital","hospital","ন্যাশনাল হার্ট ফাউন্ডেশন হাসপাতাল"],
	"380529177":["Dhaka College · Main Building","college","ঢাকা কলেজ"],
	"345028439":["Dhaka College · Main Building","college","ঢাকা কলেজ"],
	"1238985984":["East West University","university","ইস্ট ওয়েস্ট ইউনিভার্সিটি"],
	"223071218":["University of Dhaka · Faculty of Social Science","university","ঢাকা বিশ্ববিদ্যালয়"],
	"1036301057":["Dhaka Medical College Hospital","hospital","ঢাকা মেডিক্যাল কলেজ হাসপাতাল"],
	"296799763":["PG Hospital · Emergency","hospital","পিজি হাসপাতাল"],
	"296798802":["PG Hospital · Block D","hospital","পিজি হাসপাতাল"],
}

func _classify_building(item: Dictionary, origin: Vector2, pois: Array[Dictionary]) -> Dictionary:
	var ring := PackedVector2Array()
	for pair: Array in item.get("footprint",[]):
		ring.append(Vector2(float(pair[0]),float(pair[1]))+origin)
	var types := {"bank":"bank","hospital":"hospital","clinic":"clinic","school":"school","college":"college","university":"university","marketplace":"market","office":"office"}
	var detected: String = ""
	var conflict := false
	var named := not String(item.get("name","")).strip_edges().is_empty()
	for poi: Dictionary in pois:
		if not Geometry2D.is_point_in_polygon(poi.p,ring):
			continue
		var kind := String(poi.get("kind",""))
		if kind in ["tree","bus_stop","crossing","parking","bench","traffic_signals","shelter","ferry_terminal","boat_rental"]:
			continue
		named = named or not String(poi.get("name","")).strip_edges().is_empty() or not String(poi.get("bn","")).strip_edges().is_empty()
		if types.has(kind):
			var candidate := String(types[kind])
			conflict = conflict or (not detected.is_empty() and detected != candidate)
			detected = candidate
	var result := item.duplicate()
	var key := String(item.get("way",""))
	if _city_mode and INSTITUTION_ANCHORS.has(key):
		var identity: Array = INSTITUTION_ANCHORS[key]
		result["name"] = identity[0]
		result["type"] = identity[1]
		result["bn"] = identity[2]
		result["mapped_identity"] = true
		result["institution_anchor"] = true
		return result
	if named:
		result["mapped_identity"] = true
	if String(item.get("type","yes")) in ["yes","building"] and not detected.is_empty() and not conflict:
		result["type"] = detected
	return result

func _mesh_buildings(job: TileJob, buildings: Array) -> void:
	var blocks := BuildingMesher.new(_network,terrain,Vector2(job.tile)*chunk_size)
	blocks.detailed = _city_mode
	job.blocks = blocks
	var has_landmark := _city_mode and job.tile in [Vector2i(-2,6),Vector2i(5,-1),Vector2i(-5,-13),Vector2i(2,2)]
	for item in buildings:
		if item is Dictionary and item.get("footprint") is Array and not _hidden.has(String(item.get("way",""))):
			if not has_landmark or not _landmark(job,item):
				var before := blocks.footprints.size()
				var typed := _classify_building(item,blocks.origin,job.pois)
				blocks.add(typed)
				if blocks.footprints.size() > before:
					var ring: PackedVector2Array = blocks.footprints[before]
					job.mapped_sites.append(ring)
					var title := String(typed.get("name","")).strip_edges()
					if not title.is_empty():
						var point := Vector2.ZERO
						for v: Vector2 in ring:
							point += v/float(ring.size())
						if not Geometry2D.is_point_in_polygon(point,ring):
							var triangles := Geometry2D.triangulate_polygon(ring)
							if triangles.size() >= 3:
								point = (ring[triangles[0]]+ring[triangles[1]]+ring[triangles[2]])/3.0
						if Geometry2D.is_point_in_polygon(point,ring):
							job.pois.append({"id":"w"+String(item.get("way","")),"p":point,"kind":"building","name":title,"bn":typed.get("bn",""),"important":typed.get("institution_anchor",false)})
	for polygon in blocks.footprints+blocks.walls:
		job.solids.add(polygon)
	if _city_mode:
		_brac_campus(job)
	if _city_mode:
		_local_footbridge(job)
	var existing_footprints := blocks.footprints.size()
	var existing_walls := blocks.walls.size()
	_add_plots(job)
	for polygon in blocks.footprints.slice(existing_footprints)+blocks.walls.slice(existing_walls):
		job.solids.add(polygon)
	if _city_mode:
		# Moder Gorob in the Bangla Academy grounds, relative to the Dhaka origin.
		var site := Vector2(706.0,347.0)
		if Rect2(blocks.origin,Vector2.ONE*chunk_size).has_point(site) and job.solids.clear(site,1.8):
			var ring := PackedVector2Array([site+Vector2(-1.29,-1),site+Vector2(1.29,-1),site+Vector2(1.29,1),site+Vector2(-1.29,1)])
			_place_model(job,"monument",site,PI*0.5,ring,4.1,true)
		_street_models(job)

func _brac_campus(job: TileJob) -> void:
	# OSM w1239676644 marks the new campus but lacks a renderable building
	# outline in this extract. Original illustrative architectural proxy, not
	# an invented OSM building: conservative footprint at the actual POI.
	if job.tile != Vector2i(13,-18):
		return
	for poi: Dictionary in job.pois:
		if poi.id != "w1239676644":
			continue
		var site: Vector2 = poi.p
		var ring := PackedVector2Array()
		for corner: Vector2 in [Vector2(-31,-26),Vector2(31,-26),Vector2(31,26),Vector2(-31,26)]:
			ring.append(site+corner)
		for x in range(-30,31,10):
			for z in range(-25,26,10):
				var sample := site+Vector2(x,z)
				if _network.on_carriageway(sample,2.0) or not job.solids.clear(sample,3.0):
					return
		job.blocks.campus_proxy(site,ring)
		job.solids.add(ring)
		poi["important"] = true
		return

func _raise_buildings() -> void:
	if _raising == null:
		return
	var job := _raising
	_raising = null
	_trimming = job
	_attach_models(job)
	job.detail_keys = job.blocks.fine.keys()
	# A wall is solid as soon as it appears, even when balconies span several frames.
	_add_barrier(job.chunk,"BuildingBarrier",job.blocks.barrier)
	var tile := job.tile
	var chunk := job.chunk
	var blocks := job.blocks
	_dumps[tile] = job.streets.dumps
	_walkways[tile] = job.walkways
	_kerbs[tile] = job.kerbs
	_footprints[tile] = blocks.footprints
	_mapped_sites[tile] = job.mapped_sites
	_stations[tile] = blocks.stations
	station_revision += 1
	_slim_posts[tile] = blocks.posts+job.streets.posts
	if not job.streets.heap.empty():
		var heaps := ArrayMesh.new()
		job.streets.heap.commit(heaps,_heap)
		var pile := MeshInstance3D.new()
		pile.name = "RubbishHeaps"
		pile.mesh = heaps
		chunk.add_child(pile)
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
	if mesh.get_surface_count() == 0:
		return
	var node := MeshInstance3D.new()
	node.name = "Buildings"
	node.mesh = mesh
	chunk.add_child(node)

func _trim_buildings(spread: bool = false) -> void:
	if _trimming == null:
		return
	var chunk := _trimming.chunk
	var blocks := _trimming.blocks
	var deadline := Time.get_ticks_usec()+1500
	while _trimming.detail_cursor < _trimming.detail_keys.size():
		var key: Vector2i = _trimming.detail_keys[_trimming.detail_cursor]
		_trimming.detail_cursor += 1
		var pieces: Array = blocks.fine[key]
		var small := ArrayMesh.new()
		pieces[0].commit(small,_plain)
		pieces[1].commit(small,_rail_steel)
		pieces[2].commit(small,_tank)
		pieces[3].commit(small,_posters)
		if small.get_surface_count() == 0:
			continue
		var block := MeshInstance3D.new()
		block.name = "StreetFront"
		block.mesh = small
		block.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		block.visibility_range_end = 120.0
		block.visibility_range_end_margin = 8.0
		chunk.add_child(block)
		if spread and Time.get_ticks_usec() >= deadline:
			return
	_trimming = null

func _prepare_plots(job: TileJob) -> void:
	var tile := job.tile
	# Illustrative buildings on frontage that OpenStreetMap leaves empty; see tools/build_infill.py.
	if not _infill.has(tile):
		return
	var entry: PackedInt32Array = _infill[tile]
	var file := FileAccess.open(_directory.path_join("infill.bin"),FileAccess.READ)
	if file == null:
		return
	file.seek(int(entry[0]))
	var data := file.get_buffer(int(entry[1])*10)
	job.plots = data
	for i in data.size()/10:
		var at := i*10
		var center := Vector2(data.decode_s16(at),data.decode_s16(at+2))*0.1+Vector2(tile)*chunk_size
		var facing := Vector2.from_angle(data.decode_u16(at+4)/65536.0*TAU)
		var width := data[at+6]*0.25
		var depth := data[at+7]*0.25
		if data[at+8] == 1 and data[at+9] <= 3 and width >= 6.0 and depth >= 6.25 and _plot_clear_of_widening(center,facing,width,depth):
			var site := center+facing*(depth*0.5-3.05)
			if _reserve_tea(site,facing):
				job.shops[at] = site

func _add_plots(job: TileJob) -> void:
	var blocks := job.blocks
	var tile := job.tile
	var data := job.plots
	var replacements := 0
	var local_replacements := 0
	for i in data.size()/10:
		var at := i*10
		var center := Vector2(data.decode_s16(at),data.decode_s16(at+2))*0.1+Vector2(tile)*chunk_size
		var facing := Vector2.from_angle(data.decode_u16(at+4)/65536.0*TAU)
		var width := data[at+6]*0.25
		var depth := data[at+7]*0.25
		if not _plot_clear_of_widening(center,facing,width,depth):
			continue
		var side := facing.orthogonal()*width*0.5
		var forward := facing*depth*0.5
		var plot := PackedVector2Array([center-side-forward,center+side-forward,center+side+forward,center-side+forward])
		var reserved := false
		for ring: PackedVector2Array in job.bridge_approaches:
			if not Geometry2D.intersect_polygons(plot,ring).is_empty():
				reserved = true
				break
		if reserved:
			continue
		if data[at+8] == 2 and Vector2i((center*10.0).round()) in EXTRA_YARDS:
			blocks.add_plot(center,facing,width,depth,7,1)
			continue
		if job.shops.has(at):
			_tea_shop(job,job.shops[at],facing)
			continue
		if data[at+8] == 5 and _plot_model(job,"institute",center,facing,width,depth,0,1.0):
			# The supplied institute block serves as a college on the invented plots wide enough for it.
			continue
		var code := absi(hash(Vector2i((center*10.0).round())))
		# Keep the existing per-tile replacement budget; use only illustrative plots.
		if replacements < 7 and local_replacements < 5:
			var placed := false
			for local_key: String in LocalEnvironment.candidates(data[at+8],data[at+9],code):
				if _plot_model(job,local_key,center,facing,width,depth,code,1.0):
					replacements += 1
					local_replacements += 1
					placed = true
					break
			if placed:
				continue
		if replacements < 7 and data[at+8] <= 1 and data[at+9] <= 5:
			var key := _infill_style(data[at+8] == 1,data[at+9],code)
			if not key.is_empty() and _plot_model(job,key,center,facing,width,depth,code):
				replacements += 1
				continue
		blocks.add_plot(center,facing,width,depth,data[at+8],data[at+9])

# These are decorative infill plots only. Dimensions include the model's eaves and
# the setback for a prop. No mapped business or civic site changes identity.
const PLOT_MODELS := {
	"house_block": Vector3(10.30,12.78,5.08),
	"utility_brick": Vector3(7.45,3.24,5.64),
	"terrace_shop": Vector3(12.28,6.51,10.5),
	"courtyard_house": Vector3(12.35,7.06,12.35),
	"vacant_block": Vector3(8.7,5.65,8.7),
	"institute": Vector3(32.3,17.1,21.3)
}

func _infill_style(frontage: bool, floors: int, code: int) -> String:
	if floors == 1:
		return "utility_brick" if code%3 != 0 else ""
	if floors in [3,4,5] and not frontage and code%2 == 0:
		return "house_block"
	if floors != 2:
		return ""
	if frontage:
		return "terrace_shop" if code%2 == 0 else ""
	return "vacant_block" if code%7 == 0 else "courtyard_house"

func _plot_model(job: TileJob, key: String, center: Vector2, facing: Vector2, width: float, depth: float, code: int, model_scale: float = 0.88) -> bool:
	var size: Vector3 = (LocalEnvironment.SIZES[key] if LocalEnvironment.SIZES.has(key) else PLOT_MODELS[key])*model_scale
	var prop := ""
	if key == "utility_brick":
		prop = "water_drum" if code%2 == 0 else "steel_barrel"
	elif key == "terrace_shop":
		prop = "street_bin"
	var apron := 0.1 if key == "institute" else (0.15 if prop.is_empty() else 1.05)
	if width < size.x or depth < size.z+apron:
		return false
	var site := center+facing*((depth-size.z)*0.5-apron)
	var across := facing.orthogonal()*size.x*0.5
	var front := facing*size.z*0.5
	var ring := PackedVector2Array([site-across-front,site+across-front,site+across+front,site-across+front])
	var level := terrain.height_at(site)
	if terrain.is_water(site):
		return false
	for corner in ring:
		if terrain.is_water(corner) or absf(terrain.height_at(corner)-level) > (0.6 if key == "institute" else 0.20):
			return false
	var yaw := atan2(facing.x,facing.y)
	_place_model(job,key,site,yaw,ring,size.y,true,model_scale)
	if not prop.is_empty():
		var foot := site+front+facing*0.51+across*(0.76 if code%2 == 0 else -0.76)
		if not terrain.is_water(foot) and absf(terrain.height_at(foot)-level) < 0.15:
			var side := facing.orthogonal()*0.31
			var end := facing*0.34
			var outline := PackedVector2Array([foot-side-end,foot+side-end,foot+side+end,foot-side+end])
			_place_model(job,prop,foot,yaw,outline,1.0,false)
	return true

func _reserve_tea(site: Vector2, facing: Vector2) -> bool:
	# Keep the same choice across unloads, including neighbours across tile seams.
	var cell := Vector2i((site/100.0).floor())
	for x in range(cell.x-1,cell.x+2):
		for y in range(cell.y-1,cell.y+2):
			for other: Vector2 in _tea_sites.get(Vector2i(x,y),[]):
				var d := other.distance_squared_to(site)
				if d > 0.001 and d < 10000.0:
					return false
	var across := facing.orthogonal()*2.93
	var front := facing*2.99
	var ring := PackedVector2Array([site-across-front,site+across-front,site+across+front,site-across+front])
	var level := terrain.height_at(site)
	if terrain.is_water(site):
		return false
	for corner in ring:
		if terrain.is_water(corner) or absf(terrain.height_at(corner)-level) > 0.24:
			return false
	if not _tea_sites.has(cell):
		_tea_sites[cell] = []
	if not _tea_sites[cell].has(site):
		_tea_sites[cell].append(site)
	return true

func _tea_shop(job: TileJob, site: Vector2, facing: Vector2) -> void:
	var size: Vector3 = LocalEnvironment.SIZES["tea_stall"]
	var across := facing.orthogonal()*(size.x*0.5+0.06)
	var front := facing*(size.z*0.5+0.06)
	var ring := PackedVector2Array([site-across-front,site+across-front,site+across+front,site-across+front])
	# Site-selection retains a generous apron; physical collision matches the mesh.
	_place_model(job,"tea_stall",site,atan2(facing.x,facing.y),ring,size.y,true)

func _local_footbridge(job: TileJob) -> void:
	# Source-backed approximate crossings only. Resolve against actual road
	# centerlines and check approach/support footprints before reserving.
	var interior := Rect2(job.blocks.origin,Vector2.ONE*chunk_size)
	for record: Dictionary in _footbridge_sites:
		var point := Vector2(float(record.p[0]),float(record.p[1]))
		if not interior.has_point(point):
			continue
		var nearest: RoadNetwork.Road = null
		var distance := 26.0
		for road: RoadNetwork.Road in _network.near(point):
			if not road.major or road.bridge or _network.is_slip(road):
				continue
			var gap := Geometry2D.get_closest_point_to_segment(point,road.a,road.b).distance_to(point)
			if gap < distance:
				distance = gap
				nearest = road
		if nearest == null:
			continue
		var foot := Geometry2D.get_closest_point_to_segment(point,nearest.a,nearest.b)
		var across := nearest.dir.orthogonal()
		for shift: float in [0.0,4.0,-4.0,8.0,-8.0,12.0,-12.0]:
			var candidate := foot+nearest.dir*shift
			var low := -nearest.half
			var high := nearest.half
			for r: RoadNetwork.Road in _network.near(candidate):
				if r == nearest or r.bridge or not r.major or absf(r.dir.dot(nearest.dir))<0.85:
					continue
				var hit := Geometry2D.get_closest_point_to_segment(candidate,r.a,r.b)
				var offset := (hit-candidate).dot(across)
				if absf(offset) < 22.0 and absf((hit-candidate).dot(nearest.dir))<3.0:
					low = minf(low,offset-r.half)
					high = maxf(high,offset+r.half)
			var center := candidate+across*(low+high)*0.5
			var half_span := (high-low)*0.5+1.5
			if half_span > 20.0 or half_span < 3.5:
				continue
			for direction: float in [1.0,-1.0]:
				var heading := nearest.dir*direction
				var clear := true
				var ground := terrain.height_at(center)
				var rings: Array[PackedVector2Array] = []
				for side: float in [-1.0,1.0]:
					var start := center+across*half_span*side
					var end := start+heading*12.5
					var edge := across*1.0
					var ring := PackedVector2Array([start-edge-heading*0.4,start+edge-heading*0.4,end+edge,end-edge])
					rings.append(ring)
					for i in 14:
						for off: float in [-0.85,0.0,0.85]:
							var sample := start.lerp(end,float(i)/13.0)+across*off
							if not is_open(sample,0.15,job) or _network.on_carriageway(sample,0.10) or terrain.is_water(sample) or absf(terrain.height_at(sample)-ground)>0.9:
								clear = false
				if not clear:
					continue
				# Reject overhead clashes across the full span, not merely slab supports.
				for i in ceili(half_span*2.0)+1:
					var sample := center+across*lerpf(-half_span,half_span,float(i)/maxi(1,ceili(half_span*2.0)))
					if _network.under_flyover(sample):
						clear = false
				if not clear:
					continue
				var local := center-job.blocks.origin
				job.models.append({"key":"mapped_span_bridge","position":Vector3(local.x,ground,local.y),"yaw":atan2(heading.x,heading.y),"half_span":half_span})
				for ring in rings:
					job.bridge_approaches.append(ring)
					job.blocks.footprints.append(ring)
					job.solids.add(ring)
				return

func is_open(point: Vector2, margin: float, job: TileJob = null) -> bool:
	# False inside or within margin of any building or boundary wall. A tile still being worked out brings its own.
	var cell := Vector2i((point/chunk_size).floor())
	for tile in _neighbourhood(cell):
		if job != null and tile == job.tile:
			if not job.solids.clear(point,margin):
				return false
		elif _solids.has(tile):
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

func fixtures() -> Array[Vector3]:
	# Trunks, lamp posts and the like: x, y and radius.
	return _scenery.posts()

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


func _bridge_samples(xz: Vector2) -> Array[Vector2]:
	# Height and centreline distance for every loaded deck at this position.
	# Check adjacent tiles as a carriageway can overlap the chunk boundary.
	var samples: Array[Vector2] = []
	var ground := terrain.height_at(xz)
	var cell := Vector2i((xz/chunk_size).floor())
	for tile in _neighbourhood(cell):
		if tile != cell and not Rect2(Vector2(tile)*chunk_size,Vector2.ONE*chunk_size).grow(16.0).has_point(xz):
			continue
		for road: Dictionary in _bridges.get(tile,[]):
			var a: Vector2 = road["a"]
			var b: Vector2 = road["b"]
			var length_squared := a.distance_squared_to(b)
			if length_squared < 0.0001:
				continue
			var point := Geometry2D.get_closest_point_to_segment(xz,a,b)
			var distance := point.distance_to(xz)
			if distance > float(road["width"])+0.3:
				continue
			var along := clampf((point-a).dot(b-a)/length_squared,0.0,1.0)
			samples.append(Vector2(ground+StreetMesher.DECK+lerpf(float(road["offset"][0]),float(road["offset"][1]),along),distance))
	return samples

func surface_near(xz: Vector2, level: float = INF) -> float:
	# Follow the deck closest to the vehicle's existing height rather than the
	# highest reachable deck, which depended on tile iteration order at junctions.
	const STEP := 0.9
	var surface_road := INF
	for road: RoadNetwork.Road in _network.near(xz):
		if not road.bridge:
			var away := Geometry2D.get_closest_point_to_segment(xz,road.a,road.b).distance_to(xz)
			if away < road.half:
				surface_road = minf(surface_road,away)
	var ground := terrain.height_at(xz)
	if level == INF:
		level = ground
	var samples := _bridge_samples(xz)
	var base := ground+StreetMesher.DECK if terrain.available() or not samples.is_empty() else ground
	var best := base
	var best_score := INF
	var held := absf(base-level) <= STEP
	var on_deck := level-base > STEP
	for sample in samples:
		var deck := sample.x
		var distance := sample.y
		var delta := absf(deck-level)
		if deck-base < 1.4 and not on_deck and surface_road < distance-0.05:
			continue
		# At a ramp entrance the nearest centreline wins; on the deck, height
		# continuity wins, so overlapping/adjacent ramps cannot pull a car upward.
		var score := delta*4.0+distance*0.2 if on_deck else distance+delta*0.5
		if delta <= STEP and (score < best_score or (is_equal_approx(score,best_score) and deck < best)):
			best = deck
			best_score = score
		elif delta > STEP and not held and best_score == INF and delta < absf(best-level):
			best = deck
	return best+((bump_at(xz)+pothole_at(xz)) if best-ground < 1.0 else 0.0)

func bump_at(xz: Vector2) -> float:
	# Rise of the nearest speed breaker under this spot.
	for bump: Dictionary in _bumps.get(Vector2i((xz/chunk_size).floor()),[]):
		var offset: Vector2 = xz-bump["at"]
		var along := absf(offset.dot(bump["dir"]))
		if along < StreetMesher.BUMP_HALF and absf(offset.dot(bump["dir"].orthogonal())) < float(bump["half"]):
			return StreetMesher.BUMP_RISE*cos(along/StreetMesher.BUMP_HALF*PI*0.5)
	return 0.0

func pothole_at(point: Vector2) -> float:
	for tile in _neighbourhood(Vector2i((point/chunk_size).floor())):
		for pit: Dictionary in _potholes.get(tile,[]):
			var relative := point.distance_to(pit.at)/float(pit.radius)
			if relative < 1.0:
				return -float(pit.depth)*(1.0-relative*relative)
	return 0.0

func gather(store: String) -> Array:
	var result: Array = []
	for items: Array in (get(store) as Dictionary).values():
		result.append_array(items)
	return result

func kerbs_at(xz: Vector2) -> Array:
	var cell := Vector2i((xz/StreetMesher.KERB_CELL).floor())
	var result: Array = []
	for tile in _neighbourhood(Vector2i((xz/chunk_size).floor())):
		if _kerbs.has(tile) and _kerbs[tile].has(cell):
			result.append_array(_kerbs[tile][cell])
	return result

static func over_kerb(point: Vector2, kerbs: Array) -> Array:
	# How far a point lies beyond a kerb, on the footpath, and which way is back: [depth, outward].
	var deepest: float = 0.0
	var out := Vector2.ZERO
	for kerb: Array in kerbs:
		var offset: Vector2 = point-Vector2(kerb[0])
		var along: float = offset.dot(kerb[1])
		if along < 0.0 or along > float(kerb[2]):
			continue
		var depth: float = offset.dot(kerb[3])
		if depth > deepest and depth < StreetMesher.FOOTPATH+0.4:
			deepest = depth
			out = kerb[3]
	return [deepest,out]

func sidewalk_rise_at(point: Vector2) -> float:
	var depth := float(over_kerb(point,kerbs_at(point))[0])
	# A rounded 12 cm curb lip rather than an infinitely high wall.
	return StreetMesher.FOOTPATH_RISE*smoothstep(0.0,0.12,depth) if depth <= StreetMesher.FOOTPATH else 0.0

func player_surface(xz: Vector2, level: float) -> float:
	var surface := surface_near(xz,level)
	return surface+sidewalk_rise_at(xz) if surface-terrain.height_at(xz) < 1.0 else surface

func kerb_shift(corners: PackedVector2Array, moved: Vector2) -> Vector2:
	# What to add to a move so the vehicle stays off the footpath. One that already stands on it may leave.
	var middle := (corners[0]+corners[2])*0.5
	for open in dropped_kerbs:
		if open.distance_squared_to(middle) < 196.0:
			return Vector2.ZERO
	for tile in _neighbourhood(Vector2i((middle/chunk_size).floor())):
		for station: Dictionary in _stations.get(tile,[]):
			if Vector2(station["gate"]).distance_squared_to(middle) < 121.0:
				return Vector2.ZERO
	var kerbs: Array = []
	var shift := Vector2.ZERO
	for corner in corners:
		kerbs = kerbs_at(corner)
		if kerbs.is_empty():
			continue
		var now := over_kerb(corner+shift,kerbs)
		if float(now[0]) > 0.05 and float(over_kerb(corner-moved,kerbs)[0]) < 0.45:
			shift -= Vector2(now[1])*(float(now[0])-0.05)
	return shift

func can_drive_at(xz: Vector2) -> bool:
	# A road crossing a tile seam still permits travel over water on its deck.
	if not _bridge_samples(xz).is_empty():
		return true
	return not terrain.is_water(xz) or surface_height(xz)-terrain.height_at(xz) > 0.5

func active_roads() -> Array[Dictionary]:
	if _listed_revision != road_revision:
		_road_list = []
		for roads: Array in _road_cache.values():
			_road_list.append_array(roads)
		_listed_revision = road_revision
	return _road_list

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
					if _network.road_below(foot,level,0.95) or not is_open(foot,0.95):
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

