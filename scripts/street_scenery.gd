class_name StreetScenery
extends Node3D

const MAX_TREES: int = 150
const MAX_LIGHTS: int = 60
const LAMP_GAP: float = 19.0
var _trunks: MultiMesh
var _leaves: MultiMesh
var _poles: MultiMesh
var _heads: MultiMesh
var _shelter: Node3D
var _center := Vector2(INF,INF)
const MAX_BUSHES: int = 320
var stale: bool = false
var _bushes: MultiMesh
# A single body holds the roadside shapes directly. No per-tree scene nodes.
var _solid_body: StaticBody3D
var _solid_owners := PackedInt32Array()
var _solid_positions := PackedVector3Array()
var _shelter_solid: CollisionShape3D
const MAX_SKIPS: int = 6
var _skips: Array[Node3D] = []
# Natural muted variations; foliage texture carries the individual leaf colour.
var _greens: Array[Color] = [Color(0.91,0.96,0.88),Color(0.77,0.87,0.74),Color(0.98,0.93,0.78),Color(0.82,0.90,0.78),Color(0.88,0.93,0.83)]
# Every stretch of road is planted with one scheme: tree shapes, blossom, and what fills the island.
enum Shape {BROAD,UMBRELLA,COLUMN,PALM,LEANING,LAYERED}
const SHAPE_COUNT: int = 6
const RED := Color(1.0,0.16,0.05)
const GOLD := Color(1.0,0.74,0.08)
const LILAC := Color(0.72,0.40,0.92)
const PINK := Color(0.98,0.18,0.55)
const ORANGE := Color(1.0,0.42,0.05)
const WHITE := Color(1.0,0.97,0.9)
# Tree: shape, blossom, share in flower in summer and winter. Bush: leaf tint, blossom, summer and winter share.
const SCHEMES: Array = [
	{"trees":[[Shape.UMBRELLA,RED,0.62,0.0]],"bushes":[[Color(0.72,0.86,0.52),PINK,0.5,0.7],[Color(1.08,1.02,0.36),GOLD,0.1,0.1]]},
	{"trees":[[Shape.PALM,GOLD,0.0,0.0]],"bushes":[[Color(0.72,0.86,0.52),RED,0.55,0.3],[Color(1.08,1.02,0.36),GOLD,0.0,0.0],[Color(0.72,0.86,0.52),WHITE,0.4,0.5]]},
	{"trees":[[Shape.BROAD,LILAC,0.5,0.0],[Shape.UMBRELLA,GOLD,0.55,0.0]],"bushes":[[Color(1.0,0.72,0.42),Color(0.86,0.16,0.18),0.45,0.35],[Color(0.72,0.86,0.52),PINK,0.45,0.75]]},
	{"trees":[[Shape.COLUMN,GOLD,0.0,0.0],[Shape.BROAD,PINK,0.35,0.0]],"bushes":[[Color(0.76,0.88,0.54),ORANGE,0.55,0.75],[Color(0.76,0.88,0.54),GOLD,0.35,0.8]]},
	{"trees":[[Shape.BROAD,WHITE,0.0,0.0]],"bushes":[[Color(0.76,0.88,0.54),PINK,0.0,0.3],[Color(0.76,0.88,0.54),WHITE,0.1,0.2]]}]
var _woods: Array[MultiMesh] = []
var _crowns: Array[MultiMesh] = []
var _far_crowns: Array[MultiMesh] = []
const FULL_CROWN: float = 62.0
var tree_spots: Array[Vector3] = []
const BANYAN := preload("res://assets/scenery/banyan.glb")
const YARD_TREES := preload("res://assets/scenery/verge_trees.glb")
var _yard_models: Array[Node3D] = []
var _yard_count := 0
var _banyans: Array[Node3D] = []
var _banyan_count := 0
var _pools: MultiMesh
var _twins: MultiMesh
var _halos: MultiMesh
var lamp_spots: Array[Vector3] = []
var _lamps: Array[SpotLight3D] = []
var _bulbs: StandardMaterial3D
var _dark: float = 0.0
var low_graphics: bool = false
# On the full map its road index and wall index answer "is this spot free" without a search.
var world: WorldStream
var _island_cells: Dictionary = {}
var _candidates: Array[Dictionary] = []
var _islands: Array[Dictionary] = []
var _lit: int = 0
const ISLAND_CELL: float = 20.0

func _ready() -> void:
	_shelter = preload("res://assets/scenery/bus_shelter.glb").instantiate() as Node3D
	add_child(_shelter)
	_shelter.hide()
	var leaf := ShaderMaterial.new()
	leaf.shader = preload("res://assets/foliage.gdshader")
	leaf.set_shader_parameter("leaves",preload("res://assets/scenery/tree3d_source/twig.png"))
	leaf.set_shader_parameter("blossom",preload("res://assets/textures/blossom.png"))
	var compound := leaf.duplicate() as ShaderMaterial
	compound.set_shader_parameter("leaves",preload("res://assets/scenery/tree3d_source/Branches1.png"))
	var bark := Geometry.textured_material(preload("res://assets/scenery/tree3d_source/bark.jpg"),0.98)
	bark.albedo_color = Color(0.95,0.91,0.83)
	bark.metallic_specular = 0.08
	var frond := leaf.duplicate() as ShaderMaterial
	frond.set_shader_parameter("leaves",preload("res://assets/textures/frond.png"))
	# Airy, irregular branch groups rather than spherical "lollipop" crowns.
	var broad: Array[Vector3] = [Vector3(1.30,-0.25,0.50),Vector3(-1.20,0.15,0.75),Vector3(0.10,-0.20,-1.45),Vector3(0.34,1.20,0.02),Vector3(-0.35,-0.5,-0.2),Vector3(-1.1,0.65,-0.8),Vector3(0.95,0.52,-0.65)]
	var umbrella: Array[Vector3] = [Vector3(1.65,-0.12,0.8),Vector3(-1.65,0.12,0.8),Vector3(0.1,-0.15,-1.70),Vector3(0.1,0.65,0.1),Vector3(-1.2,-0.15,-1.15),Vector3(1.2,0.15,-1.1),Vector3(0.25,0.2,1.75)]
	var column: Array[Vector3] = [Vector3(0,-1.7,0),Vector3(0.26,-0.8,0.1),Vector3(-0.15,0.1,0.22),Vector3(0.1,1.2,-0.1),Vector3(-0.12,2.1,0.16)]
	var leaning: Array[Vector3] = [Vector3(-1.35,-0.5,0.25),Vector3(-0.6,0.15,-0.75),Vector3(0.45,0.7,0.6),Vector3(1.2,1.45,-0.2),Vector3(1.65,0.25,0.8),Vector3(0.7,-0.42,-1.1)]
	var layered: Array[Vector3] = [Vector3(-1.35,-0.9,0.2),Vector3(1.45,-0.65,0.35),Vector3(0.1,0.1,-1.23),Vector3(-0.7,0.65,0.55),Vector3(0.8,1.30,-0.35),Vector3(0.05,2.1,0.1)]
	var crowns: Array = [_foliage_mesh(broad,17,Vector3(1.30,0.86,1.16),0.73,7),_foliage_mesh(umbrella,17,Vector3(1.43,0.65,1.34),0.95,11),_foliage_mesh(column,15,Vector3(0.68,0.70,0.64),0.62,13),_palm_crown(),_foliage_mesh(leaning,17,Vector3(1.03,0.72,1.0),0.79,29),_foliage_mesh(layered,16,Vector3(1.05,0.62,0.96),0.74,37)]
	var far_crowns: Array = [_foliage_mesh(broad,8,Vector3(1.22,0.83,1.13),0.92,7),_foliage_mesh(umbrella,9,Vector3(1.34,0.57,1.25),1.08,11),_foliage_mesh(column,8,Vector3(0.65,0.71,0.61),0.76,13),crowns[3],_foliage_mesh(leaning,8,Vector3(1.02,0.73,0.95),0.93,29),_foliage_mesh(layered,8,Vector3(1.02,0.62,0.9),0.88,37)]
	for shape in SHAPE_COUNT:
		var crown_mat := frond if shape == Shape.PALM else (compound if shape == Shape.COLUMN else leaf)
		_woods.append(_batch(_trunk_mesh(shape),MAX_TREES,Color.WHITE,false,bark))
		_crowns.append(_batch(crowns[shape],MAX_TREES,Color.WHITE,true,crown_mat))
		_far_crowns.append(_batch(far_crowns[shape],MAX_TREES,Color.WHITE,true,crown_mat))
		(get_child(get_child_count()-1) as MultiMeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trunks = _woods[0]
	_leaves = _crowns[0]
	_bushes = _batch(_foliage_mesh([Vector3(0,0.05,0),Vector3(0.30,-0.06,0.12),Vector3(-0.22,-0.05,-0.2)],11,Vector3(0.42,0.34,0.42),0.26,19),MAX_BUSHES,Color.WHITE,true,leaf)
	_solid_body = StaticBody3D.new()
	_solid_body.name = "RoadsideSolids"
	add_child(_solid_body)
	var trunk := CylinderShape3D.new()
	trunk.radius = 0.26
	trunk.height = 3.0
	var pole := CylinderShape3D.new()
	pole.radius = 0.14
	pole.height = 3.0
	_solid_positions.resize(MAX_TREES+MAX_LIGHTS)
	for i in MAX_TREES+MAX_LIGHTS:
		var owner := _solid_body.create_shape_owner(self)
		_solid_body.shape_owner_add_shape(owner,trunk if i < MAX_TREES else pole)
		_solid_body.shape_owner_set_disabled(owner,true)
		_solid_owners.append(owner)
	_shelter_solid = CollisionShape3D.new()
	var bench := BoxShape3D.new()
	bench.size = Vector3(5.5,2.6,0.6)
	_shelter_solid.shape = bench
	_shelter_solid.disabled = true
	_solid_body.add_child(_shelter_solid)
	for i in MAX_SKIPS:
		var skip := preload("res://assets/traffic/dumpster.glb").instantiate() as Node3D
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.9,1.4,1.2)
		shape.shape = box
		shape.position.y = 0.7
		shape.disabled = true
		body.add_child(shape)
		skip.add_child(body)
		skip.visibility_changed.connect(func(): shape.set_deferred("disabled",not skip.visible))
		add_child(skip)
		skip.hide()
		_skips.append(skip)
	_poles = _batch(_lamp_post(1),MAX_LIGHTS,Color("#7b837f"),false)
	_twins = _batch(_lamp_post(2),MAX_LIGHTS,Color("#7b837f"),false)
	_heads = _batch(_lamp_glass(),MAX_LIGHTS*2,Color("#c9ccc2"),false)
	_bulbs = (get_child(get_child_count()-1) as MultiMeshInstance3D).material_override as StandardMaterial3D
	_bulbs.emission_enabled = true
	_bulbs.emission = Color("#ffd9a0")
	_bulbs.emission_energy_multiplier = 0.0
	# Light on the road under every lamp; the nearest few also light people and vehicles.
	var disc := PlaneMesh.new()
	disc.size = Vector2(17,17)
	var shine := ShaderMaterial.new()
	shine.shader = preload("res://assets/glow.gdshader")
	shine.set_shader_parameter("strength",0.8)
	_pools = _batch(disc,MAX_LIGHTS*2,Color.WHITE,true,shine)
	(get_child(get_child_count()-1) as MultiMeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Glare around each lamp, seen from the whole length of the street.
	var flare := QuadMesh.new()
	flare.size = Vector2(1.9,1.9)
	var glare := shine.duplicate() as ShaderMaterial
	glare.set_shader_parameter("halo",true)
	glare.set_shader_parameter("strength",0.75)
	_halos = _batch(flare,MAX_LIGHTS*2,Color.WHITE,true,glare)
	(get_child(get_child_count()-1) as MultiMeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 4:
		var lamp := SpotLight3D.new()
		lamp.rotation_degrees.x = -90.0
		lamp.spot_range = 11.5
		lamp.spot_angle = 62.0
		lamp.spot_attenuation = 0.8
		lamp.light_color = Color("#ffd7a0")
		lamp.visible = false
		add_child(lamp)
		_lamps.append(lamp)

const POST: float = 7.4
const ARM: float = 1.9

func _lamp_post(arms: int) -> ArrayMesh:
	# Tapered steel post on a flanged base; each arm curves up and out over the carriageway (+Z).
	var steel := QuadMesh3D.new()
	_limb(steel,Vector3(0,-0.4,0),Vector3(0,0.55,0),0.15,0.15)
	_limb(steel,Vector3(0,0.55,0),Vector3(0,0.68,0),0.15,0.085)
	_limb(steel,Vector3(0,0.68,0),Vector3(0,POST-0.8,0),0.085,0.055)
	for arm in arms:
		var out: float = 1.0 if arm == 0 else -1.0
		var last := Vector3(0,POST-0.8,0)
		for k in range(1,5):
			var t := float(k)/4.0
			var next := Vector3(0,POST-0.8+0.95*sin(t*PI*0.5),out*ARM*(1.0-cos(t*PI*0.5)))
			_limb(steel,last,next,0.05,0.045)
			last = next
		# Housing of the lamp head.
		var from := Vector3(0,POST+0.17,out*(ARM-0.12))
		var to := Vector3(0,POST+0.20,out*(ARM+0.62))
		var wide := Vector3(0.15,0,0)
		var up := Vector3(0,0.09,0)
		steel.quad(from-wide+up,from+wide+up,to-wide*0.7+up*0.6,to+wide*0.7+up*0.6,Vector3.UP,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO)
		for side: float in [-1.0,1.0]:
			steel.quad(from+wide*side-up*0.6,to+wide*0.7*side-up*0.4,from+wide*side+up,to+wide*0.7*side+up*0.6,Vector3(side,0,0),Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO)
		steel.quad(to-wide*0.7-up*0.4,to+wide*0.7-up*0.4,to-wide*0.7+up*0.6,to+wide*0.7+up*0.6,Vector3(0,0,out),Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO)
	var mesh := ArrayMesh.new()
	steel.commit(mesh,null)
	return mesh

func _lamp_glass() -> ArrayMesh:
	# The lit panel under the head, relative to the foot of the post.
	var pane := QuadMesh3D.new()
	var near := ARM-0.06
	var far := ARM+0.58
	pane.quad(Vector3(-0.13,POST+0.115,near),Vector3(0.13,POST+0.115,near),Vector3(-0.10,POST+0.15,far),Vector3(0.10,POST+0.15,far),Vector3.DOWN,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO)
	var mesh := ArrayMesh.new()
	pane.commit(mesh,null)
	return mesh

func _limb(target: QuadMesh3D, from: Vector3, to: Vector3, wide: float, thin: float) -> void:
	var axis := (to-from).normalized()
	var side := axis.cross(Vector3.FORWARD).normalized()
	var front := axis.cross(side)
	const SIDES := 6
	for i in SIDES:
		var d0 := side*cos(TAU*i/SIDES)+front*sin(TAU*i/SIDES)
		var d1 := side*cos(TAU*(i+1)/SIDES)+front*sin(TAU*(i+1)/SIDES)
		target.quad(from+d0*wide,from+d1*wide,to+d0*thin,to+d1*thin,(d0+d1).normalized(),Vector2(float(i)/SIDES,1),Vector2(float(i+1)/SIDES,1),Vector2(float(i)/SIDES,0),Vector2(float(i+1)/SIDES,0))

func _trunk_mesh(shape: int) -> ArrayMesh:
	var wood := QuadMesh3D.new()
	match shape:
		Shape.PALM:
			_limb(wood,Vector3(0,-0.6,0),Vector3(0.10,1.2,0.0),0.24,0.16)
			_limb(wood,Vector3(0.10,1.2,0.0),Vector3(0.22,4.2,0.05),0.16,0.135)
			_limb(wood,Vector3(0.22,4.2,0.05),Vector3(0.18,6.4,0.05),0.135,0.11)
		Shape.LEANING:
			_limb(wood,Vector3(0,-0.6,0),Vector3(-0.28,1.7,0.06),0.24,0.17)
			_limb(wood,Vector3(-0.28,1.7,0.06),Vector3(0.4,3.2,0.1),0.17,0.12)
			_limb(wood,Vector3(0.4,3.2,0.1),Vector3(1.2,5.55,-0.2),0.12,0.04)
			for fork: Vector3 in [Vector3(-1.4,3.9,0.25),Vector3(1.65,4.6,0.8),Vector3(0.7,4.0,-1.1)]:
				_limb(wood,Vector3(0.4,3.2,0.1),fork,0.095,0.022)
		Shape.LAYERED:
			_limb(wood,Vector3(0,-0.6,0),Vector3(-0.06,2.55,0.04),0.21,0.15)
			_limb(wood,Vector3(-0.06,2.55,0.04),Vector3(0.02,4.5,0.06),0.15,0.09)
			_limb(wood,Vector3(0.02,4.5,0.06),Vector3(0.05,6.5,0.1),0.09,0.022)
			for fork: Vector3 in [Vector3(-1.4,3.7,0.2),Vector3(1.45,3.9,0.35),Vector3(0.1,4.5,-1.23),Vector3(-0.7,5.05,0.55),Vector3(0.8,5.7,-0.35)]:
				var start := Vector3(0.0,fork.y-0.62,0.04)
				_limb(wood,start,fork,0.065,0.018)
		Shape.COLUMN:
			_limb(wood,Vector3(0,-0.6,0),Vector3(0.0,5.6,0.0),0.14,0.05)
		Shape.UMBRELLA:
			_limb(wood,Vector3(0,-0.6,0),Vector3(0.05,2.3,0.05),0.20,0.15)
			for fork: Vector3 in [Vector3(1.7,3.95,0.5),Vector3(-1.5,4.05,0.8),Vector3(0.1,4.0,-1.7),Vector3(-1.1,3.9,-1.0)]:
				_limb(wood,Vector3(0.05,2.2,0.05),fork,0.11,0.035)
		_:
			_limb(wood,Vector3(0,-0.6,0),Vector3(0.06,1.35,0.03),0.25,0.18)
			_limb(wood,Vector3(0.06,1.35,0.03),Vector3(0.14,2.65,0.08),0.18,0.13)
			_limb(wood,Vector3(0.14,2.65,0.08),Vector3(0.25,4.55,0.04),0.13,0.045)
			for fork: Vector3 in [Vector3(1.5,4.15,0.7),Vector3(-1.35,4.35,0.85),Vector3(0.0,4.2,-1.55),Vector3(-0.8,4.75,-0.85)]:
				var start := Vector3(0.10,2.45,0.05)
				var elbow := start.lerp(fork,0.52)+Vector3.DOWN*0.16
				_limb(wood,start,elbow,0.105,0.065)
				_limb(wood,elbow,fork,0.065,0.025)
				_limb(wood,elbow,fork+Vector3(fork.z*0.33,0.45,-fork.x*0.33),0.04,0.012)
	var mesh := ArrayMesh.new()
	wood.commit(mesh,null)
	return mesh

func _palm_crown() -> ArrayMesh:
	# Arching fronds, each three pieces long, in two tiers.
	var fronds := QuadMesh3D.new()
	var random := RandomNumberGenerator.new()
	random.seed = 5
	for i in 15:
		var turn := TAU*float(i)*0.381966+random.randf()*0.2
		var out := Vector3(cos(turn),0,sin(turn))
		var side := Vector3(-sin(turn),0,cos(turn))
		var rise := random.randf_range(0.25,1.1) if i%2 == 0 else random.randf_range(-0.25,0.35)
		var reach := random.randf_range(2.1,2.7)
		var spine: Array[Vector3] = [Vector3.ZERO]
		for k in range(1,4):
			var t := float(k)/3.0
			spine.append(out*reach*(t-0.12*t*t)+Vector3.UP*(rise*t*1.5-1.75*t*t))
		for k in 3:
			var wide0 := side*0.52
			var normal := (spine[k+1]-spine[k]).cross(side).normalized()
			if normal.y < 0.0:
				normal = -normal
			var light := lerpf(0.82,1.05,random.randf())
			var sag := Vector3.DOWN*0.16
			for half: float in [-1.0,1.0]:
				# Each side of the frond hangs from the spine.
				fronds.quad(spine[k],spine[k]+wide0*half+sag,spine[k+1],spine[k+1]+wide0*half+sag,(normal+side*half*0.3+Vector3.UP*0.3).normalized(),
					Vector2(0.5,1.0-k/3.0),Vector2(0.5+half*0.5,1.0-k/3.0),Vector2(0.5,1.0-(k+1)/3.0),Vector2(0.5+half*0.5,1.0-(k+1)/3.0),Color(light,light,light,1.0))
	var mesh := ArrayMesh.new()
	fronds.commit(mesh,null)
	return mesh

func _foliage_mesh(lobes: Array[Vector3], cards: int, radius: Vector3, card_size: float, seed_value: int) -> ArrayMesh:
	# Leaf-spray cards through a few overlapping lobes; the uneven outline reads as a rain tree, not a ball.
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var spray := QuadMesh3D.new()
	for lobe in lobes:
		var swell := random.randf_range(0.85,1.15)
		for i in cards:
			var height := 1.0-2.0*(float(i)+0.5)/cards
			var turn := float(i)*2.39996+lobe.x*5.0
			var ring := sqrt(1.0-height*height)
			var outward := Vector3(cos(turn)*ring,height,sin(turn)*ring)
			var center := lobe+outward*radius*swell*random.randf_range(0.45,1.0)
			var facing := (outward+Vector3(random.randf_range(-0.7,0.7),random.randf_range(-0.7,0.7),random.randf_range(-0.7,0.7))).normalized()
			var u := facing.cross(Vector3.UP if absf(facing.y) < 0.9 else Vector3.RIGHT).normalized().rotated(facing,random.randf()*TAU)*card_size*random.randf_range(0.7,1.15)
			var v := facing.cross(u.normalized())*u.length()
			var light := lerpf(0.72,1.0,clampf((center.y+1.0)*0.5,0.0,1.0))
			spray.quad(center-u-v,center+u-v,center-u+v,center+u+v,(center+outward*0.6+Vector3.UP*0.5).normalized(),Vector2(0,1),Vector2.ONE,Vector2.ZERO,Vector2(1,0),Color(light,light,light*0.94,random.randf()*0.98))
	var mesh := ArrayMesh.new()
	spray.commit(mesh,null)
	return mesh

func _batch(mesh: Mesh, count: int, tint: Color, colors: bool, custom: Material = null) -> MultiMesh:
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_colors = colors
	instances.use_custom_data = colors
	instances.mesh = mesh
	instances.instance_count = count
	instances.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = instances
	node.material_override = custom if custom != null else Geometry.material(tint)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if colors else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return instances

func _clear_yard_models() -> void:
	for tree in _yard_models:
		tree.hide()
	_yard_count = 0
	for tree in _banyans:
		tree.hide()
	_banyan_count = 0

func reset() -> void:
	_clear_yard_models()
	if _shelter != null:
		_shelter.hide()
	_center = Vector2(INF,INF)
	for i in _solid_owners.size():
		_disable_solid(i)
	if _shelter_solid != null:
		_shelter_solid.set_deferred("disabled",true)
	tree_spots.clear()
	lamp_spots.clear()
	for mesh: MultiMesh in _woods+_crowns+_far_crowns+[_poles,_twins,_heads,_bushes,_pools,_halos]:
		if mesh != null:
			mesh.visible_instance_count = 0

func _clear(point: Vector2, roads: Array[Dictionary], buildings: Array, clearance: float) -> bool:
	if world != null:
		for road: RoadNetwork.Road in world.network().near(point):
			if Geometry2D.get_closest_point_to_segment(point,road.a,road.b).distance_to(point) < road.half+clearance:
				return false
		return world.is_open(point,clearance)
	for road in roads:
		if Geometry2D.get_closest_point_to_segment(point,road["a"],road["b"]).distance_to(point) < float(road["width"])*0.5+clearance:
			return false
	for polygon: PackedVector2Array in buildings:
		if polygon.is_empty() or polygon[0].distance_to(point)>75.0:
			continue
		if Geometry2D.is_point_in_polygon(point,polygon):
			return false
		for i in polygon.size():
			if Geometry2D.get_closest_point_to_segment(point,polygon[i],polygon[(i+1)%polygon.size()]).distance_to(point) < clearance:
				return false
	return true

func refresh(center: Vector2, roads: Array[Dictionary], buildings: Array, terrain: TerrainGrid, bounds: Rect2, islands: Array[Dictionary] = []) -> void:
	if (not stale and _center.distance_to(center) < 65.0) or _trunks == null:
		return
	begin(center,roads,buildings,terrain,bounds,islands)
	plant(center,roads,buildings,terrain,bounds)

func begin(center: Vector2, roads: Array[Dictionary], buildings: Array, terrain: TerrainGrid, bounds: Rect2, islands: Array[Dictionary]) -> void:
	# Bus shelter and lamps. Trees follow in plant(), a frame later while driving.
	stale = false
	_center = center
	_islands = islands
	_index_islands(center)
	var candidates: Array[Dictionary] = []
	for road in roads:
		if road["class"] not in ["primary","secondary","tertiary","residential"] or road.get("bridge",false):
			continue
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var length: float = a.distance_to(b)
		if length < 8.0 or Geometry2D.get_closest_point_to_segment(center,a,b).distance_to(center)>180.0:
			continue
		# Road dictionaries live for one tile load. Retain only the fixed samples.
		if not road.has("verge_samples"):
			var spots: Array[Dictionary] = []
			var side := (b-a).normalized().orthogonal()
			for i in maxi(1, floori(length/7.0)):
				var mid := a.lerp(b,(float(i)+0.5)/maxf(1.0,floorf(length/7.0)))
				for sign_value in [-1.0,1.0]:
					var point: Vector2 = mid+side*float(sign_value)*(float(road["width"])*0.5+2.2)
					if bounds.has_area() and not bounds.has_point(point):
						continue
					if not terrain.is_water(point):
						spots.append({"point":point,"side":side*float(sign_value),"width":road["width"]})
			road["verge_samples"] = spots
		for data: Dictionary in road["verge_samples"]:
			var distance := center.distance_to(data["point"])
			if distance < 170.0:
				data["dist"] = distance
				candidates.append(data)
	candidates.sort_custom(func(a: Dictionary,b: Dictionary): return a["dist"] < b["dist"])
	if not _shelter.visible:
		for data in candidates:
			if float(data["width"]) < 6.0:
				continue
			var side: Vector2 = data["side"]
			if _on_island(data["point"]):
				continue
			var spot: Vector2 = data["point"]+side*0.7
			var along := side.orthogonal()
			var clear := true
			for x in [-3.5,0.0,3.5]:
				for z in [-0.85,0.85]:
					var corner: Vector2 = spot+along*float(x)+side*float(z)
					if not bounds.has_point(corner) or terrain.is_water(corner) or not _clear(corner,roads,buildings,0.25):
						clear = false
			if clear:
				_shelter.position = Vector3(spot.x,terrain.height_at(spot),spot.y)
				_shelter.rotation.y = atan2(side.x,side.y)
				_shelter.show()
				_shelter_solid.position = _shelter.position+Vector3(side.x*0.7,1.3,side.y*0.7)
				_shelter_solid.rotation.y = _shelter.rotation.y
				_shelter_solid.set_deferred("disabled",false)
				break
	_candidates = candidates
	_lit = _place_lights(center,roads,buildings,terrain,bounds,islands)

# Planting goes on over several frames while driving; this is what the steps share.
var _trees_set: int = 0
var _bushes_set: int = 0
var _taken: Dictionary = {}
var _near_set: Array[int] = [0,0,0,0,0,0]
var _far_set: Array[int] = [0,0,0,0,0,0]
const PLANT_CELL: float = 8.0

func plant(center: Vector2, roads: Array[Dictionary], buildings: Array, terrain: TerrainGrid, bounds: Rect2) -> void:
	for group in 3:
		plant_group(group,center,roads,buildings,terrain,bounds)

func _spaced(point: Vector2, gap: float) -> bool:
	var cell := Vector2i((point/PLANT_CELL).floor())
	for dx in [-1,0,1]:
		for dy in [-1,0,1]:
			for other: Vector3 in _taken.get(cell+Vector2i(dx,dy),[]):
				var spacing := maxf(gap,other.z) if gap >= 8.0 or other.z >= 8.0 else minf(gap,other.z)
				if Vector2(other.x,other.y).distance_to(point) < spacing:
					return false
	return true

func _take(point: Vector2, gap: float) -> void:
	var cell := Vector2i((point/PLANT_CELL).floor())
	if not _taken.has(cell):
		_taken[cell] = []
	_taken[cell].append(Vector3(point.x,point.y,gap))

func _yards(center: Vector2, terrain: TerrainGrid, bounds: Rect2) -> Array[Dictionary]:
	# Open plots and back yards: clumps of trees on an uneven grid of their own.
	const STEP := 8.5
	const REACH := 118.0
	var result: Array[Dictionary] = []
	if world == null:
		return result
	var low := ((center-Vector2.ONE*REACH)/STEP).floor()
	for x in ceili(REACH*2.0/STEP):
		for y in ceili(REACH*2.0/STEP):
			var cell := Vector2i(int(low.x)+x,int(low.y)+y)
			var code := absi(hash(cell))
			if code%100 >= 58:
				continue
			var point := (Vector2(cell)+Vector2(float(code/100%80),float(code/8000%80))/80.0)*STEP
			var away := point.distance_to(center)
			if away < REACH and (not bounds.has_area() or bounds.has_point(point)) and not terrain.is_water(point):
				result.append({"point":point,"dist":away})
	result.sort_custom(func(a: Dictionary,b: Dictionary): return a["dist"] < b["dist"])
	return result

func plant_group(step: int, center: Vector2, roads: Array[Dictionary], buildings: Array, terrain: TerrainGrid, bounds: Rect2) -> void:
	# 0 islands, 1 roadsides, 2 yards.
	if step == 0:
		_clear_yard_models()
		_trees_set = 0
		_bushes_set = 0
		_near_set = [0,0,0,0,0,0]
		_far_set = [0,0,0,0,0,0]
		_taken.clear()
		tree_spots.clear()
		for post in lamp_spots:
			_take(Vector2(post.x,post.z),4.0)
		if _shelter.visible:
			_take(Vector2(_shelter.position.x,_shelter.position.z),5.0)
	var group: Array[Dictionary] = _planting() if step == 0 else (_verge() if step == 1 else _yards(center,terrain,bounds))
	# Low graphics keeps the avenue planting and thins out the rest.
	var most: int = [36,58,70][step] if low_graphics else [60,112,MAX_TREES][step]
	var gap: float = [9.0,8.0,6.0][step]
	for data: Dictionary in group:
		var point: Vector2 = data["point"]
		var code: int = absi(hash(Vector2i(point.round())))
		var base := Vector3(point.x,terrain.height_at(point)+(0.36 if step == 0 else 0.0),point.y)
		# One planting scheme per 180 m of city, so an avenue reads as designed and the next one differs.
		var scheme: Dictionary = SCHEMES[absi(hash(Vector2i((point/180.0).floor())))%SCHEMES.size()]
		var shaded := world != null and world.network().under_flyover(point)
		if step == 0 and float(data["gap"]) > 1.65 and (code%9 == 0 if shaded else code%4 != 0):
			var side: Vector2 = data["side"]
			var wide: float = float(data["gap"])*0.5-0.65
			for row: float in ([0.0] if wide < 0.7 else [-1.0,1.0]):
				_plant_bush(base+Vector3(side.x,0,side.y)*row*minf(wide*0.62,1.7),scheme,code+int(row)*17,shaded)
		if shaded:
			continue # keep large trees and collision clear of the elevated deck
		if _trees_set >= most:
			if step > 0 or _bushes_set >= MAX_BUSHES:
				break
			continue
		if not _spaced(point,gap) or not _clear(point,roads,buildings,[0.35,0.65,3.6][step]) or _overhangs(point,buildings):
			if step == 2 and code%3 == 0 and _clear(point,roads,buildings,2.6):
				_plant_bush(base,scheme,code)
			continue
		# A spreading crown fits an open yard, never a median or narrow pavement.
		if step == 2 and _banyan_count < (1 if low_graphics else 3) and code%5 == 0 and _spaced(point,8.0) and _banyan_fits(point,terrain):
			_take(point,8.0)
			_plant_banyan(base,code)
			continue
		_take(point,gap)
		if step == 2 and code%3 == 1 and _yard_count < (2 if low_graphics else 6):
			_plant_yard_tree(base,code)
		else:
			_plant_tree(step,base,scheme,code,float(data["dist"]))
	if step == 2:
		for i in MAX_TREES:
			if i >= _trees_set:
				_disable_solid(i)
		for i in MAX_LIGHTS:
			if i >= _lit:
				_disable_solid(MAX_TREES+i)
		_shine(center)
	for shape in SHAPE_COUNT:
		_woods[shape].visible_instance_count = _near_set[shape]+_far_set[shape]
		_crowns[shape].visible_instance_count = _near_set[shape]
		_far_crowns[shape].visible_instance_count = _far_set[shape]
	_bushes.visible_instance_count = _bushes_set

func _banyan_fits(point: Vector2, terrain: TerrainGrid) -> bool:
	var level := terrain.height_at(point)
	for i in 10:
		var rim := point+Vector2.from_angle(i*TAU/10.0)*4.0
		if terrain.is_water(rim) or absf(terrain.height_at(rim)-level) > 0.45 or not world.is_open(rim,1.7):
			return false
		for road: RoadNetwork.Road in world.network().near(rim):
			if Geometry2D.get_closest_point_to_segment(rim,road.a,road.b).distance_to(rim) < road.half+1.0:
				return false
	return true

func _plant_yard_tree(base: Vector3, code: int) -> void:
	if _yard_count == _yard_models.size():
		var model := YARD_TREES.instantiate() as Node3D
		add_child(model)
		_yard_models.append(model)
	var tree := _yard_models[_yard_count]
	tree.position = base
	tree.rotation.y = float(code%628)*0.01
	for mesh: MeshInstance3D in tree.find_children("*","MeshInstance3D",true,false):
		mesh.visible = mesh.name == ("verge_0" if code%2 == 0 else "verge_1")
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tree.show()
	_yard_count += 1
	tree_spots.append(base)
	_place_solid(_trees_set,base)
	_trees_set += 1

func _plant_banyan(base: Vector3, code: int) -> void:
	if _banyan_count == _banyans.size():
		var model := BANYAN.instantiate() as Node3D
		add_child(model)
		_banyans.append(model)
	var tree := _banyans[_banyan_count]
	tree.position = base
	tree.rotation.y = float(code%628)*0.01
	tree.show()
	_banyan_count += 1
	tree_spots.append(base)
	_place_solid(_trees_set,base)
	_trees_set += 1

func _plant_bush(base: Vector3, scheme: Dictionary, code: int, shaded: bool = false) -> void:
	if _bushes_set >= MAX_BUSHES:
		return
	var plant: Array = scheme["bushes"][absi(code/3)%scheme["bushes"].size()]
	var spread := Basis(Vector3.UP,float(absi(code)%62)*0.1).scaled(Vector3(1.0,0.85+float(absi(code)%4)*0.12,1.0)*(0.85+float(absi(code)%5)*0.09))
	if shaded:
		spread = spread.scaled(Vector3(0.68,0.42,0.68))
	_bushes.set_instance_transform(_bushes_set,Transform3D(spread,base+Vector3.UP*(0.14 if shaded else 0.3)))
	_bushes.set_instance_color(_bushes_set,(plant[0] as Color).lerp(Color(0.73,0.77,0.63),0.78))
	_bushes.set_instance_custom_data(_bushes_set,_flowering((plant[1] as Color).lerp(Color("#aa987d"),0.30),float(plant[2])*0.33,float(plant[3])*0.33))
	_bushes_set += 1

func _plant_tree(step: int, base: Vector3, scheme: Dictionary, code: int, away: float) -> void:
	var kinds: Array = scheme["trees"]
	var tree: Array = kinds[(code/7)%kinds.size()]
	if step > 0 and code%3 != 1:
		# Footpaths and yards keep more of the ordinary shade trees, with a palm here and there.
		tree = [Shape.PALM if step == 2 and code%11 < 2 else Shape.BROAD,LILAC,0.0,0.0]
	var shape: int = tree[0]
	# Keep an avenue coherent without repeating the same crown down the entire block.
	if step > 0 and shape != Shape.PALM:
		shape = [shape,Shape.LEANING,Shape.LAYERED,Shape.UMBRELLA,Shape.BROAD,Shape.BROAD,Shape.LEANING,Shape.COLUMN][posmod(code/19,8)]
	if shape == Shape.PALM and code%4 != 0:
		shape = Shape.UMBRELLA if step == 0 else Shape.BROAD
	var size: float = ([0.72,0.88,0.92][step] as float)+float(code%40)/([110.0,100.0,80.0][step] as float)
	if shape == Shape.PALM or shape == Shape.COLUMN:
		size = 0.9+float(code%30)/110.0
	var turn := Basis(Vector3.UP,float(code%628)*0.01).scaled(Vector3(size*(0.85+float(code%7)*0.055),size*(0.90+float(code%9)*0.045),size*(0.86+float(code%5)*0.07)))
	_woods[shape].set_instance_transform(_near_set[shape]+_far_set[shape],Transform3D(turn,base))
	# Full crowns close by, lighter ones where nobody can count the leaves.
	var close: bool = away < FULL_CROWN
	var crowns: MultiMesh = _crowns[shape] if close else _far_crowns[shape]
	var slot: int = _near_set[shape] if close else _far_set[shape]
	crowns.set_instance_transform(slot,Transform3D(turn,base+turn*Vector3([0.0,0.0,0.0,0.18,0.0,0.0][shape],[4.35,4.2,4.0,6.4,4.35,4.45][shape],0.0)))
	crowns.set_instance_color(slot,_greens[code%_greens.size()])
	crowns.set_instance_custom_data(slot,_flowering((tree[1] as Color).lerp(Color("#c3a9a3"),0.23),float(tree[2])*0.34*(0.75+float(code%6)*0.08),float(tree[3])*0.35))
	if close:
		_near_set[shape] += 1
	else:
		_far_set[shape] += 1
	tree_spots.append(base)
	_place_solid(_trees_set,base)
	_trees_set += 1

func _verge() -> Array[Dictionary]:
	# Roadsides exclude the islands, which get their own evenly spaced planting.
	var verge: Array[Dictionary] = []
	for data in _candidates:
		if not _on_island(data["point"]):
			verge.append(data)
	_candidates = []
	return verge

func _planting() -> Array[Dictionary]:
	var planting: Array[Dictionary] = []
	for island in _islands:
		var a: Vector2 = island["a"]
		var b: Vector2 = island["b"]
		if float(island["gap"]) <= 1.0 or ((a+b)*0.5).distance_to(_center) > 185.0:
			continue
		var pieces := maxi(1,roundi(a.distance_to(b)/1.6))
		for i in pieces:
			var middle := a.lerp(b,(float(i)+0.5)/pieces)
			planting.append({"point":middle,"dist":middle.distance_to(_center),"side":(b-a).normalized().orthogonal(),"gap":island["gap"]})
	planting.sort_custom(func(a: Dictionary,b: Dictionary): return a["dist"] < b["dist"])
	return planting

static func _flowering(tone: Color, summer: float, in_winter: float) -> Color:
	# The shader reads the fraction in summer and the whole tenths in winter.
	return Color(tone.r,tone.g,tone.b,minf(summer,1.0)*0.9+floorf(in_winter*10.0))

func set_dark(value: float) -> void:
	_dark = value
	if _bulbs == null:
		return
	_bulbs.emission_energy_multiplier = 2.6*value
	for lamp in _lamps:
		lamp.light_energy = 3.2*value
		lamp.visible = value > 0.1 and not low_graphics and lamp.get_meta("used",false)

func _shine(center: Vector2) -> void:
	# Lamps were placed nearest first within each group; light the closest ones.
	var order: Array = []
	for i in _pools.visible_instance_count:
		var at := _halos.get_instance_transform(i).origin
		order.append([Vector2(at.x,at.z).distance_squared_to(center),at])
	order.sort_custom(func(a: Array,b: Array): return a[0] < b[0])
	for i in _lamps.size():
		_lamps[i].set_meta("used",i < order.size())
		if i < order.size():
			_lamps[i].position = order[i][1]-Vector3.UP*0.1
	set_dark(_dark)

var _shine_wait: float = 0.0
func follow(center: Vector2, delta: float) -> void:
	_shine_wait -= delta
	if _dark > 0.1 and _shine_wait <= 0.0:
		_shine_wait = 0.5
		_shine(center)

func _place_lights(center: Vector2, roads: Array[Dictionary], buildings: Array, terrain: TerrainGrid, bounds: Rect2, islands: Array[Dictionary]) -> int:
	# A lamp every 25 m or so: twin arms on islands, single arms over the kerb elsewhere.
	# Candidates compete by a fixed number of their own, so a lamp stays put as the player moves on.
	var options: Array = []
	for island in islands:
		var a: Vector2 = island["a"]
		var b: Vector2 = island["b"]
		if float(island["gap"]) < 0.9 or ((a+b)*0.5).distance_to(center) > 180.0:
			continue
		for i in maxi(1,roundi(a.distance_to(b)/3.0)):
			var point := a.lerp(b,(float(i)+0.5)/maxi(1,roundi(a.distance_to(b)/3.0)))
			options.append([-1.0e9+absi(hash(Vector2i((point*2.0).round())))%100000,point,(b-a).normalized().orthogonal(),true])
	for road in roads:
		if road["class"] not in ["trunk","primary","secondary","tertiary","residential","unclassified","living_street"] or road.get("bridge",false):
			continue
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		if a.distance_to(b) < 5.0 or Geometry2D.get_closest_point_to_segment(center,a,b).distance_to(center) > 170.0:
			continue
		if not road.has("lamp_samples"):
			var lamps: Array = []
			var side := (b-a).normalized().orthogonal()
			var pieces := maxi(1,roundi(a.distance_to(b)/8.0))
			for i in pieces:
				for turn: float in [1.0,-1.0]:
					var point := a.lerp(b,(float(i)+0.5)/pieces)+side*turn*(float(road["width"])*0.5+0.75)
					if not bounds.has_area() or bounds.has_point(point):
						lamps.append([float(absi(hash(Vector2i((point*2.0).round())))%100000),point,-side*turn,false])
			road["lamp_samples"] = lamps
		options.append_array(road["lamp_samples"])
	options.sort_custom(func(p: Array,q: Array): return p[0] < q[0])
	var chosen: Array = []
	var cells: Dictionary = {}
	for option: Array in options:
		var point: Vector2 = option[1]
		if point.distance_to(center) > 170.0:
			continue
		var cell := Vector2i((point/LAMP_GAP).floor())
		var crowded: bool = false
		for dx in [-1,0,1]:
			for dy in [-1,0,1]:
				for other: Vector2 in cells.get(cell+Vector2i(dx,dy),[]):
					crowded = crowded or other.distance_to(point) < LAMP_GAP
		if crowded or terrain.is_water(point) or (not option[3] and _on_island(point)) or not _clear(point,roads,buildings,0.35):
			continue
		if _shelter.visible and point.distance_to(Vector2(_shelter.position.x,_shelter.position.z)) < 4.0:
			continue
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(point)
		chosen.append(option)
	chosen.sort_custom(func(p: Array,q: Array): return p[1].distance_squared_to(center) < q[1].distance_squared_to(center))
	lamp_spots.clear()
	var singles: int = 0
	var twins: int = 0
	var heads: int = 0
	for option: Array in chosen.slice(0,MAX_LIGHTS):
		var point: Vector2 = option[1]
		var out: Vector2 = option[2]
		var base := Vector3(point.x,terrain.height_at(point)+(0.36 if option[3] else 0.05),point.y)
		var stand := Transform3D(Basis(Vector3.UP,atan2(out.x,out.y)),base)
		if option[3]:
			_twins.set_instance_transform(twins,stand)
			twins += 1
		else:
			_poles.set_instance_transform(singles,stand)
			singles += 1
		for arm in (2 if option[3] else 1):
			var faced := stand if arm == 0 else stand*Transform3D(Basis(Vector3.UP,PI),Vector3.ZERO)
			_heads.set_instance_transform(heads,faced)
			var head := faced*Vector3(0,POST+0.08,ARM+0.26)
			_halos.set_instance_transform(heads,Transform3D(Basis.IDENTITY,head))
			_halos.set_instance_color(heads,Color("#ffd6a0"))
			var under := Vector2(head.x,head.z)
			_pools.set_instance_transform(heads,Transform3D(Basis.IDENTITY,Vector3(under.x,terrain.height_at(under)+0.24,under.y)))
			_pools.set_instance_color(heads,Color("#ffcf8f"))
			heads += 1
		_place_solid(MAX_TREES+lamp_spots.size(),base)
		lamp_spots.append(base)
	_poles.visible_instance_count = singles
	_twins.visible_instance_count = twins
	_heads.visible_instance_count = heads
	_pools.visible_instance_count = heads
	_halos.visible_instance_count = heads
	return lamp_spots.size()

func place_skips(center: Vector2, dumps: Array, terrain: TerrainGrid) -> void:
	dumps.sort_custom(func(a: Dictionary,b: Dictionary): return a["at"].distance_to(center) < b["at"].distance_to(center))
	for i in MAX_SKIPS:
		_skips[i].visible = i < dumps.size() and dumps[i]["at"].distance_to(center) < 200.0
		if _skips[i].visible:
			var at: Vector2 = dumps[i]["at"]
			_skips[i].position = Vector3(at.x,terrain.height_at(at)+0.02,at.y)
			_skips[i].rotation.y = float(dumps[i]["yaw"])

func posts() -> Array[Vector3]:
	# x, z and radius of everything round and solid beside the road.
	var result: Array[Vector3] = []
	for i in tree_spots.size():
		var spot := _solid_positions[i]
		result.append(Vector3(spot.x,spot.z,0.26))
	for i in lamp_spots.size():
		var spot := _solid_positions[MAX_TREES+i]
		result.append(Vector3(spot.x,spot.z,0.14))
	if _shelter.visible:
		var along := Vector2.from_angle(-_shelter.rotation.y)
		for step in [-2.2,-1.1,0.0,1.1,2.2]:
			var spot := Vector2(_shelter_solid.position.x,_shelter_solid.position.z)+along*float(step)
			result.append(Vector3(spot.x,spot.y,0.7))
	return result

func _place_solid(index: int, base: Vector3) -> void:
	_solid_positions[index] = base+Vector3.UP*1.5
	_solid_body.call_deferred("shape_owner_set_transform",_solid_owners[index],Transform3D(Basis.IDENTITY,_solid_positions[index]))
	_solid_body.call_deferred("shape_owner_set_disabled",_solid_owners[index],false)

func _disable_solid(index: int) -> void:
	_solid_body.call_deferred("shape_owner_set_disabled",_solid_owners[index],true)

func _overhangs(point: Vector2, buildings: Array) -> bool:
	# Keep crowns out of walls.
	if world != null:
		return not world.is_open(point,1.7)
	for polygon: PackedVector2Array in buildings:
		if polygon.is_empty() or polygon[0].distance_to(point) > 75.0:
			continue
		for i in polygon.size():
			if Geometry2D.get_closest_point_to_segment(point,polygon[i],polygon[(i+1)%polygon.size()]).distance_to(point) < 1.7:
				return true
	return false

func _index_islands(center: Vector2) -> void:
	_island_cells.clear()
	for island in _islands:
		var a: Vector2 = island["a"]
		var b: Vector2 = island["b"]
		if ((a+b)*0.5).distance_to(center) > 200.0+a.distance_to(b)*0.5:
			continue
		var reach := maxf(0.6,float(island["gap"])*0.5+0.3)
		var low := ((a.min(b)-Vector2.ONE*reach)/ISLAND_CELL).floor()
		var high := ((a.max(b)+Vector2.ONE*reach)/ISLAND_CELL).floor()
		for x in range(int(low.x),int(high.x)+1):
			for y in range(int(low.y),int(high.y)+1):
				var cell := Vector2i(x,y)
				if not _island_cells.has(cell):
					_island_cells[cell] = []
				_island_cells[cell].append([a,b,reach])

func _on_island(point: Vector2) -> bool:
	for island: Array in _island_cells.get(Vector2i((point/ISLAND_CELL).floor()),[]):
		if Geometry2D.get_closest_point_to_segment(point,island[0],island[1]).distance_to(point) < float(island[2]):
			return true
	return false

