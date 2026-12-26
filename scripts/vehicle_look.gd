class_name VehicleLook
extends RefCounted

# Puts the shared vehicle materials on a model from tools/build_vehicles.py and drives its lamps.
const BODY := preload("res://assets/vehicle.gdshader")
const GLASS := preload("res://assets/vehicle_glass.gdshader")
const PLATES := preload("res://assets/traffic/plates.png")
static var _bodies: Dictionary = {}
static var _glass: ShaderMaterial

static func body(art: String = "", original: Texture2D = null) -> ShaderMaterial:
	if not _bodies.has(art):
		var material := ShaderMaterial.new()
		material.shader = BODY
		material.set_shader_parameter("plates",PLATES)
		if original != null:
			material.set_shader_parameter("art",original)
		elif art != "":
			material.set_shader_parameter("art",load("res://assets/traffic/buses/%s.jpg" % art))
		_bodies[art] = material
	return _bodies[art]

static func glass() -> ShaderMaterial:
	if _glass == null:
		_glass = ShaderMaterial.new()
		_glass.shader = GLASS
	return _glass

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

static func signal_to(parts: Array[MeshInstance3D], state: Vector4) -> void:
	for part in parts:
		part.set_instance_shader_parameter("signals",state)
