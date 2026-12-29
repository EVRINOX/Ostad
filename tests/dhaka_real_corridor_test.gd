extends SceneTree
# Real packed OSM map; unlike dhaka_corridor_test this is not a synthetic fixture.
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var label := CityDetails.mapped_letters("শিল্পকলা একাডেমি ও ব্যাংক",3.2)
	assert(label.text == "শিল্পকলা একাডেমি ও ব্যাংক" and label.pixel_size > 0.0)
	assert(label.shaded and not label.double_sided)
	label.free()
	var stream := WorldStream.new()
	root.add_child(stream)
	assert(stream.open_region("res://world/regions/dhaka_city"))
	assert(stream._water_overlay.size() == 33)
	var area := 0.0
	for features: Array in stream._water_overlay.values():
		for feature: Dictionary in features:
			assert(String(feature.way) == "315929350")
			var ring := PackedVector2Array()
			for p: Array in feature.footprint:
				ring.append(Vector2(p[0],p[1]))
			area += BuildingMesher.area_of(ring)
	assert(absf(area-714767.46)<5.0)
	for point: Vector2 in [Vector2(2950,-3200),Vector2(3412,-3927),Vector2(2000,-3500),Vector2(7,-2813),Vector2(1067.79,-6520.48)]:
		stream.update_center(point,false)
		assert(stream.loaded_count() == 9)
		if point in [Vector2(3412,-3927),Vector2(2000,-3500)]:
			assert(stream.find_children("MappedWater","MeshInstance3D",true,false).size() >= 5)
		if point in [Vector2(7,-2813),Vector2(1067.79,-6520.48)]:
			assert(stream.find_children("MappedPedestrianBridge","Node3D",true,false).size() == 1)
		for ring: PackedVector2Array in stream.gather("_footprints"):
			var center := Vector2.ZERO
			for p: Vector2 in ring:
				center += p/float(ring.size())
			assert(not stream.network().in_median(center))
		await process_frame
	print("PASS: actual Rampura/Farmgate/Kakoli, clipped Hatirjheel polygon, bounded tiles and median clearance")
	quit()
