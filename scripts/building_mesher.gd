class_name BuildingMesher
extends RefCounted

# Extrudes mapped footprints into plausible Dhaka blocks: 3 m floors and bays, shops on busy
# streets, sunshades, balconies, parapets, stair heads and roof tanks. Only the footprint and any
# tagged height are map data; storeys of untagged buildings and all facades are illustrative.
const FLOOR: float = 3.0
const SHOP: float = 3.2
const PLAIN_TYPES: Array[String] = ["shed","garage","garages","warehouse","roof","hut","industrial","construction","mosque","hangar"]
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
var barrier := PackedVector3Array()
var footprints: Array[PackedVector2Array] = []

func _init(network: RoadNetwork, ground: TerrainGrid, tile_origin: Vector2) -> void:
	net = network
	terrain = ground
	origin = tile_origin

static func area_of(polygon: PackedVector2Array) -> float:
	var total: float = 0.0
	for i in polygon.size():
		total += polygon[i].cross(polygon[(i+1)%polygon.size()])
	return absf(total)*0.5

static func storeys(item: Dictionary, area: float, code: int, main_road: bool) -> int:
	# Mapped heights win. Otherwise pick a repeatable storey count from the plot size.
	if String(item.get("height_source","default estimate")) != "default estimate":
		return maxi(1,roundi(float(item.get("height",5.5))/FLOOR))
	if str(item.get("type","yes")) in PLAIN_TYPES or area < 28.0:
		return 1
	var roll := float((code/7)%100)/100.0
	if area > 1400.0:
		return 1+floori(roll*3.0)
	var low := 1 if area < 70.0 else 2
	var high := 3 if area < 70.0 else (5 if area < 160.0 else 7)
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
	if kind in ["office","commercial","retail","hotel","bank"] or (floors >= 7 and style < 3):
		target = office
	elif style < 3:
		target = brick
	if target == office:
		paint = PAINTS[0].lerp(paint,0.35)
	var facade_paint := Color("#d6d2cc") if target == brick else paint
	var trim := Color("#aaa69c") if target == brick else paint
	var trades: bool = floors >= 2 and not blank and kind not in INSTITUTIONS and area < 1800.0
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i+1)%polygon.size()]
		var length := a.distance_to(b)
		if length < 0.05:
			continue
		var normal := (b-a).orthogonal().normalized()*outward
		var road: RoadNetwork.Road = streets[i]
		var shopfront: bool = trades and road != null and length > 2.8 and ((road.major and code%10 < 8) or (not road.major and code%10 < 2) or item.has("shop"))
		var start: float = SHOP if shopfront else 0.0
		# A plinth only where someone can see it; elsewhere the facade runs into the ground.
		var sunk: float = 0.0 if road != null else base-low+0.4
		if road != null:
			_wall_quad(plain,a,b,low-0.4,base+0.02,normal,Color("#75726b"),length/3.0,(base-low+0.4)/3.0)
		if shopfront:
			_shops(a,b,base,normal,code+i*5,trim)
		if blank or length < 1.9 or height-start < 2.4:
			_wall_quad(plain,a,b,base+start-sunk,base+height,normal,trim,length/3.0,(height-start)/3.0)
		else:
			var bays := maxi(1,roundi(length/3.0))
			var levels := maxi(1,roundi((height-start)/FLOOR))
			var shift := float((code/3+i)%2)*0.5
			_wall_quad(target,a,b,base+start-sunk,base+height,normal,facade_paint,float(bays)*0.5,float(levels)*0.5,shift,sunk*float(levels)*0.5/(height-start))
			if detailed and road != null and road.major and target != office:
				_street_details(a,b,normal,base+start,(height-start)/levels,bays,levels,code+i,trim)
		if height > 2.6 and kind != "roof" and (road != null or floors > 4):
			_wall_quad(plain,a,b,base+height,base+height+(0.9 if floors > 1 else 0.3),normal,trim,length/3.0,0.3)
		var p := Vector3(a.x-origin.x,low-0.4,a.y-origin.y)
		var q := Vector3(b.x-origin.x,low-0.4,b.y-origin.y)
		var up := Vector3.UP*(base+height+0.9-low+0.4)
		barrier.append_array([p,q,p+up,p+up,q,q+up])
	_roof(polygon,triangles,base+height)
	if detailed and floors >= 2 and area > 55.0 and not blank and (main_road or (beside_road and code%5 == 0) or floors > 6):
		_rooftop(polygon,area,base+height,code,trim)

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
		if cell < 10:
			var from := base+SHOP-0.74
			var shade := trim.darkened(0.35)
			for level: float in [from,base+SHOP]:
				plain.quad(Vector3(wall[0].x,level,wall[0].z),Vector3(wall[3].x,level,wall[3].z),Vector3(wall[0].x,level,wall[0].z)+out,Vector3(wall[3].x,level,wall[3].z)+out,
					Vector3.DOWN if level == from else Vector3.UP,Vector2.ZERO,Vector2(1,0),Vector2(0,.1),Vector2(1,.1),shade)
			var along := (b-a).normalized()
			_wall_quad(plain,p,p+normal*0.32,from,base+SHOP,-along,shade,0.1,0.25)
			_wall_quad(plain,q,q+normal*0.32,from,base+SHOP,along,shade,0.1,0.25)

func _street_details(a: Vector2, b: Vector2, normal: Vector2, base: float, rise: float, bays: int, levels: int, code: int, trim: Color) -> void:
	var along := (b-a)/float(bays)
	var unit := along.normalized()
	var balcony := (code/17)%bays if code%3 != 0 else -1
	for bay in mini(bays,14):
		var middle := a+along*(float(bay)+0.5)
		for level in mini(levels,6):
			var floor_y := base+rise*level
			if bay == balcony and (level > 0 or base > terrain.height_at(a)+2.5):
				var half := unit*minf(along.length()*0.45,1.35)
				_shelf(plain,middle-half,middle+half,normal,0.85,floor_y-0.1,floor_y+0.86,trim)
			var width := unit*0.95
			_shelf(plain,middle-width,middle+width,normal,0.45,floor_y+rise*0.79,floor_y+rise*0.79+0.08,Color("#a6a39b"),false,Vector2i(1,0))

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
