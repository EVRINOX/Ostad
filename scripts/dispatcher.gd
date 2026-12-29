class_name Dispatcher
extends RefCounted

# Riders wait at several places at once. Each has a destination, a first offer and a private limit,
# and the fare is settled by bargaining before anyone climbs in.
const MAX_RIDERS: int = 4
const FARE_BASE: float = 70.0
const FARE_PER_KM: float = 110.0
# What a run is worth relative to a CNG.
const VEHICLE_RATE := {"cng":1.0,"bus":1.5,"dump_truck":1.35,"car":1.2,"rickshaw":0.35,"leguna":0.9,"chander_gari":1.25}

class Rider:
	var stand: int
	var at: Vector2
	var facing: Vector2
	var from_name: String
	var to_name: String
	var to_bn: String
	var target: int
	var drop: Vector2
	var distance: float
	var fair: int
	var offer: int
	var limit: int
	var patience: int = 3
	var model: int
	var said: String

var router := CityRouter.new()
var areas: Array[Dictionary] = []
# Names for the map alone; no rider starts or ends there. See tools/build_places.py.
var places: Array[Dictionary] = []
var stations: Array[Dictionary] = []
var riders: Array[Rider] = []
# The agreed trip, or null.
var trip: Rider
# Fellow passengers still aboard; each has a destination and fare of their own.
var others: Array[Rider] = []
# A fellow passenger pays for one seat, not for the whole vehicle.
const SEAT_SHARE: float = 0.35
var choice: int = 0
var lines := BusLines.new()
# -1 takes work anywhere: other vehicles, or a chartered bus.
var line: int = -1

func _on_line(name: String) -> bool:
	return line < 0 or name in BusLines.LINES[line]["stops"]
var _rng := RandomNumberGenerator.new()
var _rate: float = 1.0

func open(directory: String, jobs: Dictionary) -> bool:
	if not jobs.get("areas") is Array or not router.open(directory.path_join("road_graph.bin")):
		return false
	_rng.randomize()
	areas.clear()
	for raw: Dictionary in jobs["areas"]:
		var spot := Vector2(float(raw["p"][0]),float(raw["p"][1]))
		areas.append({"name":String(raw["name"]),"bn":String(raw["bn"]),"at":spot,"node":router.nearest_stand(spot)})
	places.clear()
	var named := directory.path_join("places.json")
	if FileAccess.file_exists(named):
		var listed: Variant = JSON.parse_string(FileAccess.get_file_as_string(named))
		if listed is Dictionary:
			for raw: Dictionary in listed.get("places",[]):
				places.append({"name":String(raw["name"]),"bn":String(raw.get("bn",raw["name"])),"at":Vector2(float(raw["p"][0]),float(raw["p"][1])),"rank":int(raw["rank"])})
	stations.clear()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("stations.json")))
	if parsed is Dictionary:
		for raw: Array in parsed.get("stations",[]):
			var facing := Vector2.from_angle(float(raw[2]))
			var center := Vector2(float(raw[0]),float(raw[1]))
			stations.append({"center":center,"facing":facing,"width":float(raw[3]),"depth":float(raw[4]),"gate":center+facing*(float(raw[4])*0.5+4.5)})
	lines.build(router,areas)
	return not areas.is_empty()

func seed_with(value: int) -> void:
	_rng.seed = value

func set_vehicle(id: String) -> void:
	_rate = float(VEHICLE_RATE.get(id,1.0))

func area_name(point: Vector2) -> String:
	var best: Dictionary = areas[0]
	for area in areas:
		if area["at"].distance_to(point) < best["at"].distance_to(point):
			best = area
	return best["name"]

func nearest_station(point: Vector2) -> Dictionary:
	var best: Dictionary = {}
	for station in stations:
		if best.is_empty() or station["gate"].distance_to(point) < best["gate"].distance_to(point):
			best = station
	return best

static func fair_fare(distance_m: float, rate: float) -> int:
	return roundi((FARE_BASE+FARE_PER_KM*distance_m/1000.0)*rate/10.0)*10

func refresh(point: Vector2, forward: Vector2) -> void:
	# Drop riders left far behind and find new ones ahead of the vehicle.
	riders = riders.filter(func(rider: Rider): return rider.at.distance_to(point) < 1500.0)
	var options := router.stands_near(point+forward*330.0,620.0) if riders.size() < MAX_RIDERS else PackedInt32Array()
	if line >= 0 and riders.size() < MAX_RIDERS:
		var on_route := func(id: int): return lines.near(line,router.spot(id))
		var filtered := Array(options).filter(on_route)
		if filtered.is_empty():
			filtered = Array(router.stands_near(point,2500.0)).filter(on_route)
		options = PackedInt32Array(filtered)
	var attempts: int = 0
	while riders.size() < MAX_RIDERS and attempts < 14:
		attempts += 1
		if options.is_empty():
			break
		var rider := _new_rider(options[_rng.randi_range(0,options.size()-1)],point)
		if rider != null:
			riders.append(rider)
	choice = clampi(choice,0,maxi(0,riders.size()-1))

func _new_rider(stand: int, point: Vector2) -> Rider:
	var spot := router.spot(stand)
	if spot.distance_to(point) < 90.0:
		return null
	for other in riders:
		if other.at.distance_to(spot) < 130.0:
			return null
	var goals: Array[Dictionary] = []
	for area in areas:
		var away: float = area["at"].distance_to(spot)
		if away > 850.0 and away < 3000.0 and _on_line(area["name"]):
			goals.append(area)
	if goals.is_empty():
		return null
	var goal: Dictionary = goals[_rng.randi_range(0,goals.size()-1)]
	var path := router.between(stand,goal["node"])
	var distance := CityRouter.length(path)
	if path.size() < 2 or distance > 5200.0:
		return null
	var rider := Rider.new()
	rider.stand = stand
	rider.at = spot
	rider.facing = (path[1]-path[0]).normalized()
	rider.from_name = area_name(spot)
	rider.to_name = goal["name"]
	rider.to_bn = goal["bn"]
	rider.target = goal["node"]
	rider.drop = router.spot(goal["node"])
	rider.distance = distance
	rider.fair = fair_fare(distance,_rate)
	rider.offer = roundi(rider.fair*_rng.randf_range(0.6,0.84)/10.0)*10
	rider.limit = maxi(rider.offer+10,roundi(rider.fair*_rng.randf_range(0.95,1.28)/10.0)*10)
	# The fourth figure's arms do not take a raised pose.
	rider.model = _rng.randi_range(0,PassengerVisual.MODELS.size()-2)
	rider.said = "%s যাবেন? %s টাকা দেব।" % [rider.to_bn,bangla(rider.offer)]
	return rider

func rider_at(point: Vector2, reach: float) -> Rider:
	for rider in riders:
		if rider.at.distance_to(point) <= reach:
			return rider
	return null

func selected() -> Rider:
	return riders[choice] if choice < riders.size() else null

func select_next() -> void:
	if not riders.is_empty():
		choice = (choice+1)%riders.size()

func asks(rider: Rider) -> Array[int]:
	# A modest and a bold counter, both above the standing offer.
	var modest := roundi(lerpf(rider.offer,maxf(rider.offer,rider.fair),0.6)/10.0)*10
	modest = maxi(modest,rider.offer+10)
	return [modest,maxi(modest+20,roundi(rider.fair*1.15/10.0)*10)]

func accept(rider: Rider) -> int:
	return _agree(rider,rider.offer)

func ask(rider: Rider, price: int) -> int:
	# Returns the agreed fare, 0 to keep talking, or -1 when the rider walks off.
	if price <= rider.offer:
		return _agree(rider,rider.offer)
	if price <= rider.limit:
		if price > rider.limit*0.93 and _rng.randf() < 0.4:
			rider.offer = roundi((rider.offer+price)*0.5/10.0)*10
			rider.said = "আচ্ছা ভাই, %s টাকায় চলেন।" % bangla(rider.offer)
			rider.patience -= 1
			return 0 if rider.patience > 0 else _agree(rider,rider.offer)
		return _agree(rider,price)
	rider.patience -= 1
	if rider.patience <= 0:
		riders.erase(rider)
		choice = 0
		return -1
	rider.offer = mini(rider.limit,maxi(rider.offer+10,roundi(lerpf(rider.offer,rider.limit,0.45)/10.0)*10))
	rider.said = (["এত ভাড়া! %s টাকার বেশি দেব না।","%s টাকা শেষ কথা ভাই।"][0 if rider.patience == 2 else 1]) % bangla(rider.offer)
	return 0

func _agree(rider: Rider, fare: int) -> int:
	rider.offer = fare
	others.clear()
	trip = rider
	riders.erase(rider)
	choice = 0
	return fare

func board_group(first: Rider, seats: int) -> void:
	# Others waiting at the same stop climb in, never beyond the seats left.
	var goals := areas.filter(func(area: Dictionary):
		var away: float = area["at"].distance_to(first.at)
		return away > 850.0 and away < 3000.0 and _on_line(area["name"]))
	if goals.is_empty():
		return
	for i in mini(seats-1,_rng.randi_range(2,6)):
		var goal: Dictionary = goals[_rng.randi_range(0,goals.size()-1)]
		var path := router.between(first.stand,goal["node"])
		if path.size() < 2:
			continue
		var rider := _passenger(goal,CityRouter.length(path))
		rider.offer = maxi(10,roundi(fair_fare(rider.distance,_rate)*SEAT_SHARE/10.0)*10)
		rider.model = _rng.randi_range(0,PassengerVisual.MODELS.size()-2)
		others.append(rider)

func _passenger(area: Dictionary, distance: float) -> Rider:
	var rider := Rider.new()
	rider.to_name = area["name"]
	rider.to_bn = area["bn"]
	rider.target = area["node"]
	rider.drop = router.spot(area["node"])
	rider.distance = distance
	return rider

func aboard() -> int:
	return 0 if trip == null else others.size()+1

func finish() -> void:
	# The nearest remaining destination comes next.
	var from := trip.drop if trip != null else Vector2.ZERO
	trip = null
	for rider in others:
		if trip == null or rider.drop.distance_to(from) < trip.drop.distance_to(from):
			trip = rider
	others.erase(trip)

func clear() -> void:
	trip = null
	others.clear()

static func bangla(value: int) -> String:
	var text := ""
	for digit in str(value):
		text += "০১২৩৪৫৬৭৮৯"[int(digit)]
	return text

func snapshot() -> Dictionary:
	if trip == null:
		return {}
	var data := _pack(trip)
	data["others"] = others.map(_pack)
	return data

func _pack(rider: Rider) -> Dictionary:
	return {"to":rider.to_name,"fare":rider.offer,"distance":rider.distance,"model":rider.model}

func _unpack(data: Variant) -> Rider:
	if not data is Dictionary or not data.has("to") or int(data.get("fare",0)) <= 0:
		return null
	for area in areas:
		if area["name"] == data["to"]:
			var rider := _passenger(area,float(data.get("distance",0.0)))
			rider.offer = mini(int(data["fare"]),5000)
			rider.model = int(data.get("model",0))
			return rider
	return null

func restore(data: Variant) -> bool:
	var first := _unpack(data)
	if first == null:
		return false
	clear()
	trip = first
	var more: Variant = data.get("others",[])
	if more is Array:
		for raw: Variant in more.slice(0,7):
			var rider := _unpack(raw)
			if rider != null:
				others.append(rider)
	return true
