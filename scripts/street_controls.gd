class_name StreetControls
extends Node3D

# What stands at a signalled junction: lamps with a countdown at each stop line, the line itself and an officer
# at some. OSM gives junction positions; posts, timing and officers are simulated. Junctions runs the timing.
const MAX_POSTS := 40
const MAX_OFFICERS := 4
const RANGE := 150.0
const OFFICER := preload("res://assets/people/traffic_officer.glb")
var mapped: Array = []
var junctions: Junctions
# Incoming edge id -> {at, arm, edge, junction centre}.
var standing: Dictionary = {}
var _stream: WorldStream
var _queue: Array[String] = []
var _poles: MultiMeshInstance3D
var _lines: MultiMeshInstance3D
var _guards: Array[CollisionShape3D] = []
var _officers: Array[Node3D] = []
var _wait: float = 0.0

func _ready() -> void:
	_stream = get_parent() as WorldStream
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/signal.gdshader")
	_poles = _instances(_post_mesh(),material,true)
	var white := Geometry.material(Color("#d9d8cd"),0.9)
	var stripe := BoxMesh.new()
	stripe.size = Vector3(1,0.012,0.38)
	_lines = _instances(stripe,white,false)
	for i in MAX_POSTS:
		var solid := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var pole := CylinderShape3D.new()
		pole.radius = 0.14
		pole.height = 3.0
		shape.shape = pole
		shape.disabled = true
		solid.add_child(shape)
		add_child(solid)
		_guards.append(shape)
	for i in MAX_OFFICERS:
		_officers.append(_make_officer())

func _instances(mesh: Mesh, material: Material, custom: bool) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.use_custom_data = custom
	node.multimesh.use_colors = custom
	node.multimesh.mesh = mesh
	node.multimesh.instance_count = MAX_POSTS
	node.multimesh.visible_instance_count = 0
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

func _make_officer() -> Node3D:
	var officer := OFFICER.instantiate() as Node3D
	add_child(officer)
	var guard := StaticBody3D.new()
	var guard_shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.75
	guard_shape.shape = capsule
	guard_shape.position.y = 0.9
	guard_shape.disabled = true
	guard.add_child(guard_shape)
	officer.add_child(guard)
	officer.visibility_changed.connect(func(): guard_shape.set_deferred("disabled",not officer.visible))
	officer.hide()
	for node in officer.find_children("*","AnimationPlayer",true,false):
		var player := node as AnimationPlayer
		if player.has_animation("DirectTraffic"):
			player.get_animation("DirectTraffic").loop_mode = Animation.LOOP_LINEAR
			player.play("DirectTraffic")
	return officer

static func _post_mesh() -> ArrayMesh:
	# Local frame: +z faces the drivers, +x points over the road. Everything above 3.3 m belongs to the arm.
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := Color("#8b9089")
	var black := Color("#191b1a")
	_tube(tool,Vector3(0,0,0),Vector3(0,0.34,0),0.15,0.14,Color("#a7a598"),0.0)
	_tube(tool,Vector3(0,0.34,0),Vector3(0,3.3,0),0.075,0.066,steel,0.0)
	for i in 4:
		_tube(tool,Vector3(0,0.42+i*0.22,0),Vector3(0,0.64+i*0.22,0),0.079,0.079,Color("#d8a92a") if i%2 == 0 else black,0.0)
	_tube(tool,Vector3(0,3.3,0),Vector3(0,5.5,0),0.066,0.055,steel,3.0)
	_tube(tool,Vector3(0,5.32,0),Vector3(1,5.42,0),0.045,0.036,steel,1.0)
	_head(tool,Vector3(0,2.42,0.13),0.0,black)
	_head(tool,Vector3(-0.1,5.0,0.12),2.0,black)
	tool.index()
	return tool.commit()

static func _head(tool: SurfaceTool, at: Vector3, follow: float, black: Color) -> void:
	# Housing with three lenses under visors, countdown window on top.
	_block(tool,at,Vector3(0.34,0.98,0.17),black,follow)
	_block(tool,at-Vector3(0,0,0.075),Vector3(0.46,1.10,0.02),black.lightened(0.06),follow)
	_block(tool,at+Vector3(0,0.76,0),Vector3(0.50,0.38,0.14),black,follow)
	_window(tool,at+Vector3(0,0.76,0.073),Vector2(0.43,0.31),follow)
	for i in 3:
		var middle := at+Vector3(0,0.31-i*0.31,0.088)
		_lens(tool,middle,0.115,float(i+1),follow)
		# Visor: an open hood over the upper part of the lens.
		var before := Vector3.ZERO
		for k in 9:
			var angle := lerpf(-0.12,PI+0.12,k/8.0)
			var rim := middle+Vector3(cos(angle),sin(angle),0)*0.13
			if k > 0:
				var deep := Vector3(0,0,0.17)
				for side in 2:
					var a := before if side == 0 else rim
					var b := rim if side == 0 else before
					_face(tool,[a,b,b+deep-Vector3(0,0,0.07)*float(b.y < middle.y),a+deep-Vector3(0,0,0.07)*float(a.y < middle.y)],black,0.0,follow)
			before = rim

static func _face(tool: SurfaceTool, corners: Array, tint: Color, part: float, follow: float) -> void:
	var normal: Vector3 = (Vector3(corners[2])-Vector3(corners[0])).cross(Vector3(corners[1])-Vector3(corners[0])).normalized()
	var uvs := [Vector2(0,1),Vector2(0,0),Vector2(1,0),Vector2(1,1)]
	for i: int in [0,1,2,0,2,3]:
		tool.set_normal(normal)
		tool.set_color(tint)
		tool.set_uv(uvs[i])
		tool.set_uv2(Vector2(part,follow))
		tool.add_vertex(corners[i])

static func _window(tool: SurfaceTool, at: Vector3, size: Vector2, follow: float) -> void:
	var x := size.x*0.5
	var y := size.y*0.5
	_face(tool,[at+Vector3(-x,-y,0),at+Vector3(-x,y,0),at+Vector3(x,y,0),at+Vector3(x,-y,0)],Color.BLACK,4.0,follow)

static func _block(tool: SurfaceTool, at: Vector3, size: Vector3, tint: Color, follow: float) -> void:
	for axis in 3:
		for sign_: float in [-1.0,1.0]:
			var out := Vector3.ZERO
			out[axis] = sign_
			var u := Vector3.ZERO
			u[(axis+1)%3] = 1.0
			var v := out.cross(u)
			var c := at+out*size*0.5
			u *= size*0.5
			v *= size*0.5
			_face(tool,[c-u-v,c-u+v,c+u+v,c+u-v],tint,0.0,follow)

static func _tube(tool: SurfaceTool, from: Vector3, to: Vector3, r0: float, r1: float, tint: Color, follow: float) -> void:
	var way := (to-from).normalized()
	var u := way.cross(Vector3.FORWARD).normalized()
	var v := way.cross(u)
	for i in 10:
		var points: Array[Vector3] = []
		var normals: Array[Vector3] = []
		for k in [i,i+1]:
			var out: Vector3 = u*cos(TAU*k/10.0)+v*sin(TAU*k/10.0)
			points.append(from+out*r0)
			points.append(to+out*r1)
			normals.append(out)
			normals.append(out)
		for k: int in [0,1,2,2,1,3]:
			tool.set_normal(normals[k])
			tool.set_color(tint)
			tool.set_uv(Vector2.ZERO)
			tool.set_uv2(Vector2(0,follow))
			tool.add_vertex(points[k])

static func _lens(tool: SurfaceTool, at: Vector3, radius: float, part: float, follow: float) -> void:
	for i in 16:
		for rim: Vector2 in [Vector2.ZERO,Vector2.from_angle(TAU*(i+1)/16.0),Vector2.from_angle(TAU*i/16.0)]:
			tool.set_normal(Vector3.BACK)
			tool.set_color(Color.BLACK)
			tool.set_uv(rim*0.5+Vector2(0.5,0.5))
			tool.set_uv2(Vector2(part,follow))
			tool.add_vertex(at+Vector3(rim.x,rim.y,0)*radius+Vector3(0,0,0.0 if rim != Vector2.ZERO else 0.018))

func open(directory: String) -> void:
	mapped.clear()
	_clear()
	var path := directory.path_join("street_controls.json")
	if FileAccess.file_exists(path):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Dictionary:
			mapped = data.get("signals",[])

func _clear() -> void:
	standing.clear()
	_queue.clear()
	if _poles != null:
		_show_posts()

func survey(center: Vector2) -> void:
	# Look for signalled approaches round here. The street graph may have changed; posts that still apply stay.
	if junctions == null:
		return
	var graph := junctions.traffic
	var kept: Dictionary = {}
	for id: String in standing:
		if graph.edges.has(id) and Vector2(standing[id]["line"]).distance_to(center) < RANGE+30.0:
			kept[id] = standing[id]
	var changed := kept.size() != standing.size()
	standing = kept
	_queue.clear()
	for id: String in graph.edges:
		var edge: Dictionary = graph.edges[id]
		if not standing.has(id) and Vector2(edge["b"]).distance_to(center) < RANGE:
			_queue.append(id)
	_queue.sort_custom(func(a: String,b: String): return Vector2(graph.edges[a]["b"]).distance_squared_to(center) > Vector2(graph.edges[b]["b"]).distance_squared_to(center))
	if changed:
		_show_posts()

func _inspect(id: String) -> bool:
	var graph := junctions.traffic
	if not graph.edges.has(id) or standing.size() >= MAX_POSTS:
		return false
	var edge: Dictionary = graph.edges[id]
	var junction := junctions.at(edge["end"])
	if junction == null or not junction.signalled or junction.nodes.has(edge["start"]):
		return false
	var way := (Vector2(edge["b"])-Vector2(edge["a"])).normalized()
	var half: float = float(edge["width"])*0.5
	var line: Vector2 = Vector2(edge["b"])-way*junctions.setback(edge)
	var kerb := way.orthogonal()
	var spot := Vector2.INF
	var hand: float = 1.0
	var others := _stream.fixtures()
	# Beside the line on the drivers' own side, a little before or behind it when something is in the way.
	for clear: float in [0.3,0.05]:
		for side: float in ([1.0,-1.0] if edge["one_way"] else [1.0]):
			for out: float in [0.55,0.9,1.4]:
				for along: float in [0.0,1.2,-1.2,2.4,-2.4,-4.0,3.6]:
					var trial := line+kerb*side*(half+out)+way*along
					if not spot.is_finite() and not _on_road(trial,0.22) and _stream.is_open(trial,clear) and not others.any(func(post: Vector3): return Vector2(post.x,post.y).distance_to(trial) < 0.7+post.z):
						spot = trial
						hand = side
	if not spot.is_finite():
		return false
	var own: float = half*2.0 if edge["one_way"] else half
	standing[id] = {"at":spot,"line":line,"way":way,"hand":hand,"arm":clampf(own*0.62+0.6,2.2,5.0) if float(edge["width"]) >= 6.0 else 0.0,
		"from":-kerb*(half if edge["one_way"] else 0.0),"to":kerb*half,"officer":posmod(String(edge["end"]).hash(),3) == 0 and edge["busy"]}
	return true

func _on_road(point: Vector2, clearance: float) -> bool:
	for road: RoadNetwork.Road in _stream.network().near(point):
		if Geometry2D.get_closest_point_to_segment(point,road.a,road.b).distance_to(point) < road.half+clearance:
			return true
	return false

func _show_posts() -> void:
	var i: int = 0
	var officers: int = 0
	for id: String in standing:
		var post: Dictionary = standing[id]
		var at: Vector2 = post["at"]
		var way: Vector2 = post["way"]
		var ground := _stream.surface_near(at)
		var right_hand := -way.orthogonal()
		# On the right-hand kerb of a one-way street only the low lamps are used, without an arm.
		var basis_ := Basis(Vector3(right_hand.x,0,right_hand.y),Vector3.UP,Vector3(-way.x,0,-way.y))
		_poles.multimesh.set_instance_color(i,Color.WHITE)
		_poles.multimesh.set_instance_transform(i,Transform3D(basis_,Vector3(at.x,ground-0.05,at.y)))
		_poles.multimesh.set_instance_custom_data(i,Color(2,0,0,post["arm"] if post["hand"] > 0.0 else 0.0))
		_guards[i].position = Vector3(at.x,ground+1.5,at.y)
		_guards[i].set_deferred("disabled",false)
		var a: Vector2 = post["line"]+post["from"]*0.94
		var b: Vector2 = post["line"]+post["to"]*0.94
		var left := Vector3(a.x,_stream.surface_near(a)+0.022,a.y)
		var right := Vector3(b.x,_stream.surface_near(b)+0.022,b.y)
		var across := right-left
		var along := Vector3(way.x,0,way.y)
		_lines.multimesh.set_instance_transform(i,Transform3D(Basis(across,along.cross(across.normalized()),along),(left+right)*0.5))
		if post["officer"] and officers < MAX_OFFICERS:
			var stand: Vector2 = at-way*1.3
			if not _on_road(stand,0.3) and _stream.is_open(stand,0.3):
				_officers[officers].position = Vector3(stand.x,_stream.surface_near(stand),stand.y)
				_officers[officers].rotation.y = atan2(-way.x,-way.y)
				_officers[officers].show()
				officers += 1
		i += 1
	_poles.multimesh.visible_instance_count = i
	_lines.multimesh.visible_instance_count = i
	for k in range(i,MAX_POSTS):
		_guards[k].set_deferred("disabled",true)
	for k in range(officers,MAX_OFFICERS):
		_officers[k].hide()

func posts() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for post: Dictionary in standing.values():
		result.append(Vector3(post["at"].x,post["at"].y,0.3))
	for officer in _officers:
		if officer.visible:
			result.append(Vector3(officer.position.x,officer.position.z,0.3))
	return result

func pedestrians_may_cross(crossing: Dictionary) -> bool:
	# Walk while the signal holds the traffic that would drive over this zebra, with time left to get across.
	var a: Vector2 = crossing["a"]
	var b: Vector2 = crossing["b"]
	var middle := (a+b)*0.5
	var direction := (b-a).normalized().orthogonal()
	for id: String in standing:
		var post: Dictionary = standing[id]
		if Vector2(post["line"]).distance_to(middle) > 16.0 or absf(direction.dot(post["way"])) < 0.7:
			continue
		var edge: Dictionary = junctions.traffic.edges.get(id,{})
		var junction: Junctions.Junction = junctions.at(edge["end"]) if not edge.is_empty() else null
		if junction != null and (junctions.light(junction,id) != Junctions.RED or junctions.seconds(junction,id) < 4):
			return false
	return true

func _process(delta: float) -> void:
	if junctions == null or _stream == null:
		return
	var found: bool = false
	for i in mini(6,_queue.size()):
		found = _inspect(_queue.pop_back()) or found
	if found:
		_show_posts()
		if _stream.crowd() != null:
			_stream.crowd().keep_off(posts())
	_wait -= delta
	if (_wait > 0.0 and not found) or standing.is_empty():
		return
	_wait = 0.1
	var i: int = 0
	for id: String in standing:
		var edge: Dictionary = junctions.traffic.edges.get(id,{})
		var junction: Junctions.Junction = junctions.at(edge["end"]) if not edge.is_empty() else null
		if junction != null and junction.signalled:
			_poles.multimesh.set_instance_custom_data(i,Color(junctions.light(junction,id),mini(99,junctions.seconds(junction,id)),1.0,standing[id]["arm"] if standing[id]["hand"] > 0.0 else 0.0))
		i += 1
