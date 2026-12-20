extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var stream := WorldStream.new()
	root.add_child(stream)
	var args := OS.get_cmdline_user_args()
	var region := args[0] if not args.is_empty() else "res://world/generated/synthetic"
	assert(stream.open_region(region))
	stream.update_center(Vector2.ZERO)
	assert(stream.loaded_count() > 0 and stream.loaded_count() <= 9)
	stream.update_center(Vector2(100000,100000))
	assert(stream.loaded_count() == 0)
	print("PASS: region manifest, bounded road tile streaming and unload")
	quit()
