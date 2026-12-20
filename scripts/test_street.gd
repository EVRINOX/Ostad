extends Node3D

func _ready() -> void:
	var grass := Geometry.material(Color("#727f56"))
	var asphalt := Geometry.material(Color("#393b3b"))
	var stripe := Geometry.material(Color("#d3c5a0"))
	var concrete := Geometry.material(Color("#a5a299"))
	var facade := Geometry.material(Color("#b5ae96"))
	var brick := Geometry.material(Color("#936d52"))
	var glass := Geometry.material(Color("#465356"), 0.4)
	var roof := Geometry.material(Color("#62635d"))
	var shutters := Geometry.material(Color("#67746c"), 0.75)
	var trunk := Geometry.material(Color("#685844"))
	var leaves := Geometry.material(Color("#4a6d44"))
	Geometry.box(self, Vector3(0,-0.22,0), Vector3(92,0.42,610), grass, true)
	Geometry.box(self, Vector3(0,0.01,0), Vector3(11,0.05,600), asphalt)
	for side in [-1, 1]:
		Geometry.box(self, Vector3(side * 6.3,0.15,0), Vector3(1.6,0.32,600), concrete, true)
		Geometry.box(self, Vector3(side * 44,0.6,0), Vector3(0.6,1.2,600), concrete, true)
	for z in range(-295, 296, 14):
		Geometry.box(self, Vector3(0,0.044,z), Vector3(0.13,0.015,6.0), stripe)
	for z in [-300, 300]:
		Geometry.box(self, Vector3(0,0.6,z), Vector3(89,1.2,0.8), concrete, true)
	for i in 24:
		var side: int = -1 if i % 2 == 0 else 1
		var z: float = -270.0 + floorf(i / 2.0) * 50.0
		var h: float = 7.0 + 3.0 * (i % 3)
		var x: float = side * 15.0
		Geometry.box(self, Vector3(x,h/2,z), Vector3(13,h,18), brick if i%3==0 else facade, true)
		Geometry.box(self, Vector3(x,h+0.15,z), Vector3(13.4,0.30,18.4), roof)
		var front: float = x - side * 6.55
		Geometry.box(self, Vector3(front,1.5,z), Vector3(0.1,2.6,6.0), shutters)
		for floor_i in range(1, int(h / 3.0)):
			for offset in [-5.0, 0.0, 5.0]:
				Geometry.box(self, Vector3(front, floor_i * 3.0 + 1.4, z+offset), Vector3(0.10,1.4,2.2), glass)
		Geometry.cylinder(self, Vector3(side*9.0,1.3,z+16.0), 0.20,2.6,trunk)
		var crown := SphereMesh.new()
		crown.radius = 1.8
		crown.height = 3.6
		crown.radial_segments = 10
		crown.rings = 5
		crown.material = leaves
		var tree := MeshInstance3D.new()
		tree.mesh = crown
		tree.position = Vector3(side*9.0,3.0,z+16.0)
		add_child(tree)
