extends SceneTree
# Actual mapped route positions where V6's low ramp parapets obstructed the
# surface carriageway. The high bridge case is separately tested below.
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var network := RoadNetwork.new()
	network.add_tile(Vector2i.ZERO,[
		{"a":[0,0],"b":[100,0],"class":"primary","width":6.2,"bridge":true,"deck_offset":[1.0,1.0]},
		{"a":[0,3],"b":[100,3],"class":"primary","width":6.2},
		{"a":[0,20],"b":[100,20],"class":"primary","width":6.2,"bridge":true,"deck_offset":[5.0,5.0]},
		{"a":[0,23],"b":[100,23],"class":"primary","width":6.2}
	],Vector2.ZERO)
	var roads := network.roads(Vector2i.ZERO)
	assert(network.deck_shared(Vector2(50,3.16),roads[0]))
	assert(not network.deck_shared(Vector2(50,23.16),roads[2]))
	var s := WorldStream.new()
	root.add_child(s)
	assert(s.open_region("res://world/regions/dhaka_city"))
	var box := BoxShape3D.new()
	box.size = Vector3(1.3,1.0,1.3)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	for p: Vector2 in [Vector2(998.6465,-2481.11),Vector2(934.1843,-5692.265),Vector2(935.0454,-5695.139),Vector2(935.9065,-5698.013),Vector2(951.1125,-5694.528),Vector2(951.2257,-5691.531),Vector2(1784.14,-1787.716),Vector2(1786.96,-1786.692),Vector2(1789.78,-1785.669),Vector2(1790.08,-1785.56),Vector2(2432.626,-2098.928),Vector2(2433.87,-2100.05),Vector2(342.6373,-4767.343),Vector2(339.7746,-4766.445),Vector2(336.9119,-4765.548),Vector2(3815.585,-746.9836),Vector2(3260.448,-1080.293)]:
		s.update_center(p,false)
		await physics_frame
		await physics_frame
		var surface := s.surface_near(p,s.terrain.height_at(p))
		query.transform = Transform3D(Basis.IDENTITY,Vector3(p.x,surface+0.95,p.y))
		var hits := []
		for hit in s.get_world_3d().direct_space_state.intersect_shape(query,8):
			hits.append(hit.collider.name)
		assert(hits.is_empty(),"blocked mapped ramp/surface route at %s: %s" % [p,hits])
	# A whole CNG travelling on the ramp, rather than a small surface probe.
	box.size = Vector3(1.4,1.8,2.66)
	for point: Vector2 in [Vector2(996.8915,-2470.472),Vector2(3815.585,-746.9836),Vector2(3260.448,-1080.293)]:
		s.update_center(point,false)
		await physics_frame
		await physics_frame
		var nearest: RoadNetwork.Road
		var best := INF
		for road: RoadNetwork.Road in s.network().near(point):
			if not road.bridge:
				continue
			var d := Geometry2D.get_closest_point_to_segment(point,road.a,road.b).distance_to(point)
			if d < best:
				best = d
				nearest = road
		assert(nearest != null and best < 0.5)
		var dir := nearest.dir
		for ahead: float in [0.0,0.5,1.0,2.0,3.0]:
			var pos := point+dir*ahead
			var level := s.terrain.height_at(pos)+StreetMesher.DECK+RoadNetwork.level_at(nearest,pos)
			query.transform = Transform3D(Basis.looking_at(Vector3(dir.x,0,dir.y)),Vector3(pos.x,level+0.90,pos.y))
			var hits := s.get_world_3d().direct_space_state.intersect_shape(query,8)
			assert(hits.is_empty(),"blocked ramp at %s" % pos)
	print("PASS: 17 mapped surface probes and 15 full-size ramp probes clear; grade-separated parapet retained")
	quit()
