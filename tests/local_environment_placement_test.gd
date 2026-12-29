extends SceneTree

# Synthetic local placement only. No assertion about the actual map layout or device FPS.
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var stream := WorldStream.new()
	var job := WorldStream.TileJob.new()
	job.blocks = BuildingMesher.new(stream.network(),stream.terrain,Vector2.ZERO)
	job.solids = SolidIndex.new()
	job.chunk = Node3D.new()
	var center := Vector2(30,30)
	var facing := Vector2(1,0)
	for key: String in LocalEnvironment.SIZES:
		if key in ["tea_stall","pedestrian_bridge"]:
			continue
		assert(stream._plot_model(job,key,center,facing,20.0,20.0,0,1.0))
		var entry: Dictionary = job.models.back()
		assert(entry.key == key and is_equal_approx(entry.yaw,PI*0.5))
		var outline: PackedVector2Array = job.blocks.footprints.back()
		for corner in outline:
			assert(Rect2(center-Vector2(10.01,10.01),Vector2(20.02,20.02)).has_point(corner))
		center.x += 25.0
	assert(not stream._plot_model(job,"garment_factory",center,facing,2.0,2.0,0,1.0))
	stream._tea_shop(job,Vector2(40,80),facing)
	assert(job.models.back().key == "tea_stall")
	assert(not job.blocks.barrier.is_empty())
	stream._attach_models(job)
	assert(job.chunk.get_child_count() == 9)
	job.chunk.free()

	stream.network().add_tile(Vector2i.ZERO,[{"a":[210,250],"b":[290,250],"width":6.0,"class":"secondary"}],Vector2.ZERO)
	var bridge := WorldStream.TileJob.new()
	bridge.blocks = BuildingMesher.new(stream.network(),stream.terrain,Vector2.ZERO)
	bridge.solids = SolidIndex.new()
	bridge.chunk = Node3D.new()
	stream._local_footbridge(bridge)
	assert(bridge.models.is_empty()) # No fictitious site.
	stream._footbridge_sites = [{"name":"synthetic fixture","p":[250,250]}]
	stream._local_footbridge(bridge)
	assert(bridge.models.size() == 1)
	assert(bridge.models[0].key == "mapped_span_bridge")
	assert(bridge.blocks.footprints.size() == 2)
	assert(bridge.blocks.barrier.is_empty())
	assert(bridge.solids.clear(Vector2(250,250),1.0))
	assert(not bridge.solids.clear(Vector2(250,254.5),0.0))
	stream._attach_models(bridge)
	assert(bridge.chunk.get_child(0).get_node("BridgeCollision") is StaticBody3D)
	bridge.chunk.free()
	stream.free()
	print("PASS: WorldStream placement, orientation, footprint fit, existing barrier reservation and clear footbridge carriageway")
	quit()
