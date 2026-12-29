class_name PedestrianCrowd
extends Node3D

# People follow footpaths and zebra crossings from one stretch to the next, slide round
# street furniture, never enter buildings, give way to each other and jump clear of vehicles.
const MAX_PEOPLE: int = 26
const LOW_PEOPLE: int = 12
const VIEW: float = 105.0
const NEAR_SPAWN: float = 42.0
const BODY: float = 0.28
const LINK: float = 11.0
const CELL: float = 11.0

enum {STROLL, LINKING, WAITING, STANDING, HAILING, BOARDING}
signal called(at: Vector3, kind: String, model: int, take: int)
const MAX_HAILING: int = 3
# Beyond this people decide every third tick, and cannot be bumped into.
const CLOSE: float = 28.0
const FAR_TICKS: int = 3
const DISTANT: float = 55.0
const DISTANT_TICKS: int = 6

class Walker:
	var nearby: Array = []
	var visual: PassengerVisual
	var solid: CollisionShape3D
	var live: bool = false
	var at: Vector2
	var height: float
	var rise: float
	var goal: Vector2
	var path: Dictionary
	var toward_b: bool
	var lane: float
	var pace: float
	var state: int
	var timer: float
	var next: Dictionary
	var next_toward_b: bool
	var on_road: bool
	var heading: float
	var stuck: float
	var velocity: Vector2
	var shown: float
	# Metres per second actually covered at the last decision; far figures keep it up in between.
	var going: Vector2
	# The rickshaw or auto that is stopping for this person.
	var ride: Dictionary
	var shout: float
	# Seconds left of hurrying out of the way of a horn.
	var hurry: float
	var take: int
	var model: int
	# Which of every three ticks is theirs when far away.
	var turn: int

var walkers: Array[Walker] = []
var limit: int = MAX_PEOPLE
# People currently in a carriageway; traffic stops for them.
var in_road := PackedVector2Array()
var _paths: Array = []
var _ends: Dictionary = {}
var _posts: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _stream: WorldStream
var _frame: int = 0

func _ready() -> void:
	_rng.seed = 90210
	for i in MAX_PEOPLE:
		var walker := Walker.new()
		walker.visual = PassengerVisual.new()
		add_child(walker.visual)
		walker.visual.choose(i)
		walker.model = i
		walker.turn = posmod(-i,FAR_TICKS)
		walker.visual.hide()
		var body := StaticBody3D.new()
		body.set_meta("pedestrian",true)
		walker.solid = CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = BODY
		capsule.height = 1.7
		walker.solid.shape = capsule
		walker.solid.position.y = 0.85
		walker.solid.disabled = true
		body.add_child(walker.solid)
		walker.visual.add_child(body)
		walkers.append(walker)

func reset() -> void:
	_paths.clear()
	_ends.clear()
	in_road.clear()
	for walker in walkers:
		_retire(walker)

func set_low_graphics(low: bool) -> void:
	limit = LOW_PEOPLE if low else MAX_PEOPLE
	for i in range(limit,walkers.size()):
		_retire(walkers[i])

func rebuild(stream: WorldStream, center: Vector2, posts: Array[Vector3]) -> void:
	# Walkers keep their own current stretch, so refreshing the map never makes anyone vanish.
	_stream = stream
	_paths.clear()
	_ends.clear()
	_posts.clear()
	for path: Dictionary in stream.walkways():
		if Geometry2D.get_closest_point_to_segment(center,path["a"],path["b"]).distance_to(center) > VIEW+30.0:
			continue
		_paths.append(path)
		for forward: bool in [true,false]:
			var end: Vector2 = path["a"] if forward else path["b"]
			var cell := Vector2i((end/CELL).floor())
			if not _ends.has(cell):
				_ends[cell] = []
			_ends[cell].append([path,forward,end])
	keep_off(posts)

func keep_off(posts: Array[Vector3]) -> void:
	# Round obstacles: x, y and radius.
	for post in posts:
		var cell := Vector2i((Vector2(post.x,post.y)/4.0).floor())
		for dx in [-1,0,1]:
			for dy in [-1,0,1]:
				var key: Vector2i = cell+Vector2i(dx,dy)
				if not _posts.has(key):
					_posts[key] = []
				_posts[key].append(post)

func release(point: Vector2, model: int) -> void:
	# A passenger steps off and joins the crowd.
	var chosen: Walker = null
	var distance: float = -1.0
	for walker in walkers.slice(0,limit):
		var value: float = INF if not walker.live else walker.at.distance_to(point)
		if value > distance:
			distance = value
			chosen = walker
	if chosen == null or _paths.is_empty():
		return
	var best: Dictionary = {}
	var gap: float = INF
	for path: Dictionary in _paths:
		var d := Geometry2D.get_closest_point_to_segment(point,path["a"],path["b"]).distance_to(point)
		if not path["crossing"] and d < gap:
			gap = d
			best = path
	if gap > 12.0:
		return
	chosen.visual.choose(model)
	chosen.model = model
	_begin(chosen,point,best,_rng.randf() < 0.5)
	chosen.state = LINKING
	chosen.next = best
	chosen.next_toward_b = chosen.toward_b
	chosen.goal = Geometry2D.get_closest_point_to_segment(point,best["a"],best["b"])
	chosen.on_road = true

func _begin(walker: Walker, point: Vector2, path: Dictionary, toward_b: bool) -> void:
	walker.live = true
	walker.at = point
	walker.ride = {}
	walker.visual.hail(false)
	walker.path = path
	walker.toward_b = toward_b
	walker.lane = _rng.randf_range(-0.42,0.42)
	walker.pace = _rng.randf_range(0.95,1.5)
	walker.state = STROLL
	walker.timer = _rng.randf_range(6.0,40.0)
	walker.rise = path["rise"]
	walker.on_road = false
	walker.stuck = 0.0
	walker.velocity = Vector2.ZERO
	var along: Vector2 = path["b"]-path["a"]
	walker.heading = atan2(along.x,along.y)+(0.0 if toward_b else PI)
	walker.goal = _end_goal(walker)
	walker.shown = 0.0
	walker.height = _stream.terrain.height_at(point)
	walker.visual.show()
	walker.solid.set_deferred("disabled",false)

func _retire(walker: Walker) -> void:
	walker.live = false
	_let_go(walker)
	walker.visual.hide()
	walker.solid.set_deferred("disabled",true)

func _end_goal(walker: Walker) -> Vector2:
	var along: Vector2 = (walker.path["b"]-walker.path["a"]).normalized()
	return (walker.path["b"] if walker.toward_b else walker.path["a"])+along.orthogonal()*walker.lane*(0.4 if float(walker.path["rise"]) < 0.0 else 1.0)

func _spawn(walker: Walker, center: Vector2, anywhere: bool) -> void:
	for attempt in 6:
		var path: Dictionary = _paths[_rng.randi_range(0,_paths.size()-1)]
		if path["crossing"] or (float(path["rise"]) < 0.0 and _rng.randf() < 0.5):
			continue
		var point: Vector2 = path["a"].lerp(path["b"],_rng.randf())
		var distance := point.distance_to(center)
		if distance > VIEW-8.0 or distance < (7.0 if anywhere else NEAR_SPAWN) or not _free(walker,point):
			continue
		_begin(walker,point,path,_rng.randf() < 0.5)
		return

func _free(walker: Walker, point: Vector2) -> bool:
	for post: Vector3 in _posts.get(Vector2i((point/4.0).floor()),[]):
		if point.distance_to(Vector2(post.x,post.y)) < post.z+BODY:
			return false
	for other in walkers:
		if other != walker and other.live and other.at.distance_to(point) < 0.9:
			return false
	return _stream.is_open(point,BODY)

func _choose_next(walker: Walker) -> void:
	var end: Vector2 = walker.path["b"] if walker.toward_b else walker.path["a"]
	var forward: Vector2 = (walker.path["b"]-walker.path["a"]).normalized()*(1.0 if walker.toward_b else -1.0)
	var options: Array = []
	var total: float = 0.0
	var cell := Vector2i((end/CELL).floor())
	for dx in [-1,0,1]:
		for dy in [-1,0,1]:
			for option: Array in _ends.get(cell+Vector2i(dx,dy),[]):
				var path: Dictionary = option[0]
				var gap: float = end.distance_to(option[2])
				if is_same(path,walker.path) or gap > LINK:
					continue
				if gap > 0.8 and not path["crossing"] and not walker.path["crossing"]:
					var crosses := false
					for fraction: float in [0.2,0.4,0.6,0.8]:
						crosses = crosses or _stream.network().on_carriageway(end.lerp(option[2],fraction),-0.15)
					if crosses:
						continue
				if gap > 0.8 and not (_stream.is_open(end.lerp(option[2],0.5),BODY) and _stream.is_open(end.lerp(option[2],0.25),BODY) and _stream.is_open(end.lerp(option[2],0.75),BODY)):
					continue
				var onward: Vector2 = (path["b"]-path["a"]).normalized()*(1.0 if option[1] else -1.0)
				var weight: float = (1.3+onward.dot(forward))*(2.0 if path["crossing"] else 1.0)/(1.0+gap*0.35)
				total += weight
				options.append([path,option[1],option[2],weight])
	if options.is_empty():
		walker.toward_b = not walker.toward_b
		walker.goal = _end_goal(walker)
		return
	var pick := _rng.randf()*total
	var chosen: Array = options[0]
	for option: Array in options:
		pick -= option[3]
		if pick <= 0.0:
			chosen = option
			break
	walker.next = chosen[0]
	walker.next_toward_b = chosen[1]
	walker.goal = chosen[2]
	walker.on_road = chosen[0]["crossing"] or walker.path["crossing"]
	walker.state = WAITING if walker.on_road else LINKING
	walker.timer = 0.0

func _enter_next(walker: Walker) -> void:
	walker.path = walker.next
	walker.toward_b = walker.next_toward_b
	walker.state = STROLL
	walker.on_road = walker.path["crossing"]
	walker.goal = _end_goal(walker)

func warn(point: Vector2, forward: Vector2) -> void:
	# A horn: whoever is in the carriageway ahead steps on it, and nobody starts across.
	for walker in walkers:
		if not walker.live or (not walker.on_road and walker.state != WAITING):
			continue
		var offset := walker.at-point
		if offset.dot(forward) > 0.0 and offset.dot(forward) < 24.0 and absf(offset.dot(forward.orthogonal())) < 7.0:
			if walker.state == WAITING:
				walker.timer = maxf(walker.timer,1.2)
			else:
				walker.hurry = 1.6

func _safe_to_cross(walker: Walker, vehicles: Array) -> bool:
	var target: Vector2 = walker.goal
	if walker.next["crossing"]:
		target = walker.next["b"] if walker.next_toward_b else walker.next["a"]
		if _stream.controls != null and not _stream.controls.pedestrians_may_cross(walker.next):
			return false
	var middle := (walker.at+target)*0.5
	for vehicle: Dictionary in vehicles:
		if float(vehicle["speed"]) < 0.4:
			continue
		var to: Vector2 = middle-vehicle["at"]
		var ahead: float = to.dot(vehicle["forward"])
		if ahead > -3.0 and ahead < 9.0+float(vehicle["speed"])*2.6 and absf(to.dot(vehicle["forward"].orthogonal())) < 6.0:
			return false
	return true

func tick(delta: float, center: Vector2, vehicles: Array) -> void:
	# vehicles: at, forward, half (width, length), speed.
	if _paths.is_empty() or _stream == null:
		return
	_frame += 1
	in_road.clear()
	var first: bool = true
	for walker in walkers:
		if walker.live:
			first = false
			break
	for i in limit:
		var walker := walkers[i]
		if walker.live and walker.at.distance_to(center) > VIEW+12.0:
			_retire(walker)
		if not walker.live:
			if first or (_frame+i)%12 == 0:
				_spawn(walker,center,first)
			continue
		var away := walker.at.distance_squared_to(center)
		var every := 1 if away < CLOSE*CLOSE else (FAR_TICKS if away < DISTANT*DISTANT else DISTANT_TICKS)
		if (_frame+i)%every == 0:
			_step(walker,delta,delta*every,vehicles)
		elif walker.going != Vector2.ZERO:
			var proposed := walker.at+walker.going*delta
			if _crowd_clear(walker,proposed):
				walker.at = proposed
			else:
				walker.going = Vector2.ZERO
			walker.visual.position = Vector3(walker.at.x,walker.visual.position.y,walker.at.y)
		if walker.on_road and walker.state != WAITING:
			in_road.append(walker.at)

func _step(walker: Walker, step_time: float, delta: float, all_vehicles: Array) -> void:
	# step_time is this tick's movement; delta is the time since this person last decided anything.
	walker.timer -= delta
	walker.hurry = maxf(0.0,walker.hurry-delta)
	var wish := Vector2.ZERO
	match walker.state:
		STROLL:
			if walker.at.distance_to(walker.goal) < 0.55:
				_choose_next(walker)
			else:
				wish = walker.at.direction_to(walker.goal)*walker.pace*(1.35 if walker.on_road else 1.0)
				if (_frame/FAR_TICKS+walker.visual.get_index()*7)%14 == 0 and _frame%FAR_TICKS == walker.turn and _wants_ride(walker,all_vehicles):
					walker.state = HAILING
					walker.timer = _rng.randf_range(14.0,24.0)
					walker.shout = _rng.randf_range(0.2,0.7)
				elif walker.timer < 0.0:
					walker.timer = _rng.randf_range(18.0,60.0)
					if not walker.on_road and float(walker.path["rise"]) > 0.0:
						if _rng.randf() < 0.45:
							walker.state = STANDING
							walker.timer = _rng.randf_range(3.0,9.0)
		LINKING:
			if walker.at.distance_to(walker.goal) < 0.55:
				_enter_next(walker)
			else:
				wish = walker.at.direction_to(walker.goal)*walker.pace*(1.35 if walker.on_road else 1.0)
		WAITING:
			if walker.timer < 0.0:
				if _safe_to_cross(walker,all_vehicles):
					walker.state = LINKING
				else:
					walker.timer = 0.35
		STANDING:
			if walker.timer < 0.0:
				walker.state = STROLL
				walker.timer = _rng.randf_range(18.0,60.0)
		HAILING:
			_hail(walker,delta,all_vehicles)
		BOARDING:
			wish = _board(walker)
			if not walker.live:
				return
	# Step out of the way of anything about to run through this spot.
	var urgent: bool = false
	var vehicles := walker.nearby
	vehicles.clear()
	for vehicle: Dictionary in all_vehicles:
		if walker.at.distance_squared_to(vehicle["at"]) < 900.0:
			vehicles.append(vehicle)
	for vehicle: Dictionary in vehicles:
		var offset: Vector2 = walker.at-vehicle["at"]
		if (walker.state == BOARDING and is_same(vehicle.get("car"),walker.ride)):
			continue
		var forward: Vector2 = vehicle["forward"]
		var side := forward.orthogonal()
		var ahead := offset.dot(forward)
		var lateral := offset.dot(side)
		var half: Vector2 = vehicle["half"]
		var speed: float = vehicle["speed"]
		if speed > 1.5 and ahead > 0.0 and ahead < half.y+2.0+speed*1.1 and absf(lateral) < half.x+0.75:
			wish = side*(1.0 if lateral >= 0.0 else -1.0)*3.4
			urgent = true
		elif absf(ahead) < half.y+0.9 and absf(lateral) < half.x+0.55 and wish != Vector2.ZERO:
			# Parked or crawling vehicle: walk round its nearer side.
			wish = (side*(1.0 if lateral >= 0.0 else -1.0)+wish.normalized()*0.5).normalized()*walker.pace
	if wish != Vector2.ZERO and not urgent:
		wish = _steer(walker,wish)
	if walker.hurry > 0.0 and walker.on_road:
		wish *= 1.7
	# People gather way and turn like people: no instant starts, side-steps or spins.
	var top: float = 3.4 if urgent else walker.pace*(2.3 if walker.hurry > 0.0 and walker.on_road else 1.35)
	walker.velocity = walker.velocity.move_toward(wish.limit_length(top),delta*(9.0 if urgent else 2.4))
	var speed := walker.velocity.length()
	if speed > 0.08:
		var course := atan2(walker.velocity.x,walker.velocity.y)
		var turn := angle_difference(walker.heading,course)
		walker.heading += clampf(turn,-delta*(9.0 if urgent else 3.6),delta*(9.0 if urgent else 3.6))
		if not urgent:
			# Slow down through a sharp turn until facing the new way.
			speed *= clampf(1.15-absf(turn)*0.75,0.15,1.0)
	var before := walker.at
	if speed > 0.02:
		var proposed := _slide(walker.at,walker.at+walker.velocity.normalized()*speed*step_time,vehicles)
		if _crowd_clear(walker,proposed):
			walker.at = proposed
	walker.going = (walker.at-before)/maxf(step_time,0.001)
	var pace := walker.going.length()
	if wish != Vector2.ZERO and pace < walker.pace*0.2:
		walker.stuck += delta
		if walker.stuck > 2.5:
			walker.stuck = 0.0
			walker.state = STROLL
			walker.toward_b = not walker.toward_b
			walker.goal = _end_goal(walker)
	else:
		walker.stuck = 0.0
	walker.shown = lerpf(walker.shown,pace,minf(1.0,delta*8.0))
	walker.visual.set_speed(walker.shown)
	var target_rise: float = 0.0 if walker.on_road and walker.state != WAITING else float(walker.path["rise"])
	walker.rise = move_toward(walker.rise,target_rise,delta*0.9)
	walker.height = _stream.terrain.height_at(walker.at)
	walker.visual.position = Vector3(walker.at.x,walker.height+StreetMesher.DECK+walker.rise,walker.at.y)
	walker.visual.rotation.y = walker.heading

func hailing() -> int:
	var count: int = 0
	for walker in walkers:
		count += 1 if walker.live and walker.state in [HAILING,BOARDING] else 0
	return count

func _road_side(walker: Walker) -> Vector2:
	# Which way the carriageway lies from this stretch of footpath.
	var along: Vector2 = (walker.path["b"]-walker.path["a"]).normalized().orthogonal()
	for side: float in [1.0,-1.0]:
		if _stream.network().on_carriageway(walker.at+along*side*2.6,0.0) and _stream.is_open(walker.at+along*side*1.3,BODY):
			return along*side
	return Vector2.ZERO

func _wants_ride(walker: Walker, vehicles: Array) -> bool:
	# Somebody on the footpath sees a free one coming and makes up their mind.
	if walker.on_road or bool(walker.path["crossing"]) or posmod(walker.model,4) == 3 or hailing() >= MAX_HAILING or _rng.randf() > 0.35:
		return false
	var ride := _free_ride(walker,vehicles)
	return not ride.is_empty() and float(ride["speed"]) > 1.0 and walker.at.distance_to(ride["position"]) > 14.0 and _passes(ride,walker.at) and _road_side(walker) != Vector2.ZERO

func _free_ride(walker: Walker, vehicles: Array) -> Dictionary:
	var best: Dictionary = {}
	var nearest: float = 40.0
	for vehicle: Dictionary in vehicles:
		var car: Dictionary = vehicle.get("car",{})
		if car.is_empty() or not car["kind"] in ["rickshaw","cng"] or not car.has("line") or bool(car.get("fare",false)):
			continue
		if car.has("back_left") or (car.has("call") and not is_same(car,walker.ride)):
			continue
		var offset: Vector2 = walker.at-vehicle["at"]
		var forward: Vector2 = vehicle["forward"]
		var lateral := offset.dot(forward.orthogonal())
		# Traffic keeps left, so the kerb is on its left hand.
		if offset.dot(forward) > -2.0 and lateral > 0.8 and lateral < 7.0 and offset.length() < nearest:
			nearest = offset.length()
			best = car
	return best

func _hail(walker: Walker, delta: float, vehicles: Array) -> void:
	# Wave at the nearest free rickshaw or auto coming along this side; some drivers stop.
	var road := _road_side(walker)
	var best := _free_ride(walker,vehicles)
	var nearest: float = walker.at.distance_to(best["position"]) if not best.is_empty() else INF
	var look := road
	if not best.is_empty():
		look = walker.at.direction_to(best["position"])
	if look != Vector2.ZERO:
		walker.heading += clampf(angle_difference(walker.heading,atan2(look.x,look.y)),-delta*4.0,delta*4.0)
	walker.visual.hail(walker.ride.is_empty() or float(walker.ride.get("speed",0.0)) > 0.6)
	walker.shout -= delta
	if not best.is_empty() and walker.shout <= 0.0 and walker.ride.is_empty():
		walker.shout = _rng.randf_range(3.2,5.5)
		walker.take += 1
		called.emit(walker.visual.position,String(best["kind"]),walker.model,walker.take)
		# Far enough away to brake in comfort, and the driver has to feel like it.
		if nearest > (7.0 if int(best["lane"]) == 0 else 16.0) and _rng.randf() < 0.85 and _passes(best,walker.at):
			walker.ride = best
			best["call"] = walker.at
			best["call_left"] = 16.0
	if not walker.ride.is_empty():
		if not walker.ride.has("call"):
			walker.ride = {}
		elif bool(walker.ride.get("call_ready",false)):
			walker.visual.hail(false)
			walker.state = BOARDING
			walker.timer = 9.0
			walker.on_road = true
			return
		else:
			return
	if walker.timer < 0.0:
		walker.visual.hail(false)
		walker.state = STROLL
		walker.timer = _rng.randf_range(18.0,60.0)

func _passes(car: Dictionary, spot: Vector2) -> bool:
	# Only a driver whose own way leads past this kerb can stop here.
	var line: LanePath = car.get("line")
	if line == null:
		return false
	var along := line.progress(spot,float(car["s"])+spot.distance_to(car["position"]),16.0)
	return along > float(car["s"])+5.0 and line.at(along).distance_to(spot) < 6.0

func _board(walker: Walker) -> Vector2:
	var car := walker.ride
	if walker.timer < 0.0 or not car.has("call"):
		_let_go(walker)
		walker.state = LINKING
		walker.next = walker.path
		walker.next_toward_b = walker.toward_b
		walker.goal = Geometry2D.get_closest_point_to_segment(walker.at,walker.path["a"],walker.path["b"])
		return Vector2.ZERO
	var forward := Vector2.from_angle(float(car["yaw"]))
	# Climb in from the kerb side, by the passenger seat.
	var door: Vector2 = car["position"]+forward.orthogonal()*0.98-forward*0.45
	if walker.at.distance_to(door) < 0.55:
		car["fare"] = true
		_retire(walker)
		return Vector2.ZERO
	return walker.at.direction_to(door)*1.25

func _let_go(walker: Walker) -> void:
	if not walker.ride.is_empty():
		walker.ride.erase("call")
		walker.ride.erase("call_ready")
	walker.ride = {}
	walker.visual.hail(false)

func _steer(walker: Walker, wish: Vector2) -> Vector2:
	# Look a couple of seconds ahead and drift aside early instead of bouncing off at the last moment.
	var forward := wish.normalized()
	var side := forward.orthogonal()
	var shift: float = 0.0
	var brake: float = 1.0
	for post: Vector3 in _posts.get(Vector2i(((walker.at+forward*1.2)/4.0).floor()),[]):
		var to := Vector2(post.x,post.y)-walker.at
		var ahead := to.dot(forward)
		var lateral := to.dot(side)
		var room := post.z+BODY+0.14
		if ahead > 0.0 and ahead < 2.6+post.z and absf(lateral) < room:
			shift += (-1.0 if lateral >= 0.0 else 1.0)*(room-absf(lateral)+0.15)*2.2/maxf(0.6,ahead-post.z)
	for other in walkers:
		if other == walker or not other.live:
			continue
		var to := other.at-walker.at
		if to.length_squared() > 12.0:
			continue
		var ahead := to.dot(forward)
		var lateral := to.dot(side)
		if ahead < -0.2 or absf(lateral) > 0.75:
			if to.length() < 0.6 and to.length() > 0.01:
				shift -= signf(lateral)*0.5
			continue
		var closing := walker.pace-other.velocity.dot(forward)
		if closing < 0.12:
			if ahead < 0.9:
				brake = minf(brake,0.55)
			continue
		# Everyone passes on the left; a slower walker ahead is overtaken on whichever side is open.
		var pass_side: float = 1.0 if other.velocity.dot(forward) < -0.1 else (-1.0 if lateral > 0.0 else 1.0)
		shift += pass_side*clampf((0.75-absf(lateral)*0.6)*2.0/maxf(0.7,ahead),0.0,1.4)
		if ahead < 0.75:
			brake = minf(brake,0.4)
	return (forward+side*clampf(shift,-1.1,1.1)).normalized()*wish.length()*brake

# Hard separation also on interpolated distant ticks; allow existing overlap to escape.
func _crowd_clear(walker: Walker, proposed: Vector2) -> bool:
	for other in walkers:
		if other == walker or not other.live:
			continue
		var distance := proposed.distance_squared_to(other.at)
		if distance < 0.34*0.34 and distance < walker.at.distance_squared_to(other.at)+0.000001:
			return false
	return true

func _slide(from: Vector2, to: Vector2, vehicles: Array) -> Vector2:
	# Resolve against round posts and boxy vehicles, then refuse any step into a wall.
	for post: Vector3 in _posts.get(Vector2i((to/4.0).floor()),[]):
		var spot := Vector2(post.x,post.y)
		var reach := post.z+BODY
		var offset := to-spot
		if offset.length() < reach:
			var out := offset.normalized() if offset.length() > 0.001 else Vector2.RIGHT
			to = spot+(out+out.orthogonal()*0.25).normalized()*reach
	for vehicle: Dictionary in vehicles:
		var offset: Vector2 = to-vehicle["at"]
		if offset.length_squared() > 64.0:
			continue
		var forward: Vector2 = vehicle["forward"]
		var side := forward.orthogonal()
		var half: Vector2 = vehicle["half"]+Vector2.ONE*BODY
		var x := offset.dot(side)
		var y := offset.dot(forward)
		if absf(x) < half.x and absf(y) < half.y:
			if half.x-absf(x) < half.y-absf(y):
				x = half.x*(1.0 if x >= 0.0 else -1.0)
			else:
				y = half.y*(1.0 if y >= 0.0 else -1.0)
			to = vehicle["at"]+side*x+forward*y
	if _stream.is_open(to,BODY):
		return to
	# Try to keep moving along the wall before giving up.
	for option: Vector2 in [Vector2(to.x,from.y),Vector2(from.x,to.y)]:
		if _stream.is_open(option,BODY):
			return option
	if not _stream.is_open(from,0.06):
		# Squeezed against a wall: step clear of it instead of waiting inside.
		for i in 8:
			var free := from+Vector2.from_angle(TAU*i/8.0)*0.3
			if _stream.is_open(free,0.1):
				return free
	return from
