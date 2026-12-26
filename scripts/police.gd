class_name Police
extends Node3D

# A patrol follows the driver's own trail, so it stays on the road without a second route finder.
signal fined(amount: int, reason: String)
signal notice(text: String)
const SPEED: float = 16.0
const VEHICLE_FINE: int = 200
const PEDESTRIAN_FINE: int = 500
const ESCAPE_METRES: float = 200.0
var chasing: bool = false
var _trail: Array[Vector3] = []
var _fine: int = 0
var _reason := ""
var _time: float = 0.0
var _lamp := StandardMaterial3D.new()

func _ready() -> void:
	add_child(TrafficAI.MODELS["sedan"].instantiate())
	var bar := MeshInstance3D.new()
	bar.mesh = BoxMesh.new()
	bar.mesh.size = Vector3(0.9,0.14,0.25)
	_lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bar.material_override = _lamp
	bar.position.y = 1.65
	add_child(bar)
	hide()

func report(collider: Object) -> void:
	if chasing or collider == null:
		return
	if collider.has_meta("pedestrian"):
		_fine = PEDESTRIAN_FINE
		_reason = "hitting a pedestrian"
	elif collider.has_meta("traffic_slot"):
		_fine = VEHICLE_FINE
		_reason = "causing a collision"
	else:
		return
	chasing = true
	_time = 0.0
	if not _trail.is_empty():
		position = _trail[0]
	show()
	notice.emit("Police! Pull over and stop.")

func cancel() -> void:
	chasing = false
	_trail.clear()
	hide()

func tick(delta: float, at: Vector3, speed: float) -> void:
	if _trail.is_empty() or _trail[-1].distance_to(at) > 3.0:
		_trail.append(at)
		if _trail.size() > (120 if chasing else 10):
			_trail.pop_front()
	if not chasing:
		return
	_time += delta
	_lamp.albedo_color = Color.RED if int(_time*5.0)%2 == 0 else Color.BLUE
	var gap := position.distance_to(at)
	if gap > 9.0:
		while _trail.size() > 1 and position.distance_to(_trail[0]) < 1.0:
			_trail.pop_front()
		if not _trail.is_empty():
			var way := _trail[0]-position
			if way.length() > 0.1:
				rotation.y = atan2(-way.x,-way.z)
			position = position.move_toward(_trail[0],SPEED*delta)
	elif absf(speed) < 0.5:
		_close(_fine,"Fined Tk %d for %s.")
		return
	if gap > ESCAPE_METRES or _time > 90.0:
		_close(_fine*2,"Number plate noted: fined Tk %d for %s and not stopping.")

func _close(amount: int, words: String) -> void:
	var reason := _reason
	cancel()
	notice.emit(words % [amount,reason])
	fined.emit(amount,reason)
