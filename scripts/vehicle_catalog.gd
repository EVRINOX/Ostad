class_name VehicleCatalog
extends RefCounted

# Owner-supplied models, and the bus modelled for the owner by tools/build_vehicles.py.
# Prices and handling are gameplay assumptions, not real vehicle specifications.
const VEHICLES: Array[Dictionary] = [
	{"id":"cng","label":"CNG auto-rickshaw","rent":800,"fare":300,"size":Vector3(1.4,1.8,2.66),"speed":20.5,"accel":4.6,"brake":9.5,"steer":1.7,"eye":Vector3(0,1.36,0.22),"cab":true,"front":Vector3(0.24,0.80,-1.02),"rear":Vector3(0.52,0.62,1.31),"job":"passenger"},
	{"id":"bus","seats":8,"label":"Bus","rent":1000,"fare":450,"size":Vector3(2.47,3.75,8.7),"speed":23.0,"accel":3.1,"brake":7.2,"steer":0.85,"eye":Vector3(0.56,1.86,-3.02),"cab":true,"front":Vector3(0.80,0.95,-4.38),"rear":Vector3(0.96,0.92,4.42),"model":"res://assets/traffic/double_decker.glb","art":"brtc","job":"passenger"},
	{"id":"dump_truck","label":"Tatra 815 dump truck","rent":950,"fare":400,"size":Vector3(3.24,3.32,7.43),"speed":20.5,"accel":2.7,"brake":7.4,"steer":0.90,"eye":Vector3(0.62,2.35,-2.5),"cab":true,"front":Vector3(0.88,0.86,-3.72),"rear":Vector3(0.85,0.93,3.66),"job":"cargo"},
	{"id":"car","label":"Private car","rent":900,"fare":360,"size":Vector3(1.79,1.43,4.66),"speed":27.0,"accel":4.8,"brake":9.5,"steer":1.5,"eye":Vector3(0.36,1.18,-0.1),"cab":false,"front":Vector3(0.63,0.66,-2.14),"rear":Vector3(0.65,0.89,2.16),"model":"res://assets/traffic/altima.glb","art":"sedan","job":"passenger"},
	{"id":"rickshaw","label":"Rickshaw","rent":200,"fare":90,"size":Vector3(1.1,1.86,2.44),"speed":5.5,"accel":1.6,"brake":4.0,"steer":1.9,"eye":Vector3(0,1.6,0.0),"cab":false,"front":Vector3(0.1,0.8,-1.2),"rear":Vector3(0.4,0.6,1.2),"model":"res://assets/traffic/rickshaw.glb","art":"rickshaw","job":"passenger"},
	{"id":"leguna","seats":10,"label":"Leguna","rent":850,"fare":250,"size":Vector3(1.8,2.3,4.2),"speed":18.0,"accel":3.0,"brake":7.5,"steer":1.3,"eye":Vector3(0.4,1.6,-1.0),"cab":false,"front":Vector3(0.65,0.8,-2.1),"rear":Vector3(0.75,0.8,2.1),"build":true,"job":"passenger"},
	{"id":"chander_gari","seats":8,"label":"Chander gari","rent":900,"fare":380,"size":Vector3(1.9,2.1,4.4),"speed":20.0,"accel":3.2,"brake":8.0,"steer":1.25,"eye":Vector3(0.4,1.65,-0.4),"cab":false,"front":Vector3(0.6,0.9,-2.2),"rear":Vector3(0.75,0.8,2.2),"build":true,"job":"passenger"}
]

static func get_vehicle(id: String) -> Dictionary:
	for vehicle in VEHICLES:
		if vehicle["id"] == id:
			return vehicle.duplicate()
	return {}
