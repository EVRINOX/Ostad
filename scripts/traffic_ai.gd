class_name TrafficAI
extends Node3D

const MAX_CARS: int = 46
const LOW_CARS: int = 18
const SPAWN_MIN: float = 30.0
const SPAWN_MAX: float = 140.0
const DESPAWN_DISTANCE: float = 180.0
const SIZES := {
	"rickshaw":Vector3(1.1,1.86,2.44),"motorbike":Vector3(0.72,1.72,1.95),
	"cng":Vector3(1.4,1.8,2.66),"sedan":Vector3(1.79,1.43,4.66),"hatchback":Vector3(1.66,1.51,3.72),"suv":Vector3(1.84,2.01,4.93),"pickup":Vector3(1.98,2.40,5.10),"microbus":Vector3(1.76,1.98,4.82),
	"city_bus":Vector3(2.44,3.30,11.1),"truck":Vector3(2.47,2.68,7.50),"ambulance":Vector3(1.75,2.05,4.75),
	"police":Vector3(1.80,2.05,5.25),"coach":Vector3(2.45,3.38,11.97)}
# One mesh wears three liveries, see tools/build_local_bus.py. Its licence is non-commercial: assets/ATTRIBUTION.txt.
const LOCAL_BUS := preload("res://assets/traffic/local_bus.glb")
const LOCAL_BUS_LAMPS := [Vector3(0.88,0.76,4.94),Vector3(0.93,1.25,4.92)]
const LOCAL_BUS_TURNS := [Vector3(1.05,0.76,4.90),Vector3(0.93,1.25,4.94)]
# The short Scania in four liveries, see tools/build_scania.py.
const DHAKA_BUS := preload("res://assets/traffic/dhaka_bus.glb")
const DHAKA_BUS_SIZE := Vector3(2.44,3.30,11.14)
const DHAKA_BUS_LAMPS := [Vector3(0.84,0.88,5.30),Vector3(1.01,1.24,5.52)]
# A longer one with a higher waist for the highway operators.
const HIGHWAY_BUS := preload("res://assets/traffic/highway_bus.glb")
const DHAKA_BUS_TURNS := [Vector3(1.05,0.87,5.20),Vector3(1.01,1.08,5.54)]
# A model key is selected once per traffic vehicle. Route rules still use the class.
const VARIANTS := {
	"sedan":["sedan","camry","sonata","prius","azera","accent"],
	"microbus":["microbus","commuter","quest","voyager"],
	"city_bus":["city_turag","local_number6","city_victor","city_ochim","city_raida","city_projapoti","local_taranga","city_boishakhi","city_azmeri","local_brtc","city_prochesta","city_agradut","city_asmani"],
	"truck":["truck","hino500","dutro","hinobox"],
	"coach":["shohagh","highway_ena","selega","shohagh","scania"]
}
# Collision dimensions in metres.
const GEOMETRY := {
	"sedan":Vector3(1.79,1.43,4.66),
	"hatchback":Vector3(1.66,1.51,3.72),
	"microbus":Vector3(1.76,1.98,4.82),
	"sonata":Vector3(1.83,1.47,4.80),
	"camry":Vector3(1.82,1.46,4.78),
	"azera":Vector3(1.86,1.48,4.91),
	"prius":Vector3(1.76,1.50,4.53),
	"accent":Vector3(1.68,1.44,4.23),
	"suv":Vector3(1.84,2.01,4.93),
	"voyager":Vector3(1.85,1.66,4.52),
	"pickup":Vector3(1.98,2.40,5.10),
	"commuter":Vector3(1.90,2.10,4.93),
	"truck":Vector3(2.47,2.68,7.50),
	"quest":Vector3(1.87,1.54,4.35),
	"local_number6":Vector3(2.44,2.94,10.01),"local_taranga":Vector3(2.44,2.94,10.01),"local_brtc":Vector3(2.44,2.94,10.01),
	"city_victor":DHAKA_BUS_SIZE,"city_raida":DHAKA_BUS_SIZE,"city_boishakhi":DHAKA_BUS_SIZE,"city_agradut":DHAKA_BUS_SIZE,
	"city_turag":DHAKA_BUS_SIZE,"city_ochim":DHAKA_BUS_SIZE,"city_projapoti":DHAKA_BUS_SIZE,"city_azmeri":DHAKA_BUS_SIZE,"city_prochesta":DHAKA_BUS_SIZE,"city_asmani":DHAKA_BUS_SIZE,"highway_ena":Vector3(2.44,3.70,12.44),
	"police":Vector3(1.80,2.05,5.25),
	"selega":Vector3(2.45,3.38,11.97),
	"scania":Vector3(2.40,3.57,13.80),"shohagh":Vector3(2.40,3.57,13.80),
	"hino500":Vector3(2.46,2.91,6.92),
	"dutro":Vector3(1.92,2.84,5.15),
	"hinobox":Vector3(2.32,3.25,7.99)
}
# Front and rear ground contacts measured from the model origin in metres.
# The truck pivots midway between its two rear axles. Rickshaw includes the frame offset.
const AXLES := {
	"sedan":Vector2(1.415,1.297), "hatchback":Vector2(1.132,1.278),
	"microbus":Vector2(1.319,1.325), "sonata":Vector2(1.485,1.312),
	"camry":Vector2(1.45,1.31), "azera":Vector2(1.487,1.337),
	"prius":Vector2(1.34,1.374), "accent":Vector2(1.296,1.117),
	"suv":Vector2(1.618,1.242), "voyager":Vector2(1.441,1.419),
	"pickup":Vector2(1.682,1.594), "commuter":Vector2(1.253,1.324),
	"truck":Vector2(2.582,1.753), "quest":Vector2(1.269,1.319),
	"ambulance":Vector2(1.52,1.18), "cng":Vector2(1.09,0.905),
	"motorbike":Vector2(0.66,0.62), "rickshaw":Vector2(0.785,0.665),
	"city_victor":Vector2(2.905,2.295),"city_raida":Vector2(2.905,2.295),"city_boishakhi":Vector2(2.905,2.295),"city_agradut":Vector2(2.905,2.295),
	"city_turag":Vector2(2.905,2.295),"city_ochim":Vector2(2.905,2.295),"city_projapoti":Vector2(2.905,2.295),"city_azmeri":Vector2(2.905,2.295),"city_prochesta":Vector2(2.905,2.295),"city_asmani":Vector2(2.905,2.295),"highway_ena":Vector2(3.555,2.945),
	"local_number6":Vector2(2.785,2.32),"local_taranga":Vector2(2.785,2.32),"local_brtc":Vector2(2.785,2.32),
		"police":Vector2(1.588,1.202), "selega":Vector2(3.277,2.723),
	# Midway between the drive axle and the trailing one.
	"scania":Vector2(4.256,2.939),"shohagh":Vector2(4.256,2.939), "hino500":Vector2(2.071,1.799),
	"dutro":Vector2(1.348,1.177), "hinobox":Vector2(2.813,1.537)
}
const MODELS := {
	"police":preload("res://assets/traffic/police.glb"),
	"selega":preload("res://assets/traffic/selega.glb"),
	"scania":preload("res://assets/traffic/scania.glb"),"shohagh":preload("res://assets/traffic/scania.glb"),
	"hino500":preload("res://assets/traffic/hino500.glb"),
	"dutro":preload("res://assets/traffic/dutro.glb"),
	"hinobox":preload("res://assets/traffic/hinobox.glb"),
	"sonata":preload("res://assets/traffic/sonata.glb"),
	"camry":preload("res://assets/traffic/camry.glb"),
	"azera":preload("res://assets/traffic/azera.glb"),
	"prius":preload("res://assets/traffic/prius.glb"),
	"accent":preload("res://assets/traffic/accent.glb"),
	"voyager":preload("res://assets/traffic/voyager.glb"),
	"commuter":preload("res://assets/traffic/commuter.glb"),
	"quest":preload("res://assets/traffic/quest.glb"),
	"local_number6":LOCAL_BUS,"local_taranga":LOCAL_BUS,"local_brtc":LOCAL_BUS,
	"city_victor":DHAKA_BUS,"city_raida":DHAKA_BUS,"city_boishakhi":DHAKA_BUS,"city_agradut":DHAKA_BUS,
	"city_turag":DHAKA_BUS,"city_ochim":DHAKA_BUS,"city_projapoti":DHAKA_BUS,"city_azmeri":DHAKA_BUS,"city_prochesta":DHAKA_BUS,"city_asmani":DHAKA_BUS,"highway_ena":HIGHWAY_BUS,
	"cng":preload("res://assets/vehicles/cng.glb"),"sedan":preload("res://assets/traffic/altima.glb"),"hatchback":preload("res://assets/traffic/march.glb"),
	"suv":preload("res://assets/traffic/cruiser.glb"),"pickup":preload("res://assets/traffic/master.glb"),"microbus":preload("res://assets/traffic/hiace.glb"),
	"truck":preload("res://assets/traffic/kamaz.glb"),"ambulance":preload("res://assets/traffic/ambulance.glb")}
const LIGHT_CNG := preload("res://assets/vehicles/cng_traffic.glb")
# Half width, height and distance from the middle of the head and tail lamps.
const LAMPS := {
	"police":[Vector3(0.620,0.865,2.330),Vector3(0.800,0.930,2.330)],
	"selega":[Vector3(1.000,0.600,5.900),Vector3(1.080,1.000,5.960)],
	"scania":[Vector3(0.900,0.780,6.860),Vector3(1.020,1.250,6.900)],"shohagh":[Vector3(0.900,0.780,6.860),Vector3(1.020,1.250,6.900)],
	"hino500":[Vector3(0.940,0.930,3.380),Vector3(0.850,0.780,3.560)],
	"dutro":[Vector3(0.758,0.658,2.250),Vector3(0.740,0.540,2.560)],
	"hinobox":[Vector3(0.840,0.720,3.950),Vector3(0.880,0.560,3.990)],
	"accent":[Vector3(0.590,0.697,1.918),Vector3(0.643,0.858,1.951)],
	"sedan":[Vector3(0.626,0.660,2.143),Vector3(0.646,0.885,2.161)],
	"azera":[Vector3(0.684,0.692,2.261),Vector3(0.647,0.886,2.234)],
	"camry":[Vector3(0.645,0.716,2.129),Vector3(0.643,0.859,2.154)],
	"commuter":[Vector3(0.704,0.924,2.365),Vector3(0.842,1.003,2.377)],
	"suv":[Vector3(0.612,0.977,2.243),Vector3(0.588,0.799,2.359)],
	"microbus":[Vector3(0.605,0.810,2.278),Vector3(0.771,0.906,2.365)],
	"truck":[Vector3(0.910,0.778,3.722),Vector3(0.880,0.804,3.765)],
	"hatchback":[Vector3(0.600,0.825,1.664),Vector3(0.696,1.040,1.642)],
	"pickup":[Vector3(0.682,0.843,2.467),Vector3(0.882,0.687,2.484)],
	"prius":[Vector3(0.647,0.707,2.022),Vector3(0.680,1.012,2.084)],
	"quest":[Vector3(0.623,0.713,1.948),Vector3(0.709,0.943,1.968)],
	"sonata":[Vector3(0.666,0.694,2.225),Vector3(0.664,0.875,2.258)],
	"local_number6":LOCAL_BUS_LAMPS,"local_taranga":LOCAL_BUS_LAMPS,"local_brtc":LOCAL_BUS_LAMPS,
	"city_victor":DHAKA_BUS_LAMPS,"city_raida":DHAKA_BUS_LAMPS,"city_boishakhi":DHAKA_BUS_LAMPS,"city_agradut":DHAKA_BUS_LAMPS,
	"city_turag":DHAKA_BUS_LAMPS,"city_ochim":DHAKA_BUS_LAMPS,"city_projapoti":DHAKA_BUS_LAMPS,"city_azmeri":DHAKA_BUS_LAMPS,"city_prochesta":DHAKA_BUS_LAMPS,"city_asmani":DHAKA_BUS_LAMPS,"highway_ena":[Vector3(0.84,0.88,5.95),Vector3(1.01,1.24,6.06)],
	"voyager":[Vector3(0.653,0.696,2.132),Vector3(0.749,0.857,2.115)],
	"cng":[Vector3(0.240,0.800,1.050),Vector3(0.520,0.620,1.320)],
	"motorbike":[Vector3(0.000,0.860,0.860),Vector3(0.000,0.740,0.980)],
	"ambulance":[Vector3(0.620,0.820,2.280),Vector3(0.750,0.930,2.320)],
}
# Actual outer indicator centres, including the vertical stacks on vans.
const INDICATORS := {
	"police":[Vector3(0.760,0.870,2.210),Vector3(0.820,1.080,2.330)],
	"selega":[Vector3(1.150,0.620,5.780),Vector3(1.130,1.180,5.930)],
	"scania":[Vector3(1.080,0.800,6.700),Vector3(1.080,1.450,6.880)],"shohagh":[Vector3(1.080,0.800,6.700),Vector3(1.080,1.450,6.880)],
	"hino500":[Vector3(1.100,1.300,3.120),Vector3(0.980,0.780,3.550)],
	"dutro":[Vector3(0.880,0.700,2.120),Vector3(0.860,0.540,2.550)],
	"hinobox":[Vector3(1.000,0.780,3.880),Vector3(1.000,0.560,3.980)],
	"accent":[Vector3(0.728,0.697,1.870),Vector3(0.781,0.858,1.909)],
	"sedan":[Vector3(0.764,0.660,2.112),Vector3(0.784,0.885,2.091)],
	"azera":[Vector3(0.822,0.692,2.227),Vector3(0.785,0.886,2.247)],
	"camry":[Vector3(0.783,0.716,2.093),Vector3(0.781,0.859,2.102)],
	"commuter":[Vector3(0.842,0.924,2.301),Vector3(0.842,1.162,2.373)],
	"suv":[Vector3(0.750,0.977,2.168),Vector3(0.726,0.799,2.341)],
	"microbus":[Vector3(0.743,0.810,2.227),Vector3(0.771,1.065,2.366)],
	"truck":[Vector3(1.048,0.778,3.704),Vector3(1.018,0.804,3.747)],
	"hatchback":[Vector3(0.738,0.825,1.542),Vector3(0.696,1.199,1.629)],
	"pickup":[Vector3(0.820,0.843,2.449),Vector3(0.882,0.846,2.511)],
	"prius":[Vector3(0.785,0.707,2.017),Vector3(0.818,1.012,2.066)],
	"quest":[Vector3(0.761,0.713,1.902),Vector3(0.709,1.102,1.939)],
	"sonata":[Vector3(0.804,0.694,2.151),Vector3(0.802,0.875,2.179)],
	"local_number6":LOCAL_BUS_TURNS,"local_taranga":LOCAL_BUS_TURNS,"local_brtc":LOCAL_BUS_TURNS,
	"city_victor":DHAKA_BUS_TURNS,"city_raida":DHAKA_BUS_TURNS,"city_boishakhi":DHAKA_BUS_TURNS,"city_agradut":DHAKA_BUS_TURNS,
	"city_turag":DHAKA_BUS_TURNS,"city_ochim":DHAKA_BUS_TURNS,"city_projapoti":DHAKA_BUS_TURNS,"city_azmeri":DHAKA_BUS_TURNS,"city_prochesta":DHAKA_BUS_TURNS,"city_asmani":DHAKA_BUS_TURNS,"highway_ena":[Vector3(1.05,0.87,5.80),Vector3(1.01,1.08,6.06)],
	"voyager":[Vector3(0.791,0.696,2.070),Vector3(0.749,1.016,2.075)],
	"cng":[Vector3(0.340,0.780,1.050),Vector3(0.620,0.600,1.320)],
	"motorbike":[Vector3(0.260,0.840,0.860),Vector3(0.260,0.720,0.980)],
	"ambulance":[Vector3(0.720,0.800,2.280),Vector3(0.850,0.910,2.320)],
}
# Share of traffic and the narrowest road each kind uses.
# Rickshaws keep to the smaller streets, as they do in the real city.
const MIX: Array = [["rickshaw",34,3.4],["motorbike",20,3.4],["cng",12,3.4],["sedan",24,4.6],["hatchback",10,4.6],["suv",6,4.9],["pickup",6,4.9],["microbus",9,4.9],["city_bus",29,6.0],["truck",6,6.0],["ambulance",1,4.9],["police",2,4.9],["coach",3,9.0]]
# At most this many at once near the player.
const FEW := {"truck":4,"police":2,"coach":2}
# Wheelbase, tightest rear-axle radius, corner size, cruising share of the road's speed, pull-away and braking (m/s2).
const DRIVE := {
	"rickshaw":[1.45,1.9,3.6,0.42,0.8,2.2],"motorbike":[1.3,2.2,4.0,1.42,3.0,5.4],"cng":[1.9,2.5,4.4,1.06,1.9,4.4],
	"sedan":[2.6,4.3,5.8,1.28,2.5,5.0],"hatchback":[2.4,4.1,5.6,1.28,2.5,5.0],"suv":[2.76,4.6,6.0,1.28,2.4,5.0],"pickup":[3.0,4.8,6.2,1.2,2.2,4.7],"microbus":[2.7,4.7,6.0,1.18,2.1,4.7],
	"city_bus":[5.02,7.0,9.0,1.02,1.3,3.8],"truck":[4.45,6.4,8.5,0.95,1.1,3.5],"ambulance":[2.7,4.7,6.0,1.38,2.4,5.0],
	"police":[2.79,4.6,6.0,1.3,2.5,5.0],"coach":[6.4,9.0,11.0,1.0,1.1,3.4]}
const PLAN: float = 42.0
const LATERAL_GRIP: float = 2.7
const CAR_PAINT: Array[Color] = [Color("#e8e8e4"),Color("#dfe1e0"),Color("#c3c6c6"),Color("#8d9292"),Color("#33373a"),Color("#26292c"),Color("#7c1f24"),Color("#2f4058"),Color("#d9d2bf"),Color("#5b6459"),Color("#e4e4df"),Color("#a9adae")]
const TRUCK_PAINT: Array[Color] = [Color("#d8a11c"),Color("#2c5f9c"),Color("#b8372c"),Color("#3d7a4c")]
const COACH_PAINT: Array[Color] = [Color("#e4e6e4"),Color("#8f1d22"),Color("#1f4f86"),Color("#e4e6e4"),Color("#2d6b52")]
const BIKE_PAINT: Array[Color] = [Color("#a81c22"),Color("#1b1c1f"),Color("#1f4c9c"),Color("#24262a"),Color("#7d1016"),Color("#c9ccce")]
var stream: WorldStream
var player: DriverVehicle
var limit: int = 8
var cars: Array[Dictionary] = []
var edges: Dictionary = {}
var outgoing: Dictionary = {}
var _tile_edges: Dictionary = {}
var _tile_roads: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _visuals: Array[Node3D] = []
# A vehicle keeps its slot for life. The slot borrows a model of the right kind and hands it back afterwards.
var _bodies: Array[Body] = []
var _spare: Dictionary = {}
# Bound detached model nodes across liveries, not just per model.
const SPARE_LIMIT := 12
var _spare_count := 0
# The car each slot is dressed as, and whether it carried a fare.
var _worn: Array = []
var _worn_fare := PackedInt32Array()
var _seen := PackedInt32Array()
var _solid := PackedInt32Array()
var _round: int = 0
var _paints: Dictionary = {}
const WHEEL_VIEW: float = 34.0
# Beyond this no shadow is drawn, bodies cannot be touched and drivers think less often.
const CLOSE: float = 36.0
const FAR_TICKS: int = 3
const DISTANT: float = 75.0
const DISTANT_TICKS: int = 5

class Body:
	var model_key: String
	var node: Node3D
	var rig: WheelRig
	var casters: Array[GeometryInstance3D] = []
	# Painted parts with working lamps, and what those lamps show now.
	var lit: Array[MeshInstance3D] = []
	var shown := Vector4(-1,0,0,0)
	var near: bool = true
	var detailed: bool = true

	func set_near(on: bool) -> void:
		if on == near:
			return
		near = on
		for part in casters:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

var yard: ChargingYard
var lines: BusLines
const BUS_KINDS: Array = ["city_bus","bus"]
var _colliders: Array[AnimatableBody3D] = []
var _respawn: float = 0.0
var _tick: int = 0
# How busy the roads are at this time of day, and whether drivers have their lamps on.
var crowding: float = 1.0
var gloom: float = 0.0
var _glows: MultiMesh
var _beams: MultiMesh
# Amber flashes of the indicators, day and night.
var _flashes: MultiMesh
const BLINK: float = 0.72
var _clock: float = 0.0
var _all: Array[Dictionary] = []
static var _rows: Dictionary = {}
var _serial: int = 0
var _open_ends: Dictionary = {}
var incoming: Dictionary = {}
var junctions := Junctions.new()
var _alive: Dictionary = {}

func _ready() -> void:
	_rng.seed = 1842026
	junctions.traffic = self
	_toot = AudioStreamPlayer3D.new()
	_toot.max_distance = 44.0
	_toot.unit_size = 7.0
	add_child(_toot)
	for n in MAX_CARS:
		var visual := Node3D.new()
		_bodies.append(null)
		_worn.append(null)
		_worn_fare.append(-1)
		_seen.append(0)
		_solid.append(0)
		visual.hide()
		add_child(visual)
		_visuals.append(visual)
		var collider := AnimatableBody3D.new()
		collider.set_meta("traffic_slot",n)
		collider.collision_layer = 1
		collider.collision_mask = 0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = SIZES["cng"]
		shape.shape = box
		shape.disabled = true
		collider.add_child(shape)
		add_child(collider)
		_colliders.append(collider)
	_build_lamps()
	yard = ChargingYard.new()
	yard.traffic = self
	add_child(yard)

func configure(world: WorldStream, driver: DriverVehicle) -> void:
	stream = world
	player = driver
	limit = MAX_CARS if stream._city_mode else 8
	if not player.impact.is_connected(_on_impact):
		player.impact.connect(_on_impact)
	cars.clear()
	yard.reset()
	rebuild()

func _key(point: Vector2) -> String:
	return "%d:%d" % [roundi(point.x*10.0),roundi(point.y*10.0)]

func _add_edge(tile: Vector2i, a: Vector2, b: Vector2, width: float, road_class: String, bridge: bool = false, one_way: bool = false, lane_count: int = 0) -> void:
	var length: float = a.distance_to(b)
	if length < 0.1:
		return
	var start: String = _key(a)
	var end: String = _key(b)
	var id: String = start+">"+end
	_tile_edges[tile].append(id)
	if edges.has(id):
		edges[id]["owners"] += 1
		return
	var speed: float = 10.0 if road_class in ["motorway","trunk","primary"] else 6.0
	var edge: Dictionary = {"id":id,"a":a,"b":b,"start":start,"end":end,"owners":1,
		"length":length,"width":width,"road_class":road_class,"lane_count":lane_count,"lane":0.0,"speed":speed,"bridge":bridge,"one_way":one_way,"busy":road_class in ["trunk","primary","secondary","tertiary"],"bumps":[]}
	edge["lane"] = lane_side(edge,0)
	edges[id] = edge
	if not outgoing.has(start):
		outgoing[start] = []
	outgoing[start].append(id)
	if not incoming.has(end):
		incoming[end] = []
	incoming[end].append(id)

func _drop_tile(tile: Vector2i) -> void:
	for id: String in _tile_edges[tile]:
		var edge: Dictionary = edges[id]
		edge["owners"] -= 1
		if int(edge["owners"]) > 0:
			continue
		edges.erase(id)
		outgoing[edge["start"]].erase(id)
		if outgoing[edge["start"]].is_empty():
			outgoing.erase(edge["start"])
		incoming[edge["end"]].erase(id)
		if incoming[edge["end"]].is_empty():
			incoming.erase(edge["end"])
	_tile_edges.erase(tile)
	_tile_roads.erase(tile)

func _take_tile(tile: Vector2i, roads: Array) -> void:
	_tile_edges[tile] = []
	_tile_roads[tile] = roads
	for road: Dictionary in roads:
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var one_way: String = road["oneway"]
		var cls: String = road["class"]
		var width: float = road["width"]
		if one_way != "-1":
			_add_edge(tile,a,b,width,cls,road["bridge"],one_way in ["yes","1","true"] or (one_way == "unknown" and cls in ["motorway","motorway_link"]),int(road.get("lane_count",0)))
		if one_way not in ["yes","1","true"] and not (one_way == "unknown" and cls in ["motorway","motorway_link"]):
			_add_edge(tile,b,a,width,cls,road["bridge"],one_way == "-1",int(road.get("lane_count",0)))
	for bump: Dictionary in stream._bumps.get(tile,[]):
		var at: Vector2 = bump["at"]
		for id: String in _tile_edges[tile]:
			var edge: Dictionary = edges[id]
			var from: Vector2 = edge["a"]
			var to: Vector2 = edge["b"]
			if Geometry2D.get_closest_point_to_segment(at,from,to).distance_squared_to(at) >= 0.16:
				continue
			var along: float = (at-from).dot((to-from).normalized())
			if along > 0.0 and along < float(edge["length"]) and not edge["bumps"].has(along):
				edge["bumps"].append(along)

func rebuild() -> void:
	# Only streets that came or went are touched; the rest of the graph stays as it is.
	_open_ends.clear()
	if stream == null:
		edges.clear()
		outgoing.clear()
		incoming.clear()
		junctions.forget()
		_tile_edges.clear()
		_tile_roads.clear()
		return
	var changed: bool = false
	for tile: Vector2i in _tile_edges.keys():
		if not is_same(stream._road_cache.get(tile),_tile_roads[tile]):
			_drop_tile(tile)
			changed = true
	for tile: Vector2i in stream._road_cache:
		if not _tile_edges.has(tile):
			_take_tile(tile,stream._road_cache[tile])
			changed = true
	if changed:
		var retained: Array[Dictionary] = []
		for car in cars:
			# A route that ended at the old edge of the map may lead on now.
			car["ended"] = false
			if _intact(car) or _rejoin(car):
				retained.append(car)
		cars = retained
		junctions.mapped.clear()
		if stream.controls != null:
			for item in stream.controls.mapped:
				junctions.mapped.append(Vector2(float(item["p"][0]),float(item["p"][1])))
		junctions.forget()
	if stream.controls != null and player != null:
		stream.controls.junctions = junctions
		stream.controls.survey(_player_xz())
	_refill()
	_render()

func set_low_graphics(low: bool) -> void:
	VehicleLook.set_simple(low)
	limit = (LOW_CARS if low else MAX_CARS) if stream != null and stream._city_mode else (4 if low else 8)
	while cars.size() > limit:
		cars.pop_back()
	_render()

func lanes(edge: Dictionary) -> int:
	var one_way: bool = edge["one_way"]
	return RoadNetwork.total_lanes(float(edge["width"]),one_way,bool(edge.get("bridge",false)),int(edge.get("lane_count",0)))/(1 if one_way else 2)

func lane_width(edge: Dictionary) -> float:
	return RoadNetwork.travel_lane_width(float(edge["width"]),bool(edge["one_way"]),bool(edge.get("bridge",false)),int(edge.get("lane_count",0)))

func lane_side(edge: Dictionary, lane: int) -> float:
	# Centre of the same physical lane marked by StreetMesher.
	var center := float(lanes(edge))*0.5 if edge["one_way"] else float(lanes(edge))
	return lane_width(edge)*(center-clampi(lane,0,lanes(edge)-1)-0.5)

func fits_lane(edge: Dictionary, body_width: float) -> bool:
	return lane_width(edge) >= body_width+(0.38 if body_width >= 2.8 else 0.24)

# Actual imported preview GLB envelopes, including projecting mirrors.
# Preserve body collision geometry; use the visible envelope for lane clearance.
static func model_width(key: String, body_width: float) -> float:
	if key.begins_with("city_") or key.begins_with("highway_") or key in ["scania","shohagh","selega"]:
		return maxf(body_width,2.92)
	if key.begins_with("local_"):
		return maxf(body_width,2.63)
	if key == "hatchback":
		return maxf(body_width,1.85)
	return body_width

static func class_width(kind: String) -> float:
	var width := model_width(kind,SIZES[kind].x)
	for variant: String in VARIANTS.get(kind,[]):
		if GEOMETRY.has(variant):
			width = maxf(width,model_width(variant,GEOMETRY[variant].x))
	return width

static func visible_width(car: Dictionary) -> float:
	return model_width(String(car.get("model_key",car["kind"])),float(car["size"].x))

func _spot(edge: Dictionary, distance: float, side: float) -> Vector2:
	var a: Vector2 = edge["a"]
	var direction: Vector2 = (Vector2(edge["b"])-a).normalized()
	return a+direction*distance+direction.orthogonal()*side

func _lane_position(edge: Dictionary, distance: float) -> Vector2:
	var a: Vector2 = edge["a"]
	var b: Vector2 = edge["b"]
	var direction: Vector2 = (b-a).normalized()
	# Bangladesh drives on the left side.
	return a+direction*distance+direction.orthogonal()*float(edge["lane"])

func _player_xz() -> Vector2:
	return Vector2(player.position.x,player.position.z)

func _refill() -> void:
	var wanted := roundi(limit*crowding)
	if player == null or cars.size() >= wanted:
		return
	var center := _player_xz()
	var candidates: Array = []
	var main_roads: Array = []
	for edge in edges.values():
		if float(edge["width"]) >= 3.5 and Geometry2D.get_closest_point_to_segment(center,edge["a"],edge["b"]).distance_to(center)<SPAWN_MAX:
			candidates.append(edge)
			if edge["busy"]:
				main_roads.append(edge)
	if candidates.is_empty():
		return
	for attempt in 120:
		if cars.size() >= wanted:
			break
		# Most vehicles keep to the main roads.
		var pool: Array = main_roads if not main_roads.is_empty() and _rng.randf() < 0.8 else candidates
		var edge: Dictionary = pool[_rng.randi_range(0,pool.size()-1)]
		var distance: float = float(edge["length"])*_rng.randf_range(0.15,0.85)
		var kind := _pick_kind(edge)
		if kind.is_empty():
			continue
		var lane := _rng.randi_range(0,lanes(edge)-1)
		if kind == "rickshaw":
			lane = 0
		if kind in ["city_bus","truck","cng","coach"] and _rng.randf() < 0.7:
			lane = 0
		var side := lane_side(edge,lane)
		var point: Vector2 = _spot(edge,distance,side)
		var gap: float = point.distance_to(_player_xz())
		if gap < SPAWN_MIN or gap > SPAWN_MAX or not stream.can_drive_at(point) or not _leads_on(edge["id"]):
			continue
		# Nobody appears inside a junction or right at its stop line.
		var ahead := junctions.at(edge["end"])
		if (ahead != null and (ahead.nodes.has(edge["start"]) or float(edge["length"])-distance < junctions.setback(edge)+SIZES[kind].z)) or (junctions.at(edge["start"]) != null and distance < 8.0+SIZES[kind].z*0.5):
			continue
		# Reserve enough room for the longest variant before selecting the actual body.
		var spawn_length: float = SIZES[kind].z
		for variant: String in VARIANTS.get(kind,[]):
			if GEOMETRY.has(variant):
				spawn_length = maxf(spawn_length,GEOMETRY[variant].z)
		var clear: bool = true
		for car in cars:
			if point.distance_to(car["position"]) < 4.5+(spawn_length+car["size"].z)*0.5:
				clear = false
		var line: int = -1
		if lines != null and kind in BUS_KINDS:
			line = lines.pick(point,_rng)
			clear = clear and line >= 0
		if clear:
			var car := make_car(kind,edge,distance,lane)
			if line >= 0:
				car["company"] = line
			car["speed"] = float(edge["speed"])*0.5
			_indicate(car)
			cars.append(car)

# Full-size buses belong on arterial corridors, not narrow residential/service lanes.
func _class_allowed(edge: Dictionary, kind: String, width: float) -> bool:
	if not fits_lane(edge,width):
		return false
	if kind not in ["city_bus","coach","truck"]:
		return true
	var road_class := String(edge.get("road_class","primary" if edge.get("busy",false) else "residential"))
	var main := road_class in ["motorway","trunk","primary","secondary","tertiary","motorway_link","trunk_link","primary_link","secondary_link","tertiary_link"]
	var usable := RoadNetwork.direction_width(float(edge.width),bool(edge.one_way),bool(edge.get("bridge",false)))
	return main and usable >= width+0.45 and float(edge.width) >= (4.5 if edge.one_way else 7.5)

func _turn_allowed(car: Dictionary, edge: Dictionary, next: Dictionary) -> bool:
	if not _class_allowed(next,String(car.kind),visible_width(car)):
		return false
	if car["size"].z < 6.5:
		return true
	var angle := absf(LanePath.heading({"edge":edge}).angle_to(LanePath.heading({"edge":next})))
	# Reject U-turns and tight corners with no space for the rear swing.
	if angle > 1.9:
		return false
	var radius: float = DRIVE[car.kind][1]
	var rear_margin := maxf(0.0,float(car["size"].z)*0.5-float(car["rear_reach"]))
	var swing := radius*(1.0-cos(angle*0.5))+rear_margin*sin(angle)*0.32
	var available := minf(float(edge.width),float(next.width))
	return angle < 0.55 or available >= visible_width(car)+2.0*swing+0.6

func _pick_kind(road: Variant, busy: bool = false) -> String:
	# Retain the diagnostic width-only API used by the existing traffic test.
	var edge: Dictionary = road if road is Dictionary else {"width":float(road),"one_way":false,"bridge":false,"busy":busy,"road_class":"primary" if float(road) >= 7.5 else "residential","lane_count":0}
	var total := 0.0
	var odds: Array = []
	for entry: Array in MIX:
		var kind: String = entry[0]
		if float(edge["width"]) < float(entry[2]) or not _class_allowed(edge,kind,class_width(kind)):
			continue
		if FEW.has(kind) and cars.filter(func(car): return car["kind"] == kind).size() >= int(FEW[kind]):
			continue
		if bool(edge.get("bridge",false)) and kind == "rickshaw":
			continue
		var share := float(entry[1])*(0.4 if edge["busy"] and kind == "rickshaw" else 1.0)
		odds.append([kind,share])
		total += share
	if odds.is_empty():
		return ""
	var pick := _rng.randf()*total
	for entry: Array in odds:
		pick -= float(entry[1])
		if pick <= 0.0:
			return entry[0]
	return odds[-1][0]

func _ahead_blocked(position_xz: Vector2, direction: Vector2, other: Vector2) -> bool:
	var delta: Vector2 = other-position_xz
	return delta.dot(direction) > 0.0 and delta.dot(direction) < 12.0 and absf(delta.dot(direction.orthogonal())) < 2.0

func _outline(point: Vector2, forward: Vector2, length: float) -> Array[Vector2]:
	# Long vehicles must be avoided at the nose and tail, not only at their centre.
	if length < 4.0:
		return [point]
	return [point,point+forward*(length*0.5-0.8),point-forward*(length*0.5-0.8)]

# Charging-yard vehicles have a class but no road variant.
static func _dimensions(car: Dictionary) -> Vector3:
	return car["size"] if car.has("size") else SIZES[car["kind"]]

func _crowding(point: Vector2, forward: Vector2, kind: String, other: Dictionary) -> float:
	return _overlap(point,forward,SIZES[kind],other)

func _overlap(point: Vector2, forward: Vector2, mine: Vector3, other: Dictionary) -> float:
	# How deep two bodies overlap, using a row of discs per vehicle. Zero or less means clear.
	var its: Vector3 = _dimensions(other)
	var reach: float = mine.x*0.5+its.x*0.5+0.16
	var center: Vector2 = other["position"]
	# A bounding circle rejects distant pairs before testing individual discs.
	var extent := (mine.z+its.z)*0.5+0.16
	if point.distance_squared_to(center) > extent*extent:
		return -INF
	var other_forward := _heading(other)
	var row := _discs(its)
	var closest := INF
	for a in _discs(mine):
		var sample := point+forward*a
		for b in row:
			closest = minf(closest,sample.distance_squared_to(center+other_forward*b))
	return reach-sqrt(closest)

static func _discs(size: Vector3) -> PackedFloat32Array:
	if _rows.has(size):
		return _rows[size]
	var reach := maxf(0.0,size.z*0.5-size.x*0.5)
	var count := maxi(2,ceili(reach*2.0/(size.x*0.95))+1)
	var result := PackedFloat32Array()
	for i in count:
		result.append(lerpf(-reach,reach,float(i)/(count-1)))
	_rows[size] = result
	return result

# A cell is wider than the longest look-ahead plus the length of a bus.
# The longest query is 38 m. The remaining 10 m covers movement during
# the 100 ms refresh interval. Positions in the buckets are live references.
var _cells: Dictionary = {}
var _neighbours: Dictionary = {}

var _grid_age := 0.0
var _indexed: Array[Dictionary] = []

func _stale_grid() -> bool:
	if _grid_age >= 0.1 or _indexed.size() != _all.size():
		return true
	for i in _all.size():
		if not is_same(_indexed[i],_all[i]):
			return true
	return false

func _index_traffic() -> void:
	_grid_age = 0.0
	_indexed = _all.duplicate()
	_cells.clear()
	_neighbours.clear()
	for car in _all:
		var cell := Vector2i((Vector2(car["position"])/48.0).floor())
		if not _cells.has(cell):
			_cells[cell] = []
		_cells[cell].append(car)

func _nearby(car: Dictionary) -> Array:
	var around := _nearby_point(car["position"])
	# A flyover and the street under it have nothing to do with each other.
	var mine := _level(car)
	for other: Dictionary in around:
		if absf(_level(other)-mine) > STOREY:
			return around.filter(func(near: Dictionary): return absf(_level(near)-mine) < STOREY)
	return around

static func _level(car: Dictionary) -> float:
	return (float(car.get("fore",0.0))+float(car.get("aft",0.0)))*0.5

const STOREY: float = 3.2

func _nearby_point(point: Vector2) -> Array:
	if _cells.is_empty():
		return _all
	var cell := Vector2i((point/48.0).floor())
	if not _neighbours.has(cell):
		var nearby: Array = []
		for x in range(cell.x-1,cell.x+2):
			for y in range(cell.y-1,cell.y+2):
				var key := Vector2i(x,y)
				if _cells.has(key):
					nearby.append_array(_cells[key])
		_neighbours[cell] = nearby
	return _neighbours[cell]

# Signed penetration on the four axes of two oriented vehicle footprints.
# Disc samples alone miss the outside corner of a swinging bus.
static func _penetration(offset: Vector2, a: Vector2, size: Vector3, b: Vector2, other: Vector3) -> float:
	var c := absf(a.dot(b))
	var d := absf(a.cross(b))
	var along := (size.z+other.z*c+other.x*d)*0.5-absf(offset.dot(a))
	var across := (size.x+other.x*c+other.z*d)*0.5-absf(offset.cross(a))
	var front := (other.z+size.z*c+size.x*d)*0.5-absf(offset.dot(b))
	var side := (other.x+size.x*c+size.z*d)*0.5-absf(offset.cross(b))
	return minf(minf(along,across),minf(front,side))

func _closing(car: Dictionary, point: Vector2, forward: Vector2, at: Vector2, way: Vector2, size: Vector3, margin: float) -> bool:
	var depth := _penetration(at-point,forward,car["size"],way,size)
	if depth <= -maxf(0.06,margin):
		return false
	# A vehicle already boxed in by another driver may still move away.
	var prior := _penetration(at-Vector2(car.position),_heading(car),car["size"],way,size)
	if (prior > 0.0 and depth < prior-0.00001) or (depth <= 0.0 and depth <= prior and absf(forward.dot(way)) > 0.995 and absf((at-point).cross(way)) > (car["size"].x+size.x)*0.5):
		# Parallel traffic can pass with a positive side gap even in a narrow lane.
		return false
	# In a perpendicular standoff the smallest separating axis may stay
	# constant while the backing car opens a gap on the second axis.
	if (car.has("back_left") or (point-Vector2(car.position)).dot(forward) < 0.0) and depth <= minf(0.0,prior)+0.00001 and point.distance_squared_to(at) > Vector2(car.position).distance_squared_to(at):
		return false
	return true

func _would_hit(car: Dictionary, point: Vector2, forward: Vector2) -> bool:
	if player != null and point.distance_squared_to(_player_xz()) < 256.0 and absf(player.position.y-DriverVehicle.ROOT_HEIGHT-_level(car)) < STOREY:
		var facing := Vector2(-player.global_basis.z.x,-player.global_basis.z.z).normalized()
		if _closing(car,point,forward,_player_xz(),facing,player.body_size(),0.34):
			return true
	for other in _nearby(car):
		if is_same(other,car) or point.distance_squared_to(other["position"]) > 196.0:
			continue
		if _closing(car,point,forward,other.position,_heading(other),_dimensions(other),maxf(0.06,float(car.get("tight",0.29)))):
			return true
	return false

func vehicles() -> Array:
	# Everything on wheels, in the form the pedestrians need.
	var result: Array = []
	for car in cars+yard.cars:
		var size: Vector3 = _dimensions(car)
		result.append({"at":car["position"],"forward":_heading(car)*(-1.0 if car.has("back_left") else 1.0),"half":Vector2(size.x,size.z)*0.5,"speed":car["speed"],"car":car})
	if player != null:
		var forward := Vector2(-player.global_basis.z.x,-player.global_basis.z.z).normalized()
		var size: Vector3 = player.body_size()
		result.append({"at":_player_xz(),"forward":forward*(1.0 if player.speed_mps >= 0.0 else -1.0),"half":Vector2(size.x,size.z)*0.5,"speed":absf(player.speed_mps)})
	return result

func _heading(car: Dictionary) -> Vector2:
	return Vector2.from_angle(float(car["yaw"])) if car.has("yaw") else (Vector2(car["edge"]["b"])-Vector2(car["edge"]["a"])).normalized()

func _physics_people(delta: float) -> void:
	var crowd := stream.crowd()
	if crowd != null:
		crowd.tick(delta,_player_xz(),vehicles())

func make_car(kind: String, edge: Dictionary, distance: float, lane: int) -> Dictionary:
	_serial += 1
	var side := lane_side(edge,lane)
	var car := {"uid":_serial,"edge":edge,"distance":distance,"position":_spot(edge,distance,side),"speed":0.0,"impact_pause":0.0,"kind":kind,"lane":lane,"side":side,
		"paint":_rng.randi_range(0,59),"temper":_rng.randf_range(0.85,1.12),"halt":_rng.randf_range(12.0,45.0),"yaw":(Vector2(edge["b"])-Vector2(edge["a"])).angle(),
		"steer":0.0,"target":0.0,"waits":0,"fare":_rng.randf() < 0.45,"legs":[{"edge":edge,"side":side,"goal":side}]}
	# Select once, independently of company paint. Stops and route rules stay city_bus.
	var key := kind
	if VARIANTS.has(kind):
		var choices: Array = VARIANTS[kind]
		key = choices[absi(hash(_serial))%choices.size()]
	car["model_key"] = key
	car["size"] = GEOMETRY[key] if GEOMETRY.has(key) else SIZES[kind]
	var axles: Vector2 = AXLES[key]
	car["wheelbase"] = axles.x+axles.y
	car["front_reach"] = axles.x
	car["rear_reach"] = axles.y
	_plan(car)
	return car

func _intact(car: Dictionary) -> bool:
	for leg: Dictionary in car["legs"]:
		if int(leg["edge"]["owners"]) < 1:
			return false
	return true

func _rejoin(car: Dictionary) -> bool:
	# Streaming replaced the road graph: keep the part of the route that is still loaded.
	var legs: Array = []
	var found: bool = false
	for leg: Dictionary in car["legs"]:
		var id: String = leg["edge"]["id"]
		if not edges.has(id):
			if found:
				break
			legs.clear()
			continue
		leg["edge"] = edges[id]
		found = found or id == car["edge"]["id"]
		legs.append(leg)
	if not found:
		return false
	car["edge"] = edges[car["edge"]["id"]]
	car["legs"] = legs
	_plan(car)
	return true

func _leads_on(id: String, depth: int = 0) -> bool:
	# False for lanes that end within a few segments, so nobody drives into a dead end by choice.
	if _open_ends.has(id):
		return _open_ends[id]
	if depth > 7:
		return true
	var edge: Dictionary = edges[id]
	var result: bool = false
	for next: String in outgoing.get(edge["end"],[]):
		if edges[next]["end"] != edge["start"] and _leads_on(next,depth+1):
			result = true
			break
	if depth == 0 or not result:
		_open_ends[id] = result
	return result

func _choose(car: Dictionary, edge: Dictionary) -> Dictionary:
	var long: bool = car["size"].z > 6.5
	var way := (Vector2(edge["b"])-Vector2(edge["a"])).normalized()
	var options: Array = []
	var total: float = 0.0
	var inside := junctions.at(edge["end"])
	var been: Dictionary = {}
	if inside != null:
		var legs: Array = car.get("legs",[])
		for i in range(maxi(0,legs.size()-24),legs.size()):
			been[legs[i]["edge"]["start"]] = true
	for id: String in outgoing.get(edge["end"],[]):
		var next: Dictionary = edges[id]
		if next["end"] == edge["start"] or not _turn_allowed(car,edge,next):
			continue
		if car.has("company") and not lines.near(int(car["company"]),next["b"]):
			continue
		var turn := absf(way.angle_to(Vector2(next["b"])-Vector2(next["a"])))
		var weight: float = 6.0 if turn < 0.5 else (2.0 if turn < 2.0 else (0.4 if turn < 2.6 else 0.02))
		# Prefer roads with space for the steering lock and the rear overhang.
		# Keep the last legal exit available on a narrow through road.
		var available_width := RoadNetwork.direction_width(float(next.width),bool(next.one_way),bool(next.get("bridge",false)))
		var tight := float(DRIVE[car.kind][1])*(1.0-cos(turn*0.5))
		if available_width < car["size"].x+0.25 or (turn > 1.2 and tight+car["size"].x > available_width+0.4):
			weight *= 0.035
		if long and turn > 1.9:
			weight *= 0.02
		if edge["busy"] and not next["busy"]:
			weight *= 0.35
		# Turn left from the left lanes and right from the right ones; nobody swings across a whole road.
		var row := lanes(edge)
		if row > 1 and turn > 0.6:
			var spot := float(clampi(int(car["lane"]),0,row-1))/(row-1)
			if (way.angle_to(Vector2(next["b"])-Vector2(next["a"])) < 0.0 and spot > 0.45) or (way.angle_to(Vector2(next["b"])-Vector2(next["a"])) > 0.0 and spot < 0.55):
				weight *= 0.03
		if not _leads_on(id):
			weight *= 0.0005
		if inside != null:
			# Straight out of a junction again: no laps round an island and no second pass over the same corner.
			if been.has(next["end"]):
				weight *= 0.0005
			elif not inside.nodes.has(next["end"]):
				weight *= 3.0
		total += weight
		options.append([next,weight])
	if options.is_empty():
		return {}
	var pick := _rng.randf()*total
	for option: Array in options:
		pick -= float(option[1])
		if pick <= 0.0:
			return option[0]
	return options[-1][0]

func _plan(car: Dictionary, further: float = 0.0) -> void:
	# Extend the route well past the bonnet, then lay the driving line over it.
	var legs: Array = car["legs"]
	var here: int = 0
	var ahead: float = -float(car["distance"])
	for i in legs.size():
		if legs[i]["edge"]["id"] == car["edge"]["id"]:
			here = i
			ahead = -float(car["distance"])
		ahead += float(legs[i]["edge"]["length"])
	car["dead_end"] = false
	while ahead < PLAN+16.0+further and legs.size() < 60:
		var next := _choose(car,legs[-1]["edge"])
		if next.is_empty():
			car["dead_end"] = true
			break
		var goal := lane_side(next,int(car["lane"]))
		legs.append({"edge":next,"side":goal,"goal":goal})
		ahead += float(next["length"])
	# What lies well behind no longer shapes the line.
	var behind: float = float(car["distance"])
	var keep := here
	while keep > 0 and behind < 16.0:
		keep -= 1
		behind += float(legs[keep]["edge"]["length"])
	if keep > 0:
		legs = legs.slice(keep)
		here -= keep
	car["legs"] = legs
	var line := LanePath.build(legs,DRIVE[car["kind"]][2],car["size"].x,float(car["rear_reach"])+car["size"].z*0.5)
	car["line"] = line
	car["leg"] = here
	var rear: Vector2 = car["position"]-_heading(car)*float(car["rear_reach"])
	var guess: float = (line.marks[here-1] if here > 0 else 0.0)+float(car["distance"])-1.0
	car["s"] = line.progress(rear,guess,14.0)

func _change_lane(car: Dictionary, lane: int, pulling_out: bool = false) -> void:
	# Drift over from a little way ahead; the rest of the route uses the new lane too.
	if lane != int(car["lane"]):
		# Lane 0 is the kerb lane, on the left.
		car["shift"] = -1 if lane < int(car["lane"]) else 1
		car["shift_until"] = _tick+150
	car["lane"] = lane
	var here := int(car["leg"])
	var legs: Array = car["legs"]
	for i in range(here,legs.size()):
		legs[i]["goal"] = lane_side(legs[i]["edge"],lane)
	if here > 0:
		legs = legs.slice(here)
	legs[0]["side"] = (Vector2(car["position"])-Vector2(car["edge"]["a"])).dot(LanePath.heading(legs[0]).orthogonal())
	legs[0]["hold"] = float(car["distance"])+2.0
	legs[0].erase("drift")
	if pulling_out:
		# Turn from the rear axle at walking pace. The steering limit still
		# comes from the wheelbase and minimum radius of this vehicle.
		legs[0]["hold"] = maxf(0.0,float(car["distance"])-float(car["rear_reach"]))
		legs[0]["drift"] = 0.65
		car["pull_from"] = car["position"]
	car["legs"] = legs
	_plan(car)

var _horn_down := false
var _toot: AudioStreamPlayer3D
var _quiet_until := 0.0

func _warn(car: Dictionary) -> void:
	if car.kind == "rickshaw" or _clock < float(car.get("quiet",0.0)) or _clock < _quiet_until:
		return
	if _player_xz().distance_squared_to(car.position) > 38.0*38.0:
		return
	car.quiet = _clock+9.0+int(car.uid)%6
	_quiet_until = _clock+2.5
	car.dip = _clock+0.32
	if player.audio == null or player.audio._muted or DisplayServer.get_name() == "headless":
		return
	var large: bool = car.kind in ["truck","city_bus","coach"]
	_toot.global_position = Vector3(car.position.x,player.global_position.y+0.7,car.position.y)
	_toot.stream = VehicleAudio.HORNS["horn_large" if large else "horn_small"]
	_toot.pitch_scale = (0.83 if large else 1.09)+float(int(car.uid)%4)*0.025
	_toot.volume_db = -9.0
	_toot.play()
	var fade := create_tween()
	fade.tween_interval(0.22)
	fade.tween_property(_toot,"volume_db",-55.0,0.1)
	fade.tween_callback(_toot.stop)


func _hear_horn() -> void:
	# The player is on the horn: drivers in front make room, each after his own moment of thinking.
	var here := _player_xz()
	var forward := Vector2(-player.global_basis.z.x,-player.global_basis.z.z).normalized()
	var reach := clampf(16.0+player.speed_mps*1.8,16.0,38.0)
	for car in cars:
		var offset: Vector2 = Vector2(car["position"])-here
		var ahead := offset.dot(forward)
		if ahead < 0.5 or ahead > reach or absf(offset.dot(forward.orthogonal())) > 3.4 or absf(_heading(car).dot(forward)) < 0.6:
			continue
		if not car.has("yield_at"):
			car["yield_at"] = _tick+18+int(car["uid"])*7%30
		# Keeps moving over for as long as the horn is heard, then a little longer.
		car["yield_until"] = _tick+260
	if (_tick%10 == 0 or not _horn_down) and stream.crowd() != null:
		stream.crowd().warn(here,forward)

func _beside(car: Dictionary) -> bool:
	# True once there is room for the player to pass on this vehicle's right.
	var way := _heading(car)
	var gap := (_player_xz()-Vector2(car["position"])).dot(way.orthogonal())
	return absf(gap) > (car["size"].x+player.body_size().x)*0.5+0.1

func _give_way(car: Dictionary) -> void:
	# One lane towards the kerb if it is free, else hug the edge of this lane.
	if _tick < int(car["yield_at"]):
		return
	if _tick > int(car["yield_until"]):
		car.erase("yield_at")
		car.erase("yield_until")
		if car.has("aside"):
			car.erase("aside")
			_change_lane(car,int(car["lane"]))
		return
	if car.has("call_ready") or car.has("back_left") or float(car["impact_pause"]) > 0.0:
		return
	if car.has("aside"):
		# A passing car may have cleared the kerb lane since the first toot.
		if car.get("retry_yield",false) and _tick >= int(car["retry_at"]):
			car["retry_at"] = _tick+24
			var left := int(car["lane"])-1
			if left >= 0 and left < lanes(car["edge"]) and _lane_free(car,left):
				_change_lane(car,left,float(car["speed"]) < 0.3)
				car.erase("retry_yield")
		return
	car.erase("retry_yield")
	car["aside"] = true
	# Whoever was dawdling at the kerb for a fare moves on.
	if not car.has("call_ready"):
		car.erase("call")
	if float(car["halt"]) < 0.0:
		car["halt"] = _rng.randf_range(18.0,50.0)
	var edge: Dictionary = car["edge"]
	var lane := clampi(int(car["lane"]),0,lanes(edge)-1)
	var oncoming: bool = _heading(car).dot(Vector2(-player.global_basis.z.x,-player.global_basis.z.z)) < 0.0
	if not oncoming and lane > 0 and _lane_free(car,lane-1):
		_change_lane(car,lane-1,float(car["speed"]) < 0.3)
		return
	if not oncoming and lane > 0:
		car["retry_yield"] = true
		car["retry_at"] = _tick+24
	_change_lane(car,lane)
	var here := int(car["leg"])
	var legs: Array = car["legs"]
	for i in range(here,legs.size()):
		var road: Dictionary = legs[i]["edge"]
		var usable: float = float(road["width"])*(1.0 if road["one_way"] else 0.5)
		var room := maxf(0.0,usable/lanes(road)*0.5-car["size"].x*0.5-0.12)
		# Towards the kerb; from the kerb lane right up to it.
		legs[i]["goal"] = lane_side(road,lane)+minf(room,1.1)
	_plan(car)

func _lane_free(car: Dictionary, lane: int) -> bool:
	var edge: Dictionary = car["edge"]
	var spot := _spot(edge,float(car["distance"]),lane_side(edge,lane))
	var way := _heading(car)
	for other in _nearby(car):
		if is_same(other,car):
			continue
		var offset: Vector2 = Vector2(other["position"])-spot
		var other_size := _dimensions(other)
		var reach: float = (car["size"].z+other_size.z)*0.5
		var along := offset.dot(way)
		var width: float = (car["size"].x+other_size.x)*0.5+0.35
		var closing := maxf(0.0,float(other["speed"])-float(car["speed"]))
		if other.has("shift_until") and int(other["shift_until"]) > _tick and is_same(other["edge"],edge) and int(other["lane"]) == lane and absf(along) < reach+7.0:
			return false
		if absf(offset.dot(way.orthogonal())) < width and along > -reach-maxf(7.0,closing*1.6) and along < reach+6.0:
			return false
	var gap := _player_xz()-spot
	return absf(gap.dot(way.orthogonal())) > 2.4 or absf(gap.dot(way)) > 11.0

func _look(car: Dictionary) -> float:
	# Safe speed from everything ahead on this vehicle's own line: bends, traffic, people, signals, bumps.
	var edge: Dictionary = car["edge"]
	var line: LanePath = car["line"]
	var kind: String = car["kind"]
	var drive: Array = DRIVE[kind]
	var size: Vector3 = car["size"]
	var speed: float = car["speed"]
	var braking: float = float(drive[5])*0.56
	var here: Vector2 = car["position"]
	var facing := _heading(car)
	var middle: float = float(car["s"])+float(car["rear_reach"])
	var target: float = float(edge["speed"])*float(car["temper"])*float(drive[3])
	if car.has("aside"):
		# Moved over: ease off and let the player by. Without room to pull over, get a move on instead.
		target *= 0.62 if _beside(car) else 1.15
	var grip := 2.0 if size.z > 6.0 else LATERAL_GRIP
	if absf(car.steer) > 0.01:
		target = minf(target,sqrt(grip/absf(car.steer)))
	for d: float in [0.0,2.5,5.0,8.0,12.0,17.0,23.0]:
		var curve := line.bend(middle+d)
		if curve > 0.02:
			target = minf(target,sqrt(grip/curve+2.0*braking*maxf(0.0,d-speed*0.32)))
	target = minf(target,sqrt(2.0*braking*maxf(0.0,line.length-middle-size.z*0.5-0.5)))
	# Bodies that could be on the line, as discs: place, radius, speed along my way, owner.
	var reach := clampf(4.0+speed*1.5+speed*speed/(2.0*braking),6.0,26.0)
	var discs: Array = []
	for other in _nearby(car):
		if is_same(other,car):
			continue
		var offset: Vector2 = Vector2(other["position"])-here
		if offset.length_squared() > (reach+12.0)*(reach+12.0) or offset.dot(facing) < -size.z*0.5:
			continue
		if int(car.get("pass_first",-1)) == int(other.get("uid",0)) and _tick < int(car.get("pass_until",0)):
			# The footprint guard still applies on every physics step.
			continue
		if int(car.get("ignore",-9)) == int(other.get("uid",0)) and _tick < int(car.get("ignore_until",0)):
			continue
		var its: Vector3 = _dimensions(other)
		var its_way := _heading(other)
		var pace := 0.0 if other.has("back_left") else maxf(0.0,its_way.dot(facing))*float(other["speed"])
		for a in _discs(its):
			discs.append([Vector2(other["position"])+its_way*a,its.x*0.5,pace,int(other.get("uid",0))])
	var body := player.body_size()
	var player_way := Vector2(-player.global_basis.z.x,-player.global_basis.z.z).normalized()
	if _player_xz().distance_to(here) < reach+12.0 and absf(player.position.y-_level(car)) < STOREY+0.5:
		for a in _discs(body):
			discs.append([_player_xz()+player_way*a,body.x*0.5,maxf(0.0,player_way.dot(facing)*player.speed_mps),-1])
	var crowd := stream.crowd()
	if crowd != null and (not edge["bridge"] or absf(stream.surface_near(here)-_level(car)) < STOREY):
		for person: Vector2 in crowd.in_road:
			# After a long polite wait drivers inch past somebody standing about in the road.
			if person.distance_to(here) < reach+6.0:
				discs.append([person,0.55,0.0,-2])
	car["waits"] = 0
	if not discs.is_empty():
		var d: float = 0.0
		var nose := middle+size.z*0.5
		var found: bool = false
		while d <= reach and not found:
			var spot := line.at(nose+d)
			for disc: Array in discs:
				var clearance := size.x*0.5+float(disc[1])+0.22
				if spot.distance_squared_to(disc[0]) < clearance*clearance:
					var gap := maxf(0.0,d-1.3-speed*0.32)
					var pace: float = disc[2]
					target = minf(target,sqrt(pace*pace+2.0*braking*gap) if gap > 0.0 else pace*0.7)
					if speed-pace > 3.0 and d < (speed-pace)*0.95 and int(disc[3]) != -2:
						_warn(car)
					car["waits"] = disc[3]
					car["held"] = pace
					car["held_gap"] = d
					found = true
					break
			d += 1.1
	for along: float in edge["bumps"]:
		var ahead := along-float(car["distance"])
		if ahead > -1.0 and ahead < 11.0:
			target = minf(target,2.6+maxf(0.0,ahead-2.0)*0.45)
	if car.has("call") and int(car["lane"]) == 0:
		# Somebody at the kerb wants a ride: pull up beside them.
		var gap := (Vector2(car["call"])-here).dot(facing)
		target = minf(target,sqrt(2.0*braking*maxf(0.0,gap-0.2)))
		if gap < 2.4 and speed < 0.25:
			target = 0.0
			car["call_ready"] = true
	if _tick < int(car.get("inch_until",0)) and int(car.get("waits",0)) != -2:
		target = minf(target,0.9)
	return minf(target,_junction_speed(car,middle+size.z*0.5,speed,braking))

func _held_by_signal(car: Dictionary) -> bool:
	# In a queue before a red light: nobody pulls out to get past the others.
	var ahead: float = -float(car["distance"])
	for i in range(int(car["leg"]),car["legs"].size()):
		var edge: Dictionary = car["legs"][i]["edge"]
		ahead += float(edge["length"])
		if ahead > 45.0:
			return false
		var junction := junctions.at(edge["end"])
		if junction != null and not junction.nodes.has(edge["start"]):
			return junctions.light(junction,edge["id"]) != Junctions.GREEN
	return false

func _junction_speed(car: Dictionary, nose: float, speed: float, braking: float) -> float:
	# Stop at the line of the next junction until there is a place in it.
	var legs: Array = car["legs"]
	var line: LanePath = car["line"]
	var stopping := speed*speed/(2.0*braking)+speed*0.4+1.5
	car.erase("at_line")
	for i in range(int(car["leg"]),mini(legs.size(),line.marks.size())):
		if line.marks[i]-nose > stopping+16.0:
			break
		var edge: Dictionary = legs[i]["edge"]
		var junction := junctions.at(edge["end"])
		if junction == null or junction.nodes.has(edge["start"]):
			continue
		var gap: float = line.marks[i]-junctions.setback(edge)-nose
		if gap > stopping+2.0:
			break
		if gap < -1.0:
			# Already past the line, however it came about.
			continue
		if junctions.ask(car,i,gap,stopping-1.5):
			continue
		if gap < 3.0:
			car["at_line"] = true
			if int(car["waits"]) == 0:
				car["waits"] = int(car.get("line_blocker",0))
		return sqrt(2.0*braking*maxf(0.0,gap-0.15))
	return INF

func _indicate(car: Dictionary) -> void:
	# -1 left, 1 right, 0 off. Set while turning off, changing lanes or pulling in, and held a moment afterwards.
	if car["kind"] == "rickshaw":
		return
	var wish: int = 0
	var leg := int(car["leg"])
	var legs: Array = car["legs"]
	if car.has("call") or (car["kind"] == "city_bus" and int(car.lane) == 0 and float(car["halt"]) < 1.5):
		wish = -1
	elif leg+1 < legs.size() and float(legs[leg]["edge"]["length"])-float(car["distance"]) < 22.0:
		var bend := LanePath.heading(legs[leg]).angle_to(LanePath.heading(legs[leg+1]))
		wish = 0 if absf(bend) < 0.45 else (1 if bend > 0.0 else -1)
	if wish == 0 and car.has("shift") and _tick < int(car["shift_until"]):
		wish = int(car["shift"])
	if wish != 0:
		car["blink"] = wish
		car["blink_until"] = _tick+50
	elif _tick > int(car.get("blink_until",0)):
		car["blink"] = 0

func _coast(car: Dictionary, delta: float) -> void:
	# Between decisions a far vehicle carries on along the arc it is already steering.
	var speed: float = car["speed"]
	if speed < 0.01:
		return
	var rear_reach: float = car["rear_reach"]
	var yaw: float = car["yaw"]
	var turned := yaw+speed*float(car["steer"])*delta
	var proposed := Vector2(car["position"])+Vector2.from_angle((yaw+turned)*0.5)*speed*delta+(Vector2.from_angle(turned)-Vector2.from_angle(yaw))*rear_reach
	if _mounts_kerb(car,proposed,Vector2.from_angle(turned)) or _would_hit(car,proposed,Vector2.from_angle(turned)):
		car["speed"] = 0.0
		car["contact"] = true
		return
	car["position"] = proposed
	car["yaw"] = wrapf(turned,-PI,PI)
	car["rolled"] = float(car.get("rolled",0.0))+speed*delta

# A short, straight reverse to unwind a blocked turn. Check the whole rear
# corridor before engaging, then check again as people and vehicles move.
func _rear_clear(car: Dictionary, metres: float) -> bool:
	var size: Vector3 = car["size"]
	var way := _heading(car)
	var at: Vector2 = car["position"]
	if float(car["distance"]) < metres+0.4 or way.dot(LanePath.heading(car["legs"][int(car["leg"])])) < 0.85:
		return false
	var tail := at-way*(size.z*0.5+metres)
	if not stream.is_open(tail,size.x*0.5+0.2) or _off_road(car,at-way*metres) or _mounts_kerb(car,at-way*metres,way):
		return false
	var gap := _player_xz()-at
	var radius := player.body_size().length()*0.5
	if gap.dot(way) < 0.0 and absf(gap.dot(way.orthogonal())) < size.x*0.5+radius and -gap.dot(way) < size.z*0.5+metres+radius+1.0+absf(player.speed_mps):
		return false
	var crowd := stream.crowd()
	if crowd != null:
		for walker in crowd.walkers:
			if walker.live and Geometry2D.get_closest_point_to_segment(walker.at,at,tail).distance_to(walker.at) < size.x*0.5+0.85:
				return false
	for other in _nearby(car):
		if is_same(other,car):
			continue
		var offset: Vector2 = other["position"]-at
		if offset.dot(way) >= 0.0:
			continue
		var body: Vector3 = _dimensions(other)
		var direction := _heading(other)
		# Project the actual oriented rectangle; a bus in a parallel
		# adjacent lane is not a six-metre-wide obstacle.
		var side_extent := (body.x*absf(direction.dot(way))+body.z*absf(direction.cross(way)))*0.5
		var end_extent := (body.z*absf(direction.dot(way))+body.x*absf(direction.cross(way)))*0.5
		if absf(offset.dot(way.orthogonal())) < size.x*0.5+side_extent+0.2 and -offset.dot(way) < size.z*0.5+end_extent+metres+0.35+float(other["speed"])*0.5:
			return false
	return not _would_hit(car,at-way*metres,way)

# Change the next leg only before the turn, never while in the bend.
func _divert(car: Dictionary) -> bool:
	var leg := int(car.leg)
	var edge: Dictionary = car.edge
	var room := float(edge.length)-float(car.distance)
	if leg+1 >= car.legs.size() or room < float(car["size"].z)*0.5+2.5 or room > 19.0:
		return false
	for id in outgoing.get(edge.end,[]):
		var next: Dictionary = edges[id]
		if next.end == edge.start or id == car.legs[leg+1].edge.id or not _leads_on(id):
			continue
		var way := (Vector2(next.b)-Vector2(next.a)).normalized()
		if absf(way.angle_to(_heading(car))) > 1.75 or not _turn_allowed(car,edge,next):
			continue
		var side := lane_side(next,int(car.lane))
		var exit_at := _spot(next,minf(next.length,car["size"].z*0.5+2.0),side)
		if _would_hit(car,exit_at,way):
			continue
		car.legs.resize(leg+1)
		car.legs.append({"edge":next,"side":side,"goal":side})
		car.ended = false
		_plan(car)
		_indicate(car)
		car.retry_move = _tick+300
		car.blocked_time = 0.0
		return true
	return false

func _recover(car: Dictionary, elapsed: float) -> void:
	if float(car.get("locked",0.0)) > 3.0:
		car.erase("wait_until")
	if _tick < int(car.get("pass_until",0)) or _tick < int(car.get("wait_until",0)):
		return
	var stopped := float(car["speed"]) < 0.15 and (int(car["waits"]) != 0 or car.has("contact"))
	# Waiting one's turn at the line is not being stuck.
	if not stopped or (car.has("at_line") and (int(car["waits"]) == 0 or _held_by_signal(car))) or car.has("call") or float(car["impact_pause"]) > 0.0 or float(car["halt"]) < 0.0 or int(car["waits"]) == -2:
		car["blocked_time"] = 0.0
		if float(car["speed"]) > 0.3:
			car.erase("contact")
		return
	car["blocked_time"] = float(car.get("blocked_time",0.0))+elapsed
	if float(car["blocked_time"]) < (0.55 if car.has("aside") else 1.0)+int(car["uid"])%5*0.13 or _tick < int(car.get("retry_move",0)):
		return
	car["retry_move"] = _tick+30
	var at: Vector2 = car["position"]
	var way := _heading(car)
	var size: Vector3 = car["size"]
	if _held_by_signal(car):
		return
	if float(car.blocked_time) > 4.0 and not car.has("aside") and _divert(car):
		return
	var blocker: Dictionary = {}
	var nearest := INF
	for other in _nearby(car):
		if is_same(other,car):
			continue
		var gap: Vector2 = other["position"]-at
		var ahead := gap.dot(way)
		var body: Vector3 = _dimensions(other)
		var crossing := absf(_heading(other).dot(way)) < 0.75
		var width := body.z if crossing else body.x
		if ahead < 0.0 or absf(gap.dot(way.orthogonal())) > (size.x+width)*0.5+0.4:
			continue
		var clearance := ahead-(size.z+(body.x if crossing else body.z))*0.5
		if clearance < nearest:
			nearest = clearance
			blocker = other
	# A stopped player can block a lane too. Use the selected vehicle's
	# real dimensions, including the rented bus or dump truck.
	var offset := _player_xz()-at
	var forward := Vector2(-player.global_basis.z.x,-player.global_basis.z.z).normalized()
	var player_size := player.body_size()
	var across := absf(way.dot(forward)) < 0.75
	var side := player_size.z if across else player_size.x
	var front := offset.dot(way)-(size.z+(player_size.x if across else player_size.z))*0.5
	if offset.dot(way) > 0.0 and front < nearest and absf(offset.dot(way.orthogonal())) < (size.x+side)*0.5+0.4:
		nearest = front
		blocker = {"yaw":forward.angle(),"speed":absf(player.speed_mps)}
	if blocker.is_empty():
		if car.has("contact") and not car.has("backed") and car.kind not in ["rickshaw","motorbike"] and _rear_clear(car,1.2):
			car.back_left = 1.2
			car.backed = at
			car.escape = -1
			car.steer = 0.0
		return
	if nearest > 5.0 or float(blocker["speed"]) > 0.45:
		return
	var alignment := way.dot(_heading(blocker))
	if nearest < 3.5 and (alignment < 0.75 or int(car.waits) == -1 or float(car.blocked_time) > 4.0):
		_warn(car)
	var edge: Dictionary = car["edge"]
	var lane := int(car["lane"])
	var escape := -1
	if car.has("aside") and int(car.get("shift_until",0)) >= _tick and _lane_free(car,lane):
		escape = lane
	elif float(edge["length"])-float(car["distance"]) > maxf(12.0,size.z*2.0) and not car.has("aside"):
		for next: int in [lane+1,lane-1]:
			if next >= 0 and next < lanes(edge) and _lane_free(car,next):
				escape = next
				break
	# Leave a normal queue alone. At a crossing only one driver backs out.
	if alignment > 0.75 and escape < 0:
		# Pass the request back through a stationary queue. Only a driver
		# with a clear rear corridor can create the missing manoeuvring space.
		if blocker.has("legs") and float(blocker.get("blocked_time",0.0)) > 3.0 and not car.has("backed") and nearest < 1.5 and car.kind not in ["rickshaw","motorbike"] and _rear_clear(car,1.4):
			car.back_left = 1.4
			car.backed = at
			car.escape = -1
			car.steer = 0.0
			car.yield_to = blocker.uid
			car.wait_until = _tick+360
		return
	if blocker.has("back_left") or (alignment <= 0.75 and blocker.has("backed") and _tick < int(blocker.get("retry_move",0))):
		return
	if alignment <= 0.75 and int(car["uid"]) < int(blocker.get("uid",0)) and blocker.has("legs") and blocker["kind"] not in ["motorbike","rickshaw"] and not blocker.has("backed") and float(car.blocked_time) < 4.0 and _rear_clear(blocker,1.6):
		return
	if escape >= 0 and nearest >= 3.0:
		_change_lane(car,escape,true)
		car["retry_move"] = _tick+300
		return
	if nearest > 3.0 or car["kind"] in ["motorbike","rickshaw"] or car.has("backed"):
		return
	var room := 1.6 if alignment < 0.75 else 2.2
	if _rear_clear(car,room):
		if alignment <= 0.75 and blocker.has("uid"):
			# The yielding driver stays back until the other nose clears.
			car.yield_to = blocker.uid
			car.wait_until = _tick+410
			blocker.pass_first = car.uid
			blocker.pass_until = _tick+410
		car["back_left"] = room
		car["backed"] = at
		car["escape"] = escape
		car["steer"] = 0.0

func _back_up(car: Dictionary, delta: float) -> void:
	var left: float = car["back_left"]
	var way := _heading(car)
	var speed := move_toward(float(car["speed"]),minf(1.8,sqrt(3.2*left)),delta*2.0)
	var distance := minf(left,speed*delta)
	if left < 0.01 or float(car["impact_pause"]) > 0.0 or not _rear_clear(car,left) or _mounts_kerb(car,Vector2(car.position)-way*distance,way) or _would_hit(car,Vector2(car.position)-way*distance,way):
		car.erase("back_left")
		car["speed"] = 0.0
		car["target"] = 0.0
		car["retry_move"] = _tick+180
		var lane := int(car["escape"])
		if lane >= 0 and _lane_free(car,lane):
			_change_lane(car,lane,true)
		return
	car["speed"] = speed
	car["position"] = Vector2(car["position"])-way*distance
	car["rolled"] = float(car.get("rolled",0.0))-distance
	car["back_left"] = left-distance
	car["s"] = maxf(0.0,float(car["s"])-distance)
	var road := LanePath.heading(car["legs"][int(car["leg"])])
	var offset: Vector2 = car["position"]-car["edge"]["a"]
	car["distance"] = offset.dot(road)
	car["side"] = offset.dot(road.orthogonal())

func _advance(car: Dictionary, step_time: float, delta: float = step_time) -> bool:
	# step_time is this tick's movement; delta is the time since the driver last decided anything.
	var kind: String = car["kind"]
	var drive: Array = DRIVE[kind]
	var wheelbase: float = car["wheelbase"]
	var line: LanePath = car["line"]
	var here: Vector2 = car["position"]
	if car.has("back_left"):
		_back_up(car,step_time)
		return true
	if car.has("backed") and here.distance_to(car["backed"]) > 6.0:
		car.erase("backed")
	car["unseen"] = float(car.get("unseen",0.0))+delta
	if (_tick+int(car["uid"]))%4 == 0 if delta <= step_time else float(car["unseen"]) > 0.08:
		car["target"] = _look(car)
		_indicate(car)
		if car.has("yield_at"):
			_give_way(car)
		_recover(car,float(car["unseen"]))
		_unlock(car,float(car["unseen"]))
		if int(car["waits"]) == -2 and float(car["speed"]) < 0.3:
			car["polite"] = float(car.get("polite",0.0))+float(car["unseen"])
			if float(car["polite"]) > 2.0 and stream.crowd() != null:
				stream.crowd().warn(here,_heading(car))
			if float(car["polite"]) > 6.0:
				car["polite"] = 0.0
				car["inch_until"] = _tick+240
		elif int(car["waits"]) != -2:
			car["polite"] = maxf(0.0,float(car.get("polite",0.0))-float(car["unseen"]))
		if car.has("gone"):
			return false
		if car.has("back_left"):
			car["unseen"] = 0.0
			return true
		if not car.has("aside"):
			_consider_overtaking(car,float(car["unseen"]))
		car["unseen"] = 0.0
		line = car["line"]
	var target: float = car["target"]
	if _tick < int(car.get("wait_until",0)):
		var occupied := false
		for crossing in _nearby(car):
			if int(crossing.get("uid",0)) == int(car.yield_to) and here.distance_to(crossing.position) < 3.0+float(crossing["size"].z)*0.5+float(car["size"].z)*0.5:
				occupied = true
				break
		if occupied:
			target = 0.0
		else:
			car.erase("wait_until")
	if car.has("pull_from"):
		if here.distance_to(car["pull_from"]) < 7.0:
			target = minf(target,2.0)
		else:
			car.erase("pull_from")
	if car.has("call"):
		car["call_left"] = float(car["call_left"])-delta
		if float(car["call_left"]) < 0.0:
			car.erase("call")
			car.erase("call_ready")
	car["impact_pause"] = maxf(0.0,float(car["impact_pause"])-delta)
	if float(car["impact_pause"]) > 0.0:
		target = 0.0
	# Local buses pull up wherever somebody waves.
	if kind == "city_bus" and int(car["lane"]) == 0:
		car["halt"] = float(car["halt"])-delta
		if float(car["halt"]) < 0.0 and float(car["halt"]) > -0.2 and _near_junction(car):
			# Never set down inside a junction or across its mouth.
			car["halt"] = 2.5
		if float(car["halt"]) < 0.0:
			target = 0.0
			if float(car["halt"]) < -5.5:
				car["halt"] = _rng.randf_range(18.0,50.0)
	var speed: float = car["speed"]
	# Brakes bite harder than the engine pulls, and hardest when something is close.
	speed = move_toward(speed,target,(float(drive[4]) if target > speed else (float(drive[5]) if target > 0.3 else float(drive[5])*1.5))*delta)
	# Steer the front wheels at a point ahead on the line; the body follows its rear axle.
	var yaw: float = car["yaw"]
	var forward := Vector2.from_angle(yaw)
	var rear_reach: float = car["rear_reach"]
	var rear := here-forward*rear_reach
	var s := line.progress(rear,float(car["s"]))
	# Shorten the sight line on a tight bend instead of cutting the apex.
	var tightness := clampf(line.bend(s+wheelbase)*wheelbase,0.0,1.0)
	var ahead := wheelbase*0.75+0.9+speed*(0.28-0.12*tightness)
	var aim := line.at(s+ahead)-rear
	var angle := forward.angle_to(aim)
	var curve := clampf(2.0*sin(angle)/maxf(1.0,aim.length()),-1.0/float(drive[1]),1.0/float(drive[1]))
	if absf(angle) > PI*0.5:
		curve = signf(angle)/float(drive[1])
	if _tick < int(car.get("clear_until",0)):
		# The footpath is in the way of the line itself; see _keep_off_footpath.
		curve = car["clear_curve"]
		speed = minf(speed,maxf(2.4,speed-float(drive[5])*delta))
	elif stream != null and (_tick+int(car["uid"]))%3 == 0 and (absf(curve) > 0.025 or absf(float(car["steer"])) > 0.025) and here.distance_squared_to(_player_xz()) < DISTANT*DISTANT:
		curve = _keep_off_footpath(car,rear,yaw,curve,1.0/float(drive[1]))
	# Rate-limit the steering angle at the wheels. Long vehicles turn in more slowly.
	var wheel := atan(float(car["steer"])*wheelbase)
	var lock_rate := lerpf(1.45,0.95,clampf((wheelbase-2.0)/3.0,0.0,1.0))
	wheel = move_toward(wheel,atan(curve*wheelbase),delta*lock_rate)
	car["steer"] = tan(wheel)/wheelbase
	var turned := yaw+speed*float(car["steer"])*step_time
	var step := rear+Vector2.from_angle((yaw+turned)*0.5)*speed*step_time+Vector2.from_angle(turned)*rear_reach
	var clash: bool = speed > 0.0 and (_mounts_kerb(car,step,Vector2.from_angle(turned)) or _would_hit(car,step,Vector2.from_angle(turned)))
	if clash:
		# Slide past instead of stopping dead: straighten up, or edge away, at walking pace.
		var slow := minf(speed,1.6)
		var lock := 1.0/float(drive[1])
		for other: float in [float(car["steer"])*0.4,0.0,-signf(float(car["steer"]))*lock*0.35,-signf(float(car["steer"]))*lock*0.8]:
			var bent := yaw+slow*other*step_time
			var place := rear+Vector2.from_angle((yaw+bent)*0.5)*slow*step_time+Vector2.from_angle(bent)*rear_reach
			if _off_road(car,place) or _mounts_kerb(car,place,Vector2.from_angle(bent)) or _would_hit(car,place,Vector2.from_angle(bent)):
				continue
			car["steer"] = other
			speed = slow
			turned = bent
			step = place
			clash = false
			break
	if clash:
		car["speed"] = 0.0
		car["contact"] = true
		if speed > 1.5:
			_warn(car)
		return true
	car["speed"] = speed
	car["position"] = step
	car["yaw"] = wrapf(turned,-PI,PI)
	car["s"] = s
	car["rolled"] = float(car.get("rolled",0.0))+speed*step_time
	# Which mapped segment is under the vehicle now?
	var middle := s+rear_reach
	var leg := int(car["leg"])
	while leg+1 < line.marks.size() and middle > line.marks[leg]:
		leg += 1
	if leg != int(car["leg"]):
		car["leg"] = leg
		car["edge"] = car["legs"][leg]["edge"]
		_indicate(car)
	var edge: Dictionary = car["edge"]
	var way := (Vector2(edge["b"])-Vector2(edge["a"])).normalized()
	car["distance"] = clampf((step-Vector2(edge["a"])).dot(way),0.0,float(edge["length"]))
	car["side"] = (step-Vector2(edge["a"])).dot(way.orthogonal())
	if line.length-middle < PLAN*0.55:
		if car.get("ended",false):
			if line.length-middle < 4.0 and step.distance_to(_player_xz()) > 60.0:
				return false
		else:
			_plan(car)
			car["ended"] = bool(car["dead_end"]) and (car["line"] as LanePath).length-float(car["s"]) < PLAN*0.55
	yard.consider(car)
	return step.distance_to(_player_xz()) < DESPAWN_DISTANCE

func _near_junction(car: Dictionary) -> bool:
	var edge: Dictionary = car["edge"]
	var half: float = car["size"].z*0.5
	if junctions.inside(car) != null or (junctions.at(edge["start"]) != null and float(car["distance"]) < 14.0+half):
		return true
	var line: LanePath = car["line"]
	for i in range(int(car["leg"]),mini(car["legs"].size(),line.marks.size())):
		var end: Dictionary = car["legs"][i]["edge"]
		var gap: float = line.marks[i]-float(car["s"])-float(car["rear_reach"])-half
		if gap > 24.0:
			return false
		if junctions.at(end["end"]) != null:
			return true
	return false

func _deadlocked(car: Dictionary) -> bool:
	# Everybody here waits for the next one and the chain comes back to this vehicle.
	var next := int(car["waits"])
	for step in 9:
		if next <= 0:
			return false
		if next == int(car["uid"]):
			return true
		var found: bool = false
		for other in _nearby(car):
			if int(other.get("uid",0)) == next:
				if float(other["speed"]) > 0.3:
					return false
				next = int(other.get("waits",0))
				found = true
				break
		if not found:
			return false
	return false

func _unlock(car: Dictionary, elapsed: float) -> void:
	# What no driver could solve by waiting: first squeeze past with hardly any gap, then, where the
	# player is not looking, leave the scene and make room for somebody else.
	if float(car["speed"]) > 0.4 or car.has("call") or float(car["impact_pause"]) > 0.0 or int(car["waits"]) == -2 or float(car["halt"]) < 0.0:
		car["locked"] = maxf(0.0,float(car.get("locked",0.0))-elapsed*0.5)
	elif car.has("contact") or bool(car.get("ended",false)) and (car["line"] as LanePath).length-float(car["s"]) < 14.0 or _deadlocked(car):
		car["locked"] = float(car.get("locked",0.0))+elapsed
	var time: float = car.get("locked",0.0)
	car["tight"] = 0.29 if time < 3.0 else 0.06
	if time > 3.0 and int(car["waits"]) > 0 and _tick >= int(car.get("ignore_until",0)):
		car["ignore"] = car["waits"]
		car["ignore_until"] = _tick+200
	if time > 9.0 and not _seen_by_player(car):
		car["gone"] = true

func _seen_by_player(car: Dictionary) -> bool:
	var at: Vector2 = car["position"]
	var away := at.distance_to(_player_xz())
	if away < 22.0:
		return true
	if away > 110.0:
		return false
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	return camera != null and camera.is_position_in_frustum(Vector3(at.x,player.position.y+1.0,at.y))

func _on_footpath(car: Dictionary, place: Vector2, forward: Vector2, kerbs: Array) -> float:
	# How far any corner of the body reaches over a kerb.
	if kerbs.is_empty() or car["edge"]["bridge"]:
		return 0.0
	var ahead: Vector2 = forward*(car["size"].z*0.5)
	var beside: Vector2 = forward.orthogonal()*(visible_width(car)*0.5)
	var worst: float = 0.0
	for corner: Vector2 in [place+ahead+beside,place+ahead-beside,place-ahead+beside,place-ahead-beside,place+beside,place-beside]:
		worst = maxf(worst,float(WorldStream.over_kerb(corner,kerbs)[0]))
	return worst

func _mounts_kerb(car: Dictionary, place: Vector2, forward: Vector2) -> bool:
	if stream == null or car["edge"]["bridge"] or car.has("call_ready"):
		return false
	var here: Vector2 = car.position
	var kerbs := stream.kerbs_at(place)
	if float(car["size"].z) > 6.5:
		kerbs = kerbs.duplicate()
		for sample: Vector2 in [here+_heading(car)*float(car["size"].z)*0.5,here-_heading(car)*float(car["size"].z)*0.5,place+forward*float(car["size"].z)*0.5,place-forward*float(car["size"].z)*0.5]:
			for k: Array in stream.kerbs_at(sample):
				if not kerbs.has(k):
					kerbs.append(k)
	var before := _on_footpath(car,here,_heading(car),kerbs)
	var after := _on_footpath(car,place,forward,kerbs)
	return after > 0.08 and after > before+0.002

func _keep_off_footpath(car: Dictionary, rear: Vector2, yaw: float, curve: float, lock: float) -> float:
	# Look a few metres along the arc being steered. If a corner of the body would mount the footpath,
	# take the closest arc that clears it, as a driver watching the mirrors does.
	var kerbs := stream.kerbs_at(car["position"])
	if car["size"].z > 6.5:
		kerbs = kerbs.duplicate()
		for kerb: Array in stream.kerbs_at(Vector2(car["position"])+_heading(car)*car["size"].z*0.6):
			if not kerbs.has(kerb):
				kerbs.append(kerb)
	if kerbs.is_empty():
		return curve
	if _arc_over_kerb(car,rear,yaw,curve,kerbs) < 0.06:
		return curve
	var best := curve
	var cost := INF
	for i in 11:
		var other := lerpf(-lock,lock,i/10.0)
		var value := _arc_over_kerb(car,rear,yaw,other,kerbs)*6.0+absf(other-curve)/lock
		if value < cost:
			cost = value
			best = other
	car["clear_curve"] = best
	car["clear_until"] = _tick+4
	return best

func _arc_over_kerb(car: Dictionary, rear: Vector2, yaw: float, curve: float, kerbs: Array) -> float:
	var worst: float = 0.0
	for far: float in [0.6,1.8,3.4]:
		var turned := yaw+curve*far
		var forward := Vector2.from_angle(turned)
		var place := rear+Vector2.from_angle((yaw+turned)*0.5)*far+forward*float(car["rear_reach"])
		# What happens first matters most.
		worst = maxf(worst,_on_footpath(car,place,forward,kerbs)*(1.0 if far < 2.0 else 0.7))
	return worst

func _off_road(car: Dictionary, place: Vector2) -> bool:
	# Leaves the carriageway by more than a hand's breadth further than it already has.
	var edge: Dictionary = car["edge"]
	var way := (Vector2(edge["b"])-Vector2(edge["a"])).normalized()
	var side := absf((place-Vector2(edge["a"])).dot(way.orthogonal()))
	return side > float(edge["width"])*0.5-car["size"].x*0.5-0.03 and side > absf(float(car["side"]))

func _consider_overtaking(car: Dictionary, delta: float) -> void:
	# Behind something slow, use the other lane when there is one and it is clear.
	var edge: Dictionary = car["edge"]
	var count := lanes(edge)
	if car.has("call"):
		# Move over to the kerb lane first, then stop.
		if int(car["lane"]) > 0 and _lane_free(car,0):
			_change_lane(car,0)
		return
	var cruising: float = float(edge["speed"])*float(DRIVE[car["kind"]][3])
	var held: float = car.get("held",0.0)
	var blocked: bool = int(car["waits"]) != 0 and held < cruising*0.6
	# Something standing in the lane is passed too, as long as there is still room to steer round it.
	var slow: bool = blocked and (held > 0.4 or float(car.get("held_gap",0.0)) > 5.0)
	car["bored"] = float(car.get("bored",0.0))+delta*(3.0 if held <= 0.4 else 1.0) if slow else maxf(0.0,float(car.get("bored",0.0))-delta*0.5)
	if float(car["bored"]) < 1.2 or count < 2 or car["kind"] == "city_bus" or (car["kind"] == "rickshaw" and held > 0.4) or float(car["speed"]) < 0.5:
		return
	if car.has("at_line"):
		return
	if float(edge["length"])-float(car["distance"]) < 8.0 and int(car["leg"])+1 < car["legs"].size():
		var next: Dictionary = car["legs"][int(car["leg"])+1]
		if absf(LanePath.heading(car["legs"][int(car["leg"])]).angle_to(LanePath.heading(next))) > LanePath.CORNER:
			return
	var lane := clampi(int(car["lane"]),0,count-1)
	for other: int in [lane+1,lane-1]:
		if other >= 0 and other < count and _lane_free(car,other):
			_change_lane(car,other)
			car["bored"] = 0.0
			return

func _physics_process(delta: float) -> void:
	if player == null or stream == null:
		return
	_tick += 1
	_clock += delta
	_all = cars+yard.cars
	_grid_age += delta
	if _tick%6 == 0:
		_alive.clear()
		for car in cars:
			_alive[int(car["uid"])] = true
		junctions.tick(delta*6.0,_alive)
	if _stale_grid():
		_index_traffic()
	if _toot.playing and player.audio._muted:
		_toot.stop()
	var sounding := player.honking()
	if sounding:
		_hear_horn()
	_horn_down = sounding
	var retained: Array[Dictionary] = []
	var here := _player_xz()
	for car in cars:
		var away := here.distance_squared_to(car["position"])
		if away > CLOSE*CLOSE and not car.has("back_left"):
			var every := FAR_TICKS if away < DISTANT*DISTANT else DISTANT_TICKS
			if (_tick+int(car["uid"]))%every != 0:
				_coast(car,delta)
				retained.append(car)
				continue
			if _advance(car,delta,delta*every) and not car.has("parked"):
				retained.append(car)
		elif _advance(car,delta) and not car.has("parked"):
			retained.append(car)
	cars = retained
	yard.tick(delta)
	_physics_people(delta)
	_respawn += delta
	if _respawn >= 1.0:
		_respawn = 0.0
		_refill()
	_render()

func _on_impact(severity: float, collider: Object) -> void:
	if severity<2.5 or not is_instance_valid(collider) or not collider.has_meta("traffic_slot"):
		return
	var car: Variant = _worn[int(collider.get_meta("traffic_slot"))]
	if car is Dictionary:
		if float(car["impact_pause"]) > 0.0:
			return
		car["impact_pause"] = 1.2
		car["contact"] = true
		car["speed"] = 0.0

func _seat_cars() -> void:
	# Slots of vehicles that have left are freed, newcomers take the first empty one.
	_round += 1
	for car in cars:
		if car.has("slot") and is_same(_worn[car["slot"]],car):
			_seen[car["slot"]] = _round
	var free: int = 0
	for slot in MAX_CARS:
		if _seen[slot] != _round and _worn[slot] != null:
			_worn[slot] = null
			_visuals[slot].hide()
			_touch(slot,false)
	for car in cars:
		if car.has("slot") and is_same(_worn[car["slot"]],car):
			continue
		while _worn[free] != null:
			free += 1
		car["slot"] = free
		car.erase("front")
		_worn[free] = car
		_worn_fare[free] = -1
		_visuals[free].show()

func _touch(slot: int, on: bool) -> void:
	if _solid[slot] != int(on):
		_solid[slot] = int(on)
		(_colliders[slot].get_child(0) as CollisionShape3D).set_deferred("disabled",not on)

func _suspension(car: Dictionary, height: float, pitch: float) -> Transform3D:
	var dt := clampf(_clock-float(car.get("ride_at",_clock)),0.0,0.04)
	var speed := float(car.speed)*(-1.0 if car.has("back_left") else 1.0)
	var accel := clampf((speed-float(car.get("last_speed",speed)))/maxf(dt,0.001),-6.0,4.0)
	var roll := clampf(speed*speed*float(car.steer)*0.009,-0.043,0.043)
	var travel := float(car.get("rolled",0.0))
	# Road texture follows distance, so a parked vehicle settles without vibration.
	var ripple := (sin(travel*1.73)+0.4*sin(travel*3.9))*minf(0.009,absf(speed)*0.0015)
	var target := Vector3(height+ripple,pitch+accel*0.003,roll)
	var rest := Vector3(height,pitch,0.0)
	var pos: Vector3 = car.get("ride",rest)
	var rate: Vector3 = car.get("ride_rate",Vector3.ZERO)
	if _clock-float(car.get("ride_at",_clock)) > 0.1 or absf(pos.x-height) > 0.4:
		pos = rest
		rate = Vector3.ZERO
	var spring := 11.5 if car["size"].z > 6.0 else 15.0
	rate += ((target-pos)*spring*spring-rate*spring*1.12)*dt
	pos += rate*dt
	car.ride = pos
	car.ride_rate = rate
	car.ride_at = _clock
	car.last_speed = speed
	var tilt := Basis.from_euler(Vector3(clampf(pos.y-pitch,-0.038,0.038),0.0,pos.z))
	return Transform3D(tilt,Vector3.UP*clampf(pos.x-height,-0.055,0.055))

func _render() -> void:
	if _visuals.is_empty():
		return
	_seat_cars()
	var here := _player_xz()
	for car in cars:
		var slot: int = car["slot"]
		var point: Vector2 = car["position"]
		var direction: Vector2 = _heading(car)
		var away := point.distance_squared_to(here)
		var close := away < CLOSE*CLOSE
		# Both axles follow the ground, so vehicles pitch on ramps and over speed breakers.
		var span: float = car["wheelbase"]
		var reach: float = car["front_reach"]
		var aft_reach := span-reach
		# Far vehicles ask for the road height less often and glide between answers.
		var due := (close and (_tick+slot)%2 == 0) or (_tick+slot)%8 == 0
		if not car.has("front") or (due and (point != car["ground_point"] or car["ground_revision"] != stream.road_revision)):
			car["ground_point"] = point
			car["ground_revision"] = stream.road_revision
			car["fore"] = _ground(car,point+direction*reach)
			car["aft"] = _ground(car,point-direction*aft_reach)
		var front: float = lerpf(float(car.get("front",car["fore"])),float(car["fore"]),0.45)
		var back: float = lerpf(float(car.get("back",car["aft"])),float(car["aft"]),0.45)
		car["front"] = front
		car["back"] = back
		var pitch := clampf((front-back)/span,-0.3,0.3)
		var ground_y := lerpf(back,front,aft_reach/span)
		var pose := Transform3D(Basis.looking_at(Vector3(direction.x,pitch,direction.y).normalized()),Vector3(point.x,ground_y,point.y))
		_dress(slot,car)
		_visuals[slot].transform = pose
		var body := _bodies[slot]
		body.set_near(close)
		if body.rig != null:
			# Larger bodies occupy more pixels. Leave a gap between the two
			# switch distances so crawling in a queue never flickers between meshes.
			var detail_range := WHEEL_VIEW+clampf((float(car["size"].z)-4.0)*2.6,0.0,14.0)
			if body.detailed:
				detail_range += 4.0
			body.detailed = away < detail_range*detail_range
			body.rig.set_near(body.detailed)
			if body.detailed:
				body.rig.suspend(_suspension(car,ground_y,pitch))
			# Yaw grows clockwise seen from above, wheel angles the other way.
			body.rig.turn_traffic(int(car["uid"]),float(car.get("rolled",0.0)),float(car["steer"]),span)
		elif away < 6400.0:
			var steer := -atan(float(car["steer"])*span)
			# A rider leans until the bend's pull runs through the tyres.
			(body.node as TwoWheeler).roll(float(car.get("rolled",0.0)),-atan(float(car["speed"])*float(car["speed"])*float(car["steer"])/9.81),steer)
		_touch(slot,close)
		if close:
			_colliders[slot].transform = pose.translated(Vector3.UP*(float(car["size"].y)*0.5))
	_light_up()

func _build_lamps() -> void:
	var amber := ShaderMaterial.new()
	amber.shader = preload("res://assets/glow.gdshader")
	amber.set_shader_parameter("strength",1.5)
	amber.set_shader_parameter("least",0.75)
	amber.set_shader_parameter("tone",Color(1.0,0.48,0.05))
	var disc := QuadMesh.new()
	disc.size = Vector2(0.42,0.42)
	_flashes = MultiMesh.new()
	_flashes.transform_format = MultiMesh.TRANSFORM_3D
	_flashes.mesh = disc
	_flashes.instance_count = MAX_CARS*2
	_flashes.visible_instance_count = 0
	var show := MultiMeshInstance3D.new()
	show.multimesh = _flashes
	show.material_override = amber
	show.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(show)
	for beam: bool in [false,true]:
		var shine := ShaderMaterial.new()
		shine.shader = preload("res://assets/glow.gdshader")
		shine.set_shader_parameter("beam",beam)
		shine.set_shader_parameter("strength",0.34 if beam else 1.6)
		# Lenses show in fog and dusk as well; the light on the road needs darkness.
		shine.set_shader_parameter("least",0.0 if beam else 0.6)
		var mesh: PrimitiveMesh
		if beam:
			mesh = PlaneMesh.new()
			(mesh as PlaneMesh).size = Vector2(5.0,13.0)
		else:
			mesh = QuadMesh.new()
			(mesh as QuadMesh).size = Vector2(0.5,0.5)
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.mesh = mesh
		batch.instance_count = MAX_CARS*(1 if beam else 4)
		batch.visible_instance_count = 0
		var node := MultiMeshInstance3D.new()
		node.multimesh = batch
		node.material_override = shine
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		if beam:
			_beams = batch
		else:
			_glows = batch

func _light_up() -> void:
	var glow: int = 0
	var beam: int = 0
	var flash: int = 0
	var beat := fposmod(_clock,BLINK) < BLINK*0.52
	for car in cars:
		var kind: String = car["kind"]
		var slot: int = car["slot"]
		# No master switch: each driver reaches for the lamps at his own moment.
		var dip := float(car.get("dip",0.0)) > _clock
		var lamps := dip or gloom > 0.05 and gloom >= 0.08+0.20*fposmod(float(car["uid"])*0.381966,1.0)
		var braking := float(car["target"]) < float(car["speed"])-0.4 or float(car["speed"]) < 0.2
		# Every driver's relay ticks in its own time.
		var side: int = int(car.get("blink",0))
		var on := side != 0 and (beat if int(car["uid"])%2 == 0 else not beat)
		var body := _bodies[slot]
		if not body.lit.is_empty():
			var state := Vector4(float(lamps),float(braking),float(on and side < 0),float(on and side > 0))
			if state != body.shown:
				body.shown = state
				VehicleLook.signal_to(body.lit,state)
			if body.rig != null and body.rig.is_near():
				VehicleLook.roll(body.lit,float(car.get("rolled",0.0)))
		var pose := _visuals[slot].transform
		var lamp_key := body.model_key
		if on and INDICATORS.has(lamp_key):
			for end: float in [-1.0,1.0]:
				var lens: Vector3 = INDICATORS[lamp_key][0 if end < 0.0 else 1]
				var place := Vector3(lens.x*side,lens.y,(lens.z+0.025)*end)
				_flashes.set_instance_transform(flash,pose*Transform3D(Basis(Vector3.UP,PI if end < 0.0 else 0.0).scaled(Vector3.ONE*(0.6 if kind == "motorbike" else 0.95)),place))
				flash += 1
		if not lamps:
			# Brake lenses on textured vehicles also need a daytime stop signal.
			if braking and lamp_key in ["truck","quest","cng","motorbike","hino500"]:
				var stop: Vector3 = LAMPS[lamp_key][1]
				for hand: float in ([0.0] if kind == "motorbike" else [-1.0,1.0]):
					_glows.set_instance_transform(glow,pose*Transform3D(Basis.IDENTITY,Vector3(stop.x*hand,stop.y,stop.z+0.03)))
					_glows.set_instance_color(glow,Color(0.8,0.035,0.015))
					glow += 1
			continue
		if kind == "rickshaw":
			# A small clip-on lamp and a reflector.
			_glows.set_instance_transform(glow,pose*Transform3D(Basis(Vector3.UP,PI).scaled(Vector3.ONE*0.5),Vector3(-0.05,0.92,-0.74)))
			_glows.set_instance_color(glow,Color("#ffd9a0"))
			_glows.set_instance_transform(glow+1,pose*Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*0.3),Vector3(0.30,0.60,1.0)))
			_glows.set_instance_color(glow+1,Color(0.8,0.05,0.02))
			glow += 2
			continue
		var warm := Color("#ffe3b4") if kind in ["cng","city_bus","truck","coach"] else Color("#e9f1ff")
		if dip:
			warm *= 2.3
		var front: Vector3 = LAMPS[lamp_key][0]
		var rear: Vector3 = LAMPS[lamp_key][1]
		for hand: float in ([0.0] if kind == "motorbike" else [-1.0,1.0]):
			_glows.set_instance_transform(glow,pose*Transform3D(Basis(Vector3.UP,PI),Vector3(front.x*hand,front.y,-front.z-0.06)))
			_glows.set_instance_color(glow,warm)
			_glows.set_instance_transform(glow+1,pose*Transform3D(Basis.IDENTITY,Vector3(rear.x*hand,rear.y,rear.z+0.06)))
			_glows.set_instance_color(glow+1,Color(0.9,0.05,0.02)*(1.0 if braking else 0.45))
			glow += 2
		_beams.set_instance_transform(beam,pose*Transform3D(Basis.IDENTITY,Vector3(0,0.09,-front.z-6.6)))
		_beams.set_instance_color(beam,warm)
		beam += 1
	_glows.visible_instance_count = glow
	_beams.visible_instance_count = beam
	_flashes.visible_instance_count = flash

func _ground(car: Dictionary, point: Vector2) -> float:
	return stream.surface_height(point) if car["edge"].get("bridge",false) else stream.surface_near(point)

static func _livery(key: String) -> String:
	# Models that share a mesh, or have their sheet beside them, name it here.
	return key if key.begins_with("local_") or key.begins_with("city_") or key.begins_with("highway_") or key in ["scania","shohagh"] else ""

func _borrow(kind: String) -> Body:
	var spare: Array = _spare.get(kind,[])
	if not spare.is_empty():
		_spare_count -= 1
		return spare.pop_back()
	var body := Body.new()
	body.model_key = kind
	body.node = TwoWheeler.create(kind) if kind in ["rickshaw","motorbike"] else MODELS[kind].instantiate()
	if kind != "cng" and not body.node is TwoWheeler:
		body.lit = VehicleLook.wear(body.node,_livery(kind))
	if kind == "cng":
		body.rig = finish_cng(body.node)
	elif not body.node is TwoWheeler:
		body.rig = WheelRig.of(body.node)
		# The imported far vehicle remains one draw; near wheels share
		# cached physical tyre/rim profiles without extra scene nodes.
		for wheel: MeshInstance3D in body.node.find_children("wheel_*","MeshInstance3D",true,false):
			if wheel.name.begins_with("wheel_front") or wheel.name.begins_with("wheel_rear"):
				TrafficWheel.refine(wheel,wheel.position.y,wheel.position.y >= 0.38)
	for part: MeshInstance3D in body.node.find_children("*","MeshInstance3D",true,false):
		if body.rig == null and part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			body.casters.append(part)
	return body

static func finish_cng(model: Node3D, crewed: bool = true) -> WheelRig:
	# The artist's auto comes empty: a driver in front and a fare on the back seat.
	var crew := Node3D.new()
	crew.name = "Crew"
	model.add_child(crew)
	for place: Array in [] if not crewed else [["Driver","fare_01",Vector3(0,-0.17,-0.83)],["Fare","fare_07",Vector3(0,-0.17,-0.12)]]:
		var figure := MeshInstance3D.new()
		figure.name = place[0]
		figure.mesh = TwoWheeler._rider(place[1])
		figure.position = place[2]
		crew.add_child(figure)
	# Only the traffic instance gets corrected pivots. The rental model is shared.
	for mesh: MeshInstance3D in model.find_children("wheel_*","MeshInstance3D",true,false):
		var bounds := mesh.get_aabb()
		var pivot := Node3D.new()
		var centre := bounds.get_center()
		var origin := mesh.position+centre
		origin.y = bounds.size.y*0.5
		var parent := mesh.get_parent()
		var label := mesh.name
		mesh.owner = null
		parent.remove_child(mesh)
		pivot.name = label
		parent.add_child(pivot)
		pivot.position = origin
		mesh.name = "Tyre"
		pivot.add_child(mesh)
		mesh.position = -centre
		if crewed:
			TrafficWheel.refine(mesh,pivot.position.y,true)
			mesh.position = Vector3(-centre.x,0,0)
	var light: Node3D = LIGHT_CNG.instantiate()
	for part: Node3D in light.find_children("wheel_*","Node3D",true,false):
		part.hide()
	for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		for surface in (part.mesh.get_surface_count() if part.mesh != null else 0):
			var source := part.mesh.surface_get_material(surface)
			if source != null and source.resource_name == "glass":
				part.set_surface_override_material(surface,VehicleLook.glass(0.12))
	return WheelRig.of(model,light)

func _hand_back(body: Body) -> void:
	body.node.get_parent().remove_child(body.node)
	if not _spare.has(body.model_key):
		_spare[body.model_key] = []
	if _spare_count < SPARE_LIMIT and _spare[body.model_key].size() < (1 if GEOMETRY.has(body.model_key) else 3):
		_spare[body.model_key].append(body)
		_spare_count += 1
	else:
		body.node.queue_free()

func _exit_tree() -> void:
	for bodies: Array in _spare.values():
		for body: Body in bodies:
			body.node.free()
	_spare.clear()
	_spare_count = 0

func _dress(slot: int, car: Dictionary) -> void:
	# Show the right body in this slot, painted once per vehicle.
	if _worn_fare[slot] == int(car.get("fare",false)):
		return
	_worn_fare[slot] = int(car.get("fare",false))
	var kind: String = car["kind"]
	var model_key: String = car["model_key"]
	if _bodies[slot] == null or _bodies[slot].model_key != model_key:
		if _bodies[slot] != null:
			_hand_back(_bodies[slot])
		_bodies[slot] = _borrow(model_key)
		_visuals[slot].add_child(_bodies[slot].node)
		var dimensions: Vector3 = car["size"]
		(_colliders[slot].get_child(0) as CollisionShape3D).shape.set_deferred("size",dimensions)
	var node := _bodies[slot].node
	if kind == "cng":
		node.get_node("Crew/Fare").visible = bool(car.get("fare",false))
	if node is TwoWheeler:
		(node as TwoWheeler).dress(int(car["paint"]),bool(car.get("fare",false)))
	var number := int(car["paint"])
	if kind == "motorbike":
		_paint_bike(node,number)
	elif kind != "cng" and kind != "rickshaw":
		if kind == "city_bus":
			VehicleLook.wear(node,model_key)
		var tone: Color = CAR_PAINT[number%CAR_PAINT.size()]
		if kind == "city_bus":
			# Buses use their actual authored livery atlas, not a random car colour.
			tone = Color.WHITE
		elif kind == "ambulance":
			tone = Color("#ecece8")
		elif model_key in ["microbus","commuter","pickup"] and number%4 != 0:
			# Local passenger vans and goods carriers are predominantly light coloured.
			tone = CAR_PAINT[number%3]
		elif kind == "police" or model_key in ["selega","dutro","hinobox"]:
			# They wear their own colours.
			tone = Color.WHITE
		elif model_key == "shohagh":
			tone = [Color("#f0f1f0"),Color("#dccfb6"),Color("#f0f1f0")][number%3]
		elif kind == "coach":
			tone = COACH_PAINT[number%COACH_PAINT.size()]
		elif kind == "truck":
			tone = TRUCK_PAINT[number%TRUCK_PAINT.size()]
		# Private cars carry white plates, the rest green ones.
		VehicleLook.paint(_bodies[slot].lit,tone,number%8+(0 if kind in ["sedan","hatchback","suv"] else 8))
		VehicleLook.seat(_bodies[slot].lit,VehicleLook.frame(model_key),int(car["uid"]))
		VehicleLook.hang(_bodies[slot].lit,model_key)

func _paint_bike(node: Node3D, number: int) -> void:
	var tone: Color = BIKE_PAINT[number%BIKE_PAINT.size()]
	for part: MeshInstance3D in node.find_children("*","MeshInstance3D",true,false):
		for surface in (part.mesh.get_surface_count() if part.mesh != null else 0):
			var source := part.mesh.surface_get_material(surface) as StandardMaterial3D
			if source == null or source.resource_name != "body" or part.get_parent().name == "Helmet":
				continue
			if not _paints.has(tone):
				var paint := source.duplicate() as StandardMaterial3D
				paint.albedo_color = tone
				paint.metallic_specular = 0.55
				paint.roughness = 0.35
				_paints[tone] = paint
			part.set_surface_override_material(surface,_paints[tone])

