class_name DriverVehicle
extends CharacterBody3D

signal impact(severity: float, collider: Object)
signal jolted(speed: float)
signal lights_changed(on: bool)
signal indicated(side: int)
# Lamps come on by themselves at dusk and go off at sunrise; the switch overrides until the next change.
var lights_on: bool = false
var _dark: float = 0.0
var _headlamp: SpotLight3D
var _lenses: Array[MeshInstance3D] = []
# The driver sets the indicators; like a real stalk they cancel once the turn is done and the wheel is straight.
var indicator: int = 0
var _turned: float = 0.0
var _blink_clock: float = 0.0
var _flashers: Array[MeshInstance3D] = []
var _lit: Array[MeshInstance3D] = []
var _bump_lift: float = 0.0
var _heave: float = 0.0
var _heave_rate: float = 0.0
var bump_height: Callable
var sidewalk_height: Callable
var _last_kerb: float = 0.0
var _wheels: WheelRig
var _rolled: float = 0.0
var condition: float = 100.0
var _impact_cooldown: float = 0.0
var _impact_shake: float = 0.0
var _impact_clock: float = 0.0

@export var max_speed_mps: float = 18.0
@export var acceleration_mps2: float = 4.0
@export var braking_mps2: float = 9.0
@export var drag_mps2: float = 1.5
@export var steer_rate: float = 1.7

var speed_mps: float = 0.0
var input_locked: bool = false
var audio: VehicleAudio
var _camera_mode: int = 0
var _braking: bool = false
var _steering: float = 0.0
var _wheelbase: float = 1.75
var _track: float = 1.1
var _camera_yaw: float = 0.0
const MAX_LATERAL_ACCEL: float = 4.5
var _contact_shadow: MeshInstance3D
var power_available: bool = true
# Flat battery: the vehicle can still creep to the kerb or a charger.
var limp: bool = false
const LIMP_SPEED: float = 3.5
var _turn_query := PhysicsShapeQueryParameters3D.new()
var _turn_box := BoxShape3D.new()
var distance_m: float = 0.0
var ground_height: Callable
var drive_allowed: Callable
# (corners, move) -> correction that keeps the body off raised footpaths.
var kerb_shift: Callable
var vehicle_id: String = "cng"
const ROOT_HEIGHT: float = 0.87

func _ready() -> void:
	$SpringArm3D.add_excluded_object(get_rid())
	_contact_shadow = MeshInstance3D.new()
	add_child(_contact_shadow)
	_build_lamps()
	configure_vehicle(vehicle_id)
	audio = VehicleAudio.new()
	add_child(audio)

func _physics_process(delta: float) -> void:
	_impact_cooldown = maxf(0.0,_impact_cooldown-delta)
	_impact_clock += delta
	var forward: bool = Input.is_action_pressed("accelerate") and power_available and not input_locked
	var reverse: bool = Input.is_action_pressed("reverse") and power_available and not input_locked
	var brake: bool = Input.is_action_pressed("brake") or input_locked or (forward and reverse)
	var steering: float = Input.get_axis("steer_left", "steer_right") if not input_locked else 0.0
	if audio != null:
		audio.update_speed(speed_mps,forward or reverse,vehicle_id,power_available)
		audio.sound_horn(Input.is_action_pressed("horn") and not input_locked)
		if brake and not _braking and absf(speed_mps)>4.0 and not input_locked:
			audio.effect("brake")
	if Input.is_action_just_pressed("lights") and not input_locked:
		set_lights(not lights_on)
	for side: int in [-1,1]:
		if Input.is_action_just_pressed("indicate_left" if side < 0 else "indicate_right") and not input_locked:
			indicate(0 if indicator == side else side)
	_blink(steering,delta)
	if brake != _braking:
		_braking = brake
		_show_lamps()
	if brake:
		speed_mps = move_toward(speed_mps, 0.0, braking_mps2 * delta)
	elif forward:
		speed_mps = move_toward(speed_mps, 0.0 if speed_mps < 0.0 else _top_speed(),
			(braking_mps2 if speed_mps < 0.0 else acceleration_mps2) * delta)
	elif reverse:
		speed_mps = move_toward(speed_mps, 0.0 if speed_mps > 0.0 else -4.0,
			(braking_mps2 if speed_mps > 0.0 else acceleration_mps2) * delta)
	else:
		speed_mps = move_toward(speed_mps, 0.0, drag_mps2 * delta)
	# Bicycle steering: cap curvature by available lateral grip at speed.
	var steer_limit: float = atan(steer_rate * _wheelbase / 7.0)
	_steering = move_toward(_steering, steering * steer_limit, 2.6 * delta)
	var yaw_rate: float = speed_mps * tan(_steering) / _wheelbase
	if absf(speed_mps) > 0.1:
		var grip_limit: float = MAX_LATERAL_ACCEL / absf(speed_mps)
		yaw_rate = clampf(yaw_rate, -grip_limit, grip_limit)
	else:
		yaw_rate = 0.0
	_turn(-yaw_rate * delta)
	_turned += yaw_rate*delta
	var previous: Vector3 = global_position
	velocity = -global_transform.basis.z * speed_mps
	var incoming := velocity
	move_and_slide()
	if _impact_cooldown<=0.0:
		for i in get_slide_collision_count():
			var collision := get_slide_collision(i)
			var normal := collision.get_normal()
			var severity := maxf(0.0,-incoming.dot(normal))
			if severity<2.5 or absf(normal.y)>.65:
				continue
			condition = maxf(0.0,condition-severity*1.6)
			_impact_shake = clampf(severity*.025,.06,.30)
			_impact_cooldown = .85
			if audio != null:
				audio.play_impact(severity)
			impact.emit(severity,collision.get_collider())
			break
	var xz := Vector2(global_position.x,global_position.z)
	if drive_allowed.is_valid() and not bool(drive_allowed.call(xz)):
		global_position = previous
		reset_drive()
	var scraped: bool = false
	if kerb_shift.is_valid():
		var body := body_size()
		var ahead := Vector2(-global_basis.z.x,-global_basis.z.z).normalized()*body.z*0.5
		var beside := Vector2(global_basis.x.x,global_basis.x.z).normalized()*body.x*0.5
		xz = Vector2(global_position.x,global_position.z)
		var shift: Vector2 = kerb_shift.call(PackedVector2Array([xz+ahead-beside,xz+ahead+beside,xz-ahead+beside,xz-ahead-beside]),xz-Vector2(previous.x,previous.z))
		if shift.length_squared() > 0.000001:
			# Tyres against the kerb: slide along it.
			global_position += Vector3(shift.x,0,shift.y).limit_length(0.5)
			scraped = true
	if ground_height.is_valid():
		xz = Vector2(global_position.x,global_position.z)
		var ground: float = float(ground_height.call(xz))
		# Reject an abrupt deck/terrain discontinuity instead of teleporting up/down.
		var prior_ground: float = float(ground_height.call(Vector2(previous.x,previous.z)))
		if absf(ground-prior_ground) > 1.3:
			global_position = previous
			reset_drive()
			ground = prior_ground
		global_position.y = ROOT_HEIGHT + ground
		_update_suspension(xz,delta,yaw_rate)
		_ride_bumps(xz,delta)
	var traveled: float = Vector2(global_position.x - previous.x, global_position.z - previous.z).length()
	distance_m += traveled
	if is_on_wall() or scraped:
		speed_mps = signf(speed_mps) * minf(absf(speed_mps), traveled / delta)
	_rolled = fposmod(_rolled+traveled*signf(speed_mps),1000.0)
	if _wheels != null:
		_wheels.turn(_rolled,-_steering)
	_update_camera_motion(delta,yaw_rate)

func _top_speed() -> float:
	return LIMP_SPEED if limp else max_speed_mps*lerpf(.48,1.0,condition/100.0)

func body_size() -> Vector3:
	return ($CollisionShape3D.shape as BoxShape3D).size

func _overlaps() -> bool:
	_turn_query.transform = Transform3D(global_basis,global_position+Vector3.UP*($CollisionShape3D.position.y+0.12))
	return not get_world_3d().direct_space_state.intersect_shape(_turn_query,1).is_empty()

func _turn(angle: float) -> void:
	# Sliding stops the body from driving into things, but a long vehicle could still swing its
	# tail through a wall. Refuse the part of a turn that would push it into something solid.
	if absf(angle) < 0.00001:
		return
	var was_inside := _overlaps()
	rotate_y(angle)
	if was_inside or not _overlaps():
		return
	# Give the tail room by easing the body off the obstacle, as a real driver's arc would.
	var origin := global_position
	for shift: float in [0.05,-0.05,0.12,-0.12]:
		global_position = origin+global_basis.x*shift
		if not _overlaps():
			return
	global_position = origin
	rotate_y(-angle)

func _update_suspension(xz: Vector2, delta: float, yaw_rate: float) -> void:
	var fwd := Vector2(-global_basis.z.x,-global_basis.z.z)*_wheelbase*0.5
	var right := Vector2(global_basis.x.x,global_basis.x.z)*_track*0.5
	var pitch: float = atan2(float(ground_height.call(xz+fwd))-float(ground_height.call(xz-fwd)),_wheelbase)
	var roll: float = atan2(float(ground_height.call(xz+right))-float(ground_height.call(xz-right)),_track)
	var target := Vector3(clampf(pitch,-0.18,0.18),0.0,clampf(roll+yaw_rate*speed_mps*0.012,-0.12,0.12))
	$Model.rotation = $Model.rotation.lerp(target,1.0-exp(-8.0*delta))
	_contact_shadow.rotation = Vector3($Model.rotation.x,0,$Model.rotation.z)

func _ride_bumps(xz: Vector2, delta: float) -> void:
	# The body floats on its springs over speed breakers; taking one fast hurts.
	var lift: float = float(bump_height.call(xz)) if bump_height.is_valid() else 0.0
	if lift > 0.01 and _bump_lift <= 0.01:
		var speed := absf(speed_mps)
		_heave_rate += clampf(speed*0.16,0.0,1.7)
		if speed > 6.0:
			condition = maxf(0.0,condition-(speed-6.0)*0.45)
			_impact_shake = maxf(_impact_shake,clampf((speed-5.0)*0.018,0.05,0.2))
			speed_mps *= 0.82
			jolted.emit(speed)
	if lift < -0.012 and _bump_lift >= -0.012 and absf(speed_mps) > 0.5:
		_heave_rate -= clampf(absf(speed_mps)*absf(lift)*3.0,0.0,1.2)
		_impact_shake = maxf(_impact_shake,clampf(absf(speed_mps)*0.012,0.02,0.15))
		jolted.emit(absf(speed_mps))
	var kerb := float(sidewalk_height.call(xz)) if sidewalk_height.is_valid() else 0.0
	if absf(kerb-_last_kerb) > 0.025 and absf(speed_mps) > 0.5:
		_heave_rate += clampf((kerb-_last_kerb)*absf(speed_mps)*5.0,-1.6,1.6)
		_impact_shake = maxf(_impact_shake,clampf(absf(speed_mps)*0.018,0.04,0.19))
		jolted.emit(absf(speed_mps))
	_last_kerb = kerb
	_bump_lift = lift
	_heave_rate += (-_heave*95.0-_heave_rate*9.0)*delta
	_heave += _heave_rate*delta
	$Model.position.y = -ROOT_HEIGHT+clampf(_heave,-0.06,0.16)

func _update_camera_motion(delta: float, yaw_rate: float) -> void:
	var arm: SpringArm3D = $SpringArm3D
	_camera_yaw = lerpf(_camera_yaw,clampf(yaw_rate*0.25,-0.16,0.16) if _camera_mode != 2 else 0.0,1.0-exp(-6.0*delta))
	_impact_shake = move_toward(_impact_shake,0.0,delta*.55)
	arm.rotation.y = _camera_yaw+sin(_impact_clock*44.0)*_impact_shake*.32
	arm.rotation.z = sin(_impact_clock*38.0)*_impact_shake*.22
	var camera: Camera3D = $SpringArm3D/Camera3D
	if _camera_mode == 2:
		# From the seat: look into the turn and feel the springs.
		arm.rotation.y = lerpf(arm.rotation.y,-_steering*0.55,1.0-exp(-5.0*delta))
		arm.position.y = float(arm.get_meta("eye",arm.position.y))+clampf(_heave,-0.06,0.16)*0.8
		arm.rotation.x = deg_to_rad(-5.0)+$Model.rotation.x*0.8
	camera.fov = lerpf(camera.fov,(63.0 if _camera_mode == 0 else 68.0)+minf(absf(speed_mps)*0.2,4.0),1.0-exp(-3.0*delta))

func reset_drive() -> void:
	speed_mps = 0.0
	_steering = 0.0
	velocity = Vector3.ZERO

func configure_vehicle(id: String) -> bool:
	var profile := VehicleCatalog.get_vehicle(id)
	if profile.is_empty():
		return false
	var instance: Node3D
	if profile.has("build"):
		instance = SimpleVehicle.build(id)
	else:
		var scene := load(String(profile.get("model","res://assets/vehicles/%s.glb" % id))) as PackedScene
		if scene != null:
			instance = scene.instantiate() as Node3D
	if instance == null:
		return false
	for child in $Model.get_children():
		$Model.remove_child(child)
		child.queue_free()
	_lit.clear()
	if profile.has("art"):
		_lit = VehicleLook.wear(instance,profile["art"])
		VehicleLook.paint(_lit,Color.WHITE,9)
		var crowd := instance.find_child("people*",true,false) as Node3D
		if crowd != null:
			# Not hide(): the wheel rig shows and hides its parts itself.
			crowd.get_parent().remove_child(crowd)
			crowd.free()
	$Model.add_child(instance)
	_wheels = WheelRig.of(instance)
	$Model.position.y = -ROOT_HEIGHT
	var size: Vector3 = profile["size"]
	_wheelbase = size.z*0.65
	_track = size.x*0.8
	_place_lamps(profile)
	$Model.rotation = Vector3.ZERO
	var plane := PlaneMesh.new()
	plane.size = Vector2(size.x*1.7,size.z*1.25)
	_contact_shadow.mesh = plane
	var shadow := StandardMaterial3D.new()
	shadow.albedo_texture = preload("res://assets/textures/contact_shadow.png")
	shadow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow.cull_mode = BaseMaterial3D.CULL_DISABLED
	_contact_shadow.material_override = shadow
	_contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_contact_shadow.position.y = -ROOT_HEIGHT+0.025
	var bounds := BoxShape3D.new()
	bounds.size = size
	# Slightly inside the real body so scraping along a kerb still allows steering.
	_turn_box.size = Vector3(size.x-0.14,maxf(0.4,size.y-0.4),size.z-0.14)
	_turn_query.shape = _turn_box
	_turn_query.collision_mask = collision_mask
	_turn_query.exclude = [get_rid()]
	$CollisionShape3D.shape = bounds
	$CollisionShape3D.position.y = size.y / 2.0 - ROOT_HEIGHT
	$SpringArm3D.position = Vector3(0,size.y+0.9-ROOT_HEIGHT,size.z*0.15)
	$SpringArm3D.spring_length = 4.7 + size.z*0.65
	max_speed_mps = profile["speed"]
	acceleration_mps2 = profile["accel"]
	braking_mps2 = profile["brake"]
	steer_rate = profile["steer"]
	vehicle_id = id
	condition = 100.0
	_impact_shake = 0.0
	_apply_camera()
	reset_drive()
	return true


func _build_lamps() -> void:
	_headlamp = SpotLight3D.new()
	_headlamp.spot_range = 48.0
	_headlamp.spot_angle = 30.0
	_headlamp.spot_attenuation = 0.55
	_headlamp.light_color = Color("#ffedc8")
	_headlamp.rotation_degrees.x = -4.5
	$Model.add_sibling(_headlamp)
	for i in 4:
		# Two lenses in front, two behind.
		var lens := MeshInstance3D.new()
		var disc := QuadMesh.new()
		disc.size = Vector2(0.46,0.46) if i < 2 else Vector2(0.34,0.34)
		lens.mesh = disc
		var shine := ShaderMaterial.new()
		shine.shader = preload("res://assets/glow.gdshader")
		shine.set_shader_parameter("least",0.55)
		lens.material_override = shine
		lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		$Model.add_sibling(lens)
		_lenses.append(lens)
	for i in 4:
		var flasher := MeshInstance3D.new()
		var disc := QuadMesh.new()
		disc.size = Vector2(0.34,0.34)
		flasher.mesh = disc
		var shine := ShaderMaterial.new()
		shine.shader = preload("res://assets/glow.gdshader")
		shine.set_shader_parameter("least",0.8)
		shine.set_shader_parameter("strength",1.7)
		shine.set_shader_parameter("tone",Color(1.0,0.48,0.05))
		flasher.material_override = shine
		flasher.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		$Model.add_sibling(flasher)
		_flashers.append(flasher)

func _place_lamps(profile: Dictionary) -> void:
	for i in 4:
		var at: Vector3 = profile["front"] if i < 2 else profile["rear"]
		_lenses[i].position = Vector3(at.x*(1.0 if i%2 == 0 else -1.0),at.y-ROOT_HEIGHT,at.z+(-0.03 if i < 2 else 0.03))
		_lenses[i].rotation.y = PI if i < 2 else 0.0
		_flashers[i].position = _lenses[i].position+Vector3(0.13*signf(_lenses[i].position.x),-0.02,0)
		_flashers[i].rotation.y = _lenses[i].rotation.y
	var front: Vector3 = profile["front"]
	_headlamp.position = Vector3(0,front.y-ROOT_HEIGHT+0.25,front.z-0.55)
	_show_lamps()

func _input(event: InputEvent) -> void:
	# The horn answers the touch itself instead of waiting for the next physics step.
	if event.is_action("horn") and audio != null and not input_locked:
		audio.sound_horn(event.is_pressed())

func honking() -> bool:
	return audio != null and audio.honking

func indicate(side: int) -> void:
	# -1 left, 1 right, 0 off.
	indicator = side if power_available else 0
	_turned = 0.0
	_blink_clock = 0.0
	_show_lamps()
	indicated.emit(indicator)

func _blink(steering: float, delta: float) -> void:
	if indicator == 0:
		return
	if not power_available or (_turned*indicator > 0.7 and absf(steering) < 0.2 and absf(_steering) < 0.08):
		indicate(0)
		return
	var before := _flash_on()
	_blink_clock += delta
	if before != _flash_on():
		_show_lamps()
		indicated.emit(indicator if _flash_on() else 0)

func _flash_on() -> bool:
	return indicator != 0 and fposmod(_blink_clock,TrafficAI.BLINK) < TrafficAI.BLINK*0.52

func set_dark(value: float) -> void:
	var was := _dark > 0.16
	_dark = value
	if was != (value > 0.16):
		set_lights(value > 0.16)
	else:
		_show_lamps()

func set_lights(on: bool) -> void:
	var changed := on != lights_on
	lights_on = on
	_show_lamps()
	if changed:
		lights_changed.emit(on)

func _show_lamps() -> void:
	if _headlamp == null:
		return
	_headlamp.visible = lights_on
	var flash := _flash_on()
	for i in 4:
		_flashers[i].visible = flash and (indicator > 0) == (_flashers[i].position.x > 0.0)
	VehicleLook.signal_to(_lit,Vector4(float(lights_on),float(_braking and power_available),float(flash and indicator < 0),float(flash and indicator > 0)))
	VehicleLook.roll(_lit,_rolled)
	_headlamp.light_energy = lerpf(1.2,13.0,_dark)
	for i in 4:
		var lens := _lenses[i]
		var stop: bool = i >= 2 and _braking and power_available
		lens.visible = lights_on or stop
		var shine := lens.material_override as ShaderMaterial
		shine.set_shader_parameter("strength",1.7 if i < 2 else (1.9 if stop else 0.8))
		shine.set_shader_parameter("tone",Color("#ffe6b8") if i < 2 else Color(0.95,0.05,0.02))

func toggle_camera() -> void:
	_camera_mode = (_camera_mode+1)%3
	_apply_camera()

func _apply_camera() -> void:
	var profile := VehicleCatalog.get_vehicle(vehicle_id)
	var size: Vector3 = profile["size"]
	var arm: SpringArm3D = $SpringArm3D
	arm.position = Vector3(0,size.y+0.48-ROOT_HEIGHT,size.z*0.08)
	arm.rotation_degrees = Vector3(-10.0,0.0,0.0)
	_camera_yaw = 0.0
	arm.spring_length = 3.6+size.z*0.64
	$Model.show()
	if _camera_mode == 1:
		arm.position = Vector3(0,size.y+1.8-ROOT_HEIGHT,size.z*0.2)
		arm.rotation_degrees.x = -23.0
		arm.spring_length = 7.0+size.z*0.7
	var camera: Camera3D = $SpringArm3D/Camera3D
	camera.near = 0.05 if _camera_mode == 2 else 0.15
	if _camera_mode == 2:
		# Driver's seat inside the artist's own cab where it has one.
		var eye: Vector3 = profile["eye"]
		arm.position = eye-Vector3.UP*ROOT_HEIGHT
		arm.set_meta("eye",arm.position.y)
		arm.rotation_degrees = Vector3(-5.0,0.0,0.0)
		arm.spring_length = 0.0

func play_effect(id: String) -> void:
	if audio != null:
		audio.effect(id)
