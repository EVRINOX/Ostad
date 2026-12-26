class_name Junctions
extends RefCounted

# Who may drive into a junction, and when. A vehicle asks before its stop line. It gets a place when its path
# through the junction crosses nobody who already holds one and there is room for it on the far side, so
# a queue never stands across another street. Where main roads meet, signals also release one approach
# at a time. The signals and their timing are part of the game, not a record of real equipment.
const JOIN: float = 22.0      # nodes closer than this belong to one junction
const MAX_NODES: int = 16
const LONG_GREEN: float = 10.0
const SHORT_GREEN: float = 5.0
const AMBER: float = 2.0
const CLEARING: float = 2.0   # longest wait for stragglers before the next approach goes
const HEAD_START: float = 1.5 # whoever has waited this much longer goes first
enum {GREEN,CHANGING,RED}

class Junction:
	var nodes: Dictionary = {}
	var center := Vector2.ZERO
	# External edges leading in, sorted round the junction, and the approach (phase) of each.
	var entries: Array[Dictionary] = []
	var approach: Dictionary = {}
	var greens: Array[float] = []
	var signalled: bool = false
	# uid -> {car, points, entry, lane, way out, entered, since}
	var holders: Dictionary = {}
	# uid -> {since, seen, points, entry}: who stands at a line because the way across is taken.
	var waiting: Dictionary = {}
	var phase: int = 0
	var state: int = GREEN
	var left: float = LONG_GREEN
	# When somebody last asked to come in, by approach.
	var asked: Dictionary = {}

var traffic: TrafficAI
var mapped: Array[Vector2] = []
var clock: float = 0.0
var _of_node: Dictionary = {}
var _setbacks: Dictionary = {}
var all: Array[Junction] = []

func forget() -> void:
	# The graph changed. Junctions are found again when somebody comes near; signals keep their phase.
	var old := all
	all = []
	_of_node.clear()
	_setbacks.clear()
	for was in old:
		if was.holders.is_empty() and not was.signalled:
			continue
		var now: Junction = null
		for key: String in was.nodes:
			now = at(key)
			if now != null:
				break
		if now == null:
			continue
		if now.greens.size() == was.greens.size():
			now.phase = was.phase
			now.state = was.state
			now.left = was.left
			now.asked = was.asked
		for uid: int in was.holders:
			if not now.holders.has(uid) and traffic.edges.has(was.holders[uid]["entry"]):
				now.holders[uid] = was.holders[uid]

func _neighbours(key: String) -> Dictionary:
	var found: Dictionary = {}
	for id: String in traffic.outgoing.get(key,[]):
		var edge: Dictionary = traffic.edges[id]
		found[edge["end"]] = edge
	for id: String in traffic.incoming.get(key,[]):
		var edge: Dictionary = traffic.edges[id]
		if not found.has(edge["start"]):
			found[edge["start"]] = edge
	return found

func at(key: String) -> Junction:
	if _of_node.has(key):
		return _of_node[key]
	if _neighbours(key).size() < 3:
		_of_node[key] = null
		return null
	var junction := Junction.new()
	var queue: Array[String] = [key]
	junction.nodes[key] = true
	var forks: int = 1
	while not queue.is_empty() and forks < MAX_NODES:
		var from: String = queue.pop_front()
		var around := _neighbours(from)
		for first: String in around:
			# Follow the street over its bends to the next fork; a short one is part of this junction.
			var chain: Array[String] = [first]
			var length: float = around[first]["length"]
			var before := from
			var here := first
			while length <= JOIN:
				var onward := _neighbours(here)
				if onward.size() != 2:
					break
				var next: String = ""
				for key_: String in onward:
					if key_ != before:
						next = key_
				if next == "" or chain.has(next):
					break
				length += float(onward[next]["length"])
				before = here
				here = next
				chain.append(next)
			if length > JOIN or _neighbours(here).size() < 3 or _of_node.get(here) != null or forks >= MAX_NODES:
				continue
			if not junction.nodes.has(here):
				queue.append(here)
				forks += 1
			for node in chain:
				junction.nodes[node] = true
	var sum := Vector2.ZERO
	for node: String in junction.nodes:
		_of_node[node] = junction
		var place := _place(node)
		sum += place
		for id: String in traffic.incoming.get(node,[]):
			var edge: Dictionary = traffic.edges[id]
			if not junction.nodes.has(edge["start"]):
				junction.entries.append(edge)
	junction.center = sum/junction.nodes.size()
	_set_signals(junction)
	all.append(junction)
	return junction

func _place(node: String) -> Vector2:
	for id: String in traffic.outgoing.get(node,[]):
		return traffic.edges[id]["a"]
	for id: String in traffic.incoming.get(node,[]):
		return traffic.edges[id]["b"]
	return Vector2.ZERO

func _set_signals(junction: Junction) -> void:
	var middle := junction.center
	junction.entries.sort_custom(func(p: Dictionary,q: Dictionary): return (Vector2(p["a"])-middle).angle() < (Vector2(q["a"])-middle).angle())
	var ways: Array[Vector2] = []
	var busy: Array[Vector2] = []
	# Two phases at most: along the widest street and across it. Whoever is not driving is then only
	# waiting for one other green. Paths that cross within a phase still sort themselves out in ask().
	var axis := Vector2.ZERO
	var widest: float = -1.0
	for edge in junction.entries:
		var value := float(edge["width"])+(20.0 if edge["busy"] else 0.0)
		if value > widest:
			widest = value
			axis = (Vector2(edge["b"])-Vector2(edge["a"])).normalized()
	var phases: Dictionary = {}
	for edge in junction.entries:
		var way := (Vector2(edge["b"])-Vector2(edge["a"])).normalized()
		var across := int(absf(way.dot(axis)) < 0.7)
		if not phases.has(across):
			phases[across] = ways.size()
			ways.append(way)
			junction.greens.append(SHORT_GREEN)
		var mine: int = phases[across]
		junction.approach[edge["id"]] = mine
		if edge["busy"]:
			junction.greens[mine] = LONG_GREEN if float(edge["width"]) >= 6.0 else junction.greens[mine]
			if not busy.has(ways[mine]):
				busy.append(ways[mine])
	var on_deck: bool = false
	for edge in junction.entries:
		on_deck = on_deck or bool(edge["bridge"])
	var streets: Array[Vector2] = []
	for edge in junction.entries:
		var way := (Vector2(edge["b"])-Vector2(edge["a"])).normalized()
		if edge["busy"] and not streets.any(func(seen: Vector2): return seen.dot(way) > 0.8):
			streets.append(way)
	junction.signalled = busy.size() >= 2 and streets.size() >= 3 and not on_deck
	if not junction.signalled and busy.size() >= 2 and not on_deck:
		for point in mapped:
			if point.distance_to(middle) < 30.0:
				junction.signalled = true

func setback(edge: Dictionary) -> float:
	# From the node back to the stop line: clear of every street that crosses here, behind the zebra at signals.
	if _setbacks.has(edge["id"]):
		return _setbacks[edge["id"]]
	var way := (Vector2(edge["b"])-Vector2(edge["a"])).normalized()
	var far: float = 1.0
	var around := _neighbours(edge["end"])
	for next: String in around:
		var other: Dictionary = around[next]
		var across := absf(way.cross((Vector2(other["b"])-Vector2(other["a"])).normalized()))
		if across > 0.35:
			far = maxf(far,float(other["width"])*0.5/across+0.8)
	var junction := at(edge["end"])
	if junction != null and junction.signalled:
		far += 3.6
	far = minf(far,14.0)
	_setbacks[edge["id"]] = far
	return far

func light(junction: Junction, entry: String) -> int:
	if not junction.signalled or int(junction.approach.get(entry,junction.phase)) == junction.phase:
		return junction.state if junction.signalled else GREEN
	return RED

func ask(car: Dictionary, leg: int, stop_gap: float, must_stop_in: float, depth: int = 0) -> bool:
	# May this vehicle pass the stop line at the end of the given leg?
	var legs: Array = car["legs"]
	var entry: Dictionary = legs[leg]["edge"]
	var junction := at(entry["end"])
	if junction == null:
		return true
	var uid := int(car["uid"])
	if junction.holders.has(uid):
		return true
	var phase := int(junction.approach.get(entry["id"],-1))
	junction.asked[phase] = clock
	if stop_gap < 4.0 and not car.has("line_wait"):
		car["line_wait"] = clock
	var colour := light(junction,entry["id"])
	if colour == RED or (colour == CHANGING and stop_gap > must_stop_in*0.8):
		car["line_blocker"] = 0
		return false
	if clock < float(car.get("ask_again",0.0)):
		return false
	car["ask_again"] = clock+0.18
	var out := leg
	while out+1 < legs.size() and junction.nodes.has(legs[out+1]["edge"]["end"]):
		out += 1
	if out+1 >= legs.size():
		if car.get("dead_end",false) or depth > 0 or legs.size()-leg > 22:
			# The road ends in here: go in and leave the scene.
			pass
		else:
			traffic._plan(car,30.0)
			return false
	var line: LanePath = car["line"]
	var size: Vector3 = car["size"]
	var from: float = line.marks[leg]-setback(entry)
	var exit_s: float = line.marks[mini(out,line.marks.size()-1)]+0.5
	if out+1 < legs.size():
		exit_s += minf(_width_across(legs[out+1]["edge"]),float(legs[out+1]["edge"]["length"])*0.6)
	var points := PackedVector2Array()
	var s := from
	while s < exit_s+size.z:
		points.append(line.at(minf(s,line.length)))
		s += 1.5
	# Somebody caught in a ring of vehicles waiting for each other goes regardless; the bodies still keep apart.
	var forced: bool = float(car.get("locked",0.0)) > 3.0
	if not forced and not _room(car,line,exit_s):
		junction.waiting.erase(uid)
		return false
	if not forced:
		for other: int in junction.holders:
			var holder: Dictionary = junction.holders[other]
			if holder["entry"] == entry["id"] and (holder["lane"] == car["lane"] or holder["entered"]):
				# From the same approach: simply follow.
				continue
			if _cross(points,size.x,holder["points"],_passed(holder),float(holder["car"]["size"].x),holder["entry"] == entry["id"],float(holder["car"]["speed"]) if holder["entered"] else 0.0,stop_gap):
				car["line_blocker"] = other
				if car.has("line_wait"):
					junction.waiting[uid] = {"since":car["line_wait"],"seen":clock,"points":points,"entry":entry["id"]}
				return false
		# First come, first served.
		var since: float = car.get("line_wait",clock)
		for other: int in junction.waiting.keys():
			var ahead: Dictionary = junction.waiting[other]
			if clock-float(ahead["seen"]) > 0.6:
				junction.waiting.erase(other)
				continue
			if other != uid and float(ahead["since"]) < since-HEAD_START and ahead["entry"] != entry["id"] and light(junction,ahead["entry"]) == GREEN and _cross(points,size.x,ahead["points"],0,1.8,false):
				car["line_blocker"] = other
				return false
	# A second junction right behind this one must let the vehicle in as well, or it would stop across this one.
	if out+1 < legs.size() and depth < 2:
		var after: Dictionary = legs[out+1]["edge"]
		var next_line: float = line.marks[mini(out+1,line.marks.size()-1)]-setback(after)
		if at(after["end"]) != null and next_line-exit_s < size.z+0.5:
			car["ask_again"] = 0.0
			if not ask(car,out+1,stop_gap+next_line-from,must_stop_in,depth+1):
				return false
	junction.holders[uid] = {"car":car,"points":points,"entry":entry["id"],"lane":car["lane"],"out":legs[out+1]["edge"]["id"] if out+1 < legs.size() else "","since":clock,"entered":false,"far":exit_s-line.marks[mini(out,line.marks.size()-1)],"idle":0.0}
	junction.waiting.erase(uid)
	car.erase("line_wait")
	car["line_blocker"] = 0
	return true

func _width_across(edge: Dictionary) -> float:
	# How far out the crossing streets reach along the way out.
	var way := (Vector2(edge["b"])-Vector2(edge["a"])).normalized()
	var far: float = 0.5
	var around := _neighbours(edge["start"])
	for next: String in around:
		var other: Dictionary = around[next]
		var across := absf(way.cross((Vector2(other["b"])-Vector2(other["a"])).normalized()))
		if across > 0.35:
			far = maxf(far,float(other["width"])*0.5/across+0.3)
	return far

func _room(car: Dictionary, line: LanePath, exit_s: float) -> bool:
	# Space for the whole vehicle beyond the junction, free of anything standing.
	var size: Vector3 = car["size"]
	var need := size.z+1.2
	if exit_s > line.length-0.5:
		return true
	var spots := PackedVector2Array()
	var d: float = 0.4
	while d <= need:
		spots.append(line.at(minf(exit_s+d,line.length)))
		d += 1.4
	var level := TrafficAI._level(car)
	for other: Dictionary in traffic._nearby_point(spots[spots.size()/2]):
		if is_same(other,car) or float(other["speed"]) > 2.2 or absf(TrafficAI._level(other)-level) > TrafficAI.STOREY:
			continue
		var its := TrafficAI._dimensions(other)
		var way := traffic._heading(other)
		var at_: Vector2 = other["position"]
		if at_.distance_to(spots[spots.size()/2]) > need+its.z:
			continue
		for spot in spots:
			var offset := spot-at_
			if absf(offset.dot(way)) < its.z*0.5+0.3 and absf(offset.dot(way.orthogonal())) < (its.x+size.x)*0.5+0.05:
				car["line_blocker"] = int(other.get("uid",0))
				return false
	var body := traffic.player.body_size()
	if absf(traffic.player.speed_mps) < 1.5:
		for spot in spots:
			if spot.distance_to(traffic._player_xz()) < size.x*0.5+body.x*0.5+0.2:
				return false
	return true

static func _cross(mine: PackedVector2Array, my_width: float, its: PackedVector2Array, from: int, its_width: float, abreast: bool, its_speed: float = 0.0, my_gap: float = 0.0) -> bool:
	# Lanes side by side from one approach only clash when the bodies would touch.
	var reach := (my_width+its_width)*0.5+(-0.15 if abreast else 0.45)
	reach *= reach
	for i in range(from,its.size()):
		var spot := its[i]
		# Somebody rolling through will have cleared the near part of its path before I get to it.
		var clears: float = (i-from)*1.5/its_speed+0.8 if its_speed > 2.0 else INF
		for j in mine.size():
			if mine[j].distance_squared_to(spot) < reach and (my_gap+j*1.5)/5.0 < clears:
				return true
	return false

static func _passed(holder: Dictionary) -> int:
	# Path points already behind the tail of the vehicle holding a place.
	var car: Dictionary = holder["car"]
	var points: PackedVector2Array = holder["points"]
	var tail: Vector2 = Vector2(car["position"])-Vector2.from_angle(car["yaw"])*(car["size"].z*0.5+0.6)
	var best := INF
	var at_: int = 0
	for i in points.size():
		var gap := points[i].distance_squared_to(tail)
		if gap < best:
			best = gap
			at_ = i
	return at_ if bool(holder["entered"]) else 0

func inside(car: Dictionary) -> Junction:
	# The junction this vehicle stands in, if it is past the stop line.
	var edge: Dictionary = car["edge"]
	var here := at(edge["end"])
	if here != null and here.nodes.has(edge["start"]):
		return here
	return null

func tick(delta: float, alive: Dictionary) -> void:
	clock += delta
	for junction in all:
		if not junction.holders.is_empty():
			_release(junction,delta,alive)
		if junction.signalled:
			_run_signal(junction,delta)

func _release(junction: Junction, delta: float, alive: Dictionary) -> void:
	for uid: int in junction.holders.keys():
		var holder: Dictionary = junction.holders[uid]
		if not alive.has(uid):
			junction.holders.erase(uid)
			continue
		var car: Dictionary = holder["car"]
		var edge: Dictionary = car["edge"]
		var legs: Array = car["legs"]
		var coming: int = -1
		for i in range(int(car["leg"]),legs.size()):
			if legs[i]["edge"]["id"] == holder["entry"]:
				coming = i
				break
		if coming >= 0:
			var line: LanePath = car["line"]
			var nose: float = float(car["s"])+float(car["rear_reach"])+car["size"].z*0.5
			if nose > line.marks[coming]-setback(legs[coming]["edge"])+0.4:
				holder["entered"] = true
			elif float(car["speed"]) < 0.3:
				# Has a place but cannot use it: let somebody else have it.
				holder["idle"] = float(holder["idle"])+delta
				if float(holder["idle"]) > 2.0:
					junction.holders.erase(uid)
					car["ask_again"] = clock+1.0
			continue
		if junction.nodes.has(edge["end"]) and junction.nodes.has(edge["start"]):
			holder["entered"] = true
			continue
		if edge["id"] == holder["out"] and float(car["distance"])-car["size"].z*0.5 < float(holder["far"]):
			holder["entered"] = true
			continue
		junction.holders.erase(uid)

func _wanted(junction: Junction, phase: int) -> bool:
	return clock-float(junction.asked.get(phase,-99.0)) < 1.2

func _run_signal(junction: Junction, delta: float) -> void:
	junction.left -= delta
	var count := junction.greens.size()
	# The player counts as somebody waiting too.
	var here := traffic._player_xz()
	if here.distance_to(junction.center) < 60.0:
		var facing := Vector2(-traffic.player.global_basis.z.x,-traffic.player.global_basis.z.z)
		for edge in junction.entries:
			var way := (Vector2(edge["b"])-Vector2(edge["a"])).normalized()
			if facing.dot(way) > 0.6 and Geometry2D.get_closest_point_to_segment(here,edge["a"],edge["b"]).distance_to(here) < float(edge["width"])*0.5+1.0:
				junction.asked[int(junction.approach[edge["id"]])] = clock
	if junction.left > 0.0 and junction.state != RED:
		return
	if junction.state == GREEN:
		var others: bool = false
		for i in count:
			others = others or (i != junction.phase and _wanted(junction,i))
		if not others:
			junction.left = junction.greens[junction.phase]
			return
		junction.state = CHANGING
		junction.left = AMBER
	elif junction.state == CHANGING:
		junction.state = RED
		junction.left = CLEARING
	else:
		# All red until the junction is empty, at least half a second.
		var busy: bool = false
		for holder: Dictionary in junction.holders.values():
			busy = busy or bool(holder["entered"])
		if junction.left > 0.0 and (busy or junction.left > CLEARING-0.6):
			return
		for step in range(1,count+1):
			var next := (junction.phase+step)%count
			if _wanted(junction,next) or step == count:
				junction.phase = next
				break
		junction.state = GREEN
		junction.left = junction.greens[junction.phase]

func seconds(junction: Junction, entry: String) -> int:
	# What the countdown shows: seconds of green left, or an estimate of the wait.
	var mine := int(junction.approach.get(entry,0))
	if mine == junction.phase and junction.state == GREEN:
		return ceili(junction.left)
	if mine == junction.phase and junction.state == CHANGING:
		return 0
	var wait := junction.left+(AMBER+1.0 if junction.state == GREEN else 1.0)
	var i := (junction.phase+1)%junction.greens.size()
	while i != mine:
		if _wanted(junction,i):
			wait += junction.greens[i]+AMBER+1.0
		i = (i+1)%junction.greens.size()
	return ceili(wait)
