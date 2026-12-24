class_name StreetControls
extends Node3D

# Actual OSM junction positions; timings and officer assignments are simulated.
const MAX_CONTROLS := 8
const OFFICER := preload("res://assets/people/traffic_officer.glb")
var mapped: Array = []
var active: Array[Dictionary] = []
var clock: float = 0.0
var _posts: Array[Node3D] = []
var _officers: Array[Node3D] = []
var _mats: Array[StandardMaterial3D] = []

func _ready() -> void:
	for tint in [Color("#eb392b"),Color("#f5bb32"),Color("#37e76a")]:
		var mat := Geometry.material(tint,0.25)
		mat.emission_enabled = true
		mat.emission = tint
		mat.emission_energy_multiplier = 0.0
		_mats.append(mat)
	for i in MAX_CONTROLS:
		var post := Node3D.new()
		add_child(post)
		Geometry.box(post,Vector3(0,1.9,0),Vector3(.12,3.8,.12),Geometry.material(Color("#62645b")))
		Geometry.box(post,Vector3(0,3.35,0),Vector3(.36,.94,.24),Geometry.material(Color("#222723")))
		for k in 3:
			var bulb := MeshInstance3D.new()
			var mesh := SphereMesh.new()
			mesh.radius = .12
			mesh.height = .24
			mesh.radial_segments = 8
			mesh.rings = 4
			bulb.mesh = mesh
			bulb.scale.z = .36
			bulb.position = Vector3(0,3.64-float(k)*.29,.145)
			bulb.material_override = _mats[k].duplicate()
			post.add_child(bulb)
		var solid := StaticBody3D.new()
		var collision := CollisionShape3D.new()
		var pole := CylinderShape3D.new()
		pole.radius = 0.16
		pole.height = 3.0
		collision.shape = pole
		collision.position.y = 1.5
		collision.disabled = true
		solid.add_child(collision)
		post.add_child(solid)
		post.visibility_changed.connect(func(): collision.set_deferred("disabled",not post.visible))
		post.hide()
		_posts.append(post)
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
		_officers.append(officer)

func open(directory: String) -> void:
	active.clear()
	mapped.clear()
	clock = 0
	for node in _posts+_officers:
		node.hide()
	var path := directory.path_join("street_controls.json")
	if FileAccess.file_exists(path):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Dictionary:
			mapped = data.get("signals",[])

func refresh(center: Vector2,roads: Array[Dictionary], footprints: Array,terrain: TerrainGrid,scenery: StreetScenery) -> void:
	active.clear()
	for node in _posts+_officers:
		node.hide()
	var candidates: Array[Dictionary] = []
	for item in mapped:
		var point := Vector2(float(item["p"][0]),float(item["p"][1]))
		if point.distance_to(center)<180:
			candidates.append({"p":point,"id":String(item["ids"][0])})
	candidates.sort_custom(func(a: Dictionary,b: Dictionary): return a["p"].distance_to(center)<b["p"].distance_to(center))
	for item in candidates:
		if active.size()>=MAX_CONTROLS:
			break
		var point: Vector2 = item["p"]
		var best: float = INF
		var axis := Vector2.ZERO
		var width: float = 0
		for road in roads:
			if road["bridge"]:
				continue
			var a: Vector2 = road["a"]
			var b: Vector2 = road["b"]
			var dist := Geometry2D.get_closest_point_to_segment(point,a,b).distance_to(point)
			if dist<18 and dist-float(road["width"])*.4<best and a.distance_to(b)>2:
				best = dist-float(road["width"])*.4
				axis = (b-a).normalized()
				width = road["width"]
		if axis==Vector2.ZERO:
			continue
		var spot := Vector2.INF
		for side in [-1.0,1.0]:
			for along in [-5.0,5.0,-9.0,9.0,0.0]:
				var candidate: Vector2 = point+axis.orthogonal()*side*(width*.5+1.2)+axis*along
				if scenery._clear(candidate,roads,footprints,.25) and not terrain.is_water(candidate):
					spot=candidate
					break
			if spot.is_finite():
				break
		if not spot.is_finite():
			continue
		var slot := active.size()
		var post := _posts[slot]
		post.position=Vector3(spot.x,terrain.height_at(spot),spot.y)
		post.rotation.y=atan2(axis.x,axis.y)
		post.show()
		var officer_point := spot+axis*1.2
		var has_officer := posmod(String(item["id"]).hash(),3)==0 and scenery._clear(officer_point,roads,footprints,.35)
		if has_officer:
			var officer := _officers[slot]
			officer.position=Vector3(officer_point.x,terrain.height_at(officer_point)+.16,officer_point.y)
			officer.rotation.y=post.rotation.y
			officer.show()
		active.append({"point":point,"axis":axis,"offset":float(posmod(String(item["id"]).hash(),28)),"slot":slot,"officer":has_officer})

func phase(control: Dictionary,direction: Vector2) -> int:
	var t := fposmod(clock+float(control["offset"]),28.0)
	if absf(direction.dot(control["axis"]))<.707:
		t=fposmod(t+14,28.0)
	return 2 if t<10 else (1 if t<12 else 0)

func posts() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for node in _posts+_officers:
		if node.visible:
			result.append(Vector3(node.position.x,node.position.z,0.3))
	return result

func pedestrians_may_cross(crossing: Dictionary) -> bool:
	# Walk while the signal holds the traffic that would drive over this zebra.
	var middle: Vector2 = (crossing["a"]+crossing["b"])*0.5
	var direction: Vector2 = (crossing["b"]-crossing["a"]).normalized().orthogonal()
	for control in active:
		if control["point"].distance_to(middle) < 34.0:
			return phase(control,direction) == 0
	return true

func limit_speed(point: Vector2,direction: Vector2,speed: float,stop_gap: float=4.0) -> float:
	for control in active:
		var delta: Vector2 = control["point"]-point
		var ahead := delta.dot(direction)
		if ahead>0 and ahead<26 and absf(delta.dot(direction.orthogonal()))<7 and phase(control,direction)!=2:
			speed=minf(speed,sqrt(2.0*3.5*maxf(0.0,ahead-stop_gap)))
	return speed

func _process(delta: float) -> void:
	clock+=delta
	for control in active:
		var stage := phase(control,control["axis"])
		var post := _posts[int(control["slot"])]
		for k in 3:
			var bulb := post.get_child(k+2) as MeshInstance3D
			var mat := bulb.material_override as StandardMaterial3D
			mat.emission_energy_multiplier=2.4 if stage==k else 0.0
			mat.albedo_color=_mats[k].albedo_color if stage==k else _mats[k].albedo_color.darkened(.72)
