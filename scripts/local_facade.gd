class_name LocalFacade
extends RefCounted

# The original low-poly shell/atlas remains intact. These reusable mesh resources
# replace the photographed commercial frontage at driving distance with real depth.
const SIGNS := {
	"tea_stall": ["চায়ের দোকান", 3.95, 0.40, 2.51, 1.73, "254638", "f0e8ce"],
	"grocery_shop": ["মুদি দোকান", 3.94, 0.56, 3.25, 2.61, "244c65", "f5e9ce"],
	"fruit_shop": ["ফলের দোকান", 5.1, 0.48, 2.53, 1.36, "eee2bb", "3c402b"],
	"fish_market": ["মাছ বাজার", 7.1, 0.48, 2.87, 3.22, "204762", "f2edda"],
	"garment_factory": ["GARMENT FACTORY", 7.0, 0.58, 3.47, 4.77, "d8d0bd", "293f43"],
	"community_bank": ["কমিউনিটি ব্যাংক", 7.75, 0.71, 3.10, 3.37, "1c483e", "e7d8aa"],
	"commercial_office": ["COMMERCIAL CENTRE", 9.3, 0.62, 3.35, 4.43, "22383e", "e1e7e5"],
	"jewellery_shop": ["স্বর্ণালংকার", 5.28, 0.78, 3.10, 2.64, "542c2d", "e8c98b"],
	"pharmacy": ["ফার্মেসি", 4.95, 0.62, 3.03, 2.46, "24604d", "f4f0db"],
}
static var _cache: Dictionary = {}
static var _letter_cache: Dictionary = {}

static func _box(buf: QuadMesh3D, center: Vector3, size: Vector3, tint: Color) -> void:
	var h := size*0.5
	for n: Vector3 in [Vector3.RIGHT,Vector3.LEFT,Vector3.UP,Vector3.DOWN,Vector3.FORWARD,Vector3.BACK]:
		var u := Vector3.RIGHT if absf(n.x)<0.5 else Vector3.BACK
		var v := n.cross(u)
		var face := center+n*h
		var du := u*h
		var dv := v*h
		var uv := Vector2(du.length(),dv.length())*0.8
		buf.quad(face-du-dv,face+du-dv,face-du+dv,face+du+dv,n,Vector2.ZERO,Vector2(uv.x,0),Vector2(0,uv.y),uv,tint)

static func _pane(frame: QuadMesh3D, glass: QuadMesh3D, x: float, y: float, z: float, w: float, h: float, color: Color, divided: bool = true) -> void:
	_box(glass,Vector3(x,y,z),Vector3(w,h,0.04),Color("344c56"))
	for dx in [-w*0.5,w*0.5]:
		_box(frame,Vector3(x+dx,y,z+0.036),Vector3(0.09,h+0.09,0.09),color)
	for dy in [-h*0.5,h*0.5]:
		_box(frame,Vector3(x,y+dy,z+0.036),Vector3(w,0.09,0.09),color)
	if divided:
		_box(frame,Vector3(x,y,z+0.036),Vector3(0.055,h,0.09),color)

# Small, faceted solids with curved silhouettes, batched with the metal/paint
# surface. A low-poly ellipsoid gives produce volume instead of a picture card.
static func _produce(buf: QuadMesh3D, center: Vector3, radius: Vector3, tint: Color) -> void:
	for ring in 3:
		var a := -PI*0.5+PI*float(ring)/3.0
		var b := -PI*0.5+PI*float(ring+1)/3.0
		for side in 8:
			var u := TAU*float(side)/8.0
			var v := TAU*float(side+1)/8.0
			var na := Vector3(cos(a)*cos(u),sin(a),cos(a)*sin(u))
			var nb := Vector3(cos(a)*cos(v),sin(a),cos(a)*sin(v))
			var nc := Vector3(cos(b)*cos(u),sin(b),cos(b)*sin(u))
			var nd := Vector3(cos(b)*cos(v),sin(b),cos(b)*sin(v))
			var n := (na+nb+nc+nd).normalized()
			buf.quad(center+na*radius,center+nb*radius,center+nc*radius,center+nd*radius,n,Vector2.ZERO,Vector2(1,0),Vector2(0,1),Vector2.ONE,tint)

static func _shelf(wall: QuadMesh3D, metal: QuadMesh3D, x: float, y: float, z: float, width: float, tint: Color) -> void:
	_box(wall,Vector3(x,y,z),Vector3(width,0.065,0.28),tint)
	_box(metal,Vector3(x,y+0.05,z+0.13),Vector3(width,0.035,0.035),tint.darkened(0.25))

static func _product_face(buf: QuadMesh3D, x: float, y: float, z: float, w: float, h: float, code: int) -> void:
	# Sample packaging detail from the original generated atlas grocery cell;
	# only its actual 3D front is textured, not the entire storefront plane.
	var u := 0.78+float(code%7)*0.028
	var v := 0.067+float(code%3)*0.022
	buf.quad(Vector3(x-w*0.5,y-h*0.5,z),Vector3(x+w*0.5,y-h*0.5,z),Vector3(x-w*0.5,y+h*0.5,z),Vector3(x+w*0.5,y+h*0.5,z),Vector3.BACK,Vector2(u,v+0.016),Vector2(u+0.012,v+0.016),Vector2(u,v),Vector2(u+0.012,v),Color.WHITE)

static func _shop_contents(key: String, wall: QuadMesh3D, metal: QuadMesh3D, labels: QuadMesh3D) -> void:
	# Retain the original photo as a deep background only. Visible foreground
	# surfaces have uneven, small metric-sized real geometry and material detail.
	if key == "fruit_shop":
		var palettes := [Color("c37d29"),Color("a6402c"),Color("648038"),Color("c3a644")]
		for i in 4:
			var x := -1.86+i*1.24
			for j in 9:
				var px := x-0.32+float(j%4)*0.21+float((j*7)%3)*0.022
				var pz := 1.42+float(j/4)*0.16
				var y := 1.02+float((j*3)%5)*0.018
				var r := 0.085+float(j%3)*0.013
				_produce(metal,Vector3(px,y,pz),Vector3(r,r*0.85,r),palettes[i].lightened(float(j%3)*0.035))
		# Short stacked timber display rails with a real edge, not covering the back.
		_shelf(wall,metal,-1.21,1.30,1.35,2.14,Color("75604a"))
		_shelf(wall,metal,1.21,1.30,1.35,2.14,Color("75604a"))
		for j in 14:
			var x := -2.12+j*0.32
			var r := 0.075+float(j%3)*0.014
			_produce(metal,Vector3(x,1.43+float(j%2)*0.045,1.50),Vector3(r,r*0.90,r),palettes[j%4])
	elif key == "fish_market":
		# Irregular silver fish laid on the original actual steel counters.
		for x in [-2.55,0.0,2.55]:
			for j in 5:
				var px: float = x-0.66+float(j)*0.31
				var pz := 2.25+float(j%2)*0.14
				_produce(metal,Vector3(px,1.103,pz),Vector3(0.075,0.042,0.18),Color("9caca8").darkened(float(j%3)*0.07))
				var fin := Color("778e8e")
				# Small tapered tail is an actual raised piece.
				_produce(metal,Vector3(px,1.10,pz-0.20),Vector3(0.086,0.025,0.065),fin)
	elif key in ["grocery_shop","tea_stall"]:
		var is_tea := key == "tea_stall"
		var z := 1.64 if is_tea else 2.36
		var width := 3.5 if is_tea else 3.8
		var packs := [Color("92583a"),Color("b49b49"),Color("6f8550"),Color("4c7383"),Color("c0b0a1")]
		for k in (1 if is_tea else 2):
			var level := (1.46 if is_tea else 1.20)+k*0.57
			_shelf(wall,metal,0,level,z+0.10,width,Color("6c5844"))
			for j in 13:
				var px := -width*0.44+j*width*0.073
				var h := 0.15+float((j+k)%4)*0.052
				var w := 0.11+float((j+k)%3)*0.045
				var c: Color = packs[(j+k*3)%packs.size()].darkened(float(j%3)*0.07)
				if j%4 == 0:
					_produce(metal,Vector3(px,level+0.055+h*0.5,z+0.13),Vector3(w*0.5,h*0.5,0.065),c)
				else:
					_box(metal,Vector3(px,level+0.055+h*0.5,z+0.13),Vector3(w,h,0.14),c)
					_product_face(labels,px,level+0.055+h*0.5,z+0.202,w*0.92,h*0.85,j+k*13)

static func _mesh(key: String) -> ArrayMesh:
	var wall := QuadMesh3D.new()
	var metal := QuadMesh3D.new()
	var glass := QuadMesh3D.new()
	var labels := QuadMesh3D.new()
	var concrete := Color("b2aa98")
	var trim := Color("4e5556")
	_shop_contents(key,wall,metal,labels)
	if key == "community_bank":
		_box(wall,Vector3(0,3.10,3.05),Vector3(8.48,5.80,0.12),Color("c6c0b2"))
		for x in [-2.61,0.0,2.61]:
			_pane(metal,glass,x,4.54,3.15,2.28,1.96,trim)
		for x in [-2.58,0.0,2.58]:
			_pane(metal,glass,x,1.46,3.16,2.21,2.31,trim)
		for x in [-4.04,-1.32,1.32,4.04]:
			_box(wall,Vector3(x,2.98,3.18),Vector3(0.26,5.50,0.25),Color("e0d7c4"))
		_box(wall,Vector3(0,2.67,3.36),Vector3(8.45,0.18,0.75),concrete)
		_box(wall,Vector3(0,2.58,3.61),Vector3(3.20,0.10,0.78),Color("d4c9ad"))
		for x in [-0.83,0.83]:
			_box(metal,Vector3(x,1.12,3.26),Vector3(0.045,0.41,0.09),Color("b9b5a9"))
		for x in [-2.61,0.0,2.61]:
			_box(wall,Vector3(x,3.52,3.20),Vector3(2.39,0.105,0.27),Color("aaa69b"))
		for y in [0.10,0.22]:
			_box(wall,Vector3(0,y,3.54),Vector3(2.88,0.12,1.10-y),Color("b9b09b"))
	elif key == "commercial_office":
		_box(wall,Vector3(0,6.20,3.96),Vector3(10.36,12.0,0.12),Color("b9b9b5"))
		for floor in 3:
			for x in [-3.43,0.0,3.43]:
				_pane(metal,glass,x,4.95+float(floor)*2.68,4.06,3.12,2.24,Color("717c7d"))
			_box(wall,Vector3(0,3.68+floor*2.68,4.13),Vector3(10.36,0.19,0.23),Color("d6d5ce"))
		for x in [-3.42,0.0,3.42]:
			_pane(metal,glass,x,1.57,4.06,3.08,2.56,trim)
		for x in [-5.0,-1.72,1.72,5.0]:
			# Break vertical fins around fascia, leaving clear lettering.
			_box(wall,Vector3(x,7.95,4.19),Vector3(0.20,8.55,0.23),Color("dedbd0"))
			_box(wall,Vector3(x,1.48,4.19),Vector3(0.20,2.55,0.23),Color("c0c1b8"))
		_box(metal,Vector3(0,2.91,4.34),Vector3(10.2,0.16,0.78),trim)
		for x in [-3.43,0.0,3.43]:
			for floor in 3:
				# More slender mullions and warm shaded horizontal spandrels.
				_box(metal,Vector3(x,5.28+floor*2.68,4.14),Vector3(3.10,0.05,0.06),Color("89908c"))
		for x in [-0.48,0.48]:
			_box(metal,Vector3(x,1.22,4.16),Vector3(0.055,0.45,0.08),Color("b9b7af"))
	elif key == "garment_factory":
		_box(wall,Vector3(0,2.80,4.55),Vector3(13.97,5.20,0.10),Color("a49a89"))
		for x in [-5.2,-1.75,1.75,5.2]:
			_pane(metal,glass,x,4.60,4.64,2.65,1.02,trim)
		for x in [-4.42,0.0,4.42]:
			_box(metal,Vector3(x,1.70,4.65),Vector3(3.85,2.87,0.08),Color("8a908b"))
			for r in 18:
				_box(metal,Vector3(x,0.33+r*0.155,4.71),Vector3(3.84,0.022,0.045),Color("6b7371"))
			for dx in [-1.94,1.94]:
				_box(metal,Vector3(x+dx,1.71,4.73),Vector3(0.10,2.96,0.12),trim)
		_box(wall,Vector3(0,3.13,4.78),Vector3(13.92,0.16,0.47),concrete)
	elif key in ["pharmacy","jewellery_shop"]:
		# Retain original product displays; add physically projected frames instead
		# of obscuring all of the shop contents behind an opaque glass sheet.
		var w := 5.15 if key == "pharmacy" else 5.75
		var z := 2.30 if key == "pharmacy" else 2.48
		var frame_color := Color("636c66") if key == "pharmacy" else Color("ad8751")
		for x in [-w*0.46,-w*0.17,w*0.17,w*0.46]:
			_box(metal,Vector3(x,1.39,z),Vector3(0.075,2.43,0.13),frame_color)
		_box(metal,Vector3(0,2.53,z),Vector3(w*0.94,0.075,0.13),frame_color)
		_box(metal,Vector3(0,0.25,z),Vector3(w*0.94,0.13,0.16),frame_color)
	var sign: Array = SIGNS[key]
	var w: float = sign[1]
	var h: float = sign[2]
	var at := Vector3(0,sign[3],sign[4])
	_box(metal,at,Vector3(w+0.10,h+0.08,0.10),Color(sign[6]).darkened(0.30))
	_box(metal,at+Vector3.BACK*0.06,Vector3(w,h,0.035),Color(sign[5]))
	var mesh := ArrayMesh.new()
	var plaster := Geometry.material(Color.WHITE,0.84)
	plaster.albedo_texture = preload("res://assets/textures/wall_plaster.jpg")
	plaster.vertex_color_use_as_albedo = true
	plaster.vertex_color_is_srgb = true
	var steel := Geometry.material(Color.WHITE,0.49,0.24)
	steel.vertex_color_use_as_albedo = true
	steel.vertex_color_is_srgb = true
	var glazing := ShaderMaterial.new()
	glazing.shader = preload("res://assets/architecture_glass.gdshader")
	wall.commit(mesh,plaster)
	metal.commit(mesh,steel)
	glass.commit(mesh,glazing)
	if not labels.empty():
		var atlas := Geometry.textured_material(preload("res://assets/scenery/local_environment/textures/Bangladesh_Environment_Atlas.jpg"),0.68)
		labels.commit(mesh,atlas)
	return mesh

static func attach(model: Node3D, key: String) -> void:
	if not SIGNS.has(key):
		return
	if not _cache.has(key):
		_cache[key] = _mesh(key)
	var instance := MeshInstance3D.new()
	instance.name = "ArchitecturalFacade"
	instance.mesh = _cache[key]
	instance.set_meta("architecture_detail",true)
	instance.visibility_range_end = 90.0
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(instance)
	var sign: Array = SIGNS[key]
	var letters: MeshInstance3D
	if _letter_cache.has(key):
		letters = MeshInstance3D.new()
		letters.mesh = _letter_cache[key][0]
		letters.transform = _letter_cache[key][1]
		letters.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		letters = ArchitectureSign.letters(sign[0],sign[1],sign[2],Color(sign[6]))
		_letter_cache[key] = [letters.mesh,letters.transform]
	letters.name = "RaisedSignLetters"
	letters.position += Vector3(0,sign[3],float(sign[4])+0.078)
	letters.visibility_range_end = 90.0
	letters.set_meta("architecture_detail",true)
	model.add_child(letters)
