class_name TwoWheeler
extends Node3D

# Rickshaw or motorcycle with its riders: wheels and cranks turn with the road, a bike leans into bends.
const PULLERS: int = 8
const WHEEL := {"rickshaw":0.355,"motorbike":0.30}
static var _library: Dictionary = {}
var kind: String
var _wheels: Array[Node3D] = []
var _cranks: Node3D
var _driver: MeshInstance3D
var _fare: MeshInstance3D
var _frame: Node3D

static func create(what: String) -> TwoWheeler:
	var result := TwoWheeler.new()
	result.kind = what
	result._assemble()
	return result

static func _rider(label: String) -> Mesh:
	if not _library.has(label):
		_library[label] = load("res://assets/traffic/riders/%s.res" % label)
	return _library[label]

func _assemble() -> void:
	_frame = load("res://assets/traffic/%s.glb" % kind).instantiate()
	add_child(_frame)
	# Traffic positions are body centres.
	_frame.position.z = 0.145 if kind == "rickshaw" else 0.0
	for name in ["wheel_front","wheel_left","wheel_right","wheel_rear"]:
		var wheel := _frame.find_child(name,true,false) as Node3D
		if wheel != null:
			_wheels.append(wheel)
	_cranks = _frame.find_child("cranks",true,false) as Node3D
	_driver = MeshInstance3D.new()
	_frame.add_child(_driver)
	if kind == "rickshaw":
		_fare = MeshInstance3D.new()
		_frame.add_child(_fare)
	else:
		var helmet: Node3D = load("res://assets/traffic/helmet.glb").instantiate()
		helmet.name = "Helmet"
		_frame.add_child(helmet)
	dress(0)

func dress(number: int) -> void:
	if kind == "rickshaw":
		_driver.mesh = _rider("puller_0")
		# Some rickshaws run empty.
		_fare.visible = number%3 != 0
		_fare.mesh = _rider(["fare_01","fare_07"][number%2])
		return
	_driver.mesh = _rider("biker_04")
	var helmet := _frame.get_node("Helmet") as Node3D
	helmet.position = Vector3(_driver.mesh.get_meta("head"))+Vector3(0,0.165,-0.02)

func roll(metres: float, lean: float) -> void:
	for wheel in _wheels:
		wheel.rotation.x = -fposmod(metres/float(WHEEL[kind]),TAU)
	if _cranks != null:
		var turn := fposmod(metres/2.4,1.0)
		_cranks.rotation.x = -turn*TAU
		_driver.mesh = _rider("puller_%d" % (int(turn*PULLERS+0.5)%PULLERS))
	else:
		_frame.rotation.z = lean
