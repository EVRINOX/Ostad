class_name StreetMesher
extends RefCounted

# Builds one tile of carriageways, footpaths, central islands and paint from mapped segments.
const DECK: float = 0.16
const DECK_DEPTH: float = 0.75
const PARAPET_HEIGHT: float = 0.92
const FOOTPATH: float = 1.5
const FOOTPATH_RISE: float = 0.15
const ISLAND_RISE: float = 0.26
const ISLAND_WALL: float = 1.0
const PAINT: float = 0.006

var net: RoadNetwork
var terrain: TerrainGrid
var origin: Vector2
var signals: Array[Vector2] = []
var driveways: Array[Dictionary] = []
var mapped_crossings: Array[Vector2] = []
var potholes: Array[Dictionary] = []
var _flat_walks: Array[Dictionary] = []
# Island centre lines in region metres, used for planting and pedestrians.
var islands: Array[Dictionary] = []
var barrier := PackedVector3Array()
# Zebra crossings pedestrians may use.
var crossings: Array[Dictionary] = []
var asphalt := QuadMesh3D.new()
var paint := QuadMesh3D.new()
var paving := QuadMesh3D.new()
var kerb := QuadMesh3D.new()
var planting := QuadMesh3D.new()
var dust := QuadMesh3D.new()
var deck := QuadMesh3D.new()
var litter := QuadMesh3D.new()
var heap := QuadMesh3D.new()
# Lanes: poured concrete, drain slabs along the edge and the cables overhead.
var concrete := QuadMesh3D.new()
var drain := QuadMesh3D.new()
# Walls, stalls, poles and cables in blocks that are only drawn near the camera: [painted, posters].
const BLOCK: float = 125.0
var blocks: Dictionary = {}
var near: QuadMesh3D
var posters: QuadMesh3D
var fade := QuadMesh3D.new()
# Slim posts people walk round: x, z, radius.
var posts: Array[Vector3] = []
# Footpaths left between two carriageways become small islands: road -> side -> stretches of real footpath.
var _paths: Dictionary = {}
const NEAR_TWIN: float = 11.0
const LANES: Array[String] = ["residential","living_street","unclassified","service"]
# Speed breakers: centre, direction of travel, half road width.
var bumps: Array[Dictionary] = []
# Overflowing collection points: position and heading.
var dumps: Array[Dictionary] = []
# Outlines of yard walls and stalls: solid for people, trees and vehicles.
var fences: Array[PackedVector2Array] = []
var _filth := FastNoiseLite.new()
const BUMP_HALF: float = 0.75
const BUMP_RISE: float = 0.1

func _init(network: RoadNetwork, ground: TerrainGrid, tile_origin: Vector2) -> void:
	net = network
	terrain = ground
	origin = tile_origin
	_filth.seed = 77
	_filth.frequency = 0.0042

var _tile: Vector2i

func build(tile: Vector2i) -> void:
	_tile = tile
	var beside: Array = []
	for road: RoadNetwork.Road in net.roads(tile):
		_carriageway(road)
		if road.bridge:
			_deck(road)
			if road.major:
				_lines(road)
			continue
		_speed_breaker(road)
		_road_wear(road)
		_litter(road)
		var island_side := 0
		if road.major and road.flow != 0:
			island_side = -road.flow if _island(road) else 0
		for side in [-1,1]:
			var spans := net.free_spans(road,(road.half+0.35)*side,0.0)
			for span in spans:
				if _is_lane(road):
					_lane_edge(road,span,float(side))
				else:
					_shoulder(road,span,float(side),road.major)
				if road.major and side != island_side:
					if terrain.smoothing > 0 and span.x > 0.05 and span.y < road.length-0.05:
						# Pockets of a junction are surfaced like the road; footpaths and islands stand on that.
						_strip(asphalt,road,span.x,span.y,road.half*side,(road.half+2.4)*side,-0.006,0.2)
					for path in _split(road,span,float(side)):
						beside.append([road,path,float(side)])
		if road.major:
			_lines(road)
		_mapped_zebras(road)

	# Footpaths come last, clipped where some other road has already made the ground an island.
	var cells: Dictionary = {}
	for island in islands:
		var a: Vector2 = island["a"]
		var b: Vector2 = island["b"]
		var reach := float(island["gap"])*0.5
		var low := ((a.min(b)-Vector2.ONE*reach)/10.0).floor()
		var high := ((a.max(b)+Vector2.ONE*reach)/10.0).floor()
		for x in range(int(low.x),int(high.x)+1):
			for y in range(int(low.y),int(high.y)+1):
				if not cells.has(Vector2i(x,y)):
					cells[Vector2i(x,y)] = []
				cells[Vector2i(x,y)].append([a,b,reach])
	for item: Array in beside:
		var road: RoadNetwork.Road = item[0]
		var path: Vector2 = item[1]
		var side: float = item[2]
		var count := maxi(1,ceili((path.y-path.x)/1.0))
		var run: float = -1.0
		var flat: float = -1.0
		for i in count+1:
			var along := lerpf(path.x,path.y,float(i)/count)
			var on_island: bool = false
			for reach: float in [0.3,1.2]:
				var spot := road.at(along,(road.half+reach)*side)
				for island: Array in cells.get(Vector2i((spot/10.0).floor()),[]):
					on_island = on_island or Geometry2D.get_closest_point_to_segment(spot,island[0],island[1]).distance_to(spot) < float(island[2])
			var gate := false
			for reach: float in [0.0,0.8,1.5]:
				gate = gate or driveway_at(road.at(along,(road.half+reach)*side))
			if gate and not on_island and flat < 0.0:
				flat = along
			if flat >= 0.0 and (not gate or on_island or i == count):
				if along-flat > 1.0:
					var lateral := (road.half+0.8)*side
					_flat_walks.append({"a":road.at(flat,lateral),"b":road.at(along,lateral),"rise":0.0,"crossing":false,"road":road})
				flat = -1.0
			on_island = on_island or gate
			if not on_island and run < 0.0:
				run = along
			if run >= 0.0 and (on_island or i == count):
				var stop := along if not on_island else lerpf(path.x,path.y,float(i-1)/count)
				if stop-run > 1.2 or (stop-run > 0.3 and stop-run > road.length-0.1):
					var piece := Vector2(run,stop)
					_footpath(road,piece,side)
					_apron(road,piece,side)
					var key := [road,int(side)]
					if not _paths.has(key):
						_paths[key] = []
					_paths[key].append(piece)
				run = -1.0

func driveway_at(point: Vector2) -> bool:
	for yard: Dictionary in driveways:
		var offset: Vector2 = point-yard.gate
		var facing: Vector2 = yard.facing
		if absf(offset.dot(facing.orthogonal())) < minf(float(yard.width)*0.5,7.0)+0.4 and absf(offset.dot(facing)) < 7.0:
			return true
	return false

const KERB_CELL: float = 16.0

func kerbs() -> Dictionary:
	# Raised footpaths of this tile by map cell: [kerb start, direction, length, outward normal].
	var cells: Dictionary = {}
	for key: Array in _paths:
		var road: RoadNetwork.Road = key[0]
		var side: float = key[1]
		if road.bridge:
			continue
		for span: Vector2 in _paths[key]:
			# The ends slope down to the side road and can be driven over.
			var from := span.x+(0.0 if _carries_on(road,span,true) else 1.0)
			var to := span.y-(0.0 if _carries_on(road,span,false) else 1.0)
			if to-from < 0.8:
				continue
			var a := road.at(from,road.half*side)
			var b := road.at(to,road.half*side)
			var along := (b-a).normalized()
			var item := [a,along,a.distance_to(b),along.orthogonal()*(1.0 if along.orthogonal().dot(road.dir.orthogonal()*side) > 0.0 else -1.0)]
			var low := ((a.min(b)-Vector2.ONE*3.0)/KERB_CELL).floor()
			var high := ((a.max(b)+Vector2.ONE*3.0)/KERB_CELL).floor()
			for x in range(int(low.x),int(high.x)+1):
				for y in range(int(low.y),int(high.y)+1):
					var cell := Vector2i(x,y)
					if not cells.has(cell):
						cells[cell] = []
					cells[cell].append(item)
	return cells

func walkways(is_clear: Callable) -> Array[Dictionary]:
	# Continuous strips people can walk: footpaths on main roads, road edges in lanes and alleys.
	var result: Array[Dictionary] = crossings.duplicate()
	result.append_array(_flat_walks)
	for road: RoadNetwork.Road in net.roads(_tile):
		if road.bridge or road.length < 2.0 or road.kind in ["motorway","motorway_link","trunk_link"]:
			continue
		var island := net.twin_gap(road,road.length*0.5) < RoadNetwork.MAX_ISLAND
		for side in [-1,1]:
			if island and side == -road.flow:
				continue
			var lateral: float = (road.half+(0.8 if road.major else 0.45))*float(side)
			var spans: Array[Vector2] = net.free_spans(road,lateral,0.3)
			if road.major:
				# Nobody strolls on the strips between two carriageways.
				var walked: Array[Vector2] = []
				for path: Vector2 in _paths.get([road,side],[]):
					for span in spans:
						var shared := Vector2(maxf(path.x,span.x),minf(path.y,span.y))
						if shared.y-shared.x > 2.5:
							walked.append(shared)
				spans = walked
			for span in spans:
				var run := -1.0
				var steps := maxi(1,ceili((span.y-span.x)/1.5))
				for i in steps+1:
					var along := lerpf(span.x,span.y,float(i)/steps)
					var open: bool = is_clear.call(road.at(along,lateral))
					if open and run < 0.0:
						run = along
					if run >= 0.0 and (not open or i == steps):
						var stop := along if open else lerpf(span.x,span.y,float(i-1)/steps)
						if stop-run > 2.5:
							# Mid-block zebras need graph nodes on each footpath,
							# otherwise only their paint exists and no walker can join.
							var cuts: Array[float] = [run,stop]
							for crossing: Dictionary in crossings:
								if crossing.road != road:
									continue
								var middle: Vector2 = (Vector2(crossing.a)+Vector2(crossing.b))*0.5
								var crossing_at := (middle-road.a).dot(road.dir)
								if crossing_at > run+0.5 and crossing_at < stop-0.5:
									cuts.append(crossing_at)
							cuts.sort()
							for j in cuts.size()-1:
								if cuts[j+1]-cuts[j] > 0.2:
									result.append({"a":road.at(cuts[j],lateral),"b":road.at(cuts[j+1],lateral),"rise":FOOTPATH_RISE if road.major else -0.13,"crossing":false,"road":road})
						run = -1.0
	return result

func _point(xz: Vector2, height: float) -> Vector3:
	return Vector3(xz.x-origin.x,terrain.height_at(xz)+height,xz.y-origin.y)

func _steps(road: RoadNetwork.Road, from: float, to: float) -> PackedFloat32Array:
	# Smoothed city ground needs few samples; hill roads and decks follow their slope closely.
	var stride: float = 16.0 if terrain.smoothing > 0 and not road.bridge else 9.0
	var count := maxi(1,ceili((to-from)/stride)) if terrain.available() or road.bridge else 1
	var result := PackedFloat32Array()
	for i in count+1:
		result.append(lerpf(from,to,float(i)/count))
	return result

func _lift(road: RoadNetwork.Road, along: float) -> float:
	return DECK+road.surface_bias+lerpf(road.lift.x,road.lift.y,clampf(along/road.length,0.0,1.0))

func _strip(target: QuadMesh3D, road: RoadNetwork.Road, from: float, to: float, inner: float, outer: float, rise: float, uv_scale: float, tint := Color.WHITE, outer_tint: Variant = null, outer_rise: float = INF, underside: bool = false) -> void:
	# Horizontal ribbon between two lateral offsets, UVs in world space so neighbours match.
	if outer_rise == INF:
		outer_rise = rise
	var steps := _steps(road,from,to)
	for i in steps.size()-1:
		var quad: Array[Vector3] = []
		var uv: Array[Vector2] = []
		for lateral in [inner,outer]:
			for along in [steps[i],steps[i+1]]:
				var xz := road.at(along,lateral)
				quad.append(_point(xz,_lift(road,along)+(rise if lateral == inner else outer_rise)))
				uv.append(xz*uv_scale)
		target.quad(quad[0],quad[1],quad[2],quad[3],Vector3.DOWN if underside else Vector3.UP,uv[0],uv[1],uv[2],uv[3],tint,outer_tint)

func _face(target: QuadMesh3D, road: RoadNetwork.Road, from: float, to: float, lateral: float, low: float, high: float, facing: float) -> void:
	# Vertical kerb face. One texture repeat is two painted metres.
	var steps := _steps(road,from,to)
	var normal2 := road.dir.orthogonal()*facing
	for i in steps.size()-1:
		var p := road.at(steps[i],lateral)
		var q := road.at(steps[i+1],lateral)
		var u0 := (road.phase+steps[i])*0.5
		var u1 := (road.phase+steps[i+1])*0.5
		target.quad(_point(p,_lift(road,steps[i])+low),_point(q,_lift(road,steps[i+1])+low),
			_point(p,_lift(road,steps[i])+high),_point(q,_lift(road,steps[i+1])+high),Vector3(normal2.x,0,normal2.y),
			Vector2(u0,1),Vector2(u1,1),Vector2(u0,0),Vector2(u1,0))

func _carriageway(road: RoadNetwork.Road) -> void:
	# Some lanes are poured concrete; they lie a hair lower so the junction belongs to the bigger road.
	var poured := _is_poured(road)
	var target := concrete if poured else asphalt
	var sunk: float = -0.012 if poured else 0.0
	_strip(target,road,0.0,road.length,-road.half,road.half,sunk,0.25 if poured else 0.2,Color("#b3aea4") if poured else Color.WHITE)
	# Rounded ends fill the wedge where roads meet at an angle or change width.
	for start: bool in [true,false]:
		var node := road.a if start else road.b
		var adjoining: Array = net.at_node(node).filter(func(other: RoadNetwork.Road): return absf(RoadNetwork.level_at(other,node)-RoadNetwork.level_at(road,node)) < 0.35)
		if adjoining.size() < 2:
			continue
		var next := net.partner(road,node)
		if next != null and next not in adjoining:
			next = null
		if next != null and absf(next.half-road.half) < 0.3:
			continue
		var hidden: bool = false
		for other: RoadNetwork.Road in adjoining:
			if other != road and other.half >= road.half and Geometry2D.get_closest_point_to_segment(node,other.a,other.b).distance_to(node)+road.half <= other.half:
				hidden = true
		if hidden:
			continue
		var height := _lift(road,0.0 if start else road.length)-0.004
		var rim := PackedVector3Array()
		for i in 12:
			rim.append(_point(node+Vector2.from_angle(TAU*i/12.0)*road.half*1.03,height))
		if poured:
			for i in rim.size():
				rim[i].y += sunk
		target.fan(_point(node,height+sunk),rim,0.25 if poured else 0.2,origin)

func _deck(road: RoadNetwork.Road) -> void:
	# Closed slab, bevelled concrete parapets and a darker fascia. Use the same
	# mitred road cross-section at every station, including adjacent road ends.
	for side: float in [-1.0,1.0]:
		for span in net.spans_where(road,(road.half+0.06)*side,func(point: Vector2): return net.deck_shared(point,road)):
			var steps := _steps(road,span.x,span.y)
			for i in steps.size()-1:
				var u := steps[i]
				var v := steps[i+1]
				var p := road.at(u,road.half*side)
				var q := road.at(v,road.half*side)
				var y0 := _lift(road,u)
				var y1 := _lift(road,v)
				var out := road.dir.orthogonal()*side
				var solid := maxf(y0,y1) < 3.4 and not net.road_below((p+q)*0.5,(y0+y1)*0.5-DECK,0.5)
				var low0 := -0.2 if solid else y0-DECK_DEPTH
				var low1 := -0.2 if solid else y1-DECK_DEPTH
				var edge0 := road.at(u,(road.half-0.33)*side)
				var edge1 := road.at(v,(road.half-0.33)*side)
				# Profile: tapered slab soffit, drip ledge, chamfered barrier cap,
				# Jersey heel and toe. All offsets share the same mitered station.
				var profile := [
					Vector2(0.24,-DECK_DEPTH),Vector2(0.03,-0.49),
					Vector2(0.0,-0.46),Vector2(0.0,-0.06),
					Vector2(0.035,0.02),Vector2(0.045,0.80),
					Vector2(0.085,PARAPET_HEIGHT),Vector2(0.20,PARAPET_HEIGHT),
					Vector2(0.245,0.80),Vector2(0.27,0.27),Vector2(0.33,0.06),Vector2(0.33,0.0),
				]
				if terrain.smoothing <= 0:
					profile = [Vector2(0.24,-DECK_DEPTH),Vector2(0.0,-0.46),Vector2(0.0,-0.06),Vector2(0.085,PARAPET_HEIGHT),Vector2(0.20,PARAPET_HEIGHT),Vector2(0.33,0.0)]
				var shades := [Color("858982"),Color("717a77"),Color("a5a8a1"),Color("838983"),Color("b9bbb1"),Color("c4c4b7"),Color("d2d2c8"),Color("c0c2b8"),Color("b0b3a9"),Color("a7aaa0"),Color("979b94")]
				for band in profile.size()-1:
					var r: Vector2 = profile[band]
					var t: Vector2 = profile[band+1]
					var a0 := road.at(u,(road.half-r.x)*side)
					var a1 := road.at(v,(road.half-r.x)*side)
					var b0 := road.at(u,(road.half-t.x)*side)
					var b1 := road.at(v,(road.half-t.x)*side)
					var n := Vector3(out.x*(t.y-r.y),t.x-r.x,out.y*(t.y-r.y)).normalized()
					var a := _point(a0,y0+r.y)
					var b := _point(a1,y1+r.y)
					var c := _point(b0,y0+t.y)
					var d := _point(b1,y1+t.y)
					var uv0 := Vector2((road.phase+u)/2.1,r.y/2.1)
					var uv1 := Vector2((road.phase+v)/2.1,r.y/2.1)
					deck.quad(a,b,c,d,n,uv0,uv1,Vector2(uv0.x,t.y/2.1),Vector2(uv1.x,t.y/2.1),shades[band])
				if solid:
					var toe0 := road.at(u,(road.half-0.24)*side)
					var toe1 := road.at(v,(road.half-0.24)*side)
					deck.quad(_point(toe0,low0),_point(toe1,low1),_point(toe0,y0-DECK_DEPTH),_point(toe1,y1-DECK_DEPTH),Vector3(out.x,0,out.y),Vector2(u/2.0,low0/2.0),Vector2(v/2.0,low1/2.0),Vector2(u/2.0,(y0-DECK_DEPTH)/2.0),Vector2(v/2.0,(y1-DECK_DEPTH)/2.0),Color("95978e"))
				var a := _point(edge0,low0 if solid else y0-0.06)
				var b := _point(edge1,low1 if solid else y1-0.06)
				var c := _point(edge0,y0+PARAPET_HEIGHT)
				var d := _point(edge1,y1+PARAPET_HEIGHT)
				barrier.append_array([a,b,c,c,b,d])
	# Always close the underside; the buried part of a ramp is naturally hidden by terrain.
	# The former min-lift gate left an open slab on a segment that crossed the threshold.
	_strip(deck,road,0.0,road.length,-road.half+0.24,road.half-0.24,-DECK_DEPTH,0.3,Color("#a1a39d"),null,INF,true)

	# Shallow construction seams along the girder bays, no loss of vehicle
	# clearance or new collision shapes. Keep the slab closed.
	if road.half > 2.4 and terrain.smoothing > 0:
		for lateral: float in [-road.half*0.45,road.half*0.45]:
			_strip(deck,road,0.0,road.length,lateral-0.035,lateral+0.035,-DECK_DEPTH-0.006,0.30,Color("#686f6a"),null,INF,true)
	# Physical rubber expansion seals, and a sparse line of elevated lamp poles.
	# No new materials, shadow-casting lights or extra draw calls.
	var joint := ceilf((road.phase+0.1)/24.0)*24.0-road.phase
	while joint < road.length-0.10:
		if _lift(road,joint)>2.5:
			_strip(deck,road,joint-0.025,joint+0.025,-road.half+0.34,road.half-0.34,0.007,0.5,Color("565b58"))
		joint += 24.0
	var lamp_stride := 36.0 if terrain.smoothing > 0 else 72.0
	var station := ceilf((road.phase+0.1)/lamp_stride)*lamp_stride-road.phase
	while station < road.length-0.10:
		if _lift(road,station)>2.5:
			var side := 1.0 if int((road.phase+station)/36.0)%2 == 0 else -1.0
			var at := road.at(station,(road.half-0.08)*side)
			var bottom := _point(at,_lift(road,station)+PARAPET_HEIGHT)
			var top := bottom+Vector3.UP*5.9
			var across := road.dir.orthogonal()*-side
			var arm := Vector3(across.x,0.0,across.y)
			_bridge_beam(bottom,top,0.072,0.042)
			_bridge_beam(top,top+arm*0.50+Vector3.UP*0.32,0.042,0.035)
			_bridge_beam(top+arm*0.50+Vector3.UP*0.32,top+arm*1.44+Vector3.UP*0.43,0.035,0.032)
			_bridge_beam(top+arm*1.30+Vector3.UP*0.42,top+arm*1.82+Vector3.UP*0.42,0.10,0.075)
		station += lamp_stride

func _bridge_beam(a: Vector3, b: Vector3, r0: float, r1: float) -> void:
	var axis := (b-a).normalized()
	var tangent := axis.cross(Vector3.RIGHT if absf(axis.x)<0.85 else Vector3.FORWARD).normalized()
	var bitangent := axis.cross(tangent)
	for i in 6:
		var d0 := tangent*cos(TAU*i/6.0)+bitangent*sin(TAU*i/6.0)
		var d1 := tangent*cos(TAU*(i+1)/6.0)+bitangent*sin(TAU*(i+1)/6.0)
		deck.quad(a+d0*r0,a+d1*r0,b+d0*r1,b+d1*r1,(d0+d1).normalized(),Vector2.ZERO,Vector2(0.1,0),Vector2(0,a.distance_to(b)/2.0),Vector2(0.1,a.distance_to(b)/2.0),Color("717d7d"))


func pier(road: RoadNetwork.Road, foot: Vector2, under: Vector2, level: float) -> void:
	var side := road.dir.orthogonal()
	var ground := terrain.height_at(foot)
	var top := terrain.height_at(under)+DECK+level-DECK_DEPTH
	if top-ground < 1.3:
		return
	var reach := foot.distance_to(under)
	# Octagonal/chamfered column and tapered T-cap, batched into the deck mesh.
	# The taper gives real depth without a high-sided cylinder or separate draws.
	_pier_section(foot,road.dir,Vector2(0.66,0.66),Vector2(0.64,0.64),ground-0.25,top-1.20,true,true)
	_pier_section(foot,road.dir,Vector2(0.64,0.64),Vector2(0.72,0.85),top-1.20,top-0.63,false,true)
	var head_center := (foot+under)*0.5
	var span := maxf(road.half*0.70,reach*0.5+0.74)
	_pier_section(head_center,road.dir,Vector2(0.72,maxf(maxf(0.85,span*0.54),reach*0.5+0.30)),Vector2(0.78,span),top-0.63,top-0.20,false)
	_pier_section(head_center,road.dir,Vector2(0.78,span),Vector2(0.78,span),top-0.20,top-0.065,false)
	_pier_section(head_center,road.dir,Vector2(0.68,span*0.93),Vector2(0.68,span*0.93),top-0.065,top,false,false,Color("#65675f"))

func _pier_section(center: Vector2, along: Vector2, low: Vector2, high: Vector2, bottom: float, top: float, collides: bool, rounded: bool = false, tint := Color("#a4a49b")) -> void:
	var side := along.orthogonal()
	var rings: Array[PackedVector3Array] = []
	for spec: Array in [[low,bottom],[high,top]]:
		var h: Vector2 = spec[0]
		var bevel := minf(0.27,minf(h.x,h.y)*0.34)
		var outline := [Vector2(-h.x+bevel,-h.y),Vector2(h.x-bevel,-h.y),Vector2(h.x,-h.y+bevel),Vector2(h.x,h.y-bevel),Vector2(h.x-bevel,h.y),Vector2(-h.x+bevel,h.y),Vector2(-h.x,h.y-bevel),Vector2(-h.x,-h.y+bevel)]
		if rounded:
			outline.clear()
			var sides := 16 if terrain.smoothing > 0 else 8
			for spoke in sides:
				outline.append(Vector2.from_angle(TAU*spoke/float(sides))*h)
		var ring := PackedVector3Array()
		for p: Vector2 in outline:
			var q := center+along*p.x+side*p.y-origin
			ring.append(Vector3(q.x,float(spec[1]),q.y))
		rings.append(ring)
	var sides := rings[0].size()
	for i in sides:
		var j := (i+1)%sides
		var a := rings[0][i]
		var b := rings[0][j]
		var c := rings[1][i]
		var d := rings[1][j]
		var norm := (b-a).cross(c-a).normalized()
		if norm.dot(Vector3((a.x+b.x)*0.5-center.x+origin.x,0,(a.z+b.z)*0.5-center.y+origin.y)) < 0:
			norm = -norm
		deck.quad(a,b,c,d,norm,Vector2(0,bottom*0.45),Vector2(a.distance_to(b)*0.45,bottom*0.45),Vector2(0,top*0.45),Vector2(a.distance_to(b)*0.45,top*0.45),tint)
		if collides:
			barrier.append_array([a,b,c,c,b,d])
	# Cap triangles use a duplicate point in a quad, kept in one existing batch.
	for row in (2 if terrain.smoothing > 0 else 1):
		var center3 := Vector3(center.x-origin.x,bottom if row == 0 else top,center.y-origin.y)
		for i in sides:
			var a := rings[row][i]
			var b := rings[row][(i+1)%sides]
			deck.quad(center3,a,b,b,Vector3.DOWN if row == 0 else Vector3.UP,Vector2.ZERO,Vector2(1,0),Vector2(0,1),Vector2(0,1),Color("969990"))

func bump_positions(road: RoadNetwork.Road) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	var code := absi(road.way.hash()+roundi(road.a.x*3.0)+roundi(road.a.y*7.0))
	var chance: int = 0
	if road.kind in ["residential","unclassified","living_street"]:
		chance = 30
	elif road.kind == "tertiary":
		chance = 38
	elif road.kind == "secondary":
		chance = 24
	if road.length < 16.0 or code%100 >= chance:
		return result
	var along := road.length*(0.35+float(code/100%30)/100.0)
	if not net.blocked(road.at(along,0.0),road,4.0,false,true):
		result.append(along)
	return result

func _speed_breaker(road: RoadNetwork.Road) -> void:
	for along in bump_positions(road):
		bumps.append({"at":road.at(along,0.0),"dir":road.dir,"half":road.half})
		const SLICES := 4
		for i in SLICES:
			var t0 := -1.0+2.0*i/SLICES
			var t1 := -1.0+2.0*(i+1)/SLICES
			var h0 := _lift(road,along)+0.012+BUMP_RISE*cos(t0*PI*0.5)
			var h1 := _lift(road,along)+0.012+BUMP_RISE*cos(t1*PI*0.5)
			var p := road.at(along+t0*BUMP_HALF,-road.half+0.05)
			var q := road.at(along+t0*BUMP_HALF,road.half-0.05)
			var r := road.at(along+t1*BUMP_HALF,-road.half+0.05)
			var s := road.at(along+t1*BUMP_HALF,road.half-0.05)
			var lean := road.dir*sin((t0+t1)*0.25*PI)*0.25
			var width := road.half
			# Hand-painted bars: the kerb paint sheet, stretched along the hump.
			kerb.quad(_point(p,h0),_point(q,h0),_point(r,h1),_point(s,h1),Vector3(lean.x,1,lean.y).normalized(),
				Vector2(0,0.1+0.15*i),Vector2(width,0.1+0.15*i),Vector2(0,0.25+0.15*i),Vector2(width,0.25+0.15*i))

func _road_wear(road: RoadNetwork.Road) -> void:
	if terrain.smoothing <= 0 or road.bridge or road.length < 14.0 or road.half < 1.7 or _is_poured(road):
		return
	var random := RandomNumberGenerator.new()
	random.seed = hash([road.way,road.a])
	if random.randf() > 0.27:
		return
	var along := random.randf_range(5.0,road.length-5.0)
	var lateral := random.randf_range(-road.half*0.55,road.half*0.55)
	var at := road.at(along,lateral)
	if net.blocked(at,road,1.0) or driveway_at(at):
		return
	var radius := random.randf_range(0.28,0.62)
	var depth := random.randf_range(0.035,0.075)
	potholes.append({"at":at,"radius":radius,"depth":depth})
	var ring := PackedVector2Array()
	for i in 9:
		ring.append(at+Vector2.from_angle(TAU*i/9.0)*radius*random.randf_range(0.86,1.14))
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i+1)%ring.size()]
		var c := at.lerp(a,0.62)
		var d := at.lerp(b,0.62)
		asphalt.quad(_point(a,DECK+0.014),_point(b,DECK+0.014),_point(c,DECK+0.014),_point(d,DECK+0.014),Vector3.UP,a*0.2,b*0.2,c*0.2,d*0.2,Color(0.66,0.62,0.55),Color(0.29,0.27,0.25))
		asphalt.quad(_point(c,DECK+0.014),_point(d,DECK+0.014),_point(at,DECK+0.014),_point(at,DECK+0.014),Vector3.UP,c*0.2,d*0.2,at*0.2,at*0.2,Color(0.28,0.26,0.24),Color(0.19,0.18,0.17))

func dirtiness(point: Vector2) -> float:
	# Broad neighbourhoods are swept, others are not; zero is spotless.
	return clampf(_filth.get_noise_2dv(point)*3.4-0.15,0.0,1.0)

func _litter(road: RoadNetwork.Road) -> void:
	# Only the playable, smoothed city is littered; the hill previews keep their mesh budget.
	if terrain.smoothing <= 0 or road.length < 3.0 or road.kind in ["motorway","motorway_link"]:
		return
	var random := RandomNumberGenerator.new()
	random.seed = road.way.hash()+roundi(road.a.x*11.0)
	for side: float in [-1.0,1.0]:
		var island: bool = road.flow != 0 and int(side) == -road.flow and net.twin_gap(road,road.length*0.5) < RoadNetwork.MAX_ISLAND
		var along := random.randf_range(0.0,3.0)
		while along < road.length:
			var here := road.at(along,road.half*side)
			var dirt := dirtiness(here)
			if dirt <= 0.02:
				along += 9.0
				continue
			# Rubbish gathers against the kerb and on the verge, rarely mid-lane.
			var reach := random.randf_range(-0.9,-0.35) if island or random.randf() < 0.55 else random.randf_range(0.2,2.1)
			var spot := road.at(along,(road.half+reach)*side)
			if not net.blocked(spot,road,0.2,false,false):
				var rise: float = 0.022 if reach < 0.0 else ((FOOTPATH_RISE+0.012) if road.major and reach < FOOTPATH else -0.13)
				var size := random.randf_range(0.65,1.2)
				var axis := Vector2.from_angle(random.randf()*TAU)*size
				var cross := axis.orthogonal()
				var cell := Vector2(random.randi_range(0,1),random.randi_range(0,1))*0.5
				if dirt < 0.4:
					cell.y = 0.0
				var y := _lift(road,along)+rise
				litter.quad(_point(spot-axis-cross,y),_point(spot+axis-cross,y),_point(spot-axis+cross,y),_point(spot+axis+cross,y),Vector3.UP,
					cell+Vector2(0,0.5),cell+Vector2(0.5,0.5),cell,cell+Vector2(0.5,0))
			along += random.randf_range(3.2,8.5)/maxf(0.25,dirt)
		if not island and road.major and road.length > 18.0 and dirtiness(road.at(road.length*0.5,0)) > 0.45 and random.randf() < 0.4:
			var middle := road.length*random.randf_range(0.3,0.7)
			var place := road.at(middle,(road.half+2.6)*side)
			if not net.on_carriageway(place,2.0):
				dumps.append({"at":place,"yaw":atan2(road.dir.x,road.dir.y)+PI*0.5,"along":road.dir})

func add_heaps(is_clear: Callable) -> void:
	# Loose rubbish banked against each skip; needs the buildings, so it runs after them.
	var kept: Array[Dictionary] = []
	for dump in dumps:
		var place: Vector2 = dump["at"]
		if not is_clear.call(place,1.3):
			continue
		kept.append(dump)
		var center: Vector2 = place+dump["along"]*1.7
		var random := RandomNumberGenerator.new()
		random.seed = roundi(place.x*13.0)
		const SIDES := 9
		var top := _point(center,0.5+random.randf()*0.25)
		var rim: Array[Vector3] = []
		var mid: Array[Vector3] = []
		for i in SIDES:
			var turn := Vector2.from_angle(TAU*i/SIDES)
			rim.append(_point(center+turn*random.randf_range(0.95,1.5),0.02))
			mid.append(_point(center+turn*random.randf_range(0.45,0.8),random.randf_range(0.25,0.5)))
		for i in SIDES:
			var j := (i+1)%SIDES
			var normal := ((rim[i]+rim[j])*0.5-Vector3(top.x,rim[i].y-0.7,top.z)).normalized()
			heap.quad(rim[i],rim[j],mid[i],mid[j],normal,Vector2(rim[i].x,rim[i].z)*0.45,Vector2(rim[j].x,rim[j].z)*0.45,Vector2(mid[i].x,mid[i].z)*0.45,Vector2(mid[j].x,mid[j].z)*0.45)
			heap.quad(mid[i],mid[j],top,top,Vector3.UP,Vector2(mid[i].x,mid[i].z)*0.45,Vector2(mid[j].x,mid[j].z)*0.45,Vector2(top.x,top.z)*0.45,Vector2(top.x,top.z)*0.45)
	dumps = kept

func _shoulder(road: RoadNetwork.Road, span: Vector2, side: float, kerbed: bool) -> void:
	# Wind-blown dust collects at the edge and hides the hard cut between asphalt and earth.
	var clear := Color(1,1,1,0)
	var full := Color(1,1,1,0.9)
	var reach := minf(road.half*0.4,1.0)
	if terrain.smoothing > 0 or kerbed:
		_strip(dust,road,span.x,span.y,(road.half-reach)*side,road.half*side,0.008,0.18,clear,full)
	if not kerbed:
		_strip(dust,road,span.x,span.y,road.half*side,(road.half+0.7)*side,0.008,0.18,full,Color(1,1,1,1),-DECK+0.01)

func _footpath(road: RoadNetwork.Road, span: Vector2, side: float) -> void:
	if span.y-span.x < 1.2:
		return
	var inner := road.half*side
	var outer := (road.half+FOOTPATH)*side
	var body := span
	if terrain.smoothing <= 0:
		# Single pair of end caps. The old zero-length call emitted two
		# opposing, coincident faces at each end (black curb artifacts).
		_cap(paving,road,span,inner,outer,-DECK-0.1,FOOTPATH_RISE)
	for start: bool in [true,false]:
		if _carries_on(road,span,start):
			continue
		if terrain.smoothing <= 0:
			# Hill previews already have single closed ends.
			continue
		# Ends slope down to the side road instead of stopping as a step.
		var fall := minf(1.2,(span.y-span.x)*0.3)
		var low := span.x if start else span.y
		var high := low+(fall if start else -fall)
		if start:
			body.x = high
		else:
			body.y = high
		var a := road.at(low,inner)
		var b := road.at(high,inner)
		var c := road.at(low,outer)
		var d := road.at(high,outer)
		var y0 := _lift(road,low)+0.012
		var y1 := _lift(road,high)+FOOTPATH_RISE
		var lean := road.dir*(-1.0 if start else 1.0)*FOOTPATH_RISE/fall
		paving.quad(_point(a,y0),_point(b,y1),_point(c,y0),_point(d,y1),Vector3(lean.x,1,lean.y).normalized(),a*0.55,b*0.55,c*0.55,d*0.55)
		for lateral: float in [inner,outer]:
			var facing := road.dir.orthogonal()*(-side if lateral == inner else side)
			var foot: float = 0.0 if lateral == inner else -DECK-0.1
			var p := road.at(low,lateral)
			var q := road.at(high,lateral)
			paving.quad(_point(p,_lift(road,low)+foot),_point(q,_lift(road,high)+foot),_point(p,y0),_point(q,y1),Vector3(facing.x,0,facing.y),Vector2(0,1),Vector2(fall*0.5,1),Vector2(0,0.9),Vector2(fall*0.5,0))
	_strip(paving,road,body.x,body.y,inner,outer,FOOTPATH_RISE,0.55)
	_face(paving,road,body.x,body.y,inner,0.0,FOOTPATH_RISE,-side)
	_face(paving,road,body.x,body.y,outer,-DECK-0.1,FOOTPATH_RISE,side)

func _carries_on(road: RoadNetwork.Road, span: Vector2, start: bool) -> bool:
	return (start and span.x < 0.01 and net.partner(road,road.a) != null) or (not start and span.y > road.length-0.01 and net.partner(road,road.b) != null)

func _split(road: RoadNetwork.Road, span: Vector2, side: float) -> Array[Vector2]:
	# Keep the footpath where there is a town beside it; where another carriageway follows close by,
	# the strip between them is a kerbed, planted island built half from either road.
	var kept: Array[Vector2] = []
	var count := maxi(1,ceili((span.y-span.x)/1.5))
	var gaps: Array = []
	for i in count+1:
		gaps.append(net.gap_beside(road,clampf(lerpf(span.x,span.y,float(i)/count),0.05,road.length-0.05),side,NEAR_TWIN))
	# A carriageway running roughly the same way makes an island, and so does a pocket of a junction
	# closed on every side. A street merely crossing at the corner does not.
	var pocket: bool = span.x > 0.05 and span.y < road.length-0.05
	for gap: Array in gaps:
		pocket = pocket and gap[0] < INF
	var island := PackedByteArray()
	for gap: Array in gaps:
		island.append(int(gap[0] < INF and (pocket or absf((gap[1] as RoadNetwork.Road).dir.dot(road.dir)) > 0.72)))
	for sweep in 3:
		var before := island.duplicate()
		for i in count+1:
			if gaps[i][0] < INF and ((i > 0 and before[i-1]) or (i < count and before[i+1])):
				island[i] = 1
	for i in count+1:
		if not island[i]:
			gaps[i] = [INF,null]
	var from: int = 0
	while from < count:
		var closed: bool = gaps[from][0] < INF and gaps[from+1][0] < INF
		var to := from+1
		while to < count and (gaps[to][0] < INF and gaps[to+1][0] < INF) == closed:
			to += 1
		var a := lerpf(span.x,span.y,float(from)/count)
		var b := lerpf(span.x,span.y,float(to)/count)
		if closed:
			_islet(road,span,count,from,to,gaps,side)
		elif b-a > (5.0 if span.x > 0.05 and span.y < road.length-0.05 else 0.3):
			if not kept.is_empty() and kept[-1].y > a-0.01:
				kept[-1].y = b
			else:
				kept.append(Vector2(a,b))
		from = to
	return kept

func _islet(road: RoadNetwork.Road, span: Vector2, count: int, first: int, last: int, gaps: Array, side: float) -> void:
	if last <= first:
		return
	var edge := road.half*side
	for i in range(first,last):
		var from := lerpf(span.x,span.y,float(i)/count)
		var to := lerpf(span.x,span.y,float(i+1)/count)
		var g0: float = gaps[i][0]
		var g1: float = gaps[i+1][0]
		var a := road.at(from,edge)
		var b := road.at(to,edge)
		var c := road.at(from,edge+(g0*0.5+0.04)*side)
		var d := road.at(to,edge+(g1*0.5+0.04)*side)
		if maxf(g0,g1) < 0.6:
			# Too thin for a kerb: carriageway surface closes the seam.
			asphalt.quad(_point(a,_lift(road,from)),_point(b,_lift(road,to)),_point(c,_lift(road,from)),_point(d,_lift(road,to)),Vector3.UP,a*0.2,b*0.2,c*0.2,d*0.2)
			continue
		var y0 := _lift(road,from)+ISLAND_RISE
		var y1 := _lift(road,to)+ISLAND_RISE
		var rim0 := road.at(from,edge+minf(0.22,g0*0.5)*side)
		var rim1 := road.at(to,edge+minf(0.22,g1*0.5)*side)
		_face(kerb,road,from,to,edge,0.0,ISLAND_RISE,-side)
		_wall(road.at(from,edge+0.08*side),road.at(to,edge+0.08*side),from,to,road)
		paving.quad(_point(a,y0),_point(b,y1),_point(rim0,y0),_point(rim1,y1),Vector3.UP,a*0.55,b*0.55,rim0*0.55,rim1*0.55)
		var green := minf(g0,g1) > 1.0
		var target := planting if green else paving
		var scale: float = 0.22 if green else 0.55
		var drop: float = 0.03 if green else 0.0
		target.quad(_point(rim0,y0-drop),_point(rim1,y1-drop),_point(c,y0-drop),_point(d,y1-drop),Vector3.UP,rim0*scale,rim1*scale,c*scale,d*scale)
		var other: RoadNetwork.Road = gaps[i][1]
		if minf(g0,g1) > 1.0 and (road.way+str(road.a) < other.way+str(other.a)):
			islands.append({"a":c,"b":d,"gap":minf(g0,g1)})
	for start: bool in [true,false]:
		var at := first if start else last
		var gap: float = gaps[at][0]
		var along := lerpf(span.x,span.y,float(at)/count)
		if gap < 0.3 or ((along < 0.02 or along > road.length-0.02) and _carries_on(road,Vector2(along,along),start)):
			continue
		_cap_at(road,along,edge,edge+gap*0.5*side,start)

func _apron(road: RoadNetwork.Road, span: Vector2, side: float) -> void:
	# Worn concrete between the footpath and the plots, thinning out into earth.
	if terrain.smoothing <= 0:
		return
	var tone := Color(0.74,0.70,0.64,0.85)
	var gone := Color(0.74,0.70,0.64,0.0)
	_strip(fade,road,span.x,span.y,(road.half+FOOTPATH)*side,(road.half+FOOTPATH+0.9)*side,-DECK+0.025,0.25,tone)
	_strip(fade,road,span.x,span.y,(road.half+FOOTPATH+0.9)*side,(road.half+FOOTPATH+2.6)*side,-DECK+0.025,0.25,tone,gone)

func _is_lane(road: RoadNetwork.Road) -> bool:
	return terrain.smoothing > 0 and road.kind in LANES and not road.bridge

func _is_poured(road: RoadNetwork.Road) -> bool:
	return _is_lane(road) and absi(road.way.hash())%5 < 2

func _lane_edge(road: RoadNetwork.Road, span: Vector2, side: float) -> void:
	# A covered drain along the edge, then a concrete strip up to the doorsteps. A few lanes are still earth.
	var code := absi(road.way.hash())/7
	if code%6 == 0 or span.y-span.x < 0.8:
		_shoulder(road,span,side,false)
		return
	const WIDE := 0.6
	var inner := road.half*side
	var outer := (road.half+WIDE)*side
	var steps := _steps(road,span.x,span.y)
	for i in steps.size()-1:
		var y0 := _lift(road,steps[i])+0.02
		var y1 := _lift(road,steps[i+1])+0.02
		var u0 := (road.phase+steps[i])*0.5
		var u1 := (road.phase+steps[i+1])*0.5
		drain.quad(_point(road.at(steps[i],inner),y0),_point(road.at(steps[i+1],inner),y1),_point(road.at(steps[i],outer),y0),_point(road.at(steps[i+1],outer),y1),Vector3.UP,
			Vector2(u0,1),Vector2(u1,1),Vector2(u0,0),Vector2(u1,0),Color("#a29d92"))
	var shade: float = 0.72+0.05*float(code%4)
	var tone := Color(shade,shade*0.97,shade*0.92)
	var gone := Color(tone,0.0)
	var reach: float = 1.0 if road.kind == "service" else 2.2
	_strip(concrete,road,span.x,span.y,outer,(road.half+WIDE+reach)*side,0.018,0.25,tone,null,-DECK+0.03)
	_strip(fade,road,span.x,span.y,(road.half+WIDE+reach)*side,(road.half+WIDE+reach+1.3)*side,-DECK+0.03,0.25,tone,gone)
	_strip(dust,road,span.x,span.y,(road.half-0.5)*side,road.half*side,0.008,0.18,Color(1,1,1,0),Color(1,1,1,0.55))

func _use_block(at: Vector2) -> void:
	var key := Vector2i(((at-origin)/BLOCK).floor())
	if not blocks.has(key):
		blocks[key] = [QuadMesh3D.new(),QuadMesh3D.new()]
	near = blocks[key][0]
	posters = blocks[key][1]

func add_walls(is_clear: Callable) -> void:
	# Illustrative yard walls with a gate wherever a lane runs past open ground, and now and then a tea stall.
	if terrain.smoothing <= 0:
		return
	const BACK := 3.0
	for road: RoadNetwork.Road in net.roads(_tile):
		if not _is_lane(road) or road.length < 7.0:
			continue
		for side: float in [-1.0,1.0]:
			var count := maxi(1,ceili(road.length/2.0))
			var run: int = -1
			for i in count+1:
				var open: bool = i < count
				for part: float in [0.0,0.5,1.0]:
					var along := road.length*minf(1.0,(float(i)+part)/count)
					open = open and not net.on_carriageway(road.at(along,(road.half+BACK)*side),1.3) and is_clear.call(road.at(along,(road.half+BACK)*side),0.9) and is_clear.call(road.at(along,(road.half+BACK+3.5)*side),2.4)
				if open and run < 0:
					run = i
				if not open and run >= 0:
					if i-run >= 3:
						_yard_wall(road,road.length*run/count,road.length*i/count,side,BACK)
					run = -1

func _yard_wall(road: RoadNetwork.Road, from: float, to: float, side: float, back: float) -> void:
	_use_block(road.at((from+to)*0.5,0.0))
	var code := absi(road.way.hash()/3+int(side)*31+roundi(road.a.x))
	const PAINTS: Array[Color] = [Color("#b9b2a2"),Color("#a9b0a2"),Color("#c2ab88"),Color("#a7aeb3"),Color("#b49a88"),Color("#c4bfb2")]
	var paint: Color = PAINTS[code%PAINTS.size()]
	var tall: float = 1.75+0.15*float(code%4)
	var lateral := (road.half+back)*side
	var facing := road.dir.orthogonal()*-side
	var length := to-from
	var gate: float = from+length*(0.3+0.1*float(code%5)) if length > 9.0 else -9.0
	var spans: Array[Vector2] = [Vector2(from,to)]
	if gate > 0.0:
		spans = [Vector2(from,gate-1.5),Vector2(gate+1.5,to)]
	for span in spans:
		if span.y-span.x < 0.5:
			continue
		var a := road.at(span.x,lateral)
		var b := road.at(span.y,lateral)
		_slab(a,b,facing,0.12,-0.4,tall,paint)
		_slab(a,b,facing,0.17,tall,tall+0.09,paint.darkened(0.12))
		_slab(a,b,facing,0.135,-0.4,0.42,paint.darkened(0.3))
		var piers := maxi(1,roundi((span.y-span.x)/3.2))
		for i in piers+1:
			var p := road.at(lerpf(span.x+0.16,span.y-0.16,float(i)/piers),lateral)
			_slab(p-road.dir*0.16,p+road.dir*0.16,facing,0.17,-0.4,tall,paint.lightened(0.05))
		for i in piers:
			var spin := absi(hash(Vector3i(code,i,roundi(span.x))))
			if spin%5 < 2:
				_poster(road.at(lerpf(span.x,span.y,(float(i)+0.5)/piers),lateral)+facing*0.14,facing,0.62,0.95+0.05*float(spin%4),[4,0,1,2,3,5,7][spin/7%7])
				if spin%3 == 0:
					_poster(road.at(lerpf(span.x,span.y,(float(i)+0.5)/piers),lateral)+facing*0.142+road.dir*0.95,facing,0.66,0.85,[0,2,1,7][spin/11%4])
		fences.append(PackedVector2Array([a-facing*0.16,b-facing*0.16,b+facing*0.16,a+facing*0.16]))
		var p3 := _point(a,-0.4)
		var q3 := _point(b,-0.4)
		var up := Vector3.UP*(tall+0.4)
		barrier.append_array([p3,q3,p3+up,p3+up,q3,q3+up])
	if gate > 0.0:
		# Sheet-steel double gate between two taller piers.
		const STEEL: Array[Color] = [Color("#2f5548"),Color("#6b2f2a"),Color("#38485c"),Color("#4a4d4e")]
		var a := road.at(gate-1.5,lateral)
		var b := road.at(gate+1.5,lateral)
		for p: Vector2 in [a,b]:
			_slab(p-road.dir*0.22,p+road.dir*0.22,facing,0.24,-0.4,tall+0.45,paint.lightened(0.04))
			_slab(p-road.dir*0.27,p+road.dir*0.27,facing,0.29,tall+0.45,tall+0.55,paint.darkened(0.15))
		var tone: Color = STEEL[code/5%STEEL.size()]
		_slab(a+road.dir*0.22,b-road.dir*0.22,facing,0.03,0.05,tall+0.1,tone)
		for i in 7:
			var p := a.lerp(b,0.14+0.12*i)
			_slab(p-road.dir*0.025,p+road.dir*0.025,facing,0.055,0.05,tall+0.1,tone.lightened(0.12) if i != 3 else tone.darkened(0.45))
		fences.append(PackedVector2Array([a-facing*0.1,b-facing*0.1,b+facing*0.1,a+facing*0.1]))
		var p3 := _point(a,-0.2)
		var q3 := _point(b,-0.2)
		barrier.append_array([p3,q3,p3+Vector3.UP*2.2,p3+Vector3.UP*2.2,q3,q3+Vector3.UP*2.2])
	if code%4 == 0 and length > 8.0:
		var at := gate+3.4 if gate > 0.0 and gate+5.0 < to else from+1.6
		_tea_stall(road.at(at,(road.half+back-0.95)*side),road.dir,facing,code)

func _slab(a: Vector2, b: Vector2, facing: Vector2, half: float, low: float, high: float, tint: Color) -> void:
	# An upright box along a-b, seen from both sides and from above.
	var length := a.distance_to(b)/3.0
	for turn: float in [1.0,-1.0]:
		var out := facing*half*turn
		near.quad(_point(a,low)+Vector3(out.x,0,out.y),_point(b,low)+Vector3(out.x,0,out.y),_point(a,high)+Vector3(out.x,0,out.y),_point(b,high)+Vector3(out.x,0,out.y),Vector3(facing.x,0,facing.y)*turn,
			Vector2(0,(high-low)/3.0),Vector2(length,(high-low)/3.0),Vector2.ZERO,Vector2(length,0),tint)
	var wide := Vector3(facing.x,0,facing.y)*half
	near.quad(_point(a,high)-wide,_point(b,high)-wide,_point(a,high)+wide,_point(b,high)+wide,Vector3.UP,Vector2.ZERO,Vector2(length,0),Vector2(0,0.1),Vector2(length,0.1),tint.lightened(0.06))
	var along := (b-a).normalized()
	for end: Vector2 in [a,b]:
		var way := along*(-1.0 if end == a else 1.0)
		near.quad(_point(end,low)-wide,_point(end,low)+wide,_point(end,high)-wide,_point(end,high)+wide,Vector3(way.x,0,way.y),Vector2(0,(high-low)/3.0),Vector2(0.1,(high-low)/3.0),Vector2.ZERO,Vector2(0.1,0),tint)

func _poster(at: Vector2, facing: Vector2, size: float, low: float, cell: int) -> void:
	# Pasted flat; read left to right by whoever stands in front of it.
	var right := Vector2(facing.y,-facing.x)*size*0.5
	var corner := Vector2(float(cell%4)*0.25,float(cell/4)*0.5)
	posters.quad(_point(at-right,low),_point(at+right,low),_point(at-right,low+size),_point(at+right,low+size),Vector3(facing.x,0,facing.y),
		corner+Vector2(0.002,0.496),corner+Vector2(0.248,0.496),corner+Vector2(0.002,0.004),corner+Vector2(0.248,0.004))

func _tea_stall(center: Vector2, along: Vector2, facing: Vector2, code: int) -> void:
	# A tong: timber box on legs, tin roof tipped to the street, shelves of packets, a bench in front.
	var timber := Color("#7a5b3c")
	var paint: Color = [Color("#3f6b74"),Color("#7d3b32"),Color("#5f7345")][code/3%3]
	var a := center-along*0.95-facing*0.25
	var b := center+along*0.95-facing*0.25
	_slab(a,b,facing,0.04,0.0,2.05,timber.darkened(0.2))
	for end: Vector2 in [a,b]:
		_slab(end,end+facing*0.8,along,0.04,0.0,1.95,paint)
	_slab(a+facing*0.72,b+facing*0.72,facing,0.10,0.15,0.88,paint.lightened(0.08))
	_slab(a+facing*0.62,b+facing*0.62,facing,0.24,0.88,0.94,timber)
	const PACKS: Array[Color] = [Color("#c9a13a"),Color("#a8392f"),Color("#e0dccf"),Color("#3b6ea0"),Color("#5b8a4a")]
	for row in 2:
		var level := 1.18+0.38*row
		_slab(a+facing*0.16,b+facing*0.16,facing,0.11,level,level+0.03,timber)
		for i in 9:
			var p := a.lerp(b,0.08+0.105*i)+facing*0.16
			_slab(p-along*0.06,p+along*0.06,facing,0.05,level+0.03,level+0.16+0.03*float((i+code+row)%4),PACKS[(i*3+row+code)%PACKS.size()])
	# Kettle on the stove, jars on the counter.
	var pot := a.lerp(b,0.24)+facing*0.62
	_slab(pot-along*0.11,pot+along*0.11,facing,0.11,0.94,1.14,Color("#8f9396"))
	for i in 3:
		var jar := a.lerp(b,0.55+0.13*i)+facing*0.66
		_slab(jar-along*0.06,jar+along*0.06,facing,0.06,0.94,1.13,[Color("#b98a4a"),Color("#d8c48c"),Color("#a5563a")][i])
	var back := a-along*0.2-facing*0.12
	var other := b+along*0.2-facing*0.12
	var out := facing*1.45
	for level: float in [0.0,-0.05]:
		near.quad(_point(back,2.10+level),_point(other,2.10+level),_point(back+out,1.98+level),_point(other+out,1.98+level),Vector3.UP if level == 0.0 else Vector3.DOWN,Vector2.ZERO,Vector2(0.8,0),Vector2(0,0.5),Vector2(0.8,0.5),Color("#8d8f8c") if level == 0.0 else Color("#5b5a55"))
	_slab(a+facing*1.32,b+facing*1.32,facing,0.13,0.38,0.43,timber.lightened(0.1))
	for end: Vector2 in [a.lerp(b,0.08),a.lerp(b,0.92)]:
		_slab(end+facing*1.24-along*0.03,end+facing*1.24+along*0.03,facing,0.05,0.0,0.38,timber)
	fences.append(PackedVector2Array([a-facing*0.05,b-facing*0.05,b+facing*0.9,a+facing*0.9]))
	for pair: Array in [[a,b],[a+facing*0.85,b+facing*0.85],[a,a+facing*0.85],[b,b+facing*0.85]]:
		var p := _point(pair[0],0.0)
		var q := _point(pair[1],0.0)
		barrier.append_array([p,q,p+Vector3.UP*2.0,p+Vector3.UP*2.0,q,q+Vector3.UP*2.0])

func add_poles(is_clear: Callable, footprints: Array[PackedVector2Array]) -> void:
	# Concrete poles down one side of every lane with a tangle of cables between them, some to the houses.
	if terrain.smoothing <= 0:
		return
	var chain: Array[RoadNetwork.Road] = []
	for road: RoadNetwork.Road in net.roads(_tile)+[null]:
		if road != null and not chain.is_empty() and road.way == chain[-1].way and chain[-1].b.distance_to(road.a) < 0.1 and _is_lane(road):
			chain.append(road)
			continue
		if not chain.is_empty():
			_string(chain,is_clear,footprints)
		chain.clear()
		if road != null and _is_lane(road) and road.kind != "service":
			chain.append(road)

func _string(chain: Array[RoadNetwork.Road], is_clear: Callable, footprints: Array[PackedVector2Array]) -> void:
	var total: float = 0.0
	for road in chain:
		total += road.length
	if total < 24.0:
		return
	var code := absi(chain[0].way.hash())
	var side: float = 1.0 if code%2 == 0 else -1.0
	var each := total/maxi(1,roundi(total/27.0))
	var next := each*0.35
	var done: float = 0.0
	var last := Vector3.INF
	for road in chain:
		while next < done+road.length:
			var spot := Vector2.INF
			for shift: float in [0.0,1.5,-1.5,3.0,-3.0]:
				var along := clampf(next-done+shift,0.0,road.length)
				var point := road.at(along,(road.half+0.85)*side)
				if not net.on_carriageway(point,0.35) and is_clear.call(point,0.25):
					spot = point
					break
			next += each
			if not spot.is_finite():
				continue
			var top := _pole(spot,road.dir,side,absi(hash(Vector2i(spot.round()))))
			if last.is_finite() and last.distance_to(top) < 48.0:
				_cables(last,top,code)
			last = top
			_house_drops(spot,top,footprints)
		done += road.length

func _pole(spot: Vector2, way: Vector2, side: float, code: int) -> Vector3:
	const TALL := 8.2
	_use_block(spot)
	var foot := _point(spot,-0.3)
	var top := foot+Vector3.UP*(TALL+0.3)
	var across := way.orthogonal()
	var grey := Color("#8f8b81")
	var ring: Array[Vector2] = [(way+across)*0.7,(way-across)*0.7,(-way-across)*0.7,(-way+across)*0.7]
	for i in 4:
		var p := ring[i]
		var q := ring[(i+1)%4]
		var out := (p+q).normalized()
		near.quad(foot+Vector3(p.x,0,p.y)*0.17,foot+Vector3(q.x,0,q.y)*0.17,top+Vector3(p.x,0,p.y)*0.10,top+Vector3(q.x,0,q.y)*0.10,Vector3(out.x,0,out.y),Vector2(0,2.8),Vector2(0.1,2.8),Vector2.ZERO,Vector2(0.1,0),grey)
	# Cross-arms with the power lines above and the cable bundle below.
	for level: float in [-0.35,-1.05]:
		_bar(top+Vector3.UP*level,across,0.75 if level > -0.5 else 0.5,Color("#5d5a55"))
	if code%4 == 0:
		# A transformer on its bracket.
		var middle := Vector2(top.x,top.z)+Vector2(-way.x,-way.y)*0.42
		for box: Array in [[0.32,-3.0,-2.1,Color("#6f7a78")],[0.4,-2.1,-2.0,Color("#59625f")]]:
			for i in 4:
				var p: Vector2 = middle+ring[i]*float(box[0])*1.35
				var q: Vector2 = middle+ring[(i+1)%4]*float(box[0])*1.35
				var out := ((p+q)*0.5-middle).normalized()
				near.quad(Vector3(p.x,top.y+box[1],p.y),Vector3(q.x,top.y+box[1],q.y),Vector3(p.x,top.y+box[2],p.y),Vector3(q.x,top.y+box[2],q.y),Vector3(out.x,0,out.y),Vector2(0,0.3),Vector2(0.2,0.3),Vector2.ZERO,Vector2(0.2,0),box[3])
	# Spare cable coiled and tied to the pole.
	for coil in 1+code%3:
		var hub := top+Vector3(across.x,0,across.y)*(-0.22*side)+Vector3.DOWN*(1.5+coil*0.42)
		var before := Vector3.INF
		for i in 9:
			var turn := TAU*i/8.0
			var here := hub+(Vector3(way.x,0,way.y)*cos(turn)*0.24+Vector3.UP*sin(turn)*0.30)
			if before.is_finite():
				_wire(before,here,0.022)
			before = here
	posts.append(Vector3(spot.x,spot.y,0.2))
	var box := 0.17
	for i in 4:
		var p := Vector3(ring[i].x,0,ring[i].y)*box+foot
		var q := Vector3(ring[(i+1)%4].x,0,ring[(i+1)%4].y)*box+foot
		barrier.append_array([p,q,p+Vector3.UP*2.4,p+Vector3.UP*2.4,q,q+Vector3.UP*2.4])
	return top

func _bar(at: Vector3, across: Vector2, half: float, tint: Color) -> void:
	var along := Vector3(across.x,0,across.y)*half
	var out := Vector3(across.y,0,-across.x)*0.05
	for face: Array in [[out,out.normalized()],[-out,-out.normalized()]]:
		near.quad(at-along+face[0],at+along+face[0],at-along+face[0]+Vector3.UP*0.09,at+along+face[0]+Vector3.UP*0.09,face[1],Vector2.ZERO,Vector2(0.4,0),Vector2(0,0.03),Vector2(0.4,0.03),tint)
	near.quad(at-along-out+Vector3.UP*0.09,at+along-out+Vector3.UP*0.09,at-along+out+Vector3.UP*0.09,at+along+out+Vector3.UP*0.09,Vector3.UP,Vector2.ZERO,Vector2(0.4,0),Vector2(0,0.03),Vector2(0.4,0.03),tint)

func _wire(a: Vector3, b: Vector3, thick: float) -> void:
	# Upright ribbon; the material shows both sides.
	var up := Vector3.UP*thick
	if absf((b-a).normalized().y) > 0.8:
		up = (b-a).cross(Vector3.FORWARD).normalized()*thick
	near.quad(a-up,b-up,a+up,b+up,Vector3.UP,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Color("#1b1c1e"))

func _cables(a: Vector3, b: Vector3, code: int) -> void:
	var across := Vector3(b.z-a.z,0,a.x-b.x).normalized()
	# Three power lines on the top arm, then telephone, dish and internet cables bundled below.
	for line: Array in [[-0.66,-0.25,0.35,0.012],[0.0,-0.25,0.42,0.012],[0.66,-0.25,0.38,0.012],[-0.25,-0.98,0.75,0.030],[0.12,-1.0,0.95,0.022],[0.36,-0.98,0.62,0.016],[-0.42,-0.99,1.15,0.018]]:
		var from: Vector3 = a+across*float(line[0])+Vector3.UP*float(line[1])
		var to: Vector3 = b+across*float(line[0])+Vector3.UP*float(line[1])
		var sag: float = float(line[2])*a.distance_to(b)/27.0*(0.85+0.1*float(code%4))
		var last := from
		for i in range(1,8):
			var t := float(i)/7.0
			var here := from.lerp(to,t)+Vector3.DOWN*sag*4.0*t*(1.0-t)
			_wire(last,here,line[3])
			last = here

func _house_drops(spot: Vector2, top: Vector3, footprints: Array[PackedVector2Array]) -> void:
	var found: Array = []
	for polygon in footprints:
		if polygon[0].distance_squared_to(spot) > 900.0:
			continue
		var best := 14.0
		var place := Vector2.INF
		for i in polygon.size():
			var on := Geometry2D.get_closest_point_to_segment(spot,polygon[i],polygon[(i+1)%polygon.size()])
			if on.distance_to(spot) < best:
				best = on.distance_to(spot)
				place = on
		if place.is_finite() and best > 0.8:
			found.append([best,place])
	found.sort_custom(func(p: Array,q: Array): return p[0] < q[0])
	for i in mini(3,found.size()):
		var wall: Vector2 = found[i][1]
		var to := _point(wall,5.6+0.35*i)
		var from := top+Vector3.DOWN*1.0
		var middle := (from+to)*0.5+Vector3.DOWN*(0.25+0.03*from.distance_to(to))
		_wire(from,middle,0.014)
		_wire(middle,to,0.014)

func _cap(target: QuadMesh3D, road: RoadNetwork.Road, span: Vector2, inner: float, outer: float, low: float, high: float) -> void:
	# Close the kerb where it stops at a side road, but not where it continues into the next segment.
	for start: bool in [true,false]:
		var along := span.x if start else span.y
		if (start and along < 0.01 and net.partner(road,road.a) != null) or (not start and along > road.length-0.01 and net.partner(road,road.b) != null):
			continue
		var p := road.at(along,inner)
		var q := road.at(along,outer)
		var base := _lift(road,along)
		var facing := road.dir*(-1.0 if start else 1.0)
		var width := absf(outer-inner)*0.5
		target.quad(_point(p,base+low),_point(q,base+low),_point(p,base+high),_point(q,base+high),Vector3(facing.x,0,facing.y),
			Vector2(0,1),Vector2(width,1),Vector2.ZERO,Vector2(width,0))

func _wall(p: Vector2, q: Vector2, along_p: float, along_q: float, road: RoadNetwork.Road) -> void:
	var a := _point(p,_lift(road,along_p)-0.4)
	var b := _point(q,_lift(road,along_q)-0.4)
	var up := Vector3.UP*(ISLAND_WALL+0.4)
	barrier.append_array([a,b,a+up,a+up,b,b+up])

func _open(road: RoadNetwork.Road, along: float, lateral: float, narrow: bool) -> bool:
	var kerb_line := (road.half+0.08)*signf(lateral)
	return net.island_open(road.at(along,lateral),road,narrow) or (not narrow and net.island_open(road.at(along,kerb_line),road,false))

func _island(road: RoadNetwork.Road) -> bool:
	var right := -float(road.flow)
	var count := maxi(1,ceili(road.length/5.0))
	var found: bool = false
	for i in count:
		var from := road.length*float(i)/count
		var to := road.length*float(i+1)/count
		# Nudged inward: opposing segments rarely share node positions.
		var gap0 := net.twin_gap(road,minf(from+0.1,to))
		var gap1 := net.twin_gap(road,maxf(to-0.1,from))
		if gap0 == INF and gap1 == INF:
			continue
		var gap := minf(gap0,gap1)
		if gap > RoadNetwork.MAX_ISLAND:
			continue
		found = true
		if not is_finite(gap0) or not is_finite(gap1) or absf(gap0-gap1) > 4.0:
			gap0 = gap
			gap1 = gap
		_island_piece(road,from,to,gap0,gap1,right)
	return found

func _island_piece(road: RoadNetwork.Road, from: float, to: float, gap0: float, gap1: float, right: float) -> void:
	var gap := (gap0+gap1)*0.5
	var narrow := gap < 0.5
	# Carriageways merging into one leave no room for a divider.
	if minf(gap0,gap1) < -road.half*0.5:
		return
	# When the mapped carriageways touch or overlap, only one side builds a slim divider on the shared line.
	if narrow and road.flow*road.dir.x+road.flow*road.dir.y*0.013 < 0.0:
		return
	var probe := road.half+clampf(gap*0.5,0.0,1.2)
	var pieces := maxi(1,ceili((to-from)/2.5))
	var run := -1.0
	for i in pieces+1:
		var open := i == pieces
		for part: float in [0.05,0.5,0.95]:
			var along := lerpf(from,to,(float(i)+part)/pieces)
			open = open or _open(road,along,probe*right,narrow)
			# Median walls and rounded noses can cross a low ramp farther
			# into the reserve than the near-edge probe. Test the actual
			# half-island from its kerb to the shared centre.
			if not open and not narrow:
				for fraction: float in [0.25,0.5,0.75,1.0]:
					open = open or net.low_ramp_crosses(road.at(along,(road.half+gap*0.5*fraction)*right),road) or net.island_open(road.at(along,(road.half+gap*0.5*fraction)*right),road,false)
		if not open and run < 0.0:
			run = lerpf(from,to,float(i)/pieces)
		if open and run >= 0.0:
			var end := lerpf(from,to,float(i)/pieces)
			var g0 := remap(run,from,to,gap0,gap1)
			var g1 := remap(end,from,to,gap0,gap1)
			if narrow:
				_divider(road,run,end,(road.half+(g0+g1)*0.25)*right,right)
			else:
				_island_run(road,run,end,g0,g1,right)
			run = -1.0

func _divider(road: RoadNetwork.Road, from: float, to: float, center: float, right: float) -> void:
	const HALF := 0.2
	const TALL := 0.62
	for side in [-1.0,1.0]:
		_face(kerb,road,from,to,center+HALF*side,0.0,TALL,side)
		_wall(road.at(from,center+HALF*side),road.at(to,center+HALF*side),from,to,road)
	_strip(paving,road,from,to,center-HALF,center+HALF,TALL,0.55)
	_cap(kerb,road,Vector2(from,to),center-HALF,center+HALF,0.0,TALL)

func _island_run(road: RoadNetwork.Road, from: float, to: float, gap0: float, gap1: float, right: float) -> void:
	var edge := road.half*right
	var middle0 := (road.half+gap0*0.5+0.03)*right
	var middle1 := (road.half+gap1*0.5+0.03)*right
	var coping := minf(0.22,minf(gap0,gap1)*0.5)
	var planted := minf(gap0,gap1) > 1.3
	# Round the nose wherever the island stops at an opening: the body ends early and an arc closes it.
	var ends: Array[bool] = [_stops(road,from,true,gap0,gap1,right),_stops(road,to,false,gap0,gap1,right)]
	var whole := Vector2(from,to)
	var slope := (gap1-gap0)/maxf(0.01,to-from)
	for i in 2:
		if not ends[i]:
			continue
		var wide := (gap0 if i == 0 else gap1)*0.5
		var nose := minf(minf(1.8,wide*1.4),(whole.y-whole.x)*0.45)
		if wide < 0.3 or nose < 0.25:
			_cap_at(road,whole.x if i == 0 else whole.y,edge,edge+(wide+0.03)*right,i == 0)
			continue
		if i == 0:
			from += nose
		else:
			to -= nose
		_nose(road,from if i == 0 else to,nose*(-1.0 if i == 0 else 1.0),edge,edge+(wide+0.03)*right,planted)
	gap0 += slope*(from-whole.x)
	gap1 += slope*(to-whole.y)
	middle0 = (road.half+gap0*0.5+0.03)*right
	middle1 = (road.half+gap1*0.5+0.03)*right
	_face(kerb,road,from,to,edge,0.0,ISLAND_RISE,-right)
	_wall(road.at(from,edge+0.08*right),road.at(to,edge+0.08*right),from,to,road)
	_strip(paving,road,from,to,edge,edge+coping*right,ISLAND_RISE,0.55)
	var a := road.at(from,edge+coping*right)
	var b := road.at(to,edge+coping*right)
	var c := road.at(from,middle0)
	var d := road.at(to,middle1)
	var y0 := _lift(road,from)+ISLAND_RISE-(0.03 if planted else 0.0)
	var y1 := _lift(road,to)+ISLAND_RISE-(0.03 if planted else 0.0)
	# A protected median under an elevated deck becomes a dusty maintenance
	# verge, not a uniformly manicured lawn. Reuse existing texture batches.
	var parts := maxi(1,ceili((to-from)/5.0))
	for index in parts:
		var t0 := float(index)/parts
		var t1 := float(index+1)/parts
		var p0 := a.lerp(b,t0)
		var p1 := a.lerp(b,t1)
		var q0 := c.lerp(d,t0)
		var q1 := c.lerp(d,t1)
		var h0 := lerpf(y0,y1,t0)
		var h1 := lerpf(y0,y1,t1)
		var shaded := planted and net.under_flyover((q0+q1)*0.5)
		var target := dust if shaded else (planting if planted else paving)
		var scale := 0.35 if shaded else (0.22 if planted else 0.55)
		var rim0 := q0
		var rim1 := q1
		if shaded and minf(p0.distance_to(q0),p1.distance_to(q1)) > 0.60:
			# Narrow concrete strip along centre of the median with dusty margins.
			rim0 = q0.move_toward(p0,minf(0.56,p0.distance_to(q0)*0.40))
			rim1 = q1.move_toward(p1,minf(0.56,p1.distance_to(q1)*0.40))
			var tint := Color(0.76,0.75,0.70).lerp(Color(0.96,0.94,0.86),float(posmod(hash(Vector2i(((q0+q1)*0.5).round())),7))/6.0)
			paving.quad(_point(rim0,h0+0.006),_point(rim1,h1+0.006),_point(q0,h0+0.006),_point(q1,h1+0.006),Vector3.UP,rim0*0.55,rim1*0.55,q0*0.55,q1*0.55,tint)
		var wear := float(posmod(hash(Vector2i(((p0+p1)*0.5).round())),13))/12.0
		var edge_tint := Color(0.58,0.53,0.45).lerp(Color(0.78,0.73,0.60),wear) if shaded else Color.WHITE
		var inner_tint := Color(0.75,0.72,0.62).lerp(Color(0.93,0.88,0.78),wear) if shaded else Color.WHITE
		target.quad(_point(p0,h0),_point(p1,h1),_point(rim0,h0),_point(rim1,h1),Vector3.UP,p0*scale,p1*scale,rim0*scale,rim1*scale,edge_tint,inner_tint)
		if shaded and p0.distance_to(p1) >= 1.2 and p0.distance_to(rim0) >= 0.48:
			# One flush drain/inspection cover every few metres, constrained to
			# the raised median and using the existing drain texture batch.
			var segment_code := posmod(hash(Vector2i(((p0+p1)*0.5).round())),5)
			var reach := 0.45 if segment_code < 2 else 0.25
			var start := p0.lerp(p1,0.42)
			var end := start.move_toward(p1,0.55)
			var inward := (rim0-p0).normalized()
			var v0 := start+inward*0.12
			var v1 := end+inward*0.12
			var v2 := v0+inward*minf(reach,p0.distance_to(rim0)-0.14)
			var v3 := v1+inward*minf(reach,p0.distance_to(rim0)-0.14)
			var height0 := lerpf(h0,h1,0.42)+0.014
			var height1 := height0+(h1-h0)*v0.distance_to(v1)/p0.distance_to(p1)
			var slab := drain if segment_code < 2 else paving
			slab.quad(_point(v0,height0),_point(v1,height1),_point(v2,height0),_point(v3,height1),Vector3.UP,Vector2.ZERO,Vector2(1,0),Vector2(0,1),Vector2.ONE,Color(0.54,0.52,0.48))
			# A sparse worn concrete patch beside covers, not a collision obstacle.
			if segment_code == 1:
				var patch_w := minf(0.9,p0.distance_to(rim0)*0.56)
				var k0 := p0.lerp(p1,0.72)+inward*0.10
				var k1 := k0.move_toward(p1+inward*0.10,0.65)
				var k2 := k0+inward*patch_w
				var k3 := k1+inward*patch_w*0.78
				var ph := lerpf(h0,h1,0.72)+0.009
				var ph1 := ph+(h1-h0)*k0.distance_to(k1)/p0.distance_to(p1)
				paving.quad(_point(k0,ph),_point(k1,ph1),_point(k2,ph),_point(k3,ph1),Vector3.UP,k0*0.65,k1*0.65,k2*0.65,k3*0.65,Color(0.64,0.61,0.55))

	if road.flow > 0 or gap0 > 0.5:
		var p := road.at(from,middle0)
		var q := road.at(to,middle1)
		if p.x+p.y*0.37 <= q.x+q.y*0.37:  # each pair of half-islands reports its line once
			islands.append({"a":p,"b":q,"gap":minf(gap0,gap1)})

func _stops(road: RoadNetwork.Road, along: float, start: bool, gap0: float, gap1: float, right: float) -> bool:
	var beyond := along+(-0.6 if start else 0.6)
	if beyond >= 0.0 and beyond <= road.length:
		return _open(road,beyond,(road.half+minf(0.4,minf(gap0,gap1)*0.5))*right,false) or net.twin_gap(road,beyond) >= RoadNetwork.MAX_ISLAND
	var next := net.partner(road,road.a if start else road.b)
	return next == null or next.flow == 0

func _nose(road: RoadNetwork.Road, along: float, reach: float, edge: float, middle: float, planted: bool) -> void:
	# Quarter of an ellipse from the kerb line round to the centre line of the island.
	var pieces: int = 5 if terrain.smoothing > 0 else 2
	var y := _lift(road,along)
	var hub := road.at(along,middle)
	var shaded := planted and net.under_flyover(hub)
	var target := dust if shaded else (planting if planted else paving)
	var scale: float = 0.35 if shaded else (0.22 if planted else 0.55)
	var last := road.at(along,edge)
	var last_rim := road.at(along,move_toward(edge,middle,0.22))
	var run: float = 0.0
	for i in range(1,pieces+1):
		var turn := PI*0.5*i/pieces
		var here := road.at(clampf(along+reach*sin(turn),0.0,road.length),lerpf(middle,edge,cos(turn)))
		var inward := here.move_toward(hub,0.22)
		var out := ((last+here)*0.5-hub).normalized()
		var length := last.distance_to(here)
		kerb.quad(_point(last,y),_point(here,y),_point(last,y+ISLAND_RISE),_point(here,y+ISLAND_RISE),Vector3(out.x,0,out.y),Vector2(run*0.5,1),Vector2((run+length)*0.5,1),Vector2(run*0.5,0),Vector2((run+length)*0.5,0))
		paving.quad(_point(last,y+ISLAND_RISE),_point(here,y+ISLAND_RISE),_point(last_rim,y+ISLAND_RISE),_point(inward,y+ISLAND_RISE),Vector3.UP,last*0.55,here*0.55,last_rim*0.55,inward*0.55)
		var level := y+ISLAND_RISE-(0.03 if planted else 0.0)
		target.quad(_point(last_rim,level),_point(inward,level),_point(hub,level),_point(hub,level),Vector3.UP,last_rim*scale,inward*scale,hub*scale,hub*scale)
		_wall(last,here,along,along,road)
		last = here
		last_rim = inward
		run += length

func _cap_at(road: RoadNetwork.Road, along: float, inner: float, outer: float, start: bool) -> void:
	var p := road.at(along,inner)
	var q := road.at(along,outer)
	var base := _lift(road,along)
	var facing := road.dir*(-1.0 if start else 1.0)
	var width := absf(outer-inner)*0.5
	kerb.quad(_point(p,base),_point(q,base),_point(p,base+ISLAND_RISE),_point(q,base+ISLAND_RISE),Vector3(facing.x,0,facing.y),
		Vector2(0,1),Vector2(width,1),Vector2.ZERO,Vector2(width,0))
	_wall(p,q,along,along,road)

func _paint(road: RoadNetwork.Road, from: float, to: float, lateral: float, width: float) -> void:
	_strip(paint,road,from,to,lateral-width*0.5,lateral+width*0.5,PAINT,0.4)

func _dashes(road: RoadNetwork.Road, span: Vector2, lateral: float) -> void:
	# Phase follows the mapped way so dashes stay regular across short OSM segments.
	const CYCLE := 7.5
	const DASH := 3.0
	var start := floorf((road.phase+span.x)/CYCLE)*CYCLE-road.phase
	while start < span.y:
		var from := maxf(start,span.x)
		var to := minf(start+DASH,span.y)
		if to-from > 0.15:
			_paint(road,from,to,lateral,0.13)
		start += CYCLE

func _lines(road: RoadNetwork.Road) -> void:
	if road.half < 2.9:
		return
	var spans := net.free_spans(road,0.0,1.0,true,true)
	var lane := RoadNetwork.travel_lane_width(road.half*2.0,road.flow != 0,road.bridge,road.lanes)
	var usable := lane*road.lanes*0.5
	for full in spans:
		var span := full
		for start: bool in [true,false]:
			var end := span.x if start else span.y
			var touches_junction := end > 0.05 if start else end < road.length-0.05
			if not road.bridge and touches_junction and span.y-span.x > 12.0 and (_signalled(road.at(end,0.0)) or (road.flow == 0 and road.kind in ["primary","secondary","tertiary"])):
				var approaching := road.flow == 0 or (road.flow > 0) != start
				_crossing(road,end,1.0 if start else -1.0,approaching)
				if start:
					span.x += 6.2
				else:
					span.y -= 6.2
		for i in range(1,road.lanes):
			var lateral := -usable+lane*i
			if road.flow == 0 and i*2 == road.lanes and road.lanes >= 4:
				_paint(road,span.x,span.y,-0.14,0.12)
				_paint(road,span.x,span.y,0.14,0.12)
			else:
				_dashes(road,span,lateral)
	for side in [-1.0,1.0]:
		for span in net.free_spans(road,(usable-0.06)*side,0.2,false,true):
			_paint(road,span.x,span.y,(usable-0.06)*side,0.11)

func _signalled(point: Vector2) -> bool:
	for signal_point in signals:
		if signal_point.distance_to(point) < 32.0:
			return true
	return false

func _mapped_zebras(road: RoadNetwork.Road) -> void:
	if road.bridge or road.flow != 0 or road.half < 2.5 or road.length < 8.0:
		return
	for location: Vector2 in mapped_crossings:
		var along := (location-road.a).dot(road.dir)
		if along < 4.0 or along > road.length-4.0 or road.at(along,0.0).distance_to(location) > road.half:
			continue
		var at := road.at(along,0.0)
		if crossings.any(func(c: Dictionary): return ((Vector2(c.a)+Vector2(c.b))*0.5).distance_to(at) < 9.0):
			continue
		if net.blocked(at,road,0.5) or driveway_at(at):
			continue
		_crossing(road,along-2.3,1.0,true)

func _crossing(road: RoadNetwork.Road, end: float, inward: float, approaching: bool) -> void:
	var bars := floori((road.half*2.0-0.6)/1.0)
	for i in bars:
		var lateral := -bars*0.5+0.5+float(i)
		var p := end+inward*0.8
		var q := end+inward*3.8
		_paint(road,minf(p,q),maxf(p,q),lateral,0.5)
	var middle := end+inward*2.3
	crossings.append({"a":road.at(middle,-road.half-0.8),"b":road.at(middle,road.half+0.8),"rise":0.0,"crossing":true,"road":road})
	if approaching:
		var stop := end+inward*5.0
		var inner := -road.half+0.4
		var outer := road.half-0.4
		if road.flow == 0:
			# Left-hand traffic: the approaching half is on the driver's left.
			inner = 0.1 if inward < 0.0 else inner
			outer = outer if inward < 0.0 else -0.1
		_strip(paint,road,minf(stop,stop+inward*0.35),maxf(stop,stop+inward*0.35),inner,outer,PAINT,0.4)

