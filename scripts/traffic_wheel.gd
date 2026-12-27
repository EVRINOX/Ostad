class_name TrafficWheel
extends RefCounted

# Retain the artist wheel pivots, track, tyre radius and axial envelope.
# A single cached, texture-free surface replaces only the rotating near LOD.
const SIDES := 24
const FINISH := preload("res://assets/traffic_wheel.gdshader")
const PROFILE: Array[Vector2] = [
	Vector2(-0.72,0), Vector2(-0.72,0.25), Vector2(-0.88,0.60),
	Vector2(-1,0.72), Vector2(-0.70,0.96), Vector2(-0.46,1),
	Vector2(0.46,1), Vector2(0.70,0.96), Vector2(1,0.72),
	Vector2(0.88,0.60), Vector2(0.72,0.25), Vector2(0.72,0)
]
static var _cache: Dictionary = {}
static var _finish: ShaderMaterial

static func refine(wheel: MeshInstance3D, radius: float, heavy: bool) -> void:
	if wheel.mesh == null or radius < 0.1:
		return
	var bounds := wheel.mesh.get_aabb()
	var width := bounds.size.x
	if width < 0.04 or width > radius*2.0:
		return
	var key := Vector4(roundf(radius*1000),roundf(width*1000),roundf(bounds.get_center().x*1000),float(heavy))
	if not _cache.has(key):
		_cache[key] = _create(radius,width,bounds.get_center().x,heavy)
	# Keep the original pivot/origin and any authored wheel/axle animation.
	wheel.mesh = _cache[key]
	wheel.material_override = null
	wheel.set_surface_override_material(0,null)

static func _create(radius: float, width: float, center: float, heavy: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in PROFILE.size()-1:
		for spoke in SIDES:
			if PROFILE[ring].y > 0.0:
				_vertex(st,ring,spoke,radius,width,center,heavy)
				_vertex(st,ring+1,spoke,radius,width,center,heavy)
				_vertex(st,ring,spoke+1,radius,width,center,heavy)
			if PROFILE[ring+1].y > 0.0:
				_vertex(st,ring,spoke+1,radius,width,center,heavy)
				_vertex(st,ring+1,spoke,radius,width,center,heavy)
				_vertex(st,ring+1,spoke+1,radius,width,center,heavy)
	st.index()
	if _finish == null:
		_finish = ShaderMaterial.new()
		_finish.shader = FINISH
	st.set_material(_finish)
	var mesh := st.commit()
	mesh.set_meta("realistic_traffic_wheel",true)
	return mesh

static func _vertex(st: SurfaceTool, ring: int, spoke: int, radius: float, width: float, center: float, heavy: bool) -> void:
	var p := PROFILE[ring]
	var a := PROFILE[maxi(0,ring-1)]
	var b := PROFILE[mini(PROFILE.size()-1,ring+1)]
	var tangent := Vector2((b.x-a.x)*width*0.5,(b.y-a.y)*radius)
	var normal := Vector2(-tangent.y,tangent.x).normalized()
	var angle := TAU*float(spoke)/SIDES
	var direction := Vector2(cos(angle),sin(angle))
	st.set_normal(Vector3(normal.x,direction.x*normal.y,direction.y*normal.y))
	st.set_uv(Vector2(float(spoke)/SIDES,p.y))
	st.set_uv2(Vector2(float(heavy),(p.x+1.0)*0.5))
	st.add_vertex(Vector3(center+p.x*width*0.5,direction.x*p.y*radius,direction.y*p.y*radius))
