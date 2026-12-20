extends Node3D

const GARAGE: Vector3 = Vector3(-2.4,0.87,25.0)
const PICKUP: Vector3 = Vector3(-2.4,0.87,-35.0)
const DROPOFF: Vector3 = Vector3(-2.4,0.87,-105.0)
const STOP_RADIUS: float = 9.0
var selected := VehicleCatalog.get_vehicle("cng")

@onready var player: DriverVehicle = $Vehicle
@onready var hud: CanvasLayer = $HUD
var shift := ShiftLedger.new()
var passenger_onboard: bool = false
var _last_odometer: float = 0.0
var _marker: MeshInstance3D
var _message: String = "Rent the CNG to start a day."

func _ready() -> void:
	hud.action_requested.connect(_perform_action)
	hud.vehicle_requested.connect(_select_vehicle)
	_marker = Geometry.cylinder(self, GARAGE - Vector3(0,0.78,0), 2.8, 0.025,
		Geometry.material(Color("#c7d65d")))
	player.power_available = false

func _process(_delta: float) -> void:
	shift.record_distance(maxf(0.0, player.distance_m - _last_odometer))
	_last_odometer = player.distance_m
	player.power_available = shift.active and shift.remaining_charge() > 0.0
	var near_garage: bool = _at(GARAGE)
	var destination: Vector3 = DROPOFF if passenger_onboard else PICKUP
	var action_label: String
	var task: String
	var enabled: bool
	if not shift.active:
		task = "Garage · choose vehicle"
		action_label = "RENT %s" % selected["label"].to_upper()
		enabled = true
		destination = GARAGE
	elif near_garage and not passenger_onboard and (shift.can_settle() or shift.remaining_charge() < 1.0):
		task = "Garage · return or recharge"
		action_label = "RETURN VEHICLE" if shift.can_settle() else "RECHARGE"
		enabled = true
		destination = GARAGE
	else:
		task = ("Deliver " if passenger_onboard else "Pick up ") + String(selected["job"])
		action_label = "DROP OFF" if passenger_onboard else "PICK UP"
		enabled = _at(destination)
	_marker.position = destination - Vector3(0,0.78,0)
	hud.update_stats(player.speed_mps, player.distance_m, shift, task, action_label, enabled, _message, destination.distance_to(player.position))

func _at(target: Vector3) -> bool:
	return player.position.distance_to(target) < STOP_RADIUS and player.speed_mps < 0.7

func _perform_action() -> void:
	if not shift.active:
		if shift.rent(int(selected["rent"])):
			passenger_onboard = false
			_message = "Find the marked %s stop." % selected["job"]
		return
	if _at(GARAGE) and not passenger_onboard:
		var paid: int = shift.rent_bdt
		if shift.settle():
			player.reset_drive()
			_message = "Day settled. Garage paid Tk %d." % paid
		else:
			shift.recharge()
			_message = "Charged. Earn enough to settle the garage."
		return
	if not passenger_onboard and _at(PICKUP):
		passenger_onboard = true
		_message = "%s aboard. Drive to drop-off." % String(selected["job"]).capitalize()
	elif passenger_onboard and _at(DROPOFF):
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
