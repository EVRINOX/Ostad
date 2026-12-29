extends Node3D

const REGION_PATH: String = "res://world/regions/dhaka_city"
@export var region_path: String = REGION_PATH
@export var use_real_region: bool = true
const REPAIR_BELOW: float = 20.0
var garage := Vector3(-2.4,0.87,25.0)
var pickup := Vector3(-2.4,0.87,-35.0)
var dropoff := Vector3(-2.4,0.87,-105.0)
var stream: WorldStream
var traffic: TrafficAI
var _target_label: Label3D
var _ground: MeshInstance3D
var _last_cell := Vector2i(2147483647,2147483647)
var _region_label: String = "TEST STREET"
var _region_loaded: bool = true
const STOP_RADIUS: float = 15.0
const STOP_SPEED: float = 2.2
const SAVE_FILE: String = "user://ostad_shift_v1.json"
var _routes: Array[Dictionary] = []
var _route_index: int = 0
var _route_gap := INF
var _suffix := PackedFloat32Array()
var _nav_path := PackedVector2Array():
	set(value):
		_nav_path = value
		_suffix.resize(value.size())
		if not value.is_empty():
			_suffix[-1] = 0.0
			for i in range(value.size()-2,-1,-1):
				_suffix[i] = _suffix[i+1]+value[i].distance_to(value[i+1])
var _nav_timer: float = 0.0
var _nav_next := Vector2.ZERO
var _nav_remaining: float = 0.0
var _board_wait: float = 0.0
var _save_timer: float = 0.0
var _rider: PassengerVisual
var _cargo: Node3D
var _garage_yaw: float = 0.0
var _loop_from: int = 0
# Set after a drop-off until the vehicle moves on, so the next rider never climbs in uninvited.
var _hold_boarding: bool = false
var _last_stop := Vector2.INF
var _warned_charge: float = 1.0
var _boarder: PassengerVisual
# Present on the full Dhaka map; the small test regions keep their fixed stops.
var dispatch: Dispatcher
var _nav_goal: int = -1
var _nav_wait: float = 0.0
var _off_route: float = 0.0
var _refresh_wait: float = 0.0
var _to_station: bool = false
var _charging: bool = false
var _plug_wallet := 0
var _station: Dictionary = {}
var _talking: Dispatcher.Rider
var _refused: Dispatcher.Rider
var _riders: Array[PassengerVisual] = []
var _rider_labels: Array[Label3D] = []
var _loads: Array[Node3D] = []
var sky: DayCycle
var pacer: FramePacer
var calls: StreetCalls
var police: Police
var stalls: MarketStalls
var _here_name := ""
var _line: int = 0
var _rider_shout: Array[float] = []
var _rider_words: Array[float] = []
var selected := VehicleCatalog.get_vehicle("cng")

@onready var player: DriverVehicle = $Vehicle
@onready var hud: CanvasLayer = $HUD
var shift := ShiftLedger.new()
var passenger_onboard: bool = false
var _returning: bool = false
var _last_odometer: float = 0.0
var _marker: MeshInstance3D
var _message: String = "Choose a vehicle to start your day."

func _ready() -> void:
	pacer = FramePacer.new()
	pacer.sun = $Sun
	add_child(pacer)
	pacer.begin(false)
	hud.low_graphics_requested.connect(_apply_graphics_profile)
	hud.action_requested.connect(_perform_action)
	hud.vehicle_requested.connect(_select_vehicle)
	hud.return_requested.connect(_toggle_return)
	hud.next_rider_requested.connect(func():
		if dispatch != null:
			dispatch.select_next()
			_nav_goal = -1)
	hud.station_requested.connect(_toggle_station)
	hud.station_selected.connect(_route_to_station)
	hud.fare_answered.connect(_answer_fare)
	player.jolted.connect(func(speed: float):
		_message = "Speed breaker at %d km/h! Slow down for these." % roundi(speed*3.6))
	hud.early_return_requested.connect(_end_early)
	hud.modal_changed.connect(func(open: bool): player.input_locked = open)
	hud.camera_requested.connect(player.toggle_camera)
	hud.mute_requested.connect(player.audio.set_muted)
	calls = StreetCalls.new()
	add_child(calls)
	hud.mute_requested.connect(func(off: bool): calls.muted = off)
	player.impact.connect(func(_severity: float,_collider: Object):
		_message="Collision · vehicle condition %d%%" % roundi(player.condition))
	stalls = MarketStalls.new()
	add_child(stalls)
	police = Police.new()
	add_child(police)
	police.notice.connect(func(text: String): _message = text)
	police.fined.connect(func(amount: int,_why: String):
		shift.fine(amount)
		_save_progress())
	player.impact.connect(func(_severity: float,collider: Object):
		if shift.active:
			police.report(collider))
	hud.service_requested.connect(_set_service)
	if use_real_region:
		_region_loaded = _open_real_region()
	for i in Dispatcher.MAX_RIDERS:
		var waiting := PassengerVisual.new()
		add_child(waiting)
		waiting.hide()
		_riders.append(waiting)
		_rider_shout.append(1.0+0.8*i)
		_rider_words.append(0.0)
		var load_stack := Node3D.new()
		add_child(load_stack)
		for k in 3:
			Geometry.box(load_stack,Vector3(float(k%2)*0.4,0.2+float(k/2)*0.4,0),Vector3(0.37,0.38,0.37),Geometry.material(Color("#997447")))
		load_stack.hide()
		_loads.append(load_stack)
		var label := Label3D.new()
		label.font = CityDetails.SIGN_FONT
		label.font_size = 34
		label.pixel_size = 0.008
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.outline_size = 10
		label.modulate = Color("#dcf982")
		add_child(label)
		label.hide()
		_rider_labels.append(label)
	_marker = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 2.1
	ring.outer_radius = 2.3
	ring.rings = 24
	ring.ring_segments = 8
	_marker.mesh = ring
	add_child(_marker)
	player.power_available = false
	_rider = PassengerVisual.new()
	add_child(_rider)
	_rider.hide()
	_boarder = PassengerVisual.new()
	add_child(_boarder)
	_boarder.hide()
	_cargo = Node3D.new()
	add_child(_cargo)
	for i in 3:
		Geometry.box(_cargo,Vector3(float(i%2)*0.4,0.2+float(i/2)*0.2,0),Vector3(0.37,0.38,0.37),Geometry.material(Color("#997447")))
	_cargo.hide()
	_marker.material_override = Geometry.material(Color("#d8f280"))
	_marker.material_override.emission_enabled = true
	_marker.material_override.emission = Color("#8cc453")
	_target_label = Label3D.new()
	_target_label.font_size = 40
	_target_label.pixel_size = 0.009
	_target_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_target_label.outline_size = 12
	_target_label.modulate = Color("#dcf982")
	add_child(_target_label)
	_build_sky()
	_restore_progress()
	hud._selected = String(selected["id"])
	hud._active = shift.active
	hud.open_inventory(not shift.active)

func _open_real_region() -> bool:
	stream = get_node_or_null("Stream") as WorldStream
	if stream == null or not stream.open_region(region_path):
		_region_label = "MAP UNAVAILABLE"
		_message = "Could not load the bundled region."
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(region_path.path_join("jobs.json")))
	if not data is Dictionary:
		_message = "Could not load region jobs."
		return false
	garage = Vector3(float(data["garage"][0]),DriverVehicle.ROOT_HEIGHT,float(data["garage"][1]))
	if data.has("areas"):
		dispatch = Dispatcher.new()
		if not dispatch.open(region_path,data):
			_message = "Could not load the city road graph."
			return false
		dispatch.stations.append_array(stream.extra_stations)
		hud.set_city(dispatch)
		data["pickup"] = data["garage"]
		data["dropoff"] = data["garage"]
	pickup = Vector3(float(data["pickup"][0]),DriverVehicle.ROOT_HEIGHT,float(data["pickup"][1]))
	dropoff = Vector3(float(data["dropoff"][0]),DriverVehicle.ROOT_HEIGHT,float(data["dropoff"][1]))
	player.position = garage
	player.rotation.y = float(data["yaw"])
	_garage_yaw = player.rotation.y
	_region_label = stream.region_name
	if not stream.terrain.available():
		_ground = Geometry.box(self,Vector3.ZERO,Vector3(stream.chunk_size*3.0,0.3,stream.chunk_size*3.0),Geometry.textured_material(preload("res://assets/textures/ground.png"),0.95,60.0))
	_update_tiles()
	player.ground_height = func(xz: Vector2): return stream.player_surface(xz,player.position.y-DriverVehicle.ROOT_HEIGHT)
	player.drive_allowed = stream.can_drive_at
	player.sidewalk_height = func(xz: Vector2): return stream.sidewalk_rise_at(xz) if player.position.y-DriverVehicle.ROOT_HEIGHT-stream.terrain.height_at(xz) < 1.0 else 0.0
	stream.dropped_kerbs.assign([Vector2(garage.x,garage.z)])
	player.bump_height = func(xz: Vector2): return stream.bump_at(xz)+stream.pothole_at(xz) if player.position.y-DriverVehicle.ROOT_HEIGHT-stream.terrain.height_at(xz) < 1.0 else 0.0
	if traffic == null:
		traffic = TrafficAI.new()
		add_child(traffic)
		stream.tiles_changed.connect(traffic.rebuild)
	traffic.configure(stream,player)
	for stop in ["garage","pickup","dropoff"]:
		var pos: Vector3 = get(stop)
		pos.y = DriverVehicle.ROOT_HEIGHT + stream.surface_height(Vector2(pos.x,pos.z))
		set(stop,pos)
	player.position = garage
	_routes.clear()
	if dispatch != null:
		return true
	_routes = [{"pickup":pickup,"dropoff":dropoff}]
	_loop_from = int(data.get("loop_from",0))
	if data.get("routes") is Array:
		_routes.clear()
		for raw: Dictionary in data["routes"]:
			var route: Dictionary = raw.duplicate()
			for key in ["pickup","dropoff"]:
				var stop := Vector2(float(raw[key][0]),float(raw[key][1]))
				route[key] = Vector3(stop.x,DriverVehicle.ROOT_HEIGHT+stream.terrain.height_at(stop)+0.16,stop.y)
			for key in ["path","approach","return_path"]:
				var path := PackedVector2Array()
				for pair: Array in raw.get(key,[]):
					path.append(Vector2(float(pair[0]),float(pair[1])))
				route[key] = path
			_routes.append(route)
		_set_route(0)
	elif data.get("return_route") is Dictionary:
		var other: Dictionary = data["return_route"]
		var p := Vector2(float(other["pickup"][0]),float(other["pickup"][1]))
		var d := Vector2(float(other["dropoff"][0]),float(other["dropoff"][1]))
		_routes.append({"pickup":Vector3(p.x,DriverVehicle.ROOT_HEIGHT+stream.surface_height(p),p.y),
			"dropoff":Vector3(d.x,DriverVehicle.ROOT_HEIGHT+stream.surface_height(d),d.y)})
	return true

func _update_tiles() -> void:
	if stream == null:
		return
	if stream.keep_in_region(player):
		_message = "Map boundary. Turn back."
	var xz := Vector2(player.position.x,player.position.z)
	var cell := Vector2i(floori(xz.x/stream.chunk_size),floori(xz.y/stream.chunk_size))
	if cell == _last_cell:
		stream.refresh_scenery(xz,true)
	if cell != _last_cell:
		_last_cell = cell
		stream.update_center(xz,true)
		if traffic != null and not stream.busy():
			traffic.rebuild()
		if _ground != null:
			_ground.position = Vector3((cell.x+0.5)*stream.chunk_size,-0.15,(cell.y+0.5)*stream.chunk_size)

func _process(delta: float) -> void:
	_update_tiles()
	if stream != null:
		stream._scenery.follow(Vector2(player.position.x,player.position.z),delta)
	shift.record_distance(maxf(0.0, player.distance_m - _last_odometer))
	_last_odometer = player.distance_m
	player.power_available = _region_loaded and shift.active
	player.limp = shift.active and shift.remaining_charge() <= 0.0
	_warn_about_charge()
	if _hold_boarding and Vector2(player.position.x,player.position.z).distance_to(_last_stop) > STOP_RADIUS+3.0:
		_hold_boarding = false
	if dispatch != null:
		_drive_city(delta)
		return
	var near_garage: bool = _at(garage)
	var destination: Vector3 = dropoff if passenger_onboard else pickup
	var action_label: String
	var task: String
	var enabled: bool
	if not shift.active:
		task = "Garage"
		action_label = "RENT VEHICLE"
		enabled = _region_loaded
		destination = garage
	elif not passenger_onboard and (_returning or (near_garage and (shift.can_settle() or shift.remaining_charge() < 1.0))):
		task = "Return to garage"
		action_label = "RETURN VEHICLE" if shift.can_settle() else "RECHARGE"
		enabled = near_garage
		destination = garage
	else:
		task = "Drop off" if passenger_onboard else ("Collect cargo" if selected["job"] == "cargo" else "Pick up passenger")
		action_label = "DROP OFF" if passenger_onboard else ("LOAD CARGO" if selected["job"] == "cargo" else "BOARD PASSENGER")
		enabled = _at(destination)
		# Low-speed dwell boards/delivers without requiring a tap while driving.
		if enabled and not player.input_locked and not (_hold_boarding and not passenger_onboard):
			_board_wait += delta
			if _board_wait >= 0.45:
				_board_wait = 0.0
				_perform_action()
				return
		else:
			_board_wait = 0.0
	var xz := Vector2(destination.x,destination.z)
	var surface: float = stream.surface_height(xz) if stream != null else destination.y-DriverVehicle.ROOT_HEIGHT
	_marker.position = Vector3(destination.x,surface+0.04,destination.z)
	_marker.visible = shift.active
	_target_label.position = Vector3(destination.x,surface+2.5,destination.z)
	_target_label.text = "GARAGE" if destination == garage else ("DROP OFF" if passenger_onboard else ("CARGO" if selected["job"] == "cargo" else "RIDER"))
	_target_label.visible = shift.active
	_update_rider()
	var guidance := destination
	var distance_m := _distance_to(destination)
	if shift.active and not _routes.is_empty() and _routes[_route_index].has("path"):
		var route: Dictionary = _routes[_route_index]
		var next_path: PackedVector2Array = route["return_path"] if destination == garage else (route["path"] if passenger_onboard else route["approach"])
		if next_path != _nav_path:
			_nav_path = next_path
			_nav_timer = 0.0
		_nav_timer -= delta
		if _nav_timer <= 0.0:
			_nav_timer = 0.25
			_update_route_guidance(destination)
		if _nav_path.size() > 1 and distance_m > STOP_RADIUS:
			guidance = Vector3(_nav_next.x,player.position.y,_nav_next.y)
			distance_m = _nav_remaining
		if destination != garage:
			task = "%s · %s" % [task,route["dropoff_name"] if passenger_onboard else route["pickup_name"]]
	else:
		_nav_path = PackedVector2Array()
	var local_direction := player.global_basis.inverse() * (guidance-player.global_position)
	var heading: String = "ahead" if local_direction.z < 0 else "behind"
	if absf(local_direction.x) > absf(local_direction.z)*0.5:
		heading = "right" if local_direction.x > 0 else "left"
	if _distance_to(destination) <= STOP_RADIUS and not enabled:
		heading = "slow down"
	var angle: float = atan2(local_direction.x,-local_direction.z)
	hud.update_stats(player.speed_mps,player.distance_m,shift,task,action_label,enabled,_message,distance_m,_region_label,heading,stream.attribution if stream else "",passenger_onboard,_returning,angle)
	hud.recovery_fee = _recovery_fee()
	hud.update_minimap(stream,player,destination,shift.active,delta,_nav_path)
	_save_timer += delta
	if _save_timer > 10.0:
		_save_timer = 0.0
		_save_progress()

func _update_route_guidance(destination: Vector3) -> void:
	var here := Vector2(player.position.x,player.position.z)
	_nav_next = Vector2(destination.x,destination.z)
	_nav_remaining = here.distance_to(_nav_next)
	if _nav_path.size() < 2:
		return
	var closest := INF
	var nearest: int = 0
	var projection := here
	for i in _nav_path.size()-1:
		var p := Geometry2D.get_closest_point_to_segment(here,_nav_path[i],_nav_path[i+1])
		var d := p.distance_to(here)
		if d < closest:
			closest = d
			nearest = i
			projection = p
	_route_gap = closest
	_nav_remaining = closest+projection.distance_to(_nav_path[nearest+1])+_suffix[nearest+1]
	if closest > 18.0:
		_nav_next = projection
		return
	var ahead := 18.0
	var p := projection
	for i in range(nearest+1,_nav_path.size()):
		var length := p.distance_to(_nav_path[i])
		if length >= ahead:
			_nav_next = p.move_toward(_nav_path[i],ahead)
			return
		ahead -= length
		p = _nav_path[i]

func _distance_to(target: Vector3) -> float:
	return Vector2(player.position.x,player.position.z).distance_to(Vector2(target.x,target.z))

func _at(target: Vector3) -> bool:
	return _distance_to(target) <= STOP_RADIUS and absf(player.speed_mps) <= STOP_SPEED

func _update_rider() -> void:
	var waiting: bool = shift.active and not passenger_onboard and not _returning
	_rider.visible = waiting and not _boarder.visible and selected["job"] != "cargo"
	_cargo.visible = waiting and selected["job"] == "cargo"
	if not waiting:
		return
	var direction := Vector2(dropoff.x-pickup.x,dropoff.z-pickup.z).normalized()
	if not _routes.is_empty() and _routes[_route_index].has("path"):
		var path: PackedVector2Array = _routes[_route_index]["path"]
		if path.size()>1:
			direction = (path[1]-path[0]).normalized()
	var curb := Vector2(pickup.x,pickup.z)+direction.orthogonal()*4.6
	var y: float = stream.surface_height(curb) if stream else pickup.y-DriverVehicle.ROOT_HEIGHT
	_rider.position = Vector3(curb.x,y,curb.y)
	_cargo.position = _rider.position
	var towards_road := (Vector2(pickup.x,pickup.z)-curb).normalized()
	_rider.rotation.y = atan2(towards_road.x,towards_road.y)

func _set_route(index: int) -> void:
	if _routes.is_empty():
		return
	# Later laps skip the first entry, which starts at the garage.
	_route_index = index if index >= 0 and index < _routes.size() else clampi(_loop_from,0,_routes.size()-1)
	if _rider != null:
		_rider.choose(shift.day+index)
	pickup = _routes[_route_index]["pickup"]
	dropoff = _routes[_route_index]["dropoff"]

func _ground_point(point: Vector2) -> Vector3:
	return Vector3(point.x,DriverVehicle.ROOT_HEIGHT+stream.terrain.height_at(point)+StreetMesher.DECK,point.y)

func _drive_city(delta: float) -> void:
	# One tick of the open rental day: riders, bargaining, charging, garage and guidance.
	var here := Vector2(player.position.x,player.position.z)
	var forward := Vector2(-player.global_basis.z.x,-player.global_basis.z.z).normalized()
	_refresh_wait -= delta
	if shift.active and _refresh_wait <= 0.0:
		_refresh_wait = 1.5
		dispatch.set_vehicle(selected["id"])
		dispatch.line = _line if selected["id"] == "bus" else -1
		dispatch.refresh(here,forward)
	_run_charger(delta,here)
	if traffic != null:
		traffic.lines = dispatch.lines
	if shift.active:
		police.tick(delta,player.position-Vector3.UP*DriverVehicle.ROOT_HEIGHT,player.speed_mps)
	else:
		police.cancel()
	if needs_repair() and not passenger_onboard:
		if not _returning:
			_message = "Vehicle badly damaged. Returning to the garage for repair."
		_returning = true
		_to_station = false
	var near_garage := _at(garage)
	var goal := garage
	var node: int = -1
	var task := "Garage"
	var action := "RENT VEHICLE"
	var enabled: bool = _region_loaded
	var target := dispatch.selected()
	var heading_home: bool = _returning and not passenger_onboard
	if not shift.active:
		pass
	elif _charging:
		task = "Charging %d%% · Tk %d" % [roundi(shift.remaining_charge()*100.0),_plug_wallet-shift.wallet_bdt]
		enabled = false
		goal = _ground_point(_station["center"])
	elif _to_station and not _station.is_empty():
		task = "Park under canopy" if _distance_to(_ground_point(_station.gate)) < 20.0 else "Charging station"
		enabled = false
		goal = _ground_point(_station["gate"])
		node = dispatch.router.nearest_stand(_station["gate"])
	elif passenger_onboard and dispatch.trip != null:
		goal = _ground_point(dispatch.trip.drop)
		node = dispatch.trip.target
		task = "%s · %s · Tk %d" % ["Deliver" if selected["job"] == "cargo" else "Drop off",dispatch.trip.to_name,dispatch.trip.offer]
		action = "DROP OFF"
		enabled = _at(goal)
		if not dispatch.others.is_empty():
			task += " · %d aboard, then %s" % [dispatch.aboard(),", ".join(dispatch.others.map(func(r: Dispatcher.Rider): return r.to_name))]
	elif heading_home or (near_garage and (shift.can_settle() or shift.remaining_charge() < 0.995)) or target == null:
		task = "Return to garage"
		if dispatch.line >= 0 and target == null:
			task = "No riders nearby on the %s route" % BusLines.LINES[dispatch.line]["name"]
		action = "RETURN VEHICLE" if shift.can_settle() else ("REPAIR" if needs_repair() else "RECHARGE")
		enabled = near_garage
		node = dispatch.router.nearest_stand(Vector2(garage.x,garage.z))
	else:
		goal = _ground_point(target.at)
		node = target.stand
		task = "%s · %s to %s" % ["Load" if selected["job"] == "cargo" else "Rider",target.from_name,target.to_name]
		enabled = false
	if dispatch.line >= 0 and shift.active:
		task = "%s · %s" % [BusLines.LINES[dispatch.line]["name"],task]
	dropoff = goal if passenger_onboard else dropoff
	pickup = goal if target != null and not passenger_onboard else pickup
	var repair := _repair_station(here)
	var repair_action := not repair.is_empty() and player.condition < 99.5
	if repair_action:
		task = "Workshop · condition %d%%" % roundi(player.condition)
		action = "REPAIR · Tk %d" % ShiftLedger.repair_cost(player.condition)
		enabled = true
	_talk(here)
	if enabled and not repair_action and passenger_onboard and not player.input_locked:
		_board_wait += delta
		if _board_wait >= 0.45:
			_board_wait = 0.0
			_perform_action()
			return
	elif not enabled:
		_board_wait = 0.0
	_marker.position = goal+Vector3.UP*(0.04-DriverVehicle.ROOT_HEIGHT)
	_marker.visible = shift.active and not _charging
	_target_label.position = goal+Vector3.UP*2.2
	_target_label.text = "GARAGE" if goal == garage else ("CHARGE" if _to_station or _charging else ("DROP OFF" if passenger_onboard else ""))
	_target_label.visible = shift.active and not _target_label.text.is_empty()
	_show_riders(delta)
	_follow(delta,here,forward,goal,node)
	var distance_m := _distance_to(goal)
	var guidance := goal
	if _nav_path.size() > 1 and distance_m > STOP_RADIUS:
		guidance = Vector3(_nav_next.x,player.position.y,_nav_next.y)
		distance_m = maxf(distance_m,_nav_remaining)
	var local := player.global_basis.inverse()*(guidance-player.global_position)
	var words := "ahead" if local.z < 0 else "behind"
	if absf(local.x) > absf(local.z)*0.5:
		words = "right" if local.x > 0 else "left"
	if _distance_to(goal) <= STOP_RADIUS and absf(player.speed_mps) > STOP_SPEED:
		words = "slow down"
	hud.riders_waiting = 0 if passenger_onboard or not shift.active else dispatch.riders.size()
	hud.station_wanted = _to_station
	hud.charging = _charging
	hud.low_charge = shift.active and shift.remaining_charge() < 0.45 and not _charging
	hud.update_stats(player.speed_mps,player.distance_m,shift,task,action,enabled,_message,distance_m,_region_label,words,stream.attribution,passenger_onboard,_returning,atan2(local.x,-local.z))
	hud.recovery_fee = _recovery_fee()
	_announce_place(here)
	stalls.update(stream,dispatch.places+dispatch.areas,here)
	hud.set_destination_name("GARAGE" if goal == garage else ("CHARGING" if _to_station or _charging else ("DROP OFF" if passenger_onboard else "PICK UP")))
	hud.update_minimap(stream,player,goal,shift.active,delta,_nav_path,_rider_spots())
	_save_timer += delta
	if _save_timer > 10.0:
		_save_timer = 0.0
		_save_progress()

func _rider_spots() -> PackedVector2Array:
	var result := PackedVector2Array()
	if shift.active and not passenger_onboard:
		for rider in dispatch.riders:
			result.append(rider.at)
	return result

func _kerb(rider: Dispatcher.Rider) -> Vector2:
	var wide: float = 3.1
	for near: RoadNetwork.Road in stream.network().near(rider.at):
		if absf(near.dir.dot(rider.facing)) > 0.9 and Geometry2D.get_closest_point_to_segment(rider.at,near.a,near.b).distance_to(rider.at) < 0.6:
			wide = near.half
			break
	return rider.at+rider.facing.orthogonal()*(wide+0.8)

func _call_over(i: int, rider: Dispatcher.Rider, away: float, delta: float) -> void:
	# People waiting for a ride wave when the player comes near, and call out to an auto.
	var waiting: bool = _talking != rider and rider != _refused and selected["job"] != "cargo"
	_riders[i].hail(waiting and away < 75.0)
	_rider_shout[i] -= delta
	_rider_words[i] -= delta
	if waiting and away < 42.0 and _rider_shout[i] <= 0.0 and selected["id"] in ["cng","rickshaw"] and not player.input_locked:
		var line := calls.shout(_riders[i].position,selected["id"],rider.model,shift.day+calls.heard)
		if line != "":
			_rider_shout[i] = 5.0+float((rider.model*7+calls.heard)%5)
			_rider_words[i] = 1.8
			_rider_labels[i].set_meta("line",line)
	if _rider_words[i] > 0.0:
		_rider_labels[i].text = String(_rider_labels[i].get_meta("line",""))+"\n"+_rider_labels[i].text

func _show_riders(delta: float) -> void:
	var cargo: bool = selected["job"] == "cargo"
	for i in _riders.size():
		var shown: bool = shift.active and not passenger_onboard and i < dispatch.riders.size() and dispatch.riders[i].at.distance_to(Vector2(player.position.x,player.position.z)) < 170.0
		_riders[i].visible = shown and not cargo
		_loads[i].visible = shown and cargo
		_rider_labels[i].visible = shown
		if not shown:
			continue
		var rider := dispatch.riders[i]
		var spot := _kerb(rider)
		var base := Vector3(spot.x,stream.terrain.height_at(spot)+StreetMesher.DECK+StreetMesher.FOOTPATH_RISE,spot.y)
		_riders[i].choose(rider.model)
		_riders[i].position = base
		_loads[i].position = base
		var look := Vector2(player.position.x,player.position.z)-spot
		_riders[i].rotation.y = atan2(look.x,look.y)
		_rider_labels[i].position = base+Vector3.UP*2.15
		_rider_labels[i].text = "%s · %.1f km" % [rider.to_name,rider.distance/1000.0]
		_call_over(i,rider,look.length(),delta)
		_rider_labels[i].modulate = Color("#dcf982") if i == dispatch.choice else Color("#f4f1e7")

func _talk(here: Vector2) -> void:
	# Pull up beside anyone waiting and the haggling starts; drive off and it ends.
	if not shift.active or passenger_onboard or _charging or _to_station or hud._overview_open or needs_repair():
		if _talking != null:
			_talking = null
			hud.close_bargain()
		return
	var rider := dispatch.rider_at(here,STOP_RADIUS)
	if _refused != null and (rider != _refused or here.distance_to(_refused.at) > STOP_RADIUS):
		_refused = null
	if rider != null and rider != _refused and absf(player.speed_mps) <= STOP_SPEED:
		if _talking != rider:
			_talking = rider
			dispatch.choice = dispatch.riders.find(rider)
			hud.open_bargain(rider,dispatch.asks(rider),selected["job"] == "cargo")
	elif _talking != null:
		_talking = null
		hud.close_bargain()

func _answer_fare(answer: int) -> void:
	# 0 takes the offer, 1 and 2 are counter-asks, -1 says no.
	var rider := _talking
	if rider == null:
		return
	if answer < 0:
		_refused = rider
		_talking = null
		hud.close_bargain()
		_message = "No deal. Other riders are marked on the map."
		dispatch.select_next()
		_nav_goal = -1
		return
	var result: int = dispatch.accept(rider) if answer == 0 else dispatch.ask(rider,dispatch.asks(rider)[answer-1])
	if result == 0:
		hud.open_bargain(rider,dispatch.asks(rider),selected["job"] == "cargo")
		return
	_talking = null
	hud.close_bargain()
	_nav_goal = -1
	if result < 0:
		_message = "Too greedy: the rider walked away."
		if stream.crowd() != null and selected["job"] != "cargo":
			stream.crowd().release(_kerb(rider),rider.model)
		return
	if int(selected.get("seats",1)) > 1:
		dispatch.board_group(rider,int(selected["seats"]))
	passenger_onboard = true
	var spot := _kerb(rider)
	_rider.choose(rider.model)
	_rider.position = Vector3(spot.x,stream.terrain.height_at(spot)+0.3,spot.y)
	_show_boarding()
	player.play_effect("board")
	_message = "Agreed: Tk %d to %s." % [result,rider.to_name]
	_save_progress()

func _route_to_station(station: Dictionary) -> void:
	if not shift.active or dispatch == null or _charging or station.is_empty():
		return
	_station = station
	_to_station = true
	_nav_goal = -1
	_message = "Park under canopy · Charge Tk 2/% · Repair available"

func _toggle_station() -> void:
	if dispatch == null or _charging:
		return
	if not _to_station:
		_route_to_station(dispatch.nearest_station(Vector2(player.position.x,player.position.z)))
		return
	_to_station = false
	_station = {}
	_nav_goal = -1
	_message = "Back on the job."

func _run_charger(delta: float, here: Vector2) -> void:
	var was := _charging
	_charging = false
	if shift.active and absf(player.speed_mps) < 0.5 and shift.remaining_charge() < (1.0 if was or _to_station else 0.97):
		var station := dispatch.nearest_station(here)
		if not station.is_empty():
			var offset: Vector2 = here-station["center"]
			var facing: Vector2 = station["facing"]
			if absf(offset.dot(facing.orthogonal())) < float(station["width"])*0.5 and absf(offset.dot(facing)) < float(station["depth"])*0.5+1.0:
				_station = station
				if not was:
					_plug_wallet = shift.wallet_bdt
				_charging = shift.charge_at_station(delta)
	if _charging and not was:
		_message = "Plugged in. Drive off whenever you have enough."
	elif was and not _charging:
		_to_station = false
		_nav_goal = -1
		_warned_charge = shift.remaining_charge()
		_message = "Battery %d%% · Paid Tk %d" % [roundi(shift.remaining_charge()*100.0),_plug_wallet-shift.wallet_bdt]
		_save_progress()

func _follow(delta: float, here: Vector2, forward: Vector2, goal: Vector3, node: int) -> void:
	# Keep a legal route to the goal, and find a new one after a wrong turn.
	if node < 0 or not shift.active:
		_nav_path = PackedVector2Array()
		_nav_goal = -1
		return
	_nav_wait -= delta
	if node != _nav_goal or (_off_route > 1.5 and _nav_wait <= 0.0):
		_nav_goal = node
		_off_route = 0.0
		_nav_wait = 3.0
		_nav_timer = 0.0
		_nav_path = dispatch.router.from_vehicle(here,forward,node)
	_nav_timer -= delta
	if _nav_timer <= 0.0:
		_nav_timer = 0.25
		_update_route_guidance(goal)
		_off_route = _off_route+0.25 if _route_gap > 22.0 and _nav_path.size() > 1 else 0.0

func _finish_trip() -> void:
	var trip := dispatch.trip
	if trip == null or not shift.complete_trip(trip.offer):
		return
	_hold_boarding = true
	_last_stop = Vector2(player.position.x,player.position.z)
	player.play_effect("fare")
	if selected["job"] != "cargo" and stream.crowd() != null:
		var kerb := Vector2(player.global_basis.x.x,player.global_basis.x.z)*(player.body_size().x*0.5+0.6)
		stream.crowd().release(_last_stop-kerb,trip.model)
	dispatch.finish()
	passenger_onboard = dispatch.trip != null
	_nav_goal = -1
	_refresh_wait = 0.0
	var line := "Trip complete: +Tk %d. " % trip.offer
	if passenger_onboard:
		_message = line+"%d still aboard." % dispatch.aboard()
	elif _returning:
		_message = line+"Now back to the garage."
	elif shift.can_settle():
		_message = line+"Rent is covered: return to the garage or keep earning."
	else:
		_message = line+"Tk %d to go for today's rent." % (shift.rent_bdt-shift.wallet_bdt-shift.fares_bdt)
	_save_progress()

func _set_service(line: int) -> void:
	if passenger_onboard:
		_message = "Finish the current trips before changing route."
		return
	_line = line
	hud.sync_service(line)
	if dispatch != null:
		dispatch.line = line if selected["id"] == "bus" else -1
		dispatch.riders.clear()
		_refresh_wait = 0.0
	_save_progress()

func _announce_place(here: Vector2) -> void:
	# Only the nearest name counts, so close neighbours do not take turns.
	var best := {}
	var reach := 90.0
	for place: Dictionary in dispatch.places:
		var away := here.distance_to(place["at"])
		if away < reach:
			best = place
			reach = away
	if best.is_empty() or best["name"] == _here_name:
		return
	_here_name = best["name"]
	_message = "এখন %s · %s" % [best["bn"],best["name"]]
	_speak(best["bn"])

func _speak(words: String) -> void:
	# The phone's own Bengali voice, if it has one; otherwise the name is only shown.
	if calls.muted or not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		return
	var voices := DisplayServer.tts_get_voices_for_language("bn")
	if not voices.is_empty():
		DisplayServer.tts_speak(words,voices[0],roundi(AudioMix.volume("Voice")*100.0))

func needs_repair() -> bool:
	return shift.active and player.condition < REPAIR_BELOW

func _toggle_return() -> void:
	# With a passenger aboard this queues the garage for after the drop-off.
	_returning = not _returning
	_to_station = false
	_nav_goal = -1
	_board_wait = 0.0
	if _returning and passenger_onboard:
		_message = "Garage next, after this drop-off."
	elif _returning:
		_message = "Follow the green route back to the garage."
	else:
		_message = "Back on the job."

func _recovery_fee() -> int:
	return ShiftLedger.recovery_fee(maxf(0.0,_distance_to(garage)-STOP_RADIUS))

func _warn_about_charge() -> void:
	var charge := shift.remaining_charge() if shift.active else 1.0
	for level: float in [0.2,0.1,0.0]:
		if charge <= level and _warned_charge > level:
			_message = "Battery flat: crawl to a charging station." if level == 0.0 else "Battery at %d%%. Find a charging station soon." % roundi(level*100.0)
	_warned_charge = charge

func _show_boarding() -> void:
	# The waiting rider walks to the vehicle instead of blinking out at the kerb.
	if selected["job"] == "cargo" or not is_inside_tree():
		return
	_boarder.choose(_rider._index)
	_boarder.position = _rider.position
	var door := player.position-Vector3.UP*DriverVehicle.ROOT_HEIGHT
	var to := door-_boarder.position
	_boarder.rotation.y = atan2(to.x,to.z)
	_boarder.show()
	_boarder.set_motion(true,1.6)
	var tween := create_tween()
	tween.tween_property(_boarder,"position",_boarder.position+to*maxf(0.0,1.0-1.1/maxf(1.1,to.length())),clampf(to.length()/2.6,0.4,1.8))
	tween.tween_callback(_boarder.hide)

func _repair_station(here: Vector2) -> Dictionary:
	if not shift.active or dispatch == null or absf(player.speed_mps) >= 0.5:
		return {}
	var station := dispatch.nearest_station(here)
	if station.is_empty():
		return {}
	var offset: Vector2 = here-station.center
	var facing: Vector2 = station.facing
	if absf(offset.dot(facing.orthogonal())) < float(station.width)*0.5 and absf(offset.dot(facing)) < float(station.depth)*0.5:
		return station
	return {}

func _perform_action() -> void:
	if not _region_loaded:
		return
	_board_wait = 0.0
	if player.condition < 99.5 and not _repair_station(Vector2(player.position.x,player.position.z)).is_empty():
		var paid := shift.repair_vehicle(player.condition)
		if paid > 0:
			player.condition = 100.0
			_message = "Vehicle repaired · Paid Tk %d" % paid
			_save_progress()
		return
	if not shift.active:
		if shift.rent(int(selected["rent"])):
			player.condition = 100.0
			passenger_onboard = false
			_returning = false
			_hold_boarding = false
			_warned_charge = 1.0
			_set_route(0)
			player.power_available = true
			hud.open_inventory(false)
			_message = "Riders are waiting in several places. Pull up beside one and settle the fare."
			if dispatch != null:
				dispatch.riders.clear()
				dispatch.clear()
				_to_station = false
				_refresh_wait = 0.0
			_save_progress()
		return
	if _at(garage) and not passenger_onboard and (_returning or shift.can_settle() or shift.remaining_charge() < 1.0 or needs_repair()):
		_returning = false
		player.condition = 100.0
		var paid: int = shift.rent_bdt
		if shift.settle():
			player.reset_drive()
			player.power_available = false
			_message = "Day settled. Garage paid Tk %d." % paid
			player.play_effect("fare")
			hud._active = false
			hud.open_inventory(true)
		else:
			shift.recharge()
			_message = "Recharged. Continue jobs to cover rent."
		_save_progress()
		return
	if dispatch != null:
		if passenger_onboard and dispatch.trip != null and _at(_ground_point(dispatch.trip.drop)):
			_finish_trip()
		return
	if not _returning and not passenger_onboard and _at(pickup):
		passenger_onboard = true
		_show_boarding()
		_update_rider()
		player.play_effect("board")
		_message = "Passenger aboard. Drive to the drop-off." if selected["job"] != "cargo" else "Cargo loaded. Deliver to the marked stop."
		_save_progress()
	elif passenger_onboard and _at(dropoff):
		if shift.complete_trip(int(selected["fare"])):
			passenger_onboard = false
			_hold_boarding = true
			_last_stop = Vector2(player.position.x,player.position.z)
			player.play_effect("fare")
			if selected["job"] != "cargo" and stream != null and stream.crowd() != null:
				var kerb := Vector2(player.global_basis.x.x,player.global_basis.x.z)*(player.body_size().x*0.5+0.6)
				stream.crowd().release(_last_stop-kerb,_rider._index)
			_set_route(_route_index+1)
			_update_rider()
			var line := "Trip complete: +Tk %d. " % int(selected["fare"])
			if _returning:
				_message = line+"Now back to the garage."
			elif shift.can_settle():
				_message = line+"Rent is covered: return to the garage or keep earning."
			else:
				_message = line+"Tk %d to go for today's rent." % (shift.rent_bdt-shift.wallet_bdt-shift.fares_bdt)
			_save_progress()

func _end_early() -> void:
	var fee := _recovery_fee()
	if not shift.settle_early(fee):
		return
	passenger_onboard = false
	_returning = false
	if dispatch != null:
		dispatch.clear()
		dispatch.riders.clear()
	player.reset_drive()
	player.position = garage
	player.rotation.y = _garage_yaw
	player.power_available = false
	_set_route(0)
	_message = "Rental ended. Rent%s charged." % (" and Tk %d recovery" % fee if fee > 0 else "")
	hud._active = false
	hud.open_inventory(true)
	_save_progress()

func _select_vehicle(id: String) -> void:
	if shift.active:
		return
	var profile := VehicleCatalog.get_vehicle(id)
	if not profile.is_empty() and player.configure_vehicle(id):
		selected = profile
		hud._selected = id
		_message = "%s · Tk %d/day" % [profile["label"],profile["rent"]]
		_save_progress()

func _save_progress() -> void:
	if DisplayServer.get_name() == "headless" or not _region_loaded:
		return
	var value := {"version":1,"region":region_path,"ledger":shift.snapshot(),"vehicle":selected["id"],"condition":player.condition,"route":_route_index,
		"trip":dispatch.snapshot() if dispatch != null else {},
		"onboard":passenger_onboard,"line":_line,"returning":_returning,"sky":sky.save(),
		"x":player.position.x,"z":player.position.z,"yaw":player.rotation.y}
	var file := FileAccess.open(SAVE_FILE+".tmp",FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(value))
		file.close()
		DirAccess.rename_absolute(ProjectSettings.globalize_path(SAVE_FILE+".tmp"),ProjectSettings.globalize_path(SAVE_FILE))

func _build_sky() -> void:
	sky = DayCycle.new()
	add_child(sky)
	player.lights_changed.connect(hud.show_lights)
	player.indicated.connect(hud.show_indicator)
	sky.player = player
	sky.stream = stream
	sky.traffic = traffic
	sky.changed.connect(hud.show_clock)
	hud.time_requested.connect(sky.set_mode)
	hud.weather_requested.connect(sky.set_weather)
	sky.setup($Sun,$WorldEnvironment)
	if stream != null and stream.crowd() != null:
		stream.crowd().called.connect(calls.shout)

func _restore_progress() -> void:
	if DisplayServer.get_name() == "headless" or not FileAccess.file_exists(SAVE_FILE):
		return
	_restore_state(JSON.parse_string(FileAccess.get_file_as_string(SAVE_FILE)))

func _restore_state(value: Variant) -> void:
	if not value is Dictionary or value.get("version") != 1 or not value.get("ledger") is Dictionary:
		return
	var profile := VehicleCatalog.get_vehicle(String(value.get("vehicle","")))
	if not shift.restore(value["ledger"]):
		return
	if profile.is_empty():
		# Retired placeholder shift: preserve earned fares/wallet; do not charge for a removed rental.
		if shift.active:
			shift.wallet_bdt += shift.fares_bdt
			shift.fares_bdt = 0
			shift.active = false
		_message = "Your previous vehicle is unavailable. Choose a new rental."
		return
	if sky != null:
		sky.restore(value.get("sky"))
		hud.sync_time(-1 if sky.running else sky.part,sky.season)
		hud.sync_weather(sky._weather)
	selected = profile
	_line = clampi(int(value.get("line",0)),-1,BusLines.LINES.size()-1)
	hud.sync_service(_line)
	if dispatch != null:
		dispatch.line = _line if selected["id"] == "bus" else -1
	player.configure_vehicle(String(profile["id"]))
	player.condition=clampf(float(value.get("condition",100.0)),0,100)
	_set_route(int(value.get("route",0)))
	passenger_onboard = shift.active and bool(value.get("onboard",false))
	if dispatch != null and passenger_onboard:
		# Saves from before the fare bargaining have no destination to return to.
		passenger_onboard = dispatch.restore(value.get("trip"))
	_returning = shift.active and bool(value.get("returning",false))
	var point := Vector2(float(value.get("x",garage.x)),float(value.get("z",garage.z)))
	var yaw: float = float(value.get("yaw",_garage_yaw))
	if String(value.get("region","res://world/regions/dhaka_university")) != region_path:
		_set_route(0)
		passenger_onboard = false
		_returning = false
		point = Vector2(garage.x,garage.z)
		yaw = _garage_yaw
	if shift.active and point.is_finite() and is_finite(yaw) and stream != null and stream.bounds_m.has_point(point) and stream.can_drive_at(point):
		player.position = Vector3(point.x,stream.surface_height(point)+DriverVehicle.ROOT_HEIGHT,point.y)
		player.rotation.y = yaw
	player.power_available = shift.active
func _apply_graphics_profile(low: bool) -> void:
	$Sun.shadow_enabled = not low
	$Sun.shadow_blur = 2.0
	if sky != null:
		sky.bloom = not low
		sky.apply()
	if traffic != null:
		traffic.set_low_graphics(low)
	if stream != null:
		stream._city_details.low_graphics=low
		stream._scenery.low_graphics = low
	player.get_node("SpringArm3D/Camera3D").far = 240.0 if low else 350.0
	pacer.begin(low)
