extends SceneTree

# Seats the licensed pedestrian figures on the rickshaw and motorcycle: two-bone limbs reach the
# pedals, pegs, seat and grips. Writes static meshes, so traffic pays no skinning cost.
# godot --headless --path . --script res://tools/bake_riders.gd
const PEDAL_FRAMES: int = 8

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for i in PEDAL_FRAMES:
		var a := TAU*float(i)/PEDAL_FRAMES
		# Crank ends turn with the wheels: top goes forward (-Z).
		var left := Vector3(-0.135,0.31+cos(a+PI)*0.165+0.055,-0.42-sin(a+PI)*0.165)
		var right := Vector3(0.135,0.31+cos(a)*0.165+0.055,-0.42-sin(a)*0.165)
		_bake("puller_%d" % i,"walker_01",Vector3(0,0.99,-0.19),0.46,[left,right],[Vector3(-0.27,1.0,-0.55),Vector3(0.27,1.0,-0.55)],0.06)
	for who: String in ["walker_01","walker_07"]:
		_bake("fare_"+who.right(2),who,Vector3(0.0,0.90,0.50),-0.10,[Vector3(-0.12,0.58,0.02),Vector3(0.12,0.58,0.02)],[Vector3(-0.14,0.98,0.16),Vector3(0.14,0.98,0.16)],0.0)
	for who: String in ["walker_04"]:
		_bake("biker_"+who.right(2),who,Vector3(0,0.90,0.17),0.42,[Vector3(-0.17,0.39,0.05),Vector3(0.17,0.39,0.05)],[Vector3(-0.30,1.03,-0.27),Vector3(0.30,1.03,-0.27)],0.16)
	quit()

func _bake(label: String, who: String, seat: Vector3, lean: float, feet: Array, hands: Array, splay: float) -> void:
	var scene: Node3D = load("res://assets/people/%s.glb" % who).instantiate()
	var body := scene.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
	var skeleton := scene.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
	var rest: Dictionary = {}
	for b in skeleton.get_bone_count():
		rest[skeleton.get_bone_name(b)] = skeleton.get_bone_global_rest(b)
	# The figures face +Z in their file; traffic faces -Z.
	var turn := Transform3D(Basis(Vector3.UP,PI),Vector3.ZERO)
	for bone: String in rest:
		rest[bone] = turn*rest[bone]
	var pose: Dictionary = {}
	var tilt := Basis(Vector3.RIGHT,-lean)
	var hips: Vector3 = rest["pelvis"].origin
	var place := Transform3D(tilt,seat-tilt*hips)
	pose["pelvis"] = Transform3D(Basis(Vector3.RIGHT,-lean*0.3),seat-Basis(Vector3.RIGHT,-lean*0.3)*hips)*rest["pelvis"]
	pose["spine"] = place*rest["spine"]
	var neck: Vector3 = (place*rest["head"]).origin
	pose["head"] = Transform3D(Basis(Vector3.RIGHT,-lean*0.25)*rest["head"].basis,neck)
	for side: String in ["L","R"]:
		# After the half turn the rig's left limbs may sit on either side: go by position.
		var k := 0 if rest["thigh"+side].origin.x < 0.0 else 1
		var out := -1.0 if k == 0 else 1.0
		var hip: Vector3 = (pose["pelvis"]*rest["pelvis"].affine_inverse()*rest["thigh"+side]).origin
		var ankle: Vector3 = feet[k]+Vector3(0,0.075,0.05)
		_limb(pose,rest,"thigh"+side,"shin"+side,"foot"+side,hip,ankle,Vector3(out*(0.12+splay),0.55,-1.0))
		pose["foot"+side] = Transform3D(rest["foot"+side].basis,ankle)
		var shoulder: Vector3 = (place*rest["arm"+side]).origin
		_arm(pose,rest,side,shoulder,hands[k],Vector3(out*0.55,-0.8,0.25))
	var skin := body.skin
	var binds: Array[Transform3D] = []
	for b in skin.get_bind_count():
		var bone := String(skin.get_bind_name(b))
		if bone == "":
			bone = skeleton.get_bone_name(skin.get_bind_bone(b))
		binds.append(pose[bone]*skin.get_bind_pose(b) if pose.has(bone) else place)
	var source := body.mesh as ArrayMesh
	var baked := ArrayMesh.new()
	for surface in source.get_surface_count():
		var data := source.surface_get_arrays(surface)
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
		var bones: PackedInt32Array = data[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
		var each := bones.size()/points.size()
		for i in points.size():
			var at := Vector3.ZERO
			var facing := Vector3.ZERO
			var total: float = 0.0
			for j in each:
				var weight := weights[i*each+j]
				if weight > 0.0:
					var move := binds[bones[i*each+j]]
					at += move*points[i]*weight
					facing += move.basis*normals[i]*weight
					total += weight
			points[i] = at/maxf(total,0.0001)
			normals[i] = facing.normalized()
		var result := []
		result.resize(Mesh.ARRAY_MAX)
		result[Mesh.ARRAY_VERTEX] = points
		result[Mesh.ARRAY_NORMAL] = normals
		result[Mesh.ARRAY_TEX_UV] = data[Mesh.ARRAY_TEX_UV]
		result[Mesh.ARRAY_INDEX] = data[Mesh.ARRAY_INDEX]
		var material := StandardMaterial3D.new()
		material.albedo_texture = load("res://assets/traffic/riders/%s.jpg" % ("puller" if label.begins_with("puller") else label))
		material.roughness = 0.9
		var refined := ImporterMesh.new()
		refined.add_surface(Mesh.PRIMITIVE_TRIANGLES,result,[],{},material)
		refined.generate_lods(60.0,25.0,[])
		baked = refined.get_mesh()
	baked.set_meta("head",pose["head"].origin)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/traffic/riders"))
	print(label," head ",pose["head"].origin," box ",baked.get_aabb()," save ",ResourceSaver.save(baked,"res://assets/traffic/riders/%s.res" % label,ResourceSaver.FLAG_COMPRESS))
	scene.free()

func _aim(from: Vector3, to: Vector3, basis: Basis) -> Basis:
	return Basis(Quaternion(from.normalized(),to.normalized()))*basis

func _limb(pose: Dictionary, rest: Dictionary, upper: String, lower: String, tip: String, start: Vector3, goal: Vector3, hint: Vector3) -> void:
	var a: float = rest[upper].origin.distance_to(rest[lower].origin)
	var b: float = rest[lower].origin.distance_to(rest[tip].origin)
	var reach := goal-start
	var d := clampf(reach.length(),absf(a-b)+0.01,a+b-0.004)
	var way := reach.normalized()
	var side := (hint-way*hint.dot(way)).normalized()
	var x := (a*a-b*b+d*d)/(2.0*d)
	var joint := start+way*x+side*sqrt(maxf(0.0,a*a-x*x))
	var end := start+way*d
	pose[upper] = Transform3D(_aim(rest[lower].origin-rest[upper].origin,joint-start,rest[upper].basis),start)
	pose[lower] = Transform3D(_aim(rest[tip].origin-rest[lower].origin,end-joint,rest[lower].basis),joint)

func _arm(pose: Dictionary, rest: Dictionary, side: String, start: Vector3, goal: Vector3, hint: Vector3) -> void:
	# The rig stops at the forearm; the palm sits about as far again along it.
	var upper := "arm"+side
	var lower := "forearm"+side
	var wrist: Vector3 = rest[lower].origin+(rest[lower].origin-rest[upper].origin).normalized()*0.30
	rest["palm"] = Transform3D(Basis.IDENTITY,wrist)
	_limb(pose,rest,upper,lower,"palm",start,goal,hint)
