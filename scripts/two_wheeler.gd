class_name TwoWheeler
extends Node3D

# Rickshaw or motorcycle with its riders: wheels and cranks turn with the road, a bike leans into bends.
const PULLERS: int = 8
const WHEEL := {"rickshaw":0.355,"motorbike":0.30}
static var _library: Dictionary = {}
static var _wheel_materials: Dictionary = {}
var kind: String
var _wheels: Array[Node3D] = []
var _cranks: Node3D
var _driver: MeshInstance3D
var _fare: MeshInstance3D
var _gamcha: MeshInstance3D
var _cloth: StandardMaterial3D
var _shirt: StandardMaterial3D
const LUNGIS: Array[String] = ["lungi_blue","lungi_green","lungi_maroon"]
const SHIRTS: Array[Color] = [Color(0.95,0.93,0.88),Color(0.62,0.70,0.80),Color(0.80,0.66,0.50),Color(0.62,0.66,0.54),Color(0.72,0.50,0.46)]
static var _wardrobe: Dictionary = {}
var _frame: Node3D
var _shell: Array[MeshInstance3D] = []
const HELMETS: Array[Color] = [Color("#17181b"),Color("#8e1a1f"),Color("#d8d8d2"),Color("#1c3f86"),Color("#24272b"),Color("#b3621a"),Color("#3a3f44")]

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
			if wheel is MeshInstance3D:
				_finish_spoked(wheel as MeshInstance3D)
	_cranks = _frame.find_child("cranks",true,false) as Node3D
	_driver = MeshInstance3D.new()
	_frame.add_child(_driver)
	if kind == "rickshaw":
		_fare = MeshInstance3D.new()
		_frame.add_child(_fare)
		_gamcha = MeshInstance3D.new()
		_frame.add_child(_gamcha)
	else:
		var helmet: Node3D = load("res://assets/traffic/helmet.glb").instantiate()
		helmet.name = "Helmet"
		_shell = VehicleLook.wear(helmet)
		_frame.add_child(helmet)
	dress(0)

func _finish_spoked(wheel: MeshInstance3D) -> void:
	if not _wheel_materials.has(kind):
		var source := wheel.mesh.surface_get_material(0) as BaseMaterial3D
		if source == null or source.albedo_texture == null:
			return
		var finish := ShaderMaterial.new()
		finish.shader = preload("res://assets/traffic_spoked_wheel.gdshader")
		finish.set_shader_parameter("art",source.albedo_texture)
		finish.set_shader_parameter("radius",WHEEL[kind])
		finish.set_shader_parameter("rubber_start",0.88 if kind == "rickshaw" else 0.70)
		finish.set_shader_parameter("tread_width",0.024 if kind == "rickshaw" else 0.048)
		_wheel_materials[kind] = finish
	wheel.set_surface_override_material(0,_wheel_materials[kind])

func dress(number: int, fare: bool = true) -> void:
	if kind == "rickshaw":
		_driver.mesh = _rider("puller_0")
		_cloth = _worn("lungi:%d" % (number%3),1,LUNGIS[number%3],Color.WHITE)
		_shirt = _worn("shirt:%d" % (number/3%SHIRTS.size()),0,"",SHIRTS[number/3%SHIRTS.size()])
		_driver.set_surface_override_material(0,_shirt)
		_driver.set_surface_override_material(1,_cloth)
		_gamcha.mesh = _rider("gamcha_neck" if number/2%5 < 3 else "gamcha_head")
		_fare.visible = fare
		_fare.mesh = _rider(["fare_01","fare_07"][number%2])
		return
	_driver.mesh = _rider("biker_04")
	var helmet := _frame.get_node("Helmet") as Node3D
	helmet.position = Vector3(_driver.mesh.get_meta("head"))+Vector3(0,0.115,-0.025)
	helmet.rotation.x = -0.10
	VehicleLook.paint(_shell,HELMETS[number%HELMETS.size()],number)

static func _worn(key: String, surface: int, sheet: String, tint: Color) -> StandardMaterial3D:
	# One material per garment colour, shared by every rickshaw.
	if not _wardrobe.has(key):
		var material := _rider("puller_0").surface_get_material(surface).duplicate() as StandardMaterial3D
		if sheet != "":
			material.albedo_texture = load("res://assets/traffic/riders/%s.jpg" % sheet)
		material.albedo_color = tint
		_wardrobe[key] = material
	return _wardrobe[key]

func roll(metres: float, lean: float, steer: float = 0.0) -> void:
	for wheel in _wheels:
		var roll_angle := -fposmod(metres/float(WHEEL[kind]),TAU)
		var yaw := steer if wheel.name.begins_with("wheel_front") else 0.0
		wheel.basis = Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,roll_angle)
	if _cranks != null:
		var turn := fposmod(metres/2.4,1.0)
		_cranks.rotation.x = -turn*TAU
		var next := _rider("puller_%d" % (int(turn*PULLERS+0.5)%PULLERS))
		if next != _driver.mesh:
			# A new mesh forgets its overrides.
			_driver.mesh = next
			_driver.set_surface_override_material(0,_shirt)
			_driver.set_surface_override_material(1,_cloth)
	else:
		_frame.rotation.z = lean
