extends SceneTree

# The player cannot steer up onto a raised footpath, and can always drive off along the road again.

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.hud._rent_button.pressed.emit()
	await process_frame
	var stream: WorldStream = scene.stream
	var player: DriverVehicle = scene.player
	scene.traffic.set_physics_process(false)
	scene.traffic.cars.clear()
	stream.crowd().limit = 0
	var tried: int = 0
	var worst: float = 0.0
	var shortest: float = INF
	for place: int in [0,6,9,13,20]:
		stream.update_center(scene.dispatch.areas[place]["at"])
		var done: int = 0
		for tile: Vector2i in stream._kerbs:
			for cell: Vector2i in stream._kerbs[tile]:
				if done >= 2:
					break
				var kerb: Array = stream._kerbs[tile][cell][0]
				if float(kerb[2]) < 45.0:
					continue
				var along: Vector2 = kerb[1]
				var out: Vector2 = kerb[3]
				var start: Vector2 = Vector2(kerb[0])+along*8.0-out*1.6
				player.configure_vehicle("cng" if done == 0 else "bus")
				start -= out*(player.body_size().x*0.5-0.5)
				player.position = Vector3(start.x,stream.surface_height(start)+DriverVehicle.ROOT_HEIGHT,start.y)
				player.rotation.y = atan2(-along.x,-along.y)
				player.reset_drive()
				await physics_frame
				var steer := "steer_left" if along.orthogonal().dot(out) > 0.0 else "steer_right"
				Input.action_press("accelerate")
				Input.action_press(steer)
				for i in 100:
					await physics_frame
					var forward := Vector2(-player.global_basis.z.x,-player.global_basis.z.z).normalized()
					var at := Vector2(player.position.x,player.position.z)
					var half := player.body_size()*0.5
					for corner: Vector2 in [at+forward*half.z+forward.orthogonal()*half.x,at+forward*half.z-forward.orthogonal()*half.x]:
						worst = maxf(worst,float(WorldStream.over_kerb(corner,[kerb])[0]))
				Input.action_release(steer)
				Input.action_release("accelerate")
				# Back off and pull away.
				Input.action_press("brake")
				for i in 150:
					await physics_frame
				Input.action_release("brake")
				var before := player.position
				# With the same lock the vehicle retraces its arc, as a driver between kerb and island would.
				Input.action_press("reverse")
				Input.action_press(steer)
				for i in 150:
					await physics_frame
				Input.action_release(steer)
				Input.action_release("reverse")
				if before.distance_to(player.position) < 1.0:
					print("held at ",player.position.round()," by ",range(player.get_slide_collision_count()).map(func(i): return player.get_slide_collision(i).get_collider().name)," speed ",player.speed_mps)
				shortest = minf(shortest,before.distance_to(player.position))
				tried += 1
				done += 1
	print("kerbs tried ",tried," deepest ",snappedf(worst,0.01)," shortest way back ",snappedf(shortest,0.01))
	assert(tried >= 6 and worst < 0.2 and shortest > 1.0)
	print("PASS: tyres stop at the kerb and the vehicle can leave it again")
	quit()
