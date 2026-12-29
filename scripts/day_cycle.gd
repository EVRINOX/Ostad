class_name DayCycle
extends Node

# Four parts of the day and two seasons: sun, sky, haze, street lamps and how busy the roads are.
signal changed(label: String)

enum Part {DAWN,NOON,EVENING,NIGHT}
const NAMES: Array[String] = ["Morning","Noon","Evening","Night"]
const CLOCK: Array = [[5.6,10.0],[10.0,15.6],[15.6,18.9],[18.9,29.6]]
# One part lasts this many seconds of play; over its last two fifths the light turns slowly into the next.
const PART_SECONDS: float = 540.0
const BLEND_FROM: float = 0.58
# Sun height and bearing, sun colour and energy, sky top and horizon, ambient colour and energy, haze density, exposure, darkness.
const LOOKS: Array = [
	{"height":15.0,"bearing":98.0,"sun":Color("#ffc58c"),"power":1.02,"top":Color("#7894ae"),"rim":Color("#e9c7a6"),"fill":Color("#b7bec8"),"fill_power":0.48,"haze":0.0034,"exposure":0.92,"dark":0.0,"traffic":0.8},
	{"height":54.0,"bearing":140.0,"sun":Color("#fff2dd"),"power":1.10,"top":Color("#6188b0"),"rim":Color("#d3dce0"),"fill":Color("#b7c3ca"),"fill_power":0.47,"haze":0.0018,"exposure":0.86,"dark":0.0,"traffic":0.9},
	{"height":9.0,"bearing":262.0,"sun":Color("#ff9450"),"power":1.25,"top":Color("#48689c"),"rim":Color("#f2b27c"),"fill":Color("#a3a6b8"),"fill_power":0.45,"haze":0.0022,"exposure":0.94,"dark":0.28,"traffic":1.0},
	{"height":42.0,"bearing":205.0,"sun":Color("#8fa6d8"),"power":0.13,"top":Color("#0a1122"),"rim":Color("#27304a"),"fill":Color("#6b7694"),"fill_power":0.52,"haze":0.0022,"exposure":1.05,"dark":1.0,"traffic":0.6}]
const SUMMER: int = 0
const WINTER: int = 1

var part: int = Part.DAWN
var elapsed: float = 0.0
var season: int = SUMMER
var running: bool = true
var sun: DirectionalLight3D
var environment: Environment
var traffic: TrafficAI
var stream: WorldStream
var player: DriverVehicle
var dark: float = 0.0
var raining: bool = false
var bloom: bool = true
var _weather: int = -1
var _drops: CPUParticles3D
var _sky: ProceduralSkyMaterial
var _wait: float = 0.0

func setup(light: DirectionalLight3D, world: WorldEnvironment) -> void:
	sun = light
	# The scene resource is shared with the map preview, so work on a copy.
	environment = world.environment.duplicate(true)
	world.environment = environment
	_sky = environment.sky.sky_material as ProceduralSkyMaterial
	_sky.sky_cover = _stars()
	_drops = _rain()
	add_child(_drops)
	apply()

static func _stars() -> Texture2D:
	var image := Image.create(1024,512,false,Image.FORMAT_L8)
	var random := RandomNumberGenerator.new()
	random.seed = 77
	for i in 420:
		var bright := pow(random.randf(),3.0)*0.8+0.12
		image.set_pixel(random.randi_range(0,1023),random.randi_range(0,300),Color(bright,bright,bright))
	return ImageTexture.create_from_image(image)

func set_weather(mode: int) -> void:
	# -1 changes by itself, 0 stays clear, 1 stays raining.
	_weather = mode
	raining = mode == 1
	apply()

static func _rain() -> CPUParticles3D:
	var drop := QuadMesh.new()
	drop.size = Vector2(0.015,0.5)
	var paint := StandardMaterial3D.new()
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	paint.albedo_color = Color(0.75,0.8,0.9,0.35)
	drop.material = paint
	var rain := CPUParticles3D.new()
	rain.mesh = drop
	rain.amount = 700
	rain.lifetime = 0.7
	rain.preprocess = 0.7
	rain.local_coords = false
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(18,1,18)
	rain.direction = Vector3.DOWN
	rain.spread = 2.0
	rain.initial_velocity_min = 16.0
	rain.initial_velocity_max = 20.0
	rain.gravity = Vector3.ZERO
	rain.emitting = false
	return rain

func set_mode(which: int, which_season: int) -> void:
	# Negative keeps the clock running from where it is.
	running = which < 0
	if which >= 0:
		part = which%4
		elapsed = 0.0
	season = which_season
	apply()

func _process(delta: float) -> void:
	if not running or sun == null:
		return
	if raining and player != null:
		_drops.global_position = player.global_position+Vector3.UP*10.0
	elapsed += delta
	if elapsed >= PART_SECONDS:
		elapsed -= PART_SECONDS
		part = (part+1)%4
		if _weather < 0:
			raining = randf() < 0.3
	_wait -= delta
	if _wait <= 0.0:
		_wait = 1.0
		apply()

func blend() -> float:
	return smoothstep(BLEND_FROM,1.0,elapsed/PART_SECONDS)

func clock() -> String:
	var span: Array = CLOCK[part]
	var hour := fposmod(lerpf(span[0],span[1],clampf(elapsed/PART_SECONDS,0.0,1.0)),24.0)
	return "%02d:%02d" % [int(hour),int(fposmod(hour,1.0)*60.0)]

func label() -> String:
	return "%s %s · %s" % [NAMES[part],clock(),"Winter" if season == WINTER else "Summer"]

func apply() -> void:
	if sun == null:
		return
	var a: Dictionary = LOOKS[part]
	var b: Dictionary = LOOKS[(part+1)%4]
	var t := blend()
	var now: Dictionary = {}
	for key: String in a:
		now[key] = lerp(a[key],b[key],t)
	# The sun sets before the moon takes over the same light, so the shadows never sweep across the city.
	if part == Part.EVENING or part == Part.NIGHT:
		var first := t < 0.5
		var source: Dictionary = a if first else b
		now["height"] = source["height"]-(t*16.0 if first and part == Part.EVENING else 0.0)
		now["height"] = maxf(2.0,now["height"])
		now["bearing"] = source["bearing"]
		now["sun"] = source["sun"]
		now["power"] = float(source["power"])*absf(1.0-2.0*t)
	if season == WINTER:
		# Low pale sun through the winter haze; thick fog early in the morning.
		var fog: float = [0.0125,0.0030,0.0046,0.0060][part]
		var later: float = [0.0125,0.0030,0.0046,0.0060][(part+1)%4]
		now["haze"] = lerpf(fog,later,t)
		now["height"] = float(now["height"])*0.72
		now["power"] = float(now["power"])*0.82
		var pale := lerpf(0.55 if part == Part.DAWN else 0.32,0.32,t)*(1.0-float(now["dark"])*0.6)
		now["top"] = (now["top"] as Color).lerp(Color("#a9b6bf"),pale)
		now["rim"] = (now["rim"] as Color).lerp(Color("#d5d7d4"),pale)
		now["sun"] = (now["sun"] as Color).lerp(Color("#fff0dc"),0.35)
	else:
		now["power"] = float(now["power"])*1.06
	if raining:
		var grey := Color("#7d858c").darkened(float(now["dark"])*0.85)
		now["top"] = (now["top"] as Color).lerp(grey,0.8)
		now["rim"] = (now["rim"] as Color).lerp(grey,0.8)
		now["power"] = float(now["power"])*0.35
		now["haze"] = float(now["haze"])+0.006
	dark = now["dark"]
	sun.rotation_degrees = Vector3(-float(now["height"]),180.0-float(now["bearing"]),0.0)
	sun.light_color = now["sun"]
	sun.light_energy = now["power"]
	_sky.sky_top_color = now["top"]
	_sky.sky_horizon_color = now["rim"]
	_sky.ground_horizon_color = now["rim"]
	_sky.ground_bottom_color = (now["rim"] as Color).darkened(0.35)
	_sky.sky_cover_modulate = Color(1,1,1)*smoothstep(0.6,1.0,dark)*(0.5 if season == WINTER else 1.0)
	environment.ambient_light_color = now["fill"]
	environment.ambient_light_energy = now["fill_power"]
	# Reduce excessive flat sky fill in daylight; keep night readability.
	environment.ambient_light_sky_contribution = lerpf(0.32,0.60,dark)
	environment.fog_light_color = (now["rim"] as Color).lerp(now["top"],0.25)
	environment.fog_density = now["haze"]
	environment.fog_sky_affect = 0.75 if season == WINTER and part == Part.DAWN else 0.35
	environment.tonemap_exposure = now["exposure"]
	RenderingServer.global_shader_parameter_set("night",dark)
	RenderingServer.global_shader_parameter_set("winter",float(season))
	RenderingServer.global_shader_parameter_set("sky_glow",(now["rim"] as Color).lerp(now["top"],0.4))
	environment.glow_enabled = bloom and dark > 0.3
	if _drops != null:
		_drops.emitting = raining
		_drops.visible = raining
	var misty: bool = season == WINTER and part == Part.DAWN and t < 0.5
	if player != null:
		player.set_dark(maxf(dark,0.3 if misty else 0.0))
	if stream != null:
		stream.set_daylight(dark,season)
	if traffic != null:
		traffic.crowding = now["traffic"]
		traffic.gloom = maxf(dark,0.3 if misty else 0.0)
	changed.emit(label())

func save() -> Dictionary:
	return {"part":part,"elapsed":elapsed,"season":season,"running":running,"weather":_weather,"raining":raining}

func restore(value: Variant) -> void:
	if not value is Dictionary:
		return
	part = posmod(int(value.get("part",0)),4)
	elapsed = clampf(float(value.get("elapsed",0.0)),0.0,PART_SECONDS)
	season = clampi(int(value.get("season",0)),0,1)
	running = bool(value.get("running",true))
	_weather = clampi(int(value.get("weather",-1)),-1,1)
	raining = bool(value.get("raining",false))
	apply()

