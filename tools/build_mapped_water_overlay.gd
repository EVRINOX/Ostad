extends SceneTree
# Offline regeneration: godot --headless --script res://tools/build_mapped_water_overlay.gd -- world/regions/dhaka_city
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Supply the region directory")
		quit(1)
		return
	var directory: String = args[0]
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("manifest.json")))
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("tile_index.json")))
	var entry: Array = index["8_-14.json"]
	var source := FileAccess.open(directory.path_join("tiles_%03d.bin" % int(entry[0])),FileAccess.READ)
	source.seek(int(entry[1]))
	var bytes := source.get_buffer(int(entry[2])).decompress(int(entry[3]),FileAccess.COMPRESSION_DEFLATE)
	var data: Dictionary = JSON.parse_string(bytes.get_string_from_utf8())
	var size := float(manifest["chunk_m"])
	var ring := PackedVector2Array()
	for water: Dictionary in data.water:
		if String(water.way) != "315929350":
			continue
		for pair: Array in water.footprint:
			ring.append(Vector2(pair[0],pair[1])+Vector2(8,-14)*size)
	if ring.size()<3:
		push_error("Original OSM water feature not found")
		quit(1)
		return
	var low := ring[0]
	var high := ring[0]
	for p: Vector2 in ring:
		low = low.min(p)
		high = high.max(p)
	var tiles := {}
	for x in range(floori(low.x/size),ceili(high.x/size)):
		for y in range(floori(low.y/size),ceili(high.y/size)):
			var start := Vector2(x,y)*size
			var rect := PackedVector2Array([start,start+Vector2(size,0),start+Vector2(size,size),start+Vector2(0,size)])
			var features := []
			for part: PackedVector2Array in Geometry2D.intersect_polygons(ring,rect):
				if part.size()<3 or Geometry2D.triangulate_polygon(part).is_empty():
					continue
				var points := []
				for v: Vector2 in part:
					points.append([snappedf(v.x-start.x,0.01),snappedf(v.y-start.y,0.01)])
				features.append({"way":"315929350","footprint":points})
			if not features.is_empty():
				tiles["%d_%d"%[x,y]]=features
	var file := FileAccess.open(directory.path_join("mapped_water_overlay.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"description":"Clipped tile coverage of existing OSM way 315929350, source tiles_%03d.bin (8_-14); no new shoreline inferred." % int(entry[0]),"ways":["315929350"],"tiles":tiles}))
	print("CLIPPED TILES ",tiles.size())
	quit()
