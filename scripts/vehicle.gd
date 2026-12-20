class_name DriverVehicle
extends CharacterBody3D

@export var max_speed_mps: float = 18.0
@export var acceleration_mps2: float = 4.0
@export var braking_mps2: float = 9.0
@export var drag_mps2: float = 1.5
@export var steer_rate: float = 1.7

var speed_mps: float = 0.0
var power_available: bool = true
var distance_m: float = 0.0
var ground_height: Callable
var drive_allowed: Callable
var vehicle_id: String = "cng"
const ROOT_HEIGHT: float = 0.87

func _ready() -> void:
	$SpringArm3D.add_excluded_object(get_rid())
	configure_vehicle(vehicle_id)

func _physics_process(delta: float) -> void:
	var forward: bool = Input.is_action_pressed("accelerate") and power_available
	var reverse: bool = Input.is_action_pressed("reverse") and power_available
	var brake: bool = Input.is_action_pressed("brake")
	var steering: float = Input.get_axis("steer_left", "steer_right")
	if brake:
		speed_mps = move_toward(speed_mps, 0.0, braking_mps2 * delta)
	elif forward:
		speed_mps = move_toward(speed_mps, max_speed_mps, acceleration_mps2 * delta)
	elif reverse:
		speed_mps = move_toward(speed_mps, -4.0, acceleration_mps2 * delta)
	else:
		speed_mps = move_toward(speed_mps, 0.0, drag_mps2 * delta)
	if absf(speed_mps) > 0.05:
		rotate_y(-steering * steer_rate * delta * minf(absf(speed_mps) / 7.0, 1.0) * signf(speed_mps))
	var previous: Vector3 = global_position
	velocity = -global_transform.basis.z * speed_mps
	move_and_slide()
	if drive_allowed.is_valid() and not bool(drive_allowed.call(Vector2(position.x,position.z))):
		global_position = previous
		reset_drive()
	if ground_height.is_valid():
		position.y = ROOT_HEIGHT + float(ground_height.call(Vector2(position.x,position.z)))
	var traveled: float = Vector2(global_position.x - previous.x, global_position.z - previous.z).length()
	distance_m += traveled
	if is_on_wall():
		speed_mps = signf(speed_mps) * minf(absf(speed_mps), traveled / delta)

func reset_drive() -> void:
	speed_mps = 0.0
	velocity = Vector3.ZERO

func configure_vehicle(id: String) -> bool:
	var profile := VehicleCatalog.get_vehicle(id)
	if profile.is_empty():
		return false
	var scene := load("res://assets/vehicles/%s.glb" % id) as PackedScene
	if scene == null:
		return false
	var instance := scene.instantiate() as Node3D
	if instance == null:
		return false
	for child in $Model.get_children():
		$Model.remove_child(child)
		child.queue_free()
	$Model.add_child(instance)
	$Model.position.y = -ROOT_HEIGHT
	var size: Vector3 = profile["size"]
	var bounds := BoxShape3D.new()
	bounds.size = size
	$CollisionShape3D.shape = bounds
	$CollisionShape3D.position.y = size.y / 2.0 - ROOT_HEIGHT
	$SpringArm3D.position = Vector3(0,size.y+0.9-ROOT_HEIGHT,size.z*0.15)
	$SpringArm3D.spring_length = 4.7 + size.z*0.65
	max_speed_mps = profile["speed"]
	acceleration_mps2 = profile["accel"]
	braking_mps2 = profile["brake"]
	steer_rate = profile["steer"]
	vehicle_id = id
	reset_drive()
	return true
