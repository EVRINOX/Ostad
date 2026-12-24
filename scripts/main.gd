extends Node3D

const REGION_PATH: String = "res://world/regions/dhaka_city"
@export var region_path: String = REGION_PATH
@export var use_real_region: bool = true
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
var _nav_path := PackedVector2Array()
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
	hud.low_graphics_requested.connect(_apply_graphics_profile)
	hud.action_requested.connect(_perform_action)
	hud.vehicle_requested.connect(_select_vehicle)
	hud.return_requested.connect(_toggle_return)
	hud.early_return_requested.connect(_end_early)
	hud.modal_changed.connect(func(open: bool): player.input_locked = open)
	hud.camera_requested.connect(player.toggle_camera)
	hud.mute_requested.connect(player.audio.set_muted)
	player.impact.connect(func(_severity: float,_collider: Object):
		_message="Collision · vehicle condition %d%%" % roundi(player.condition))
	if use_real_region:
		_region_loaded = _open_real_region()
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
	pickup = Vector3(float(data["pickup"][0]),DriverVehicle.ROOT_HEIGHT,float(data["pickup"][1]))
	dropoff = Vector3(float(data["dropoff"][0]),DriverVehicle.ROOT_HEIGHT,float(data["dropoff"][1]))
	player.position = garage
	player.rotation.y = float(data["yaw"])
	_garage_yaw = player.rotation.y
	_region_label = stream.region_name
	if not stream.terrain.available():
		_ground = Geometry.box(self,Vector3.ZERO,Vector3(stream.chunk_size*3.0,0.3,stream.chunk_size*3.0),Geometry.textured_material(preload("res://assets/textures/ground.png"),0.95,60.0))
	_update_tiles()
	player.ground_height = func(xz: Vector2): return stream.surface_near(xz,player.position.y-DriverVehicle.ROOT_HEIGHT)
	player.drive_allowed = stream.can_drive_at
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
		stream.refresh_scenery(xz)
	if cell != _last_cell:
		_last_cell = cell
		stream.update_center(xz,true)
		if traffic != null:
			traffic.rebuild()
		if _ground != null:
			_ground.position = Vector3((cell.x+0.5)*stream.chunk_size,-0.15,(cell.y+0.5)*stream.chunk_size)

func _process(delta: float) -> void:
	_update_tiles()
	shift.record_distance(maxf(0.0, player.distance_m - _last_odometer))
	_last_odometer = player.distance_m
	player.power_available = _region_loaded and shift.active
	player.limp = shift.active and shift.remaining_charge() <= 0.0
	_warn_about_charge()
	if _hold_boarding and Vector2(player.position.x,player.position.z).distance_to(_last_stop) > STOP_RADIUS+3.0:
		_hold_boarding = false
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
	if _needs_charger() and not enabled:
		action_label = "CALL CHARGER · Tk %d" % ShiftLedger.ROADSIDE_CHARGE_BDT
		enabled = true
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
	_nav_remaining = closest+projection.distance_to(_nav_path[nearest+1])
	for i in range(nearest+1,_nav_path.size()-1):
		_nav_remaining += _nav_path[i].distance_to(_nav_path[i+1])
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

func _toggle_return() -> void:
	# With a passenger aboard this queues the garage for after the drop-off.
	_returning = not _returning
	_board_wait = 0.0
	if _returning and passenger_onboard:
		_message = "Garage next, after this drop-off."
	elif _returning:
		_message = "Follow the green route back to the garage."
	else:
		_message = "Back on the job."

func _recovery_fee() -> int:
	return ShiftLedger.recovery_fee(maxf(0.0,_distance_to(garage)-STOP_RADIUS))

func _needs_charger() -> bool:
	return shift.active and shift.remaining_charge() <= 0.05 and absf(player.speed_mps) < 0.6 and _distance_to(garage) > STOP_RADIUS

func _warn_about_charge() -> void:
	var charge := shift.remaining_charge() if shift.active else 1.0
	for level: float in [0.2,0.1,0.0]:
		if charge <= level and _warned_charge > level:
			_message = "Battery empty. Creep to the kerb and stop to call a charger." if level == 0.0 else "Battery at %d%%. The garage recharges for free." % roundi(level*100.0)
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

func _perform_action() -> void:
	if not _region_loaded:
		return
	_board_wait = 0.0
	if _needs_charger() and not (_at(dropoff) if passenger_onboard else (_at(pickup) and not _returning)):
		if shift.roadside_charge():
			_warned_charge = shift.remaining_charge()
			_message = "Charger came: +%d%% for Tk %d." % [roundi(ShiftLedger.ROADSIDE_CHARGE_SHARE*100.0),ShiftLedger.ROADSIDE_CHARGE_BDT]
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
			_message = "Follow the green route on your map. Stop beside the marked rider."
			_save_progress()
		return
	if _at(garage) and not passenger_onboard and (_returning or shift.can_settle() or shift.remaining_charge() < 1.0):
		_returning = false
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
		"onboard":passenger_onboard,"returning":_returning,
		"x":player.position.x,"z":player.position.z,"yaw":player.rotation.y}
	var file := FileAccess.open(SAVE_FILE+".tmp",FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(value))
		file.close()
		DirAccess.rename_absolute(ProjectSettings.globalize_path(SAVE_FILE+".tmp"),ProjectSettings.globalize_path(SAVE_FILE))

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
	selected = profile
	player.configure_vehicle(String(profile["id"]))
	player.condition=clampf(float(value.get("condition",100.0)),0,100)
	_set_route(int(value.get("route",0)))
	passenger_onboard = shift.active and bool(value.get("onboard",false))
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
	get_viewport().scaling_3d_scale = 0.75 if low else 1.0
	$Sun.shadow_enabled = not low
	if traffic != null:
		traffic.set_low_graphics(low)
	if stream != null:
		stream._city_details.low_graphics=low
	player.get_node("SpringArm3D/Camera3D").far = 240.0 if low else 350.0
