class_name StreetMesher
extends RefCounted

# Builds one tile of carriageways, footpaths, central islands and paint from mapped segments.
const DECK: float = 0.16
const FOOTPATH: float = 1.5
const FOOTPATH_RISE: float = 0.15
const ISLAND_RISE: float = 0.26
const ISLAND_WALL: float = 1.0
const PAINT: float = 0.018

var net: RoadNetwork
var terrain: TerrainGrid
var origin: Vector2
var signals: Array[Vector2] = []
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
# Speed breakers: centre, direction of travel, half road width.
var bumps: Array[Dictionary] = []
# Overflowing collection points: position and heading.
var dumps: Array[Dictionary] = []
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
	for road: RoadNetwork.Road in net.roads(tile):
		_carriageway(road)
		if road.bridge:
			_deck(road)
			if road.major:
				_lines(road)
			continue
		_speed_breaker(road)
		_litter(road)
		var island_side := 0
		if road.major and road.flow != 0:
			island_side = -road.flow if _island(road) else 0
		for side in [-1,1]:
			var spans := net.free_spans(road,(road.half+0.35)*side,0.0)
			for span in spans:
				_shoulder(road,span,float(side),road.major)
				if road.major and side != island_side:
					_footpath(road,span,float(side))
		if road.major:
			_lines(road)

func walkways(is_clear: Callable) -> Array[Dictionary]:
	# Continuous strips people can walk: footpaths on main roads, road edges in lanes and alleys.
	var result: Array[Dictionary] = crossings.duplicate()
	for road: RoadNetwork.Road in net.roads(_tile):
		if road.bridge or road.length < 2.0 or road.kind in ["motorway","motorway_link","trunk_link"]:
			continue
		var island := net.twin_gap(road,road.length*0.5) < RoadNetwork.MAX_ISLAND
		for side in [-1,1]:
			if island and side == -road.flow:
				continue
			var lateral: float = (road.half+(0.8 if road.major else 0.45))*float(side)
			for span in net.free_spans(road,lateral,0.3):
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
							result.append({"a":road.at(run,lateral),"b":road.at(stop,lateral),"rise":FOOTPATH_RISE if road.major else -0.13,"crossing":false,"road":road})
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
	return DECK+lerpf(road.lift.x,road.lift.y,clampf(along/road.length,0.0,1.0))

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
	_strip(asphalt,road,0.0,road.length,-road.half,road.half,0.0,0.2)
	# Rounded ends fill the wedge where roads meet at an angle or change width.
	for start: bool in [true,false]:
		var node := road.a if start else road.b
		if net.at_node(node).size() < 2:
			continue
		var next := net.partner(road,node)
		if next != null and absf(next.half-road.half) < 0.3:
			continue
		var hidden: bool = false
		for other: RoadNetwork.Road in net.at_node(node):
			if other != road and other.half >= road.half and Geometry2D.get_closest_point_to_segment(node,other.a,other.b).distance_to(node)+road.half <= other.half:
				hidden = true
		if hidden:
			continue
		var height := _lift(road,0.0 if start else road.length)-0.004
		var rim := PackedVector3Array()
		for i in 12:
			rim.append(_point(node+Vector2.from_angle(TAU*i/12.0)*road.half*1.03,height))
		asphalt.fan(_point(node,height),rim,0.2,origin)

func _deck(road: RoadNetwork.Road) -> void:
	# Parapets, fascia, soffit and, on low ramps, solid flanks down to the ground.
	const PARAPET := 0.95
	const DEPTH := 0.75
	for side: float in [-1.0,1.0]:
		var lateral: float = road.half*side
		for span in net.spans_where(road,(road.half+0.1)*side,func(point: Vector2): return net.deck_shared(point,road)):
			var steps := _steps(road,span.x,span.y)
			for i in steps.size()-1:
				var p := road.at(steps[i],lateral)
				var q := road.at(steps[i+1],lateral)
				var y0 := _lift(road,steps[i])
				var y1 := _lift(road,steps[i+1])
				var out := road.dir.orthogonal()*side
				var solid: bool = y0 < 3.4 and y1 < 3.4 and not net.road_below((p+q)*0.5,(y0+y1)*0.5-DECK,0.4)
				var low0: float = -0.2 if solid else y0-DEPTH
				var low1: float = -0.2 if solid else y1-DEPTH
				var length := p.distance_to(q)
				for face: Array in [[0.0,out],[-0.18,-out]]:
					var shift: Vector2 = out*float(face[0])
					var bottom0: float = low0 if face[0] == 0.0 else y0
					var bottom1: float = low1 if face[0] == 0.0 else y1
					deck.quad(_point(p+shift,bottom0),_point(q+shift,bottom1),_point(p+shift,y0+PARAPET),_point(q+shift,y1+PARAPET),
						Vector3(face[1].x,0,face[1].y),Vector2(0,(y0+PARAPET-bottom0)/3.0),Vector2(length/3.0,(y1+PARAPET-bottom1)/3.0),Vector2.ZERO,Vector2(length/3.0,0),Color("#aeaca4"))
				deck.quad(_point(p,y0+PARAPET),_point(q,y1+PARAPET),_point(p-out*0.18,y0+PARAPET),_point(q-out*0.18,y1+PARAPET),Vector3.UP,Vector2.ZERO,Vector2(length/3.0,0),Vector2(0,0.1),Vector2(length/3.0,0.1),Color("#bdbbb2"))
				var a := _point(p-out*0.18,low0)
				var b := _point(q-out*0.18,low1)
				var c := _point(p-out*0.18,y0+PARAPET+0.4)
				var d := _point(q-out*0.18,y1+PARAPET+0.4)
				barrier.append_array([a,b,c,c,b,d])
	if minf(road.lift.x,road.lift.y) > 2.2:
		_strip(deck,road,0.0,road.length,-road.half,road.half,-DEPTH,0.3,Color("#8e8c86"),null,INF,true)

func pier(road: RoadNetwork.Road, foot: Vector2, under: Vector2, level: float) -> void:
	var side := road.dir.orthogonal()
	var ground := terrain.height_at(foot)
	var top := ground+DECK+level-0.75
	var reach := foot.distance_to(under)
	for box: Array in [[foot,Vector2(0.65,0.65),ground-0.3,top-0.9],[(foot+under)*0.5,Vector2(0.75,road.half*0.75+reach*0.5),top-0.9,top]]:
		var center: Vector2 = box[0]
		var half: Vector2 = box[1]
		var corners: Array[Vector2] = [center-road.dir*half.x-side*half.y,center+road.dir*half.x-side*half.y,center+road.dir*half.x+side*half.y,center-road.dir*half.x+side*half.y]
		for i in 4:
			var p := corners[i]
			var q := corners[(i+1)%4]
			var n := ((p+q)*0.5-center).normalized()
			var a := Vector3(p.x-origin.x,box[2],p.y-origin.y)
			var b := Vector3(q.x-origin.x,box[2],q.y-origin.y)
			var up := Vector3.UP*(float(box[3])-float(box[2]))
			deck.quad(a,b,a+up,b+up,Vector3(n.x,0,n.y),Vector2(0,up.y/3.0),Vector2(p.distance_to(q)/3.0,up.y/3.0),Vector2.ZERO,Vector2(p.distance_to(q)/3.0,0),Color("#a09e97"))
			if half.x < 0.7:
				barrier.append_array([a,b,a+up,a+up,b,b+up])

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
	_strip(paving,road,span.x,span.y,inner,outer,FOOTPATH_RISE,0.55)
	_face(paving,road,span.x,span.y,inner,0.0,FOOTPATH_RISE,-side)
	_face(paving,road,span.x,span.y,outer,-DECK-0.1,FOOTPATH_RISE,side)
	_cap(paving,road,span,inner,outer,0.0,FOOTPATH_RISE)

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
		if absf(gap0-gap1) > 4.0:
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
			open = open or _open(road,lerpf(from,to,(float(i)+part)/pieces),probe*right,narrow)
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
	_face(kerb,road,from,to,edge,0.0,ISLAND_RISE,-right)
	_wall(road.at(from,edge+0.08*right),road.at(to,edge+0.08*right),from,to,road)
	var middle0 := (road.half+gap0*0.5+0.03)*right
	var middle1 := (road.half+gap1*0.5+0.03)*right
	var coping := minf(0.22,minf(gap0,gap1)*0.5)
	var planted := minf(gap0,gap1) > 1.3
	_strip(paving,road,from,to,edge,edge+coping*right,ISLAND_RISE,0.55)
	var a := road.at(from,edge+coping*right)
	var b := road.at(to,edge+coping*right)
	var c := road.at(from,middle0)
	var d := road.at(to,middle1)
	var y0 := _lift(road,from)+ISLAND_RISE-(0.03 if planted else 0.0)
	var y1 := _lift(road,to)+ISLAND_RISE-(0.03 if planted else 0.0)
	var target := planting if planted else paving
	var scale := 0.22 if planted else 0.55
	target.quad(_point(a,y0),_point(b,y1),_point(c,y0),_point(d,y1),Vector3.UP,a*scale,b*scale,c*scale,d*scale)
	# Kerbed nose wherever the island stops at an opening.
	for start: bool in [true,false]:
		var along := from if start else to
		var beyond := along+(-0.6 if start else 0.6)
		var inside := beyond >= 0.0 and beyond <= road.length
		var next := net.partner(road,road.a if start else road.b)
		if inside and not _open(road,beyond,(road.half+minf(0.4,minf(gap0,gap1)*0.5))*right,false) and net.twin_gap(road,beyond) < RoadNetwork.MAX_ISLAND:
			continue
		if not inside and next != null and next.flow != 0:
			continue
		var outer := middle0 if start else middle1
		_cap_at(road,along,edge,outer,start)
	if road.flow > 0 or gap0 > 0.5:
		var p := road.at(from,middle0)
		var q := road.at(to,middle1)
		if p.x+p.y*0.37 <= q.x+q.y*0.37:  # each pair of half-islands reports its line once
			islands.append({"a":p,"b":q,"gap":minf(gap0,gap1)})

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
	var lane := road.half*2.0/road.lanes
	for full in spans:
		var span := full
		for start: bool in [true,false]:
			var end := span.x if start else span.y
			var touches_junction := end > 0.05 if start else end < road.length-0.05
			if touches_junction and span.y-span.x > 9.0 and _signalled(road.at(end,0.0)):
				var approaching := road.flow == 0 or (road.flow > 0) != start
				_crossing(road,end,1.0 if start else -1.0,approaching)
				if start:
					span.x += 6.2
				else:
					span.y -= 6.2
		for i in range(1,road.lanes):
			var lateral := -road.half+lane*i
			if road.flow == 0 and i*2 == road.lanes and road.lanes >= 4:
				_paint(road,span.x,span.y,-0.14,0.12)
				_paint(road,span.x,span.y,0.14,0.12)
			else:
				_dashes(road,span,lateral)
	for side in [-1.0,1.0]:
		for span in net.free_spans(road,(road.half-0.32)*side,0.2,false,true):
			_paint(road,span.x,span.y,(road.half-0.32)*side,0.11)

func _signalled(point: Vector2) -> bool:
	for signal_point in signals:
		if signal_point.distance_to(point) < 32.0:
			return true
	return false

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
