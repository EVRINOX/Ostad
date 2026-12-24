class_name TerrainGrid
extends RefCounted

var origin: Vector2
var step_m: float = 25.0
var width: int
var depth: int
var rows: Array = []
var water_rows: Array = []
var water_level: float = 0.0
# Averaging radius in samples; results are cached per corner on first use.
var smoothing: int = 0
var _smooth := PackedFloat32Array()
var _patches := FastNoiseLite.new()

func open(path: String) -> bool:
	rows.clear()
	water_rows.clear()
	_smooth.clear()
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
	rows = data["rows"]
	if smoothing > 0:
		_smooth.resize(width*depth)
		_smooth.fill(INF)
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
	return not rows.is_empty()

func _corner(x: int, z: int) -> float:
	if smoothing == 0:
		return float(rows[z][x])
	var key := z*width+x
	if _smooth[key] != INF:
		return _smooth[key]
	var total: float = 0.0
	var count: int = 0
	for dz in range(maxi(0,z-smoothing),mini(depth,z+smoothing+1)):
		var row: Array = rows[dz]
		for dx in range(maxi(0,x-smoothing),mini(width,x+smoothing+1)):
			total += float(row[dx])
			count += 1
	_smooth[key] = total/count
	return _smooth[key]

func height_at(xz: Vector2) -> float:
	if rows.is_empty():
		return 0.0
	if is_water(xz):
		return water_level
	var grid := ((xz-origin)/step_m).clamp(Vector2.ZERO,Vector2(width-1,depth-1))
	var x: int = mini(floori(grid.x),width-2)
	var z: int = mini(floori(grid.y),depth-2)
	var u: float = grid.x-x
	var v: float = grid.y-z
	var a: float = _corner(x,z)
	var b: float = _corner(x+1,z)
	var c: float = _corner(x,z+1)
	var d: float = _corner(x+1,z+1)
	# Match the two triangles used by the terrain mesh.
	return a+(b-a)*u+(c-a)*v if u+v <= 1.0 else d+(c-d)*(1-u)+(b-d)*(1-v)

func is_water(xz: Vector2) -> bool:
	if water_rows.is_empty():
		return false
	var cell := Vector2i(((xz-origin)/step_m).floor())
	return cell.x >= 0 and cell.x < width-1 and cell.y >= 0 and cell.y < depth-1 and water_rows[cell.y][cell.x] == "1"

func build_mesh(tile_origin: Vector2, size: float, water_only: bool = false, urban: bool = false) -> ArrayMesh:
	_patches.frequency = 0.011
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count: int = ceili(size/step_m)
	var vertices: int = 0
	for z in count:
		for x in count:
			var a := Vector2(x*step_m,z*step_m)
			if is_water(a+tile_origin+Vector2.ONE*step_m*0.5) != water_only:
				continue
			var b := Vector2(minf(a.x+step_m,size),a.y)
			var c := Vector2(a.x,minf(a.y+step_m,size))
			var d := Vector2(b.x,c.y)
			for point: Vector2 in [a,b,c,c,b,d]:
				surface.set_uv((point+tile_origin)/(5.0 if urban else 16.0))
				if urban:
					# Broad patches of worn grass between bare, dusty plots.
					var grass := smoothstep(0.05,0.45,_patches.get_noise_2dv(point+tile_origin))
					surface.set_color(Color("#cfc8bb").lerp(Color("#8a9a66"),grass*0.85))
				else:
					surface.set_color(Color.WHITE)
				surface.add_vertex(Vector3(point.x,water_level if water_only else height_at(point+tile_origin),point.y))
				vertices += 1
	if vertices == 0:
		return null
	surface.generate_normals()
	surface.index()
	return surface.commit()
