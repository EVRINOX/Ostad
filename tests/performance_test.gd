extends SceneTree

# Guards what keeps the game light: map work off the main thread, bounded nodes, compressed
# textures, and picture quality that steps down on a slow phone and comes back.

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.hud._rent_button.pressed.emit()
	var stream: WorldStream = scene.stream
	var player: DriverVehicle = scene.player
	player.set_physics_process(false)
	var path: PackedVector2Array = scene.dispatch.router.between(scene.dispatch.areas[0]["node"],scene.dispatch.areas[4]["node"])
	var at := path[0]
	var put := func(point: Vector2): player.position = Vector3(point.x,stream.terrain.height_at(point)+1.0,point.y)
	put.call(at)
	for i in 30:
		await process_frame
	var nodes: Array[float] = []
	var tiles: Dictionary = {}
	var travelled: float = 0.0
	var next: int = 1
	var missing: int = 0
	while travelled < 1600.0 and next < path.size():
		var onward := at.move_toward(path[next],0.35)
		travelled += at.distance_to(onward)
		at = onward
		if at.distance_to(path[next]) < 0.01:
			next += 1
		put.call(at)
		await process_frame
		var tile := Vector2i((at/stream.chunk_size).floor())
		tiles[tile] = true
		if not stream._loaded.has(tile) or not stream._loaded[tile].has_node("Streets"):
			missing += 1
		if int(travelled)%200 == 0:
			nodes.append(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	for i in 600:
		if not stream.busy():
			break
		await process_frame
	# Never drives off the end of the finished streets, and everything catches up afterwards.
	assert(tiles.size() >= 5 and missing == 0)
	assert(not stream.busy() and stream.loaded_count() == 9)
	for chunk: Node3D in stream._loaded.values():
		assert(chunk.has_node("Streets"))
	assert(stream._ring.size() == 25)
	# The traffic graph follows the streets piece by piece and must match one built from nothing.
	var kept := scene.traffic.edges.keys() as Array
	var fresh := TrafficAI.new()
	fresh.stream = stream
	fresh.rebuild()
	kept.sort()
	var anew := fresh.edges.keys()
	anew.sort()
	assert(kept == anew and kept.size() > 100)
	fresh.free()
	print("nodes ",nodes.min()," to ",nodes.max())
	assert(nodes.max() < 2300)
	# Quality ladder.
	var pacer: FramePacer = scene.pacer
	pacer.begin(false)
	assert(pacer.step == 0 and scene.get_node("Sun").shadow_enabled)
	pacer.judge(0.030)
	assert(pacer.step == 1 and root.scaling_3d_scale < 1.0)
	pacer.judge(0.060)
	assert(pacer.step == 3 and not scene.get_node("Sun").shadow_enabled)
	for i in 5:
		pacer.judge(0.0167)
	assert(pacer.step == 3)
	pacer.judge(0.0167)
	assert(pacer.step == 2)
	# The better picture proved too heavy: go back and wait longer before the next try.
	pacer.judge(0.030)
	for i in 10:
		pacer.judge(0.0167)
	assert(pacer.step == 3)
	pacer.begin(true)
	assert(pacer.step == FramePacer.LOW_START and not scene.get_node("Sun").shadow_enabled)
	pacer.begin(false)
	assert(is_equal_approx(root.scaling_3d_scale,1.0))
	var loose: Array[String] = []
	_unpacked("res://assets",loose)
	assert(loose.is_empty())
	print("PASS: streets worked out in the background, bounded scene, matching traffic graph, quality ladder and packed textures")
	quit()

func _unpacked(folder: String, found: Array[String]) -> void:
	for name in DirAccess.get_directories_at(folder):
		if name != "ui":
			_unpacked(folder.path_join(name),found)
	for name in DirAccess.get_files_at(folder):
		if name.ends_with(".import"):
			var text := FileAccess.get_file_as_string(folder.path_join(name))
			if text.contains('importer="texture"') and not text.contains("compress/mode=2"):
				found.append(name)
