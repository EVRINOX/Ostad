class_name SolidIndex
extends RefCounted

# Fast "is this spot inside or against a wall" lookup for one tile of footprints.
const CELL: float = 12.0
# Widest margin clear() is asked for.
const REACH: float = 1.8
var _cells: Dictionary = {}

func add(polygon: PackedVector2Array) -> void:
	var low := polygon[0]
	var high := polygon[0]
	for point in polygon:
		low = low.min(point)
		high = high.max(point)
	var entry := [Rect2(low,high-low).grow(REACH),polygon]
	for x in range(floori((low.x-REACH)/CELL),floori((high.x+REACH)/CELL)+1):
		for y in range(floori((low.y-REACH)/CELL),floori((high.y+REACH)/CELL)+1):
			var cell := Vector2i(x,y)
			if not _cells.has(cell):
				_cells[cell] = []
			_cells[cell].append(entry)

func clear(point: Vector2, margin: float) -> bool:
	for entry: Array in _cells.get(Vector2i((point/CELL).floor()),[]):
		if not (entry[0] as Rect2).has_point(point):
			continue
		var polygon: PackedVector2Array = entry[1]
		if Geometry2D.is_point_in_polygon(point,polygon):
			return false
		if margin > 0.0:
			for i in polygon.size():
				if Geometry2D.get_closest_point_to_segment(point,polygon[i],polygon[(i+1)%polygon.size()]).distance_to(point) < margin:
					return false
	return true
