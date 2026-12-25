class_name Gait
extends RefCounted

# Human walk, run and standing cycles written onto the artist rig: heel strike, knee bend in
# swing, hip drop, counter-rotating shoulders and arms that hang instead of sticking out.
const KEYS: int = 24

static func _bump(phase: float, centre: float, width: float) -> float:
	var away := absf(phase-centre)
	away = minf(away,1.0-away)
	return exp(-0.5*(away/width)*(away/width))

static func build(model: Node, player: AnimationPlayer) -> AnimationLibrary:
	var skeleton := model.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
	var library := AnimationLibrary.new()
	var prefix := String(player.get_node(player.root_node).get_path_to(skeleton))
	# The rig's local axes come from the artist file, so measure which way each joint bends.
	var signs: Dictionary = {}
	for side in ["L","R"]:
		signs["thigh"+side] = _forward_sign(skeleton,"thigh"+side,"foot"+side)
		signs["shin"+side] = -_forward_sign(skeleton,"shin"+side,"foot"+side)
		signs["arm"+side] = _forward_sign(skeleton,"arm"+side,"forearm"+side)
		signs["forearm"+side] = signs["arm"+side]
	for style in ["Walk","Run","Idle"]:
		library.add_animation(style,_cycle(skeleton,prefix,style,signs))
	library.add_animation("Hail",_hail(skeleton,prefix,library.get_animation("Idle")))
	return library

static func _hail(skeleton: Skeleton3D, prefix: String, idle: Animation) -> Animation:
	# Stopping an auto: right arm up and out, forearm and hand beckoning, weight on the front foot.
	var clip := idle.duplicate(true) as Animation
	clip.length = 1.5
	for track in clip.get_track_count():
		for key in range(clip.track_get_key_count(track)-1,-1,-1):
			if clip.track_get_key_time(track,key) > 1.5:
				clip.track_remove_key(track,key)
	const STEPS: int = 30
	var side := "R" if skeleton.get_bone_global_rest(skeleton.find_bone("armR")).origin.x < 0.0 else "L"
	var arm := skeleton.find_bone("arm"+side)
	var fore := skeleton.find_bone("forearm"+side)
	var spine := skeleton.find_bone("spine")
	var tracks: Dictionary = {}
	for bone: String in ["arm"+side,"forearm"+side,"spine"]:
		clip.remove_track(clip.find_track(NodePath(prefix+":"+bone),Animation.TYPE_ROTATION_3D))
	# Removing shifts the numbers of later tracks, so add only once all three are gone.
	for bone: String in ["arm"+side,"forearm"+side,"spine"]:
		var track := clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track,NodePath(prefix+":"+bone))
		tracks[bone] = track
	var arm_rest := skeleton.get_bone_global_rest(arm)
	var fore_rest := skeleton.get_bone_global_rest(fore)
	var trunk := skeleton.get_bone_global_rest(skeleton.get_bone_parent(arm)).basis.get_rotation_quaternion()
	var reach := (fore_rest.origin-arm_rest.origin).normalized()
	for key in STEPS+1:
		var at := 1.5*float(key)/STEPS
		var t := TAU*float(key)/STEPS
		# Two beckoning sweeps, a breath apart, so it reads as calling and not as a machine.
		var sweep := sin(t*2.0)*(0.75+0.25*cos(t))
		# The figure faces +Z in its own file; its right hand is at -X.
		var upper := Vector3(-0.66-0.05*sweep,0.30+0.08*cos(t*2.0),0.62).normalized()
		var lower := Vector3(-0.24-0.42*sweep,0.95,0.34+0.18*sweep).normalized()
		var arm_pose := Quaternion(reach,upper)*arm_rest.basis.get_rotation_quaternion()
		# Bend on from the raised upper arm, so the elbow folds without twisting the sleeve.
		var fore_pose := Quaternion(upper,lower)*Quaternion(reach,upper)*fore_rest.basis.get_rotation_quaternion()
		clip.rotation_track_insert_key(tracks["arm"+side],at,(trunk.inverse()*arm_pose).normalized())
		clip.rotation_track_insert_key(tracks["forearm"+side],at,(arm_pose.inverse()*fore_pose).normalized())
		var rest := skeleton.get_bone_rest(spine).basis.get_rotation_quaternion()
		clip.rotation_track_insert_key(tracks["spine"],at,rest*Quaternion.from_euler(Vector3(0.05,0.07+0.05*sweep,0.03*sweep)))
	return clip

static func _forward_sign(skeleton: Skeleton3D, bone: String, tip: String) -> float:
	var id := skeleton.find_bone(bone)
	var end := skeleton.find_bone(tip)
	var rest := skeleton.get_bone_global_rest(id)
	var reach := rest.affine_inverse()*skeleton.get_bone_global_rest(end).origin
	var bent := rest*(Basis(Vector3.RIGHT,0.3)*(reach if reach.length() > 0.01 else Vector3.UP*0.3))
	return 1.0 if bent.z > (rest*reach).z else -1.0

static func _cycle(skeleton: Skeleton3D, prefix: String, style: String, signs: Dictionary) -> Animation:
	var clip := Animation.new()
	clip.length = 4.0 if style == "Idle" else 1.0
	clip.loop_mode = Animation.LOOP_LINEAR
	var tracks: Dictionary = {}
	for bone in ["pelvis","spine","head","thighL","thighR","shinL","shinR","footL","footR","armL","armR","forearmL","forearmR"]:
		var track := clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track,NodePath(prefix+":"+bone))
		tracks[bone] = track
	var drop := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(drop,NodePath(prefix+":pelvis"))
	var run: bool = style == "Run"
	for key in KEYS+1:
		var t := float(key)/KEYS
		var at := t*clip.length
		var pose: Dictionary = {}
		var sink: float = 0.0
		if style == "Idle":
			# Weight shifts slowly from one leg to the other.
			var sway := sin(t*TAU)
			pose = {"spine":Vector3(0.012*sin(t*TAU*2.0),0.0,-0.025*sway),"head":Vector3(0.0,0.16*sin(t*TAU+0.8),0.0),"pelvis":Vector3(0,0,0.03*sway),
				"thighL":Vector3(signs["thighL"]*0.05*maxf(0.0,sway),0,-0.03*sway),"thighR":Vector3(signs["thighR"]*0.05*maxf(0.0,-sway),0,-0.03*sway),
				"shinL":Vector3(signs["shinL"]*0.12*maxf(0.0,sway),0,0),"shinR":Vector3(signs["shinR"]*0.12*maxf(0.0,-sway),0,0)}
			for side in ["L","R"]:
				pose["arm"+side] = Vector3(signs["arm"+side]*0.03*sin(t*TAU),0,0)
				pose["forearm"+side] = Vector3(signs["forearm"+side]*0.14,0,0)
		else:
			var swing: float = 0.62 if run else 0.41
			for side in ["L","R"]:
				var phase := fposmod(t+(0.0 if side == "L" else 0.5),1.0)
				var hip := (0.18 if run else 0.06)+swing*cos(phase*TAU)
				var knee := (0.28 if run else 0.07)+(0.2 if run else 0.17)*_bump(phase,0.13,0.055)+(1.35 if run else 0.95)*_bump(phase,0.71,0.105)
				var ankle := -0.10*_bump(phase,0.02,0.05)+0.28*_bump(phase,0.6,0.06)-0.08*_bump(phase,0.8,0.08)
				pose["thigh"+side] = Vector3(signs["thigh"+side]*hip,0,0)
				pose["shin"+side] = Vector3(signs["shin"+side]*knee,0,0)
				pose["foot"+side] = Vector3(signs["thigh"+side]*-ankle,0,0)
				var opposite := cos((phase+0.5)*TAU)
				pose["arm"+side] = Vector3(signs["arm"+side]*((0.6 if run else 0.3)*opposite-(0.0 if run else 0.04)),0,0)
				pose["forearm"+side] = Vector3(signs["forearm"+side]*((1.35 if run else 0.22)+0.16*maxf(0.0,opposite)),0,0)
				if phase < 0.5:
					sink = maxf(sink,0.0) if run else 0.78*(1.0-cos(hip))+0.02
			var twist := cos(t*TAU)
			pose["pelvis"] = Vector3(0,0.09*twist,0.03*sin(t*TAU))
			pose["spine"] = Vector3((0.16 if run else 0.035),-0.17*twist,-0.03*sin(t*TAU))
			pose["head"] = Vector3((-0.1 if run else -0.02),0.08*twist,0.0)
			if run:
				sink = 0.05-0.05*cos(t*TAU*2.0)
		for side in ["L","R"]:
			# The source pose holds the arms out; let them hang by the hips.
			pose["arm"+side] += Vector3(0,0,(0.25 if side == "L" else -0.25)*_hang_sign(skeleton,"arm"+side,side))
		for bone: String in tracks:
			var id := skeleton.find_bone(bone)
			var turn: Vector3 = pose.get(bone,Vector3.ZERO)
			var rest := skeleton.get_bone_rest(id).basis.get_rotation_quaternion()
			clip.rotation_track_insert_key(tracks[bone],at,rest*Quaternion.from_euler(turn))
		var root := skeleton.find_bone("pelvis")
		clip.position_track_insert_key(drop,at,skeleton.get_bone_rest(root).origin+Vector3.DOWN*sink)
	return clip

static func _hang_sign(skeleton: Skeleton3D, bone: String, side: String) -> float:
	# Positive when a positive turn about local Z brings the hand towards the body.
	var id := skeleton.find_bone(bone)
	var end := skeleton.find_bone("forearm"+side)
	var rest := skeleton.get_bone_global_rest(id)
	var reach := rest.affine_inverse()*skeleton.get_bone_global_rest(end).origin
	var turned := rest*(Basis(Vector3.BACK,0.2 if side == "L" else -0.2)*reach)
	return 1.0 if absf(turned.x) < absf((rest*reach).x) else -1.0
