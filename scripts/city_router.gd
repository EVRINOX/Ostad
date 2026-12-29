class_name CityRouter
extends RefCounted

# Live routing on the directed main-road graph packed by tools/build_city_jobs.py.
var _graph := AStar2D.new()
var _stands := PackedInt32Array()
var _last_point := Vector2.INF
var _last_id := -1
var _grid: Dictionary = {}
const CELL: float = 120.0

func open(path: String) -> bool:
	var file := FileAccess.open(path,FileAccess.READ)
	if file == null or file.get_length() < 8:
		return false
	var points := file.get_32()
	var edges := file.get_32()
	if points == 0 or file.get_length() != 8+points*9+edges*8:
		return false
	var spots := file.get_buffer(points*8).to_int32_array()
	var flags := file.get_buffer(points)
	var links := file.get_buffer(edges*8).to_int32_array()
	_graph.clear()
	_graph.reserve_space(points)
	_stands.clear()
	_grid.clear()
	_last_point = Vector2.INF
	for i in points:
		var spot := Vector2(spots[i*2],spots[i*2+1])*0.01
		_graph.add_point(i,spot)
		if flags[i] == 1:
			_stands.append(i)
			var cell := Vector2i((spot/CELL).floor())
			if not _grid.has(cell):
				_grid[cell] = PackedInt32Array()
			_grid[cell].append(i)
	for i in edges:
		_graph.connect_points(links[i*2],links[i*2+1],false)
	return true

func spot(id: int) -> Vector2:
	return _graph.get_point_position(id)

func next_spot(id: int) -> Vector2:
	var onward := _graph.get_point_connections(id)
	return spot(onward[0]) if not onward.is_empty() else spot(id)+Vector2.RIGHT

func stands_near(point: Vector2, reach: float) -> PackedInt32Array:
	var result := PackedInt32Array()
	var low := Vector2i(((point-Vector2.ONE*reach)/CELL).floor())
	var high := Vector2i(((point+Vector2.ONE*reach)/CELL).floor())
	for x in range(low.x,high.x+1):
		for y in range(low.y,high.y+1):
			for id in _grid.get(Vector2i(x,y),PackedInt32Array()):
				if spot(id).distance_to(point) <= reach:
					result.append(id)
	return result

func nearest_stand(point: Vector2) -> int:
	if point == _last_point:
		return _last_id
	for reach: float in [60.0,250.0,1500.0,30000.0]:
		var best: int = -1
		for id in stands_near(point,reach):
			if best < 0 or spot(id).distance_to(point) < spot(best).distance_to(point):
				best = id
		if best >= 0:
			_last_point = point
			_last_id = best
			return best
	return -1

func between(from: int, to: int) -> PackedVector2Array:
	return _graph.get_point_path(from,to)

func from_vehicle(point: Vector2, forward: Vector2, to: int) -> PackedVector2Array:
	# Start on the carriageway the vehicle is really driving along, not merely the closest node.
	var segment := _graph.get_closest_position_in_segment(point)
	var options: Array[int] = []
	for id in _nodes_around(segment,45.0):
		options.append(id)
	options.sort_custom(func(a: int,b: int): return spot(a).distance_to(point) < spot(b).distance_to(point))
	var best := PackedVector2Array()
	var cost := INF
	for id in options.slice(0,8):
		var to_node := spot(id)-point
		# Straight-line distance bounds any path, even on a flyover.
		if to_node.length()+spot(id).distance_to(spot(to)) >= cost:
			continue
		var path := _graph.get_point_path(id,to)
		if path.is_empty():
			continue
		var value := length(path)+to_node.length()
		if to_node.length() > 4.0 and to_node.normalized().dot(forward) < 0.2:
			value += 260.0
		if path.size() > 1 and (path[1]-path[0]).normalized().dot(forward) < -0.3:
			value += 260.0
		if value < cost:
			cost = value
			best = path
	if best.is_empty():
		var id := _graph.get_closest_point(point)
		best = _graph.get_point_path(id,to)
	if not best.is_empty() and best[0].distance_to(point) > 3.0:
		best.insert(0,point)
	return best

func _nodes_around(point: Vector2, reach: float) -> PackedInt32Array:
	# Includes ramps and decks, which are never stands.
	var result := stands_near(point,reach)
	var closest := _graph.get_closest_point(point)
	if closest >= 0 and closest not in result:
		result.append(closest)
	for id in _graph.get_point_connections(closest):
		if id not in result:
			result.append(id)
	return result

static func length(path: PackedVector2Array) -> float:
	var total: float = 0.0
	for i in path.size()-1:
		total += path[i].distance_to(path[i+1])
	return total
