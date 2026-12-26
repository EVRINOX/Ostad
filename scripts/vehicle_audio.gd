class_name VehicleAudio
extends Node

const ENGINES := {
	"cng": preload("res://assets/audio/cng_engine.ogg"),
	"bus": preload("res://assets/audio/bus_engine.ogg"),
	"dump_truck": preload("res://assets/audio/diesel_engine.ogg")
}
const DIESEL := preload("res://assets/audio/diesel_engine.ogg")
const IMPACT := preload("res://assets/audio/impact.ogg")
const HORN := preload("res://assets/audio/real_horn.ogg")
var _engine: AudioStreamPlayer
var _road: AudioStreamPlayer
var _ambient: AudioStreamPlayer
var _effect: AudioStreamPlayer
var _vehicle_id := ""
var _muted: bool = false

func _ready() -> void:
	AudioMix.setup()
	_engine = _loop(ENGINES["cng"],-55.0)
	_road = _loop(preload("res://assets/audio/road_recording.ogg"),-65.0)
	_ambient = _loop(preload("res://assets/audio/street_traffic.ogg"),-20.0)
	_effect = AudioStreamPlayer.new()
	_effect.volume_db = -6.0
	_effect.bus = "Vehicle"
	add_child(_effect)

func _stream(source: AudioStreamOggVorbis) -> AudioStreamOggVorbis:
	var stream: AudioStreamOggVorbis = source.duplicate()
	stream.loop = true
	return stream

func _loop(source: AudioStreamOggVorbis, db: float) -> AudioStreamPlayer:
	var audio := AudioStreamPlayer.new()
	audio.stream = _stream(source)
	audio.volume_db = db
	audio.bus = "Vehicle"
	add_child(audio)
	if DisplayServer.get_name() != "headless":
		audio.play()
	return audio

func update_speed(speed: float, throttle: bool, id: String, enabled: bool) -> void:
	if _engine == null:
		return
	if id != _vehicle_id:
		_vehicle_id = id
		_engine.stream = _stream(ENGINES.get(id,DIESEL))
		if DisplayServer.get_name() != "headless":
			_engine.play()
	var load: float = clampf(absf(speed)/22.0,0,1)
	_engine.pitch_scale = lerpf(_engine.pitch_scale,0.88+load*0.72+(0.16 if throttle else 0.0),0.12)
	_engine.volume_db = -80.0 if _muted or not enabled or id == "electric_sedan" else -13.0+load*5.0+(2.0 if throttle else 0.0)
	_road.volume_db = -80.0 if _muted else lerpf(-70.0,-24.0,load)
	_ambient.volume_db = -80.0 if _muted else -19.0

func effect(id: String) -> void:
	# Recorded horn only. Avoid synthetic beeps masquerading as real-world sounds.
	if DisplayServer.get_name() != "headless" and not _muted and id == "horn" and _effect != null:
		_effect.stream = HORN
		_effect.pitch_scale = 1.0
		_effect.volume_db = -6.0
		_effect.play()

func play_impact(severity: float) -> void:
	if DisplayServer.get_name() == "headless" or _muted or _effect == null:
		return
	_effect.stream=IMPACT
	_effect.volume_db=lerpf(-17.0,-3.0,clampf(severity/12.0,0,1))
	_effect.pitch_scale=lerpf(1.1,.86,clampf(severity/12.0,0,1))
	_effect.play()

func set_muted(enabled: bool) -> void:
	_muted = enabled
	if enabled:
		_effect.stop()
		for audio in [_engine,_road,_ambient]:
			audio.volume_db = -80.0

func _exit_tree() -> void:
	for audio in [_engine,_road,_ambient,_effect]:
		if is_instance_valid(audio):
			audio.stop()
			audio.stream = null
