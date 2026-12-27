extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var row := {"a":[0,0],"b":[50,0],"class":"primary","width":6.2,"lane_count":2,"oneway":"yes"}
	var width := RoadNetwork.design_width(row)
	assert(is_equal_approx(width,7.16))
	assert(is_equal_approx(float(row["width"]),6.2))
	assert(is_equal_approx(RoadNetwork.design_width({"class":"primary","width":9.3,"lane_count":3}),10.56))
	assert(is_equal_approx(RoadNetwork.design_width({"class":"residential","width":6.2,"lane_count":2}),6.2))
	assert(is_equal_approx(RoadNetwork.design_width({"class":"primary","width":6.2,"lane_count":2,"bridge":true}),6.2))
	assert(is_equal_approx(RoadNetwork.design_width({"class":"primary","width":6.75,"lane_count":2}),6.75))
	var edge := {"width":width,"lane_count":2,"one_way":true,"bridge":false}
	var traffic := TrafficAI.new()
	assert(traffic.lanes(edge) == 2)
	assert(is_equal_approx(traffic.lane_width(edge),3.4))
	assert(traffic.fits_lane(edge,2.92))
	assert(not traffic.fits_lane({"width":6.2,"lane_count":2,"one_way":true,"bridge":false},2.92))
	traffic.free()
	var stream := WorldStream.new()
	stream._city_mode = true
	row["render_width"] = width
	stream.network().add_tile(Vector2i.ZERO,[row],Vector2.ZERO)
	var road: RoadNetwork.Road = stream.network().roads(Vector2i.ZERO)[0]
	assert(is_equal_approx(road.source_half,3.1))
	assert(is_equal_approx(road.half,3.58))
	var item := {"way":"test","footprint":[[5,3.25],[10,3.25],[10,8],[5,8]]}
	var clipped := stream._clear_design_width(Vector2i.ZERO,[item])
	assert(not clipped.is_empty())
	for piece: Dictionary in clipped:
		for pair: Array in piece["footprint"]:
			assert(float(pair[1]) >= road.half+0.29)
	assert(not stream._plot_clear_of_widening(Vector2(7.5,4.2),Vector2(0,-1),4,2))
	assert(stream._plot_clear_of_widening(Vector2(7.5,8),Vector2(0,-1),4,2))
	stream.free()
	var scenery := StreetScenery.new()
	root.add_child(scenery)
	assert(scenery._crowns.size() == 4 and scenery._far_crowns.size() == 4)
	for i in 3:
		var near_mesh := scenery._crowns[i].mesh
		var far_mesh := scenery._far_crowns[i].mesh
		assert(near_mesh.get_faces().size()/3 <= 260)
		assert(far_mesh.get_faces().size() < near_mesh.get_faces().size())
	assert(scenery._woods[0].instance_count == StreetScenery.MAX_TREES)
	scenery.queue_free()
	print("PASS: nominal arterial widening, unmodified source and local widths, shared AI lane clearance, overlay/plot clearance, bounded tree LOD batches")
	quit()
