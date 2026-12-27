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
	var network := RoadNetwork.new()
	network.add_tile(Vector2i.ZERO,[{"a":[0,0],"b":[50,0],"class":"primary","bridge":true,"width":8.0,"deck_offset":[5.0,5.0]}],Vector2.ZERO)
	assert(network.under_flyover(Vector2(25,3.8)))
	assert(not network.under_flyover(Vector2(25,4.5)))
	assert(not network.under_flyover(Vector2(-1,0)))
	assert(not network.under_flyover(Vector2(51,0)))
	# Verify the ground treatment emits existing dust and paving batches only
	# beneath an elevated bridge, not outside its footprint.
	var island_network := RoadNetwork.new()
	island_network.add_tile(Vector2i.ZERO,[
		{"a":[0,0],"b":[50,0],"class":"primary","bridge":true,"width":10.0,"deck_offset":[5.0,5.0]},
		{"a":[0,7],"b":[50,7],"class":"primary","width":5.0,"oneway":"yes"}
	],Vector2.ZERO)
	var side_road: RoadNetwork.Road = island_network.roads(Vector2i.ZERO)[1]
	var shaded_mesher := StreetMesher.new(island_network,TerrainGrid.new(),Vector2.ZERO)
	shaded_mesher._island_run(side_road,5.0,45.0,5.0,5.0,1.0)
	assert(not shaded_mesher.dust.empty() and not shaded_mesher.paving.empty())
	var sunny_mesher := StreetMesher.new(island_network,TerrainGrid.new(),Vector2.ZERO)
	sunny_mesher._island_run(side_road,5.0,45.0,5.0,5.0,-1.0)
	assert(sunny_mesher.dust.empty() and not sunny_mesher.planting.empty())
	assert(DayCycle.LOOKS[DayCycle.Part.NOON]["fill_power"] < 0.5)
	assert(DayCycle.LOOKS[DayCycle.Part.NOON]["power"] > 1.0)
	var scenery := StreetScenery.new()
	root.add_child(scenery)
	assert(scenery._crowns.size() == StreetScenery.SHAPE_COUNT and scenery._far_crowns.size() == StreetScenery.SHAPE_COUNT)
	for i in StreetScenery.SHAPE_COUNT:
		if i == StreetScenery.Shape.PALM:
			continue
		var near_mesh := scenery._crowns[i].mesh
		var far_mesh := scenery._far_crowns[i].mesh
		assert(near_mesh.get_faces().size()/3 <= 260)
		assert(far_mesh.get_faces().size() < near_mesh.get_faces().size())
	assert(scenery._woods[0].instance_count == StreetScenery.MAX_TREES)
	scenery.queue_free()
	print("PASS: nominal arterial widening, unmodified source and local widths, shared AI lane clearance, overlay/plot clearance, bounded tree LOD batches, covered median surface, sunny median and daylight parameters")
	quit()
