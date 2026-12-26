class_name AudioMix
extends RefCounted

# Two buses so voices and vehicles have their own volume; vehicles dip while someone is calling.
const SAVE := "user://audio.cfg"
const DUCK_DB: float = -12.0

static func setup() -> void:
	if AudioServer.get_bus_index("Voice") >= 0:
		return
	var config := ConfigFile.new()
	config.load(SAVE)
	for bus: String in ["Voice","Vehicle"]:
		AudioServer.add_bus()
		var index := AudioServer.bus_count-1
		AudioServer.set_bus_name(index,bus)
		_apply(index,float(config.get_value("volume",bus,1.0)))
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Vehicle"),AudioEffectAmplify.new())

static func _apply(index: int, value: float) -> void:
	AudioServer.set_bus_volume_db(index,linear_to_db(clampf(value,0.0001,1.0)))

static func volume(bus: String) -> float:
	return db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus)))

static func set_volume(bus: String, value: float) -> void:
	_apply(AudioServer.get_bus_index(bus),value)
	var config := ConfigFile.new()
	config.load(SAVE)
	config.set_value("volume",bus,value)
	config.save(SAVE)

static func duck(talking: bool, delta: float) -> void:
	var effect := AudioServer.get_bus_effect(AudioServer.get_bus_index("Vehicle"),0) as AudioEffectAmplify
	effect.volume_db = move_toward(effect.volume_db,DUCK_DB if talking else 0.0,delta*60.0)
