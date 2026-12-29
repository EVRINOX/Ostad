extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var stream := WorldStream.new()
	stream._city_mode = true
	var network := stream.network()
	network.add_tile(Vector2i.ZERO,[
		{"a":[0,0],"b":[100,0],"class":"primary","width":7.8,"oneway":"yes"},
		{"a":[100,14],"b":[0,14],"class":"primary","width":7.8,"oneway":"yes"},
		{"a":[50,0],"b":[50,14],"class":"primary","width":4.0,"name":"U-Loop","oneway":"yes"},
		{"a":[80,0],"b":[80,14],"class":"primary","width":4.0,"name":"U-Loop","bridge":true,"deck_offset":[5.0,5.0]}
	],Vector2.ZERO)
	var road: RoadNetwork.Road = network.roads(Vector2i.ZERO)[0]
	assert(network.in_median(Vector2(25,7)))
	assert(not network.in_median(Vector2(25,-7)))
	assert(network.island_open(Vector2(50,7),road,false))
	assert(not network.island_open(Vector2(25,7),road,false))
	assert(not network.island_open(Vector2(80,7),road,false))
	var building := {"way":"median","footprint":[[20,5],[30,5],[30,9],[20,9]]}
	assert(stream._clear_design_width(Vector2i.ZERO,[building]).is_empty())
	assert(not stream._plot_clear_of_widening(Vector2(25,7),Vector2.RIGHT,4,4))
	assert(stream._plot_clear_of_widening(Vector2(25,-10),Vector2.RIGHT,4,4))
	var record := {"type":"yes","footprint":[[10,-15],[20,-15],[20,-5],[10,-5]]}
	assert(stream._classify_building(record,Vector2.ZERO,[{"kind":"bank","p":Vector2(15,-10)}])["type"] == "bank")
	assert(stream._classify_building(record,Vector2.ZERO,[{"kind":"bank","p":Vector2(15,10)}])["type"] == "yes")
	var water := TerrainGrid.new()
	water.add_mapped_water(Vector2i.ZERO,PackedVector2Array([Vector2(2,2),Vector2(8,2),Vector2(8,8),Vector2(2,8)]),250.0)
	assert(water.is_water(Vector2(5,5)) and not water.is_water(Vector2(12,5)))
	var crossing := LocalEnvironment.make_span_bridge(12.0)
	assert(crossing.find_children("*","MeshInstance3D",true,false).size() == 1)
	assert(crossing.find_children("*","StaticBody3D",true,false).size() == 1)
	crossing.free()
	stream.free()
	print("PASS: opposing carriageway median exclusion, source U-loop opening, grade separation, illustrative plot clearance, pedestrian span mesh and collision")
	quit()
