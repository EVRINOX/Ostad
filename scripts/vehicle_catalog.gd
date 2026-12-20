class_name VehicleCatalog
extends RefCounted

# Initial gameplay balance, not real market rental or fuel rates.
const VEHICLES: Array[Dictionary] = [
	{"id":"cng","label":"CNG auto-rickshaw","rent":800,"fare":300,"size":Vector3(1.4,1.8,2.65),"speed":18.0,"accel":4.0,"brake":9.0,"steer":1.7,"job":"passenger"},
	{"id":"laguna","label":"Laguna","rent":900,"fare":350,"size":Vector3(1.8,2.4,4.65),"speed":19.0,"accel":3.6,"brake":8.0,"steer":1.35,"job":"passenger"},
	{"id":"pickup","label":"Pickup","rent":950,"fare":400,"size":Vector3(1.75,1.9,4.65),"speed":22.0,"accel":4.3,"brake":8.5,"steer":1.3,"job":"cargo"},
	{"id":"bus","label":"Local bus","rent":1000,"fare":450,"size":Vector3(2.5,3.3,8.7),"speed":21.0,"accel":2.8,"brake":6.8,"steer":0.85,"job":"passenger"},
	{"id":"electric_sedan","label":"Electric sedan","rent":1000,"fare":400,"size":Vector3(1.9,1.5,4.65),"speed":27.0,"accel":6.0,"brake":10.0,"steer":1.45,"job":"passenger"}
]

static func get_vehicle(id: String) -> Dictionary:
	for vehicle in VEHICLES:
		if vehicle["id"] == id:
			return vehicle.duplicate()
	return {}
