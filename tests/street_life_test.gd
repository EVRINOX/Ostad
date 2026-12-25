extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var world := WorldStream.new()
	root.add_child(world)
	assert(world.open_region("res://world/regions/dhaka_city"))
	assert(world._clearance_index.size()==4104)
	assert(world.controls.mapped.size()==54)
	world.update_center(world.spawn_xz)
	var original := world._read_tile(Vector2i(-1,-1)) as Dictionary
	if not original.is_empty():
		var corrected := world._clear_buildings(Vector2i(-1,-1),original["buildings"])
		assert(corrected is Array)
	var test := {"point":Vector2(0,0),"axis":Vector2(1,0),"offset":0.0,"slot":0}
	world.controls.active=[test]
	world.controls.clock=15
	assert(world.controls.phase(test,Vector2.RIGHT)==0)
	assert(world.controls.limit_speed(Vector2(-4,0),Vector2.RIGHT,8.0)==0.0)
	world.controls.clock=4
	assert(world.controls.limit_speed(Vector2(-4,0),Vector2.RIGHT,8.0)==8.0)
	world.controls.active.clear()
	var person := PassengerVisual.new()
	root.add_child(person)
	person.set_motion(true)
	assert(person._animation!=null and person._animation.current_animation=="gait/Walk")
	assert(person._animation.get_animation("gait/Walk").loop_mode==Animation.LOOP_LINEAR)
	person.set_motion(false)
	assert(person._animation.current_animation=="gait/Idle")
	print("PASS: packed city clearance, 54 mapped controls, red/green traffic response and animated pedestrian loops")
	quit()
