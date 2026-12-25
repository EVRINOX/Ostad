extends SceneTree

# Seats the licensed pedestrian figures on the rickshaw and motorcycle: two-bone limbs reach the
# pedals, pegs, seat and grips. The rickshaw puller is dressed here in cloth modelled on the posed
# body: a checked lungi hung over both thighs, a gamcha laid on the shoulders or tied round the head,
# and sandals. Writes static meshes, so traffic pays no skinning cost.
# godot --headless --path . --script res://tools/bake_riders.gd
const PEDAL_FRAMES: int = 8
const SKIN := Color(0.50,0.300,0.215)
const FOLDER := "res://assets/traffic/riders/"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for i in PEDAL_FRAMES:
		var a := TAU*float(i)/PEDAL_FRAMES
		# Crank ends turn with the wheels: top goes forward (-Z).
		var left := Vector3(-0.135,0.31+cos(a+PI)*0.165+0.055,-0.42-sin(a+PI)*0.165)
		var right := Vector3(0.135,0.31+cos(a)*0.165+0.055,-0.42-sin(a)*0.165)
		_puller(i,[left,right])
	for who: String in ["walker_01","walker_07"]:
		var label := "fare_"+who.right(2)
		var figure := _seat(who,Vector3(0.0,0.90,0.50),-0.10,[Vector3(-0.12,0.58,0.02),Vector3(0.12,0.58,0.02)],[Vector3(-0.14,0.98,0.16),Vector3(0.14,0.98,0.16)],0.0)
		_store(label,[[_skinned(who,figure),_printed(label)]],figure)
	var figure := _seat("walker_04",Vector3(0,0.90,0.17),0.42,[Vector3(-0.17,0.39,0.05),Vector3(0.17,0.39,0.05)],[Vector3(-0.30,1.03,-0.27),Vector3(0.30,1.03,-0.27)],0.16)
	_store("biker_04",[[_skinned("walker_04",figure),_printed("biker_04")]],figure)
	quit()

func _printed(label: String) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load(FOLDER+label+".jpg")
	material.roughness = 0.9
	return material

func _plain(tint: Color, roughness: float = 0.8) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = roughness
	return material

func _open(who: String) -> Array:
	var scene: Node3D = load("res://assets/people/%s.glb" % who).instantiate()
	return [scene,scene.find_children("*","MeshInstance3D",true,false)[0],scene.find_children("*","Skeleton3D",true,false)[0]]

func _seat(who: String, seat: Vector3, lean: float, feet: Array, hands: Array, splay: float) -> Dictionary:
	var opened := _open(who)
	var skeleton: Skeleton3D = opened[2]
	var rest: Dictionary = {}
	# The figures face +Z in their file; traffic faces -Z.
	var turn := Transform3D(Basis(Vector3.UP,PI),Vector3.ZERO)
	for b in skeleton.get_bone_count():
		rest[skeleton.get_bone_name(b)] = turn*skeleton.get_bone_global_rest(b)
	var pose: Dictionary = {}
	var tilt := Basis(Vector3.RIGHT,-lean)
	var hips: Vector3 = rest["pelvis"].origin
	var place := Transform3D(tilt,seat-tilt*hips)
	pose["pelvis"] = Transform3D(Basis(Vector3.RIGHT,-lean*0.3),seat-Basis(Vector3.RIGHT,-lean*0.3)*hips)*rest["pelvis"]
	pose["spine"] = place*rest["spine"]
	var neck: Vector3 = (place*rest["head"]).origin
	pose["head"] = Transform3D(Basis(Vector3.RIGHT,-lean*0.25)*rest["head"].basis,neck)
	var sides: Array = ["",""]
	for side: String in ["L","R"]:
		# After the half turn the rig's left limbs may sit on either side: go by position.
		var k := 0 if rest["thigh"+side].origin.x < 0.0 else 1
		sides[k] = side
		var out := -1.0 if k == 0 else 1.0
		var hip: Vector3 = (pose["pelvis"]*rest["pelvis"].affine_inverse()*rest["thigh"+side]).origin
		var ankle: Vector3 = feet[k]+Vector3(0,0.075,0.05)
		_limb(pose,rest,"thigh"+side,"shin"+side,"foot"+side,hip,ankle,Vector3(out*(0.12+splay),0.55,-1.0))
		pose["foot"+side] = Transform3D(rest["foot"+side].basis,ankle)
		var shoulder: Vector3 = (place*rest["arm"+side]).origin
		_arm(pose,rest,side,shoulder,hands[k],Vector3(out*(0.32 if splay == 0.06 else 0.55),-0.8,0.25),0.30 if splay == 0.06 else 0.30)
	opened[0].free()
	return {"pose":pose,"place":place,"tilt":tilt,"sides":sides}

func _skinned(who: String, figure: Dictionary, wanted: Array = [], slim: Dictionary = {}, keep := Callable()) -> Array:
	# Surface arrays of the posed figure, limited to triangles led by the wanted bones. slim: bone -> girth.
	var opened := _open(who)
	var body: MeshInstance3D = opened[1]
	var skeleton: Skeleton3D = opened[2]
	var pose: Dictionary = figure["pose"]
	var binds: Array[Transform3D] = []
	var names: Array[String] = []
	for b in body.skin.get_bind_count():
		var bone := String(body.skin.get_bind_name(b))
		if bone == "":
			bone = skeleton.get_bone_name(body.skin.get_bind_bone(b))
		names.append(bone)
		binds.append(pose[bone]*body.skin.get_bind_pose(b) if pose.has(bone) else figure["place"])
	var data := body.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = data[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
	var each := bones.size()/points.size()
	var lead: Array[String] = []
	for i in points.size():
		var at := Vector3.ZERO
		var facing := Vector3.ZERO
		var total: float = 0.0
		var heaviest: float = 0.0
		var leader := ""
		for j in each:
			var weight := weights[i*each+j]
			if weight > 0.0:
				var move := binds[bones[i*each+j]]
				at += move*points[i]*weight
				facing += move.basis*normals[i]*weight
				total += weight
				if weight > heaviest:
					heaviest = weight
					leader = names[bones[i*each+j]]
		at /= maxf(total,0.0001)
		lead.append(leader)
		if slim.has(leader):
			var bone: String = leader
			var end: String = slim[bone][1]
			var from: Vector3 = pose[bone].origin
			var axis: Vector3 = pose[end].origin-from if pose.has(end) else at-from
			var middle := from+axis*clampf((at-from).dot(axis)/axis.length_squared(),0.0,1.0)
			at = middle+(at-middle)*float(slim[bone][0])
		points[i] = at
		normals[i] = facing.normalized()
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	if not wanted.is_empty():
		var kept := PackedInt32Array()
		for t in range(0,indices.size(),3):
			var votes: int = 0
			for k in 3:
				votes += 1 if lead[indices[t+k]] in wanted else 0
			if votes >= 2 and (not keep.is_valid() or keep.call([points[indices[t]],points[indices[t+1]],points[indices[t+2]]],data[Mesh.ARRAY_TEX_UV][indices[t]],lead[indices[t]])):
				kept.append_array([indices[t],indices[t+1],indices[t+2]])
		indices = kept
	var result := []
	result.resize(Mesh.ARRAY_MAX)
	result[Mesh.ARRAY_VERTEX] = points
	result[Mesh.ARRAY_NORMAL] = normals
	result[Mesh.ARRAY_TEX_UV] = data[Mesh.ARRAY_TEX_UV]
	result[Mesh.ARRAY_INDEX] = indices
	opened[0].free()
	return _compact(result)

func _compact(data: Array) -> Array:
	var swap: Dictionary = {}
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i: int in data[Mesh.ARRAY_INDEX]:
		if not swap.has(i):
			swap[i] = points.size()
			points.append(data[Mesh.ARRAY_VERTEX][i])
			normals.append(data[Mesh.ARRAY_NORMAL][i])
			uvs.append(data[Mesh.ARRAY_TEX_UV][i])
		indices.append(swap[i])
	var result := []
	result.resize(Mesh.ARRAY_MAX)
	result[Mesh.ARRAY_VERTEX] = points
	result[Mesh.ARRAY_NORMAL] = normals
	result[Mesh.ARRAY_TEX_UV] = uvs
	result[Mesh.ARRAY_INDEX] = indices
	return result

func _store(label: String, surfaces: Array, figure: Dictionary) -> void:
	var refined := ImporterMesh.new()
	for surface: Array in surfaces:
		refined.add_surface(Mesh.PRIMITIVE_TRIANGLES,surface[0],[],{},surface[1])
	refined.generate_lods(60.0,25.0,[])
	var baked := refined.get_mesh()
	if not figure.is_empty():
		baked.set_meta("head",figure["pose"]["head"].origin)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FOLDER))
	print(label," box ",baked.get_aabb()," save ",ResourceSaver.save(baked,FOLDER+label+".res",ResourceSaver.FLAG_COMPRESS))

func _puller(frame: int, feet: Array) -> void:
	var figure := _seat("walker_01",Vector3(0,0.99,-0.19),0.46,feet,[Vector3(-0.27,1.0,-0.55),Vector3(0.27,1.0,-0.55)],0.06)
	var pose: Dictionary = figure["pose"]
	var sides: Array = figure["sides"]
	# A bare head of hair from the second figure replaces the baseball cap; both share one rig.
	var other := _seat("walker_04",Vector3(0,0.99,-0.19),0.46,feet,[Vector3(-0.27,1.0,-0.55),Vector3(0.27,1.0,-0.55)],0.06)
	var move := Transform3D(Basis.IDENTITY,pose["head"].origin-other["pose"]["head"].origin)
	var throat: Vector3 = pose["head"].origin
	# Only the head itself from the second figure, only cotton and collar from the first.
	var head := _skinned("walker_04",other,["head"],{},func(corners: Array, uv: Vector2, _bone: String) -> bool:
		# Face and hair sit bottom left on that sheet; collar and tie do not.
		return uv.x < 0.42 and uv.y > 0.68 and corners.all(func(p: Vector3) -> bool:
			var q: Vector3 = move*p-throat
			return q.y > 0.052 and Vector2(q.x,q.z+0.02).length() < 0.15))
	for i in head[Mesh.ARRAY_VERTEX].size():
		head[Mesh.ARRAY_VERTEX][i] = move*head[Mesh.ARRAY_VERTEX][i]
	var shirt := _skinned("walker_01",figure,["spine","pelvis","armL","armR","head"],{},func(corners: Array, uv: Vector2, bone: String) -> bool:
		# Trousers fill the top left of that figure's sheet.
		if uv.y < 0.39 and uv.x < 0.45 and bone != "head":
			return false
		return bone != "head" or corners.all(func(p: Vector3) -> bool: return p.y < throat.y+0.045))
	var bare := _skinned("walker_01",figure,["forearmL","forearmR","shinL","shinR","footL","footR"],
		{"shinL":[0.74,"footL"],"shinR":[0.74,"footR"],"forearmL":[0.86,"none"],"forearmR":[0.86,"none"]})
	_join(bare,_neck(throat,figure["tilt"]))
	for side: String in ["L","R"]:
		_join(shirt,_cuff(pose["forearm"+side].origin,_grip(bare,pose["forearm"+side].origin)))
	var cloth := _lungi(pose,sides)
	var cotton := StandardMaterial3D.new()
	cotton.albedo_texture = load(FOLDER+"lungi_blue.jpg")
	cotton.roughness = 0.97
	cotton.metallic_specular = 0.1
	cotton.cull_mode = BaseMaterial3D.CULL_DISABLED
	_store("puller_%d" % frame,[[shirt,_printed("puller")],[cloth,cotton],[bare,_plain(SKIN)],[head,_printed("biker_04")],[_sandals(bare,pose,sides),_plain(Color("#2a211c"),0.95)]],figure)
	if frame > 0:
		return
	# The upper body holds still while pedalling, so one gamcha of each kind serves every frame.
	var weave := StandardMaterial3D.new()
	weave.albedo_texture = load(FOLDER+"gamcha.png")
	weave.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	weave.alpha_scissor_threshold = 0.5
	weave.roughness = 0.97
	weave.metallic_specular = 0.1
	weave.cull_mode = BaseMaterial3D.CULL_DISABLED
	var trunk := _solid([shirt])
	var skull := _solid([head])
	_store("gamcha_neck",[[_shawl(trunk,pose["head"].origin,figure["tilt"]),weave]],{})
	_store("gamcha_head",[[_headwrap(skull,pose["head"].origin),weave]],{})

func _join(into: Array, more: Array) -> void:
	var first: int = into[Mesh.ARRAY_VERTEX].size()
	for part: int in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV]:
		into[part].append_array(more[part])
	for i: int in more[Mesh.ARRAY_INDEX]:
		into[Mesh.ARRAY_INDEX].append(first+i)

func _grip(bare: Array, elbow: Vector3) -> Vector3:
	# Direction of the forearm: towards the middle of the skin around the hand.
	var total := Vector3.ZERO
	var count: int = 0
	for p: Vector3 in bare[Mesh.ARRAY_VERTEX]:
		if p.y > 0.8 and p.distance_to(elbow) < 0.42 and p.distance_to(elbow) > 0.2 and signf(p.x) == signf(elbow.x):
			total += p
			count += 1
	return (total/maxf(1.0,count)-elbow).normalized()

func _cuff(elbow: Vector3, along: Vector3) -> Array:
	# Sleeve rolled up over the forearm: a soft doubled band.
	var side := along.cross(Vector3.UP).normalized()
	var up := side.cross(along)
	var rows: Array = []
	var uvs: Array = []
	for step: Array in [[-0.045,0.050],[0.0,0.058],[0.05,0.060],[0.095,0.058],[0.112,0.054],[0.104,0.045]]:
		var row: Array[Vector3] = []
		var map: Array[Vector2] = []
		for c in 15:
			var a := TAU*float(c%14)/14.0
			var girth: float = step[1]*(1.0+0.05*sin(a*3.0+step[0]*40.0))
			row.append(elbow+along*float(step[0])+(side*cos(a)+up*sin(a))*girth)
			map.append(Vector2(0.62+0.05*sin(a),0.5+float(step[0])*0.6))
		rows.append(row)
		uvs.append(map)
	return _sheet(rows,uvs,true)

func _neck(throat: Vector3, tilt: Basis) -> Array:
	var rows: Array = []
	var uvs: Array = []
	for r in 5:
		var t := float(r)/4.0
		var row: Array[Vector3] = []
		var map: Array[Vector2] = []
		for c in 17:
			var a := TAU*float(c%16)/16.0
			var centre := throat+tilt*Vector3(0,-0.05,0.0)
			centre = centre.lerp(throat+Vector3(0,0.095,-0.004),t)
			row.append(centre+Vector3(sin(a)*lerpf(0.066,0.056,t),0,-cos(a)*lerpf(0.066,0.058,t)))
			map.append(Vector2.ZERO)
		rows.append(row)
		uvs.append(map)
	rows.reverse()
	return _sheet(rows,uvs,true)

func _solid(surfaces: Array) -> TriangleMesh:
	var mesh := ArrayMesh.new()
	for data: Array in surfaces:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	return mesh.generate_triangle_mesh()

func _sheet(rows: Array, uvs: Array, closed: bool) -> Array:
	# Smooth grid; a closed sheet repeats its first column so the weave can run on.
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var maps := PackedVector2Array()
	var indices := PackedInt32Array()
	var wide: int = rows[0].size()
	for r in rows.size():
		for c in wide:
			var across: Vector3
			if closed:
				across = rows[r][(c+1)%(wide-1)]-rows[r][(c-1+wide-1)%(wide-1)]
			else:
				across = rows[r][mini(c+1,wide-1)]-rows[r][maxi(c-1,0)]
			var down: Vector3 = rows[mini(r+1,rows.size()-1)][c]-rows[maxi(r-1,0)][c]
			points.append(rows[r][c])
			normals.append(down.cross(across).normalized())
			maps.append(uvs[r][c])
	for r in rows.size()-1:
		for c in wide-1:
			var i := r*wide+c
			indices.append_array([i,i+1,i+wide,i+1,i+wide+1,i+wide])
	var result := []
	result.resize(Mesh.ARRAY_MAX)
	result[Mesh.ARRAY_VERTEX] = points
	result[Mesh.ARRAY_NORMAL] = normals
	result[Mesh.ARRAY_TEX_UV] = maps
	result[Mesh.ARRAY_INDEX] = indices
	return result

func _lungi(pose: Dictionary, sides: Array) -> Array:
	# A tube of cloth: round the waist, over both thighs, hanging free just past the knees.
	const AROUND: int = 48
	var hip: Array[Vector3] = []
	var knee: Array[Vector3] = []
	var foot: Array[Vector3] = []
	for k in 2:
		hip.append(pose["thigh"+sides[k]].origin)
		knee.append(pose["shin"+sides[k]].origin)
		foot.append(pose["foot"+sides[k]].origin)
	var pelvis: Vector3 = pose["pelvis"].origin
	var sections: Array = []
	# Each section: left centre, right centre, facing, radius sideways, radius up and down.
	sections.append([pelvis+Vector3(-0.02,0.135,-0.055),pelvis+Vector3(0.02,0.135,-0.055),Vector3(0,-1,-0.25),0.165,0.142])
	sections.append([pelvis+Vector3(-0.04,0.06,-0.03),pelvis+Vector3(0.04,0.06,-0.03),Vector3(0,-0.9,-0.6),0.152,0.150])
	for t: float in [0.12,0.3,0.48,0.66,0.84,0.97]:
		var l := hip[0].lerp(knee[0],t)
		var r := hip[1].lerp(knee[1],t)
		var way := ((knee[0]-hip[0]).normalized()+(knee[1]-hip[1]).normalized()).normalized()
		sections.append([l,r,way,lerpf(0.118,0.080,t),lerpf(0.122,0.078,t)])
	for t: float in [0.05,0.11,0.17]:
		var ends: Array[Vector3] = []
		for k in 2:
			var shin := (foot[k]-knee[k]).normalized()
			ends.append(knee[k]+(shin*0.55+Vector3.DOWN*0.45).normalized()*t+Vector3(0,0,-0.012))
		sections.append([ends[0],ends[1],Vector3(0,-0.95,-0.12).normalized().lerp(Vector3(0,-0.6,-0.8),0.35-t),0.083+t*0.12,0.080+t*0.10])
	var rows: Array = []
	var uvs: Array = []
	var fall: float = 0.0
	for s in sections.size():
		var section: Array = sections[s]
		var way: Vector3 = section[2].normalized()
		var side := Vector3.RIGHT
		var under := way.cross(side).normalized()
		var row: Array[Vector3] = []
		var map: Array[Vector2] = []
		var loose := clampf(float(s-1)/(sections.size()-2),0.0,1.0)
		if s > 0:
			fall += ((section[0]+section[1])*0.5).distance_to((sections[s-1][0]+sections[s-1][1])*0.5)
		for c in AROUND+1:
			var a := TAU*float(c%AROUND)/AROUND
			var reach := cos(a)
			var centre: Vector3 = section[0].lerp(section[1],smoothstep(-0.75,0.75,reach))
			var p: Vector3 = centre+side*reach*float(section[3])+under*sin(a)*float(section[4])
			# Between the legs the cloth sinks into the lap and hangs underneath.
			var gap := pow(1.0-absf(reach),1.6)
			p += Vector3.DOWN*gap*loose*(0.045 if sin(a) < 0.0 else 0.030)
			# Folds run down from the waist knot and open out towards the hem.
			var fold := sin(a*9.0+1.3*sin(a*2.0)+loose*1.7)*0.6+sin(a*17.0+2.1-loose*2.3)*0.4
			p += (p-centre).normalized()*fold*lerpf(0.0035,0.0125,loose)
			row.append(p)
			map.append(Vector2(float(c)/AROUND*2.4,fall/0.42))
		if s == 0:
			# The tucked knot at the front.
			for c in AROUND+1:
				var a := TAU*float(c%AROUND)/AROUND
				row[c] += Vector3(0,0.012,-0.022)*exp(-pow(angle_difference(a,-PI*0.5)*4.5,2.0))
		rows.append(row)
		uvs.append(map)
	return _sheet(rows,uvs,true)

func _sandals(bare: Array, pose: Dictionary, sides: Array) -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var maps := PackedVector2Array()
	var indices := PackedInt32Array()
	for k in 2:
		var ankle: Vector3 = pose["foot"+sides[k]].origin
		# Measure this foot, then build the sole to it.
		var low := Vector3.INF
		var high := -Vector3.INF
		for p: Vector3 in bare[Mesh.ARRAY_VERTEX]:
			if p.y < ankle.y+0.0 and p.y > ankle.y-0.16 and absf(p.x-ankle.x) < 0.12 and absf(p.z-ankle.z) < 0.3:
				low = low.min(p)
				high = high.max(p)
		var sole := Vector3((low.x+high.x)*0.5,low.y-0.013,(low.z+high.z)*0.5)
		var half := Vector2((high.x-low.x)*0.5+0.007,(high.z-low.z)*0.5+0.009)
		var ring: Array[Vector2] = []
		for i in 16:
			var a := TAU*float(i)/16.0
			# Narrow waist, broad toe.
			ring.append(Vector2(cos(a)*half.x*(0.90-0.10*sin(a)),sin(a)*half.y))
		for level in 2:
			var start := points.size()
			for q in ring:
				points.append(sole+Vector3(q.x,0.018*level,q.y))
				normals.append(Vector3(q.x*18.0,0.6 if level == 1 else -0.6,q.y*4.0).normalized())
				maps.append(Vector2.ZERO)
			if level == 1:
				for i in 16:
					var j := (i+1)%16
					indices.append_array([start-16+i,start+i,start-16+j,start-16+j,start+i,start+j])
				for i in range(1,15):
					indices.append_array([start,start+i+1,start+i])
		# One broad strap over the instep.
		var strap := points.size()
		for i in 9:
			var a := PI*float(i)/8.0
			for z: float in [-half.y*0.52,-half.y*0.14]:
				var bow := Vector3(cos(a)*half.x*1.02,sin(a)*(0.066 if z < -half.y*0.3 else 0.088)+0.010,z)
				points.append(sole+bow)
				normals.append(Vector3(cos(a),sin(a),0).normalized())
				maps.append(Vector2.ZERO)
		for i in 8:
			var q := strap+i*2
			indices.append_array([q,q+2,q+1,q+1,q+2,q+3,q,q+1,q+2,q+1,q+3,q+2])
	var result := []
	result.resize(Mesh.ARRAY_MAX)
	result[Mesh.ARRAY_VERTEX] = points
	result[Mesh.ARRAY_NORMAL] = normals
	result[Mesh.ARRAY_TEX_UV] = maps
	result[Mesh.ARRAY_INDEX] = indices
	return result

func _lay(on: TriangleMesh, guess: Vector3, out: Vector3, lift: float) -> Vector3:
	# Drop the cloth onto the body along one direction.
	var hit := on.intersect_ray(guess+out*0.30,-out)
	if hit.is_empty() or hit["position"].distance_to(guess) > 0.24:
		return guess+out*lift
	return hit["position"]+out*lift

func _settle(rows: Array, passes: int) -> void:
	for pass_number in passes:
		var before: Array = rows.duplicate(true)
		for r in range(1,rows.size()-1):
			for c in rows[r].size():
				rows[r][c] = before[r][c]*0.5+(before[r-1][c]+before[r+1][c])*0.25

func _shawl(trunk: TriangleMesh, neck: Vector3, tilt: Basis) -> Array:
	# Down one side of the chest, round the back of the neck, down the other side.
	const ACROSS: int = 9
	var rows: Array = []
	var uvs: Array = []
	var outs: Array = []
	var steps: Array = []
	for i in 10:
		steps.append([-1.0,"chest",float(i)/9.0])
	for i in range(1,18):
		steps.append([0.0,"neck",float(i)/18.0])
	for i in 9:
		steps.append([1.0,"chest",1.0-float(i)/9.0])
	for n in steps.size():
		var step: Array = steps[n]
		var row: Array[Vector3] = []
		var ways: Array[Vector3] = []
		for c in ACROSS:
			var w := float(c)/(ACROSS-1)*2.0-1.0
			var guess: Vector3
			var out: Vector3
			if step[1] == "chest":
				var t: float = step[2]
				# The two ends hang to different lengths.
				var low: float = -0.42 if step[0] < 0.0 else -0.33
				var x: float = float(step[0])*lerpf(0.105,0.092,t)+w*float(step[0])*lerpf(0.058,0.046,t)
				guess = neck+tilt*Vector3(x,lerpf(low,-0.055,t),-0.12+0.04*t)
				out = tilt*Vector3(0.0,0.55*smoothstep(0.55,1.0,t),-1.0).normalized()
			else:
				# Angle from the front left round behind to the front right.
				var a := lerpf(-0.80,-TAU+0.80,step[2])
				var d := Vector3(sin(a),0.0,-cos(a))
				var behind := clampf(-cos(a)*0.5+0.5,0.0,1.0)
				guess = neck+tilt*(d*(0.098+0.040*w)+Vector3(0,-0.028+0.034*behind,0.012))
				out = tilt*(Vector3.UP*0.85+d*(0.35+0.35*behind)).normalized()
			var crease := sin(w*8.5+float(n)*0.22)*0.0055+cos(w*3.0)*0.004
			row.append(_lay(trunk,guess,out,0.016+crease))
			ways.append(out)
		rows.append(row)
		outs.append(ways)
	# Smoothing pulls cloth into the collar bones and the nape; lift it clear again.
	for round_number in 4:
		_settle(rows,2)
		for r in rows.size():
			for c in ACROSS:
				for way: Vector3 in [outs[r][c],(outs[r][c]+tilt*Vector3.UP).normalized()]:
					var hit := trunk.intersect_ray(rows[r][c]+way*0.25,-way)
					if not hit.is_empty() and (hit["position"]-rows[r][c]).dot(way) > -0.011:
						rows[r][c] = hit["position"]+way*0.012
	var run: float = 0.0
	var total: float = 0.0
	for r in range(1,rows.size()):
		total += rows[r][4].distance_to(rows[r-1][4])
	for r in rows.size():
		if r > 0:
			run += rows[r][4].distance_to(rows[r-1][4])
		var map: Array[Vector2] = []
		for c in ACROSS:
			map.append(Vector2(float(c)/(ACROSS-1)*0.98+0.01,clampf(run/total,0.002,0.998)))
		uvs.append(map)
	return _sheet(rows,uvs,false)

func _headwrap(skull: TriangleMesh, neck: Vector3) -> Array:
	# Rolled once round the head above the ears, tied behind with two short tails.
	const AROUND: int = 40
	const ROLL: int = 9
	var rows: Array = []
	var uvs: Array = []
	var middle := neck+Vector3(0,0.222,0.0)
	for r in ROLL:
		var t := float(r)/(ROLL-1)
		var row: Array[Vector3] = []
		var map: Array[Vector2] = []
		for c in AROUND+1:
			var a := TAU*float(c%AROUND)/AROUND
			var d := Vector3(sin(a),0.0,-cos(a))
			# Lower at the nape than on the forehead.
			var height := 0.016*cos(a)+lerpf(0.030,-0.030,t)
			var guess := middle+d*0.095+Vector3.UP*height
			var hit := skull.intersect_ray(middle+Vector3.UP*height+d*0.32,-d)
			var base: Vector3 = hit["position"] if not hit.is_empty() and hit["position"].distance_to(guess) < 0.07 else guess
			var bulge := sin(PI*t)*0.018+0.004
			# Twisted strands of the roll.
			bulge += sin(a*13.0+t*5.0)*0.0032*sin(PI*t)
			row.append(base+d*bulge)
			map.append(Vector2(0.15+t*0.6,float(c)/AROUND*0.7+0.15))
		rows.append(row)
		uvs.append(map)
	for r in ROLL:
		# Even out hair cards the rays struck.
		var smooth: Array[Vector3] = []
		for c in AROUND+1:
			smooth.append((rows[r][(c-1+AROUND)%AROUND]+rows[r][c%AROUND]*2.0+rows[r][(c+1)%AROUND])*0.25)
		rows[r] = smooth
	var band := _sheet(rows,uvs,true)
	var knot: Vector3 = rows[ROLL/2][AROUND/2]
	for tail: float in [-1.0,1.0]:
		var strip: Array = []
		var maps: Array = []
		for i in 7:
			var t := float(i)/6.0
			var line: Array[Vector3] = []
			var map: Array[Vector2] = []
			for c in 4:
				var w := float(c)/3.0*2.0-1.0
				line.append(knot+Vector3(tail*(0.006+0.030*t)+w*(0.010+0.022*t),0.004-0.150*t+0.012*sin(t*4.0)*tail,-0.004+0.022*sin(t*2.2)-absf(w)*0.004))
				map.append(Vector2(0.3+w*0.28,0.80+0.198*t))
			strip.append(line)
			maps.append(map)
		var hang := _sheet(strip,maps,false)
		var first: int = band[Mesh.ARRAY_VERTEX].size()
		band[Mesh.ARRAY_VERTEX].append_array(hang[Mesh.ARRAY_VERTEX])
		band[Mesh.ARRAY_NORMAL].append_array(hang[Mesh.ARRAY_NORMAL])
		band[Mesh.ARRAY_TEX_UV].append_array(hang[Mesh.ARRAY_TEX_UV])
		for i: int in hang[Mesh.ARRAY_INDEX]:
			band[Mesh.ARRAY_INDEX].append(first+i)
	return band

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

func _arm(pose: Dictionary, rest: Dictionary, side: String, start: Vector3, goal: Vector3, hint: Vector3, reach: float = 0.30) -> void:
	# The rig stops at the forearm; the palm sits about as far again along it.
	var upper := "arm"+side
	var lower := "forearm"+side
	var wrist: Vector3 = rest[lower].origin+(rest[lower].origin-rest[upper].origin).normalized()*reach
	rest["palm"] = Transform3D(Basis.IDENTITY,wrist)
	_limb(pose,rest,upper,lower,"palm",start,goal,hint)
