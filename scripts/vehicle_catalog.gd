class_name VehicleCatalog
extends RefCounted

# Owner-supplied models, and the bus modelled for the owner by tools/build_vehicles.py.
# Prices and handling are gameplay assumptions, not real vehicle specifications.
const VEHICLES: Array[Dictionary] = [
	{"id":"cng","label":"CNG auto-rickshaw","rent":800,"fare":300,"size":Vector3(1.4,1.8,2.66),"speed":20.5,"accel":4.6,"brake":9.5,"steer":1.7,"eye":Vector3(0,1.36,0.22),"cab":true,"front":Vector3(0.24,0.80,-1.02),"rear":Vector3(0.52,0.62,1.31),"job":"passenger"},
	{"id":"bus","seats":8,"label":"Bus","rent":1000,"fare":450,"size":Vector3(2.47,3.75,8.7),"speed":23.0,"accel":3.1,"brake":7.2,"steer":0.85,"eye":Vector3(0.56,1.86,-3.02),"cab":true,"front":Vector3(0.80,0.95,-4.38),"rear":Vector3(0.96,0.92,4.42),"model":"res://assets/traffic/double_decker.glb","art":"brtc","job":"passenger"},
	{"id":"dump_truck","label":"Tatra 815 dump truck","rent":950,"fare":400,"size":Vector3(3.24,3.32,7.43),"speed":20.5,"accel":2.7,"brake":7.4,"steer":0.90,"eye":Vector3(0.62,2.35,-2.5),"cab":true,"front":Vector3(0.88,0.86,-3.72),"rear":Vector3(0.85,0.93,3.66),"job":"cargo"}
]

static func get_vehicle(id: String) -> Dictionary:
	for vehicle in VEHICLES:
		if vehicle["id"] == id:
			return vehicle.duplicate()
	return {}
