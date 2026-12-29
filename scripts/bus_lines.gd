class_name BusLines
extends RefCounted

# Fictional companies. A route is the road path through its stops, stored as covered map cells.
const CELL: float = 20.0
const LINES: Array = [
	{"name":"Shapla Paribahan","stops":["Mirpur 10","Mirpur 1","Shyamoli","Farmgate","Karwan Bazar","Shahbagh","Gulistan","Motijheel"]},
	{"name":"Padma Transit","stops":["Mohammadpur","Dhanmondi 27","Kalabagan","Science Lab","Nilkhet","Dhaka Medical","Gulistan","Sayedabad","Jatrabari"]},
	{"name":"Buriganga Express","stops":["Uttara","Banani","Mohakhali","Moghbazar","Paltan","Motijheel"]}]

var cells: Array[Dictionary] = []

func build(router: CityRouter, areas: Array[Dictionary]) -> void:
	cells.clear()
	var nodes := {}
	for area in areas:
		nodes[area["name"]] = area["node"]
	for line: Dictionary in LINES:
		var covered := {}
		var stops: Array = line["stops"]
		for i in stops.size()-1:
			# Both directions, since one-way roads differ.
			for pair: Array in [[stops[i],stops[i+1]],[stops[i+1],stops[i]]]:
				var path := router.between(nodes[pair[0]],nodes[pair[1]])
				for j in path.size()-1:
					for k in int(path[j].distance_to(path[j+1])/10.0)+2:
						var p := path[j].move_toward(path[j+1],k*10.0)
						covered[Vector2i((p/CELL).floor())] = true
		cells.append(covered)

func near(line: int, point: Vector2) -> bool:
	var cell := Vector2i((point/CELL).floor())
	for x in [-1,0,1]:
		for y in [-1,0,1]:
			if cells[line].has(cell+Vector2i(x,y)):
				return true
	return false

func pick(point: Vector2, random: RandomNumberGenerator) -> int:
	var here: Array[int] = []
	for i in cells.size():
		if near(i,point):
			here.append(i)
	return -1 if here.is_empty() else here[random.randi_range(0,here.size()-1)]
