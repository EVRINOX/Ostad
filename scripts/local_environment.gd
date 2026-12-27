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
		model.add_child(level)
		for mesh: MeshInstance3D in level.find_children("*", "MeshInstance3D", true, false):
			mesh.visibility_range_begin = 0.0 if i == 0 else (35.0 if i == 1 else 90.0)
			mesh.visibility_range_end = 35.0 if i == 0 else (90.0 if i == 1 else 0.0)
			# No overlap, fade or extra material pass. Shadow only in the near band.
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if i == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
