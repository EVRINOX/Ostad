extends Node3D

const REGION_PATH: String = "res://world/regions/dhaka_university"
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
var _board_wait: float = 0.0
var _save_timer: float = 0.0
var _rider: PassengerVisual
var _cargo: Node3D
var _garage_yaw: float = 0.0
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
	hud.return_requested.connect(func():
		if not passenger_onboard:
			_returning = not _returning
			_board_wait = 0.0)
	hud.early_return_requested.connect(_end_early)
	hud.modal_changed.connect(func(open: bool): player.input_locked = open)
	hud.camera_requested.connect(player.toggle_camera)
	hud.mute_requested.connect(player.audio.set_muted)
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
	if stream == null or not stream.open_region(REGION_PATH):
		_region_label = "MAP UNAVAILABLE"
		_message = "Could not load the bundled region."
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(REGION_PATH.path_join("jobs.json")))
	if not data is Dictionary:
		_message = "Could not load pilot jobs."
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
	player.ground_height = stream.surface_height
	player.drive_allowed = stream.can_drive_at
	if traffic == null:
		traffic = TrafficAI.new()
		add_child(traffic)
	traffic.configure(stream,player)
	for stop in ["garage","pickup","dropoff"]:
		var pos: Vector3 = get(stop)
		pos.y = DriverVehicle.ROOT_HEIGHT + stream.surface_height(Vector2(pos.x,pos.z))
		set(stop,pos)
	player.position = garage
	_routes = [{"pickup":pickup,"dropoff":dropoff}]
	if data.get("return_route") is Dictionary:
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
		_message = "Pilot region boundary. Turn back."
	var xz := Vector2(player.position.x,player.position.z)
	var cell := Vector2i(floori(xz.x/stream.chunk_size),floori(xz.y/stream.chunk_size))
	if cell == _last_cell:
		stream.refresh_scenery(xz)
	if cell != _last_cell:
		_last_cell = cell
		stream.update_center(xz)
		if traffic != null:
			traffic.rebuild()
		if _ground != null:
			_ground.position = Vector3((cell.x+0.5)*stream.chunk_size,-0.15,(cell.y+0.5)*stream.chunk_size)

func _process(delta: float) -> void:
	_update_tiles()
	shift.record_distance(maxf(0.0, player.distance_m - _last_odometer))
	_last_odometer = player.distance_m
	player.power_available = _region_loaded and shift.active and shift.remaining_charge() > 0.0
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
		if enabled and not player.input_locked:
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
	var local_direction := player.global_basis.inverse() * (destination-player.global_position)
	var heading: String = "ahead" if local_direction.z < 0 else "behind"
	if absf(local_direction.x) > absf(local_direction.z)*0.5:
		heading = "right" if local_direction.x > 0 else "left"
	if _distance_to(destination) <= STOP_RADIUS and not enabled:
		heading = "slow down"
	var angle: float = atan2(local_direction.x,-local_direction.z)
	hud.update_stats(player.speed_mps,player.distance_m,shift,task,action_label,enabled,_message,_distance_to(destination),_region_label,heading,stream.attribution if stream else "",not passenger_onboard,_returning,angle)
	hud.update_minimap(stream,player,destination,shift.active,delta)
	_save_timer += delta
	if _save_timer > 10.0:
		_save_timer = 0.0
		_save_progress()

func _distance_to(target: Vector3) -> float:
	return Vector2(player.position.x,player.position.z).distance_to(Vector2(target.x,target.z))

func _at(target: Vector3) -> bool:
	return _distance_to(target) <= STOP_RADIUS and absf(player.speed_mps) <= STOP_SPEED

func _update_rider() -> void:
	var waiting: bool = shift.active and not passenger_onboard and not _returning
	_rider.visible = waiting and selected["job"] != "cargo"
	_cargo.visible = waiting and selected["job"] == "cargo"
	if not waiting:
		return
	var direction := Vector2(dropoff.x-pickup.x,dropoff.z-pickup.z).normalized()
	var curb := Vector2(pickup.x,pickup.z)+direction.orthogonal()*4.6
	var y: float = stream.surface_height(curb) if stream else pickup.y-DriverVehicle.ROOT_HEIGHT
	_rider.position = Vector3(curb.x,y,curb.y)
	_cargo.position = _rider.position
	var towards_road := (Vector2(pickup.x,pickup.z)-curb).normalized()
	_rider.rotation.y = atan2(towards_road.x,towards_road.y)

func _set_route(index: int) -> void:
	if _routes.is_empty():
		return
	_route_index = posmod(index,_routes.size())
	if _rider != null:
		_rider.choose(shift.day+index)
	pickup = _routes[_route_index]["pickup"]
	dropoff = _routes[_route_index]["dropoff"]

func _perform_action() -> void:
	if not _region_loaded:
		return
	_board_wait = 0.0
	if not shift.active:
		if shift.rent(int(selected["rent"])):
			passenger_onboard = false
			_returning = false
			_set_route(0)
			player.power_available = true
			hud.open_inventory(false)
			_message = "Follow the arrow. Slow down beside the marked stop."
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
		_update_rider()
		player.play_effect("board")
		_message = "Passenger aboard. Drive to the drop-off." if selected["job"] != "cargo" else "Cargo loaded. Deliver to the marked stop."
		_save_progress()
	elif passenger_onboard and _at(dropoff):
		if shift.complete_trip(int(selected["fare"])):
			passenger_onboard = false
			player.play_effect("fare")
			_set_route(_route_index+1)
			_update_rider()
			_message = "Trip complete: +Tk %d" % int(selected["fare"])
			_save_progress()

func _end_early() -> void:
	if not shift.settle_early():
		return
	passenger_onboard = false
	_returning = false
	player.reset_drive()
	player.position = garage
	player.rotation.y = _garage_yaw
	player.power_available = false
	_set_route(0)
	_message = "Rental ended. Rent charged to virtual wallet."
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
	var value := {"version":1,"ledger":shift.snapshot(),"vehicle":selected["id"],"route":_route_index,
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
	_set_route(int(value.get("route",0)))
	passenger_onboard = shift.active and bool(value.get("onboard",false))
	_returning = shift.active and not passenger_onboard and bool(value.get("returning",false))
	var point := Vector2(float(value.get("x",garage.x)),float(value.get("z",garage.z)))
	var yaw: float = float(value.get("yaw",_garage_yaw))
	if shift.active and point.is_finite() and is_finite(yaw) and stream != null and stream.bounds_m.has_point(point) and stream.can_drive_at(point):
		player.position = Vector3(point.x,stream.surface_height(point)+DriverVehicle.ROOT_HEIGHT,point.y)
		player.rotation.y = yaw
	player.power_available = shift.active
func _apply_graphics_profile(low: bool) -> void:
	get_viewport().scaling_3d_scale = 0.75 if low else 1.0
	$Sun.shadow_enabled = not low
	if traffic != null:
		traffic.set_low_graphics(low)
	player.get_node("SpringArm3D/Camera3D").far = 240.0 if low else 350.0
