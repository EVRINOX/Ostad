class_name TerrainGrid
extends RefCounted

var origin: Vector2
var step_m: float = 25.0
var width: int
var depth: int
var water_rows: Array = []
var mapped_water: Dictionary = {}
var mapped_tile_size: float = 250.0
var water_level: float = 0.0
# Averaging radius in samples.
var smoothing: int = 0
# One height per grid corner, row by row. Never changes after open(), so any thread may read it.
var _level := PackedFloat32Array()
var _patches := FastNoiseLite.new()

func _init() -> void:
	_patches.frequency = 0.011

func open(path: String) -> bool:
	water_rows.clear()
	mapped_water.clear()
	_level.clear()
	if not FileAccess.file_exists(path):
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or data.get("version") != 1 or not data.get("rows") is Array:
		return false
	width = int(data.get("width",0))
	depth = int(data.get("depth",0))
	step_m = float(data.get("step_m",0))
	if width < 2 or depth < 2 or width*depth > 500000 or step_m <= 0 or data["rows"].size() != depth:
		return false
	var start: Variant = data.get("origin_xz")
	if not start is Array or start.size() != 2:
		return false
	origin = Vector2(float(start[0]),float(start[1]))
	for row in data["rows"]:
		if not row is Array or row.size() != width:
			return false
	var samples := PackedFloat64Array()
	samples.resize(width*depth)
	for z in depth:
		var row: Array = data["rows"][z]
		for x in width:
			samples[z*width+x] = row[x]
	_flatten(samples)
	var water_path: String = path.get_base_dir().path_join("water.json")
	if FileAccess.file_exists(water_path):
		var water: Variant = JSON.parse_string(FileAccess.get_file_as_string(water_path))
		if water is Dictionary and water.get("rows") is Array and water["rows"].size() == depth-1:
			var valid: bool = true
			for row in water["rows"]:
				if not row is String or row.length() != width-1:
					valid = false
			if valid:
				water_rows = water["rows"]
				water_level = float(water.get("level_m",0.0))
	return true

func available() -> bool:
	return not _level.is_empty()

func corners() -> PackedFloat32Array:
	return _level

func _flatten(samples: PackedFloat64Array) -> void:
	_level.resize(width*depth)
	if smoothing == 0:
		for i in samples.size():
			_level[i] = samples[i]
		return
	# Box average with running sums: first along each row, then down each column.
	var across := PackedFloat64Array()
	across.resize(width*depth)
	for z in depth:
		var total: float = 0.0
		var base := z*width
		for x in mini(smoothing,width):
			total += samples[base+x]
		for x in width:
			if x+smoothing < width:
				total += samples[base+x+smoothing]
			if x-smoothing-1 >= 0:
				total -= samples[base+x-smoothing-1]
			across[base+x] = total/(mini(width-1,x+smoothing)-maxi(0,x-smoothing)+1)
	for x in width:
		var total: float = 0.0
		for z in mini(smoothing,depth):
			total += across[z*width+x]
		for z in depth:
			if z+smoothing < depth:
				total += across[(z+smoothing)*width+x]
			if z-smoothing-1 >= 0:
				total -= across[(z-smoothing-1)*width+x]
			_level[z*width+x] = total/(mini(depth-1,z+smoothing)-maxi(0,z-smoothing)+1)

func height_at(xz: Vector2) -> float:
	if _level.is_empty():
		return 0.0
	if _raster_water(xz):
		return water_level
	var grid := ((xz-origin)/step_m).clamp(Vector2.ZERO,Vector2(width-1,depth-1))
	var x: int = mini(floori(grid.x),width-2)
	var z: int = mini(floori(grid.y),depth-2)
	var u: float = grid.x-x
	var v: float = grid.y-z
	var a: float = _level[z*width+x]
	var b: float = _level[z*width+x+1]
	var c: float = _level[(z+1)*width+x]
	var d: float = _level[(z+1)*width+x+1]
	# Match the two triangles used by the terrain mesh.
	return a+(b-a)*u+(c-a)*v if u+v <= 1.0 else d+(c-d)*(1-u)+(b-d)*(1-v)

func add_mapped_water(tile: Vector2i, ring: PackedVector2Array, size: float) -> void:
	mapped_tile_size = size
	if ring.size() < 3:
		return
	if not mapped_water.has(tile):
		mapped_water[tile] = []
	mapped_water[tile].append(ring)

func is_water(xz: Vector2) -> bool:
	if _raster_water(xz):
		return true
	for ring: PackedVector2Array in mapped_water.get(Vector2i((xz/mapped_tile_size).floor()),[]):
		if Geometry2D.is_point_in_polygon(xz,ring):
			return true
	return false

func _raster_water(xz: Vector2) -> bool:
	if water_rows.is_empty():
		return false
	var cell := Vector2i(((xz-origin)/step_m).floor())
	return cell.x >= 0 and cell.x < width-1 and cell.y >= 0 and cell.y < depth-1 and water_rows[cell.y][cell.x] == "1"

func build_mesh(tile_origin: Vector2, size: float, water_only: bool = false, urban: bool = false) -> ArrayMesh:
	var prepared := prepare_surface(tile_origin,size,water_only,urban)
	return prepared.commit() if prepared != null else null

# SurfaceTool owns only data until commit. Each streaming job builds its own.
func prepare_surface(tile_origin: Vector2, size: float, water_only: bool = false, urban: bool = false) -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count: int = ceili(size/step_m)
	var vertices: int = 0
	for z in count:
		for x in count:
			var a := Vector2(x*step_m,z*step_m)
			if _raster_water(a+tile_origin+Vector2.ONE*step_m*0.5) != water_only:
				continue
			var b := Vector2(minf(a.x+step_m,size),a.y)
			var c := Vector2(a.x,minf(a.y+step_m,size))
			var d := Vector2(b.x,c.y)
			for point: Vector2 in [a,b,c,c,b,d]:
				surface.set_uv((point+tile_origin)/(5.0 if urban else 16.0))
				if urban:
					# Broad patches of worn grass between bare, dusty plots.
					var grass := smoothstep(-0.18,0.30,_patches.get_noise_2dv(point+tile_origin))
					surface.set_color(Color("#bdb3a2").lerp(Color("#7d9156"),grass*0.9))
				else:
					surface.set_color(Color.WHITE)
				surface.add_vertex(Vector3(point.x,water_level if water_only else height_at(point+tile_origin),point.y))
				vertices += 1
	if vertices == 0:
		return null
	surface.generate_normals()
	surface.index()
	return surface

