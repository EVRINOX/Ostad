extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	scene.region_path = "res://world/regions/dhaka_university"
	root.add_child(scene)
	await process_frame
	var hud = scene.hud
	assert(not hud._minimap.visible)
	hud._rent_button.pressed.emit()
	hud.update_minimap(scene.stream,scene.player,scene.pickup,true,1.0)
	assert(hud._minimap.visible and hud._minimap._has_target)
	assert(hud._minimap._roads.size() > 0)
	assert(hud._minimap._roads.size() <= scene.stream.active_roads().size())
	assert(hud._minimap._map_point(hud._minimap._center).is_equal_approx(hud._minimap.size*0.5))
	hud.inventory_button.pressed.emit()
	assert(not hud._minimap.visible and not hud._instrument.visible)
	hud.open_inventory(false)
	assert(hud._minimap.visible)
	hud._minimal = true
	hud._refresh_hud_visibility()
	assert(not hud._minimap.visible and not hud._route.visible)
	var camera: Camera3D = root.get_camera_3d()
	assert(camera == scene.player.get_node("SpringArm3D/Camera3D") and camera.current)
	assert(not camera.is_position_behind(scene.player.global_position))
	var env: Environment = scene.get_node("WorldEnvironment").environment
	assert(env.sky != null and env.ambient_light_source == Environment.AMBIENT_SOURCE_SKY)
	assert(scene.get_node("Sun").shadow_enabled)
	scene.player.toggle_camera()
	assert(scene.player.get_node("SpringArm3D").spring_length > 5.0)
	scene.player.toggle_camera()
	# Driver view keeps the real CNG cab around the camera.
	assert(scene.player.get_node("Model").visible and scene.player.get_node("SpringArm3D").spring_length == 0.0)
	scene.player.toggle_camera()
	assert(scene.player.get_node("Model").visible)
	assert(scene.stream._asphalt.normal_enabled)
	assert(scene.stream._asphalt.albedo_texture.get_size() == Vector2(512,512))
	assert(scene.stream._paving.albedo_texture.get_size() == Vector2(512,512))
	assert(scene.stream._scenery._leaves.visible_instance_count <= 180)
	print("PASS: actual OSM minimap, navigation marker, hidden HUD, shared road/pavement materials and bounded foliage")
	quit()
