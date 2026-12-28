class_name BuildingMesher
extends RefCounted

# Extrudes mapped footprints into plausible Dhaka blocks: 3 m floors and bays, shops on busy
# streets, sunshades, balconies, parapets, stair heads and roof tanks. Only the footprint and any
# tagged height are map data; storeys of untagged buildings and all facades are illustrative.
const FLOOR: float = 3.0
const SHOP: float = 3.2
const PLAIN_TYPES: Array[String] = ["shed","garage","garages","warehouse","roof","hut","industrial","construction","hangar"]
const INSTITUTIONS: Array[String] = ["school","university","college","hospital","mosque","church","temple","government","civic","dormitory","kindergarten","public"]
const PAINTS: Array[Color] = [Color("#d8d6cc"),Color("#d3c39e"),Color("#cbb084"),Color("#c9a593"),Color("#a9bda9"),
	Color("#a8b9c4"),Color("#bfb9ab"),Color("#a59e92"),Color("#d2bd7c"),Color("#b98f78"),Color("#97a79d"),Color("#dccdb0")]

var net: RoadNetwork
var terrain: TerrainGrid
var origin: Vector2
# Balconies, sunshades and roof tanks are reserved for the main Dhaka map.
var detailed: bool = true
var plaster := QuadMesh3D.new()
var brick := QuadMesh3D.new()
var office := QuadMesh3D.new()
var plain := QuadMesh3D.new()
var shops := QuadMesh3D.new()
var roofs := QuadMesh3D.new()
var dark := QuadMesh3D.new()
var apartment := QuadMesh3D.new()
var school := QuadMesh3D.new()
var mosque := QuadMesh3D.new()
var signs := QuadMesh3D.new()
var hospital := QuadMesh3D.new()
var paving := QuadMesh3D.new()
var rail := QuadMesh3D.new()
# Small street-front pieces, grouped in 50 m blocks that are only drawn close to the camera.
const BLOCK: float = 50.0
var fine: Dictionary = {}
var fine_plain: QuadMesh3D
var fine_rail: QuadMesh3D
var fine_dark: QuadMesh3D
var fine_posters: QuadMesh3D
# Charging forecourts for the traffic simulation: centre, facing, width, depth, bays.
var stations: Array[Dictionary] = []
# Slim posts people walk round: x, z, radius.
var posts: Array[Vector3] = []
# Extra solid outlines (boundary walls) that are not buildings.
var walls: Array[PackedVector2Array] = []
var barrier := PackedVector3Array()
var footprints: Array[PackedVector2Array] = []

func _init(network: RoadNetwork, ground: TerrainGrid, tile_origin: Vector2) -> void:
	net = network
	terrain = ground
	origin = tile_origin

func _use_block(at: Vector2) -> void:
	var key := Vector2i(((at-origin)/BLOCK).floor())
	if not fine.has(key):
		fine[key] = [QuadMesh3D.new(),QuadMesh3D.new(),QuadMesh3D.new(),QuadMesh3D.new()]
	fine_plain = fine[key][0]
	fine_rail = fine[key][1]
	fine_dark = fine[key][2]
	fine_posters = fine[key][3]

static func area_of(polygon: PackedVector2Array) -> float:
	var total: float = 0.0
	for i in polygon.size():
		total += polygon[i].cross(polygon[(i+1)%polygon.size()])
	return absf(total)*0.5

static func storeys(item: Dictionary, area: float, code: int, main_road: bool) -> int:
	if item.has("levels"):
		return int(item["levels"])
	# Mapped heights win. Otherwise pick a repeatable storey count from the plot size.
	if String(item.get("height_source","default estimate")) != "default estimate":
		return maxi(1,roundi(float(item.get("height",5.5))/FLOOR))
	if str(item.get("type","yes")) in PLAIN_TYPES or area < 28.0:
		return 1
	var roll := float((code/7)%100)/100.0
	if item.get("type") in ["mosque","school","kindergarten"]:
		return 2 if item["type"] == "mosque" else 3
	if main_road and area > 230.0 and area < 1100.0 and code%4 == 0:
		return 5+floori(roll*4.0)
	if area > 1400.0:
		return 1+floori(roll*3.0)
	var low := 1 if area < 70.0 else 2
	var high := 3 if area < 70.0 else (5 if area < 160.0 else 6)
	return low+floori(pow(roll,0.8)*float(high-low+1))+(1 if main_road and area > 90.0 else 0)

func add(item: Dictionary) -> void:
	var polygon := PackedVector2Array()
	for pair in item["footprint"]:
		if pair is Array and pair.size() == 2:
			var point := Vector2(float(pair[0]),float(pair[1]))+origin
			if point.is_finite() and (polygon.is_empty() or polygon[-1].distance_to(point) > 0.05):
				polygon.append(point)
	if polygon.size() < 3:
		return
	var triangles := Geometry2D.triangulate_polygon(polygon)
	if triangles.is_empty():
		return
	footprints.append(polygon)
	_use_block(polygon[0])
	var code := absi(String(item.get("way","")).hash())
	var area := area_of(polygon)
	var outward := -1.0 if Geometry2D.is_polygon_clockwise(polygon) else 1.0
	var low := INF
	var base := -INF
	var streets: Array = []
	var main_road: bool = false
	var beside_road: bool = false
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i+1)%polygon.size()]
		var ground := terrain.height_at(a)
		low = minf(low,ground)
		base = maxf(base,ground)
		var road: RoadNetwork.Road = null
		if a.distance_to(b) > 2.4:
			road = net.street_facing((a+b)*0.5,(b-a).orthogonal().normalized()*outward,14.0)
		streets.append(road)
		main_road = main_road or (road != null and road.major)
		beside_road = beside_road or road != null
	base = minf(base,low+1.6)+0.12
	var kind := str(item.get("type","yes"))
	var floors := storeys(item,area,code,main_road)
	var blank := kind in PLAIN_TYPES
	var tagged := String(item.get("height_source","default estimate")) != "default estimate"
	var height := clampf(float(item["height"]),2.5,100.0) if tagged else float(floors)*FLOOR+(0.5 if floors == 1 else 0.0)
	var paint: Color = PAINTS[code%PAINTS.size()]
	var target := plaster
	var style := (code/13)%10
	if kind == "mosque":
		target = mosque
		paint = Color("#dcdcd4")
	elif kind in ["school","college","university","kindergarten"]:
		target = school
	elif kind in ["hospital","clinic"]:
		target = hospital
		paint = Color("#dcdcd4")
	elif kind == "apartments" or (floors >= 8 and kind == "yes"):
		target = apartment
	elif kind in ["office","commercial","retail","hotel","bank"] or (floors >= 7 and style < 3):
		target = office
	elif style < 3:
		target = brick
	if target == office:
		paint = PAINTS[0].lerp(paint,0.35)
	var facade_paint := Color("#d6d2cc") if target == brick else paint
	var trim := Color("#aaa69c") if target == brick else paint
	var mapped_identity := bool(item.get("mapped_identity",false)) or not String(item.get("name","")).strip_edges().is_empty()
	var regional_lod := not detailed and terrain.available()
	var trades: bool = not regional_lod and not mapped_identity and floors >= 2 and not blank and kind not in INSTITUTIONS and kind not in ["bank","office","hotel","apartments"] and (area < 1800.0 or kind == "market")
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i+1)%polygon.size()]
		var length := a.distance_to(b)
		if length < 0.05:
			continue
		var normal := (b-a).orthogonal().normalized()*outward
		var road: RoadNetwork.Road = streets[i]
		var shopfront: bool = trades and road != null and length > 2.8 and ((road.major and code%10 < 8) or (not road.major and code%10 < (4 if detailed else 2)) or item.has("shop") or kind == "market")
		var start: float = SHOP if shopfront else 0.0
		# A plinth only where someone can see it; elsewhere the facade runs into the ground.
		var sunk: float = 0.0 if road != null and not regional_lod else base-low+0.4
		if road != null and not regional_lod:
			_wall_quad(plain,a,b,low-0.4,base+0.02,normal,Color("#75726b"),length/3.0,(base-low+0.4)/3.0)
		if shopfront:
			_shops(a,b,base,normal,code+i*5,trim)
		if blank or length < 1.9 or height-start < 2.4:
			_wall_quad(plain,a,b,base+start-sunk,base+height,normal,trim,length/3.0,(height-start)/3.0)
			if detailed and road != null and length >= 5.0 and kind in ["industrial","warehouse","hangar"]:
				_industrial_front(a,b,normal,base,height,code+i,trim)
		else:
			var bays := maxi(1,roundi(length/3.0))
			var levels := maxi(1,roundi((height-start)/FLOOR))
			var shift := float((code/3+i)%2)*0.5
			_wall_quad(target,a,b,base+start-sunk,base+height,normal,facade_paint,float(bays)*0.5,float(levels)*0.5,shift,sunk*float(levels)*0.5/(height-start))
			if detailed and road != null and target in [office,apartment,school,hospital] and length >= 4.5 and (road.major or kind in ["bank","office","commercial","hospital","clinic","school","college","university"]):
				_civic_front(a,b,normal,base,height,bays,levels,kind,code+i,trim)
			if detailed and road != null and target in [plaster,brick]:
				_street_details(a,b,normal,base+start,(height-start)/levels,bays,levels,code+i,trim)
				if not shopfront and height > 2.9:
					_ground_floor(a,b,normal,base,height,bays,code+i*3,trim)
		if height > 2.6 and kind != "roof" and (road != null or floors > 4) and (not regional_lod or area > 600.0):
			_wall_quad(plain,a,b,base+height,base+height+(0.9 if floors > 1 else 0.3),normal,trim,length/3.0,0.3)
			if detailed and road != null and floors > 1 and length > 2.5:
				# Roof slab nosing and parapet coping break the flat silhouette.
				_shelf(fine_plain,a,b,normal,0.24,base+height-0.16,base+height+0.04,trim.darkened(0.08),false)
				_shelf(fine_plain,a,b,normal,0.09,base+height+0.82,base+height+0.94,trim.darkened(0.03),false)
		var p := Vector3(a.x-origin.x,low-0.4,a.y-origin.y)
		var q := Vector3(b.x-origin.x,low-0.4,b.y-origin.y)
		var up := Vector3.UP*(base+height+0.9-low+0.4)
		barrier.append_array([p,q,p+up,p+up,q,q+up])
	_roof(polygon,triangles,base+height)
	if kind == "mosque" and area > 50.0:
		_mosque_top(polygon,area,base+height)
		if not mapped_identity:
			_sign_on_longest(polygon,streets,outward,base+3.0,0,4.4)
	elif not mapped_identity and kind in ["school","kindergarten","college","university"] and not item.has("levels"):
		_sign_on_longest(polygon,streets,outward,base+3.0,1 if kind != "college" else 3,4.4)
	elif not mapped_identity and kind in ["hospital","clinic"]:
		_sign_on_longest(polygon,streets,outward,base+height-1.7,9,7.5)
		_sign_on_longest(polygon,streets,outward,base+3.05,10,3.4)
	elif not mapped_identity and kind == "market":
		_sign_on_longest(polygon,streets,outward,base+height-1.4,4+code%2,6.0)
	
	if detailed and kind != "mosque" and floors >= 2 and area > 55.0 and not blank and (main_road or (beside_road and code%5 == 0) or floors > 6):
		_rooftop(polygon,area,base+height,code,trim)

func add_plot(center: Vector2, facing: Vector2, width: float, depth: float, kind: int, floors: int) -> void:
	# Illustrative plot from the infill overlay; facing points at its street.
	var axis := facing.orthogonal()
	if kind == 7:
		_charging_station(center,facing,axis,width,depth)
		return
	if detailed and kind in [0,2] and floors >= 4 and width >= 7.5 and depth >= 8.0 and (kind == 2 or absi(hash(Vector2i(center.round())))%5 < 3) and net.street_facing(center+facing*depth*0.5,facing,12.0) != null:
		_residence(center,facing,axis,width,depth,floors)
		return
	var yard: float = 7.0 if kind == 8 else (6.0 if kind in [4,5] else 0.0)
	var middle := center-facing*yard*0.5
	var half := Vector2(width,depth-yard)*0.5
	var ring: Array = []
	for corner: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		var p := middle+axis*corner.x*half.x+facing*corner.y*half.y-origin
		ring.append([p.x,p.y])
	var type: String = ["yes","yes","apartments","mosque","school","college","market","yes","hospital"][kind]
	add({"way":"plot %d %d" % [roundi(center.x),roundi(center.y)],"footprint":ring,"type":type,"levels":floors})
	if kind == 8:
		_forecourt(center+facing*(depth*0.5-yard*0.5),facing,axis,width,yard+2.4)
	elif yard > 0.0:
		_school_yard(center,facing,axis,width,depth,kind)

func _forecourt(center: Vector2, facing: Vector2, axis: Vector2, width: float, depth: float) -> void:
	# Paving laid in strips so it follows the ground.
	var pieces := maxi(1,ceili(width/6.0))
	for i in pieces:
		var x0 := -width*0.5+width*i/pieces
		var x1 := -width*0.5+width*(i+1)/pieces
		var corners: Array[Vector3] = []
		var uv: Array[Vector2] = []
		for y in [-depth*0.5,depth*0.5]:
			for x in [x0,x1]:
				var p: Vector2 = center+axis*x+facing*float(y)
				corners.append(Vector3(p.x-origin.x,terrain.height_at(p)+0.07,p.y-origin.y))
				uv.append(p*0.5)
		paving.quad(corners[0],corners[1],corners[2],corners[3],Vector3.UP,uv[0],uv[1],uv[2],uv[3],Color("#b9b6ae"))

# Architectural approximation of the new campus at its real OSM site:
# planted podium, raised academic volumes, breezeways and terraces.
func campus_proxy(center: Vector2, ring: PackedVector2Array) -> void:
	var base := terrain.height_at(center)
	var axis := Vector2.RIGHT
	var facing := Vector2.DOWN
	_use_block(center)
	reserve_model(ring,base,44.0,true)
	var concrete_tint := Color("#b6b8ac")
	var greenery := Color("#657a40")
	_box(plain,center,axis,Vector2(31,26),base,base+1.0,concrete_tint)
	for x in [-26.0,-12.0,12.0,26.0]:
		for z in [-20.0,0.0,20.0]:
			_box(plain,center+Vector2(x,z),axis,Vector2(0.75,0.75),base+1.0,base+7.0,concrete_tint)
	for section: Vector2 in [Vector2(-17.0,0.0),Vector2(17.0,0.0)]:
		var at := center+section
		var half := Vector2(13.0,25.0)
		_box(plain,at,axis,half,base+7.0,base+40.0,Color("#888d83"))
		# A continuous window grid with inset shadowed glazing is already batched
		# in the school's facade material; concrete fins give actual silhouette depth.
		for side: float in [-1.0,1.0]:
			var a := at+Vector2(-half.x,half.y*side)
			var b := at+Vector2(half.x,half.y*side)
			_wall_quad(school,a+facing*side*0.035,b+facing*side*0.035,base+7.2,base+39.7,facing*side,Color("#c5c7bc"),5.0,5.0)
			for fin in 11:
				var position := at+Vector2(-half.x+fin*half.x*0.2,half.y*side)
				_box(plain,position,axis,Vector2(0.18,0.5),base+7.0,base+40.0,concrete_tint)
		for floor in [7.0,17.0,27.0,37.0]:
			_box(plain,at,axis,half+Vector2(0.8,0.8),base+floor,base+floor+0.48,concrete_tint)
		_box(plain,at,axis,half+Vector2(0.2,0.2),base+40.0,base+40.5,greenery)
		_box(plain,at+Vector2(0,7),axis,Vector2(9,10),base+40.5,base+44.0,concrete_tint)
	for z in [-16.0,16.0]:
		_box(plain,center+Vector2(0,z),axis,Vector2(5.0,5.0),base+22.0,base+26.0,concrete_tint)
		_box(plain,center+Vector2(0,z),axis,Vector2(5.2,5.2),base+26.0,base+26.35,greenery)

func _charging_station(center: Vector2, facing: Vector2, axis: Vector2, width: float, depth: float) -> void:
	# Open forecourt under a canopy: charge points along the back, office in the corner.
	var ground := terrain.height_at(center)
	_forecourt(center+facing*1.2,facing,axis,width,depth+2.4)
	var steel := Color("#c4c7c4")
	var blue := Color("#2f6f8f")
	var roof_center := center-facing*1.4
	var half := Vector2(width*0.5-0.6,depth*0.5-2.2)
	_box(plain,roof_center,axis,half,ground+4.3,ground+4.95,blue)
	plain.quad(_at3(roof_center-axis*half.x-facing*half.y,ground+4.3),_at3(roof_center+axis*half.x-facing*half.y,ground+4.3),
		_at3(roof_center-axis*half.x+facing*half.y,ground+4.3),_at3(roof_center+axis*half.x+facing*half.y,ground+4.3),Vector3.DOWN,Vector2.ZERO,Vector2(4,0),Vector2(0,2),Vector2(4,2),Color("#d8dad6"))
	for x: float in [-1.0,0.0,1.0]:
		for y: float in [-1.0,1.0]:
			if x == 0.0 and y > 0.0:
				continue
			var foot := roof_center+axis*(half.x-0.5)*x+facing*(half.y-0.5)*y
			_box(plain,foot,axis,Vector2(0.16,0.16),ground-0.3,ground+4.3,steel)
			posts.append(Vector3(foot.x,foot.y,0.24))
			_post_barrier(foot,axis,0.2,ground)
	_sign(roof_center+facing*half.y-axis*3.0,roof_center+facing*half.y+axis*3.0,facing,ground+4.1,1.5,8)
	var office := center-axis*(width*0.5-2.6)-facing*(depth*0.5-1.6)
	add({"way":"office %d" % roundi(center.x),"footprint":_ring(office,axis,facing,Vector2(2.4,1.5)),"type":"garage","levels":1})
	var bays: Array[Vector2] = []
	var count := clampi(floori((width-6.6)/2.5),3,7)
	for i in count:
		var spot := center+axis*(-width*0.5+6.9+2.5*i)
		var charger := spot-facing*(depth*0.5-0.9)
		_box(plain,charger,axis,Vector2(0.3,0.2),ground-0.1,ground+1.55,Color("#e4e6e2"))
		_box(plain,charger+facing*0.21,axis,Vector2(0.2,0.02),ground+1.0,ground+1.35,Color("#2c8a5a"))
		posts.append(Vector3(charger.x,charger.y,0.38))
		_post_barrier(charger,axis,0.32,ground)
		bays.append(spot-facing*(depth*0.5-3.0))
		for edge in [-1.25,1.25]:
			var line := spot+axis*float(edge)-facing*(depth*0.5-3.4)
			paving.quad(_at3(line-axis*0.05-facing*1.6,ground+0.085),_at3(line+axis*0.05-facing*1.6,ground+0.085),_at3(line-axis*0.05+facing*1.6,ground+0.085),_at3(line+axis*0.05+facing*1.6,ground+0.085),Vector3.UP,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Color(2.2,2.2,2.1))
	stations.append({"center":center,"facing":facing,"axis":axis,"width":width,"depth":depth,"bays":bays,"gate":center+facing*(depth*0.5+4.5)})

func _at3(point: Vector2, height: float) -> Vector3:
	return Vector3(point.x-origin.x,height,point.y-origin.y)

func _ring(center: Vector2, axis: Vector2, facing: Vector2, half: Vector2) -> Array:
	var ring: Array = []
	for corner: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		var p := center+axis*corner.x*half.x+facing*corner.y*half.y-origin
		ring.append([p.x,p.y])
	return ring

func _post_barrier(center: Vector2, axis: Vector2, half: float, ground: float) -> void:
	var side := axis.orthogonal()
	var corners: Array[Vector2] = [center-axis*half-side*half,center+axis*half-side*half,center+axis*half+side*half,center-axis*half+side*half]
	for i in 4:
		var a := _at3(corners[i],ground-0.3)
		var b := _at3(corners[(i+1)%4],ground-0.3)
		var up := Vector3.UP*2.6
		barrier.append_array([a,b,a+up,a+up,b,b+up])

func _school_yard(center: Vector2, facing: Vector2, axis: Vector2, width: float, depth: float, kind: int) -> void:
	var front := center+facing*depth*0.5
	var back := front-facing*6.0
	var left := axis*width*0.5
	var gate := axis*2.1
	var ground := terrain.height_at(front)
	for run: Array in [[back-left,front-left],[front-left,front-gate],[front+gate,front+left],[front+left,back+left]]:
		_boundary(run[0],run[1],ground)
	for side in [-1.0,1.0]:
		_box(plain,front+gate*side,axis,Vector2(0.3,0.3),ground-0.3,ground+3.2,Color("#c9b48c"))
	var cell := 3 if kind == 5 else 1+absi(roundi(center.x))%2
	_sign(front-gate*1.15,front+gate*1.15,facing,ground+3.1,1.15,cell)
	_sign(front-gate*1.15,front+gate*1.15,-facing,ground+3.1,1.15,cell)
	# National flag in the yard: ten by six, red disc slightly towards the pole.
	var pole := back+facing*2.2+left*0.55
	_box(plain,pole,axis,Vector2(0.05,0.05),ground,ground+7.5,Color("#b9bcbc"))
	var fly := pole+axis*1.9
	var low := ground+6.2
	for look: Vector2 in [facing,-facing]:
		_wall_quad(plain,pole+look*0.01,fly+look*0.01,low,low+1.14,look,Color("#0b6a4e"),0.1,0.1)
		var disc := pole+axis*0.86+look*0.03
		for i in 4:
			var t := PI*(float(i)+0.5)/4.0
			var rise := cos(PI*float(i)/4.0)*0.38
			var fall := cos(PI*float(i+1)/4.0)*0.38
			_wall_quad(plain,disc-axis*sin(t)*0.38,disc+axis*sin(t)*0.38,low+0.57+fall,low+0.57+rise,look,Color("#d0333c"),0.05,0.05)

func _boundary(p: Vector2, q: Vector2, ground: float) -> void:
	if p.distance_to(q) < 0.3:
		return
	var along := (q-p).normalized()
	var half := Vector2(p.distance_to(q)*0.5,0.1)
	_box(plain,(p+q)*0.5,along,half,ground-0.4,ground+1.7,Color("#b7ab93"))
	var side := along.orthogonal()*0.12
	walls.append(PackedVector2Array([p-side,q-side,q+side,p+side]))
	var a := Vector3(p.x-origin.x,ground-0.4,p.y-origin.y)
	var b := Vector3(q.x-origin.x,ground-0.4,q.y-origin.y)
	var up := Vector3.UP*2.4
	barrier.append_array([a,b,a+up,a+up,b,b+up])

func _sign(a: Vector2, b: Vector2, normal: Vector2, low: float, tall: float, cell: int) -> void:
	var u := float(cell%2)*0.5
	var v := float(cell/2)/6.0
	var left := u+0.003
	var right := u+0.497
	if (b-a).cross(normal) < 0.0:
		var swap := left
		left = right
		right = swap
	# Real projecting backplate and edge reveal, not a decal on the wall.
	var along := (b-a).normalized()*0.045
	_shelf(plain,a-along,b+along,normal,0.16,low-0.045,low+tall+0.045,Color("525653"))
	var out := normal*0.165
	signs.quad(Vector3(a.x+out.x-origin.x,low,a.y+out.y-origin.y),Vector3(b.x+out.x-origin.x,low,b.y+out.y-origin.y),
		Vector3(a.x+out.x-origin.x,low+tall,a.y+out.y-origin.y),Vector3(b.x+out.x-origin.x,low+tall,b.y+out.y-origin.y),
		Vector3(normal.x,0,normal.y),Vector2(left,v+0.164),Vector2(right,v+0.164),Vector2(left,v+0.003),Vector2(right,v+0.003),Color("#d6d6d6"))

func _sign_on_longest(polygon: PackedVector2Array, streets: Array, outward: float, low: float, cell: int, wide: float) -> void:
	var best: int = -1
	var score: float = 3.0
	for i in polygon.size():
		var length := polygon[i].distance_to(polygon[(i+1)%polygon.size()])
		if streets[i] != null and length > score:
			score = length
			best = i
	if best < 0:
		return
	var a := polygon[best]
	var b := polygon[(best+1)%polygon.size()]
	var middle := (a+b)*0.5
	var half := (b-a).normalized()*minf(wide,score*0.9)*0.5
	_sign(middle-half,middle+half,(b-a).orthogonal().normalized()*outward,low,minf(wide,score*0.9)*0.25,cell)

func _dome(center: Vector2, radius: float, low: float, tint: Color, sides: int) -> void:
	const RINGS := 4
	for r in RINGS:
		var t0 := PI*0.5*float(r)/RINGS
		var t1 := PI*0.5*float(r+1)/RINGS
		for i in sides:
			var d0 := Vector2.from_angle(TAU*i/sides)
			var d1 := Vector2.from_angle(TAU*(i+1)/sides)
			var corners: Array[Vector3] = []
			for t in [t0,t1]:
				for d in [d0,d1]:
					corners.append(Vector3(center.x+d.x*cos(t)*radius-origin.x,low+sin(t)*radius*1.12,center.y+d.y*cos(t)*radius-origin.y))
			var middle := (d0+d1).normalized()*cos((t0+t1)*0.5)
			plain.quad(corners[0],corners[1],corners[2],corners[3],Vector3(middle.x,sin((t0+t1)*0.5),middle.y).normalized(),
				Vector2.ZERO,Vector2(0.2,0),Vector2(0,0.2),Vector2(0.2,0.2),tint)

func _tower(center: Vector2, radius: float, low: float, high: float, tint: Color) -> void:
	for i in 8:
		var p := center+Vector2.from_angle(TAU*i/8.0)*radius
		var q := center+Vector2.from_angle(TAU*(i+1)/8.0)*radius
		_wall_quad(plain,p,q,low,high,((p+q)*0.5-center).normalized(),tint,0.3,(high-low)/3.0)

func _mosque_top(polygon: PackedVector2Array, area: float, top: float) -> void:
	var center := Vector2.ZERO
	for point in polygon:
		center += point/polygon.size()
	if not Geometry2D.is_point_in_polygon(center,polygon):
		return
	var white := Color("#e2e2da")
	var green := Color("#4f8a63")
	var radius := clampf(sqrt(area)*0.2,1.3,3.4)
	_tower(center,radius*1.05,top,top+0.9,white)
	_dome(center,radius,top+0.9,green,12)
	var corner := polygon[0].lerp(center,0.16)
	_tower(corner,0.8,top-0.5,top+8.0,white)
	_tower(corner,1.15,top+5.4,top+6.1,white)
	_dome(corner,0.85,top+8.0,green,8)

func _wall_quad(target: QuadMesh3D, a: Vector2, b: Vector2, low: float, high: float, normal: Vector2, tint: Color, u: float, v: float, shift: float = 0.0, below: float = 0.0) -> void:
	if high <= low:
		return
	target.quad(Vector3(a.x-origin.x,low,a.y-origin.y),Vector3(b.x-origin.x,low,b.y-origin.y),
		Vector3(a.x-origin.x,high,a.y-origin.y),Vector3(b.x-origin.x,high,b.y-origin.y),Vector3(normal.x,0,normal.y),
		Vector2(shift,below),Vector2(shift+u,below),Vector2(shift,-v),Vector2(shift+u,-v),tint)

func _shelf(target: QuadMesh3D, a: Vector2, b: Vector2, normal: Vector2, depth: float, low: float, high: float, tint: Color, ends: bool = true, caps := Vector2i.ONE) -> void:
	# A box fixed to the wall line a-b, projecting outward; the wall side is never visible.
	var out := normal*depth
	_wall_quad(target,a+out,b+out,low,high,normal,tint,a.distance_to(b)/3.0,(high-low)/3.0)
	for level: float in [low,high]:
		if (level == low and caps.x == 0) or (level == high and caps.y == 0):
			continue
		var up := Vector3.UP if level == high else Vector3.DOWN
		target.quad(Vector3(a.x-origin.x,level,a.y-origin.y),Vector3(b.x-origin.x,level,b.y-origin.y),
			Vector3(a.x+out.x-origin.x,level,a.y+out.y-origin.y),Vector3(b.x+out.x-origin.x,level,b.y+out.y-origin.y),up,
			Vector2.ZERO,Vector2(1,0),Vector2(0,0.3),Vector2(1,0.3),tint if level == high else tint.darkened(0.25))
	if ends:
		var along := (b-a).normalized()
		_wall_quad(target,a,a+out,low,high,-along,tint,depth/3.0,(high-low)/3.0)
		_wall_quad(target,b,b+out,low,high,along,tint,depth/3.0,(high-low)/3.0)

func _shops(a: Vector2, b: Vector2, base: float, normal: Vector2, code: int, trim: Color) -> void:
	var count := maxi(1,roundi(a.distance_to(b)/3.5))
	# Read the photo atlas in the direction a viewer on the street sees it.
	var flip := (b-a).cross(normal) < 0.0
	var gate := (code/11)%count if count > 1 else -1
	for i in count:
		var p := a.lerp(b,float(i)/count)
		var q := a.lerp(b,float(i+1)/count)
		var cell := 10 if i == gate else posmod(code/5+i*7,12)
		if cell == 10 and i != gate:
			cell = 11
		var corner := Vector2(float(cell%4)/4.0,float(cell/4)/3.0)
		var left := corner.x+0.002
		var right := corner.x+0.248
		if flip:
			var swap := left
			left = right
			right = swap
		var top := corner.y+0.003
		var bottom := corner.y+0.331
		var split := top+0.076
		var wall: Array[Vector3] = []
		for xz in [p,q]:
			for level in [0.0,SHOP-0.74,SHOP]:
				wall.append(Vector3(xz.x-origin.x,base+level,xz.y-origin.y))
		var facing := Vector3(normal.x,0,normal.y)
		shops.quad(wall[0],wall[3],wall[1],wall[4],facing,Vector2(left,bottom),Vector2(right,bottom),Vector2(left,split),Vector2(right,split),Color("#dedede"))
		var out := facing*(0.0 if cell >= 10 else 0.32)
		shops.quad(wall[1]+out,wall[4]+out,wall[2]+out,wall[5]+out,facing,Vector2(left,split),Vector2(right,split),Vector2(left,top),Vector2(right,top),Color("#d2d2d2"))
		# Structural jambs and sill give the ground-floor photo real silhouettes.
		var jamb := (q-p).normalized()*minf(0.075,p.distance_to(q)*0.08)
		var frame := trim.darkened(0.25)
		_shelf(plain,p,p+jamb,normal,0.11,base,base+SHOP-0.74,frame)
		_shelf(plain,q-jamb,q,normal,0.11,base,base+SHOP-0.74,frame)
		_shelf(plain,p,q,normal,0.12,base,base+0.10,frame)
		if cell < 10:
			var from := base+SHOP-0.74
			var shade := trim.darkened(0.35)
			for level: float in [from,base+SHOP]:
				plain.quad(Vector3(wall[0].x,level,wall[0].z),Vector3(wall[3].x,level,wall[3].z),Vector3(wall[0].x,level,wall[0].z)+out,Vector3(wall[3].x,level,wall[3].z)+out,
					Vector3.DOWN if level == from else Vector3.UP,Vector2.ZERO,Vector2(1,0),Vector2(0,.1),Vector2(1,.1),shade)
			var along := (b-a).normalized()
			_wall_quad(plain,p,p+normal*0.32,from,base+SHOP,-along,shade,0.1,0.25)
			_wall_quad(plain,q,q+normal*0.32,from,base+SHOP,along,shade,0.1,0.25)

# Physically model only the most visible structure. Four to eight facade divisions
# with depth instead of a new repeated picture or an unbounded window-by-window mesh.
func _civic_front(a: Vector2, b: Vector2, normal: Vector2, base: float, height: float, bays: int, levels: int, kind: String, code: int, trim: Color) -> void:
	var length := a.distance_to(b)
	var unit := (b-a)/length
	var count := mini(3,bays)
	var stone := trim.lerp(Color("#aaa79e"),0.55)
	var steel := Color("#535d5b")
	var commercial := kind in ["office","bank","commercial","retail","hotel","hospital","clinic"]
	# Columns are continuous to the first slab, not false repeated full-front labels.
	for i in range(count+1):
		var at := a.lerp(b,float(i)/count)
		var left := at-unit*0.075 if i > 0 else at
		var right := at+unit*0.075 if i < count else at
		_shelf(fine_plain,left,right,normal,0.11,base+0.12,base+minf(height-0.05,3.0),stone,false,Vector2i(0,1))
	# Break the glazed facade with real slab and sill shadow lines.
	for i in range(1,mini(levels,3)):
		var y := base+height*float(i)/levels
		_shelf(fine_plain,a,b,normal,0.11,y-0.12,y+0.015,stone,false,Vector2i(0,1))
	if not commercial or height < 2.8:
		return
	var center := a.lerp(b,0.5)
	var half := minf(length*0.27,1.55)
	var p := center-unit*half
	var q := center+unit*half
	var offset := normal*0.025
	# Neutral entrance glazing and a solid canopy. Actual POI names are rendered separately.
	_wall_quad(fine_dark,p+offset,q+offset,base+0.12,base+2.35,normal,Color("#b6c3c5"),1,1)
	for at: Vector2 in [p,center,q]:
		_shelf(fine_plain,at-unit*0.045,at+unit*0.045,normal,0.085,base+0.12,base+2.38,steel,false)
	_shelf(fine_plain,p,q,normal,0.10,base+1.05,base+1.10,steel,false)
	_shelf(fine_plain,p-unit*0.12,q+unit*0.12,normal,0.28,base+2.70,base+2.85,stone,false)
	_shelf(fine_plain,p-unit*0.10,q+unit*0.10,normal,0.18,base-0.05,base+0.13,stone,false)

func _industrial_front(a: Vector2, b: Vector2, normal: Vector2, base: float, height: float, code: int, trim: Color) -> void:
	var unit := (b-a).normalized()
	var center := a.lerp(b,0.5)
	var half := minf(a.distance_to(b)*0.35,2.4)
	var p := center-unit*half
	var q := center+unit*half
	var high := base+minf(height-0.35,3.5)
	var grey := Color("#777f7d").lerp(trim,0.12)
	_wall_quad(fine_plain,p+normal*0.025,q+normal*0.025,base+0.10,high,normal,grey,2,1)
	for i in range(1,9):
		var y := lerpf(base+0.10,high,float(i)/9)
		_shelf(fine_plain,p,q,normal,0.045,y,y+0.022,grey.darkened(0.25),false,Vector2i.ZERO)
	for at: Vector2 in [p,q]:
		_shelf(fine_plain,at-unit*0.08,at+unit*0.08,normal,0.12,base,high+0.16,trim.darkened(0.16),false)
	_shelf(fine_plain,p,q,normal,0.18,high,high+0.16,trim.darkened(0.15),false)

func _street_details(a: Vector2, b: Vector2, normal: Vector2, base: float, rise: float, bays: int, levels: int, code: int, trim: Color) -> void:
	var along := (b-a)/float(bays)
	var unit := along.normalized()
	var balcony := (code/17)%bays if code%3 != 0 else -1
	var twin := (balcony+maxi(2,bays/2))%bays if balcony >= 0 and bays > 4 else balcony
	var railed: bool = code%2 == 0
	var raised: bool = base > terrain.height_at(a)+2.5
	for bay in mini(bays,14):
		var middle := a+along*(float(bay)+0.5)
		# The lower five storeys get geometry; high floor reveals remain in the
		# facade shader, rather than spending near-mesh triangles above eye level.
		for level in mini(levels,5):
			var floor_y := base+rise*level
			var spin := absi(hash(Vector3i(code,bay,level)))
			if (bay == balcony or bay == twin) and (level > 0 or raised):
				_balcony(middle,unit,normal,minf(along.length()*0.45,1.35),0.95,floor_y,railed,trim,spin)
				continue
			var width := unit*0.95
			_shelf(fine_plain,middle-width,middle+width,normal,0.45,floor_y+rise*0.79,floor_y+rise*0.79+0.08,Color("#a6a39b"),false,Vector2i(1,0))
			if spin%5 == 0 and (level > 0 or raised):
				_cooler(middle+unit*1.12,unit,normal,floor_y+0.12)
	# Storey bands.
	for level in range(1,mini(levels,9)):
		_shelf(fine_plain,a,b,normal,0.06,base+rise*level-0.10,base+rise*level+0.02,trim.darkened(0.06),false,Vector2i(0,1))

func _ground_floor(a: Vector2, b: Vector2, normal: Vector2, base: float, height: float, bays: int, code: int, trim: Color) -> void:
	# What a wall on a lane collects at street level: a painted dado, a way in with steps and a grille,
	# meters, posters pasted between the windows and a waste pipe down the front.
	const DADO: Array[Color] = [Color("#7a4a3c"),Color("#54666a"),Color("#6f6a5e"),Color("#5d6b52"),Color("#80694a")]
	var along := (b-a)/float(bays)
	var unit := along.normalized()
	var tone: Color = DADO[code/3%DADO.size()]
	_wall_quad(fine_plain,a+normal*0.02,b+normal*0.02,base-0.05,base+0.72,normal,tone,a.distance_to(b)/3.0,0.25)
	_shelf(fine_plain,a,b,normal,0.045,base+0.72,base+0.78,tone.lightened(0.12),false,Vector2i(0,1))
	var door := (code/7)%bays if code%3 != 1 else -1
	for joint in range(0,mini(bays,14)+1):
		var at := a+along*float(joint)
		var spin := absi(hash(Vector3i(code,joint,5)))
		var inset := unit*(0.35 if joint == 0 else (-0.35 if joint == bays else 0.0))
		if joint == door and bays > 1 and joint > 0 and joint < bays:
			# Doorway between two windows: dark hall, folding grille, steps and a small canopy.
			var p := at-unit*0.52
			var q := at+unit*0.52
			_wall_quad(fine_dark,p+normal*0.05,q+normal*0.05,base+0.02,base+2.15,normal,Color.WHITE,1,1)
			_wall_quad(fine_rail,p+normal*0.09,q+normal*0.09,base+0.02,base+2.12,normal,Color("#58635c"),1.6,0.999)
			for edge: Vector2 in [p,q]:
				_shelf(fine_plain,edge-unit*0.07,edge+unit*0.07,normal,0.12,base-0.05,base+2.25,trim.lightened(0.1))
			_shelf(fine_plain,p-unit*0.25,q+unit*0.25,normal,0.75,base+2.32,base+2.42,trim.darkened(0.1))
			_shelf(fine_plain,p-unit*0.15,q+unit*0.15,normal,0.62,base-0.45,base-0.06,Color("#8f8b80"))
			_shelf(fine_plain,p-unit*0.15,q+unit*0.15,normal,0.34,base-0.45,base+0.06,Color("#99958a"))
			_pasted(at+unit*0.95+normal*0.05,normal,0.6,base+1.35,6)
			continue
		if joint == door+1 and door >= 0:
			continue
		if spin%7 == 0 and joint > 0 and joint < bays:
			_shelf(fine_plain,at-unit*0.05,at+unit*0.05,normal,0.12,base,base+height-0.2,Color("#a7a59d"),true,Vector2i.ZERO)
		elif spin%5 < 3:
			_pasted(at+inset+normal*0.035,normal,0.62,base+0.92+0.08*float(spin%6),[0,1,2,3,4,5,7][spin/9%7])
			if spin%4 == 0:
				_pasted(at+inset+unit*0.18+normal*0.04,normal,0.56,base+1.62,[0,7,2,1][spin/13%4])

func _pasted(at: Vector2, normal: Vector2, size: float, low: float, cell: int) -> void:
	var right := Vector2(normal.y,-normal.x)*size*0.5
	var corner := Vector2(float(cell%4)*0.25,float(cell/4)*0.5)
	fine_posters.quad(Vector3(at.x-right.x-origin.x,low,at.y-right.y-origin.y),Vector3(at.x+right.x-origin.x,low,at.y+right.y-origin.y),Vector3(at.x-right.x-origin.x,low+size,at.y-right.y-origin.y),Vector3(at.x+right.x-origin.x,low+size,at.y+right.y-origin.y),
		Vector3(normal.x,0,normal.y),corner+Vector2(0.002,0.496),corner+Vector2(0.248,0.496),corner+Vector2(0.002,0.004),corner+Vector2(0.248,0.004))

func _balcony(middle: Vector2, unit: Vector2, normal: Vector2, half: float, deep: float, floor_y: float, railed: bool, tint: Color, spin: int) -> void:
	var p := middle-unit*half
	var q := middle+unit*half
	_shelf(fine_plain,p,q,normal,deep,floor_y-0.12,floor_y+0.03,tint.lightened(0.05))
	var out := normal*(deep-0.05)
	if railed:
		var steel := Color("#8b8f90")
		_wall_quad(fine_rail,p+out,q+out,floor_y+0.03,floor_y+0.98,normal,steel,half*2.0,0.999)
		_wall_quad(fine_rail,p,p+out,floor_y+0.03,floor_y+0.98,-unit,steel,deep,0.999)
		_wall_quad(fine_rail,q,q+out,floor_y+0.03,floor_y+0.98,unit,steel,deep,0.999)
	else:
		_wall_quad(fine_plain,p+out,q+out,floor_y+0.03,floor_y+0.92,normal,tint,half*0.6,0.3)
		_wall_quad(fine_plain,p,p+out,floor_y+0.03,floor_y+0.92,-unit,tint,0.3,0.3)
		_wall_quad(fine_plain,q,q+out,floor_y+0.03,floor_y+0.92,unit,tint,0.3,0.3)
		_shelf(fine_plain,p+out,q+out,normal,0.08,floor_y+0.92,floor_y+0.98,tint.lightened(0.15),false,Vector2i(0,1))
	if spin%4 == 0:
		# Washing on the line.
		const CLOTH: Array[Color] = [Color("#9a5450"),Color("#cfcabd"),Color("#56708c"),Color("#b99a5e"),Color("#64806a"),Color("#85667f")]
		for k in 3:
			var x := p+unit*(half*2.0)*(0.18+0.25*k)+normal*deep*0.72
			var drop: float = 0.55+0.12*float((spin/7+k)%4)
			_wall_quad(fine_plain,x,x+unit*0.42,floor_y+1.95-drop,floor_y+1.95,normal,CLOTH[(spin/11+k*2)%6],0.1,0.1)

func _cooler(at: Vector2, unit: Vector2, normal: Vector2, low: float) -> void:
	# Outdoor unit of a split air conditioner on its bracket.
	_shelf(fine_plain,at-unit*0.4,at+unit*0.4,normal,0.32,low,low+0.56,Color("#d9dad4"))
	var face := normal*0.335
	_wall_quad(fine_dark,at-unit*0.3+face,at+unit*0.12+face,low+0.08,low+0.48,normal,Color.WHITE,1,1)

func _residence(center: Vector2, facing: Vector2, axis: Vector2, width: float, depth: float, floors: int) -> void:
	# Modern Dhaka flats: parking under the building, stacked balconies between full-height fins,
	# two-tone paint, a gate to the street and a roof garden frame. Invented, like every infill plot.
	var code := absi(hash(Vector2i(center.round())))
	const BODY: Array[Color] = [Color("#e6e1d6"),Color("#dcd8cf"),Color("#e8dcc4"),Color("#d3d9da"),Color("#ddd0c0"),Color("#e9e6df")]
	const TRIM: Array[Color] = [Color("#8a4a36"),Color("#3d5560"),Color("#6b6f73"),Color("#7d6a4d"),Color("#4d6350"),Color("#9b6b3e"),Color("#5b3f3a")]
	var body: Color = BODY[code%BODY.size()]
	var accent: Color = TRIM[(code/7)%TRIM.size()]
	var half := Vector2(width,depth)*0.5
	var corners := PackedVector2Array()
	var low := INF
	var base := -INF
	for corner: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		var p := center+axis*corner.x*half.x+facing*corner.y*half.y
		corners.append(p)
		low = minf(low,terrain.height_at(p))
		base = maxf(base,terrain.height_at(p))
	base = minf(base,low+1.6)+0.12
	footprints.append(corners)
	# Balconies shape these buildings, so they stay visible from afar.
	fine_plain = plain
	fine_rail = rail
	fine_dark = dark
	const DEEP := 1.35
	var hall: float = SHOP
	var top := base+hall+float(floors-1)*FLOOR
	var levels := floors-1
	var front := center+facing*(half.y-DEEP)
	var left := front-axis*half.x
	var right := front+axis*half.x
	var rear_left := corners[0]
	var rear_right := corners[1]
	# Flats: three plain sides and the street front behind the balconies.
	for wall: Array in [[rear_left,rear_right,-facing],[rear_left,left,-axis],[rear_right,right,axis]]:
		var length: float = wall[0].distance_to(wall[1])
		_wall_quad(plain,wall[0],wall[1],low-0.4,base+hall,wall[2],body.darkened(0.12),length/3.0,1.0)
		_wall_quad(plaster,wall[0],wall[1],base+hall,top,wall[2],body,float(maxi(1,roundi(length/3.0)))*0.5,levels*0.5,float(code%2)*0.5)
	var bays := clampi(roundi(width/3.3),2,7)
	var each := width/bays
	_wall_quad(plaster,left,right,base+hall,top,facing,body,bays*0.5,levels*0.5)
	# Parking level: dark back wall, ceiling, floor and columns at the street line.
	var inner := maxf(2.5,depth*0.45)
	var back_left := left-facing*inner
	var back_right := right-facing*inner
	var gloom := Color("#4a4843")
	_wall_quad(plain,back_left,back_right,base-0.1,base+hall,facing,gloom,width/3.0,1)
	for level: float in [base+0.02,base+hall-0.25]:
		plain.quad(_at3(back_left,level),_at3(back_right,level),_at3(corners[3],level),_at3(corners[2],level),Vector3.UP if level < base+1.0 else Vector3.DOWN,Vector2.ZERO,Vector2(3,0),Vector2(0,2),Vector2(3,2),gloom.lightened(0.12) if level < base+1.0 else gloom)
	_wall_quad(plain,corners[3],corners[2],low-0.4,base+0.02,facing,Color("#75726b"),width/3.0,0.2)
	_shelf(plain,left,right,facing,DEEP,base+hall-0.32,base+hall+0.03,accent)
	var gate := (code/5)%bays
	for i in bays+1:
		var x := clampf(-half.x+each*i,-half.x+0.2,half.x-0.2)
		_box(plain,center+axis*x+facing*(half.y-0.2),axis,Vector2(0.19,0.19),base-0.2,base+hall-0.3,body.darkened(0.05))
	for i in bays:
		var p := center+axis*(-half.x+each*i+0.38)+facing*(half.y-0.2)
		var q := center+axis*(-half.x+each*(i+1)-0.38)+facing*(half.y-0.2)
		if i == gate:
			_wall_quad(rail,p,q,base+0.05,base+2.25,facing,accent.lightened(0.1),p.distance_to(q),0.999)
		else:
			_wall_quad(plain,p,q,base-0.1,base+1.15,facing,accent.lightened(0.05),0.6,0.4)
			_wall_quad(rail,p,q,base+1.15,base+1.95,facing,Color("#8b8f90"),p.distance_to(q),0.999)
	if code%4 == 0:
		var board := center+axis*(-half.x+each*(gate+0.5))+facing*half.y
		_sign(board-axis*1.1,board+axis*1.1,facing,base+hall-0.42,0.55,6+(code/4)%2)
	# Balcony stacks: mirrored about the middle, a glazed stair bay between them when there is room.
	var railed: bool = (code/3)%3 != 0
	for i in bays:
		var stair: bool = bays%2 == 1 and i == bays/2
		var middle := left+axis*each*(i+0.5)
		if stair:
			_shelf(office,middle-axis*(each*0.36),middle+axis*(each*0.36),facing,0.35,base+hall,top+1.3,body.lightened(0.05))
			continue
		var deep: float = DEEP-0.08 if (i+code)%2 == 0 or bays < 4 else 0.85
		for level in levels:
			_balcony(middle,axis,facing,each*0.5-0.2,deep,base+hall+FLOOR*level,railed,accent if (level+i)%2 == 0 and not railed else body,absi(hash(Vector3i(code,i,level))))
	for i in range(1,bays):
		if i%2 == 1 or bays < 4:
			var x := left+axis*each*i
			_shelf(plain,x-axis*0.13,x+axis*0.13,facing,DEEP+0.06,base+hall,top+1.15,accent)
	for side: float in [-1.0,1.0]:
		var x := front+axis*side*(half.x-0.14)
		_shelf(plain,x-axis*0.14,x+axis*0.14,facing,DEEP-0.02,base+hall,top+0.95,body.darkened(0.06))
	# Roof: slab, parapet, garden frame over the front rooms.
	var roof_ring := PackedVector2Array([rear_left,rear_right,right+facing*0.25,left+facing*0.25])
	_roof(roof_ring,PackedInt32Array([0,1,2,0,2,3]),top)
	for wall: Array in [[rear_left,rear_right,-facing],[rear_left,left,-axis],[rear_right,right,axis],[left,right,facing]]:
		_wall_quad(plain,wall[0],wall[1],top,top+0.95,wall[2],body,wall[0].distance_to(wall[1])/3.0,0.3)
	_shelf(plain,left,right,facing,DEEP*0.7,top-0.14,top+0.05,body.lightened(0.06))
	if floors > 4:
		for k in 5:
			var beam := front-facing*1.6+axis*(-half.x+0.6+(width-1.2)*k/4.0)
			_box(plain,beam,axis,Vector2(0.09,1.7),top+2.3,top+2.5,accent)
			if k%2 == 0:
				_box(plain,beam+facing*1.45,axis,Vector2(0.1,0.1),top,top+2.3,body)
				_box(plain,beam-facing*1.45,axis,Vector2(0.1,0.1),top,top+2.3,body)
	_rooftop(PackedVector2Array([rear_left,rear_right,right-facing*3.4,left-facing*3.4]),width*depth,top,code,body)
	for i in 4:
		var a := _at3(corners[i],low-0.4)
		var b := _at3(corners[(i+1)%4],low-0.4)
		var up := Vector3.UP*(top+0.95-low+0.4)
		barrier.append_array([a,b,a+up,a+up,b,b+up])

func _roof(polygon: PackedVector2Array, triangles: PackedInt32Array, height: float) -> void:
	var first := roofs.points.size()
	for point in polygon:
		roofs.points.append(Vector3(point.x-origin.x,height,point.y-origin.y))
		roofs.normals.append(Vector3.UP)
		roofs.uvs.append(point/4.0)
		roofs.colors.append(Color("#a19c92"))
	for i in range(0,triangles.size(),3):
		var a := polygon[triangles[i]]
		var flip := (polygon[triangles[i+1]]-a).cross(polygon[triangles[i+2]]-a) < 0.0
		for k: int in ([0,2,1] if flip else [0,1,2]):
			roofs.indices.append(first+triangles[i+k])

func _box(target: QuadMesh3D, center: Vector2, axis: Vector2, half: Vector2, low: float, high: float, tint: Color) -> void:
	var side := axis.orthogonal()
	var corners: Array[Vector2] = [center-axis*half.x-side*half.y,center+axis*half.x-side*half.y,center+axis*half.x+side*half.y,center-axis*half.x+side*half.y]
	for i in 4:
		var p := corners[i]
		var q := corners[(i+1)%4]
		_wall_quad(target,p,q,low,high,((p+q)*0.5-center).normalized(),tint,p.distance_to(q)/3.0,(high-low)/3.0)
	target.quad(Vector3(corners[0].x-origin.x,high,corners[0].y-origin.y),Vector3(corners[1].x-origin.x,high,corners[1].y-origin.y),
		Vector3(corners[3].x-origin.x,high,corners[3].y-origin.y),Vector3(corners[2].x-origin.x,high,corners[2].y-origin.y),Vector3.UP,
		Vector2.ZERO,Vector2(1,0),Vector2(0,1),Vector2.ONE,tint)

func _rooftop(polygon: PackedVector2Array, area: float, top: float, code: int, trim: Color) -> void:
	var center := Vector2.ZERO
	var longest := Vector2.RIGHT
	for i in polygon.size():
		center += polygon[i]/polygon.size()
		var edge := polygon[(i+1)%polygon.size()]-polygon[i]
		if edge.length() > longest.length():
			longest = edge
	var axis := longest.normalized()
	center += axis*(float(code%5)-2.0)*0.6
	var size := Vector2(1.7,1.3)
	for corner: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		if not Geometry2D.is_point_in_polygon(center+axis*corner.x*size.x*1.2+axis.orthogonal()*corner.y*size.y*1.2,polygon):
			return
	_box(plain,center,axis,size,top,top+2.5,trim.darkened(0.04))
	# Black rotomoulded tank on the stair head.
	var radius := 0.62 if area < 180.0 else 0.8
	var spot := center+axis*(0.7 if code%2 == 0 else -0.7)
	var low := top+2.5
	var high := low+radius*2.1
	for i in 6:
		var p := spot+Vector2.from_angle(TAU*i/6.0)*radius
		var q := spot+Vector2.from_angle(TAU*(i+1)/6.0)*radius
		_wall_quad(dark,p,q,low,high,((p+q)*0.5-spot).normalized(),Color.WHITE,1,1)
	var rim := PackedVector3Array()
	for i in 6:
		var p := spot+Vector2.from_angle(TAU*i/6.0)*radius
		rim.append(Vector3(p.x-origin.x,high,p.y-origin.y))
	dark.fan(Vector3(spot.x-origin.x,high+radius*0.35,spot.y-origin.y),rim,1.0,origin)

func reserve_model(ring: PackedVector2Array, level: float, height: float, foundation: bool) -> void:
	footprints.append(ring)
	var outward := -1.0 if Geometry2D.is_polygon_clockwise(ring) else 1.0
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i+1)%ring.size()]
		var low := minf(level,minf(terrain.height_at(a),terrain.height_at(b)))-0.4
		if foundation:
			var normal := (b-a).orthogonal().normalized()*outward
			_wall_quad(plain,a,b,low,level,normal,Color("#95877a"),a.distance_to(b),level-low)
		var p := Vector3(a.x-origin.x,low,a.y-origin.y)
		var q := Vector3(b.x-origin.x,low,b.y-origin.y)
		var up := Vector3.UP*(level+height-low)
		barrier.append_array([p,q,p+up,p+up,q,q+up])

