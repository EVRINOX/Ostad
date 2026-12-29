class_name RoadNetwork
extends RefCounted

# Spatial index of nearby mapped road segments. It answers the questions the street
# geometry needs: what continues this road, what crosses it, where is its twin carriageway.
const CELL: float = 25.0
const MAJOR: Array[String] = ["trunk","primary","secondary","tertiary"]
const LINKS: Array[String] = ["trunk_link","primary_link","secondary_link","tertiary_link"]
const MAX_ISLAND: float = 14.0

class Road:
	var a: Vector2
	var b: Vector2
	var dir: Vector2
	var length: float
	var half: float
	var source_half: float
	var kind: String
	var way: String
	var name: String
	var lanes: int
	var bridge: bool
	var major: bool
	var arterial: bool
	# +1 travels a to b, -1 travels b to a, 0 is two-way.
	var flow: int
	var phase: float
	var lift := Vector2.ZERO
	var surface_bias: float = 0.0
	# Lateral unit vectors at each end, mitred into the continuing road.
	var side_a: Vector2
	var side_b: Vector2
	# Cached: a short U-turn or slip between carriageways, never half of a divided road itself.
	var slip: int = -1

	func at(along: float, lateral: float) -> Vector2:
		var t := along/length
		return a.lerp(b,t)+side_a.lerp(side_b,t)*lateral

var _tiles: Dictionary = {}
var _cells: Dictionary = {}
var _nodes: Dictionary = {}

# One metre is one world unit. The source width stays intact; only the importer
# default of 3.1 m per lane on major roads can receive a bounded design correction.
# Packed Dhaka data does not mark whether every width was surveyed. Restrict the
# estimate to its exact nominal 3.1 m/lane pattern and never widen local streets,
# bridges, or distinctly measured widths. Keep the centreline/OSM records unchanged.
static func design_width(item: Dictionary) -> float:
	var width := clampf(float(item.get("width",5.0)),2.0,30.0)
	var count := int(item.get("lane_count",0))
	if bool(item.get("bridge",false)) or String(item.get("class","")) not in ["motorway","trunk","primary","secondary","tertiary"] or count < 2:
		return width
	if absf(width-float(count)*3.1) > 0.025 and absf(width-float(count)*3.0) > 0.025:
		return width
	return minf(30.0,minf(width+2.8,float(count)*3.65+0.50))

static func edge_margin(bridge: bool) -> float:
	return 0.36 if bridge else 0.18

static func direction_width(width: float, one_way: bool, bridge: bool) -> float:
	return maxf(0.1,(width-2.0*edge_margin(bridge))*(1.0 if one_way else 0.5))

static func total_lanes(width: float, one_way: bool, bridge: bool, requested: int = 0) -> int:
	var directions := 1 if one_way else 2
	var usable := direction_width(width,one_way,bridge)
	var capacity := maxi(1,floori(usable/(3.30 if bridge else 2.75)))
	var count := clampi(floori((usable+0.20)/3.1),1,capacity)
	if requested > 0:
		count = clampi(requested/directions,1,capacity)
	return count*directions

# Keep normal travel lanes near full-size road design width; excess road
# corridor remains a shoulder instead of making a CNG look miniature.
static func travel_lane_width(width: float, one_way: bool, bridge: bool, requested: int = 0) -> float:
	var count := total_lanes(width,one_way,bridge,requested)/(1 if one_way else 2)
	return minf(3.75,direction_width(width,one_way,bridge)/count)

func clear() -> void:
	_tiles.clear()
	_cells.clear()
	_nodes.clear()

func has_tile(tile: Vector2i) -> bool:
	return _tiles.has(tile)

func tiles() -> Array:
	return _tiles.keys()

func roads(tile: Vector2i) -> Array:
	return _tiles.get(tile,[])

static func _node(point: Vector2) -> Vector2i:
	return Vector2i((point*10.0).round())

func _covered_cells(road: Road) -> Array[Vector2i]:
	var low := (Vector2(minf(road.a.x,road.b.x),minf(road.a.y,road.b.y))-Vector2.ONE*(road.half+1.0))/CELL
	var high := (Vector2(maxf(road.a.x,road.b.x),maxf(road.a.y,road.b.y))+Vector2.ONE*(road.half+1.0))/CELL
	var result: Array[Vector2i] = []
	for x in range(floori(low.x),floori(high.x)+1):
		for y in range(floori(low.y),floori(high.y)+1):
			var middle := (Vector2(x,y)+Vector2.ONE*0.5)*CELL
			if Geometry2D.get_closest_point_to_segment(middle,road.a,road.b).distance_to(middle) <= road.half+1.0+CELL*0.7072:
				result.append(Vector2i(x,y))
	return result

func add_tile(tile: Vector2i, items: Array, origin: Vector2) -> void:
	var list: Array[Road] = []
	var previous: Road = null
	for item in items:
		if not item is Dictionary or not item.get("a") is Array or not item.get("b") is Array or item["a"].size() != 2 or item["b"].size() != 2:
			continue
		var road := Road.new()
		road.a = Vector2(float(item["a"][0]),float(item["a"][1]))+origin
		road.b = Vector2(float(item["b"][0]),float(item["b"][1]))+origin
		if not road.a.is_finite() or not road.b.is_finite() or road.a.distance_to(road.b) < 0.05:
			continue
		road.length = road.a.distance_to(road.b)
		road.dir = (road.b-road.a)/road.length
		road.source_half = clampf(float(item.get("width",5.0))*0.5,1.0,15.0)
		road.half = clampf(float(item.get("render_width",road.source_half*2.0))*0.5,1.0,15.0)
		road.kind = String(item.get("class","residential"))
		road.way = String(item.get("way",""))
		road.name = String(item.get("name",""))

		road.bridge = bool(item.get("bridge",false))
		road.major = road.kind in MAJOR
		road.arterial = road.major or road.kind in LINKS or road.kind == "motorway"
		var oneway := String(item.get("oneway","unknown"))
		road.flow = 1 if oneway in ["yes","1","true"] or (oneway == "unknown" and road.kind in ["motorway","motorway_link"]) else (-1 if oneway == "-1" else 0)
		road.lanes = total_lanes(road.half*2.0,road.flow != 0,road.bridge,int(item.get("lane_count",0)))
		# Distinct same-grade ribbons can cross without coplanar z-fighting.
		# Keep each mapped way continuous, and keep the offset below one centimetre.
		road.surface_bias = (0.004 if road.arterial else 0.0)+float(posmod(road.way.hash(),997))/997.0*0.003
		var deck: Array = item.get("deck_offset",[0.0,0.0])
		road.lift = Vector2(float(deck[0]),float(deck[1]))
		if previous != null and previous.way == road.way and previous.b.distance_to(road.a) < 0.1:
			road.phase = previous.phase+previous.length
		road.side_a = road.dir.orthogonal()
		road.side_b = road.side_a
		previous = road
		list.append(road)
		for cell in _covered_cells(road):
			if not _cells.has(cell):
				_cells[cell] = []
			_cells[cell].append(road)
		for point: Vector2 in [road.a,road.b]:
			var key := _node(point)
			if not _nodes.has(key):
				_nodes[key] = []
			_nodes[key].append(road)
	_tiles[tile] = list

func remove_tile(tile: Vector2i) -> void:
	for road: Road in _tiles.get(tile,[]):
		for cell in _covered_cells(road):
			_cells[cell].erase(road)
			if _cells[cell].is_empty():
				_cells.erase(cell)
		for point: Vector2 in [road.a,road.b]:
			var key := _node(point)
			if _nodes.has(key):
				_nodes[key].erase(road)
				if _nodes[key].is_empty():
					_nodes.erase(key)
	_tiles.erase(tile)

func at_node(point: Vector2) -> Array:
	return _nodes.get(_node(point),[])

func near(point: Vector2) -> Array:
	return _cells.get(Vector2i((point/CELL).floor()),[])

# Only an actual elevated deck footprint shades the ground. Do not extend the
# ends of ramps or classify adjacent sunny medians as covered.
func under_flyover(point: Vector2) -> bool:
	for road: Road in near(point):
		if not road.bridge:
			continue
		var along := (point-road.a).dot(road.dir)
		if along < 0.0 or along > road.length:
			continue
		if absf((point-road.a).dot(road.dir.orthogonal())) <= road.half and level_at(road,point) >= 3.0:
			return true
	return false

func _best_partner(road: Road, point: Vector2) -> Road:
	var heading := road.dir if road.b.distance_to(point) < 0.1 else -road.dir
	var best: Road = null
	var score: float = 0.5
	for other: Road in at_node(point):
		if other == road or absf(level_at(other,point)-level_at(road,point)) > 0.35:
			continue
		var leaving := other.dir if other.a.distance_to(point) < 0.1 else -other.dir
		var value := heading.dot(leaving)-absf(other.half-road.half)*0.08+(0.1 if other.way == road.way else 0.0)
		if value > score:
			score = value
			best = other
	return best

func partner(road: Road, point: Vector2) -> Road:
	var best := _best_partner(road,point)
	return best if best != null and _best_partner(best,point) == road else null

func miter(tile: Vector2i) -> void:
	for road: Road in roads(tile):
		for start: bool in [true,false]:
			var point := road.a if start else road.b
			var other := partner(road,point)
			if other == null:
				continue
			# Direction of the other road expressed in this road's sense of travel.
			var next := other.dir if (other.a.distance_to(point) < 0.1) != start else -other.dir
			var bisector := (road.dir+next).normalized().orthogonal()
			var side := bisector/maxf(0.6,bisector.dot(road.dir.orthogonal()))
			if start:
				road.side_a = side
			else:
				road.side_b = side

func blocked(point: Vector2, road: Road, margin: float, arterial_only: bool = false, skip_parallel: bool = false) -> bool:
	for other: Road in near(point):
		if other == road or other.bridge != road.bridge or (arterial_only and not other.arterial):
			continue
		if skip_parallel and absf(other.dir.dot(road.dir)) > 0.85:
			continue
		if Geometry2D.get_closest_point_to_segment(point,other.a,other.b).distance_to(point) < other.half+margin:
			return true
	return false

func is_slip(road: Road) -> bool:
	var label := road.name.to_lower().replace("-"," ").replace("_"," ")
	if "u loop" in label or "u turn" in label or "uturn" in label:
		return true
	if road.slip >= 0:
		return road.slip == 1
	var total := road.length
	var closed: int = 0
	for start: bool in [true,false]:
		var current := road
		var point := road.a if start else road.b
		while total < 70.0:
			var next := partner(current,point)
			if next == null:
				if at_node(point).size() > 1:
					closed += 1
				break
			total += next.length
			point = next.b if next.a.distance_to(point) < 0.1 else next.a
			current = next
	road.slip = 1 if closed == 2 and total < 70.0 else 0
	return road.slip == 1

func island_open(point: Vector2, road: Road, narrow: bool) -> bool:
	# Honor mapped connector geometry including shallow-angle U loops. The
	# larger end clearance is for turning swept paths, not invented openings.
	for other: Road in near(point):
		if other == road:
			continue
		var delta := absf(level_at(other,point)-level_at(road,point))
		# A low ramp can straddle a surface median while the median's
		# collision wall still rises into the vehicle's swept volume.
		if other.bridge and not road.bridge and delta < 1.55:
			if Geometry2D.get_closest_point_to_segment(point,other.a,other.b).distance_to(point) < other.half+0.85:
				return true
		if delta > 0.65:
			continue
		var connector := is_slip(other)
		var twin := other.bridge == road.bridge and other.major and other.flow != 0 and absf(other.dir.dot(road.dir)) > 0.85 and not connector
		if twin and narrow:
			continue
		var margin := -0.05 if twin else (3.4 if connector else 1.35)
		if Geometry2D.get_closest_point_to_segment(point,other.a,other.b).distance_to(point) < other.half+margin:
			return true
	return false

# Median reserve is derived from both opposing carriageways, not from stale
# hand-listed OSM building IDs. Same-grade only; no arbitrary building removal
# in an ordinary city block between unrelated roads.
func low_ramp_crosses(point: Vector2, road: Road) -> bool:
	if road.bridge:
		return false
	for other: Road in near(point):
		if other.bridge and level_at(other,point) < 1.55 and Geometry2D.get_closest_point_to_segment(point,other.a,other.b).distance_to(point) < other.half+0.85:
			return true
	return false

func in_median(point: Vector2) -> bool:
	for road: Road in near(point):
		if not road.major or road.flow == 0 or road.bridge or is_slip(road):
			continue
		var along := (point-road.a).dot(road.dir)
		if along < -0.1 or along > road.length+0.1:
			continue
		var lateral := (point-road.a).dot(-road.dir.orthogonal()*float(road.flow))
		if lateral < road.half-0.25 or lateral > road.half+MAX_ISLAND:
			continue
		var gap := twin_gap(road,clampf(along,0,road.length))
		if gap >= 0.0 and gap <= MAX_ISLAND and lateral <= road.half+gap+0.25:
			return true
	return false

static func level_at(road: Road, point: Vector2) -> float:
	var along := clampf((point-road.a).dot(road.dir)/road.length,0.0,1.0)
	return lerpf(road.lift.x,road.lift.y,along)

func deck_shared(point: Vector2, road: Road) -> bool:
	# Only an actual adjoining, almost coplanar deck may interrupt a parapet.
	# A clamped closest point used to give every connected segment a round
	# extension beyond its ends, causing holes along bends and ramp joins.
	var level := level_at(road,point)
	for other: Road in near(point):
		if other == road:
			continue
		var delta := absf(level_at(other,point)-level)
		# Where the mapped low ramp occupies the same space as the surface
		# carriageway, keep a clear swept path until the ramp separates.
		# Never cut a parapet across a high, grade-separated road.
		if not other.bridge and level < 2.20:
			var away := Geometry2D.get_closest_point_to_segment(point,other.a,other.b).distance_to(point)
			if away < minf(1.8,other.half*0.65):
				return true
		if delta > 0.35 or (not other.bridge and level > 0.18):
			continue
		if (partner(road,road.a) == other or partner(road,road.b) == other) and absf(other.half-road.half) < 0.3:
			continue
		var h := other.half+0.05
		var ring := PackedVector2Array([other.at(0.0,-h),other.at(other.length,-h),other.at(other.length,h),other.at(0.0,h)])
		if Geometry2D.is_point_in_polygon(point,ring):
			return true
	return false

func road_below(point: Vector2, level: float, margin: float) -> bool:
	for other: Road in near(point):
		if level_at(other,point) < level-1.6 and Geometry2D.get_closest_point_to_segment(point,other.a,other.b).distance_to(point) < other.half+margin:
			return true
	return false

func free_spans(road: Road, lateral: float, margin: float, arterial_only: bool = false, skip_parallel: bool = false) -> Array[Vector2]:
	# Stretches of a line parallel to the road that no other carriageway covers.
	return spans_where(road,lateral,func(point: Vector2): return blocked(point,road,margin,arterial_only,skip_parallel))

func spans_where(road: Road, lateral: float, is_blocked: Callable) -> Array[Vector2]:
	var spans: Array[Vector2] = []
	var count := maxi(2,ceili(road.length/2.0))
	var open_at: float = -1.0
	var before: bool = true
	for i in count+1:
		var along := road.length*float(i)/count
		var hit: bool = is_blocked.call(road.at(along,lateral))
		if hit != before:
			var edge := along
			if i > 0:
				var low := road.length*float(i-1)/count
				var high := along
				for step in 4:
					var middle := (low+high)*0.5
					if is_blocked.call(road.at(middle,lateral)) == before:
						low = middle
					else:
						high = middle
				edge = (low+high)*0.5
			if hit:
				spans.append(Vector2(open_at,edge))
				open_at = -1.0
			else:
				open_at = edge
		before = hit
	if open_at >= 0.0:
		spans.append(Vector2(open_at,road.length))
	return spans.filter(func(span: Vector2): return span.y-span.x > 0.4)

func twin_gap(road: Road, along: float) -> float:
	# Clear distance from this carriageway to the opposing one on the driver's right; INF when there is none.
	if road.flow == 0 or not road.major or is_slip(road):
		return INF
	var center := road.a+road.dir*along
	var right := -road.dir.orthogonal()*float(road.flow)
	var best := INF
	for reach: float in [0.0,CELL*0.8]:
		for other: Road in near(center+right*reach):
			if other == road or other.flow == 0 or not other.major or other.bridge != road.bridge:
				continue
			if road.dir.dot(other.dir)*float(road.flow*other.flow) > -0.85:
				continue
			if is_slip(other):
				continue
			var steep := right.cross(other.dir)
			if absf(steep) < 0.1:
				continue
			var to_other := other.a-center
			var distance := to_other.cross(other.dir)/steep
			var position := to_other.cross(right)/steep
			if distance > 0.5 and position >= -0.05 and position <= other.length+0.05:
				best = minf(best,distance-road.half-other.half)
	return best

func gap_beside(road: Road, along: float, side: float, limit: float) -> Array:
	# Clear distance straight out from the edge of this road to the next carriageway, and that
	# carriageway. [INF, null] when there is none within the limit.
	var out := road.side_a.lerp(road.side_b,along/road.length).normalized()*side
	var edge := road.at(along,road.half*side)
	var gone: float = 0.05
	while gone < limit:
		var point := edge+out*gone
		var clear: float = 0.9
		for other: Road in near(point):
			if other == road or other.bridge != road.bridge or not other.arterial:
				continue
			var away := Geometry2D.get_closest_point_to_segment(point,other.a,other.b).distance_to(point)-other.half
			if away < 0.05:
				return [gone,other]
			clear = minf(clear,away)
		gone += maxf(clear,0.1)
	return [INF,null]

func street_facing(point: Vector2, normal: Vector2, reach: float) -> Road:
	var best: Road = null
	var score := INF
	for ahead: float in [0.0,CELL*0.6]:
		for road: Road in near(point+normal*ahead):
			if road.bridge:
				continue
			var closest := Geometry2D.get_closest_point_to_segment(point,road.a,road.b)
			var distance := closest.distance_to(point)
			if distance-road.half > reach or (closest-point).dot(normal) < distance*0.6:
				continue
			var value := distance-road.half-(6.0 if road.major else 0.0)
			if value < score:
				score = value
				best = road
	return best

func on_carriageway(point: Vector2, margin: float) -> bool:
	for road: Road in near(point):
		if Geometry2D.get_closest_point_to_segment(point,road.a,road.b).distance_to(point) < road.half+margin:
			return true
	return false

