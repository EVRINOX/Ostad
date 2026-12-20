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
const STOP_RADIUS: float = 9.0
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
	hud.return_requested.connect(func(): _returning = not _returning if not passenger_onboard else false)
	if use_real_region:
		_region_loaded = _open_real_region()
	_marker = Geometry.cylinder(self, garage - Vector3(0,0.78,0), 2.8, 0.025,
		Geometry.material(Color("#c7d65d")))
	player.power_available = false
	if OS.has_feature("android"):
		hud._toggle_graphics()
	_target_label = Label3D.new()
	_target_label.font_size = 56
	_target_label.pixel_size = 0.015
	_target_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_target_label.outline_size = 12
	_target_label.modulate = Color("#dcf982")
	add_child(_target_label)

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
	return true

func _update_tiles() -> void:
	if stream == null:
		return
	if stream.keep_in_region(player):
		_message = "Pilot region boundary. Turn back."
	var xz := Vector2(player.position.x,player.position.z)
	var cell := Vector2i(floori(xz.x/stream.chunk_size),floori(xz.y/stream.chunk_size))
	if cell != _last_cell:
		_last_cell = cell
		stream.update_center(xz)
		if traffic != null:
			traffic.rebuild()
		if _ground != null:
			_ground.position = Vector3((cell.x+0.5)*stream.chunk_size,-0.15,(cell.y+0.5)*stream.chunk_size)

func _process(_delta: float) -> void:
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
		task = "Garage · choose vehicle"
		action_label = "RENT %s" % selected["label"].to_upper()
		enabled = _region_loaded
		destination = garage
	elif not passenger_onboard and (_returning or (near_garage and (shift.can_settle() or shift.remaining_charge() < 1.0))):
		task = "Garage · return or recharge"
		action_label = "RETURN VEHICLE" if shift.can_settle() else "RECHARGE"
		enabled = near_garage
		destination = garage
	else:
		task = ("Deliver " if passenger_onboard else "Pick up ") + String(selected["job"])
		action_label = "DROP OFF" if passenger_onboard else "PICK UP"
		enabled = _at(destination)
	_marker.position = destination - Vector3(0,0.78,0)
	_target_label.position = destination + Vector3(0,3.0,0)
	_target_label.text = "GARAGE" if destination == garage else ("DROP OFF" if passenger_onboard else "PICK UP")
	var local_direction := player.global_basis.inverse() * (destination-player.global_position)
	var heading: String = "ahead" if local_direction.z < 0 else "behind"
	if absf(local_direction.x) > absf(local_direction.z)*0.5:
		heading = "right" if local_direction.x > 0 else "left"
	hud.update_stats(player.speed_mps, player.distance_m, shift, task, action_label, enabled, _message, destination.distance_to(player.position),_region_label,heading,stream.attribution if stream else "",not passenger_onboard,_returning)

func _at(target: Vector3) -> bool:
	return player.position.distance_to(target) < STOP_RADIUS and absf(player.speed_mps) < 0.7

func _perform_action() -> void:
	if not _region_loaded:
		return
	if not shift.active:
		if shift.rent(int(selected["rent"])):
			passenger_onboard = false
			_returning = false
			_message = "Find the marked %s stop." % selected["job"]
		return
	if _at(garage) and not passenger_onboard:
		_returning = false
		var paid: int = shift.rent_bdt
		if shift.settle():
			player.reset_drive()
			_message = "Day settled. Garage paid Tk %d." % paid
		else:
			shift.recharge()
			_message = "Charged. Earn enough to settle the garage."
		return
	if not passenger_onboard and _at(pickup):
		passenger_onboard = true
		_message = "%s aboard. Drive to drop-off." % String(selected["job"]).capitalize()
	elif passenger_onboard and _at(dropoff):
		if shift.complete_trip(int(selected["fare"])):
			passenger_onboard = false
			_message = "Trip complete: +Tk %d. Return to pickup." % int(selected["fare"])

func _select_vehicle(id: String) -> void:
	if shift.active:
		return
	var profile := VehicleCatalog.get_vehicle(id)
	if not profile.is_empty() and player.configure_vehicle(id):
		selected = profile
		_message = "%s · Tk %d/day · Tk %d/job" % [profile["label"],profile["rent"],profile["fare"]]

func _apply_graphics_profile(low: bool) -> void:
	get_viewport().scaling_3d_scale = 0.75 if low else 1.0
	$Sun.shadow_enabled = not low
	if traffic != null:
		traffic.set_low_graphics(low)
	player.get_node("SpringArm3D/Camera3D").far = 240.0 if low else 350.0
