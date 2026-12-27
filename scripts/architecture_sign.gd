class_name ArchitectureSign
extends RefCounted

const FONT := preload("res://assets/fonts/NotoSansBengali-Regular.ttf")

# Real extruded, lit letters. Fit the shaped text (including Bangla ligatures),
# not its character count, to the physical board.
static func letters(title: String, width: float, height: float, tint: Color) -> MeshInstance3D:
	var mesh := TextMesh.new()
	mesh.font = FONT
	mesh.font_size = 48
	mesh.pixel_size = 0.006
	mesh.curve_step = 2.0
	mesh.depth = 0.018
	mesh.text = title
	mesh.material = Geometry.material(tint,0.48,0.15)
	var bounds := mesh.get_aabb()
	var fit := minf(width*0.88/maxf(bounds.size.x,0.01),height*0.66/maxf(bounds.size.y,0.01))
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.scale = Vector3(fit,fit,1.0)
	instance.position = Vector3(-bounds.get_center().x*fit,-bounds.get_center().y*fit,-bounds.position.z+0.008)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance
