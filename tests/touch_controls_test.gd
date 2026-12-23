extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _touch(button: TouchScreenButton, finger: int, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = button.position + Vector2(54,54)
	event.pressed = pressed
	root.push_input(event,true)

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	scene.region_path = "res://world/regions/dhaka_university"
	root.add_child(scene)
	await process_frame
	var hud = scene.hud
	hud._rent_button.pressed.emit()
	await process_frame
	_touch(hud.controls[0],0,true)
	_touch(hud.controls[4],1,true)
	assert(Input.is_action_pressed("steer_left"))
	assert(Input.is_action_pressed("accelerate"))
	_touch(hud.controls[0],0,false)
	_touch(hud.controls[4],1,false)
	assert(not Input.is_action_pressed("steer_left"))
	assert(not Input.is_action_pressed("accelerate"))
	_touch(hud.controls[4],1,true)
	hud.inventory_button.pressed.emit()
	assert(not Input.is_action_pressed("accelerate"))
	_touch(hud.controls[4],1,false)
	assert(scene.player.input_locked)
	hud.open_inventory(false)
	assert(not scene.player.input_locked)
	print("PASS: synthetic simultaneous touchscreen steering + accelerator, release, modal lock")
	quit()
