extends Node3D

func _ready() -> void:
	var green := Geometry.material(Color("#26734f"), 0.58, 0.25)
	var roof := Geometry.material(Color("#202b25"))
	var glass := Geometry.material(Color("#344d53"), 0.24, 0.18)
	var rubber := Geometry.material(Color("#161a19"))
	var metal := Geometry.material(Color("#b4b7af"), 0.42, 0.6)
	var lamp := Geometry.material(Color("#eee5b7"), 0.35)
	var red := Geometry.material(Color("#bd493c"), 0.4)
	Geometry.box(self, Vector3(0, -0.25, 0.05), Vector3(1.35, 0.70, 2.40), green)
	Geometry.box(self, Vector3(0, 0.62, 0.38), Vector3(1.4, 0.14, 1.8), roof)
	Geometry.box(self, Vector3(0, 0.18, -0.54), Vector3(1.03, 0.65, 0.10), glass)
	Geometry.box(self, Vector3(0, 0.10, 1.15), Vector3(1.33, 0.55, 0.12), green)
	Geometry.box(self, Vector3(0, -0.25, -1.10), Vector3(0.90, 0.46, 0.42), green)
	for x in [-0.65, 0.65]:
		for z in [-0.5, 1.10]:
			Geometry.box(self, Vector3(x, 0.25, z), Vector3(0.11, 0.78, 0.12), roof)
		Geometry.box(self, Vector3(x, 0.30, 0.45), Vector3(0.09, 0.48, 0.56), glass)
		Geometry.cylinder(self, Vector3(x, -0.52, 0.76), 0.32, 0.19, rubber, Vector3(0,0,90))
		Geometry.cylinder(self, Vector3(x * 1.13, -0.52, 0.76), 0.16, 0.035, metal, Vector3(0,0,90))
		Geometry.box(self, Vector3(x * 0.76, -0.18, 1.24), Vector3(0.25, 0.14, 0.05), red)
	Geometry.cylinder(self, Vector3(0, -0.52, -1.04), 0.32, 0.18, rubber, Vector3(0,0,90))
	Geometry.box(self, Vector3(0, -0.08, -1.34), Vector3(0.37, 0.24, 0.06), lamp)
	Geometry.box(self, Vector3(0, -0.52, 1.28), Vector3(1.0, 0.12, 0.12), metal)
