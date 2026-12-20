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

func _ready() -> void:
	$SpringArm3D.add_excluded_object(get_rid())

func _physics_process(delta: float) -> void:
	var forward: bool = Input.is_action_pressed("accelerate") and power_available
	var brake: bool = Input.is_action_pressed("brake")
	var steering: float = Input.get_axis("steer_left", "steer_right")
	if brake:
		speed_mps = move_toward(speed_mps, 0.0, braking_mps2 * delta)
	elif forward:
		speed_mps = move_toward(speed_mps, max_speed_mps, acceleration_mps2 * delta)
	else:
		speed_mps = move_toward(speed_mps, 0.0, drag_mps2 * delta)
	if speed_mps > 0.05:
		rotate_y(-steering * steer_rate * delta * minf(speed_mps / 7.0, 1.0))
	var previous: Vector3 = global_position
	velocity = -global_transform.basis.z * speed_mps
	move_and_slide()
	var traveled: float = Vector2(global_position.x - previous.x, global_position.z - previous.z).length()
	distance_m += traveled
	if is_on_wall():
		speed_mps = minf(speed_mps, traveled / delta)

func reset_drive() -> void:
	speed_mps = 0.0
	velocity = Vector3.ZERO
