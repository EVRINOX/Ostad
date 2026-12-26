class_name LanePath
extends RefCounted

# The line a vehicle's rear axle follows: lane positions over a run of road segments, with every
# real corner rounded to a radius the vehicle can steer.
const DRIFT: float = 0.15  # metres sideways per metre driven when lanes shift
const CORNER: float = 0.3
var points := PackedVector2Array()
var along := PackedFloat32Array()
# Where each leg of the route ends along the line.
var marks := PackedFloat32Array()
var length: float = 0.0
var _hint: int = 0

static func heading(leg: Dictionary) -> Vector2:
	var edge: Dictionary = leg["edge"]
	return (Vector2(edge["b"])-Vector2(edge["a"])).normalized()

# Legs: {"edge", "side" on entry, "goal" side, "hold" metres driven before drifting to it}.
# width and nose: body width, and from the rear axle to the front bumper. With them the line swings wide
# enough before and after a corner to keep the whole body off the kerbs.
static func build(legs: Array, trim: float, width: float = 0.0, nose: float = 0.0) -> LanePath:
	var path := LanePath.new()
	var raw := PackedVector2Array()
	var ends := PackedVector2Array()
	var first := heading(legs[0])
	raw.append(Vector2(legs[0]["edge"]["a"])+first.orthogonal()*float(legs[0]["side"]))
	for i in legs.size():
		var leg: Dictionary = legs[i]
		var edge: Dictionary = leg["edge"]
		var way := heading(leg)
		var normal := way.orthogonal()
		var side: float = leg["side"]
		var goal: float = leg["goal"]
		var hold: float = float(leg.get("hold",0.0))
		var room := maxf(0.0,float(edge["length"])-hold)
		var drift: float = leg.get("drift",DRIFT)
		var need := absf(goal-side)/drift
		if hold > 0.5 and need > 0.5:
			_push(raw,Vector2(edge["a"])+way*hold+normal*side,way)
		var out := move_toward(side,goal,room*drift)
		if need > 0.5 and need < room-1.0:
			_push(raw,Vector2(edge["a"])+way*(hold+need)+normal*goal,way)
		var corner: Vector2 = Vector2(edge["b"])+normal*out
		if i+1 < legs.size():
			var next: Dictionary = legs[i+1]
			var onward := heading(next)
			var bend := way.angle_to(onward)
			if absf(bend) < CORNER:
				next["side"] = out
				corner = Vector2(edge["b"])+(normal+onward.orthogonal()).normalized()*out/cos(bend*0.5)
			else:
				next["side"] = next["goal"]
				if width > 0.0 and absf(bend) < 2.4:
					var room_in := float(edge["width"])*0.5-out
					var room_out := float(next["edge"]["width"])*0.5-float(next["goal"])
					var cut := trim*clampf(absf(bend)/(PI*0.5),0.4,1.25)
					if bend < 0.0:
						# Left, round the near kerb: the inside of the body must clear the corner.
						var half := (PI-absf(bend))*0.5
						var lack := 2.0*sin(half)*(width*0.5+0.4+0.5*cut*cos(half))-room_in-room_out
						if lack > 0.0:
							var early := clampf(out-_innermost(edge,width,0.05),0.0,lack*0.5)
							var late := clampf(float(next["goal"])-_innermost(next["edge"],width,-1.0),0.0,lack-early)
							next["side"] = float(next["goal"])-late
							if early > 0.1:
								var swing := minf(12.0,float(edge["length"])*0.6)
								if float(edge["length"])-swing > hold+need:
									_push(raw,Vector2(edge["b"])-way*swing+normal*out,way)
								out -= early
								corner = Vector2(edge["b"])+normal*out
					else:
						# Right, across the junction: the nose sweeps out towards the far kerb.
						var sweep := sqrt(cut*cut+nose*nose)-cut
						var lack := sweep+0.3+width*0.5-room_out
						next["side"] = float(next["goal"])-clampf(lack,0.0,maxf(0.0,float(next["goal"])-_innermost(next["edge"],width,-0.4)))
				var start: Vector2 = Vector2(next["edge"]["a"])+onward.orthogonal()*float(next["side"])
				if absf(bend) < 2.7:
					var meet: Variant = Geometry2D.line_intersects_line(corner,way,start,onward)
					if meet != null and (meet as Vector2).distance_to(edge["b"]) < 16.0:
						corner = meet
				else:
					_push(raw,corner,way)
					corner = start
		_push(raw,corner,way)
		ends.append(corner)
	path._round(raw,trim)
	var from: int = 0
	for corner in ends:
		var best := INF
		var found := from
		for k in range(from,path.points.size()):
			var gap := path.points[k].distance_squared_to(corner)
			if gap < best:
				best = gap
				found = k
			elif path.along[k]-path.along[found] > 25.0:
				break
		from = found
		path.marks.append(path.along[found])
	return path

static func _innermost(edge: Dictionary, width: float, spare: float) -> float:
	# How far from the kerb a vehicle may move over: to the other kerb on a one-way street, else about the centre line.
	return -float(edge["width"])*0.5+width*0.5+0.3 if edge["one_way"] else width*0.5+spare

static func _push(raw: PackedVector2Array, point: Vector2, way: Vector2) -> void:
	# Offsetting the inside of a tight curve folds the line back on itself; skip those folds.
	if (point-raw[-1]).dot(way) > 0.25 or point.distance_to(raw[-1]) > 3.0:
		raw.append(point)

func _round(raw: PackedVector2Array, trim: float) -> void:
	var stations := PackedFloat32Array([0.0])
	for i in range(1,raw.size()):
		stations.append(stations[-1]+raw[i].distance_to(raw[i-1]))
	var corners: Array[int] = []
	for i in range(1,raw.size()-1):
		if absf((raw[i]-raw[i-1]).angle_to(raw[i+1]-raw[i])) > CORNER:
			corners.append(i)
	points.append(raw[0])
	var done: float = 0.0
	var index: int = 1
	for c in corners.size():
		var i := corners[c]
		var bend := absf((raw[i]-raw[i-1]).angle_to(raw[i+1]-raw[i]))
		var before := stations[i]-(stations[corners[c-1]] if c > 0 else 0.0)
		var after := (stations[corners[c+1]] if c+1 < corners.size() else stations[-1])-stations[i]
		var cut := trim*clampf(bend/(PI*0.5),0.4,1.25)
		var back := minf(cut,before*(0.49 if c > 0 else 0.95))
		var fore := minf(cut,after*(0.49 if c+1 < corners.size() else 0.95))
		while index < raw.size() and stations[index] < stations[i]-back:
			if stations[index] > done:
				points.append(raw[index])
			index += 1
		var enter := _on(raw,stations,stations[i]-back)
		var leave := _on(raw,stations,stations[i]+fore)
		for k in 8:
			var t := float(k)/7.0
			points.append(enter.lerp(raw[i],t).lerp(raw[i].lerp(leave,t),t))
		done = stations[i]+fore
		while index < raw.size() and stations[index] <= done:
			index += 1
	while index < raw.size():
		points.append(raw[index])
		index += 1
	along.append(0.0)
	for i in range(1,points.size()):
		along.append(along[-1]+points[i].distance_to(points[i-1]))
	length = along[-1]

static func _on(raw: PackedVector2Array, stations: PackedFloat32Array, s: float) -> Vector2:
	for i in range(1,raw.size()):
		if stations[i] >= s:
			return raw[i-1].lerp(raw[i],clampf((s-stations[i-1])/maxf(0.001,stations[i]-stations[i-1]),0.0,1.0))
	return raw[-1]

func at(s: float) -> Vector2:
	var last := points.size()-1
	if last < 1:
		return points[0]
	var i := clampi(_hint,1,last)
	while i < last and along[i] < s:
		i += 1
	while i > 1 and along[i-1] > s:
		i -= 1
	_hint = i
	return points[i-1].lerp(points[i],clampf((s-along[i-1])/maxf(0.001,along[i]-along[i-1]),0.0,1.0))

func progress(point: Vector2, near: float, reach: float = 6.0) -> float:
	# Nearest place on the line, searched only close to where the vehicle was.
	var best := INF
	var found := near
	for i in range(1,points.size()):
		if along[i] < near-reach:
			continue
		if along[i-1] > near+reach:
			break
		var spot := Geometry2D.get_closest_point_to_segment(point,points[i-1],points[i])
		var gap := spot.distance_squared_to(point)
		if gap < best:
			best = gap
			found = along[i-1]+spot.distance_to(points[i-1])
	return found

func bend(s: float, span: float = 3.0) -> float:
	# Curvature (1/m) around a place on the line.
	var a := at(s-span*0.5)
	var b := at(s)
	var c := at(s+span*0.5)
	if a.distance_squared_to(b) < 0.01 or b.distance_squared_to(c) < 0.01:
		return 0.0
	return absf((b-a).angle_to(c-b))/(span*0.5)
