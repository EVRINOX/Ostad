class_name VehicleLook
extends RefCounted

# Puts the shared vehicle materials on a model from tools/build_vehicles.py and drives its lamps.
const BODY := preload("res://assets/vehicle.gdshader")
const GLASS := preload("res://assets/vehicle_glass.gdshader")
const PLATES := preload("res://assets/traffic/plates.png")
const STREET_DAY := preload("res://assets/traffic/street_day.png")
const STREET_NIGHT := preload("res://assets/traffic/street_night.png")
const CLOUDS := preload("res://assets/traffic/clouds.png")
# Curtains behind the side windows: colour, and in alpha how much of each window they cover.
const DRAPES := {"local_brtc":Color(0.80,0.36,0.44,0.66),"shohagh":Color(0.05,0.52,0.50,0.62),"scania":Color(0.36,0.30,0.22,0.30),"highway_ena":Color(0.24,0.25,0.30,0.34),"selega":Color(0.42,0.34,0.20,0.36)}
# What lies behind the glass, measured on each model: half width, height of the heads, seat pitch and first row
# in metres; rows, roof and floor. See inside() in the shader.
const CABINS := {
	"police":[0.72,1.36,0.88,0.0,2.0,1.62,0.55],"sedan":[0.66,1.17,0.88,-0.05,2.0,1.42,0.4],"hatchback":[0.66,1.25,0.80,-0.2,2.0,1.48,0.45],
	"suv":[0.74,1.50,0.90,-0.3,1.0,1.84,0.7],"pickup":[0.82,1.86,0.85,-1.05,1.0,2.25,0.9],"microbus":[0.80,1.57,1.0,-1.1,3.0,1.92,0.6],
	"commuter":[0.84,1.62,1.0,-1.05,3.0,1.98,0.6],"sonata":[0.74,1.18,0.88,-0.1,2.0,1.44,0.4],"camry":[0.66,1.17,0.88,0.0,2.0,1.43,0.4],
	"azera":[0.74,1.21,0.88,-0.05,2.0,1.46,0.4],"prius":[0.74,1.18,0.86,-0.1,2.0,1.45,0.4],"accent":[0.66,1.17,0.82,0.02,2.0,1.42,0.4],
	"voyager":[0.78,1.32,0.90,-0.25,3.0,1.62,0.5],"quest":[0.78,1.32,0.90,-0.25,3.0,1.64,0.5],"truck":[0.95,2.15,0.90,-2.75,1.0,2.60,1.2],
	"dutro":[0.74,1.55,0.90,-1.55,1.0,1.95,0.8],"hino500":[1.0,2.22,0.90,-2.3,1.0,2.80,1.3],"hinobox":[0.86,2.02,0.90,-2.95,1.0,2.45,1.1],
	"selega":[1.10,2.26,0.82,-4.6,12.0,2.98,1.2],"local_bus":[1.10,1.74,0.80,-3.75,11.0,2.62,0.7],
	"scania":[1.08,2.62,0.84,-5.3,14.0,3.25,1.5],"dhaka_bus":[1.08,2.36,0.80,-4.1,12.0,2.98,1.2],"highway_bus":[1.08,2.50,0.84,-4.75,13.0,3.12,1.3],
}
# The lens of the head and tail lamps on each side: inner and outer edge, lower and upper edge, front then rear.
const LENSES := {
	"police":[0.375, 0.74, 0.815, 0.922, 0.741, 0.816, 0.745, 1.06],
	"hino500":[0.926, 1.183, 1.243, 1.566, 0.0, 0.0, 0.0, 0.0],
	"hinobox":[0.585, 0.957, 0.665, 0.847, 0.691, 1.134, 0.818, 1.179],
	"sonata":[0.456, 0.864, 0.616, 0.792, 0.551, 0.777, 0.818, 0.932],
	"camry":[0.47, 0.841, 0.584, 0.764, 0.416, 0.804, 0.77, 0.943],
	"azera":[0.414, 0.88, 0.611, 0.82, 0.408, 0.875, 0.792, 0.989],
	"prius":[0.426, 0.752, 0.583, 0.81, 0.425, 0.767, 0.868, 1.147],
	"accent":[0.439, 0.759, 0.597, 0.731, 0.54, 0.756, 0.675, 1.0],
	"voyager":[0.437, 0.872, 0.632, 0.739, 0.7, 0.882, 0.713, 0.981],
	"commuter":[0.503, 0.933, 0.828, 1.062, 0.795, 0.953, 0.887, 1.229],
	"quest":[0.0, 0.0, 0.0, 0.0, 0.65, 0.768, 0.819, 1.067],
	"sedan":[0.477, 0.779, 0.547, 0.724, 0.536, 0.759, 0.732, 0.99],
	"hatchback":[0.454, 0.819, 0.696, 0.868, 0.6, 0.755, 0.723, 1.164],
	"suv":[0.422, 0.782, 0.854, 1.072, 0.362, 0.698, 0.689, 0.842],
	"pickup":[0.541, 0.986, 0.696, 0.849, 0.785, 0.968, 0.509, 0.85],
	"microbus":[0.357, 0.852, 0.73, 0.987, 0.715, 0.872, 0.842, 1.196],
	"truck":[0.0, 0.0, 0.0, 0.0, 0.767, 0.993, 0.747, 0.861],
	"ambulance":[0.0, 0.0, 0.0, 0.0, 0.614, 0.812, 0.798, 1.13],
	"local_bus":[0.708, 1.063, 0.665, 0.855, 0.737, 1.079, 1.14, 1.368],
	"scania":[0.66, 1.12, 0.90, 1.14, 1.0, 1.17, 0.92, 2.40],
	"dhaka_bus":[0.63, 1.08, 0.76, 0.98, 0.88, 1.09, 0.92, 1.34],
	"highway_bus":[0.63, 1.08, 0.76, 0.98, 0.88, 1.09, 0.92, 1.34],
}
const FRAMES := {"local_":"local_bus","city_":"dhaka_bus","highway_":"highway_bus","shohagh":"scania"}
static var _simple: bool = false
static var _bodies: Dictionary = {}
static var _glass: Dictionary = {}

static func body(art: String = "", original: Texture2D = null) -> ShaderMaterial:
	if not _bodies.has(art):
		var material := ShaderMaterial.new()
		material.shader = BODY
		material.set_shader_parameter("plates",PLATES)
		material.set_shader_parameter("street_day",STREET_DAY)
		material.set_shader_parameter("street_night",STREET_NIGHT)
		material.set_shader_parameter("clouds",CLOUDS)
		material.set_shader_parameter("simple",_simple)
		if original != null:
			material.set_shader_parameter("art",original)
		elif art != "":
			var path := "res://assets/traffic/buses/%s.jpg" % art
			if ResourceLoader.exists(path):
				material.set_shader_parameter("art",load(path))
		_bodies[art] = material
	return _bodies[art]

static func glass(tint: float = 0.55) -> ShaderMaterial:
	if not _glass.has(tint):
		var pane := ShaderMaterial.new()
		pane.shader = GLASS
		pane.set_shader_parameter("tint",tint)
		pane.set_shader_parameter("street_day",STREET_DAY)
		pane.set_shader_parameter("street_night",STREET_NIGHT)
		pane.set_shader_parameter("clouds",CLOUDS)
		_glass[tint] = pane
	return _glass[tint]

static func wear(model: Node, art: String = "") -> Array[MeshInstance3D]:
	# Returns the parts that carry paint and lamps.
	var parts: Array[MeshInstance3D] = []
	for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		for surface in part.mesh.get_surface_count():
			var source := part.mesh.surface_get_material(surface)
			if source != null and source.resource_name == "glass":
				part.set_surface_override_material(surface,glass())
			elif source is BaseMaterial3D and source.resource_name.begins_with("finish_"):
				# Retain the source UV atlas for paint, seams and baked occlusion on both LODs.
				var atlas := (source as BaseMaterial3D).albedo_texture
				part.set_surface_override_material(surface,body(source.resource_name,atlas))
			elif source != null and source.resource_name == "body":
				part.set_surface_override_material(surface,body(art))
		if part.name.begins_with("body") or part.name.begins_with("wheels_static"):
			parts.append(part)
	return parts

static func paint(parts: Array[MeshInstance3D], tone: Color, plate: int) -> void:
	for part in parts:
		part.set_instance_shader_parameter("paint",tone)
		part.set_instance_shader_parameter("plate",float(plate%16))

static func frame(model_key: String) -> String:
	# The body under a livery.
	for prefix: String in FRAMES:
		if model_key.begins_with(prefix):
			return FRAMES[prefix]
	return model_key

static func seat(parts: Array[MeshInstance3D], model: String, number: int) -> void:
	# The cabin of this model, with its own set of passengers.
	var room: Array = CABINS.get(model,[])
	var lens: Array = LENSES.get(model,[0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0])
	for part in parts:
		part.set_instance_shader_parameter("head_lens",Vector4(lens[0],lens[1],lens[2],lens[3]))
		part.set_instance_shader_parameter("tail_lens",Vector4(lens[4],lens[5],lens[6],lens[7]))
		part.set_instance_shader_parameter("cabin",Vector4(room[0],room[1],room[2],room[3]) if not room.is_empty() else Vector4(0.7,1.2,0.9,0.0))
		part.set_instance_shader_parameter("crew",Vector4(room[4],room[5],room[6],float(number%97)) if not room.is_empty() else Vector4.ZERO)

static func set_simple(on: bool) -> void:
	# Low graphics: only the light of the opposite windows, no seats or people.
	_simple = on
	for material: ShaderMaterial in _bodies.values():
		material.set_shader_parameter("simple",on)

static func hang(parts: Array[MeshInstance3D], model_key: String) -> void:
	for part in parts:
		part.set_instance_shader_parameter("drape",DRAPES.get(model_key,Color(0,0,0,0)))

static func roll(parts: Array[MeshInstance3D], metres: float) -> void:
	# The mirrored street repeats after 192 m.
	for part in parts:
		part.set_instance_shader_parameter("travel",fposmod(metres,192.0))

static func signal_to(parts: Array[MeshInstance3D], state: Vector4) -> void:
	for part in parts:
		part.set_instance_shader_parameter("signals",state)

