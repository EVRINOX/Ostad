class_name LocalEnvironment
extends RefCounted

# Original illustrative Bangladesh scenery, not surveyed locations. Imported models face +Z.
# Dimensions conservatively enclose all three LODs, including awnings, steps and rooftop props.
const SIZES := {
	"tea_stall": Vector3(4.69, 3.16, 4.76),
	"grocery_shop": Vector3(4.56, 4.7, 6.1),
	"fruit_shop": Vector3(5.91, 3.08, 4.85),
	"fish_market": Vector3(8.37, 3.61, 6.70),
	"garment_factory": Vector3(14.67, 6.88, 10.24),
	"community_bank": Vector3(8.86, 6.97, 8.4),
	"commercial_office": Vector3(11.27, 13.31, 10.65),
	"jewellery_shop": Vector3(6.06, 3.94, 6.14),
	"pedestrian_bridge": Vector3(27.61, 8.23, 2.54),
	"pharmacy": Vector3(6.03, 3.7, 5.66),
}
const SHOPS := ["grocery_shop", "fruit_shop", "pharmacy", "jewellery_shop", "fish_market", "community_bank"]
const LARGE := ["commercial_office", "garment_factory", "community_bank"]
const SCENES := {
	"tea_stall": [
		preload("res://assets/scenery/local_environment/assets/tea_stall/tea_stall_LOD0.glb"),
		preload("res://assets/scenery/local_environment/assets/tea_stall/tea_stall_LOD1.glb"),
		preload("res://assets/scenery/local_environment/assets/tea_stall/tea_stall_LOD2.glb"),
	],
	"grocery_shop": [
		preload("res://assets/scenery/local_environment/assets/grocery_shop/grocery_shop_LOD0.glb"),
		preload("res://assets/scenery/local_environment/assets/grocery_shop/grocery_shop_LOD1.glb"),
		preload("res://assets/scenery/local_environment/assets/grocery_shop/grocery_shop_LOD2.glb"),
	],
	"fruit_shop": [
		preload("res://assets/scenery/local_environment/assets/fruit_shop/fruit_shop_LOD0.glb"),
		preload("res://assets/scenery/local_environment/assets/fruit_shop/fruit_shop_LOD1.glb"),
		preload("res://assets/scenery/local_environment/assets/fruit_shop/fruit_shop_LOD2.glb"),
	],
	"fish_market": [
		preload("res://assets/scenery/local_environment/assets/fish_market/fish_market_LOD0.glb"),
		preload("res://assets/scenery/local_environment/assets/fish_market/fish_market_LOD1.glb"),
		preload("res://assets/scenery/local_environment/assets/fish_market/fish_market_LOD2.glb"),
	],
	"garment_factory": [
		preload("res://assets/scenery/local_environment/assets/garment_factory/garment_factory_LOD0.glb"),
		preload("res://assets/scenery/local_environment/assets/garment_factory/garment_factory_LOD1.glb"),
		preload("res://assets/scenery/local_environment/assets/garment_factory/garment_factory_LOD2.glb"),
	],
	"community_bank": [
		preload("res://assets/scenery/local_environment/assets/community_bank/community_bank_LOD0.glb"),
		preload("res://assets/scenery/local_environment/assets/community_bank/community_bank_LOD1.glb"),
		preload("res://assets/scenery/local_environment/assets/community_bank/community_bank_LOD2.glb"),
	],
	"commercial_office": [
		preload("res://assets/scenery/local_environment/assets/commercial_office/commercial_office_LOD0.glb"),
		preload("res://assets/scenery/local_environment/assets/commercial_office/commercial_office_LOD1.glb"),
		preload("res://assets/scenery/local_environment/assets/commercial_office/commercial_office_LOD2.glb"),
	],
	"jewellery_shop": [
		preload("res://assets/scenery/local_environment/assets/jewellery_shop/jewellery_shop_LOD0.glb"),
		preload("res://assets/scenery/local_environment/assets/jewellery_shop/jewellery_shop_LOD1.glb"),
		preload("res://assets/scenery/local_environment/assets/jewellery_shop/jewellery_shop_LOD2.glb"),
	],
	"pedestrian_bridge": [
		preload("res://assets/scenery/local_environment/assets/pedestrian_bridge/pedestrian_bridge_LOD0.glb"),
		preload("res://assets/scenery/local_environment/assets/pedestrian_bridge/pedestrian_bridge_LOD1.glb"),
		preload("res://assets/scenery/local_environment/assets/pedestrian_bridge/pedestrian_bridge_LOD2.glb"),
	],
	"pharmacy": [
		preload("res://assets/scenery/local_environment/assets/pharmacy/pharmacy_LOD0.glb"),
		preload("res://assets/scenery/local_environment/assets/pharmacy/pharmacy_LOD1.glb"),
		preload("res://assets/scenery/local_environment/assets/pharmacy/pharmacy_LOD2.glb"),
	],
}
const BRIDGE_COLLISION := preload("res://assets/scenery/local_environment/assets/pedestrian_bridge/pedestrian_bridge_collision.glb")

static func candidates(kind: int, floors: int, code: int) -> Array[String]:
	var choices: Array[String] = []
	if kind == 6:
		choices = ["fish_market", "grocery_shop"]
	elif kind == 1 and floors <= 3:
		choices.assign(SHOPS)
	elif kind == 1 and floors in [4, 5]:
		choices.assign(LARGE)
	else:
		return choices
	# Rotate the options deterministically and try a smaller alternative if the plot is narrow.
	for i in code % choices.size():
		choices.push_back(choices.pop_front())
	return choices

static func make_model(key: String) -> Node3D:
	var model := Node3D.new()
	model.name = key
	model.set_meta("local_environment", key)
	var levels: Array = SCENES[key]
	for i in levels.size():
		var scene: PackedScene = levels[i]
		var level := scene.instantiate() as Node3D
		# Static GLB wrapper nodes add no runtime behaviour. Preserve each
		# authored transform while flattening the three LODs into one root.
		model.add_child(level)
		for mesh: MeshInstance3D in level.find_children("*", "MeshInstance3D", true, false):
			var relative := mesh.transform
			var ancestor := mesh.get_parent() as Node3D
			while ancestor != model:
				relative = ancestor.transform * relative
				ancestor = ancestor.get_parent() as Node3D
			mesh.owner = null
			mesh.get_parent().remove_child(mesh)
			model.add_child(mesh)
			mesh.transform = relative
			mesh.visibility_range_begin = 0.0 if i == 0 else (35.0 if i == 1 else 90.0)
			mesh.visibility_range_end = 35.0 if i == 0 else (90.0 if i == 1 else 0.0)
			# No overlap, fade or extra material pass. Shadow only in the near band.
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if i == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		level.free()
	LocalFacade.attach(model,key)
	if key == "pedestrian_bridge":
		var collision := BRIDGE_COLLISION.instantiate() as Node3D
		var body := StaticBody3D.new()
		body.name = "BridgeCollision"
		model.add_child(body)
		for mesh: MeshInstance3D in collision.find_children("*", "MeshInstance3D", true, false):
			var shape := CollisionShape3D.new()
			shape.shape = mesh.mesh.create_trimesh_shape()
			(shape.shape as ConcavePolygonShape3D).backface_collision = true
			body.add_child(shape)
			shape.transform = mesh.transform
		collision.free()
	return model

# Illustrative footbridge: central span crosses the selected road; no solid
# reservation across the deck. All supports and the approach envelope must be clear.
static func bridge_clear(site: Vector2, road: RoadNetwork.Road, network: RoadNetwork, solids: SolidIndex, height_at: Callable, is_water: Callable) -> bool:
	var level: float = height_at.call(site)
	var across := road.dir.orthogonal()
	for x in range(-14, 15):
		for z in [-1.5, 0.0, 1.5]:
			var point := site + across * float(x) + road.dir * float(z)
			if not solids.clear(point, 0.65) or is_water.call(point) or absf(float(height_at.call(point)) - level) > 0.22:
				return false
			# Columns at ±5.5 m; stairs extend outwards from the deck.
			if absf(float(x)) >= 5.0 and network.on_carriageway(point, 1.3):
				return false
			for other: RoadNetwork.Road in network.near(point):
				if other == road:
					continue
				var hit := Geometry2D.get_closest_point_to_segment(point, other.a, other.b)
				if hit.distance_to(point) < other.half + 1.3:
					return false
	return true


# Modular pedestrian span for wider streets. The two staircases run along
# the sidewalk, so deck width can vary without stretching stair treads.
static func make_span_bridge(half_span: float) -> Node3D:
	var root := Node3D.new()
	root.name = "MappedPedestrianBridge"
	var concrete := QuadMesh3D.new()
	var steel := QuadMesh3D.new()
	var deck_y := 5.65
	var total := half_span*2.0+0.7
	_span_box(concrete,Vector3(0,deck_y-0.20,0),Vector3(total,0.40,2.6))
	for z: float in [-1.25,1.25]:
		_span_box(steel,Vector3(0,deck_y+1.03,z),Vector3(total,0.09,0.09))
		_span_box(steel,Vector3(0,deck_y+0.51,z),Vector3(total,0.045,0.045))
		for i in maxi(2,ceili(total/1.5))+1:
			var x := lerpf(-total*0.5,total*0.5,float(i)/maxi(2,ceili(total/1.5)))
			_span_box(steel,Vector3(x,deck_y+0.50,z),Vector3(0.045,1.0,0.045))
	for side: float in [-1.0,1.0]:
		var x := half_span*side
		_span_box(concrete,Vector3(x,deck_y*0.5-0.25,0),Vector3(0.62,deck_y-0.50,0.75))
		_span_box(concrete,Vector3(x,deck_y-0.20,1.45),Vector3(2.0,0.40,0.8))
		# 32 real treads; underside remains open and ground width is not blocked.
		const STEPS := 32
		for i in STEPS:
			var height := deck_y*(1.0-float(i)/STEPS)
			var z := 1.85+(float(i)+0.5)*0.29
			_span_box(concrete,Vector3(x,height-0.094,z),Vector3(1.9,0.188,0.29))
			if i%4 == 0:
				for rim: float in [-0.93,0.93]:
					_span_box(steel,Vector3(x+rim,height+0.48,z),Vector3(0.045,0.96,0.045))
		for rim: float in [-0.93,0.93]:
			# Diagonal rail aligned with the stair slope, batched rather than individual nodes.
			var a := Vector3(x+rim,deck_y+0.98,1.85)
			var b := Vector3(x+rim,0.98,1.85+STEPS*0.29)
			_span_rail(steel,a,b,0.055)
		_span_box(concrete,Vector3(x,0.15,12.0),Vector3(1.9,0.30,1.4))
	var mesh := ArrayMesh.new()
	var mat := Geometry.textured_material(preload("res://assets/textures/lane_concrete.jpg"),0.94)
	mat.albedo_color = Color("b4b2a6")
	concrete.commit(mesh,mat)
	steel.commit(mesh,Geometry.material(Color("586564"),0.58,0.28))
	var visible := MeshInstance3D.new()
	visible.mesh = mesh
	visible.visibility_range_end = 180.0
	root.add_child(visible)
	var body := StaticBody3D.new()
	body.name = "BridgeCollision"
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	(shape.shape as ConcavePolygonShape3D).backface_collision = true
	body.add_child(shape)
	root.add_child(body)
	return root

static func _span_box(target: QuadMesh3D, center: Vector3, size: Vector3) -> void:
	var half := size*0.5
	for normal: Vector3 in [Vector3.UP,Vector3.DOWN,Vector3.LEFT,Vector3.RIGHT,Vector3.FORWARD,Vector3.BACK]:
		var u := Vector3.RIGHT if absf(normal.x)<0.5 else Vector3.FORWARD
		var v := normal.cross(u)
		var a := center+normal*half+u*half+v*half
		var b := center+normal*half-u*half+v*half
		var c := center+normal*half+u*half-v*half
		var d := center+normal*half-u*half-v*half
		target.quad(a,b,c,d,normal,Vector2.ZERO,Vector2(size.length()*0.3,0),Vector2(0,1),Vector2(size.length()*0.3,1))

static func _span_rail(target: QuadMesh3D, a: Vector3, b: Vector3, width: float) -> void:
	var axis := (b-a).normalized()
	var side := Vector3.RIGHT*width*0.5
	var up := axis.cross(Vector3.RIGHT)*width*0.5
	for pair: Array in [[side,up],[-side,up],[up,side],[-up,side]]:
		var out: Vector3 = pair[0]
		var edge: Vector3 = pair[1]
		target.quad(a+out-edge,b+out-edge,a+out+edge,b+out+edge,out.normalized(),Vector2.ZERO,Vector2(1,0),Vector2(0,1),Vector2.ONE)
