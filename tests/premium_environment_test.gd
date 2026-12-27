extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var net := RoadNetwork.new()
	net.add_tile(Vector2i.ZERO,[
		{"a":[-20,0],"b":[0,0],"width":8.0,"way":"deck","bridge":true,"deck_offset":[1.0,3.0]},
		{"a":[0,0],"b":[20,8],"width":8.0,"way":"deck","bridge":true,"deck_offset":[3.0,5.0]},
		{"a":[0,0],"b":[30,0],"width":8.0,"way":"ground","deck_offset":[0.0,0.0]},
	],Vector2.ZERO)
	net.miter(Vector2i.ZERO)
	var first: RoadNetwork.Road = net.roads(Vector2i.ZERO)[0]
	var second: RoadNetwork.Road = net.roads(Vector2i.ZERO)[1]
	assert(net.partner(first,first.b) == second)
	for side: float in [-1.0,1.0]:
		assert(first.at(first.length,(first.half-0.30)*side).distance_to(second.at(0,(second.half-0.30)*side)) < 0.001)
		assert(not net.deck_shared(first.at(first.length,(first.half+0.06)*side),first))
	var mesher := StreetMesher.new(net,TerrainGrid.new(),Vector2.ZERO)
	mesher._deck(first)
	mesher._deck(second)
	assert(mesher.deck.normals.has(Vector3.DOWN))
	assert(not mesher.barrier.is_empty())
	var top := 5.0+StreetMesher.DECK+StreetMesher.PARAPET_HEIGHT
	var high := -INF
	for point in mesher.barrier:
		high = maxf(high,point.y)
	assert(is_equal_approx(top,high))
	var stream := WorldStream.new()
	var xz := Vector2(499.0,0.0)
	stream._bridges[Vector2i(1,0)] = [
		{"a":Vector2(500,-10),"b":Vector2(500,10),"width":4.0,"offset":[5.6,5.6]},
		{"a":Vector2(500,-10),"b":Vector2(500,10),"width":4.0,"offset":[5.0,5.0]},
	]
	assert(stream._bridge_samples(xz).size() == 2)
	assert(is_equal_approx(stream.surface_near(xz,5.22),5.0+StreetMesher.DECK))
	assert(is_equal_approx(stream.surface_near(xz,0.16),StreetMesher.DECK))
	assert(stream.can_drive_at(xz))
	stream.free()
	# Shaped Bengali letters are physical geometry, fitted inside the sign.
	var sign := ArchitectureSign.letters("কমিউনিটি ব্যাংক",4.0,0.6,Color.WHITE)
	var bounds := sign.mesh.get_aabb()
	assert(bounds.size.z > 0.0 and bounds.size.x*sign.scale.x <= 4.0*0.88+0.001)
	sign.free()
	print("PASS: grade-separated miter, closed underside, visible barrier height, adjacent-tile deck height continuity, raised Bangla text")
	quit()
