class_name VehicleCatalog
extends RefCounted

# Only assets supplied by the owner and cleared for this build are selectable.
# Prices and handling are gameplay assumptions, not real vehicle specifications.
const VEHICLES: Array[Dictionary] = [
	{"id":"cng","label":"CNG auto-rickshaw","rent":800,"fare":300,"size":Vector3(1.4,1.8,2.66),"speed":18.0,"accel":4.0,"brake":9.0,"steer":1.7,"eye":Vector3(0,1.36,0.22),"cab":true,"front":Vector3(0.24,0.80,-1.02),"rear":Vector3(0.52,0.62,1.31),"job":"passenger"},
	{"id":"bus","seats":8,"label":"Bus","rent":1000,"fare":450,"size":Vector3(2.47,3.75,8.7),"speed":21.0,"accel":2.8,"brake":6.8,"steer":0.85,"eye":Vector3(0.55,2.0,-3.2),"cab":false,"front":Vector3(0.86,0.72,-4.36),"rear":Vector3(1.0,0.95,4.37),"job":"passenger"},
	{"id":"dump_truck","label":"Tatra 815 dump truck","rent":950,"fare":400,"size":Vector3(3.24,3.32,7.43),"speed":18.0,"accel":2.4,"brake":7.0,"steer":0.90,"eye":Vector3(0.62,2.35,-2.5),"cab":true,"front":Vector3(0.88,0.86,-3.72),"rear":Vector3(0.85,0.93,3.66),"job":"cargo"}
]

static func get_vehicle(id: String) -> Dictionary:
	for vehicle in VEHICLES:
		if vehicle["id"] == id:
			return vehicle.duplicate()
	return {}
